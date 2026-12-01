// Package registry serves the dashboard's beneficiary records screens.
package registry

import (
	"context"
	"errors"
	"net/http"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/settings"
	"github.com/gocql/gocql"
)

// Allowed values for coded fields.
var (
	Sexes          = []string{"MALE", "FEMALE"}
	CivilStatuses  = []string{"SINGLE", "MARRIED", "WIDOWED", "SEPARATED"}
	oscaIDPattern  = regexp.MustCompile(`^[A-Z0-9][A-Z0-9-]{2,31}$`)
	MinimumAge     = 60
	maximumAge     = 130
	defaultPerPage = 25
)

// Handler serves the registry endpoints.
type Handler struct {
	records  *beneficiary.Repository
	review   *review.Service
	settings *settings.Store
	audit    *audit.Logger

	mu        sync.Mutex
	barangays []beneficiary.Barangay
}

// NewHandler creates the registry endpoints.
func NewHandler(records *beneficiary.Repository, reviewService *review.Service, store *settings.Store,
	auditLog *audit.Logger) *Handler {
	return &Handler{records: records, review: reviewService, settings: store, audit: auditLog}
}

// Barangays returns the cached reference list.
func (h *Handler) Barangays(ctx context.Context) ([]beneficiary.Barangay, error) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if len(h.barangays) > 0 {
		return h.barangays, nil
	}
	list, err := h.records.Barangays(ctx)
	if err != nil {
		return nil, err
	}
	h.barangays = list
	return list, nil
}

// BarangayName resolves a code to its official name.
func (h *Handler) BarangayName(ctx context.Context, code string) (string, bool) {
	list, err := h.Barangays(ctx)
	if err != nil {
		return "", false
	}
	for _, b := range list {
		if b.Code == code {
			return b.Name, true
		}
	}
	return "", false
}

// MatchBarangay finds a barangay by code or name (case/spacing/punctuation-insensitive).
func (h *Handler) MatchBarangay(ctx context.Context, value string) (beneficiary.Barangay, bool) {
	key := barangayKey(value)
	list, err := h.Barangays(ctx)
	if err != nil || key == "" {
		return beneficiary.Barangay{}, false
	}
	for _, b := range list {
		if barangayKey(b.Code) == key || barangayKey(b.Name) == key {
			return b, true
		}
	}
	// Common masterlist spellings: "Pob. I", "Poblacion 1", "Lower Lamac".
	alt := key
	if strings.HasPrefix(alt, "pob") && !strings.HasPrefix(alt, "poblacion") {
		alt = "poblacion" + strings.TrimPrefix(alt, "pob")
	}
	if strings.HasSuffix(alt, "1") {
		alt = strings.TrimSuffix(alt, "1") + "i"
	} else if strings.HasSuffix(alt, "2") {
		alt = strings.TrimSuffix(alt, "2") + "ii"
	}
	for _, b := range list {
		name := barangayKey(b.Name)
		if name == alt {
			return b, true
		}
		parts := strings.Fields(strings.ToLower(b.Name))
		if len(parts) == 2 && barangayKey(parts[1]+parts[0]) == key {
			return b, true
		}
	}
	return beneficiary.Barangay{}, false
}

func barangayKey(value string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(value) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
		}
	}
	return b.String()
}

func actorOf(r *http.Request) auth.AuthenticatedUser {
	user, _ := auth.AuthenticatedUserFromContext(r.Context())
	return user
}

// Meta handles GET /api/v1/meta: reference data for forms and filters.
func (h *Handler) Meta(w http.ResponseWriter, r *http.Request) {
	list, err := h.Barangays(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load barangays")
		return
	}
	cfg, err := h.settings.Get(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load settings")
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]any{
		"barangays":                       list,
		"statuses":                        schema.AllBeneficiaryStatuses,
		"statuses_requiring_verification": cfg.StatusesRequiringVerification,
		"sexes":                           Sexes,
		"civil_statuses":                  CivilStatuses,
		"minimum_age":                     MinimumAge,
		"current_quarter":                 beneficiary.YearQuarter(time.Now()),
	})
}

