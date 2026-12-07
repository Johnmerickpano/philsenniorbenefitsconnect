// Package proxy implements the Proxy & Bedridden registry: authorized
// representatives who may claim the pension for a beneficiary.
//
// Only the ID type and the LAST FOUR characters of the representative's ID
// number are stored. Full details are served by a separate endpoint that is
// role-checked on the server and audit-logged on every view.
package proxy

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/gocql/gocql"
)

// Document and verification values.
const (
	DocMissing     = "MISSING"
	DocSubmitted   = "SUBMITTED"
	DocVerified    = "VERIFIED"
	DocNotRequired = "NOT_REQUIRED"

	Verified   = "VERIFIED"
	Pending    = "PENDING"
	Incomplete = "INCOMPLETE"
)

// VerificationStatuses are the registry partitions.
var VerificationStatuses = []string{Verified, Pending, Incomplete}

// MaxPerBeneficiary is how many active (not revoked) authorized representatives
// one beneficiary may have at a time.
const MaxPerBeneficiary = 3

var (
	conditions    = []string{"BEDRIDDEN", "SEVERELY_ILL", "MOBILITY_IMPAIRED", "OTHER"}
	docValues     = []string{DocMissing, DocSubmitted, DocVerified, DocNotRequired}
	relationships = []string{"SPOUSE", "SON", "DAUGHTER", "GRANDCHILD", "SIBLING", "NIECE", "NEPHEW",
		"IN_LAW", "OTHER_RELATIVE", "CAREGIVER", "NEIGHBOR", "OTHER"}
	// IDTypes are the accepted valid government IDs of a representative.
	IDTypes = []string{"PhilSys National ID", "UMID", "Driver's License", "Passport", "Voter's ID", "Postal ID",
		"PRC ID", "SSS ID", "GSIS ID", "Senior Citizen ID"}
	ErrNotFound = errors.New("representative not found")
)

// Docs are the supporting-document checks of one representative.
//
// Letter, ID and Med have been recorded since the registry started; an empty
// value counts as missing. OSCAID (beneficiary's OSCA ID photocopy),
// Relationship (proof of relationship) and Life (proof of life) were added
// later: they are empty on older registrations, which means "not recorded" and
// does not change those representatives' status.
type Docs struct {
	Letter, ID, Med            string
	OSCAID, Relationship, Life string
}

// DeriveVerification computes the registry status from the documents:
// Incomplete while any document is missing, Verified when every document is
// verified or not required, Pending otherwise.
func DeriveVerification(d Docs) string {
	allDone := true
	check := func(value string, required bool) bool {
		if value == "" && !required {
			return true
		}
		if value == DocMissing || value == "" {
			return false
		}
		if value != DocVerified && value != DocNotRequired {
			allDone = false
		}
		return true
	}
	for _, v := range []string{d.Letter, d.ID, d.Med} {
		if !check(v, true) {
			return Incomplete
		}
	}
	for _, v := range []string{d.OSCAID, d.Relationship, d.Life} {
		if !check(v, false) {
			return Incomplete
		}
	}
	if allDone {
		return Verified
	}
	return Pending
}

// Mask returns the display form of an ID number's last four characters.
func Mask(last4 *string) string {
	if last4 == nil || *last4 == "" {
		return "••••"
	}
	return "••••" + *last4
}

// Entry is one registry row as listed (masked).
type Entry struct {
	BeneficiaryID        string    `json:"beneficiary_id"`
	RepID                string    `json:"rep_id"`
	BeneficiaryName      string    `json:"beneficiary_name"`
	OSCAID               *string   `json:"osca_id"`
	BarangayName         *string   `json:"barangay_name"`
	BeneficiaryCondition *string   `json:"beneficiary_condition"`
	HomeVisit            bool      `json:"home_visit"`
	RepName              string    `json:"rep_name"`
	Relationship         *string   `json:"relationship"`
	IDMasked             string    `json:"id_masked"`
	DocLetter            string    `json:"doc_letter"`
	DocID                string    `json:"doc_id"`
	DocMed               string    `json:"doc_med"`
	DocOSCAID            string    `json:"doc_osca_id"`
	DocRelationship      string    `json:"doc_relationship"`
	DocLife              string    `json:"doc_life"`
	VerificationStatus   string    `json:"verification_status"`
	UpdatedAt            time.Time `json:"updated_at"`
	sortName             string
}

