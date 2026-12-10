// Package proxy implements the Proxy & Bedridden registry: authorized
// representatives who may claim the pension for a beneficiary.
//
// Only the ID type and the LAST FOUR characters of the representative's ID
// number are stored. Full details are served by a separate endpoint that is
// role-checked on the server and audit-logged on every view.
package proxy

import (
	"context"
	"crypto/sha256"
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

var (
	conditions = []string{"BEDRIDDEN", "SEVERELY_ILL", "MOBILITY_IMPAIRED", "OTHER"}
	docValues  = []string{DocMissing, DocSubmitted, DocVerified, DocNotRequired}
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
// later, and Photo (recent photo of the senior and representative together)
// after that: they are empty on older registrations, which means "not
// recorded" and does not change those representatives' status. BodyPhoto
// (whole-body picture of the senior in bed) and Barangay (barangay
// certification, only if required) complete OSCA's 8-item checklist; Life is
// kept for older registrations only (the proof-of-life picture is Photo).
type Docs struct {
	Letter, ID, Med            string
	OSCAID, Relationship, Life string
	Photo, BodyPhoto, Barangay string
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
	for _, v := range []string{d.OSCAID, d.Relationship, d.Life, d.Photo, d.BodyPhoto, d.Barangay} {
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
	BeneficiaryID        string  `json:"beneficiary_id"`
	RepID                string  `json:"rep_id"`
	BeneficiaryName      string  `json:"beneficiary_name"`
	OSCAID               *string `json:"osca_id"`
	BarangayName         *string `json:"barangay_name"`
	BeneficiaryCondition *string `json:"beneficiary_condition"`
	HomeVisit            bool    `json:"home_visit"`
	RepName              string  `json:"rep_name"`
	Relationship         *string `json:"relationship"`
	IDMasked             string  `json:"id_masked"`
	DocLetter            string  `json:"doc_letter"`
	DocID                string  `json:"doc_id"`
	DocMed               string  `json:"doc_med"`
	DocOSCAID            string  `json:"doc_osca_id"`
	DocRelationship      string  `json:"doc_relationship"`
	DocLife              string  `json:"doc_life"`
	DocPhoto             string  `json:"doc_photo"`
	DocBodyPhoto         string  `json:"doc_body_photo"`
	DocBarangay          string  `json:"doc_barangay"`
	VerificationStatus   string  `json:"verification_status"`
	// Stage: AWAITING_DOCUMENTS | DOCUMENTS_CHECKING | ACTIVE (from verification_status).
	Stage string `json:"stage"`
	// Source: APP (online request) or WALK_IN (registered at the office; also older rows).
	Source             string `json:"source"`
	RelationshipDegree string `json:"relationship_degree"`
	// OverLimit: the senior has more active representatives than allowed
	// (registered before the 1-per-senior rule).
	OverLimit bool      `json:"over_limit"`
	UpdatedAt time.Time `json:"updated_at"`
	sortName  string
	identity  Identity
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
	RepMobile       *string `json:"rep_mobile"`
	LetterIsSPA     bool    `json:"letter_is_spa"`
	RequestID       *string `json:"request_id"`
	// ReferenceNo is the reference of the request record (PRX-YYYY-NNNNN), if any.
	ReferenceNo string `json:"reference_no,omitempty"`
	// Validity flags ValidUntil: CURRENT | EXPIRING_SOON | EXPIRED, or empty
	// when there is no end date.
	Validity string `json:"validity"`
	// OnlineAccepted are the checklist items whose digital copy OSCA accepted
	// in the online request (the original is still checked at the office).
	OnlineAccepted []string `json:"online_accepted"`
	// Home-visit validation log (bedridden seniors or home visit needed).
	VisitStatus          string  `json:"visit_status"`
	VisitedOn            *string `json:"visited_on"`
	VisitValidatedByName string  `json:"visit_validated_by_name"`
	VisitNotes           string  `json:"visit_notes"`
}

// Handler serves the registry.
type Handler struct {
	session *gocql.Session
	records *beneficiary.Repository
	review  *review.Service
	audit   *audit.Logger
	idKey   []byte // keys the representative ID hash (IDKey)
	now     func() time.Time
}

// NewHandler creates the proxy registry and request endpoints. secret seeds
// the key of the representative ID hash.
func NewHandler(session *gocql.Session, records *beneficiary.Repository, reviewService *review.Service,
	auditLog *audit.Logger, secret string) *Handler {
	key := sha256.Sum256([]byte("psbc-proxy-id:" + secret))
	return &Handler{session: session, records: records, review: reviewService, audit: auditLog, idKey: key[:],
		now: time.Now}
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
 doc_relationship, doc_life, doc_photo, source, id_type, id_key, updated_at, doc_body_photo, doc_barangay
 FROM proxy_registry WHERE verification_status = ?`, s).WithContext(ctx).Iter()
		for {
			var (
				e          Entry
				bid, rid   gocql.UUID
				name, rep  *string
				homeVisit  *bool
				last4      *string
				l, i, m    *string
				o, rl, lf  *string
				photo      *string
				body, brgy *string
				source     *string
				idType     *string
				idKey      *string
				updatedAt  *time.Time
			)
			if !iter.Scan(&e.sortName, &bid, &rid, &name, &e.OSCAID, &e.BarangayName, &e.BeneficiaryCondition,
				&homeVisit, &rep, &e.Relationship, &last4, &l, &i, &m, &o, &rl, &lf, &photo, &source, &idType, &idKey,
				&updatedAt, &body, &brgy) {
				break
			}
			e.DocPhoto, e.Source = str(photo), SourceOf(str(source))
			e.DocBodyPhoto, e.DocBarangay = str(body), str(brgy)
			e.identity = Identity{Name: str(rep), IDType: str(idType), Last4: str(last4), IDKey: str(idKey)}
			e.Stage = StageOf(s, "")
			e.RelationshipDegree = RelationshipDegree(str(e.Relationship))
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
	perSenior := map[string]int{}
	for _, e := range entries {
		perSenior[e.BeneficiaryID]++
	}
	for i := range entries {
		entries[i].OverLimit = perSenior[entries[i].BeneficiaryID] > MaxPerBeneficiary
	}
	sort.Slice(entries, func(a, b int) bool { return entries[a].sortName < entries[b].sortName })
	return entries, nil
}

// AllDetails returns the full (restricted) details of every registered
// representative, in registry order, for the restricted export. The ID number
// stays masked (only the last 4 characters are stored).
func (h *Handler) AllDetails(ctx context.Context) ([]Details, error) {
	entries, err := h.All(ctx, "")
	if err != nil {
		return nil, err
	}
	out := make([]Details, 0, len(entries))
	for _, e := range entries {
		bid, err1 := gocql.ParseUUID(e.BeneficiaryID)
		rid, err2 := gocql.ParseUUID(e.RepID)
		if err1 != nil || err2 != nil {
			continue
		}
		d, _, err := h.loadDetails(ctx, bid, rid)
		if err != nil {
			return nil, err
		}
		out = append(out, *d)
	}
	return out, nil
}

// Coverage returns how many seniors other than [exclude] the representative
// already covers. Only active registrations count: revoked ones leave the registry.
func (h *Handler) Coverage(ctx context.Context, who Identity, exclude gocql.UUID) (int, error) {
	entries, err := h.All(ctx, "")
	if err != nil {
		return 0, err
	}
	return coverageOf(entries, who, exclude), nil
}

// coverageOf counts the distinct seniors (other than exclude) a representative covers.
func coverageOf(entries []Entry, who Identity, exclude gocql.UUID) int {
	seniors := map[string]bool{}
	for _, e := range entries {
		if e.BeneficiaryID != exclude.String() && SameRepresentative(who, e.identity) {
			seniors[e.BeneficiaryID] = true
		}
	}
	return len(seniors)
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
	DocPhoto      string `json:"doc_photo"`
	DocBodyPhoto  string `json:"doc_body_photo"`
	DocBarangay   string `json:"doc_barangay"`
	LetterIsSPA   bool   `json:"letter_is_spa"`
	RepMobile     string `json:"rep_mobile"`
	LifeDate      string `json:"proof_of_life_date"`
	ValidUntil    string `json:"valid_until"`
	Remarks       string `json:"remarks"`

	// Set by the server, never by the client.
	source    string
	idKey     string
	requestID *gocql.UUID
}

func (req registerRequest) docs() Docs {
	return Docs{Letter: req.DocLetter, ID: req.DocID, Med: req.DocMed,
		OSCAID: req.DocOSCAID, Relationship: req.DocRel, Life: req.DocLife, Photo: req.DocPhoto,
		BodyPhoto: req.DocBodyPhoto, Barangay: req.DocBarangay}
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
 doc_id, doc_med, doc_osca_id, doc_relationship, doc_life, doc_photo, source, id_type, id_key, updated_at,
 doc_body_photo, doc_barangay)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		status, str(b.SortName), b.BeneficiaryID, repID, summary.DisplayName, b.OSCAID, b.BarangayName,
		rep.Condition, rep.HomeVisit, rep.RepName, rep.Relationship, idLast4, rep.DocLetter, rep.DocID, rep.DocMed,
		rep.DocOSCAID, rep.DocRel, rep.DocLife, rep.DocPhoto, SourceOf(rep.source), nullable(rep.IDType),
		nullable(rep.idKey), now, nullable(rep.DocBodyPhoto), nullable(rep.DocBarangay))
}

// nullable stores an empty string as null.
func nullable(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}

// validateDocs checks the document statuses. On a new registration ([fresh])
// every unset document counts as missing; on an update of an older
// registration the later-added documents may stay unrecorded.
func validateDocs(req *registerRequest, fresh bool) map[string]string {
	errs := map[string]string{}
	required := map[string]*string{"doc_letter": &req.DocLetter, "doc_id": &req.DocID, "doc_med": &req.DocMed}
	later := map[string]*string{"doc_osca_id": &req.DocOSCAID, "doc_relationship": &req.DocRel,
		"doc_photo": &req.DocPhoto, "doc_body_photo": &req.DocBodyPhoto}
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
	// Barangay certification is needed only in some cases; the old proof-of-life
	// check stays unrecorded unless staff set it.
	if req.DocBarangay == "" && fresh {
		req.DocBarangay = DocNotRequired
	}
	for field, value := range map[string]string{"doc_barangay": req.DocBarangay, "doc_life": req.DocLife} {
		if value != "" && !oneOf(value, docValues) {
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
		if StageOf("", str(status)) != StageRevoked {
			n++
		}
	}
	if err := iter.Close(); err != nil {
		return 0, fmt.Errorf("count representatives: %w", err)
	}
	return n, nil
}

// Capacity handles GET /api/v1/proxies/capacity?beneficiary_id=: how many active
// representatives the beneficiary has, the maximum allowed, and the senior's
// open online request (the walk-in form links to it).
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
	open, err := h.openRequestOf(r.Context(), bid)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not check online requests")
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"active": n, "max": MaxPerBeneficiary,
		"over_limit": n > MaxPerBeneficiary, "open_request": open})
}

// OpenRequestRef points to a senior's online request that is still open.
type OpenRequestRef struct {
	RequestID   string `json:"request_id"`
	ReferenceNo string `json:"reference_no"`
	Status      string `json:"status"`
}

// openRequestOf returns the senior's latest request when it is still open
// (for review or waiting for a fix), or nil.
func (h *Handler) openRequestOf(ctx context.Context, bid gocql.UUID) (*OpenRequestRef, error) {
	latest, err := h.latestRequest(ctx, bid)
	if err != nil || latest == nil {
		return nil, err
	}
	if latest.Status != RequestForReview && latest.Status != RequestIncomplete {
		return nil, nil
	}
	return &OpenRequestRef{RequestID: latest.RequestID, ReferenceNo: latest.ReferenceNo, Status: latest.Status}, nil
}

// ruleError is a refusal with a message (and optional extra fields) for the client.
type ruleError struct {
	status  int
	message string
	extra   map[string]any
}

func (e *ruleError) Error() string { return e.message }

func (e *ruleError) write(w http.ResponseWriter) {
	body := map[string]any{"error": e.message}
	for k, v := range e.extra {
		body[k] = v
	}
	httpx.JSON(w, e.status, body)
}

// checkNewRepresentative applies the OSCA rules before a representative is
// registered for a senior: active record, one representative per senior, no
// open online request (walk-ins only), and at most MaxSeniorsPerRep seniors
// per representative.
func (h *Handler) checkNewRepresentative(ctx context.Context, b *schema.Beneficiary, who Identity,
	walkIn bool) error {
	if InactiveRecord(b.RecordStatus) {
		return &ruleError{status: http.StatusConflict,
			message: "A representative cannot be registered for this record's status."}
	}
	active, err := h.ActiveCount(ctx, b.BeneficiaryID)
	if err != nil {
		return err
	}
	if active >= MaxPerBeneficiary {
		return &ruleError{status: http.StatusConflict, message: fmt.Sprintf(
			"This senior already has %d active authorized representative(s); the limit is %d. Revoke the current one before registering another.",
			active, MaxPerBeneficiary)}
	}
	if walkIn {
		open, err := h.openRequestOf(ctx, b.BeneficiaryID)
		if err != nil {
			return err
		}
		if open != nil {
			return &ruleError{status: http.StatusConflict,
				message: "This senior has an online request (" + open.ReferenceNo + ") waiting. Review that request instead.",
				extra:   map[string]any{"open_request": open}}
		}
	}
	covered, err := h.Coverage(ctx, who, b.BeneficiaryID)
	if err != nil {
		return err
	}
	if covered >= MaxSeniorsPerRep {
		return &ruleError{status: http.StatusConflict, message: fmt.Sprintf(
			"This representative already covers %d seniors; the maximum is %d.", covered, MaxSeniorsPerRep)}
	}
	return nil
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
	if strings.TrimSpace(req.RepMobile) != "" {
		if req.RepMobile = NormalizeMobile(req.RepMobile); req.RepMobile == "" {
			errs["rep_mobile"] = "Enter a mobile number like 09171234567."
		}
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
	req.source = SourceWalkIn
	req.idKey = IDKey(h.idKey, req.IDType, req.IDNumber)
	who := Identity{Name: req.RepName, IDType: req.IDType, Last4: idLast4, IDKey: req.idKey}
	if err := h.checkNewRepresentative(r.Context(), b, who, true); err != nil {
		var rule *ruleError
		if errors.As(err, &rule) {
			rule.write(w)
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "could not check existing representatives")
		return
	}

	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	now := h.now().UTC()
	reference, err := h.nextReference(r.Context(), now.Year())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not create a reference number")
		return
	}
	repID, requestID := gocql.TimeUUID(), gocql.TimeUUID()
	req.requestID = &requestID

	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	verification := h.insertRepresentative(batch, b, repID, req, idLast4, lifeDate, validUntil, actor, now)
	// Walk-ins skip the online review: their request record starts Verified, so
	// every representative has a reference number and a timeline.
	record := &Request{
		RequestID: requestID.String(), ReferenceNo: reference, Source: SourceWalkIn, Status: RequestVerified,
		Condition: req.Condition, HomeVisit: req.HomeVisit, RepName: req.RepName, Relationship: req.Relationship,
		RepMobile: req.RepMobile, IDType: req.IDType, IDLast4: idLast4, idKey: req.idKey,
		DecidedByName: actor.FullName, RepID: repID.String(), SubmittedAt: now, UpdatedAt: now,
	}
	record.setBeneficiary(b)
	decidedBy := actor.UUID()
	record.decidedBy, record.DecidedAt = &decidedBy, &now
	h.writeNewRequest(batch, record, requestID, "WALK_IN_REGISTERED", strings.TrimSpace(req.Remarks), actor.FullName)
	if err := h.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not register the representative")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_REGISTER", EntityType: "representative",
		EntityID: repID.String(), IPAddress: httpx.ClientIP(r),
		After: map[string]any{"beneficiary_id": bid.String(), "rep_name": req.RepName, "relationship": req.Relationship,
			"relationship_degree": RelationshipDegree(req.Relationship), "source": SourceWalkIn,
			"reference_no": reference, "id": Mask(&idLast4), "id_type": req.IDType, "verification_status": verification,
			"documents": map[string]string{"letter": req.DocLetter, "id": req.DocID, "medical": req.DocMed,
				"osca_id": req.DocOSCAID, "relationship": req.DocRel, "proof_of_life": req.DocLife,
				"photo": req.DocPhoto, "body_photo": req.DocBodyPhoto, "barangay": req.DocBarangay},
			"letter_is_spa": req.LetterIsSPA},
	})
	statusResult := h.markBedridden(r.Context(), actor, b)
	httpx.JSON(w, http.StatusCreated, map[string]any{"rep_id": repID.String(), "verification_status": verification,
		"request_id": requestID.String(), "reference_no": reference,
		"relationship_degree": RelationshipDegree(req.Relationship), "status_change": statusResult})
}

// insertRepresentative adds a representative and its registry row to batch
// and returns the document status.
func (h *Handler) insertRepresentative(batch *gocql.Batch, b *schema.Beneficiary, repID gocql.UUID,
	req registerRequest, idLast4 string, lifeDate, validUntil *time.Time, actor auth.AuthenticatedUser,
	now time.Time) string {
	verification := DeriveVerification(req.docs())
	authStatus := string(schema.RepresentativePending)
	var verifiedBy *gocql.UUID
	var verifiedAt *time.Time
	if verification == Verified {
		authStatus = string(schema.RepresentativeVerified)
		by := actor.UUID()
		verifiedBy, verifiedAt = &by, &now
		if validUntil == nil {
			until := DefaultValidUntil(now)
			validUntil = &until
		}
	}
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	remarks := strings.TrimSpace(req.Remarks)
	batch.Query(`INSERT INTO representatives_by_beneficiary (beneficiary_id, rep_id, rep_name, relationship, id_type,
 id_number_last4, auth_status, valid_from, valid_until, requested_at, verified_by, verified_at, remarks,
 beneficiary_condition, home_visit, doc_letter, doc_id, doc_med, doc_osca_id, doc_relationship, doc_life,
 proof_of_life_date, verification_status, source, request_id, id_key, rep_mobile, doc_photo, letter_is_spa,
 doc_body_photo, doc_barangay)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		b.BeneficiaryID, repID, req.RepName, req.Relationship, req.IDType, idLast4, authStatus, today, validUntil, now,
		verifiedBy, verifiedAt, &remarks, req.Condition, req.HomeVisit, req.DocLetter, req.DocID, req.DocMed,
		req.DocOSCAID, req.DocRel, nullable(req.DocLife), lifeDate, verification, SourceOf(req.source), req.requestID,
		nullable(req.idKey), nullable(req.RepMobile), req.DocPhoto, req.LetterIsSPA, nullable(req.DocBodyPhoto),
		nullable(req.DocBarangay))
	h.writeRegistryRow(batch, b, repID, req, &idLast4, verification, now)
	return verification
}

// markBedridden moves an active record to Bedridden/Proxy once a representative
// is registered (applied or queued for approval, per the review settings).
func (h *Handler) markBedridden(ctx context.Context, actor auth.AuthenticatedUser, b *schema.Beneficiary) map[string]any {
	statusResult := map[string]any{}
	if b.RecordStatus != schema.BeneficiaryBedriddenProxy && h.review != nil {
		result, err := h.review.RequestStatusChange(ctx, actor, b.BeneficiaryID, schema.BeneficiaryBedriddenProxy,
			"Authorized representative registered", "")
		if err == nil {
			statusResult["status_applied"], statusResult["status_queued"] = result.Applied, result.Queued
		}
	}
	return statusResult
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
		photo, source, idKey  *string
		body, brgy            *string
		spa                   *bool
		requestID             *gocql.UUID
		visitStatus, visitBy  *string
		visitNotes            *string
		visitedOn             *time.Time
	)
	err := h.session.Query(`SELECT rep_name, relationship, id_type, id_number_last4, auth_status, valid_from,
 valid_until, requested_at, verified_by, verified_at, remarks, beneficiary_condition, home_visit, doc_letter, doc_id,
 doc_med, doc_osca_id, doc_relationship, doc_life, proof_of_life_date, verification_status, doc_photo, source,
 id_key, rep_mobile, letter_is_spa, request_id, doc_body_photo, doc_barangay, visit_status, visited_on,
 visit_validated_by_name, visit_notes
 FROM representatives_by_beneficiary WHERE beneficiary_id = ? AND rep_id = ?`, bid, rid).
		WithContext(ctx).Scan(&d.RepName, &d.Relationship, &d.IDType, &d.IDLast4, &d.AuthStatus, &validFrom, &validUntil,
		&d.RequestedAt, &verifiedBy, &d.VerifiedAt, &d.Remarks, &d.BeneficiaryCondition, &homeVisit, &l, &i, &m,
		&o, &rl, &lf, &lifeDate, &v, &photo, &source, &idKey, &d.RepMobile, &spa, &requestID, &body, &brgy,
		&visitStatus, &visitedOn, &visitBy, &visitNotes)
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
	d.DocPhoto, d.Source, d.LetterIsSPA = str(photo), SourceOf(str(source)), spa != nil && *spa
	d.DocBodyPhoto, d.DocBarangay = str(body), str(brgy)
	d.Stage = StageOf(d.VerificationStatus, d.AuthStatus)
	d.RelationshipDegree = RelationshipDegree(str(d.Relationship))
	d.identity = Identity{Name: d.RepName, IDType: str(d.IDType), Last4: str(d.IDLast4), IDKey: str(idKey)}
	d.VisitStatus, d.VisitValidatedByName, d.VisitNotes = str(visitStatus), str(visitBy), str(visitNotes)
	if visitedOn != nil {
		formatted := visitedOn.Format("2006-01-02")
		d.VisitedOn = &formatted
	}
	d.Validity = ValidityOf(validUntil, h.now())
	d.OnlineAccepted = []string{}
	if requestID != nil {
		formatted := requestID.String()
		d.RequestID = &formatted
		// The reference and the accepted digital copies are extras: the
		// details still load if the request record cannot be read.
		if req, err := h.loadRequest(ctx, *requestID); err == nil {
			d.ReferenceNo = req.ReferenceNo
		}
		if d.Source == SourceApp {
			if files, err := h.requestFiles(ctx, *requestID); err == nil {
				d.OnlineAccepted = acceptedKeys(files)
			}
		}
	}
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

// PrintStub handles POST /api/v1/proxies/{beneficiary}/{rep}/print: records
// in the audit log that the claim stub (folder cover) of an Active
// representative is being printed, and returns the details to print with the
// time of that record.
func (h *Handler) PrintStub(w http.ResponseWriter, r *http.Request) {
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
	if d.Stage != StageActive {
		httpx.Error(w, http.StatusConflict, "Only an Active representative has a claim stub.")
		return
	}
	printedAt := h.now().UTC().Truncate(time.Second)
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_STUB_PRINT",
		EntityType: "representative", EntityID: rid.String(), IPAddress: httpx.ClientIP(r),
		After: map[string]any{"beneficiary_id": bid.String(), "reference_no": d.ReferenceNo},
	})
	httpx.JSON(w, http.StatusOK, map[string]any{"representative": d, "printed_at": printedAt,
		"printed_by": actor.FullName})
}

