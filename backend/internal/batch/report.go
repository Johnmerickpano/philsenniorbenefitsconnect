package batch

import (
	"fmt"
	"strings"
	"time"

	"github.com/xuri/excelize/v2"
)

// Official print-ready layout shared by the four exports (DSWD Field Office X
// / CSWDO-OSCA Oroquieta City): a 4-line agency header, the report title and
// period, the column headers, the data, then the signatories. Landscape,
// 1 page wide, on long bond (8.5" x 13").

// agencyHeader are rows 1-4 of every report.
var agencyHeader = []string{
	"REPUBLIC OF THE PHILIPPINES",
	"DEPARTMENT OF SOCIAL WELFARE AND DEVELOPMENT - FIELD OFFICE X",
	"CITY SOCIAL WELFARE AND DEVELOPMENT OFFICE / OFFICE FOR SENIOR CITIZENS AFFAIRS (OSCA)",
	"City of Oroquieta, Province of Misamis Occidental",
}

// signatories are printed 3 rows below the last data or summary row.
var signatories = []struct{ label, role string }{
	{"Prepared by:", "OSCA Focal Person / Admin Staff"},
	{"Verified by:", "OSCA Head - City of Oroquieta"},
	{"Noted / Approved by:", "City Social Welfare and Development Officer - CSWDO"},
}

const (
	titleRow      = 5
	columnRow     = 7 // row 6 is a blank spacer
	firstDataRow  = 8
	headerFill    = "E8F5E9"
	moneyFormat   = "#,##0.00"
	paperLongBond = 14 // Folio, 8.5" x 13"
	signatureLine = "______________________________"
)

// column is one report column: header text, width, and whether it holds money.
type column struct {
	name  string
	width float64
	money bool
}

// report writes one formatted sheet.
type report struct {
	book    *excelize.File
	name    string
	cols    []column
	row     int // next row to write
	styles  reportStyles
	dataEnd int // last data row (0 = none yet)
}

type reportStyles struct {
	agency, title, header, cell, money, bold, boldMoney, center, label, signRole int
}

func newStyles(book *excelize.File) reportStyles {
	border := []excelize.Border{
		{Type: "left", Color: "000000", Style: 1}, {Type: "right", Color: "000000", Style: 1},
		{Type: "top", Color: "000000", Style: 1}, {Type: "bottom", Color: "000000", Style: 1},
	}
	format := moneyFormat
	middle := &excelize.Alignment{Vertical: "center", WrapText: true}
	var s reportStyles
	s.agency, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Size: 11},
		Alignment: &excelize.Alignment{Horizontal: "center", Vertical: "center"}})
	s.title, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Size: 12},
		Alignment: &excelize.Alignment{Horizontal: "center", Vertical: "center", WrapText: true}})
	s.header, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Size: 10}, Border: border,
		Fill:      excelize.Fill{Type: "pattern", Color: []string{headerFill}, Pattern: 1},
		Alignment: &excelize.Alignment{Horizontal: "center", Vertical: "center", WrapText: true}})
	s.cell, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Size: 10}, Border: border, Alignment: middle})
	s.center, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Size: 10}, Border: border,
		Alignment: &excelize.Alignment{Horizontal: "center", Vertical: "center", WrapText: true}})
	s.money, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Size: 10}, Border: border,
		CustomNumFmt: &format, Alignment: &excelize.Alignment{Horizontal: "right", Vertical: "center"}})
	s.bold, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Size: 10}, Border: border,
		Fill: excelize.Fill{Type: "pattern", Color: []string{headerFill}, Pattern: 1}, Alignment: middle})
	s.boldMoney, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Size: 10}, Border: border,
		Fill:         excelize.Fill{Type: "pattern", Color: []string{headerFill}, Pattern: 1},
		CustomNumFmt: &format, Alignment: &excelize.Alignment{Horizontal: "right", Vertical: "center"}})
	s.label, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Size: 10}})
	s.signRole, _ = book.NewStyle(&excelize.Style{Font: &excelize.Font{Italic: true, Size: 9}})
	return s
}

// quarterLabel turns 2026-Q4 into "4th Quarter, CY 2026".
func quarterLabel(quarter string) string {
	year, q, ok := strings.Cut(quarter, "-Q")
	if !ok {
		return quarter
	}
	ordinal := map[string]string{"1": "1st", "2": "2nd", "3": "3rd", "4": "4th"}[q]
	return fmt.Sprintf("%s Quarter, CY %s", ordinal, year)
}

