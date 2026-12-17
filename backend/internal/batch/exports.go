package batch

import (
	"context"
	"fmt"
	"math"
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
	CreatedAt   *time.Time
	Archive     string // archive reason
}

// allRecords reads every record (paged full scan of the source table) sorted
// by barangay, then name.
func (h *Handler) allRecords(ctx context.Context) ([]fullRecord, error) {
	iter := h.session.Query(`SELECT beneficiary_id, osca_id, last_name, first_name, middle_name, suffix, birth_date,
 sex, civil_status, barangay_code, barangay_name, ncsc_reg_no, record_status, payout_hold, last_claim_at, sort_name,
 created_at, archive_reason
 FROM beneficiaries_by_id`).WithContext(ctx).PageSize(1000).Iter()
	var out []fullRecord
	for {
		var (
			rec                                           fullRecord
			osca, last, first, middle, suffix, sex, civil *string
			brgy, brgyName, ncsc, sortName, archive       *string
			hold                                          *bool
		)
		if !iter.Scan(&rec.ID, &osca, &last, &first, &middle, &suffix, &rec.BirthDate, &sex, &civil, &brgy,
			&brgyName, &ncsc, &rec.Status, &hold, &rec.LastClaimAt, &sortName, &rec.CreatedAt, &archive) {
			break
		}
		rec.Archive = strOr(archive, "")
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
		summary, err = h.exportMasterlist(r.Context(), book, quarter, r.URL.Query().Get("status"))
	case ReportQuarterly:
		fileName = "Quarterly_Report_" + quarter + ".xlsx"
		summary, err = h.exportQuarter(r.Context(), book, quarter, false)
	case ReportLiquidation:
		fileName = "Liquidation_" + quarter + ".xlsx"
		summary, err = h.exportQuarter(r.Context(), book, quarter, true)
	case ReportProxyRegistry:
		fileName = "Proxy_Registry_RESTRICTED_" + stamp + ".xlsx"
		summary, err = h.exportProxies(r.Context(), book, quarter)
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

// humanize turns SEVERELY_ILL into "Severely ill".
func humanize(code string) string {
	if code == "" {
		return ""
	}
	text := strings.ToLower(strings.ReplaceAll(code, "_", " "))
	return strings.ToUpper(text[:1]) + text[1:]
}

// pensionerStatus is the social-pension standing of a record.
func pensionerStatus(rec fullRecord, now time.Time) string {
	if beneficiary.IsPayoutEligible(rec.Status, rec.BirthDate, rec.PayoutHold, now) {
		return "Social pensioner"
	}
	switch schema.BeneficiaryStatus(rec.Status) {
	case schema.BeneficiaryActive, schema.BeneficiaryVerified, schema.BeneficiaryBedriddenProxy:
		if rec.PayoutHold {
			return "On hold"
		}
		return "Not yet eligible (below 60)"
	case schema.BeneficiaryPendingVerification:
		return "Pending verification"
	case schema.BeneficiaryForReview:
		return "For review"
	}
	return humanize(rec.Status)
}

// conditionsByBeneficiary maps each senior with a registered representative
// to the condition recorded with it (Bedridden, Severely ill, ...).
func (h *Handler) conditionsByBeneficiary(ctx context.Context) (map[string]proxy.Entry, error) {
	entries, err := h.proxies.All(ctx, "")
	if err != nil {
		return nil, err
	}
	out := map[string]proxy.Entry{}
	for _, e := range entries {
		out[e.BeneficiaryID] = e
	}
	return out, nil
}

// exportMasterlist: MASTERLIST OF REGISTERED SENIOR CITIZENS.
// PhilSys / PSN and purok / street are not recorded in the system yet, so
// those columns are left blank for the office to fill in.
func (h *Handler) exportMasterlist(ctx context.Context, book *excelize.File, quarter, status string) (string, error) {
	records, err := h.allRecords(ctx)
	if err != nil {
		return "", err
	}
	reps, err := h.conditionsByBeneficiary(ctx)
	if err != nil {
		return "", err
	}
	sheet := newReport(book, newStyles(book), "Masterlist", "MASTERLIST OF REGISTERED SENIOR CITIZENS",
		quarterLabel(quarter), []column{
			{"SEQ. NO.", 6, false}, {"OSCA ID NO.", 15, false}, {"PHILSYS / PSN", 15, false},
			{"LAST NAME", 15, false}, {"FIRST NAME", 15, false}, {"MIDDLE NAME", 13, false}, {"EXT.", 6, false},
			{"SEX", 6, false}, {"DATE OF BIRTH (MM/DD/YYYY)", 13, false}, {"AGE", 6, false},
			{"PUROK / STREET", 14, false}, {"BARANGAY", 15, false}, {"HEALTH / MOBILITY STATUS", 15, false},
			{"PENSIONER STATUS", 16, false}, {"DATE REGISTERED", 12, false}, {"REMARKS", 24, false},
		}, true)
	count := 0
	now := time.Now()
	for _, rec := range records {
		if status != "" && rec.Status != status {
			continue
		}
		count++
		age := ""
		if rec.BirthDate != nil {
			age = fmt.Sprint(beneficiary.AgeOn(*rec.BirthDate, now))
		}
		health := ""
		if e, ok := reps[rec.ID.String()]; ok {
			health = humanize(strOr(e.BeneficiaryCondition, ""))
		}
		if health == "" && rec.Status == string(schema.BeneficiaryBedriddenProxy) {
			health = "Bedridden"
		}
		var remarks []string
		if rec.PayoutHold {
			remarks = append(remarks, "Payout on hold")
		}
		if rec.Archive != "" {
			remarks = append(remarks, rec.Archive)
		}
		if rec.NCSC != "" {
			remarks = append(remarks, "NCSC Reg. No. "+rec.NCSC)
		}
		var registered *time.Time
		if rec.CreatedAt != nil {
			local := rec.CreatedAt.In(audit.Manila)
			registered = &local
		}
		sheet.add(count, rec.OSCAID, "", rec.Last, rec.First, rec.Middle, rec.Suffix, rec.Sex, usDate(rec.BirthDate), age,
			"", rec.BarangayNm, health, pensionerStatus(rec, now), usDate(registered), strings.Join(remarks, "; "))
	}
	if count == 0 {
		sheet.emptyNote("No records.")
	}
	sheet.signatures()
	return fmt.Sprintf("%d records", count), nil
}

// claimRow is one senior on one published payout schedule.
type claimRow struct {
	schedule payout.Schedule
	rec      fullRecord
	amount   float64
	claim    payout.Claim
	claimed  bool
}

// quarterRows lists every payout-eligible senior of every published schedule
// of the quarter, with their claim, plus the published schedules.
func (h *Handler) quarterRows(ctx context.Context, quarter string) ([]claimRow, []payout.Schedule, error) {
	schedules, err := h.payouts.ListQuarter(ctx, quarter)
	if err != nil {
		return nil, nil, err
	}
	records, err := h.allRecords(ctx)
	if err != nil {
		return nil, nil, err
	}
	now := time.Now()
	eligibleByBarangay := map[string][]fullRecord{}
	for _, rec := range records {
		if beneficiary.IsPayoutEligible(rec.Status, rec.BirthDate, rec.PayoutHold, now) {
			eligibleByBarangay[rec.Barangay] = append(eligibleByBarangay[rec.Barangay], rec)
		}
	}
	var rows []claimRow
	var published []payout.Schedule
	for _, s := range schedules {
		if s.Status != string(schema.PayoutSchedulePublished) {
			continue
		}
		published = append(published, s)
		claims, err := h.payouts.Claims(ctx, mustUUID(s.ScheduleID))
		if err != nil {
			return nil, nil, err
		}
		amount := decimalFloat(s.Amount)
		for _, code := range s.BarangayCodes {
			for _, rec := range eligibleByBarangay[code] {
				claim, claimed := claims[rec.ID]
				rows = append(rows, claimRow{schedule: s, rec: rec, amount: amount, claim: claim, claimed: claimed})
			}
		}
	}
	return rows, published, nil
}

// repName is the name of a representative, revoked ones included ("" if unknown).
func (h *Handler) repName(ctx context.Context, bid gocql.UUID, rid string) string {
	id, err := gocql.ParseUUID(rid)
	if err != nil {
		return ""
	}
	var name *string
	_ = h.session.Query(`SELECT rep_name FROM representatives_by_beneficiary WHERE beneficiary_id = ? AND rep_id = ?`,
		bid, id).WithContext(ctx).Scan(&name)
	return strOr(name, "")
}

// staffName is the full name of an OSCA staff account ("" if unknown).
func (h *Handler) staffName(ctx context.Context, cache map[string]string, id string) string {
	if id == "" {
		return ""
	}
	if name, ok := cache[id]; ok {
		return name
	}
	uid, err := gocql.ParseUUID(id)
	if err != nil {
		return ""
	}
	var name *string
	_ = h.session.Query(`SELECT full_name FROM users_by_id WHERE user_id = ?`, uid).WithContext(ctx).Scan(&name)
	cache[id] = strOr(name, "")
	return cache[id]
}

// round2 rounds money to centavos.
func round2(v float64) float64 { return math.Round(v*100) / 100 }

// exportQuarter builds the social pension payroll (liquidation=false) or the
// cash disbursement & liquidation report: one row per eligible senior per
// published payout schedule of the quarter, with a schedule summary sheet.
func (h *Handler) exportQuarter(ctx context.Context, book *excelize.File, quarter string, liquidation bool) (string, error) {
	rows, schedules, err := h.quarterRows(ctx, quarter)
	if err != nil {
		return "", err
	}
	reps, err := h.conditionsByBeneficiary(ctx)
	if err != nil {
		return "", err
	}
	styles := newStyles(book)
	if liquidation {
		summary := h.liquidationSheet(ctx, book, styles, quarter, rows)
		h.scheduleSummary(book, styles, quarter, schedules, rows)
		return summary, nil
	}

	sheet := newReport(book, styles, "Payroll", "SOCIAL PENSION PAYROLL MASTERLIST", quarterLabel(quarter), []column{
		{"NO.", 6, false}, {"OSCA ID NO.", 15, false}, {"FULL NAME (Last, First, Middle)", 28, false},
		{"BARANGAY", 14, false}, {"BIRTHDATE", 11, false}, {"AGE", 6, false}, {"SEX", 6, false},
		{"PERIOD COVERED", 18, false}, {"MONTHLY RATE", 12, true}, {"TOTAL AMOUNT DUE", 13, true},
		{"CLAIM MODE", 13, false}, {"NAME OF REPRESENTATIVE (If Bedridden)", 22, false},
		{"SIGNATURE / THUMBMARK", 24, false}, {"DATE PAID", 12, false},
	}, true)
	now := time.Now()
	for i, row := range rows {
		age := ""
		if row.rec.BirthDate != nil {
			age = fmt.Sprint(beneficiary.AgeOn(*row.rec.BirthDate, now))
		}
		mode, rep := "Self", ""
		if e, ok := reps[row.rec.ID.String()]; ok && e.VerificationStatus == proxy.Verified {
			mode, rep = "Representative", e.RepName
		}
		if row.claimed && row.claim.Method == payout.MethodRepresentative {
			mode = "Representative"
			if row.claim.RepID != nil {
				if name := h.repName(ctx, row.rec.ID, *row.claim.RepID); name != "" {
					rep = name
				}
			}
		}
		// Signature / thumbmark and date paid stay blank for the payout signing.
		sheet.add(i+1, row.rec.OSCAID, fullName(row.rec), row.rec.BarangayNm, usDate(row.rec.BirthDate), age,
			row.rec.Sex, quarterMonths(quarter), round2(row.amount/3), row.amount, mode, rep, "", "")
	}
	if len(rows) == 0 {
		sheet.emptyNote("No published payout schedule for this quarter.")
	}
	sheet.rowHeight(32) // room for wet signatures and thumbmarks
	sheet.total("GRAND TOTAL", 9, 10)
	sheet.signatures()
	h.scheduleSummary(book, styles, quarter, schedules, rows)
	return fmt.Sprintf("%s · %d schedules · %d payees", quarter, len(schedules), len(rows)), nil
}

func (h *Handler) liquidationSheet(ctx context.Context, book *excelize.File, styles reportStyles, quarter string,
	rows []claimRow) string {
	sheet := newReport(book, styles, "Liquidation", "CASH DISBURSEMENT & LIQUIDATION REPORT (DISBURSED VS. UNCLAIMED)",
		quarterLabel(quarter), []column{
			{"NO.", 6, false}, {"OSCA ID NO.", 15, false}, {"BENEFICIARY NAME", 28, false}, {"BARANGAY", 14, false},
			{"AMOUNT ALLOCATED", 13, true}, {"DISBURSEMENT STATUS", 13, false}, {"AMOUNT DISBURSED", 13, true},
			{"AMOUNT UNCLAIMED", 13, true}, {"DATE CLAIMED", 12, false}, {"RECEIVED BY", 24, false},
			{"REASON FOR UNCLAIMED / REMARKS", 28, false},
		}, true)
	today := time.Now().In(audit.Manila).Format("2006-01-02")
	var paid, unpaid int
	var disbursed, unclaimed float64
	for i, row := range rows {
		status, out, left, at, by, reason := "UNCLAIMED", 0.0, row.amount, "", "", ""
		if row.claimed {
			paid++
			status, out, left = "DISBURSED", row.amount, 0
			recorded := row.claim.RecordedAt.In(audit.Manila)
			at = usDate(&recorded)
			by = fullName(row.rec) + " (self)"
			if row.claim.Method == payout.MethodRepresentative {
				by = "Representative"
				if row.claim.RepID != nil {
					if name := h.repName(ctx, row.rec.ID, *row.claim.RepID); name != "" {
						by = name + " (representative)"
					}
				}
			}
		} else {
			unpaid++
			reason = "Did not claim on the payout date"
			if row.schedule.PayoutDate > today {
				reason = "Payout not yet held (" + row.schedule.PayoutDate + ")"
			}
		}
		disbursed += out
		unclaimed += left
		sheet.add(i+1, row.rec.OSCAID, fullName(row.rec), row.rec.BarangayNm, row.amount, status, out, left, at, by, reason)
	}
	if len(rows) == 0 {
		sheet.emptyNote("No published payout schedule for this quarter.")
	}
	sheet.total("TOTAL", 4, 5, 7, 8)
	sheet.summaryBox("SUMMARY", []summaryItem{
		{"Total Target Beneficiaries", len(rows)},
		{"Total Paid / Disbursed Beneficiaries", paid},
		{"Total Unclaimed Beneficiaries", unpaid},
		{"Total Cash Disbursed (PHP)", round2(disbursed)},
		{"Total Unclaimed Cash for Return to DSWD FO-X (PHP)", round2(unclaimed)},
	})
	sheet.signatures()
	return fmt.Sprintf("%s · %d beneficiaries · ₱%.2f disbursed · ₱%.2f unclaimed", quarter, len(rows), disbursed, unclaimed)
}

// scheduleSummary adds a per-schedule summary sheet (second sheet).
func (h *Handler) scheduleSummary(book *excelize.File, styles reportStyles, quarter string, schedules []payout.Schedule,
	rows []claimRow) {
	sheet := newReport(book, styles, "Schedule Summary", "PAYOUT SCHEDULE SUMMARY", quarterLabel(quarter), []column{
		{"PAYOUT DATE", 12, false}, {"TIME", 9, false}, {"VENUE", 24, false}, {"BARANGAYS", 30, false},
		{"AMOUNT EACH", 12, true}, {"ELIGIBLE", 9, false}, {"TOTAL AMOUNT", 14, true},
		{"CLAIMED (SELF)", 10, false}, {"CLAIMED (REPRESENTATIVE)", 14, false}, {"UNCLAIMED", 10, false},
		{"AMOUNT UNCLAIMED", 14, true},
	}, false)
	for _, s := range schedules {
		eligible, self, rep := 0, 0, 0
		var names []string
		seen := map[string]bool{}
		amount := decimalFloat(s.Amount)
		for _, row := range rows {
			if row.schedule.ScheduleID != s.ScheduleID {
				continue
			}
			eligible++
			if !seen[row.rec.BarangayNm] {
				seen[row.rec.BarangayNm] = true
				names = append(names, row.rec.BarangayNm)
			}
			switch {
			case row.claimed && row.claim.Method == payout.MethodRepresentative:
				rep++
			case row.claimed:
				self++
			}
		}
		left := eligible - self - rep
		date, _ := time.Parse("2006-01-02", s.PayoutDate)
		sheet.add(usDate(&date), s.PayoutTime, s.VenueName, strings.Join(names, ", "), amount, eligible,
			float64(eligible)*amount, self, rep, left, float64(left)*amount)
	}
	if len(schedules) == 0 {
		sheet.emptyNote("No published payout schedule for this quarter.")
	}
	sheet.total("TOTAL", 4, 7, 11)
}

// docShort are short names of OSCA's 8 requirements for the registry export.
var docShort = map[string]string{
	"doc_med": "Medical cert.", "doc_letter": "Auth. letter", "doc_body_photo": "Whole-body photo",
	"doc_photo": "Proof-of-life photo", "doc_osca_id": "OSCA ID", "doc_id": "Rep. ID",
	"doc_relationship": "Proof of relationship", "doc_barangay": "Brgy. cert.",
}

// docsStatus summarizes the 8-item checklist: how many are done (verified or
// not required) and which are still open.
func docsStatus(d proxy.Details) (string, int) {
	values := map[string]string{
		"doc_med": d.DocMed, "doc_letter": d.DocLetter, "doc_body_photo": d.DocBodyPhoto, "doc_photo": d.DocPhoto,
		"doc_osca_id": d.DocOSCAID, "doc_id": d.DocID, "doc_relationship": d.DocRelationship, "doc_barangay": d.DocBarangay,
	}
	done, verified := 0, 0
	var open []string
	for _, req := range proxy.Requirements {
		switch values[req.Key] {
		case proxy.DocVerified:
			done++
			verified++
		case proxy.DocNotRequired:
			done++
		default:
			open = append(open, docShort[req.Key])
		}
	}
	text := fmt.Sprintf("%d of %d complete", done, len(proxy.Requirements))
	if len(open) > 0 {
		text += "; open: " + strings.Join(open, ", ")
	}
	return text, verified
}

// exportProxies: AUTHORIZED REPRESENTATIVES & BEDRIDDEN BENEFICIARIES REGISTRY
// (RESTRICTED). The representative's ID shows only its last 4 characters
// (only those are stored); the export is audit-logged by Export.
func (h *Handler) exportProxies(ctx context.Context, book *excelize.File, quarter string) (string, error) {
	reps, err := h.proxies.AllDetails(ctx)
	if err != nil {
		return "", err
	}
	sheet := newReport(book, newStyles(book), "Proxy Registry",
		"AUTHORIZED REPRESENTATIVES & BEDRIDDEN BENEFICIARIES REGISTRY (RESTRICTED)", quarterLabel(quarter), []column{
			{"REF. NO.", 15, false}, {"OSCA ID NO.", 15, false}, {"SENIOR CITIZEN NAME", 24, false},
			{"BARANGAY", 13, false}, {"CONDITION", 12, false}, {"PROXY FULL NAME", 22, false},
			{"RELATIONSHIP", 12, false}, {"PROXY ID TYPE & NO. (Masked)", 24, false}, {"CONTACT NO.", 13, false},
			{"AUTH. TYPE", 13, false}, {"8-ITEM DOCS STATUS", 30, false}, {"HARDCOPY RECEIVED", 11, false},
			{"HOME VISIT STATUS", 18, false}, {"VALID UNTIL", 14, false}, {"VERIFIED BY (OSCA STAFF)", 20, false},
		}, true)
	names := map[string]string{}
	for _, d := range reps {
		docs, verified := docsStatus(d)
		hardcopy := "NO"
		switch {
		case d.Stage == proxy.StageActive:
			hardcopy = "YES"
		case verified > 0:
			hardcopy = "PARTIAL"
		}
		idText := d.IDMasked
		if t := strOr(d.IDType, ""); t != "" {
			idText = t + " (" + d.IDMasked + ")"
		}
		auth := "Authorization letter"
		if d.LetterIsSPA {
			auth = "SPA"
		}
		visit := "Not needed"
		switch {
		case d.VisitStatus == proxy.VisitDone:
			visit = "Visited & confirmed"
			if d.VisitedOn != nil {
				if t, err := time.Parse("2006-01-02", *d.VisitedOn); err == nil {
					visit += " (" + usDate(&t) + ")"
				}
			}
		case d.VisitStatus == proxy.VisitPending || proxy.NeedsHomeVisit(strOr(d.BeneficiaryCondition, ""), d.HomeVisit):
			visit = "Pending visit"
		}
		valid := "No end date"
		if d.ValidUntil != nil {
			if t, err := time.Parse("2006-01-02", *d.ValidUntil); err == nil {
				valid = usDate(&t)
			}
			switch d.Validity {
			case proxy.ValidityExpired:
				valid += " (Expired)"
			case proxy.ValidityExpiringSoon:
				valid += " (Expiring soon)"
			}
		}
		verifiedBy := ""
		if d.VerifiedBy != nil {
			verifiedBy = h.staffName(ctx, names, *d.VerifiedBy)
		}
		sheet.add(d.ReferenceNo, strOr(d.OSCAID, ""), d.BeneficiaryName, strOr(d.BarangayName, ""),
			humanize(strOr(d.BeneficiaryCondition, "")), d.RepName, humanize(strOr(d.Relationship, "")), idText,
			strOr(d.RepMobile, ""), auth, docs, hardcopy, visit, valid, verifiedBy)
	}
	if len(reps) == 0 {
		sheet.emptyNote("No registered representatives.")
	}
	sheet.row++
	note, _ := excelize.CoordinatesToCellName(1, sheet.row)
	_ = book.SetCellValue(sheet.name, note, "RESTRICTED: contains representative details. Handle under the Data Privacy "+
		"Act of 2012 (RA 10173). ID numbers are masked; this export was recorded in the audit log.")
	sheet.row++
	sheet.signatures()
	return fmt.Sprintf("%d representatives", len(reps)), nil
}
