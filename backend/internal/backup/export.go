package backup

import (
	"context"
	"fmt"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gocql/gocql"
	"github.com/xuri/excelize/v2"
)

// Workbook layout:
//
//	"Backup"       index sheet: marker, version, creation time, then one row per
//	               table: sheet name, table name, row count.
//	<table sheets> row 1 = column names, then one row per database row.
//	"Long values"  text longer than one Excel cell holds, in numbered parts;
//	               the table cell then holds longPrefix + the value's number.
const (
	indexSheet     = "Backup"
	longSheet      = "Long values"
	longPrefix     = "@@PSBC_LONG:"
	cellLimit      = 32000 // Excel's limit is 32,767 characters per cell
	maxSheetRows   = 1_048_000
	indexTableRow0 = 6 // first table row on the index sheet (1-based)
)

// Summary describes a finished backup.
type Summary struct {
	Tables int   `json:"tables"`
	Rows   int64 `json:"rows"`
}

// sheetName gives each table a valid, unique sheet name (max 31 characters).
func sheetName(table string, index int) string {
	if utf8.RuneCountInString(table) <= 31 {
		return table
	}
	suffix := "~" + strconv.Itoa(index)
	return table[:31-len(suffix)] + suffix
}

type longWriter struct {
	stream *excelize.StreamWriter
	next   int
	row    int
}

func (l *longWriter) store(text string) (string, error) {
	l.next++
	id := l.next
	runes := []rune(text)
	for part := 0; part*cellLimit < len(runes); part++ {
		end := min((part+1)*cellLimit, len(runes))
		l.row++
		cell, _ := excelize.CoordinatesToCellName(1, l.row)
		if err := l.stream.SetRow(cell, []any{strconv.Itoa(id), strconv.Itoa(part + 1),
			string(runes[part*cellLimit : end])}); err != nil {
			return "", err
		}
	}
	return longPrefix + strconv.Itoa(id), nil
}

// writeWorkbook exports the tables into a new workbook.
func writeWorkbook(ctx context.Context, session *gocql.Session, tables []*table, createdAt time.Time,
) (*excelize.File, Summary, error) {
	book := excelize.NewFile()
	if err := book.SetSheetName("Sheet1", indexSheet); err != nil {
		return nil, Summary{}, err
	}
	if _, err := book.NewSheet(longSheet); err != nil {
		return nil, Summary{}, err
	}
	longStream, err := book.NewStreamWriter(longSheet)
	if err != nil {
		return nil, Summary{}, err
	}
	long := &longWriter{stream: longStream, row: 1}
	if err := longStream.SetRow("A1", []any{"value", "part", "text"}); err != nil {
		return nil, Summary{}, err
	}

	type indexRow struct {
		sheet, table string
		rows         int64
	}
	var index []indexRow
	var summary Summary
	for i, t := range tables {
		name := sheetName(t.name, i+1)
		if _, err := book.NewSheet(name); err != nil {
			return nil, Summary{}, err
		}
		stream, err := book.NewStreamWriter(name)
		if err != nil {
			return nil, Summary{}, err
		}
		columns := t.exportColumns()
		header := make([]any, len(columns))
		names := make([]string, len(columns))
		for c, col := range columns {
			header[c], names[c] = col.name, col.name
		}
		if err := stream.SetRow("A1", header); err != nil {
			return nil, Summary{}, err
		}
		rows, err := exportTable(ctx, session, t.name, columns, names, stream, long)
		if err != nil {
			return nil, Summary{}, err
		}
		if err := stream.Flush(); err != nil {
			return nil, Summary{}, err
		}
		index = append(index, indexRow{sheet: name, table: t.name, rows: rows})
		summary.Tables++
		summary.Rows += rows
	}
	if err := longStream.Flush(); err != nil {
		return nil, Summary{}, err
	}

	cells := [][]any{
		{FormatMarker, FormatVersion},
		{"Created (UTC)", createdAt.UTC().Format(timestampLayout)},
		{"Tables", strconv.Itoa(summary.Tables)},
		{"Rows", strconv.FormatInt(summary.Rows, 10)},
		{"Sheet", "Table", "Rows"},
	}
	for _, row := range index {
		cells = append(cells, []any{row.sheet, row.table, strconv.FormatInt(row.rows, 10)})
	}
	for r, row := range cells {
		cell, _ := excelize.CoordinatesToCellName(1, r+1)
		if err := book.SetSheetRow(indexSheet, cell, &row); err != nil {
			return nil, Summary{}, err
		}
	}
	_ = book.SetColWidth(indexSheet, "A", "B", 34)
	book.SetActiveSheet(0)
	return book, summary, nil
}

func exportTable(ctx context.Context, session *gocql.Session, tableName string, columns []column, names []string,
	stream *excelize.StreamWriter, long *longWriter) (int64, error) {
	query := fmt.Sprintf(`SELECT %s FROM %s`, quoteAll(names), quote(tableName))
	iter := session.Query(query).WithContext(ctx).PageSize(500).Iter()
	targets := make([]any, len(columns))
	var rows int64
	for {
		for c, col := range columns {
			targets[c] = scanTarget(col.cqlType)
		}
		if !iter.Scan(targets...) {
			break
		}
		values := make([]any, len(columns))
		for c, col := range columns {
			text, ok, err := formatValue(col.cqlType, targets[c])
			if err != nil {
				_ = iter.Close()
				return 0, fmt.Errorf("%s.%s: %w", tableName, col.name, err)
			}
			if !ok {
				values[c] = nil
				continue
			}
			if utf8.RuneCountInString(text) > cellLimit || strings.HasPrefix(text, longPrefix) {
				if text, err = long.store(text); err != nil {
					_ = iter.Close()
					return 0, err
				}
			}
			values[c] = text
		}
		rows++
		if rows > maxSheetRows {
			_ = iter.Close()
			return 0, fmt.Errorf("table %s has more rows than one Excel sheet can hold", tableName)
		}
		cell, _ := excelize.CoordinatesToCellName(1, int(rows)+1)
		if err := stream.SetRow(cell, values); err != nil {
			_ = iter.Close()
			return 0, err
		}
	}
	if err := iter.Close(); err != nil {
		return 0, fmt.Errorf("read %s: %w", tableName, err)
	}
	return rows, nil
}

// quote makes a CQL identifier safe. Names come from system_schema, so this is
// defensive only.
func quote(name string) string { return `"` + strings.ReplaceAll(name, `"`, `""`) + `"` }

func quoteAll(names []string) string {
	quoted := make([]string, len(names))
	for i, n := range names {
		quoted[i] = quote(n)
	}
	return strings.Join(quoted, ", ")
}
