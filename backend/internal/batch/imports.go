// Package batch implements Excel masterlist imports, report exports and the
// "recent batch jobs" list. Imports follow UPLOAD -> VALIDATE -> PREVIEW ->
// CONFIRM -> PROCESS: nothing is written to the registry before the staff
// member confirms the validated preview.
package batch

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/payout"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/registry"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/gocql/gocql"
	"github.com/xuri/excelize/v2"
)

const (
	maxUploadBytes = 10 << 20
	maxRows        = 20000

	RowValid     = "VALID"
	RowError     = "ERROR"
	RowDuplicate = "DUPLICATE_WARNING"

	JobImport = "IMPORT"
	JobExport = "EXPORT"
)

// Batch statuses (see migration 005).
const (
	StatusValidated  = "VALIDATED"
	StatusProcessing = "PROCESSING"
	StatusCompleted  = "COMPLETED"
	StatusFailed     = "FAILED"
	StatusCancelled  = "CANCELLED"
)

// Columns of the masterlist template, with accepted header spellings.
var columns = []struct {
	Key      string
	Header   string
	Required bool
	Aliases  []string
}{
	{"osca_id", "OSCA ID", true, []string{"osca id", "osca id no", "osca no", "osca number", "osca", "id no", "id number"}},
	{"last_name", "Last Name", true, []string{"last name", "lastname", "surname", "family name", "apelyido"}},
	{"first_name", "First Name", true, []string{"first name", "firstname", "given name", "pangalan"}},
	{"middle_name", "Middle Name", false, []string{"middle name", "middlename", "middle", "mi", "middle initial"}},
	{"suffix", "Suffix", false, []string{"suffix", "ext", "extension", "name extension", "ext name"}},
	{"birth_date", "Birth Date", true, []string{"birth date", "birthdate", "date of birth", "dob", "birthday", "bday"}},
	{"sex", "Sex", false, []string{"sex", "gender"}},
	{"civil_status", "Civil Status", false, []string{"civil status", "civilstatus", "marital status"}},
	{"barangay", "Barangay", true, []string{"barangay", "brgy", "barangay name", "address barangay"}},
	{"ncsc_reg_no", "NCSC Reg No", false, []string{"ncsc", "ncsc reg no", "ncsc registration", "ncsc no", "ncsc rrn"}},
	{"status", "Status", false, []string{"status", "record status", "pension status"}},
}

// Handler serves imports, exports and batch jobs.
type Handler struct {
	session  *gocql.Session
	records  *beneficiary.Repository
	registry *registry.Handler
	review   *review.Service
	payouts  *payout.Repository
	proxies  *proxy.Handler
	audit    *audit.Logger
}

// NewHandler creates the batch endpoints.
func NewHandler(session *gocql.Session, records *beneficiary.Repository, reg *registry.Handler, rev *review.Service,
	payouts *payout.Repository, proxies *proxy.Handler, auditLog *audit.Logger) *Handler {
	return &Handler{session: session, records: records, registry: reg, review: rev, payouts: payouts,
		proxies: proxies, audit: auditLog}
}

func actorOf(r *http.Request) auth.AuthenticatedUser {
	user, _ := auth.AuthenticatedUserFromContext(r.Context())
	return user
}

// Row is one validated masterlist row.
type Row struct {
	RowNumber int                    `json:"row_number"`
	Values    map[string]string      `json:"values"`
	Request   registry.RecordRequest `json:"-"`
	Status    string                 `json:"status"`
	Messages  []string               `json:"messages"`
	Match     *review.Match          `json:"match,omitempty"`
}

func normalizeHeader(value string) string {
	value = strings.ToLower(strings.TrimSpace(value))
	var b strings.Builder
	lastSpace := false
	for _, r := range value {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
			lastSpace = false
		} else if !lastSpace {
			b.WriteRune(' ')
			lastSpace = true
		}
	}
	return strings.TrimSpace(b.String())
}

