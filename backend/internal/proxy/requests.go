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

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/gocql/gocql"
)

// ErrRequestNotFound is returned for an unknown request.
var ErrRequestNotFound = errors.New("proxy request not found")

// errStatusChanged means someone else changed the request first.
var errStatusChanged = errors.New("the request was changed by someone else")

// Request is one authorized-representative request: sent from the senior app
// (source APP) or created when staff register a walk-in (source WALK_IN).
type Request struct {
	RequestID          string     `json:"request_id"`
	ReferenceNo        string     `json:"reference_no"`
	Source             string     `json:"source"`
	Status             string     `json:"status"`
	BeneficiaryID      string     `json:"beneficiary_id"`
	OSCAID             string     `json:"osca_id"`
	BeneficiaryName    string     `json:"beneficiary_name"`
	BarangayCode       string     `json:"barangay_code"`
	BarangayName       string     `json:"barangay_name"`
	Condition          string     `json:"condition"`
	ConditionDetails   string     `json:"condition_details"`
	HomeVisit          bool       `json:"home_visit"`
	RepName            string     `json:"rep_name"`
	Relationship       string     `json:"relationship"`
	RelationshipDegree string     `json:"relationship_degree"`
	RepMobile          string     `json:"rep_mobile"`
	IDType             string     `json:"id_type"`
	IDLast4            string     `json:"id_number_last4"`
	IDMasked           string     `json:"id_masked"`
	StaffNote          string     `json:"staff_note"`
	DecidedByName      string     `json:"decided_by_name"`
	DecidedAt          *time.Time `json:"decided_at"`
	RepID              string     `json:"rep_id"`
	Resubmitted        bool       `json:"resubmitted"`
	SubmittedAt        time.Time  `json:"submitted_at"`
	UpdatedAt          time.Time  `json:"updated_at"`

	idKey     string
	decidedBy *gocql.UUID
}

// Event is one step of a request's timeline.
type Event struct {
	EventType string    `json:"event_type"`
	Status    string    `json:"status"`
	Note      string    `json:"note"`
	ActorName string    `json:"actor_name"`
	At        time.Time `json:"at"`
}

func (r *Request) setBeneficiary(b *schema.Beneficiary) {
	r.BeneficiaryID = b.BeneficiaryID.String()
	r.OSCAID = str(b.OSCAID)
	r.BeneficiaryName = review.Summarize(b).DisplayName
	r.BarangayCode, r.BarangayName = str(b.BarangayCode), str(b.BarangayName)
}

// finish fills the derived fields.
func (r *Request) finish() {
	r.Source = SourceOf(r.Source)
	r.RelationshipDegree = RelationshipDegree(r.Relationship)
	last4 := r.IDLast4
	r.IDMasked = Mask(&last4)
}

func (r *Request) identity() Identity {
	return Identity{Name: r.RepName, IDType: r.IDType, Last4: r.IDLast4, IDKey: r.idKey}
}

func uuidOrNil(s string) *gocql.UUID {
	id, err := gocql.ParseUUID(s)
	if err != nil {
		return nil
	}
	return &id
}

// ---------- Storage ----------

const requestColumns = `request_id, reference_no, source, status, beneficiary_id, osca_id, beneficiary_name,
 barangay_code, barangay_name, condition, condition_details, home_visit, rep_name, relationship, rep_mobile, id_type,
 id_number_last4, id_key, staff_note, decided_by, decided_by_name, decided_at, rep_id, resubmitted, submitted_at,
 updated_at`

// nextReference returns the next reference number of the year (PRX-2026-00001),
// from id_sequences with a lightweight transaction.
func (h *Handler) nextReference(ctx context.Context, year int) (string, error) {
	name := fmt.Sprintf("proxy_request_%d", year)
	for attempt := 0; attempt < 20; attempt++ {
		var last int64
		err := h.session.Query(`SELECT last_value FROM id_sequences WHERE sequence_name = ?`, name).
			WithContext(ctx).Scan(&last)
		if errors.Is(err, gocql.ErrNotFound) {
			applied, err := h.session.Query(`INSERT INTO id_sequences (sequence_name, last_value) VALUES (?, 1) IF NOT EXISTS`,
				name).WithContext(ctx).MapScanCAS(map[string]any{})
			if err != nil {
				return "", fmt.Errorf("start reference sequence: %w", err)
			}
			if applied {
				return ReferenceNo(year, 1), nil
			}
			continue
		}
		if err != nil {
			return "", fmt.Errorf("read reference sequence: %w", err)
		}
		applied, err := h.session.Query(`UPDATE id_sequences SET last_value = ? WHERE sequence_name = ? IF last_value = ?`,
			last+1, name, last).WithContext(ctx).MapScanCAS(map[string]any{})
		if err != nil {
			return "", fmt.Errorf("advance reference sequence: %w", err)
		}
		if applied {
			return ReferenceNo(year, last+1), nil
		}
	}
	return "", errors.New("reference sequence is busy")
}