// Details are the full (restricted) representative details.
type Details struct {
	Entry
	IDType      *string    `json:"id_type"`
	IDLast4     *string    `json:"id_number_last4"`
	AuthStatus  string     `json:"auth_status"`
	ValidFrom   *string    `json:"valid_from"`
	ValidUntil  *string    `json:"valid_until"`
	RequestedAt *time.Time `json:"requested_at"`
	VerifiedBy  *string    `json:"verified_by"`
	VerifiedAt  *time.Time `json:"verified_at"`
	Remarks     *string    `json:"remarks"`
	// ProofOfLifeDate is the date of the latest proof of life (refreshed each payout cycle).
	ProofOfLifeDate *string `json:"proof_of_life_date"`
}

// Handler serves the registry.
type Handler struct {
	session *gocql.Session
	records *beneficiary.Repository
	review  *review.Service
	audit   *audit.Logger
}

// NewHandler creates the proxy registry endpoints.
func NewHandler(session *gocql.Session, records *beneficiary.Repository, reviewService *review.Service,
	auditLog *audit.Logger) *Handler {
	return &Handler{session: session, records: records, review: reviewService, audit: auditLog}
}

func str(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

// All returns every registry row (optionally of one status) sorted by beneficiary.
// The registry holds active representatives only, which stays small at OSCA scale.
func (h *Handler) All(ctx context.Context, status string) ([]Entry, error) {
	statuses := VerificationStatuses
	if status != "" {
		statuses = []string{status}
	}
	var entries []Entry
	for _, s := range statuses {
		iter := h.session.Query(`SELECT sort_name, beneficiary_id, rep_id, beneficiary_name, osca_id, barangay_name,
 beneficiary_condition, home_visit, rep_name, relationship, id_number_last4, doc_letter, doc_id, doc_med, doc_osca_id,
 doc_relationship, doc_life, updated_at FROM proxy_registry WHERE verification_status = ?`, s).WithContext(ctx).Iter()
		for {
			var (
				e         Entry
				bid, rid  gocql.UUID
				name, rep *string
				homeVisit *bool
				last4     *string
				l, i, m   *string
				o, rl, lf *string
				updatedAt *time.Time
			)
			if !iter.Scan(&e.sortName, &bid, &rid, &name, &e.OSCAID, &e.BarangayName, &e.BeneficiaryCondition,
				&homeVisit, &rep, &e.Relationship, &last4, &l, &i, &m, &o, &rl, &lf, &updatedAt) {
				break
			}
			e.BeneficiaryID, e.RepID = bid.String(), rid.String()
			e.BeneficiaryName, e.RepName = str(name), str(rep)
			e.HomeVisit = homeVisit != nil && *homeVisit
			e.IDMasked = Mask(last4)
			e.DocLetter, e.DocID, e.DocMed = str(l), str(i), str(m)
			e.DocOSCAID, e.DocRelationship, e.DocLife = str(o), str(rl), str(lf)
			e.VerificationStatus = s
			if updatedAt != nil {
				e.UpdatedAt = *updatedAt
			}
			entries = append(entries, e)
		}
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("list proxy registry: %w", err)
		}
	}
	sort.Slice(entries, func(a, b int) bool { return entries[a].sortName < entries[b].sortName })
	return entries, nil
}

// Counts returns the number of registry rows per verification status and in total.
func (h *Handler) Counts(ctx context.Context) (map[string]int64, error) {
	counts := map[string]int64{}
	var total int64
	for _, s := range VerificationStatuses {
		var n int64
		if err := h.session.Query(`SELECT COUNT(*) FROM proxy_registry WHERE verification_status = ?`, s).
			WithContext(ctx).Scan(&n); err != nil {
			return nil, fmt.Errorf("count proxy registry: %w", err)
		}
		counts[s] = n
		total += n
	}
	counts["ALL"] = total
	return counts, nil
}