// parseExcelDate accepts Excel serial numbers and common written formats (month first).
func parseExcelDate(value string) (time.Time, bool) {
	value = strings.TrimSpace(value)
	if value == "" {
		return time.Time{}, false
	}
	if serial, err := strconv.ParseFloat(value, 64); err == nil && serial > 1 && serial < 80000 {
		t, err := excelize.ExcelDateToTime(serial, false)
		if err == nil {
			return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, time.UTC), true
		}
	}
	for _, layout := range []string{"2006-01-02", "01/02/2006", "1/2/2006", "01-02-2006", "1-2-2006",
		"January 2, 2006", "Jan 2, 2006", "January 2 2006", "Jan. 2, 2006", "2006/01/02"} {
		if t, err := time.Parse(layout, value); err == nil {
			return t, true
		}
	}
	return time.Time{}, false
}

var statusAliases = map[string]schema.BeneficiaryStatus{
	"active": schema.BeneficiaryActive, "bedridden": schema.BeneficiaryBedriddenProxy,
	"bedridden proxy": schema.BeneficiaryBedriddenProxy, "proxy": schema.BeneficiaryBedriddenProxy,
	"deceased": schema.BeneficiaryDeceased, "transferred": schema.BeneficiaryTransferred,
	"inactive": schema.BeneficiaryInactive, "verified": schema.BeneficiaryVerified,
	"pending": schema.BeneficiaryPendingVerification, "pending verification": schema.BeneficiaryPendingVerification,
}

func normalizeSex(value string) string {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "m", "male", "lalaki":
		return "MALE"
	case "f", "female", "babae":
		return "FEMALE"
	}
	return strings.ToUpper(strings.TrimSpace(value))
}

// parseWorkbook reads the first sheet and returns rows keyed by column key.
func parseWorkbook(data []byte) ([]map[string]string, []int, []string, error) {
	book, err := excelize.OpenReader(bytes.NewReader(data))
	if err != nil {
		return nil, nil, nil, errors.New("The file is not a valid .xlsx workbook.")
	}
	defer book.Close()
	sheets := book.GetSheetList()
	if len(sheets) == 0 {
		return nil, nil, nil, errors.New("The workbook has no sheets.")
	}
	rows, err := book.GetRows(sheets[0], excelize.Options{RawCellValue: true})
	if err != nil {
		return nil, nil, nil, errors.New("The first sheet could not be read.")
	}

	// Find the header row within the first 10 rows.
	headerIndex, mapping := -1, map[int]string{}
	for i := 0; i < len(rows) && i < 10 && headerIndex < 0; i++ {
		candidate := map[int]string{}
		for col, cell := range rows[i] {
			header := normalizeHeader(cell)
			for _, c := range columns {
				for _, alias := range c.Aliases {
					if header == alias {
						candidate[col] = c.Key
					}
				}
			}
		}
		if len(candidate) >= 3 {
			headerIndex, mapping = i, candidate
		}
	}
	var missing []string
	found := map[string]bool{}
	for _, key := range mapping {
		found[key] = true
	}
	for _, c := range columns {
		if c.Required && !found[c.Key] {
			missing = append(missing, c.Header)
		}
	}
	if headerIndex < 0 || len(missing) > 0 {
		if headerIndex < 0 {
			missing = nil
			for _, c := range columns {
				if c.Required {
					missing = append(missing, c.Header)
				}
			}
		}
		return nil, nil, missing, nil
	}

	var out []map[string]string
	var numbers []int
	for i := headerIndex + 1; i < len(rows); i++ {
		values := map[string]string{}
		empty := true
		for col, key := range mapping {
			if col < len(rows[i]) {
				values[key] = strings.TrimSpace(rows[i][col])
				if values[key] != "" {
					empty = false
				}
			}
		}
		if empty {
			continue
		}
		out = append(out, values)
		numbers = append(numbers, i+1) // spreadsheet row number
		if len(out) > maxRows {
			return nil, nil, nil, fmt.Errorf("The file has more than %d rows. Split it by barangay.", maxRows)
		}
	}
	return out, numbers, nil, nil
}