// loadRequest reads one request.
func (h *Handler) loadRequest(ctx context.Context, id gocql.UUID) (*Request, error) {
	var (
		r                                            Request
		rid, bid                                     gocql.UUID
		reference, source, status, osca, name        *string
		brgyCode, brgyName, condition, details       *string
		repName, relationship, mobile, idType, last4 *string
		idKey, note, decidedByName                   *string
		homeVisit, resubmitted                       *bool
		decidedBy, repID                             *gocql.UUID
		submittedAt, updatedAt                       *time.Time
	)
	err := h.session.Query(`SELECT `+requestColumns+` FROM proxy_requests_by_id WHERE request_id = ?`, id).
		WithContext(ctx).Scan(&rid, &reference, &source, &status, &bid, &osca, &name, &brgyCode, &brgyName, &condition,
		&details, &homeVisit, &repName, &relationship, &mobile, &idType, &last4, &idKey, &note, &decidedBy,
		&decidedByName, &r.DecidedAt, &repID, &resubmitted, &submittedAt, &updatedAt)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, ErrRequestNotFound
	}
	if err != nil {
		return nil, fmt.Errorf("load proxy request: %w", err)
	}
	r.RequestID, r.BeneficiaryID = rid.String(), bid.String()
	r.ReferenceNo, r.Source, r.Status, r.OSCAID, r.BeneficiaryName = str(reference), str(source), str(status), str(osca), str(name)
	r.BarangayCode, r.BarangayName, r.Condition, r.ConditionDetails = str(brgyCode), str(brgyName), str(condition), str(details)
	r.RepName, r.Relationship, r.RepMobile, r.IDType, r.IDLast4 = str(repName), str(relationship), str(mobile), str(idType), str(last4)
	r.idKey, r.StaffNote, r.DecidedByName = str(idKey), str(note), str(decidedByName)
	r.HomeVisit, r.Resubmitted = homeVisit != nil && *homeVisit, resubmitted != nil && *resubmitted
	r.decidedBy = decidedBy
	if repID != nil {
		r.RepID = repID.String()
	}
	if submittedAt != nil {
		r.SubmittedAt = *submittedAt
	}
	if updatedAt != nil {
		r.UpdatedAt = *updatedAt
	}
	r.finish()
	return &r, nil
}

// latestRequest returns a senior's newest request, or nil.
func (h *Handler) latestRequest(ctx context.Context, bid gocql.UUID) (*Request, error) {
	var id gocql.UUID
	err := h.session.Query(`SELECT request_id FROM proxy_requests_by_beneficiary WHERE beneficiary_id = ? LIMIT 1`, bid).
		WithContext(ctx).Scan(&id)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("latest proxy request: %w", err)
	}
	r, err := h.loadRequest(ctx, id)
	if errors.Is(err, ErrRequestNotFound) {
		return nil, nil
	}
	return r, err
}

// listByStatus reads one status partition, newest activity first.
func (h *Handler) listByStatus(ctx context.Context, status string) ([]Request, error) {
	iter := h.session.Query(`SELECT request_id, updated_at, reference_no, source, beneficiary_id, osca_id,
 beneficiary_name, barangay_code, barangay_name, condition, home_visit, rep_name, relationship, rep_mobile, id_type,
 id_number_last4, id_key, resubmitted, submitted_at FROM proxy_requests_by_status WHERE status = ?`, status).
		WithContext(ctx).Iter()
	var out []Request
	for {
		var (
			r                                            Request
			rid, bid                                     gocql.UUID
			updatedAt, submittedAt                       *time.Time
			reference, source, osca, name                *string
			brgyCode, brgyName, condition                *string
			repName, relationship, mobile, idType, last4 *string
			idKey                                        *string
			homeVisit, resubmitted                       *bool
		)
		if !iter.Scan(&rid, &updatedAt, &reference, &source, &bid, &osca, &name, &brgyCode, &brgyName, &condition,
			&homeVisit, &repName, &relationship, &mobile, &idType, &last4, &idKey, &resubmitted, &submittedAt) {
			break
		}
		r.RequestID, r.BeneficiaryID, r.Status = rid.String(), bid.String(), status
		r.ReferenceNo, r.Source, r.OSCAID, r.BeneficiaryName = str(reference), str(source), str(osca), str(name)
		r.BarangayCode, r.BarangayName, r.Condition = str(brgyCode), str(brgyName), str(condition)
		r.RepName, r.Relationship, r.RepMobile, r.IDType, r.IDLast4 = str(repName), str(relationship), str(mobile), str(idType), str(last4)
		r.idKey = str(idKey)
		r.HomeVisit, r.Resubmitted = homeVisit != nil && *homeVisit, resubmitted != nil && *resubmitted
		if updatedAt != nil {
			r.UpdatedAt = *updatedAt
		}
		if submittedAt != nil {
			r.SubmittedAt = *submittedAt
		}
		r.finish()
		out = append(out, r)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("list proxy requests: %w", err)
	}
	return out, nil
}

// RequestCounts returns the number of requests per status and in total.
func (h *Handler) RequestCounts(ctx context.Context) (map[string]int64, error) {
	counts := map[string]int64{}
	var total int64
	for _, s := range RequestStatuses {
		var n int64
		if err := h.session.Query(`SELECT COUNT(*) FROM proxy_requests_by_status WHERE status = ?`, s).
			WithContext(ctx).Scan(&n); err != nil {
			return nil, fmt.Errorf("count proxy requests: %w", err)
		}
		counts[s] = n
		total += n
	}
	counts["ALL"] = total
	return counts, nil
}

// requestEvents returns a request's timeline, oldest first.
func (h *Handler) requestEvents(ctx context.Context, id gocql.UUID) ([]Event, error) {
	iter := h.session.Query(`SELECT event_id, event_type, status, note, actor_name FROM proxy_request_events
 WHERE request_id = ?`, id).WithContext(ctx).Iter()
	events := []Event{}
	for {
		var (
			eventID                         gocql.UUID
			eventType, status, note, author *string
		)
		if !iter.Scan(&eventID, &eventType, &status, &note, &author) {
			break
		}
		events = append(events, Event{EventType: str(eventType), Status: str(status), Note: str(note),
			ActorName: str(author), At: eventID.Time().UTC()})
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("proxy request timeline: %w", err)
	}
	return events, nil
}