// List handles GET /api/v1/registry?status=&barangay=&page=&page_size=.
func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	filter := beneficiary.ListFilter{Status: q.Get("status"), BarangayCode: q.Get("barangay")}
	if filter.BarangayCode != "" {
		if _, ok := h.BarangayName(r.Context(), filter.BarangayCode); !ok {
			httpx.Error(w, http.StatusBadRequest, "unknown barangay")
			return
		}
	}
	page, pageSize := 1, defaultPerPage
	if raw := q.Get("page"); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 || parsed > 100000 {
			httpx.Error(w, http.StatusBadRequest, "invalid page")
			return
		}
		page = parsed
	}
	if raw := q.Get("page_size"); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 || parsed > beneficiary.MaxBeneficiaryPageSize {
			httpx.Error(w, http.StatusBadRequest, "invalid page_size")
			return
		}
		pageSize = parsed
	}

	counts, err := h.records.StatusCounts(r.Context(), filter.BarangayCode)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not count records")
		return
	}
	items, err := h.records.ListPage(r.Context(), filter, page, pageSize)
	if errors.Is(err, beneficiary.ErrInvalidBeneficiary) {
		httpx.Error(w, http.StatusBadRequest, "invalid status filter")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not list records")
		return
	}
	total := counts["ALL"]
	if filter.Status != "" {
		total = counts[filter.Status]
	}
	httpx.JSON(w, http.StatusOK, map[string]any{
		"data": items, "page": page, "page_size": pageSize, "total": total,
		"total_pages": (total + int64(pageSize) - 1) / int64(pageSize), "counts": counts,
	})
}

// RecordRequest is the add/edit record form.
type RecordRequest struct {
	OSCAID          string  `json:"osca_id"`
	LastName        string  `json:"last_name"`
	FirstName       string  `json:"first_name"`
	MiddleName      string  `json:"middle_name"`
	Suffix          string  `json:"suffix"`
	BirthDate       string  `json:"birth_date"`
	Sex             string  `json:"sex"`
	CivilStatus     string  `json:"civil_status"`
	BarangayCode    string  `json:"barangay_code"`
	NCSCRegNo       string  `json:"ncsc_reg_no"`
	Status          string  `json:"status"`
	ExpectedVersion int64   `json:"expected_version"`
	Remarks         *string `json:"remarks"`
}

// FieldErrors maps a form field to its message.
type FieldErrors map[string]string

func optional(value string) *string {
	value = strings.TrimSpace(value)
	if value == "" {
		return nil
	}
	return &value
}

func oneOf(value string, allowed []string) bool {
	for _, a := range allowed {
		if a == value {
			return true
		}
	}
	return false
}

// NormalizeOSCAID upper-cases and trims an OSCA ID.
func NormalizeOSCAID(value string) string { return strings.ToUpper(strings.TrimSpace(value)) }

// ParseBirthDate accepts YYYY-MM-DD.
func ParseBirthDate(value string) (time.Time, error) {
	return time.Parse("2006-01-02", strings.TrimSpace(value))
}

// Validate checks a record form and fills barangay name. Returns the record.
func (h *Handler) Validate(ctx context.Context, req RecordRequest) (*schema.Beneficiary, FieldErrors) {
	errs := FieldErrors{}
	oscaID := NormalizeOSCAID(req.OSCAID)
	if !oscaIDPattern.MatchString(oscaID) {
		errs["osca_id"] = "Enter the OSCA ID (letters, numbers and dashes)."
	}
	if strings.TrimSpace(req.LastName) == "" {
		errs["last_name"] = "Last name is required."
	}
	if strings.TrimSpace(req.FirstName) == "" {
		errs["first_name"] = "First name is required."
	}
	for field, value := range map[string]string{"last_name": req.LastName, "first_name": req.FirstName,
		"middle_name": req.MiddleName, "suffix": req.Suffix} {
		if len([]rune(value)) > 80 {
			errs[field] = "Too long."
		}
	}
	birthDate, err := ParseBirthDate(req.BirthDate)
	if err != nil {
		errs["birth_date"] = "Enter the birth date as YYYY-MM-DD."
	} else if age := beneficiary.AgeOn(birthDate, time.Now()); age < MinimumAge || age > maximumAge {
		errs["birth_date"] = "Senior citizens must be at least 60 years old."
	}
	sex := strings.ToUpper(strings.TrimSpace(req.Sex))
	if sex != "" && !oneOf(sex, Sexes) {
		errs["sex"] = "Choose Male or Female."
	}
	civil := strings.ToUpper(strings.TrimSpace(req.CivilStatus))
	if civil != "" && !oneOf(civil, CivilStatuses) {
		errs["civil_status"] = "Choose a civil status."
	}
	brgyName, ok := h.BarangayName(ctx, req.BarangayCode)
	if !ok {
		errs["barangay_code"] = "Choose a barangay."
	}
	status := schema.BeneficiaryStatus(req.Status)
	if req.Status == "" {
		status = schema.BeneficiaryActive
	} else if !oneOf(req.Status, statusStrings()) {
		errs["status"] = "Unknown status."
	}
	if len(errs) > 0 {
		return nil, errs
	}
	return &schema.Beneficiary{
		OSCAID: &oscaID, LastName: optional(req.LastName), FirstName: optional(req.FirstName),
		MiddleName: optional(req.MiddleName), Suffix: optional(req.Suffix), BirthDate: &birthDate,
		Sex: optional(sex), CivilStatus: optional(civil), BarangayCode: optional(req.BarangayCode),
		BarangayName: &brgyName, NCSCRegNo: optional(req.NCSCRegNo), RecordStatus: status,
	}, nil
}

