// Package payout manages quarterly payout schedules per barangay and records
// claims. Only PUBLISHED schedules are copied into schedules_by_barangay, the
// table the senior citizen app reads, so drafts can never leak.
// The system records amounts entered by OSCA; it never moves money.
package payout

import (
	"context"
	"errors"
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
	"github.com/gocql/gocql"
	"gopkg.in/inf.v0"
)

var (
	ErrNotFound      = errors.New("payout schedule not found")
	ErrVersion       = errors.New("this schedule was changed by someone else; reload and try again")
	quarterPattern   = regexp.MustCompile(`^\d{4}-Q[1-4]$`)
	amountPattern    = regexp.MustCompile(`^\d{1,7}(\.\d{1,2})?$`)
	timeOfDayPattern = regexp.MustCompile(`^([01]\d|2[0-3]):[0-5]\d$`)
	BarangayNameOf   func(ctx context.Context, code string) (string, bool)
	manila           = func() *time.Location {
		loc, err := time.LoadLocation("Asia/Manila")
		if err != nil {
			return time.FixedZone("PHT", 8*60*60)
		}
		return loc
	}()
)

// Schedule is a payout schedule as returned to the dashboard.
type Schedule struct {
	ScheduleID    string     `json:"schedule_id"`
	Title         string     `json:"title"`
	YearQuarter   string     `json:"year_quarter"`
	PayoutDate    string     `json:"payout_date"`
	PayoutTime    string     `json:"payout_time"`
	VenueName     string     `json:"venue_name"`
	VenueAddress  *string    `json:"venue_address"`
	BarangayCodes []string   `json:"barangay_codes"`
	Amount        string     `json:"amount"`
	Instructions  *string    `json:"instructions"`
	Status        string     `json:"status"`
	RowVersion    int64      `json:"row_version"`
	UpdatedAt     *time.Time `json:"updated_at"`
	PublishedAt   *time.Time `json:"published_at"`
	date          time.Time
	timeOfDay     time.Duration
	amount        *inf.Dec
}

// Repository persists schedules and claims.
type Repository struct {
	session *gocql.Session
}

// NewRepository creates a payout repository.
func NewRepository(session *gocql.Session) *Repository { return &Repository{session: session} }

func str(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

func formatTime(d time.Duration) string {
	return fmt.Sprintf("%02d:%02d", int(d.Hours()), int(d.Minutes())%60)
}

// Get loads a schedule.
func (r *Repository) Get(ctx context.Context, id gocql.UUID) (*Schedule, error) {
	var (
		s                 Schedule
		sid               gocql.UUID
		title, quarter    *string
		date              *time.Time
		timeOfDay         *time.Duration
		venue             *string
		codes             []string
		amount            *inf.Dec
		updated, publishd *time.Time
	)
	err := r.session.Query(`SELECT schedule_id, title, year_quarter, payout_date, payout_time, venue_name,
 venue_address, applicable_barangay_codes, amount_per_beneficiary, instructions, status, row_version,
 updated_at, published_at FROM payout_schedules_by_id WHERE schedule_id = ?`, id).WithContext(ctx).Scan(
		&sid, &title, &quarter, &date, &timeOfDay, &venue, &s.VenueAddress, &codes, &amount, &s.Instructions,
		&s.Status, &s.RowVersion, &updated, &publishd)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, fmt.Errorf("get schedule: %w", err)
	}
	s.ScheduleID, s.Title, s.YearQuarter, s.VenueName = sid.String(), str(title), str(quarter), str(venue)
	sort.Strings(codes)
	s.BarangayCodes = codes
	if s.BarangayCodes == nil {
		s.BarangayCodes = []string{}
	}
	if date != nil {
		s.date = *date
		s.PayoutDate = date.Format("2006-01-02")
	}
	if timeOfDay != nil {
		s.timeOfDay = *timeOfDay
		s.PayoutTime = formatTime(*timeOfDay)
	}
	if amount != nil {
		s.amount = amount
		s.Amount = money(amount)
	}
	s.UpdatedAt, s.PublishedAt = updated, publishd
	return &s, nil
}