// writeRequestRows adds the request's rows (main table, status list, the
// senior's list) to batch. The old status row is not removed here.
func (h *Handler) writeRequestRows(batch *gocql.Batch, r *Request, id gocql.UUID) {
	bid := uuidOrNil(r.BeneficiaryID)
	repID := uuidOrNil(r.RepID)
	batch.Query(`INSERT INTO proxy_requests_by_id (`+requestColumns+`)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, r.ReferenceNo, SourceOf(r.Source), r.Status, bid, nullable(r.OSCAID), r.BeneficiaryName,
		nullable(r.BarangayCode), nullable(r.BarangayName), r.Condition, nullable(r.ConditionDetails), r.HomeVisit,
		r.RepName, r.Relationship, nullable(r.RepMobile), nullable(r.IDType), nullable(r.IDLast4), nullable(r.idKey),
		nullable(r.StaffNote), r.decidedBy, nullable(r.DecidedByName), r.DecidedAt, repID, r.Resubmitted,
		r.SubmittedAt, r.UpdatedAt)
	batch.Query(`INSERT INTO proxy_requests_by_status (status, updated_at, request_id, reference_no, source,
 beneficiary_id, osca_id, beneficiary_name, barangay_code, barangay_name, condition, home_visit, rep_name,
 relationship, rep_mobile, id_type, id_number_last4, id_key, resubmitted, submitted_at)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		r.Status, r.UpdatedAt, id, r.ReferenceNo, SourceOf(r.Source), bid, nullable(r.OSCAID), r.BeneficiaryName,
		nullable(r.BarangayCode), nullable(r.BarangayName), r.Condition, r.HomeVisit, r.RepName, r.Relationship,
		nullable(r.RepMobile), nullable(r.IDType), nullable(r.IDLast4), nullable(r.idKey), r.Resubmitted,
		r.SubmittedAt)
	batch.Query(`INSERT INTO proxy_requests_by_beneficiary (beneficiary_id, request_id, reference_no, status, updated_at)
 VALUES (?, ?, ?, ?, ?)`, bid, id, r.ReferenceNo, r.Status, r.UpdatedAt)
}

func addEvent(batch *gocql.Batch, id gocql.UUID, eventType, status, note, actorName string) {
	batch.Query(`INSERT INTO proxy_request_events (request_id, event_id, event_type, status, note, actor_name)
 VALUES (?, ?, ?, ?, ?, ?)`, id, gocql.TimeUUID(), eventType, status, nullable(note), nullable(actorName))
}

// writeNewRequest adds a new request and its first timeline event to batch.
func (h *Handler) writeNewRequest(batch *gocql.Batch, r *Request, id gocql.UUID, eventType, note, actorName string) {
	h.writeRequestRows(batch, r, id)
	addEvent(batch, id, eventType, r.Status, note, actorName)
}

// transition moves a request from oldStatus to r.Status (r already holds the
// new values). A lightweight transaction makes sure nobody changed the status
// in between; then one batch rewrites the rows, adds the timeline event and
// whatever extra writes the caller adds.
func (h *Handler) transition(ctx context.Context, r *Request, oldStatus string, oldUpdatedAt time.Time,
	eventType, note, actorName string, extra func(*gocql.Batch)) error {
	id, err := gocql.ParseUUID(r.RequestID)
	if err != nil {
		return ErrRequestNotFound
	}
	applied, err := h.session.Query(`UPDATE proxy_requests_by_id SET status = ?, updated_at = ? WHERE request_id = ?
 IF status = ?`, r.Status, r.UpdatedAt, id, oldStatus).WithContext(ctx).MapScanCAS(map[string]any{})
	if err != nil {
		return fmt.Errorf("claim proxy request: %w", err)
	}
	if !applied {
		return errStatusChanged
	}
	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`DELETE FROM proxy_requests_by_status WHERE status = ? AND updated_at = ? AND request_id = ?`,
		oldStatus, oldUpdatedAt, id)
	h.writeRequestRows(batch, r, id)
	addEvent(batch, id, eventType, r.Status, note, actorName)
	if extra != nil {
		extra(batch)
	}
	if err := h.session.ExecuteBatch(batch); err != nil {
		// Give the request back so it can be tried again.
		if _, undoErr := h.session.Query(`UPDATE proxy_requests_by_id SET status = ?, updated_at = ? WHERE request_id = ?
 IF status = ?`, oldStatus, oldUpdatedAt, id, r.Status).WithContext(ctx).MapScanCAS(map[string]any{}); undoErr != nil {
			return fmt.Errorf("save proxy request: %w (undo failed: %v)", err, undoErr)
		}
		return fmt.Errorf("save proxy request: %w", err)
	}
	return nil
}

// stamp is the current time at the database's precision (milliseconds), so a
// value kept in memory matches the stored clustering key.
func (h *Handler) stamp() time.Time { return h.now().UTC().Truncate(time.Millisecond) }

// ---------- Automatic checks ----------

// openRequests returns every request that is for review or waiting for a fix.
func (h *Handler) openRequests(ctx context.Context) ([]Request, error) {
	var all []Request
	for _, s := range []string{RequestForReview, RequestIncomplete} {
		rows, err := h.listByStatus(ctx, s)
		if err != nil {
			return nil, err
		}
		all = append(all, rows...)
	}
	return all, nil
}