// List handles GET /api/v1/proxies?status=&page=&page_size= (masked rows).
func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	status := r.URL.Query().Get("status")
	if status != "" && status != Verified && status != Pending && status != Incomplete {
		httpx.Error(w, http.StatusBadRequest, "status must be VERIFIED, PENDING or INCOMPLETE")
		return
	}
	page, pageSize := 1, 25
	if raw := r.URL.Query().Get("page"); raw != "" {
		if parsed, err := strconv.Atoi(raw); err == nil && parsed > 0 {
			page = parsed
		}
	}
	if raw := r.URL.Query().Get("page_size"); raw != "" {
		if parsed, err := strconv.Atoi(raw); err == nil && parsed > 0 && parsed <= 100 {
			pageSize = parsed
		}
	}
	entries, err := h.All(r.Context(), status)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the proxy registry")
		return
	}
	counts, err := h.Counts(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not count the proxy registry")
		return
	}
	start := min((page-1)*pageSize, len(entries))
	end := min(start+pageSize, len(entries))
	httpx.JSON(w, http.StatusOK, map[string]any{
		"data": entries[start:end], "page": page, "page_size": pageSize, "total": len(entries),
		"total_pages": (len(entries) + pageSize - 1) / pageSize, "counts": counts,
	})
}

type registerRequest struct {
	BeneficiaryID string `json:"beneficiary_id"`
	RepName       string `json:"rep_name"`
	Relationship  string `json:"relationship"`
	IDType        string `json:"id_type"`
	IDNumber      string `json:"id_number"`
	Condition     string `json:"beneficiary_condition"`
	HomeVisit     bool   `json:"home_visit"`
	DocLetter     string `json:"doc_letter"`
	DocID         string `json:"doc_id"`
	DocMed        string `json:"doc_med"`
	DocOSCAID     string `json:"doc_osca_id"`
	DocRel        string `json:"doc_relationship"`
	DocLife       string `json:"doc_life"`
	LifeDate      string `json:"proof_of_life_date"`
	ValidUntil    string `json:"valid_until"`
	Remarks       string `json:"remarks"`
}

func (req registerRequest) docs() Docs {
	return Docs{Letter: req.DocLetter, ID: req.DocID, Med: req.DocMed,
		OSCAID: req.DocOSCAID, Relationship: req.DocRel, Life: req.DocLife}
}

func oneOf(value string, allowed []string) bool {
	for _, a := range allowed {
		if a == value {
			return true
		}
	}
	return false
}

// last4 keeps only the last four letters/digits of an ID number.
func last4(idNumber string) string {
	var kept []rune
	for _, r := range idNumber {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			kept = append(kept, unicode.ToUpper(r))
		}
	}
	if len(kept) > 4 {
		kept = kept[len(kept)-4:]
	}
	return string(kept)
}

