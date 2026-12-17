package batch

import (
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/xuri/excelize/v2"
)

func TestQuarterLabels(t *testing.T) {
	if got := quarterLabel("2026-Q4"); got != "4th Quarter, CY 2026" {
		t.Fatalf("quarterLabel = %q", got)
	}
	if got := quarterLabel("2027-Q1"); got != "1st Quarter, CY 2027" {
		t.Fatalf("quarterLabel = %q", got)
	}
	if got := quarterMonths("2026-Q4"); got != "October - December 2026" {
		t.Fatalf("quarterMonths = %q", got)
	}
	if got := quarterMonths("2026-Q2"); got != "April - June 2026" {
		t.Fatalf("quarterMonths = %q", got)
	}
}

func TestUSDateAndHumanize(t *testing.T) {
	d := time.Date(1950, 3, 7, 0, 0, 0, 0, time.UTC)
	if got := usDate(&d); got != "03/07/1950" {
		t.Fatalf("usDate = %q", got)
	}
	if usDate(nil) != "" || humanize("SEVERELY_ILL") != "Severely ill" || humanize("") != "" {
		t.Fatal("helpers")
	}
}

func cell(t *testing.T, book *excelize.File, sheet, ref string) string {
	t.Helper()
	v, err := book.GetCellValue(sheet, ref)
	if err != nil {
		t.Fatal(err)
	}
	return v
}

func TestReportLayout(t *testing.T) {
	book := excelize.NewFile()
	defer book.Close()
	r := newReport(book, newStyles(book), "Payroll", "SOCIAL PENSION PAYROLL MASTERLIST", quarterLabel("2026-Q4"),
		[]column{{"NO.", 6, false}, {"NAME", 20, false}, {"MONTHLY RATE", 12, true}, {"TOTAL AMOUNT DUE", 13, true},
			{"SIGNATURE / THUMBMARK", 20, false}, {"DATE PAID", 12, false}}, true)
	r.add(1, "Cruz, Rosa", 1000.0, 3000.0, "", "")
	r.add(2, "Reyes, Ana", 1000.0, 3000.0, "", "")
	r.rowHeight(32)
	r.total("GRAND TOTAL", 3, 4)
	r.signatures()

	for i, line := range agencyHeader {
		if got := cell(t, book, "Payroll", "A"+string(rune('1'+i))); got != line {
			t.Fatalf("header row %d = %q", i+1, got)
		}
	}
	if got := cell(t, book, "Payroll", "A5"); got !=
		"SOCIAL PENSION PAYROLL MASTERLIST — Period Covered: 4th Quarter, CY 2026" {
		t.Fatalf("title = %q", got)
	}
	if cell(t, book, "Payroll", "A6") != "" || cell(t, book, "Payroll", "A7") != "NO." ||
		cell(t, book, "Payroll", "F7") != "DATE PAID" {
		t.Fatal("spacer row 6 and column headers on row 7")
	}
	if cell(t, book, "Payroll", "B8") != "Cruz, Rosa" || cell(t, book, "Payroll", "E8") != "" {
		t.Fatal("data from row 8; signature column left blank")
	}
	if h, _ := book.GetRowHeight("Payroll", 8); h != 32 {
		t.Fatalf("data row height = %v, want 32", h)
	}
	if f, _ := book.GetCellFormula("Payroll", "D10"); f != "SUM(D8:D9)" || cell(t, book, "Payroll", "A10") != "GRAND TOTAL" {
		t.Fatalf("grand total formula = %q", f)
	}
	// Money is shown as #,##0.00.
	styleID, _ := book.GetCellStyle("Payroll", "D8")
	style, _ := book.GetStyle(styleID)
	if style.CustomNumFmt == nil || *style.CustomNumFmt != moneyFormat || len(style.Border) != 4 {
		t.Fatalf("money cell style: %+v", style)
	}
	headStyleID, _ := book.GetCellStyle("Payroll", "A7")
	head, _ := book.GetStyle(headStyleID)
	if !head.Font.Bold || len(head.Fill.Color) == 0 || head.Fill.Color[0] != headerFill {
		t.Fatalf("header style: %+v", head)
	}
	// Signatories 3 rows below the total (row 10): labels on row 13.
	if cell(t, book, "Payroll", "A13") != "Prepared by:" || cell(t, book, "Payroll", "C13") != "Verified by:" ||
		cell(t, book, "Payroll", "E13") != "Noted / Approved by:" || cell(t, book, "Payroll", "A15") != signatureLine ||
		!strings.Contains(cell(t, book, "Payroll", "E16"), "CSWDO") {
		t.Fatal("signatory block")
	}
	layout, _ := book.GetPageLayout("Payroll")
	if layout.Orientation == nil || *layout.Orientation != "landscape" || layout.FitToWidth == nil ||
		*layout.FitToWidth != 1 || layout.FitToHeight == nil || *layout.FitToHeight != 0 {
		t.Fatalf("page layout: %+v", layout)
	}
	props, _ := book.GetSheetProps("Payroll")
	if props.FitToPage == nil || !*props.FitToPage {
		t.Fatal("fit to page")
	}
}

func TestSummaryBox(t *testing.T) {
	book := excelize.NewFile()
	defer book.Close()
	r := newReport(book, newStyles(book), "Liquidation", "LIQUIDATION", "4th Quarter, CY 2026",
		[]column{{"A", 6, false}, {"B", 6, false}, {"C", 6, false}, {"D", 6, false}, {"E", 6, true}, {"F", 6, false}}, true)
	r.summaryBox("SUMMARY", []summaryItem{{"Total Target Beneficiaries", 10}, {"Total Cash Disbursed (PHP)", 9000.0}})
	if cell(t, book, "Liquidation", "A9") != "SUMMARY" || cell(t, book, "Liquidation", "A10") != "Total Target Beneficiaries" ||
		cell(t, book, "Liquidation", "C10") != "10" || cell(t, book, "Liquidation", "C11") != "9,000.00" {
		t.Fatalf("summary box: %q %q %q", cell(t, book, "Liquidation", "A10"), cell(t, book, "Liquidation", "C10"),
			cell(t, book, "Liquidation", "C11"))
	}
}

func TestDocsStatus(t *testing.T) {
	d := proxy.Details{}
	d.DocMed, d.DocLetter, d.DocBodyPhoto, d.DocPhoto = proxy.DocVerified, proxy.DocVerified, proxy.DocMissing, proxy.DocVerified
	d.DocOSCAID, d.DocID, d.DocRelationship, d.DocBarangay = proxy.DocVerified, proxy.DocSubmitted, proxy.DocNotRequired, proxy.DocNotRequired
	text, verified := docsStatus(d)
	if text != "6 of 8 complete; open: Whole-body photo, Rep. ID" || verified != 4 {
		t.Fatalf("docsStatus = %q, %d", text, verified)
	}
}