// duplicatesOf describes other open requests that look like r.
func duplicatesOf(r *Request, open []Request) []string {
	var out []string
	for _, o := range open {
		if o.RequestID == r.RequestID {
			continue
		}
		switch {
		case o.BeneficiaryID == r.BeneficiaryID:
			out = append(out, o.ReferenceNo+" is another open request for this senior")
		case SameRepresentative(r.identity(), o.identity()):
			out = append(out, o.ReferenceNo+" names the same representative for another senior")
		case r.RepMobile != "" && o.RepMobile == r.RepMobile:
			out = append(out, o.ReferenceNo+" uses the same mobile number for another senior")
		}
	}
	return out
}

// requestChecks runs the automatic checks of a request that is waiting for a decision.
func (h *Handler) requestChecks(ctx context.Context, r *Request, b *schema.Beneficiary) ([]Check, error) {
	active, err := h.ActiveCount(ctx, b.BeneficiaryID)
	if err != nil {
		return nil, err
	}
	covered, err := h.Coverage(ctx, r.identity(), b.BeneficiaryID)
	if err != nil {
		return nil, err
	}
	open, err := h.openRequests(ctx)
	if err != nil {
		return nil, err
	}
	checks := EvaluateChecks(CheckInput{RecordStatus: b.RecordStatus, ActiveReps: active, Relationship: r.Relationship,
		OtherSeniors: covered, Duplicates: duplicatesOf(r, open)})
	if r.Source == SourceApp {
		id, _ := gocql.ParseUUID(r.RequestID)
		files, err := h.requestFiles(ctx, id)
		if err != nil {
			return nil, err
		}
		checks = append(checks, DocumentCheck(files))
	}
	return checks, nil
}

// ---------- Staff endpoints ----------

// requestFilter is the staff list's filter.
type requestFilter struct {
	barangay, condition, source, query string
	homeVisit                          *bool
	from, to                           *time.Time
}

func (f requestFilter) match(r Request) bool {
	if f.barangay != "" && !strings.EqualFold(f.barangay, r.BarangayCode) && !strings.EqualFold(f.barangay, r.BarangayName) {
		return false
	}
	if f.condition != "" && !strings.EqualFold(f.condition, r.Condition) {
		return false
	}
	if f.source != "" && !strings.EqualFold(f.source, r.Source) {
		return false
	}
	if f.homeVisit != nil && *f.homeVisit != r.HomeVisit {
		return false
	}
	if f.from != nil && r.SubmittedAt.Before(*f.from) {
		return false
	}
	if f.to != nil && !r.SubmittedAt.Before(f.to.Add(24*time.Hour)) {
		return false
	}
	if f.query != "" {
		q := strings.ToLower(f.query)
		hay := strings.ToLower(strings.Join([]string{r.ReferenceNo, r.BeneficiaryName, r.OSCAID, r.RepName}, " "))
		if !strings.Contains(hay, q) {
			return false
		}
	}
	return true
}

// ListRequests handles GET /api/v1/proxy-requests?status=&barangay=&condition=&source=&home_visit=&from=&to=&q=&page=&page_size=.
// status is FOR_REVIEW (default), INCOMPLETE, VERIFIED, DENIED or ALL. Mobile numbers are masked.
func (h *Handler) ListRequests(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	status := strings.ToUpper(q.Get("status"))
	if status == "" {
		status = RequestForReview
	}
	statuses := []string{status}
	if status == "ALL" {
		statuses = RequestStatuses
	} else if !oneOf(status, RequestStatuses) {
		httpx.Error(w, http.StatusBadRequest, "status must be FOR_REVIEW, INCOMPLETE, VERIFIED, DENIED or ALL")
		return
	}
	filter := requestFilter{barangay: strings.TrimSpace(q.Get("barangay")), condition: q.Get("condition"),
		source: q.Get("source"), query: strings.TrimSpace(q.Get("q"))}
	if raw := q.Get("home_visit"); raw != "" {
		v := raw == "true"
		filter.homeVisit = &v
	}
	for name, target := range map[string]**time.Time{"from": &filter.from, "to": &filter.to} {
		if raw := q.Get(name); raw != "" {
			parsed, err := time.Parse("2006-01-02", raw)
			if err != nil {
				httpx.Error(w, http.StatusBadRequest, name+" must be YYYY-MM-DD")
				return
			}
			*target = &parsed
		}
	}
	page, pageSize := 1, 25
	if parsed, err := strconv.Atoi(q.Get("page")); err == nil && parsed > 0 {
		page = parsed
	}
	if parsed, err := strconv.Atoi(q.Get("page_size")); err == nil && parsed > 0 && parsed <= 100 {
		pageSize = parsed
	}
	var rows []Request
	for _, s := range statuses {
		part, err := h.listByStatus(r.Context(), s)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not load the proxy requests")
			return
		}
		for _, row := range part {
			if filter.match(row) {
				row.RepMobile = MaskMobile(row.RepMobile)
				rows = append(rows, row)
			}
		}
	}
	sort.SliceStable(rows, func(a, b int) bool { return rows[a].UpdatedAt.After(rows[b].UpdatedAt) })
	counts, err := h.RequestCounts(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not count the proxy requests")
		return
	}
	start := min((page-1)*pageSize, len(rows))
	end := min(start+pageSize, len(rows))
	data := rows[start:end]
	if data == nil {
		data = []Request{}
	}
	httpx.JSON(w, http.StatusOK, map[string]any{
		"data": data, "page": page, "page_size": pageSize, "total": len(rows),
		"total_pages": (len(rows) + pageSize - 1) / pageSize, "counts": counts,
	})
}

// CountsHandler handles GET /api/v1/proxy-requests/counts (sidebar badge, overview card).
func (h *Handler) CountsHandler(w http.ResponseWriter, r *http.Request) {
	counts, err := h.RequestCounts(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not count the proxy requests")
		return
	}
	httpx.JSON(w, http.StatusOK, counts)
}