func statusStrings() []string {
	out := make([]string, 0, len(schema.AllBeneficiaryStatuses))
	for _, s := range schema.AllBeneficiaryStatuses {
		out = append(out, string(s))
	}
	return out
}

// Create handles POST /api/v1/registry. Likely duplicates are flagged for review.
func (h *Handler) Create(w http.ResponseWriter, r *http.Request) {
	var req RecordRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	record, errs := h.Validate(r.Context(), req)
	if errs != nil {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
	actor := actorOf(r)
	by := actor.UUID()
	record.CreatedBy = &by
	if err := h.records.Create(r.Context(), record); err != nil {
		if errors.Is(err, beneficiary.ErrDuplicateOSCAID) {
			httpx.JSON(w, http.StatusConflict, map[string]any{"error": "This OSCA ID is already registered.",
				"fields": FieldErrors{"osca_id": "This OSCA ID is already registered."}})
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "could not save the record")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: by, ActorRole: string(actor.Role), Action: "BENEFICIARY_CREATE", EntityType: "beneficiary",
		EntityID: record.BeneficiaryID.String(), After: review.Summarize(record), IPAddress: httpx.ClientIP(r),
	})
	flagged, _ := h.review.RaiseDuplicateFlags(r.Context(), record, schema.ReviewSourceSystemCheck, actor)
	httpx.JSON(w, http.StatusCreated, map[string]any{"record": review.Summarize(record), "duplicates_flagged": flagged})
}

func recordID(w http.ResponseWriter, r *http.Request) (gocql.UUID, bool) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid record ID")
		return gocql.UUID{}, false
	}
	return id, true
}

// Get handles GET /api/v1/registry/{id}: record, status history and open flags.
func (h *Handler) Get(w http.ResponseWriter, r *http.Request) {
	id, ok := recordID(w, r)
	if !ok {
		return
	}
	record, err := h.records.GetByID(r.Context(), id)
	if errors.Is(err, beneficiary.ErrNotFound) {
		httpx.Error(w, http.StatusNotFound, "record not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load record")
		return
	}
	history, _ := h.records.StatusHistory(r.Context(), id, 20)
	flags, _ := h.review.Flags().OpenFlagsOf(r.Context(), id)
	if flags == nil {
		flags = []review.Flag{}
	}
	if history == nil {
		history = []beneficiary.StatusHistoryEntry{}
	}
	httpx.JSON(w, http.StatusOK, map[string]any{
		"record": review.Summarize(record), "row_version": record.RowVersion, "barangay_code": record.BarangayCode,
		"history": history, "open_flags": flags,
	})
}