func (h *Handler) writeRegistryRow(batch *gocql.Batch, b *schema.Beneficiary, repID gocql.UUID, rep registerRequest,
	idLast4 *string, status string, now time.Time) {
	summary := review.Summarize(b)
	batch.Query(`INSERT INTO proxy_registry (verification_status, sort_name, beneficiary_id, rep_id, beneficiary_name,
 osca_id, barangay_name, beneficiary_condition, home_visit, rep_name, relationship, id_number_last4, doc_letter,
 doc_id, doc_med, doc_osca_id, doc_relationship, doc_life, updated_at)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		status, str(b.SortName), b.BeneficiaryID, repID, summary.DisplayName, b.OSCAID, b.BarangayName,
		rep.Condition, rep.HomeVisit, rep.RepName, rep.Relationship, idLast4, rep.DocLetter, rep.DocID, rep.DocMed,
		rep.DocOSCAID, rep.DocRel, rep.DocLife, now)
}

// validateDocs checks the document statuses. On a new registration ([fresh])
// every unset document counts as missing; on an update of an older
// registration the later-added documents may stay unrecorded.
func validateDocs(req *registerRequest, fresh bool) map[string]string {
	errs := map[string]string{}
	required := map[string]*string{"doc_letter": &req.DocLetter, "doc_id": &req.DocID, "doc_med": &req.DocMed}
	later := map[string]*string{"doc_osca_id": &req.DocOSCAID, "doc_relationship": &req.DocRel, "doc_life": &req.DocLife}
	for field, value := range required {
		if *value == "" {
			*value = DocMissing
		}
		if !oneOf(*value, docValues) {
			errs[field] = "Unknown document status."
		}
	}
	for field, value := range later {
		if *value == "" && fresh {
			*value = DocMissing
		}
		if *value != "" && !oneOf(*value, docValues) {
			errs[field] = "Unknown document status."
		}
	}
	return errs
}

// parseLifeDate validates the optional proof-of-life date (not in the future).
func parseLifeDate(raw string, errs map[string]string) *time.Time {
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	parsed, err := time.Parse("2006-01-02", strings.TrimSpace(raw))
	if err != nil {
		errs["proof_of_life_date"] = "Use YYYY-MM-DD."
		return nil
	}
	if parsed.After(time.Now().UTC().Add(24 * time.Hour)) {
		errs["proof_of_life_date"] = "The proof of life date cannot be in the future."
		return nil
	}
	return &parsed
}

// ActiveCount returns how many representatives of a beneficiary are not revoked.
func (h *Handler) ActiveCount(ctx context.Context, bid gocql.UUID) (int, error) {
	iter := h.session.Query(`SELECT auth_status FROM representatives_by_beneficiary WHERE beneficiary_id = ?`, bid).
		WithContext(ctx).Iter()
	var status *string
	n := 0
	for iter.Scan(&status) {
		if str(status) != string(schema.RepresentativeRevoked) {
			n++
		}
	}
	if err := iter.Close(); err != nil {
		return 0, fmt.Errorf("count representatives: %w", err)
	}
	return n, nil
}

// Capacity handles GET /api/v1/proxies/capacity?beneficiary_id=: how many active
// representatives the beneficiary has and the maximum allowed.
func (h *Handler) Capacity(w http.ResponseWriter, r *http.Request) {
	bid, err := gocql.ParseUUID(r.URL.Query().Get("beneficiary_id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid beneficiary ID")
		return
	}
	n, err := h.ActiveCount(r.Context(), bid)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not count representatives")
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"active": n, "max": MaxPerBeneficiary})
}

// Register handles POST /api/v1/proxies.
func (h *Handler) Register(w http.ResponseWriter, r *http.Request) {
	var req registerRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	errs := validateDocs(&req, true)
	req.RepName = strings.TrimSpace(req.RepName)
	req.Relationship = strings.ToUpper(strings.TrimSpace(req.Relationship))
	req.Condition = strings.ToUpper(strings.TrimSpace(req.Condition))
	if req.RepName == "" || len([]rune(req.RepName)) > 120 {
		errs["rep_name"] = "Enter the representative's full name."
	}
	if !oneOf(req.Relationship, relationships) {
		errs["relationship"] = "Choose the relationship."
	}
	if !oneOf(req.Condition, conditions) {
		errs["beneficiary_condition"] = "Choose the beneficiary's condition."
	}
	idLast4 := last4(req.IDNumber)
	if len(idLast4) < 4 {
		errs["id_number"] = "Enter the representative's valid ID number."
	}
	req.IDType = strings.TrimSpace(req.IDType)
	if !oneOf(req.IDType, IDTypes) {
		errs["id_type"] = "Choose the representative's valid ID type."
	}
	lifeDate := parseLifeDate(req.LifeDate, errs)
	var validUntil *time.Time
	if req.ValidUntil != "" {
		parsed, err := time.Parse("2006-01-02", req.ValidUntil)
		if err != nil {
			errs["valid_until"] = "Use YYYY-MM-DD."
		}
		validUntil = &parsed
	}
	bid, err := gocql.ParseUUID(req.BeneficiaryID)
	if err != nil {
		errs["beneficiary_id"] = "Choose the beneficiary."
	}
	if len(errs) > 0 {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
	b, err := h.records.GetByID(r.Context(), bid)
	if err != nil {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Beneficiary not found.",
			"fields": map[string]string{"beneficiary_id": "Beneficiary not found."}})
		return
	}
	if b.RecordStatus == schema.BeneficiaryDeceased || b.RecordStatus == schema.BeneficiaryArchived ||
		b.RecordStatus == schema.BeneficiaryTransferred {
		httpx.Error(w, http.StatusConflict, "A representative cannot be registered for this record's status.")
		return
	}
	active, err := h.ActiveCount(r.Context(), bid)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not check existing representatives")
		return
	}
	if active >= MaxPerBeneficiary {
		httpx.Error(w, http.StatusConflict, fmt.Sprintf(
			"This beneficiary already has %d authorized representatives (the maximum). Revoke one before registering another.",
			MaxPerBeneficiary))
		return
	}

	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	now := time.Now().UTC()
	repID := gocql.TimeUUID()
	verification := DeriveVerification(req.docs())
	authStatus := string(schema.RepresentativePending)
	var verifiedBy *gocql.UUID
	var verifiedAt *time.Time
	if verification == Verified {
		authStatus = string(schema.RepresentativeVerified)
		by := actor.UUID()
		verifiedBy, verifiedAt = &by, &now
	}
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	idType := req.IDType
	remarks := strings.TrimSpace(req.Remarks)

	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	batch.Query(`INSERT INTO representatives_by_beneficiary (beneficiary_id, rep_id, rep_name, relationship, id_type,
 id_number_last4, auth_status, valid_from, valid_until, requested_at, verified_by, verified_at, remarks,
 beneficiary_condition, home_visit, doc_letter, doc_id, doc_med, doc_osca_id, doc_relationship, doc_life,
 proof_of_life_date, verification_status)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		bid, repID, req.RepName, req.Relationship, idType, idLast4, authStatus, today, validUntil, now,
		verifiedBy, verifiedAt, &remarks, req.Condition, req.HomeVisit, req.DocLetter, req.DocID, req.DocMed,
		req.DocOSCAID, req.DocRel, req.DocLife, lifeDate, verification)
	h.writeRegistryRow(batch, b, repID, req, &idLast4, verification, now)
	if err := h.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not register the representative")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_REGISTER", EntityType: "representative",
		EntityID: repID.String(), IPAddress: httpx.ClientIP(r),
		After: map[string]any{"beneficiary_id": bid.String(), "rep_name": req.RepName, "relationship": req.Relationship,
			"id": Mask(&idLast4), "id_type": idType, "verification_status": verification,
			"documents": map[string]string{"letter": req.DocLetter, "id": req.DocID, "medical": req.DocMed,
				"osca_id": req.DocOSCAID, "relationship": req.DocRel, "proof_of_life": req.DocLife}},
	})

	// Registering a proxy moves an active record to Bedridden/Proxy.
	statusResult := map[string]any{}
	if b.RecordStatus != schema.BeneficiaryBedriddenProxy {
		result, err := h.review.RequestStatusChange(r.Context(), actor, bid, schema.BeneficiaryBedriddenProxy,
			"Authorized representative registered", "")
		if err == nil {
			statusResult["status_applied"], statusResult["status_queued"] = result.Applied, result.Queued
		}
	}
	httpx.JSON(w, http.StatusCreated, map[string]any{"rep_id": repID.String(), "verification_status": verification,
		"status_change": statusResult})
}