func requestID(w http.ResponseWriter, r *http.Request) (gocql.UUID, bool) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid request ID")
		return id, false
	}
	return id, true
}

// RequestDetails handles GET /api/v1/proxy-requests/{id}: the request, the
// senior, the automatic checks, the timeline and the registered representative.
// Shows the mobile number and is audit-logged.
func (h *Handler) RequestDetails(w http.ResponseWriter, r *http.Request) {
	id, ok := requestID(w, r)
	if !ok {
		return
	}
	req, err := h.loadRequest(r.Context(), id)
	if errors.Is(err, ErrRequestNotFound) {
		httpx.Error(w, http.StatusNotFound, "request not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the request")
		return
	}
	bid, _ := gocql.ParseUUID(req.BeneficiaryID)
	b, err := h.records.GetByID(r.Context(), bid)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the senior's record")
		return
	}
	checks := []Check{}
	if CanDecide(req.Status) {
		if checks, err = h.requestChecks(r.Context(), req, b); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not run the automatic checks")
			return
		}
	}
	timeline, err := h.requestEvents(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the timeline")
		return
	}
	files, err := h.requestFiles(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the files")
		return
	}
	var representative map[string]any
	if rid := uuidOrNil(req.RepID); rid != nil {
		if d, _, err := h.loadDetails(r.Context(), bid, *rid); err == nil {
			representative = map[string]any{"rep_id": d.RepID, "stage": d.Stage,
				"verification_status": d.VerificationStatus, "auth_status": d.AuthStatus}
		}
	}
	senior := review.Summarize(b)
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_REQUEST_VIEW",
		EntityType: "proxy_request", EntityID: id.String(), IPAddress: httpx.ClientIP(r),
		After: map[string]any{"beneficiary_id": req.BeneficiaryID, "reference_no": req.ReferenceNo},
	})
	httpx.JSON(w, http.StatusOK, map[string]any{
		"request": req, "senior": senior, "record_status": b.RecordStatus, "checks": checks,
		"can_decide": CanDecide(req.Status), "can_verify": CanDecide(req.Status) && !Blocked(checks),
		"timeline": timeline, "representative": representative, "files": files, "requirements": Requirements,
	})
}

// defaultDocs are the document statuses of a representative created from a
// verified online request: everything still to be brought to the office. The
// medical certificate is needed only when the senior is bedridden or ill.
func defaultDocs(condition string) registerRequest {
	med := DocMissing
	if condition == "MOBILITY_IMPAIRED" || condition == "OTHER" {
		med = DocNotRequired
	}
	return registerRequest{DocLetter: DocMissing, DocID: DocMissing, DocMed: med, DocOSCAID: DocMissing,
		DocRel: DocMissing, DocPhoto: DocMissing, DocBodyPhoto: DocMissing, DocBarangay: DocNotRequired}
}

// Decide handles POST /api/v1/proxy-requests/{id}/decision
// {"decision": "VERIFIED" | "INCOMPLETE" | "DENIED", "note": "..."}.
// A note is required for Incomplete and Denied. Verified is refused while a
// blocking check fails; it registers the representative with every document
// still missing, for the office visit.
func (h *Handler) Decide(w http.ResponseWriter, r *http.Request) {
	id, ok := requestID(w, r)
	if !ok {
		return
	}
	var body struct {
		Decision string `json:"decision"`
		Note     string `json:"note"`
	}
	if err := httpx.Decode(w, r, &body); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	decision := strings.ToUpper(strings.TrimSpace(body.Decision))
	note := strings.TrimSpace(body.Note)
	if decision != RequestVerified && decision != RequestIncomplete && decision != RequestDenied {
		httpx.Error(w, http.StatusBadRequest, "decision must be VERIFIED, INCOMPLETE or DENIED")
		return
	}
	if len([]rune(note)) > 500 {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "The note is too long.",
			"fields": map[string]string{"note": "Use at most 500 characters."}})
		return
	}
	if note == "" && decision != RequestVerified {
		msg := "Write what is missing or wrong, so the senior can fix it."
		if decision == RequestDenied {
			msg = "Write the reason for the denial."
		}
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": msg, "fields": map[string]string{"note": msg}})
		return
	}
	req, err := h.loadRequest(r.Context(), id)
	if errors.Is(err, ErrRequestNotFound) {
		httpx.Error(w, http.StatusNotFound, "request not found")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the request")
		return
	}
	if !CanDecide(req.Status) {
		httpx.Error(w, http.StatusConflict, "This request was already decided.")
		return
	}
	bid, _ := gocql.ParseUUID(req.BeneficiaryID)
	b, err := h.records.GetByID(r.Context(), bid)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the senior's record")
		return
	}
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	var extra func(*gocql.Batch)
	if decision == RequestVerified {
		checks, err := h.requestChecks(r.Context(), req, b)
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not run the automatic checks")
			return
		}
		if Blocked(checks) {
			httpx.JSON(w, http.StatusConflict, map[string]any{
				"error": "This request cannot be verified until the blocking checks are resolved.", "checks": checks})
			return
		}
	}

	oldStatus, oldUpdatedAt := req.Status, req.UpdatedAt
	now := h.stamp()
	decidedBy := actor.UUID()
	req.Status, req.StaffNote, req.UpdatedAt = decision, note, now
	req.decidedBy, req.DecidedByName, req.DecidedAt = &decidedBy, actor.FullName, &now
	eventType := map[string]string{RequestVerified: "VERIFIED", RequestIncomplete: "MARKED_INCOMPLETE",
		RequestDenied: "DENIED"}[decision]
	if decision == RequestVerified {
		repID := gocql.TimeUUID()
		req.RepID = repID.String()
		rep := defaultDocs(req.Condition)
		rep.RepName, rep.Relationship, rep.IDType, rep.Condition = req.RepName, req.Relationship, req.IDType, req.Condition
		rep.HomeVisit, rep.RepMobile, rep.source, rep.idKey, rep.requestID = req.HomeVisit, req.RepMobile, SourceApp, req.idKey, &id
		rep.Remarks = "Online request " + req.ReferenceNo + " verified"
		extra = func(batch *gocql.Batch) {
			h.insertRepresentative(batch, b, repID, rep, req.IDLast4, nil, nil, actor, now)
		}
	}
	if err := h.transition(r.Context(), req, oldStatus, oldUpdatedAt, eventType, note, actor.FullName, extra); err != nil {
		if errors.Is(err, errStatusChanged) {
			httpx.Error(w, http.StatusConflict, "Someone else updated this request. Reload it and try again.")
			return
		}
		httpx.Error(w, http.StatusInternalServerError, "could not save the decision")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_REQUEST_DECIDE",
		EntityType: "proxy_request", EntityID: id.String(), IPAddress: httpx.ClientIP(r),
		Before: map[string]any{"status": oldStatus},
		After: map[string]any{"status": decision, "note": note, "reference_no": req.ReferenceNo,
			"beneficiary_id": req.BeneficiaryID, "rep_id": req.RepID},
	})
	result := map[string]any{"request": req}
	if decision == RequestVerified {
		result["status_change"] = h.markBedridden(r.Context(), actor, b)
	}
	httpx.JSON(w, http.StatusOK, result)
}