type updateRequest struct {
	DocLetter   string  `json:"doc_letter"`
	DocID       string  `json:"doc_id"`
	DocMed      string  `json:"doc_med"`
	DocOSCAID   string  `json:"doc_osca_id"`
	DocRel      string  `json:"doc_relationship"`
	DocLife     string  `json:"doc_life"`
	DocPhoto    string  `json:"doc_photo"`
	DocBody     string  `json:"doc_body_photo"`
	DocBarangay string  `json:"doc_barangay"`
	LetterIsSPA *bool   `json:"letter_is_spa"`
	LifeDate    *string `json:"proof_of_life_date"`
	HomeVisit   *bool   `json:"home_visit"`
	Remarks     *string `json:"remarks"`
	Revoke      bool    `json:"revoke"`
	// ValidUntil overrides the quarterly end date (OSCA Head only); empty
	// resets it to the verified date + 90 days.
	ValidUntil *string `json:"valid_until"`
	// Home-visit validation log.
	VisitStatus *string `json:"visit_status"`
	VisitedOn   *string `json:"visited_on"`
	VisitNotes  *string `json:"visit_notes"`
}

// canSetValidity: only the OSCA Head (and the system administrator) may
// change the valid-until date by hand.
func canSetValidity(role schema.UserRole) bool {
	return role == schema.RoleOSCAAdmin || role == schema.RoleSuperAdmin
}