// ListQuarter returns every schedule of a quarter (all statuses), by date.
func (r *Repository) ListQuarter(ctx context.Context, quarter string) ([]Schedule, error) {
	var out []Schedule
	for _, status := range []schema.PayoutScheduleStatus{schema.PayoutSchedulePublished, schema.PayoutScheduleDraft,
		schema.PayoutScheduleCancelled} {
		iter := r.session.Query(`SELECT schedule_id FROM schedules_by_quarter_status WHERE year_quarter = ? AND status = ?`,
			quarter, string(status)).WithContext(ctx).Iter()
		var (
			id  gocql.UUID
			ids []gocql.UUID
		)
		for iter.Scan(&id) {
			ids = append(ids, id)
		}
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("list schedules: %w", err)
		}
		for _, scheduleID := range ids {
			s, err := r.Get(ctx, scheduleID)
			if err == nil {
				out = append(out, *s)
			}
		}
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].PayoutDate != out[j].PayoutDate {
			return out[i].PayoutDate < out[j].PayoutDate
		}
		return out[i].PayoutTime < out[j].PayoutTime
	})
	return out, nil
}

// Published is the citizen-facing view of a schedule for one barangay.
type Published struct {
	ScheduleID   string    `json:"schedule_id"`
	Title        string    `json:"title"`
	PayoutDate   time.Time `json:"-"`
	Date         string    `json:"date"`
	Time         string    `json:"time"`
	VenueName    string    `json:"venue_name"`
	VenueAddress *string   `json:"venue_address"`
	Amount       string    `json:"amount"`
	Instructions *string   `json:"instructions"`
	UpdatedAt    time.Time `json:"updated_at"`
}

// NextPublished returns the next published schedule (today or later) for a barangay.
func (r *Repository) NextPublished(ctx context.Context, barangayCode string, now time.Time) (*Published, error) {
	local := now.In(manila)
	today := time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, time.UTC)
	quarter := beneficiary.YearQuarter(now)
	next := beneficiary.YearQuarter(now.AddDate(0, 3, 0))
	for _, q := range []string{quarter, next} {
		iter := r.session.Query(`SELECT schedule_id, title, payout_date, payout_time, venue_name, venue_address,
 amount_per_beneficiary, instructions, published_at, updated_at FROM schedules_by_barangay
 WHERE barangay_code = ? AND year_quarter = ? AND payout_date >= ? LIMIT 1`, barangayCode, q, today).
			WithContext(ctx).Iter()
		var (
			p                  Published
			id                 gocql.UUID
			title              *string
			timeOfDay          *time.Duration
			amount             *inf.Dec
			published, updated *time.Time
		)
		found := iter.Scan(&id, &title, &p.PayoutDate, &timeOfDay, &p.VenueName, &p.VenueAddress, &amount,
			&p.Instructions, &published, &updated)
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("next published schedule: %w", err)
		}
		if !found {
			continue
		}
		p.ScheduleID, p.Title, p.Date = id.String(), str(title), p.PayoutDate.Format("2006-01-02")
		if timeOfDay != nil {
			p.Time = formatTime(*timeOfDay)
		}
		if amount != nil {
			p.Amount = money(amount)
		}
		switch {
		case updated != nil:
			p.UpdatedAt = *updated
		case published != nil:
			p.UpdatedAt = *published
		}
		return &p, nil
	}
	return nil, nil
}

// --- HTTP ---

// Handler serves the schedule endpoints.
type Handler struct {
	repo    *Repository
	records *beneficiary.Repository
	audit   *audit.Logger
}

// NewHandler creates the payout endpoints.
func NewHandler(repo *Repository, records *beneficiary.Repository, auditLog *audit.Logger) *Handler {
	return &Handler{repo: repo, records: records, audit: auditLog}
}