// ForReview returns the requests waiting for a staff decision (for the bell).
func (h *Handler) ForReview(ctx context.Context) ([]Request, error) {
	return h.listByStatus(ctx, RequestForReview)
}

// ---------- Senior app (called after the OSCA ID and birth date were checked) ----------

// RequestInput is what the senior app sends to submit or fix a request.
type RequestInput struct {
	Condition        string `json:"condition"`
	ConditionDetails string `json:"condition_details"`
	HomeVisit        bool   `json:"home_visit"`
	RepName          string `json:"rep_name"`
	Relationship     string `json:"relationship"`
	RepMobile        string `json:"rep_mobile"`
	IDType           string `json:"id_type"`
	IDNumber         string `json:"id_number"`
	Confirmed        bool   `json:"confirmed"`
}

// Normalize trims and checks the input; it returns the fields to correct.
func (in *RequestInput) Normalize() map[string]string {
	errs := map[string]string{}
	in.Condition = strings.ToUpper(strings.TrimSpace(in.Condition))
	in.ConditionDetails = strings.TrimSpace(in.ConditionDetails)
	in.RepName = strings.Join(strings.Fields(in.RepName), " ")
	in.Relationship = strings.ToUpper(strings.TrimSpace(in.Relationship))
	in.IDType = strings.TrimSpace(in.IDType)
	if !oneOf(in.Condition, conditions) {
		errs["condition"] = "Choose the senior's condition."
	}
	if in.Condition == "OTHER" && in.ConditionDetails == "" {
		errs["condition_details"] = "Describe the senior's condition."
	}
	if len([]rune(in.ConditionDetails)) > 200 {
		errs["condition_details"] = "Use at most 200 characters."
	}
	if in.RepName == "" || len([]rune(in.RepName)) > 120 {
		errs["rep_name"] = "Enter the representative's full name."
	}
	if !oneOf(in.Relationship, relationships) {
		errs["relationship"] = "Choose the relationship."
	}
	if in.RepMobile = NormalizeMobile(in.RepMobile); in.RepMobile == "" {
		errs["rep_mobile"] = "Enter a mobile number like 09171234567."
	}
	if !oneOf(in.IDType, IDTypes) {
		errs["id_type"] = "Choose the representative's valid ID."
	}
	if n := len(normalizeIDNumber(in.IDNumber)); n < 4 || n > 30 {
		errs["id_number"] = "Enter the ID number exactly as printed."
	}
	if !in.Confirmed {
		errs["confirmed"] = "Please confirm that the information is true."
	}
	return errs
}

// FieldErrors is returned when the input has fields to correct.
type FieldErrors map[string]string

func (f FieldErrors) Error() string { return "please correct the highlighted fields" }

// RuleError is a refusal the app shows as a message; Reason is a stable code.
type RuleError struct {
	Reason  string
	Message string
	After   *time.Time
}

func (e *RuleError) Error() string { return e.Message }

func (h *Handler) apply(r *Request, in RequestInput) {
	r.Condition, r.ConditionDetails, r.HomeVisit = in.Condition, in.ConditionDetails, in.HomeVisit
	r.RepName, r.Relationship, r.RepMobile, r.IDType = in.RepName, in.Relationship, in.RepMobile, in.IDType
	r.IDLast4, r.idKey = last4(in.IDNumber), IDKey(h.idKey, in.IDType, in.IDNumber)
}

// representativeRow is a registered representative of a senior.
type representativeRow struct {
	repID                                  gocql.UUID
	name, relationship, auth, verification string
	source                                 string
	homeVisit                              bool
}