// quarterMonths turns 2026-Q4 into "October - December 2026".
func quarterMonths(quarter string) string {
	year, q, ok := strings.Cut(quarter, "-Q")
	if !ok || len(q) != 1 || q[0] < '1' || q[0] > '4' {
		return quarter
	}
	first := time.Month(int(q[0]-'0')*3 - 2)
	return fmt.Sprintf("%s - %s %s", first, first+2, year)
}

// usDate formats a date as MM/DD/YYYY (empty for none).
func usDate(t *time.Time) string {
	if t == nil {
		return ""
	}
	return t.Format("01/02/2006")
}

// newReport adds a sheet with the agency header, the title and period, and
// the column headers, set up for printing.
func newReport(book *excelize.File, styles reportStyles, sheet, title, period string, cols []column, first bool) *report {
	if first {
		_ = book.SetSheetName("Sheet1", sheet)
	} else {
		_, _ = book.NewSheet(sheet)
	}
	r := &report{book: book, name: sheet, cols: cols, row: firstDataRow, styles: styles}
	lastCol, _ := excelize.ColumnNumberToName(len(cols))
	for i, line := range agencyHeader {
		r.mergedLine(i+1, line, styles.agency)
	}
	_ = book.SetRowHeight(sheet, 2, 16)
	r.mergedLine(titleRow, title+" — Period Covered: "+period, styles.title)
	_ = book.SetRowHeight(sheet, titleRow, 22)
	for i, c := range cols {
		name, _ := excelize.ColumnNumberToName(i + 1)
		_ = book.SetColWidth(sheet, name, name, c.width)
		cell, _ := excelize.CoordinatesToCellName(i+1, columnRow)
		_ = book.SetCellValue(sheet, cell, c.name)
	}
	_ = book.SetCellStyle(sheet, "A7", lastCol+"7", styles.header)
	_ = book.SetRowHeight(sheet, columnRow, 30)
	// The column headers repeat on every printed page.
	_ = book.SetDefinedName(&excelize.DefinedName{Name: "_xlnm.Print_Titles", RefersTo: fmt.Sprintf("'%s'!$%d:$%d",
		sheet, columnRow, columnRow), Scope: sheet})
	_ = book.SetPanes(sheet, &excelize.Panes{Freeze: true, YSplit: columnRow, TopLeftCell: "A8", ActivePane: "bottomLeft"})

	landscape, size, wide, tall, fit := "landscape", paperLongBond, 1, 0, true
	_ = book.SetPageLayout(sheet, &excelize.PageLayoutOptions{Orientation: &landscape, Size: &size,
		FitToWidth: &wide, FitToHeight: &tall})
	_ = book.SetSheetProps(sheet, &excelize.SheetPropsOptions{FitToPage: &fit})
	margin, edge, center := 0.4, 0.25, true
	_ = book.SetPageMargins(sheet, &excelize.PageLayoutMarginsOptions{Top: &margin, Bottom: &margin, Left: &edge,
		Right: &edge, Header: &edge, Footer: &edge, Horizontally: &center})
	_ = book.SetHeaderFooter(sheet, &excelize.HeaderFooterOptions{
		OddFooter: "&L&8" + strings.ReplaceAll(title, "&", "&&") + "&R&8Page &P of &N"})
	return r
}

func (r *report) mergedLine(row int, text string, style int) {
	lastCol, _ := excelize.ColumnNumberToName(len(r.cols))
	start, end := fmt.Sprintf("A%d", row), fmt.Sprintf("%s%d", lastCol, row)
	_ = r.book.SetCellValue(r.name, start, text)
	_ = r.book.MergeCell(r.name, start, end)
	_ = r.book.SetCellStyle(r.name, start, end, style)
}

// add writes one bordered data row; money columns get #,##0.00.
func (r *report) add(values ...any) {
	cell, _ := excelize.CoordinatesToCellName(1, r.row)
	_ = r.book.SetSheetRow(r.name, cell, &values)
	r.styleRow(r.row, false)
	r.dataEnd = r.row
	r.row++
}

