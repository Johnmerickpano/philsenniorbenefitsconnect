package batch

import (
	"context"
	"fmt"
	"net/http"
	"regexp"
	"sort"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/payout"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/gocql/gocql"
	"github.com/xuri/excelize/v2"
	"gopkg.in/inf.v0"
)

// Report types.
const (
	ReportMasterlist    = "MASTERLIST"
	ReportQuarterly     = "QUARTERLY"
	ReportLiquidation   = "LIQUIDATION"
	ReportProxyRegistry = "PROXY_REGISTRY"
)

var quarterPattern = regexp.MustCompile(`^\d{4}-Q[1-4]$`)

type fullRecord struct {
	ID          gocql.UUID
	OSCAID      string
	Last        string
	First       string
	Middle      string
	Suffix      string
	BirthDate   *time.Time
	Sex         string
	CivilStatus string
	Barangay    string
	BarangayNm  string
	NCSC        string
	Status      string
	PayoutHold  bool
	LastClaimAt *time.Time
	SortName    string
}

// allRecords reads every record (paged full scan of the source table) sorted
// by barangay, then name.
func (h *Handler) allRecords(ctx context.Context) ([]fullRecord, error) {
	iter := h.session.Query(`SELECT beneficiary_id, osca_id, last_name, first_name, middle_name, suffix, birth_date,
 sex, civil_status, barangay_code, barangay_name, ncsc_reg_no, record_status, payout_hold, last_claim_at, sort_name
 FROM beneficiaries_by_id`).WithContext(ctx).PageSize(1000).Iter()
	var out []fullRecord
	for {
		var (
			rec                                           fullRecord
			osca, last, first, middle, suffix, sex, civil *string
			brgy, brgyName, ncsc, sortName                *string
			hold                                          *bool
		)
		if !iter.Scan(&rec.ID, &osca, &last, &first, &middle, &suffix, &rec.BirthDate, &sex, &civil, &brgy,
			&brgyName, &ncsc, &rec.Status, &hold, &rec.LastClaimAt, &sortName) {
			break
		}
		rec.OSCAID, rec.Last, rec.First, rec.Middle, rec.Suffix = strOr(osca, ""), strOr(last, ""), strOr(first, ""),
			strOr(middle, ""), strOr(suffix, "")
		rec.Sex, rec.CivilStatus, rec.Barangay, rec.BarangayNm = strOr(sex, ""), strOr(civil, ""), strOr(brgy, ""), strOr(brgyName, "")
		rec.NCSC, rec.SortName, rec.PayoutHold = strOr(ncsc, ""), strOr(sortName, ""), hold != nil && *hold
		out = append(out, rec)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("read records: %w", err)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].BarangayNm != out[j].BarangayNm {
			return out[i].BarangayNm < out[j].BarangayNm
		}
		return out[i].SortName < out[j].SortName
	})
	return out, nil
}

func fullName(r fullRecord) string {
	name := r.Last + ", " + r.First
	if r.Middle != "" {
		name += " " + r.Middle
	}
	if r.Suffix != "" {
		name += " " + r.Suffix
	}
	return name
}

// sheetWriter writes a header row and data rows to one sheet.
type sheetWriter struct {
	book  *excelize.File
	name  string
	row   int
	money int
}

func newSheet(book *excelize.File, name string, headers []string, first bool) *sheetWriter {
	if first {
		_ = book.SetSheetName("Sheet1", name)
	} else {
		_, _ = book.NewSheet(name)
	}
	s := &sheetWriter{book: book, name: name, row: 1}
	style, _ := book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Color: "FFFFFF"},
		Fill: excelize.Fill{Type: "pattern", Color: []string{"1F6B5E"}, Pattern: 1}})
	s.money, _ = book.NewStyle(&excelize.Style{NumFmt: 4})
	values := make([]any, len(headers))
	for i, h := range headers {
		values[i] = h
	}
	s.add(values...)
	last, _ := excelize.CoordinatesToCellName(len(headers), 1)
	_ = book.SetCellStyle(name, "A1", last, style)
	lastCol, _ := excelize.ColumnNumberToName(len(headers))
	_ = book.SetColWidth(name, "A", lastCol, 18)
	_ = book.SetPanes(name, &excelize.Panes{Freeze: true, YSplit: 1, TopLeftCell: "A2", ActivePane: "bottomLeft"})
	return s
}

func (s *sheetWriter) add(values ...any) {
	cell, _ := excelize.CoordinatesToCellName(1, s.row)
	_ = s.book.SetSheetRow(s.name, cell, &values)
	s.row++
}

func (s *sheetWriter) moneyColumns(cols ...int) {
	for _, c := range cols {
		top, _ := excelize.CoordinatesToCellName(c, 2)
		bottom, _ := excelize.CoordinatesToCellName(c, max(2, s.row-1))
		_ = s.book.SetCellStyle(s.name, top, bottom, s.money)
	}
}

func dateText(t *time.Time) string {
	if t == nil {
		return ""
	}
	return t.In(audit.Manila).Format("2006-01-02")
}