// representativesOf lists a senior's registered representatives.
func (h *Handler) representativesOf(ctx context.Context, bid gocql.UUID) ([]representativeRow, error) {
	iter := h.session.Query(`SELECT rep_id, rep_name, relationship, auth_status, verification_status, source, home_visit
 FROM representatives_by_beneficiary WHERE beneficiary_id = ?`, bid).WithContext(ctx).Iter()
	var out []representativeRow
	for {
		var (
			row                                                representativeRow
			name, relationship, authStatus, verification, from *string
			homeVisit                                          *bool
		)
		if !iter.Scan(&row.repID, &name, &relationship, &authStatus, &verification, &from, &homeVisit) {
			break
		}
		row.name, row.relationship, row.auth, row.verification = str(name), str(relationship), str(authStatus), str(verification)
		row.source, row.homeVisit = SourceOf(str(from)), homeVisit != nil && *homeVisit
		out = append(out, row)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("list representatives: %w", err)
	}
	return out, nil
}

// SeniorProxy is the representative card of the senior app.
//
//   - RequestStatus is set while an online request is open or after a denial;
//   - Stage is set once a representative is registered (AWAITING_DOCUMENTS,
//     DOCUMENTS_CHECKING, ACTIVE, or REVOKED);
//   - neither is set when the senior has no representative and no request.
type SeniorProxy struct {
	Source         string     `json:"source,omitempty"`
	ReferenceNo    string     `json:"reference_no,omitempty"`
	RequestStatus  string     `json:"request_status,omitempty"`
	Stage          string     `json:"stage,omitempty"`
	RepName        string     `json:"rep_name,omitempty"`
	Relationship   string     `json:"relationship,omitempty"`
	HomeVisit      bool       `json:"home_visit"`
	StaffNote      string     `json:"staff_note,omitempty"`
	UpdatedAt      *time.Time `json:"updated_at,omitempty"`
	CanSubmit      bool       `json:"can_submit"`
	SubmitBlock    string     `json:"submit_block,omitempty"`
	CanSubmitAfter *time.Time `json:"can_submit_after,omitempty"`
}

// SeniorView builds the representative card for a senior.
func (h *Handler) SeniorView(ctx context.Context, b *schema.Beneficiary) (*SeniorProxy, *Request, error) {
	latest, err := h.latestRequest(ctx, b.BeneficiaryID)
	if err != nil {
		return nil, nil, err
	}
	reps, err := h.representativesOf(ctx, b.BeneficiaryID)
	if err != nil {
		return nil, nil, err
	}
	var active *representativeRow
	activeCount := 0
	for i := range reps {
		if StageOf(reps[i].verification, reps[i].auth) != StageRevoked {
			activeCount++
			if active == nil {
				active = &reps[i]
			}
		}
	}
	view := &SeniorProxy{}
	switch {
	case latest != nil && (latest.Status == RequestForReview || latest.Status == RequestIncomplete):
		h.fromRequest(view, latest)
	case active != nil:
		view.Source, view.Stage = active.source, StageOf(active.verification, active.auth)
		view.RepName, view.Relationship, view.HomeVisit = active.name, active.relationship, active.homeVisit
		if latest != nil && latest.RepID == active.repID.String() {
			view.ReferenceNo, view.RequestStatus = latest.ReferenceNo, latest.Status
			updated := latest.UpdatedAt
			view.UpdatedAt = &updated
		}
	case latest != nil:
		h.fromRequest(view, latest)
		if latest.Status == RequestVerified {
			view.Stage = StageRevoked // verified, but the representative was revoked since
		}
	}
	var last *Latest
	if latest != nil {
		last = &Latest{Status: latest.Status, DecidedAt: latest.DecidedAt}
	}
	view.SubmitBlock = SubmitBlockReason(b.RecordStatus, last, activeCount, h.now())
	view.CanSubmit = view.SubmitBlock == ""
	if view.SubmitBlock == BlockRecentlyDenied && latest.DecidedAt != nil {
		after := latest.DecidedAt.Add(DenialCooldown)
		view.CanSubmitAfter = &after
	}
	return view, latest, nil
}

func (h *Handler) fromRequest(view *SeniorProxy, r *Request) {
	view.Source, view.ReferenceNo, view.RequestStatus = r.Source, r.ReferenceNo, r.Status
	view.RepName, view.Relationship, view.HomeVisit = r.RepName, r.Relationship, r.HomeVisit
	view.StaffNote = r.StaffNote
	updated := r.UpdatedAt
	view.UpdatedAt = &updated
}

// PublicRequest is the senior's latest request as the app shows it. The mobile
// number is shown in full only while the request waits for a fix (to fill the
// form again); the ID number is never returned, only its last four characters.
type PublicRequest struct {
	ReferenceNo      string     `json:"reference_no"`
	Source           string     `json:"source"`
	Status           string     `json:"status"`
	Condition        string     `json:"condition"`
	ConditionDetails string     `json:"condition_details"`
	HomeVisit        bool       `json:"home_visit"`
	RepName          string     `json:"rep_name"`
	Relationship     string     `json:"relationship"`
	RepMobile        string     `json:"rep_mobile"`
	IDType           string     `json:"id_type"`
	IDLast4          string     `json:"id_number_last4"`
	StaffNote        string     `json:"staff_note"`
	SubmittedAt      time.Time  `json:"submitted_at"`
	UpdatedAt        time.Time  `json:"updated_at"`
	DecidedAt        *time.Time `json:"decided_at"`
	Timeline         []Event    `json:"timeline"`
	// Files are the uploaded documents (names and reviews only, never the bytes).
	Files []File `json:"files"`
}