func (h *Handler) loadDetails(ctx context.Context, bid, rid gocql.UUID) (*Details, *schema.Beneficiary, error) {
	d := &Details{}
	var (
		validFrom, validUntil *time.Time
		verifiedBy            *gocql.UUID
		homeVisit             *bool
		l, i, m, v            *string
		o, rl, lf             *string
		lifeDate              *time.Time
	)
	err := h.session.Query(`SELECT rep_name, relationship, id_type, id_number_last4, auth_status, valid_from,
 valid_until, requested_at, verified_by, verified_at, remarks, beneficiary_condition, home_visit, doc_letter, doc_id,
 doc_med, doc_osca_id, doc_relationship, doc_life, proof_of_life_date, verification_status
 FROM representatives_by_beneficiary WHERE beneficiary_id = ? AND rep_id = ?`, bid, rid).
		WithContext(ctx).Scan(&d.RepName, &d.Relationship, &d.IDType, &d.IDLast4, &d.AuthStatus, &validFrom, &validUntil,
		&d.RequestedAt, &verifiedBy, &d.VerifiedAt, &d.Remarks, &d.BeneficiaryCondition, &homeVisit, &l, &i, &m,
		&o, &rl, &lf, &lifeDate, &v)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, nil, ErrNotFound
	}
	if err != nil {
		return nil, nil, fmt.Errorf("load representative: %w", err)
	}
	b, err := h.records.GetByID(ctx, bid)
	if err != nil {
		return nil, nil, err
	}
	summary := review.Summarize(b)
	d.BeneficiaryID, d.RepID, d.BeneficiaryName = bid.String(), rid.String(), summary.DisplayName
	d.OSCAID, d.BarangayName = b.OSCAID, b.BarangayName
	d.sortName = str(b.SortName)
	d.HomeVisit = homeVisit != nil && *homeVisit
	d.IDMasked = Mask(d.IDLast4)
	d.DocLetter, d.DocID, d.DocMed, d.VerificationStatus = str(l), str(i), str(m), str(v)
	d.DocOSCAID, d.DocRelationship, d.DocLife = str(o), str(rl), str(lf)
	if lifeDate != nil {
		formatted := lifeDate.Format("2006-01-02")
		d.ProofOfLifeDate = &formatted
	}
	if validFrom != nil {
		formatted := validFrom.Format("2006-01-02")
		d.ValidFrom = &formatted
	}
	if validUntil != nil {
		formatted := validUntil.Format("2006-01-02")
		d.ValidUntil = &formatted
	}
	if verifiedBy != nil {
		formatted := verifiedBy.String()
		d.VerifiedBy = &formatted
	}
	return d, b, nil
}