// Update handles PUT /api/v1/registry/{id} (profile fields; status uses /status).
func (h *Handler) Update(w http.ResponseWriter, r *http.Request) {
	id, ok := recordID(w, r)
	if !ok {
		return
	}
	var req RecordRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	req.Status = ""
	record, errs := h.Validate(r.Context(), req)
	if errs != nil {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
	before, err := h.records.GetByID(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "record not found")
		return
	}
	actor := actorOf(r)
	updated, err := h.records.UpdateProfile(r.Context(), id, beneficiary.BeneficiaryProfile{
		OSCAID: record.OSCAID, FirstName: record.FirstName, MiddleName: record.MiddleName,
		LastName: record.LastName, Suffix: record.Suffix, BirthDate: record.BirthDate, Sex: record.Sex,
		BarangayCode: record.BarangayCode, BarangayName: record.BarangayName,
		CivilStatus: record.CivilStatus, NCSCRegNo: record.NCSCRegNo,
	}, req.ExpectedVersion, actor.UUID())
	switch {
	case errors.Is(err, beneficiary.ErrVersionConflict):
		httpx.Error(w, http.StatusConflict, "This record was changed by someone else. Reload it and try again.")
		return
	case errors.Is(err, beneficiary.ErrDuplicateOSCAID):
		httpx.JSON(w, http.StatusConflict, map[string]any{"error": "This OSCA ID is already registered.",
			"fields": FieldErrors{"osca_id": "This OSCA ID is already registered."}})
		return
	case err != nil:
		httpx.Error(w, http.StatusInternalServerError, "could not save the record")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "BENEFICIARY_UPDATE", EntityType: "beneficiary",
		EntityID: id.String(), Before: review.Summarize(before), After: review.Summarize(updated), IPAddress: httpx.ClientIP(r),
	})
	flagged := 0
	if review.MatchScore(review.PersonOf(before), review.PersonOf(updated)) < 100 {
		flagged, _ = h.review.RaiseDuplicateFlags(r.Context(), updated, schema.ReviewSourceSystemCheck, actor)
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"record": review.Summarize(updated), "row_version": updated.RowVersion,
		"duplicates_flagged": flagged})
}

// SearchResult is one global-search hit.
type SearchResult struct {
	Kind          string  `json:"kind"` // RECORD | BARANGAY
	BeneficiaryID string  `json:"beneficiary_id,omitempty"`
	OSCAID        *string `json:"osca_id,omitempty"`
	DisplayName   string  `json:"display_name"`
	BarangayCode  string  `json:"barangay_code,omitempty"`
	BarangayName  string  `json:"barangay_name,omitempty"`
	RecordStatus  string  `json:"record_status,omitempty"`
}

// Search handles GET /api/v1/search?q= (OSCA ID, full name or barangay).
func (h *Handler) Search(w http.ResponseWriter, r *http.Request) {
	term := strings.TrimSpace(r.URL.Query().Get("q"))
	if len([]rune(term)) < 2 || len(term) > 100 {
		httpx.JSON(w, http.StatusOK, map[string]any{"data": []SearchResult{}})
		return
	}
	const limit = 10
	results := []SearchResult{}
	seen := map[string]bool{}
	add := func(result SearchResult) {
		key := result.Kind + result.BeneficiaryID + result.BarangayCode
		if !seen[key] && len(results) < limit {
			seen[key] = true
			results = append(results, result)
		}
	}

	// 1. Exact OSCA ID.
	for _, candidate := range []string{NormalizeOSCAID(term), term} {
		if b, err := h.records.GetByOSCAID(r.Context(), candidate); err == nil {
			s := review.Summarize(b)
			add(SearchResult{Kind: "RECORD", BeneficiaryID: s.BeneficiaryID, OSCAID: b.OSCAID, DisplayName: s.DisplayName,
				BarangayName: str(b.BarangayName), RecordStatus: string(b.RecordStatus)})
		}
	}
	// 2. Barangay names.
	list, _ := h.Barangays(r.Context())
	lowered := strings.ToLower(term)
	for _, b := range list {
		if strings.Contains(strings.ToLower(b.Name), lowered) {
			add(SearchResult{Kind: "BARANGAY", DisplayName: b.Name, BarangayCode: b.Code, BarangayName: b.Name})
		}
	}
	// 3. Names: prefix search in each barangay partition (bounded fan-out).
	if len([]rune(term)) >= 3 {
		for _, b := range list {
			if len(results) >= limit {
				break
			}
			hits, _, err := h.records.SearchByName(r.Context(), b.Code, term, 5, nil)
			if err != nil {
				continue
			}
			for _, hit := range hits {
				name := ""
				if hit.DisplayName != nil {
					name = *hit.DisplayName
				}
				add(SearchResult{Kind: "RECORD", BeneficiaryID: hit.BeneficiaryID.String(), OSCAID: hit.OSCAID,
					DisplayName: name, BarangayCode: b.Code, BarangayName: b.Name, RecordStatus: string(hit.RecordStatus)})
			}
		}
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"data": results})
}

func str(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}