// validateRows checks every row and flags possible duplicates (in the file and in the registry).
func (h *Handler) validateRows(ctx context.Context, raw []map[string]string, numbers []int) []Row {
	rows := make([]Row, len(raw))
	seenOSCA := map[string]int{}
	byBirthDate := map[string][]int{}

	for i, values := range raw {
		row := Row{RowNumber: numbers[i], Values: values, Status: RowValid, Messages: []string{}}
		req := registry.RecordRequest{
			OSCAID: values["osca_id"], LastName: values["last_name"], FirstName: values["first_name"],
			MiddleName: values["middle_name"], Suffix: values["suffix"], Sex: normalizeSex(values["sex"]),
			CivilStatus: strings.ToUpper(strings.TrimSpace(values["civil_status"])), NCSCRegNo: values["ncsc_reg_no"],
		}
		if birth, ok := parseExcelDate(values["birth_date"]); ok {
			req.BirthDate = birth.Format("2006-01-02")
		} else {
			req.BirthDate = values["birth_date"]
		}
		if b, ok := h.registry.MatchBarangay(ctx, values["barangay"]); ok {
			req.BarangayCode = b.Code
		}
		if status := strings.TrimSpace(values["status"]); status != "" {
			if mapped, ok := statusAliases[normalizeHeader(status)]; ok {
				req.Status = string(mapped)
			} else {
				row.Messages = append(row.Messages, "Unknown status \""+status+"\".")
			}
		}
		record, errs := h.registry.Validate(ctx, req)
		for field, message := range errs {
			if field == "barangay_code" && values["barangay"] != "" {
				message = "Barangay \"" + values["barangay"] + "\" is not a barangay of Oroquieta City."
			}
			row.Messages = append(row.Messages, message)
		}
		oscaID := registry.NormalizeOSCAID(req.OSCAID)
		if oscaID != "" {
			if first, dup := seenOSCA[oscaID]; dup {
				row.Messages = append(row.Messages, fmt.Sprintf("OSCA ID repeats row %d of this file.", first))
			} else {
				seenOSCA[oscaID] = row.RowNumber
			}
			if _, err := h.records.GetByOSCAID(ctx, oscaID); err == nil {
				row.Messages = append(row.Messages, "OSCA ID "+oscaID+" is already registered.")
			}
		}
		sort.Strings(row.Messages)
		if len(row.Messages) > 0 {
			row.Status = RowError
		} else {
			req.Status = string(record.RecordStatus)
			row.Request = req
			if matches, _, err := h.review.FindDuplicates(ctx, review.PersonOf(record), nil); err == nil && len(matches) > 0 {
				best := matches[0]
				for _, m := range matches {
					if m.Score > best.Score {
						best = m
					}
				}
				row.Status, row.Match = RowDuplicate, &best
				row.Messages = append(row.Messages, fmt.Sprintf("Possible duplicate of %s (%d%% match).",
					strOr(best.OSCAID, "an existing record"), best.Score))
			}
			byBirthDate[req.BirthDate] = append(byBirthDate[req.BirthDate], i)
		}
		rows[i] = row
	}

	// Duplicates inside the file: compare rows sharing a birth date.
	for _, group := range byBirthDate {
		for x := 0; x < len(group); x++ {
			for y := x + 1; y < len(group); y++ {
				a, b := &rows[group[x]], &rows[group[y]]
				score := review.MatchScore(personOfRequest(a.Request), personOfRequest(b.Request))
				if score >= 80 && b.Status == RowValid {
					b.Status = RowDuplicate
					b.Messages = append(b.Messages, fmt.Sprintf("Possible duplicate of row %d in this file (%d%% match).",
						a.RowNumber, score))
				}
			}
		}
	}
	return rows
}

func personOfRequest(req registry.RecordRequest) review.Person {
	p := review.Person{FirstName: req.FirstName, MiddleName: req.MiddleName, LastName: req.LastName,
		BarangayCode: req.BarangayCode}
	if t, err := time.Parse("2006-01-02", req.BirthDate); err == nil {
		p.BirthDate = &t
	}
	return p
}