func decimalFloat(value string) float64 {
	d, ok := new(inf.Dec).SetString(value)
	if !ok {
		return 0
	}
	var f float64
	_, _ = fmt.Sscan(d.String(), &f)
	return f
}

// Export handles GET /api/v1/exports/{type}?quarter=&status=.
// PROXY_REGISTRY is a restricted export (full representative details) and is
// role-checked by the router; every export is recorded as a batch job and audited.
func (h *Handler) Export(w http.ResponseWriter, r *http.Request) {
	extendDeadlines(w, 5*time.Minute)
	reportType := strings.ToUpper(r.PathValue("type"))
	if reportType == "" { // literal route /exports/proxy_registry
		reportType = strings.ToUpper(r.URL.Path[strings.LastIndex(r.URL.Path, "/")+1:])
	}
	quarter := r.URL.Query().Get("quarter")
	if quarter == "" {
		quarter = beneficiary.YearQuarter(time.Now())
	}
	if !quarterPattern.MatchString(quarter) {
		httpx.Error(w, http.StatusBadRequest, "quarter must look like 2026-Q4")
		return
	}
	actor := actorOf(r)
	if reportType == ReportProxyRegistry && !auth.IsStaffRole(actor.Role) {
		httpx.Error(w, http.StatusForbidden, "insufficient permissions")
		return
	}

	book := excelize.NewFile()
	defer book.Close()
	stamp := time.Now().In(audit.Manila).Format("2006-01-02")
	var (
		fileName string
		summary  string
		err      error
	)
	switch reportType {
	case ReportMasterlist:
		fileName = "Masterlist_" + stamp + ".xlsx"
		summary, err = h.exportMasterlist(r.Context(), book, r.URL.Query().Get("status"))
	case ReportQuarterly:
		fileName = "Quarterly_Report_" + quarter + ".xlsx"
		summary, err = h.exportQuarter(r.Context(), book, quarter, false)
	case ReportLiquidation:
		fileName = "Liquidation_" + quarter + ".xlsx"
		summary, err = h.exportQuarter(r.Context(), book, quarter, true)
	case ReportProxyRegistry:
		fileName = "Proxy_Registry_RESTRICTED_" + stamp + ".xlsx"
		summary, err = h.exportProxies(r.Context(), book)
	default:
		httpx.Error(w, http.StatusNotFound, "unknown report")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "the report could not be generated")
		return
	}

	total := 0
	job := Job{BatchID: gocql.TimeUUID().String(), JobType: JobExport, ReportType: &reportType, FileName: fileName,
		Status: StatusCompleted, CreatedAt: time.Now().UTC(), Summary: &summary, TotalRows: &total}
	_ = h.saveJob(r.Context(), job, actor.UUID(), nil)
	h.audit.MustRecord(r.Context(), audit.Event{ActorID: actor.UUID(), ActorRole: string(actor.Role),
		Action: "EXPORT_" + reportType, EntityType: "export", EntityID: job.BatchID, IPAddress: httpx.ClientIP(r),
		After: map[string]any{"file_name": fileName, "quarter": quarter, "summary": summary}})
	writeWorkbook(w, book, fileName)
}

func (h *Handler) exportMasterlist(ctx context.Context, book *excelize.File, status string) (string, error) {
	records, err := h.allRecords(ctx)
	if err != nil {
		return "", err
	}
	sheet := newSheet(book, "Masterlist", []string{"OSCA ID", "Last Name", "First Name", "Middle Name", "Suffix",
		"Birth Date", "Age", "Sex", "Civil Status", "Barangay", "NCSC Reg No", "Status", "Payout Hold", "Last Claim"}, true)
	count := 0
	now := time.Now()
	for _, rec := range records {
		if status != "" && rec.Status != status {
			continue
		}
		age := ""
		if rec.BirthDate != nil {
			age = fmt.Sprint(beneficiary.AgeOn(*rec.BirthDate, now))
		}
		hold := ""
		if rec.PayoutHold {
			hold = "YES"
		}
		sheet.add(rec.OSCAID, rec.Last, rec.First, rec.Middle, rec.Suffix, dateText(rec.BirthDate), age, rec.Sex,
			rec.CivilStatus, rec.BarangayNm, rec.NCSC, rec.Status, hold, dateText(rec.LastClaimAt))
		count++
	}
	return fmt.Sprintf("%d records", count), nil
}