func actorOf(r *http.Request) auth.AuthenticatedUser {
	user, _ := auth.AuthenticatedUserFromContext(r.Context())
	return user
}

func (h *Handler) record(r *http.Request, action, id string, before, after any) {
	actor := actorOf(r)
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: action, EntityType: "payout_schedule",
		EntityID: id, Before: before, After: after, IPAddress: httpx.ClientIP(r),
	})
}

// List handles GET /api/v1/payouts?quarter=2026-Q4.
func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	quarter := r.URL.Query().Get("quarter")
	if quarter == "" {
		quarter = beneficiary.YearQuarter(time.Now())
	}
	if !quarterPattern.MatchString(quarter) {
		httpx.Error(w, http.StatusBadRequest, "quarter must look like 2026-Q4")
		return
	}
	list, err := h.repo.ListQuarter(r.Context(), quarter)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load schedules")
		return
	}
	if list == nil {
		list = []Schedule{}
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"data": list, "quarter": quarter})
}

func scheduleID(w http.ResponseWriter, r *http.Request) (gocql.UUID, bool) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid schedule ID")
		return id, false
	}
	return id, true
}

// Get handles GET /api/v1/payouts/{id} (with claim counts).
func (h *Handler) Get(w http.ResponseWriter, r *http.Request) {
	id, ok := scheduleID(w, r)
	if !ok {
		return
	}
	s, err := h.repo.Get(r.Context(), id)
	if errors.Is(err, ErrNotFound) {
		httpx.Error(w, http.StatusNotFound, err.Error())
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load schedule")
		return
	}
	claims, err := h.repo.ClaimCounts(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not count claims")
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"schedule": s, "claims": claims})
}

type scheduleRequest struct {
	Title           string   `json:"title"`
	YearQuarter     string   `json:"year_quarter"`
	PayoutDate      string   `json:"payout_date"`
	PayoutTime      string   `json:"payout_time"`
	VenueName       string   `json:"venue_name"`
	VenueAddress    string   `json:"venue_address"`
	BarangayCodes   []string `json:"barangay_codes"`
	Amount          string   `json:"amount"`
	Instructions    string   `json:"instructions"`
	ExpectedVersion int64    `json:"expected_version"`
}

type validated struct {
	title, quarter, venue string
	venueAddress          *string
	instructions          *string
	date                  time.Time
	timeOfDay             time.Duration
	codes                 []string
	amount                *inf.Dec
}

func optional(value string) *string {
	if value = strings.TrimSpace(value); value == "" {
		return nil
	}
	return &value
}

func (h *Handler) validate(ctx context.Context, req scheduleRequest) (*validated, map[string]string) {
	errs := map[string]string{}
	v := &validated{title: strings.TrimSpace(req.Title), venue: strings.TrimSpace(req.VenueName),
		venueAddress: optional(req.VenueAddress), instructions: optional(req.Instructions)}
	date, err := time.Parse("2006-01-02", req.PayoutDate)
	if err != nil {
		errs["payout_date"] = "Choose the payout date."
	}
	v.date = date
	v.quarter = req.YearQuarter
	if v.quarter == "" && err == nil {
		v.quarter = beneficiary.YearQuarter(date.Add(12 * time.Hour))
	}
	if !quarterPattern.MatchString(v.quarter) {
		errs["year_quarter"] = "Quarter must look like 2026-Q4."
	}
	if !timeOfDayPattern.MatchString(req.PayoutTime) {
		errs["payout_time"] = "Enter the start time as HH:MM (24-hour)."
	} else {
		parsed, _ := time.Parse("15:04", req.PayoutTime)
		v.timeOfDay = time.Duration(parsed.Hour())*time.Hour + time.Duration(parsed.Minute())*time.Minute
	}
	if v.venue == "" || len(v.venue) > 200 {
		errs["venue_name"] = "Enter the venue."
	}
	if v.title == "" {
		v.title = "Quarterly Social Pension Payout"
	}
	amount := strings.ReplaceAll(strings.TrimSpace(req.Amount), ",", "")
	if !amountPattern.MatchString(amount) {
		errs["amount"] = "Enter the amount per beneficiary, e.g. 3000.00."
	} else {
		v.amount, _ = new(inf.Dec).SetString(amount)
	}
	seen := map[string]bool{}
	for _, code := range req.BarangayCodes {
		if _, ok := BarangayNameOf(ctx, code); !ok {
			errs["barangay_codes"] = "Unknown barangay: " + code
			continue
		}
		if !seen[code] {
			seen[code] = true
			v.codes = append(v.codes, code)
		}
	}
	if len(v.codes) == 0 && errs["barangay_codes"] == "" {
		errs["barangay_codes"] = "Choose at least one barangay."
	}
	if len(errs) > 0 {
		return nil, errs
	}
	return v, nil
}