// validityChange works out the valid-until date to write, if any: an
// override, the automatic verified date + 90 days when the representative
// becomes Active without one, or nothing. Existing end dates are kept.
func validityChange(d *Details, raw *string, role schema.UserRole, verification string, now time.Time,
	errs map[string]string) (write bool, until *time.Time) {
	verifiedAt := now
	if d.VerifiedAt != nil && d.VerificationStatus == Verified {
		verifiedAt = *d.VerifiedAt
	}
	if raw != nil {
		if !canSetValidity(role) {
			errs["valid_until"] = "Only the OSCA Head can change the valid-until date."
			return false, nil
		}
		value := strings.TrimSpace(*raw)
		if value == "" {
			if verification != Verified {
				return true, nil
			}
			auto := DefaultValidUntil(verifiedAt)
			return true, &auto
		}
		parsed, err := time.Parse("2006-01-02", value)
		if err != nil {
			errs["valid_until"] = "Use YYYY-MM-DD."
			return false, nil
		}
		if d.ValidFrom != nil && value < *d.ValidFrom {
			errs["valid_until"] = "Valid until cannot be before valid from."
			return false, nil
		}
		return true, &parsed
	}
	if verification == Verified && d.VerificationStatus != Verified && d.ValidUntil == nil {
		auto := DefaultValidUntil(now)
		return true, &auto
	}
	return false, nil
}

