package backup

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"sync"

	"github.com/gocql/gocql"
	"github.com/xuri/excelize/v2"
)

// ErrNotABackup is returned for workbooks that were not made by Export.
var ErrNotABackup = errors.New("This file is not a PhilSenior backup. Choose a file made with \"Export full backup\".")

// TableResult is what happened to one table's rows.
type TableResult struct {
	Table    string `json:"table"`
	Inserted int64  `json:"inserted"`
	Existing int64  `json:"already_present"`
	Conflict int64  `json:"skipped_conflict"`
	Invalid  int64  `json:"invalid"`
}

// Result is the outcome of a restore.
type Result struct {
	Tables        []TableResult `json:"tables"`
	Inserted      int64         `json:"inserted"`
	Existing      int64         `json:"already_present"`
	Conflict      int64         `json:"skipped_conflict"`
	Invalid       int64         `json:"invalid"`
	SkippedTables []string      `json:"skipped_tables,omitempty"`
	Problems      []string      `json:"problems,omitempty"`
	CreatedAt     string        `json:"backup_created_at"`
}

const (
	maxProblems    = 20
	restoreWorkers = 8
)

type backupSheet struct {
	sheet, table string
}

// parsedBook is a backup workbook ready to restore.
type parsedBook struct {
	book      *excelize.File
	createdAt string
	sheets    []backupSheet
	long      map[string]string
}

func openBackup(data []byte) (*parsedBook, error) {
	book, err := excelize.OpenReader(bytes.NewReader(data))
	if err != nil {
		return nil, ErrNotABackup
	}
	rows, err := book.GetRows(indexSheet, excelize.Options{RawCellValue: true})
	if err != nil || len(rows) < 5 || len(rows[0]) < 2 || rows[0][0] != FormatMarker {
		_ = book.Close()
		return nil, ErrNotABackup
	}
	if rows[0][1] != FormatVersion {
		_ = book.Close()
		return nil, fmt.Errorf("This backup was made by a different version (format %s) and cannot be restored here.",
			rows[0][1])
	}
	parsed := &parsedBook{book: book, long: map[string]string{}}
	if len(rows[1]) > 1 {
		parsed.createdAt = rows[1][1]
	}
	header := -1
	for i, row := range rows {
		if len(row) >= 2 && row[0] == "Sheet" && row[1] == "Table" {
			header = i
			break
		}
	}
	if header < 0 {
		_ = book.Close()
		return nil, ErrNotABackup
	}
	for _, row := range rows[header+1:] {
		if len(row) >= 2 && row[0] != "" && row[1] != "" {
			parsed.sheets = append(parsed.sheets, backupSheet{sheet: row[0], table: row[1]})
		}
	}
	longRows, err := book.GetRows(longSheet, excelize.Options{RawCellValue: true})
	if err == nil {
		parts := map[string][]string{}
		for _, row := range longRows[min(1, len(longRows)):] {
			if len(row) < 3 {
				continue
			}
			part, err := strconv.Atoi(row[1])
			if err != nil || part < 1 {
				continue
			}
			list := parts[row[0]]
			for len(list) < part {
				list = append(list, "")
			}
			list[part-1] = row[2]
			parts[row[0]] = list
		}
		for id, list := range parts {
			parsed.long[longPrefix+id] = strings.Join(list, "")
		}
	}
	return parsed, nil
}

// row is one parsed backup row: column → value, and column → cell text.
type row struct {
	values map[string]any
	text   map[string]string
}