// exportQuarter builds the quarterly payroll (liquidation=false) or the
// liquidation report: disbursed vs. unclaimed per published schedule.
func (h *Handler) exportQuarter(ctx context.Context, book *excelize.File, quarter string, liquidation bool) (string, error) {
	schedules, err := h.payouts.ListQuarter(ctx, quarter)
	if err != nil {
		return "", err
	}
	records, err := h.allRecords(ctx)
	if err != nil {
		return "", err
	}
	now := time.Now()
	eligibleByBarangay := map[string][]fullRecord{}
	for _, rec := range records {
		if beneficiary.IsPayoutEligible(rec.Status, rec.BirthDate, rec.PayoutHold, now) {
			eligibleByBarangay[rec.Barangay] = append(eligibleByBarangay[rec.Barangay], rec)
		}
	}

	title := "Quarterly Summary"
	headers := []string{"Payout Date", "Time", "Venue", "Barangays", "Amount Each", "Eligible", "Total Amount",
		"Claimed (Self)", "Claimed (Proxy)", "Unclaimed"}
	if liquidation {
		title = "Liquidation"
		headers = []string{"Payout Date", "Venue", "Barangays", "Amount Each", "Eligible", "Disbursed (Count)",
			"Disbursed (Amount)", "Unclaimed (Count)", "Unclaimed (Amount)"}
	}
	summarySheet := newSheet(book, title, headers, true)
	detailName := "Payroll"
	if liquidation {
		detailName = "Unclaimed"
	}
	detail := newSheet(book, detailName, []string{"Payout Date", "OSCA ID", "Name", "Barangay", "Amount",
		"Claim Status", "Method", "Claimed At"}, false)

	var totalDisbursed, totalUnclaimed float64
	published := 0
	for _, s := range schedules {
		if s.Status != string(schema.PayoutSchedulePublished) {
			continue
		}
		published++
		id := mustUUID(s.ScheduleID)
		claims, err := h.payouts.Claims(ctx, id)
		if err != nil {
			return "", err
		}
		amount := decimalFloat(s.Amount)
		var names []string
		eligible, self, rep := 0, 0, 0
		for _, code := range s.BarangayCodes {
			list := eligibleByBarangay[code]
			if len(list) > 0 {
				names = append(names, list[0].BarangayNm)
			} else {
				names = append(names, code)
			}
			for _, rec := range list {
				eligible++
				claim, claimed := claims[rec.ID]
				status, method, at := "UNCLAIMED", "", ""
				if claimed {
					status, method, at = "CLAIMED", claim.Method, claim.RecordedAt.In(audit.Manila).Format("2006-01-02 15:04")
					if claim.Method == payout.MethodRepresentative {
						rep++
					} else {
						self++
					}
				}
				if !liquidation || !claimed {
					detail.add(s.PayoutDate, rec.OSCAID, fullName(rec), rec.BarangayNm, amount, status, method, at)
				}
			}
		}
		claimedCount := self + rep
		unclaimed := eligible - claimedCount
		if liquidation {
			disbursed, left := float64(claimedCount)*amount, float64(unclaimed)*amount
			totalDisbursed += disbursed
			totalUnclaimed += left
			summarySheet.add(s.PayoutDate, s.VenueName, strings.Join(names, ", "), amount, eligible, claimedCount,
				disbursed, unclaimed, left)
		} else {
			summarySheet.add(s.PayoutDate, s.PayoutTime, s.VenueName, strings.Join(names, ", "), amount, eligible,
				float64(eligible)*amount, self, rep, unclaimed)
		}
	}
	if liquidation {
		summarySheet.add("TOTAL", "", "", "", "", "", totalDisbursed, "", totalUnclaimed)
		summarySheet.moneyColumns(4, 7, 9)
		detail.moneyColumns(5)
		return fmt.Sprintf("%s · %d schedules · ₱%.2f disbursed", quarter, published, totalDisbursed), nil
	}
	summarySheet.moneyColumns(5, 7)
	detail.moneyColumns(5)
	return fmt.Sprintf("%s · %d schedules", quarter, published), nil
}

func (h *Handler) exportProxies(ctx context.Context, book *excelize.File) (string, error) {
	entries, err := h.proxies.All(ctx, "")
	if err != nil {
		return "", err
	}
	sheet := newSheet(book, "Proxy Registry", []string{"Beneficiary", "OSCA ID", "Barangay", "Condition", "Home Visit",
		"Representative", "Relationship", "ID (last 4)", "Letter", "ID", "Medical", "OSCA ID copy", "Proof of relationship",
		"Proof of life", "Photo with senior", "Whole-body picture", "Barangay certification", "Verification", "Source", "Relationship check"}, true)
	for _, e := range entries {
		homeVisit := ""
		if e.HomeVisit {
			homeVisit = "YES"
		}
		check := "2nd degree"
		if e.RelationshipDegree != proxy.DegreeSecond {
			check = "Flagged: staff decide"
		}
		sheet.add(e.BeneficiaryName, strOr(e.OSCAID, ""), strOr(e.BarangayName, ""), strOr(e.BeneficiaryCondition, ""),
			homeVisit, e.RepName, strOr(e.Relationship, ""), e.IDMasked, e.DocLetter, e.DocID, e.DocMed,
			notRecorded(e.DocOSCAID), notRecorded(e.DocRelationship), notRecorded(e.DocLife), notRecorded(e.DocPhoto),
			notRecorded(e.DocBodyPhoto), notRecorded(e.DocBarangay),
			e.VerificationStatus, e.Source, check)
	}
	_, _ = book.NewSheet("Notice")
	_ = book.SetCellValue("Notice", "A1", "RESTRICTED: contains representative details. Handle under the Data Privacy Act of 2012. This export was audit-logged.")
	return fmt.Sprintf("%d representatives", len(entries)), nil
}

// notRecorded labels a document check that older registrations never recorded.
func notRecorded(status string) string {
	if status == "" {
		return "NOT RECORDED"
	}
	return status
}