// visitChange is the home-visit validation log after an update.
type visitChange struct {
	status, notes string
	on            *time.Time
	by            *gocql.UUID
	byName        *string
}

// homeVisitChange validates the home-visit fields of an update. It reports
// write = false when nothing changed. Marking a visit as done needs its date
// (not in the future); the staff who recorded it is taken from the login.
func homeVisitChange(d *Details, req updateRequest, actor auth.AuthenticatedUser, now time.Time,
	errs map[string]string) (bool, visitChange) {
	if req.VisitStatus == nil && req.VisitedOn == nil && req.VisitNotes == nil {
		return false, visitChange{}
	}
	status, notes, on := d.VisitStatus, d.VisitNotes, str(d.VisitedOn)
	if req.VisitStatus != nil {
		status = strings.ToUpper(strings.TrimSpace(*req.VisitStatus))
	}
	if req.VisitNotes != nil {
		notes = strings.TrimSpace(*req.VisitNotes)
	}
	if req.VisitedOn != nil {
		on = strings.TrimSpace(*req.VisitedOn)
	}
	if status == "" {
		status = VisitPending
	}
	if status != VisitPending && status != VisitDone {
		errs["visit_status"] = "Choose Pending visit or Visited and confirmed."
	}
	if len([]rune(notes)) > MaxVisitNotes {
		errs["visit_notes"] = fmt.Sprintf("Keep the notes under %d characters.", MaxVisitNotes)
	}
	change := visitChange{status: status, notes: notes}
	if status == VisitDone {
		parsed, err := time.Parse("2006-01-02", on)
		switch {
		case on == "":
			errs["visited_on"] = "Enter the date of the visit."
		case err != nil:
			errs["visited_on"] = "Use YYYY-MM-DD."
		case parsed.After(manilaDate(now)):
			errs["visited_on"] = "The visit date cannot be in the future."
		default:
			change.on = &parsed
		}
	} else {
		on = ""
	}
	if status == d.VisitStatus && notes == d.VisitNotes && on == str(d.VisitedOn) {
		return false, change
	}
	if status == VisitDone {
		by, name := actor.UUID(), actor.FullName
		change.by, change.byName = &by, &name
	}
	return true, change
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
		DocOSCAID: d.DocOSCAID, DocRel: d.DocRelationship, DocLife: d.DocLife, DocPhoto: d.DocPhoto,
		DocBodyPhoto: d.DocBodyPhoto, DocBarangay: d.DocBarangay,
		LetterIsSPA: d.LetterIsSPA, IDType: str(d.IDType), source: d.Source, idKey: d.identity.IDKey,
	}
	for _, set := range []struct {
		from string
		to   *string
	}{
		{req.DocOSCAID, &reg.DocOSCAID}, {req.DocRel, &reg.DocRel}, {req.DocLife, &reg.DocLife},
		{req.DocPhoto, &reg.DocPhoto}, {req.DocBody, &reg.DocBodyPhoto}, {req.DocBarangay, &reg.DocBarangay},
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
	if req.LetterIsSPA != nil {
		reg.LetterIsSPA = *req.LetterIsSPA
	}
	errs := validateDocs(&reg, false)
	var lifeDate *time.Time
	if req.LifeDate != nil {
		lifeDate = parseLifeDate(*req.LifeDate, errs)
	}
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	now := h.now().UTC()
	verification := DeriveVerification(reg.docs())
	writeValidity, validUntil := validityChange(d, req.ValidUntil, actor.Role, verification, now, errs)
	writeVisit, visit := homeVisitChange(d, req, actor, now, errs)
	if len(errs) > 0 {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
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
 doc_relationship = ?, doc_life = ?, doc_photo = ?, letter_is_spa = ?, home_visit = ?, verification_status = ?,
 auth_status = ?, doc_body_photo = ?, doc_barangay = ?`
		args := []any{reg.DocLetter, reg.DocID, reg.DocMed, reg.DocOSCAID, reg.DocRel, reg.DocLife, reg.DocPhoto,
			reg.LetterIsSPA, reg.HomeVisit, verification, authStatus, nullable(reg.DocBodyPhoto),
			nullable(reg.DocBarangay)}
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
		if writeValidity {
			query += `, valid_until = ?`
			args = append(args, validUntil)
		}
		if writeVisit {
			query += `, visit_status = ?, visited_on = ?, visit_validated_by = ?, visit_validated_by_name = ?, visit_notes = ?`
			args = append(args, visit.status, visit.on, visit.by, visit.byName, nullable(visit.notes))
		}
		batch.Query(query+` WHERE beneficiary_id = ? AND rep_id = ?`, append(args, bid, rid)...)
	}
	if err := h.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not update the representative")
		return
	}
	after := map[string]any{"doc_letter": reg.DocLetter, "doc_id": reg.DocID, "doc_med": reg.DocMed,
		"doc_osca_id": reg.DocOSCAID, "doc_relationship": reg.DocRel, "doc_life": reg.DocLife,
		"doc_photo": reg.DocPhoto, "doc_body_photo": reg.DocBodyPhoto, "doc_barangay": reg.DocBarangay,
		"letter_is_spa":      reg.LetterIsSPA,
		"proof_of_life_date": req.LifeDate, "status": verification, "auth_status": authStatus}
	if writeValidity && !req.Revoke {
		after["valid_until"] = nil
		if validUntil != nil {
			after["valid_until"] = validUntil.Format("2006-01-02")
		}
	}
	if writeVisit && !req.Revoke {
		after["visit_status"], after["visit_notes"] = visit.status, visit.notes
		after["visited_on"] = nil
		if visit.on != nil {
			after["visited_on"] = visit.on.Format("2006-01-02")
		}
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: action, EntityType: "representative",
		EntityID: rid.String(), IPAddress: httpx.ClientIP(r),
		Before: map[string]any{"doc_letter": d.DocLetter, "doc_id": d.DocID, "doc_med": d.DocMed,
			"doc_osca_id": d.DocOSCAID, "doc_relationship": d.DocRelationship, "doc_life": d.DocLife,
			"doc_photo": d.DocPhoto, "doc_body_photo": d.DocBodyPhoto, "doc_barangay": d.DocBarangay,
			"letter_is_spa":      d.LetterIsSPA,
			"proof_of_life_date": d.ProofOfLifeDate, "status": d.VerificationStatus, "valid_until": d.ValidUntil,
			"visit_status": d.VisitStatus, "visited_on": d.VisitedOn, "visit_notes": d.VisitNotes},
		After: after,
	})
	updated, _, err := h.loadDetails(r.Context(), bid, rid)
	if err != nil {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	httpx.JSON(w, http.StatusOK, updated)
}