// readSheet parses one table sheet against the current table definition.
// Rows with an unreadable value or a missing key column are counted invalid.
func (p *parsedBook) readSheet(t *table, sheet string, problems *problemList) ([]row, int64, error) {
	all, err := p.book.GetRows(sheet, excelize.Options{RawCellValue: true})
	if err != nil {
		return nil, 0, fmt.Errorf("sheet %q is missing from the backup", sheet)
	}
	if len(all) == 0 {
		return nil, 0, nil
	}
	header := all[0]
	keys := t.keyColumns()
	var rows []row
	var invalid int64
	for n, cells := range all[1:] {
		r := row{values: map[string]any{}, text: map[string]string{}}
		bad := false
		for c, name := range header {
			if c >= len(cells) || cells[c] == "" {
				continue
			}
			col, known := t.byName[name]
			if !known || excludedColumn(name) {
				continue // column no longer exists (or is never restored)
			}
			text := cells[c]
			if strings.HasPrefix(text, longPrefix) {
				full, ok := p.long[text]
				if !ok {
					problems.add("%s row %d: long value %s is missing", t.name, n+2, text)
					bad = true
					break
				}
				text = full
			}
			value, err := parseValue(col.cqlType, text)
			if err != nil {
				problems.add("%s row %d, %s: %v", t.name, n+2, name, err)
				bad = true
				break
			}
			r.values[name], r.text[name] = value, text
		}
		if !bad {
			for _, key := range keys {
				if _, ok := r.values[key]; !ok {
					problems.add("%s row %d: key column %s is empty", t.name, n+2, key)
					bad = true
					break
				}
			}
		}
		if bad {
			invalid++
			continue
		}
		rows = append(rows, r)
	}
	return rows, invalid, nil
}

type problemList struct {
	mu    sync.Mutex
	items []string
}

func (p *problemList) add(format string, args ...any) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if len(p.items) < maxProblems {
		p.items = append(p.items, fmt.Sprintf(format, args...))
	}
}

func keyText(r row, key []string) string {
	parts := make([]string, len(key))
	for i, k := range key {
		parts[i] = r.text[k]
	}
	return strings.Join(parts, "\x1f")
}

// restorePlan holds what must be skipped, decided before anything is written.
type restorePlan struct {
	// projection table → entity, and the keys of entities that already exist.
	projectionOf map[string]*entity
	existing     map[string]map[string]bool // root table → existing entity keys
	// id column → ids whose unique value now belongs to a different record.
	conflicts map[string]map[string]bool
}

func (pl *restorePlan) skip(tableName string, r row) (conflict, existing bool) {
	for col, ids := range pl.conflicts {
		if text, ok := r.text[col]; ok && ids[text] {
			return true, false
		}
	}
	if e, ok := pl.projectionOf[tableName]; ok {
		for _, k := range e.key {
			if _, ok := r.text[k]; !ok {
				return false, false
			}
		}
		if pl.existing[e.root][keyText(r, e.key)] {
			return false, true
		}
	}
	return false, false
}

// restore inserts every missing row. Existing rows are never changed.
func restore(ctx context.Context, session *gocql.Session, tables map[string]*table, p *parsedBook) (Result, error) {
	result := Result{CreatedAt: p.createdAt}
	problems := &problemList{}

	type loaded struct {
		sheet   backupSheet
		t       *table
		rows    []row
		invalid int64
	}
	var sheets []loaded
	bySheetTable := map[string][]row{}
	for _, s := range p.sheets {
		t, ok := tables[s.table]
		_, skipped := skippedTables[s.table]
		if !ok || skipped {
			result.SkippedTables = append(result.SkippedTables, s.table)
			continue
		}
		rows, invalid, err := p.readSheet(t, s.sheet, problems)
		if err != nil {
			return Result{}, err
		}
		sheets = append(sheets, loaded{sheet: s, t: t, rows: rows, invalid: invalid})
		bySheetTable[s.table] = rows
	}

	plan, err := makePlan(ctx, session, tables, bySheetTable)
	if err != nil {
		return Result{}, err
	}

	for _, s := range sheets {
		tr := TableResult{Table: s.t.name, Invalid: s.invalid}
		var todo []row
		for _, r := range s.rows {
			switch conflict, existing := plan.skip(s.t.name, r); {
			case conflict:
				tr.Conflict++
			case existing:
				tr.Existing++
			default:
				todo = append(todo, r)
			}
		}
		inserted, present, failed, err := insertRows(ctx, session, s.t, todo, problems)
		if err != nil {
			return Result{}, err
		}
		tr.Inserted, tr.Existing, tr.Invalid = inserted, tr.Existing+present, tr.Invalid+failed
		result.Tables = append(result.Tables, tr)
		result.Inserted += tr.Inserted
		result.Existing += tr.Existing
		result.Conflict += tr.Conflict
		result.Invalid += tr.Invalid
	}
	result.Problems = problems.items
	return result, nil
}