// Create handles POST /api/v1/payouts (creates a DRAFT).
func (h *Handler) Create(w http.ResponseWriter, r *http.Request) {
	var req scheduleRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	v, errs := h.validate(r.Context(), req)
	if errs != nil {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
	actor := actorOf(r)
	now := time.Now().UTC()
	id := gocql.TimeUUID()
	batch := h.repo.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	batch.Query(`INSERT INTO payout_schedules_by_id (schedule_id, title, year_quarter, payout_date, payout_time,
 venue_name, venue_address, applicable_barangay_codes, amount_per_beneficiary, instructions, status, row_version,
 created_at, created_by, updated_at, updated_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, v.title, v.quarter, v.date, v.timeOfDay, v.venue, v.venueAddress, v.codes, v.amount, v.instructions,
		string(schema.PayoutScheduleDraft), int64(1), now, actor.UUID(), now, actor.UUID())
	batch.Query(`INSERT INTO schedules_by_quarter_status (year_quarter, status, payout_date, schedule_id, title,
 payout_time, venue_name) VALUES (?, ?, ?, ?, ?, ?, ?)`, v.quarter, string(schema.PayoutScheduleDraft), v.date, id,
		v.title, v.timeOfDay, v.venue)
	batch.Query(`INSERT INTO schedule_history (schedule_id, event_id, changed_at, action, changed_by, summary)
 VALUES (?, ?, ?, ?, ?, ?)`, id, gocql.TimeUUID(), now, "CREATED", actor.UUID(), v.title)
	if err := h.repo.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not save the schedule")
		return
	}
	s, _ := h.repo.Get(r.Context(), id)
	h.record(r, "PAYOUT_SCHEDULE_CREATE", id.String(), nil, s)
	httpx.JSON(w, http.StatusCreated, s)
}

// publishedRows writes (or deletes) the citizen-facing rows of a schedule.
func publishedRows(batch *gocql.Batch, s *Schedule, id gocql.UUID, codes []string, insert bool, now time.Time,
	publishedAt *time.Time) {
	for _, code := range codes {
		if insert {
			batch.Query(`INSERT INTO schedules_by_barangay (barangay_code, year_quarter, payout_date, schedule_id, title,
 payout_time, venue_name, venue_address, amount_per_beneficiary, instructions, published_at, updated_at)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`, code, s.YearQuarter, s.date, id, s.Title, s.timeOfDay, s.VenueName,
				s.VenueAddress, s.amount, s.Instructions, publishedAt, now)
		} else {
			batch.Query(`DELETE FROM schedules_by_barangay WHERE barangay_code = ? AND year_quarter = ? AND payout_date = ?
 AND schedule_id = ?`, code, s.YearQuarter, s.date, id)
		}
	}
}

// Update handles PUT /api/v1/payouts/{id}. Published schedules update the app immediately.
func (h *Handler) Update(w http.ResponseWriter, r *http.Request) {
	id, ok := scheduleID(w, r)
	if !ok {
		return
	}
	var req scheduleRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	current, err := h.repo.Get(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "schedule not found")
		return
	}
	if current.Status == string(schema.PayoutScheduleCancelled) {
		httpx.Error(w, http.StatusConflict, "Cancelled schedules cannot be edited.")
		return
	}
	v, errs := h.validate(r.Context(), req)
	if errs != nil {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "Please correct the highlighted fields.", "fields": errs})
		return
	}
	actor := actorOf(r)
	now := time.Now().UTC()
	applied, err := h.repo.session.Query(`UPDATE payout_schedules_by_id SET title = ?, year_quarter = ?, payout_date = ?,
 payout_time = ?, venue_name = ?, venue_address = ?, applicable_barangay_codes = ?, amount_per_beneficiary = ?,
 instructions = ?, row_version = ?, updated_at = ?, updated_by = ? WHERE schedule_id = ? IF row_version = ?`,
		v.title, v.quarter, v.date, v.timeOfDay, v.venue, v.venueAddress, v.codes, v.amount, v.instructions,
		current.RowVersion+1, now, actor.UUID(), id, req.ExpectedVersion).WithContext(r.Context()).
		MapScanCAS(map[string]interface{}{})
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not save the schedule")
		return
	}
	if !applied {
		httpx.Error(w, http.StatusConflict, ErrVersion.Error())
		return
	}
	updated, _ := h.repo.Get(r.Context(), id)

	batch := h.repo.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	if current.YearQuarter != updated.YearQuarter || current.PayoutDate != updated.PayoutDate {
		batch.Query(`DELETE FROM schedules_by_quarter_status WHERE year_quarter = ? AND status = ? AND payout_date = ? AND schedule_id = ?`,
			current.YearQuarter, current.Status, current.date, id)
	}
	batch.Query(`INSERT INTO schedules_by_quarter_status (year_quarter, status, payout_date, schedule_id, title,
 payout_time, venue_name) VALUES (?, ?, ?, ?, ?, ?, ?)`, updated.YearQuarter, updated.Status, updated.date, id,
		updated.Title, updated.timeOfDay, updated.VenueName)
	if current.Status == string(schema.PayoutSchedulePublished) {
		keyChanged := current.YearQuarter != updated.YearQuarter || current.PayoutDate != updated.PayoutDate
		var removed []string
		for _, code := range current.BarangayCodes {
			still := false
			for _, c := range updated.BarangayCodes {
				still = still || c == code
			}
			if keyChanged || !still {
				removed = append(removed, code)
			}
		}
		publishedRows(batch, current, id, removed, false, now, nil)
		publishedRows(batch, updated, id, updated.BarangayCodes, true, now, current.PublishedAt)
	}
	batch.Query(`INSERT INTO schedule_history (schedule_id, event_id, changed_at, action, changed_by, summary)
 VALUES (?, ?, ?, ?, ?, ?)`, id, gocql.TimeUUID(), now, "EDITED", actor.UUID(), updated.Title)
	if err := h.repo.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "schedule saved, but the published copy could not be refreshed")
		return
	}
	h.record(r, "PAYOUT_SCHEDULE_UPDATE", id.String(), current, updated)
	httpx.JSON(w, http.StatusOK, updated)
}

// transition changes a schedule's status (publish / cancel).
func (h *Handler) transition(w http.ResponseWriter, r *http.Request, to schema.PayoutScheduleStatus) {
	id, ok := scheduleID(w, r)
	if !ok {
		return
	}
	current, err := h.repo.Get(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "schedule not found")
		return
	}
	from := schema.PayoutScheduleStatus(current.Status)
	if from == to || from == schema.PayoutScheduleCancelled ||
		(to == schema.PayoutSchedulePublished && from != schema.PayoutScheduleDraft) {
		httpx.Error(w, http.StatusConflict, fmt.Sprintf("A %s schedule cannot be changed to %s.",
			strings.ToLower(string(from)), strings.ToLower(string(to))))
		return
	}
	actor := actorOf(r)
	now := time.Now().UTC()
	query := `UPDATE payout_schedules_by_id SET status = ?, row_version = ?, updated_at = ?, updated_by = ?`
	args := []any{string(to), current.RowVersion + 1, now, actor.UUID()}
	if to == schema.PayoutSchedulePublished {
		query += `, published_at = ?, published_by = ?`
		args = append(args, now, actor.UUID())
	}
	applied, err := h.repo.session.Query(query+` WHERE schedule_id = ? IF row_version = ?`,
		append(args, id, current.RowVersion)...).WithContext(r.Context()).MapScanCAS(map[string]interface{}{})
	if err != nil || !applied {
		httpx.Error(w, http.StatusConflict, ErrVersion.Error())
		return
	}
	batch := h.repo.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	batch.Query(`DELETE FROM schedules_by_quarter_status WHERE year_quarter = ? AND status = ? AND payout_date = ? AND schedule_id = ?`,
		current.YearQuarter, current.Status, current.date, id)
	batch.Query(`INSERT INTO schedules_by_quarter_status (year_quarter, status, payout_date, schedule_id, title,
 payout_time, venue_name) VALUES (?, ?, ?, ?, ?, ?, ?)`, current.YearQuarter, string(to), current.date, id,
		current.Title, current.timeOfDay, current.VenueName)
	publishedRows(batch, current, id, current.BarangayCodes, to == schema.PayoutSchedulePublished, now, &now)
	action := "PUBLISHED"
	if to == schema.PayoutScheduleCancelled {
		action = "CANCELLED"
	}
	batch.Query(`INSERT INTO schedule_history (schedule_id, event_id, changed_at, action, changed_by, summary)
 VALUES (?, ?, ?, ?, ?, ?)`, id, gocql.TimeUUID(), now, action, actor.UUID(), current.Title)
	if err := h.repo.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "status saved, but the published copy could not be refreshed")
		return
	}
	updated, _ := h.repo.Get(r.Context(), id)
	h.record(r, "PAYOUT_SCHEDULE_"+action, id.String(), map[string]any{"status": from}, map[string]any{"status": to})
	httpx.JSON(w, http.StatusOK, updated)
}

// Publish handles POST /api/v1/payouts/{id}/publish.
func (h *Handler) Publish(w http.ResponseWriter, r *http.Request) {
	h.transition(w, r, schema.PayoutSchedulePublished)
}

// Cancel handles POST /api/v1/payouts/{id}/cancel.
func (h *Handler) Cancel(w http.ResponseWriter, r *http.Request) {
	h.transition(w, r, schema.PayoutScheduleCancelled)
}

// money formats a decimal amount with two decimal places (e.g. "3000.00").
func money(amount *inf.Dec) string {
	return new(inf.Dec).Round(amount, 2, inf.RoundHalfUp).String()
}

// PublishedSince returns the schedules (last quarter to two quarters ahead)
// that are PUBLISHED and were published at or after since, newest first.
func (r *Repository) PublishedSince(ctx context.Context, since time.Time) ([]Schedule, error) {
	now := time.Now().In(manila)
	firstOfMonth := time.Date(now.Year(), now.Month(), 1, 12, 0, 0, 0, manila)
	seen := map[string]bool{}
	var out []Schedule
	for _, months := range []int{-3, 0, 3, 6} {
		quarter := beneficiary.YearQuarter(firstOfMonth.AddDate(0, months, 0))
		if seen[quarter] {
			continue
		}
		seen[quarter] = true
		list, err := r.ListQuarter(ctx, quarter)
		if err != nil {
			return nil, err
		}
		for _, s := range list {
			if s.Status == string(schema.PayoutSchedulePublished) && s.PublishedAt != nil && !s.PublishedAt.Before(since) {
				out = append(out, s)
			}
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].PublishedAt.After(*out[j].PublishedAt) })
	return out, nil
}