func strOr(p *string, fallback string) string {
	if p == nil || *p == "" {
		return fallback
	}
	return *p
}

// Job is a batch job (import or export) for the recent jobs list.
type Job struct {
	BatchID    string    `json:"batch_id"`
	JobType    string    `json:"job_type"`
	ReportType *string   `json:"report_type,omitempty"`
	FileName   string    `json:"file_name"`
	Status     string    `json:"status"`
	Summary    *string   `json:"summary,omitempty"`
	CreatedAt  time.Time `json:"created_at"`
	TotalRows  *int      `json:"total_rows,omitempty"`
	ValidRows  *int      `json:"valid_rows,omitempty"`
	ErrorRows  *int      `json:"error_rows,omitempty"`
	DupRows    *int      `json:"duplicate_rows,omitempty"`
}

func monthBucket(t time.Time) string { return t.In(audit.Manila).Format("2006-01") }

func (h *Handler) saveJob(ctx context.Context, job Job, createdBy gocql.UUID, fileHash *string) error {
	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`INSERT INTO import_batches_by_id (batch_id, file_name, file_hash, status, total_rows, valid_rows,
 error_rows, duplicate_rows, created_by, created_at, job_type, report_type, summary) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		mustUUID(job.BatchID), job.FileName, fileHash, job.Status, job.TotalRows, job.ValidRows, job.ErrorRows,
		job.DupRows, createdBy, job.CreatedAt, job.JobType, job.ReportType, job.Summary)
	batch.Query(`INSERT INTO import_batches_by_month (month_bucket, created_at, batch_id, file_name, status, job_type,
 report_type, summary, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`, monthBucket(job.CreatedAt), job.CreatedAt,
		mustUUID(job.BatchID), job.FileName, job.Status, job.JobType, job.ReportType, job.Summary, createdBy)
	return h.session.ExecuteBatch(batch)
}

func mustUUID(value string) gocql.UUID {
	id, _ := gocql.ParseUUID(value)
	return id
}

func (h *Handler) loadJob(ctx context.Context, id gocql.UUID) (*Job, gocql.UUID, *string, error) {
	var (
		job       Job
		bid       gocql.UUID
		createdBy gocql.UUID
		jobType   *string
		fileHash  *string
	)
	err := h.session.Query(`SELECT batch_id, file_name, status, total_rows, valid_rows, error_rows, duplicate_rows,
 created_by, created_at, job_type, report_type, summary, file_hash FROM import_batches_by_id WHERE batch_id = ?`, id).
		WithContext(ctx).Scan(&bid, &job.FileName, &job.Status, &job.TotalRows, &job.ValidRows, &job.ErrorRows,
		&job.DupRows, &createdBy, &job.CreatedAt, &jobType, &job.ReportType, &job.Summary, &fileHash)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, createdBy, nil, errors.New("not found")
	}
	if err != nil {
		return nil, createdBy, nil, err
	}
	job.BatchID, job.JobType = bid.String(), strOr(jobType, JobImport)
	return &job, createdBy, fileHash, nil
}

func (h *Handler) setJobStatus(ctx context.Context, job *Job, status string, summary *string) {
	job.Status, job.Summary = status, summary
	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`UPDATE import_batches_by_id SET status = ?, summary = ?, completed_at = ? WHERE batch_id = ?`,
		status, summary, time.Now().UTC(), mustUUID(job.BatchID))
	batch.Query(`UPDATE import_batches_by_month SET status = ?, summary = ? WHERE month_bucket = ? AND created_at = ? AND batch_id = ?`,
		status, summary, monthBucket(job.CreatedAt), job.CreatedAt, mustUUID(job.BatchID))
	if err := h.session.ExecuteBatch(batch); err != nil {
		log.Printf("batch: update job status: %v", err)
	}
}

// Upload handles POST /api/v1/imports (multipart field "file"). It validates and
// stores a preview; no beneficiary record is created yet.
func (h *Handler) Upload(w http.ResponseWriter, r *http.Request) {
	extendDeadlines(w, 10*time.Minute)
	r.Body = http.MaxBytesReader(w, r.Body, maxUploadBytes+1<<20)
	if err := r.ParseMultipartForm(maxUploadBytes); err != nil {
		httpx.Error(w, http.StatusRequestEntityTooLarge, "The file must be an .xlsx file of at most 10 MB.")
		return
	}
	file, header, err := r.FormFile("file")
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "Choose a .xlsx file to import.")
		return
	}
	defer file.Close()
	name := filepath.Base(header.Filename)
	if !strings.EqualFold(filepath.Ext(name), ".xlsx") {
		httpx.Error(w, http.StatusBadRequest, "Only .xlsx files can be imported. Save the masterlist as Excel Workbook (.xlsx).")
		return
	}
	data, err := io.ReadAll(io.LimitReader(file, maxUploadBytes+1))
	if err != nil || len(data) > maxUploadBytes {
		httpx.Error(w, http.StatusRequestEntityTooLarge, "The file must be at most 10 MB.")
		return
	}
	sum := sha256.Sum256(data)
	hash := hex.EncodeToString(sum[:])

	// The same file cannot be imported twice.
	var previous gocql.UUID
	if err := h.session.Query(`SELECT batch_id FROM import_file_hashes WHERE file_hash = ?`, hash).
		WithContext(r.Context()).Scan(&previous); err == nil {
		if job, _, _, err := h.loadJob(r.Context(), previous); err == nil &&
			(job.Status == StatusCompleted || job.Status == StatusProcessing) {
			httpx.Error(w, http.StatusConflict, "This exact file was already imported on "+
				job.CreatedAt.In(audit.Manila).Format("Jan 2, 2006")+".")
			return
		}
	}

	raw, numbers, missing, err := parseWorkbook(data)
	if err != nil {
		httpx.Error(w, http.StatusUnprocessableEntity, err.Error())
		return
	}
	if len(missing) > 0 {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{
			"error":           "Required columns are missing: " + strings.Join(missing, ", ") + ". Download the template to see the expected headers.",
			"missing_columns": missing,
		})
		return
	}
	if len(raw) == 0 {
		httpx.Error(w, http.StatusUnprocessableEntity, "The sheet has headers but no data rows.")
		return
	}

	rows := h.validateRows(r.Context(), raw, numbers)
	valid, errorsCount, dups := 0, 0, 0
	for _, row := range rows {
		switch row.Status {
		case RowValid:
			valid++
		case RowError:
			errorsCount++
		case RowDuplicate:
			dups++
		}
	}
	actor := actorOf(r)
	total := len(rows)
	summary := fmt.Sprintf("%d valid · %d errors · %d possible duplicates", valid, errorsCount, dups)
	job := Job{BatchID: gocql.TimeUUID().String(), JobType: JobImport, FileName: name, Status: StatusValidated,
		CreatedAt: time.Now().UTC(), TotalRows: &total, ValidRows: &valid, ErrorRows: &errorsCount, DupRows: &dups,
		Summary: &summary}

	batchID := mustUUID(job.BatchID)
	for start := 0; start < len(rows); start += 50 {
		stmts := h.session.NewBatch(gocql.UnloggedBatch).WithContext(r.Context())
		for _, row := range rows[start:min(start+50, len(rows))] {
			rawJSON, _ := json.Marshal(row.Values)
			normalized, _ := json.Marshal(map[string]any{"request": row.Request, "messages": row.Messages, "match": row.Match})
			action := "CREATE"
			if row.Status == RowError {
				action = "SKIP"
			}
			stmts.Query(`INSERT INTO import_rows_by_batch (batch_id, row_number, raw_json, normalized_json, row_status, action)
 VALUES (?, ?, ?, ?, ?, ?)`, batchID, row.RowNumber, string(rawJSON), string(normalized), row.Status, action)
			for i, message := range row.Messages {
				stmts.Query(`INSERT INTO import_errors_by_batch (batch_id, row_number, error_code, field_name, message)
 VALUES (?, ?, ?, ?, ?)`, batchID, row.RowNumber, fmt.Sprintf("%s_%d", row.Status, i), "", message)
			}
		}
		if err := h.session.ExecuteBatch(stmts); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not store the import preview")
			return
		}
	}
	if err := h.session.Query(`INSERT INTO import_file_hashes (file_hash, batch_id, created_at) VALUES (?, ?, ?)`,
		hash, batchID, job.CreatedAt).WithContext(r.Context()).Exec(); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not register the file")
		return
	}
	if err := h.saveJob(r.Context(), job, actor.UUID(), &hash); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not save the import job")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{ActorID: actor.UUID(), ActorRole: string(actor.Role),
		Action: "IMPORT_VALIDATED", EntityType: "import_batch", EntityID: job.BatchID, IPAddress: httpx.ClientIP(r),
		After: map[string]any{"file_name": name, "rows": total, "valid": valid, "errors": errorsCount, "duplicates": dups}})

	problems := []Row{}
	for _, row := range rows {
		if row.Status != RowValid && len(problems) < 200 {
			problems = append(problems, row)
		}
	}
	httpx.JSON(w, http.StatusCreated, map[string]any{"job": job, "problems": problems})
}

func batchID(w http.ResponseWriter, r *http.Request) (gocql.UUID, bool) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid batch ID")
		return id, false
	}
	return id, true
}

type storedRow struct {
	RowNumber int               `json:"row_number"`
	Status    string            `json:"status"`
	Values    map[string]string `json:"values"`
	Messages  []string          `json:"messages"`
	request   registry.RecordRequest
	match     *review.Match
}

func (h *Handler) storedRows(ctx context.Context, id gocql.UUID) ([]storedRow, error) {
	iter := h.session.Query(`SELECT row_number, raw_json, normalized_json, row_status FROM import_rows_by_batch WHERE batch_id = ?`,
		id).WithContext(ctx).Iter()
	var (
		out                 []storedRow
		number              int
		rawJSON, normalized string
		status              string
	)
	for iter.Scan(&number, &rawJSON, &normalized, &status) {
		row := storedRow{RowNumber: number, Status: status}
		_ = json.Unmarshal([]byte(rawJSON), &row.Values)
		var parsed struct {
			Request  registry.RecordRequest `json:"request"`
			Messages []string               `json:"messages"`
			Match    *review.Match          `json:"match"`
		}
		_ = json.Unmarshal([]byte(normalized), &parsed)
		row.request, row.Messages, row.match = parsed.Request, parsed.Messages, parsed.Match
		if row.Messages == nil {
			row.Messages = []string{}
		}
		out = append(out, row)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("read import rows: %w", err)
	}
	return out, nil
}

// Get handles GET /api/v1/imports/{id}?status=&page= (job and preview rows).
func (h *Handler) Get(w http.ResponseWriter, r *http.Request) {
	id, ok := batchID(w, r)
	if !ok {
		return
	}
	job, _, _, err := h.loadJob(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "batch not found")
		return
	}
	rows, err := h.storedRows(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load rows")
		return
	}
	status := r.URL.Query().Get("status")
	filtered := []storedRow{}
	for _, row := range rows {
		if status == "" || row.Status == status {
			filtered = append(filtered, row)
		}
	}
	page, _ := strconv.Atoi(r.URL.Query().Get("page"))
	if page < 1 {
		page = 1
	}
	const size = 50
	start := min((page-1)*size, len(filtered))
	httpx.JSON(w, http.StatusOK, map[string]any{"job": job, "rows": filtered[start:min(start+size, len(filtered))],
		"total": len(filtered), "page": page, "total_pages": (len(filtered) + size - 1) / size})
}

type confirmRequest struct {
	IncludeDuplicates bool `json:"include_duplicates"`
}

// Confirm handles POST /api/v1/imports/{id}/confirm. Records are created in
// the background; the job moves to COMPLETED (poll GET /imports/{id}).
func (h *Handler) Confirm(w http.ResponseWriter, r *http.Request) {
	id, ok := batchID(w, r)
	if !ok {
		return
	}
	var req confirmRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	job, _, _, err := h.loadJob(r.Context(), id)
	if err != nil || job.JobType != JobImport {
		httpx.Error(w, http.StatusNotFound, "import not found")
		return
	}
	applied, err := h.session.Query(`UPDATE import_batches_by_id SET status = ?, confirmed_by = ?, confirmed_at = ?
 WHERE batch_id = ? IF status = ?`, StatusProcessing, actorOf(r).UUID(), time.Now().UTC(), id, StatusValidated).
		WithContext(r.Context()).MapScanCAS(map[string]interface{}{})
	if err != nil || !applied {
		httpx.Error(w, http.StatusConflict, "This import was already confirmed or cancelled.")
		return
	}
	processing := "Creating records…"
	h.setJobStatus(r.Context(), job, StatusProcessing, &processing)

	actor := actorOf(r)
	go h.process(job, actor, req.IncludeDuplicates)
	httpx.JSON(w, http.StatusAccepted, map[string]any{"job": job})
}

func (h *Handler) process(job *Job, actor auth.AuthenticatedUser, includeDuplicates bool) {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Hour)
	defer cancel()
	rows, err := h.storedRows(ctx, mustUUID(job.BatchID))
	if err != nil {
		message := "Could not read the validated rows."
		h.setJobStatus(ctx, job, StatusFailed, &message)
		return
	}
	created, skipped, failed, flagged := 0, 0, 0, 0
	by := actor.UUID()
	for _, row := range rows {
		if row.Status == RowError || (row.Status == RowDuplicate && !includeDuplicates) {
			skipped++
			continue
		}
		record, errs := h.registry.Validate(ctx, row.request)
		if errs != nil {
			failed++
			continue
		}
		record.CreatedBy = &by
		if err := h.records.Create(ctx, record); err != nil {
			failed++
			continue
		}
		created++
		if n, err := h.review.RaiseDuplicateFlags(ctx, record, schema.ReviewSourceImport, actor); err == nil {
			flagged += n
		}
	}
	summary := fmt.Sprintf("%d rows imported · %d skipped", created, skipped)
	if failed > 0 {
		summary += fmt.Sprintf(" · %d failed", failed)
	}
	if flagged > 0 {
		summary += fmt.Sprintf(" · %d flagged", flagged)
	}
	h.setJobStatus(ctx, job, StatusCompleted, &summary)
	h.audit.MustRecord(ctx, audit.Event{ActorID: by, ActorRole: string(actor.Role), Action: "IMPORT_COMPLETED",
		EntityType: "import_batch", EntityID: job.BatchID,
		After: map[string]any{"created": created, "skipped": skipped, "failed": failed, "flagged": flagged}})
}

// Cancel handles POST /api/v1/imports/{id}/cancel (only before confirmation).
func (h *Handler) Cancel(w http.ResponseWriter, r *http.Request) {
	id, ok := batchID(w, r)
	if !ok {
		return
	}
	job, _, hash, err := h.loadJob(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "import not found")
		return
	}
	applied, err := h.session.Query(`UPDATE import_batches_by_id SET status = ? WHERE batch_id = ? IF status = ?`,
		StatusCancelled, id, StatusValidated).WithContext(r.Context()).MapScanCAS(map[string]interface{}{})
	if err != nil || !applied {
		httpx.Error(w, http.StatusConflict, "Only an import that has not been confirmed can be cancelled.")
		return
	}
	message := "Cancelled before import"
	h.setJobStatus(r.Context(), job, StatusCancelled, &message)
	if hash != nil {
		_ = h.session.Query(`DELETE FROM import_file_hashes WHERE file_hash = ?`, *hash).WithContext(r.Context()).Exec()
	}
	actor := actorOf(r)
	h.audit.MustRecord(r.Context(), audit.Event{ActorID: actor.UUID(), ActorRole: string(actor.Role),
		Action: "IMPORT_CANCELLED", EntityType: "import_batch", EntityID: id.String(), IPAddress: httpx.ClientIP(r)})
	httpx.JSON(w, http.StatusOK, map[string]any{"job": job})
}

// Jobs handles GET /api/v1/batch-jobs?limit= (this month and the two before).
func (h *Handler) Jobs(w http.ResponseWriter, r *http.Request) {
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	if limit < 1 || limit > 100 {
		limit = 10
	}
	now := time.Now().In(audit.Manila)
	jobs := []Job{}
	for m := 0; m < 3 && len(jobs) < limit; m++ {
		bucket := time.Date(now.Year(), now.Month()-time.Month(m), 1, 0, 0, 0, 0, audit.Manila).Format("2006-01")
		iter := h.session.Query(`SELECT batch_id, file_name, status, job_type, report_type, summary, created_at
 FROM import_batches_by_month WHERE month_bucket = ? LIMIT ?`, bucket, limit).WithContext(r.Context()).Iter()
		for {
			var (
				job     Job
				id      gocql.UUID
				jobType *string
			)
			if !iter.Scan(&id, &job.FileName, &job.Status, &jobType, &job.ReportType, &job.Summary, &job.CreatedAt) {
				break
			}
			job.BatchID, job.JobType = id.String(), strOr(jobType, JobImport)
			jobs = append(jobs, job)
		}
		if err := iter.Close(); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not load batch jobs")
			return
		}
	}
	if len(jobs) > limit {
		jobs = jobs[:limit]
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"data": jobs})
}

// Template handles GET /api/v1/imports/template (blank masterlist workbook).
func (h *Handler) Template(w http.ResponseWriter, r *http.Request) {
	book := excelize.NewFile()
	defer book.Close()
	sheet := "Masterlist"
	_ = book.SetSheetName("Sheet1", sheet)
	for i, c := range columns {
		cell, _ := excelize.CoordinatesToCellName(i+1, 1)
		_ = book.SetCellValue(sheet, cell, c.Header)
	}
	style, _ := book.NewStyle(&excelize.Style{Font: &excelize.Font{Bold: true, Color: "FFFFFF"},
		Fill: excelize.Fill{Type: "pattern", Color: []string{"1F6B5E"}, Pattern: 1}})
	last, _ := excelize.CoordinatesToCellName(len(columns), 1)
	_ = book.SetCellStyle(sheet, "A1", last, style)
	_ = book.SetColWidth(sheet, "A", "K", 18)
	_, _ = book.NewSheet("Instructions")
	notes := []string{
		"Fill one row per senior citizen on the Masterlist sheet. Do not rename the headers.",
		"Required: OSCA ID, Last Name, First Name, Birth Date, Barangay.",
		"Birth Date: use an Excel date or MM/DD/YYYY (e.g. 03/14/1950). Senior citizens must be 60 or older.",
		"Barangay: the official name, e.g. Poblacion I, Lamac Lower, Taboc Norte.",
		"Sex: Male or Female. Civil Status: Single, Married, Widowed or Separated.",
		"Status (optional): Active, Bedridden, Deceased, Transferred. Blank means Active.",
		"Rows are validated and possible duplicates are flagged before anything is saved.",
	}
	for i, note := range notes {
		_ = book.SetCellValue("Instructions", fmt.Sprintf("A%d", i+1), note)
	}
	_ = book.SetColWidth("Instructions", "A", "A", 110)
	writeWorkbook(w, book, "PhilSenior_Masterlist_Template.xlsx")
}

func writeWorkbook(w http.ResponseWriter, book *excelize.File, name string) {
	w.Header().Set("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	w.Header().Set("Content-Disposition", `attachment; filename="`+name+`"`)
	w.Header().Set("Cache-Control", "no-store")
	if err := book.Write(w); err != nil {
		log.Printf("write workbook: %v", err)
	}
}

// extendDeadlines lifts the server-wide timeouts for one long request
// (large masterlist validation, report generation).
func extendDeadlines(w http.ResponseWriter, d time.Duration) {
	rc := http.NewResponseController(w)
	_ = rc.SetReadDeadline(time.Now().Add(d))
	_ = rc.SetWriteDeadline(time.Now().Add(d))
}