func (r *report) styleRow(row int, total bool) {
	for i, c := range r.cols {
		cell, _ := excelize.CoordinatesToCellName(i+1, row)
		style := r.styles.cell
		switch {
		case total && c.money:
			style = r.styles.boldMoney
		case total:
			style = r.styles.bold
		case c.money:
			style = r.styles.money
		case i == 0:
			style = r.styles.center
		}
		_ = r.book.SetCellStyle(r.name, cell, cell, style)
	}
}

// rowHeight sets the height of every data row written so far.
func (r *report) rowHeight(points float64) {
	for row := firstDataRow; row <= r.dataEnd; row++ {
		_ = r.book.SetRowHeight(r.name, row, points)
	}
}

// total writes a bold total row: label in the first column(s), sums in the
// given money columns (1-based) as formulas, so edits to the sheet add up.
func (r *report) total(label string, labelSpan int, sumCols ...int) {
	start, _ := excelize.CoordinatesToCellName(1, r.row)
	_ = r.book.SetCellValue(r.name, start, label)
	if labelSpan > 1 {
		end, _ := excelize.CoordinatesToCellName(labelSpan, r.row)
		_ = r.book.MergeCell(r.name, start, end)
	}
	for _, c := range sumCols {
		cell, _ := excelize.CoordinatesToCellName(c, r.row)
		if r.dataEnd < firstDataRow {
			_ = r.book.SetCellValue(r.name, cell, 0)
			continue
		}
		top, _ := excelize.CoordinatesToCellName(c, firstDataRow)
		bottom, _ := excelize.CoordinatesToCellName(c, r.dataEnd)
		_ = r.book.SetCellFormula(r.name, cell, fmt.Sprintf("SUM(%s:%s)", top, bottom))
	}
	r.styleRow(r.row, true)
	r.row++
}

// emptyNote writes a single bordered row saying there is nothing to list.
func (r *report) emptyNote(text string) {
	start, _ := excelize.CoordinatesToCellName(1, r.row)
	end, _ := excelize.CoordinatesToCellName(len(r.cols), r.row)
	_ = r.book.SetCellValue(r.name, start, text)
	_ = r.book.MergeCell(r.name, start, end)
	_ = r.book.SetCellStyle(r.name, start, end, r.styles.center)
	r.row++
}

// summaryBox writes label/value pairs below the table (one blank row first).
// Values that are float64 are formatted as money.
func (r *report) summaryBox(title string, items []summaryItem) {
	r.row++
	labelEnd := max(2, len(r.cols)/3)
	head, _ := excelize.CoordinatesToCellName(1, r.row)
	headEnd, _ := excelize.CoordinatesToCellName(labelEnd+1, r.row)
	_ = r.book.SetCellValue(r.name, head, title)
	_ = r.book.MergeCell(r.name, head, headEnd)
	_ = r.book.SetCellStyle(r.name, head, headEnd, r.styles.header)
	r.row++
	for _, it := range items {
		start, _ := excelize.CoordinatesToCellName(1, r.row)
		end, _ := excelize.CoordinatesToCellName(labelEnd, r.row)
		value, _ := excelize.CoordinatesToCellName(labelEnd+1, r.row)
		_ = r.book.SetCellValue(r.name, start, it.label)
		_ = r.book.MergeCell(r.name, start, end)
		_ = r.book.SetCellStyle(r.name, start, end, r.styles.bold)
		_ = r.book.SetCellValue(r.name, value, it.value)
		style := r.styles.center
		if _, ok := it.value.(float64); ok {
			style = r.styles.money
		}
		_ = r.book.SetCellStyle(r.name, value, value, style)
		r.row++
	}
}

type summaryItem struct {
	label string
	value any
}

// signatures writes the three signatories side by side, 3 rows below the
// last row written.
func (r *report) signatures() {
	row := r.row + 2 // r.row is the next free row: 3 rows below the last one
	n := len(r.cols)
	for i, s := range signatories {
		col := 1 + i*max(1, n/3)
		label, _ := excelize.CoordinatesToCellName(col, row)
		line, _ := excelize.CoordinatesToCellName(col, row+2)
		role, _ := excelize.CoordinatesToCellName(col, row+3)
		_ = r.book.SetCellValue(r.name, label, s.label)
		_ = r.book.SetCellStyle(r.name, label, label, r.styles.label)
		_ = r.book.SetCellValue(r.name, line, signatureLine)
		_ = r.book.SetCellValue(r.name, role, "("+s.role+")")
		_ = r.book.SetCellStyle(r.name, role, role, r.styles.signRole)
	}
	r.row = row + 4
}