// SeniorStatus returns the card and the latest request with its timeline.
// Staff names are left out of the timeline.
func (h *Handler) SeniorStatus(ctx context.Context, b *schema.Beneficiary) (*SeniorProxy, *PublicRequest, error) {
	view, latest, err := h.SeniorView(ctx, b)
	if err != nil || latest == nil {
		return view, nil, err
	}
	id, _ := gocql.ParseUUID(latest.RequestID)
	events, err := h.requestEvents(ctx, id)
	if err != nil {
		return nil, nil, err
	}
	for i := range events {
		events[i].ActorName = ""
		if events[i].EventType == "WALK_IN_REGISTERED" {
			events[i].Note = "" // staff remarks stay internal
		}
	}
	mobile := MaskMobile(latest.RepMobile)
	if latest.Status == RequestIncomplete {
		mobile = latest.RepMobile
	}
	files, err := h.requestFiles(ctx, id)
	if err != nil {
		return nil, nil, err
	}
	for i := range files {
		files[i].ReviewedByName = "" // staff names stay internal
	}
	return view, &PublicRequest{
		ReferenceNo: latest.ReferenceNo, Source: latest.Source, Status: latest.Status, Condition: latest.Condition,
		ConditionDetails: latest.ConditionDetails, HomeVisit: latest.HomeVisit, RepName: latest.RepName,
		Relationship: latest.Relationship, RepMobile: mobile, IDType: latest.IDType, IDLast4: latest.IDLast4,
		StaffNote: latest.StaffNote, SubmittedAt: latest.SubmittedAt, UpdatedAt: latest.UpdatedAt,
		DecidedAt: latest.DecidedAt, Timeline: events, Files: files,
	}, nil
}

var blockMessages = map[string]string{
	BlockOpenRequest:       "You already have a request. Please check its status.",
	BlockHasRepresentative: "You already have an authorized representative. Please visit the OSCA office to change it.",
	BlockRecentlyDenied:    "Your last request was denied. You may send a new request after 30 days, or visit the OSCA office.",
	BlockRecordStatus:      "A representative cannot be registered for this record. Please visit the OSCA office.",
}

// SubmitFromApp creates an online request for a senior whose OSCA ID and
// birth date were already checked.
func (h *Handler) SubmitFromApp(ctx context.Context, b *schema.Beneficiary, in RequestInput, ip string) (*Request, error) {
	if errs := in.Normalize(); len(errs) > 0 {
		return nil, FieldErrors(errs)
	}
	view, _, err := h.SeniorView(ctx, b)
	if err != nil {
		return nil, err
	}
	if !view.CanSubmit {
		return nil, &RuleError{Reason: view.SubmitBlock, Message: blockMessages[view.SubmitBlock], After: view.CanSubmitAfter}
	}
	now := h.stamp()
	reference, err := h.nextReference(ctx, now.Year())
	if err != nil {
		return nil, err
	}
	id := gocql.TimeUUID()
	r := &Request{RequestID: id.String(), ReferenceNo: reference, Source: SourceApp, Status: RequestForReview,
		SubmittedAt: now, UpdatedAt: now}
	r.setBeneficiary(b)
	h.apply(r, in)
	r.finish()
	batch := h.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	h.writeNewRequest(batch, r, id, "SUBMITTED", "", "")
	if err := h.session.ExecuteBatch(batch); err != nil {
		return nil, fmt.Errorf("save proxy request: %w", err)
	}
	h.audit.MustRecord(ctx, audit.Event{ActorRole: "PUBLIC", Action: "PROXY_REQUEST_SUBMIT",
		EntityType: "proxy_request", EntityID: id.String(), Result: schema.AuditSuccess, IPAddress: ip,
		After: map[string]any{"beneficiary_id": r.BeneficiaryID, "reference_no": reference, "rep_name": r.RepName,
			"relationship": r.Relationship, "id": r.IDMasked, "id_type": r.IDType, "condition": r.Condition,
			"home_visit": r.HomeVisit}})
	return r, nil
}

// ResubmitFromApp fixes and resends a request that staff marked Incomplete.
func (h *Handler) ResubmitFromApp(ctx context.Context, b *schema.Beneficiary, in RequestInput, ip string) (*Request, error) {
	if errs := in.Normalize(); len(errs) > 0 {
		return nil, FieldErrors(errs)
	}
	r, err := h.latestRequest(ctx, b.BeneficiaryID)
	if err != nil {
		return nil, err
	}
	if r == nil || !CanResubmit(r.Status) {
		return nil, &RuleError{Reason: "NOT_INCOMPLETE", Message: "There is no request waiting for a fix."}
	}
	oldStatus, oldUpdatedAt := r.Status, r.UpdatedAt
	h.apply(r, in)
	r.Status, r.Resubmitted, r.StaffNote, r.UpdatedAt = RequestForReview, true, "", h.stamp()
	r.decidedBy, r.DecidedByName, r.DecidedAt = nil, "", nil
	r.finish()
	if err := h.transition(ctx, r, oldStatus, oldUpdatedAt, "RESUBMITTED", "", "", nil); err != nil {
		if errors.Is(err, errStatusChanged) {
			return nil, &RuleError{Reason: "CHANGED", Message: "Your request was just updated. Please check its status again."}
		}
		return nil, err
	}
	h.audit.MustRecord(ctx, audit.Event{ActorRole: "PUBLIC", Action: "PROXY_REQUEST_RESUBMIT",
		EntityType: "proxy_request", EntityID: r.RequestID, Result: schema.AuditSuccess, IPAddress: ip,
		After: map[string]any{"beneficiary_id": r.BeneficiaryID, "reference_no": r.ReferenceNo, "rep_name": r.RepName,
			"relationship": r.Relationship, "id": r.IDMasked, "id_type": r.IDType}})
	return r, nil
}