func ids(w http.ResponseWriter, r *http.Request) (gocql.UUID, gocql.UUID, bool) {
	bid, err1 := gocql.ParseUUID(r.PathValue("beneficiary"))
	rid, err2 := gocql.ParseUUID(r.PathValue("rep"))
	if err1 != nil || err2 != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid representative ID")
		return bid, rid, false
	}
	return bid, rid, true
}

// Details handles GET /api/v1/proxies/{beneficiary}/{rep}. Restricted and audit-logged.
func (h *Handler) Details(w http.ResponseWriter, r *http.Request) {
	bid, rid, ok := ids(w, r)
	if !ok {
		return
	}
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	d, _, err := h.loadDetails(r.Context(), bid, rid)
	if errors.Is(err, ErrNotFound) || errors.Is(err, beneficiary.ErrNotFound) {
		httpx.Error(w, http.StatusNotFound, "representative not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load representative")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_VIEW_DETAILS",
		EntityType: "representative", EntityID: rid.String(), IPAddress: httpx.ClientIP(r),
		After: map[string]any{"beneficiary_id": bid.String()},
	})
	httpx.JSON(w, http.StatusOK, d)
}

type updateRequest struct {
	DocLetter string  `json:"doc_letter"`
	DocID     string  `json:"doc_id"`
	DocMed    string  `json:"doc_med"`
	DocOSCAID string  `json:"doc_osca_id"`
	DocRel    string  `json:"doc_relationship"`
	DocLife   string  `json:"doc_life"`
	LifeDate  *string `json:"proof_of_life_date"`
	HomeVisit *bool   `json:"home_visit"`
	Remarks   *string `json:"remarks"`
	Revoke    bool    `json:"revoke"`
}