// makePlan finds, before writing, which backup records already exist and which
// would take over another record's OSCA ID, username, staff ID or email.
func makePlan(ctx context.Context, session *gocql.Session, tables map[string]*table, rows map[string][]row,
) (*restorePlan, error) {
	plan := &restorePlan{
		projectionOf: map[string]*entity{},
		existing:     map[string]map[string]bool{},
		conflicts:    map[string]map[string]bool{},
	}
	for i := range entities {
		e := &entities[i]
		for _, p := range e.projections {
			plan.projectionOf[p] = e
		}
		t, ok := tables[e.root]
		if !ok {
			continue
		}
		existing := map[string]bool{}
		where := make([]string, len(e.key))
		for k, name := range e.key {
			where[k] = quote(name) + " = ?"
		}
		query := fmt.Sprintf(`SELECT %s FROM %s WHERE %s`, quote(e.key[0]), quote(t.name), strings.Join(where, " AND "))
		for _, r := range rows[e.root] {
			args := make([]any, len(e.key))
			for k, name := range e.key {
				args[k] = r.values[name]
			}
			err := session.Query(query, args...).WithContext(ctx).Scan(scanTarget(t.byName[e.key[0]].cqlType))
			switch {
			case err == nil:
				existing[keyText(r, e.key)] = true
			case !errors.Is(err, gocql.ErrNotFound):
				return nil, fmt.Errorf("check %s: %w", t.name, err)
			}
		}
		plan.existing[e.root] = existing
	}
	for _, u := range uniqueValues {
		if _, ok := tables[u.table]; !ok {
			continue
		}
		query := fmt.Sprintf(`SELECT %s FROM %s WHERE %s = ?`, quote(u.idCol), quote(u.table), quote(u.valueCol))
		for _, r := range rows[u.table] {
			value, ok := r.values[u.valueCol]
			backupID, hasID := r.text[u.idCol]
			if !ok || !hasID {
				continue
			}
			var current gocql.UUID
			err := session.Query(query, value).WithContext(ctx).Scan(&current)
			switch {
			case err == nil:
				if current.String() != backupID {
					if plan.conflicts[u.idCol] == nil {
						plan.conflicts[u.idCol] = map[string]bool{}
					}
					plan.conflicts[u.idCol][backupID] = true
				}
			case !errors.Is(err, gocql.ErrNotFound):
				return nil, fmt.Errorf("check %s: %w", u.table, err)
			}
		}
	}
	return plan, nil
}

// insertRows writes rows with INSERT ... IF NOT EXISTS, so a row that is
// already in the database is left exactly as it is.
func insertRows(ctx context.Context, session *gocql.Session, t *table, rows []row, problems *problemList,
) (inserted, present, failed int64, err error) {
	if len(rows) == 0 {
		return 0, 0, 0, nil
	}
	var (
		mu       sync.Mutex
		wg       sync.WaitGroup
		firstErr error
	)
	work := make(chan row)
	for range restoreWorkers {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for r := range work {
				names := make([]string, 0, len(r.values))
				args := make([]any, 0, len(r.values))
				for _, c := range t.columns {
					if v, ok := r.values[c.name]; ok {
						names = append(names, c.name)
						args = append(args, v)
					}
				}
				marks := strings.TrimSuffix(strings.Repeat("?, ", len(names)), ", ")
				query := fmt.Sprintf(`INSERT INTO %s (%s) VALUES (%s) IF NOT EXISTS`, quote(t.name), quoteAll(names), marks)
				applied, err := session.Query(query, args...).WithContext(ctx).MapScanCAS(map[string]any{})
				mu.Lock()
				switch {
				case err != nil && ctx.Err() != nil:
					if firstErr == nil {
						firstErr = ctx.Err()
					}
				case err != nil:
					failed++
					problems.add("%s: a row could not be written (%v)", t.name, err)
				case applied:
					inserted++
				default:
					present++
				}
				mu.Unlock()
			}
		}()
	}
	for _, r := range rows {
		if ctx.Err() != nil {
			break
		}
		work <- r
	}
	close(work)
	wg.Wait()
	if firstErr != nil {
		return 0, 0, 0, firstErr
	}
	return inserted, present, failed, nil
}