// Update handles PATCH /api/v1/proxies/{beneficiary}/{rep}: document checks or revocation.
func (h *Handler) Update(w http.ResponseWriter, r *http.Request) {
	bid, rid, ok := ids(w, r)
	if !ok {
		return
	}
	var req updateRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	d, b, err := h.loadDetails(r.Context(), bid, rid)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "representative not found")
		return
	}
	if d.AuthStatus == string(schema.RepresentativeRevoked) {
		httpx.Error(w, http.StatusConflict, "This representative was revoked.")
		return
	}
	reg := registerRequest{
		RepName: d.RepName, Relationship: str(d.Relationship), Condition: str(d.BeneficiaryCondition),
		HomeVisit: d.HomeVisit, DocLetter: d.DocLetter, DocID: d.DocID, DocMed: d.DocMed,
		DocOSCAID: d.DocOSCAID, DocRel: d.DocRelationship, DocLife: d.DocLife,
	}
	for _, set := range []struct {
		from string
		to   *string
	}{
		{req.DocOSCAID, &reg.DocOSCAID}, {req.DocRel, &reg.DocRel}, {req.DocLife, &reg.DocLife},
	} {
		if set.from != "" {
			*set.to = set.from
		}
	}
	if req.DocLetter != "" {
		reg.DocLetter = req.DocLetter
	}
	if req.DocID != "" {
		reg.DocID = req.DocID
	}
	if req.DocMed != "" {
		reg.DocMed = req.DocMed
	}
	if req.HomeVisit != nil {
		reg.HomeVisit = *req.HomeVisit
	}
	errs := validateDocs(&reg, false)
	var lifeDate *time.Time
	if req.LifeDate != nil {
		lifeDate = parseLifeDate(*req.LifeDate, errs)
	}
	if len(errs) > 0 {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	now := time.Now().UTC()
	verification := DeriveVerification(reg.docs())
	authStatus := string(schema.RepresentativePending)
	if verification == Verified {
		authStatus = string(schema.RepresentativeVerified)
	}
	action := "PROXY_DOCUMENTS_UPDATE"
	if req.Revoke {
		authStatus, action = string(schema.RepresentativeRevoked), "PROXY_REVOKE"
	}

	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	// Remove the old registry row only when it leaves its partition (a delete and
	// an insert of the same key in one batch would leave the row deleted).
	if req.Revoke || verification != d.VerificationStatus {
		batch.Query(`DELETE FROM proxy_registry WHERE verification_status = ? AND sort_name = ? AND beneficiary_id = ? AND rep_id = ?`,
			d.VerificationStatus, str(b.SortName), bid, rid)
	}
	if req.Revoke {
		batch.Query(`UPDATE representatives_by_beneficiary SET auth_status = ?, revoked_by = ?, revoked_at = ?, remarks = ?
 WHERE beneficiary_id = ? AND rep_id = ?`, authStatus, actor.UUID(), now, req.Remarks, bid, rid)
	} else {
		h.writeRegistryRow(batch, b, rid, reg, d.IDLast4, verification, now)
		query := `UPDATE representatives_by_beneficiary SET doc_letter = ?, doc_id = ?, doc_med = ?, doc_osca_id = ?,
 doc_relationship = ?, doc_life = ?, home_visit = ?, verification_status = ?, auth_status = ?`
		args := []any{reg.DocLetter, reg.DocID, reg.DocMed, reg.DocOSCAID, reg.DocRel, reg.DocLife, reg.HomeVisit,
			verification, authStatus}
		if req.LifeDate != nil {
			query += `, proof_of_life_date = ?`
			args = append(args, lifeDate)
		}
		if verification == Verified && d.VerificationStatus != Verified {
			query += `, verified_by = ?, verified_at = ?`
			args = append(args, actor.UUID(), now)
		}
		if req.Remarks != nil {
			query += `, remarks = ?`
			args = append(args, *req.Remarks)
		}
		batch.Query(query+` WHERE beneficiary_id = ? AND rep_id = ?`, append(args, bid, rid)...)
	}
	if err := h.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not update the representative")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: action, EntityType: "representative",
		EntityID: rid.String(), IPAddress: httpx.ClientIP(r),
		Before: map[string]any{"doc_letter": d.DocLetter, "doc_id": d.DocID, "doc_med": d.DocMed,
			"doc_osca_id": d.DocOSCAID, "doc_relationship": d.DocRelationship, "doc_life": d.DocLife,
			"proof_of_life_date": d.ProofOfLifeDate, "status": d.VerificationStatus},
		After: map[string]any{"doc_letter": reg.DocLetter, "doc_id": reg.DocID, "doc_med": reg.DocMed,
			"doc_osca_id": reg.DocOSCAID, "doc_relationship": reg.DocRel, "doc_life": reg.DocLife,
			"proof_of_life_date": req.LifeDate, "status": verification, "auth_status": authStatus},
	})
	updated, _, err := h.loadDetails(r.Context(), bid, rid)
	if err != nil {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	httpx.JSON(w, http.StatusOK, updated)
}
