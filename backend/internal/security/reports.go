// Package security lets staff report security incidents (PIT security item 18)
// and lets administrators review them.
//
// Reports are stored in the audit log (one audit entity, "security"/"reports"),
// so they are tamper-evident, listed newest first, and need no extra tables.
// Marking a report reviewed is also an audit event.
package security

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

const (
	ActionReport   = "SECURITY_REPORT"
	ActionReviewed = "SECURITY_REPORT_REVIEWED"

	entityType = "security"
	entityID   = "reports"

	minDescription = 10
	maxDescription = 2000
	listLimit      = 500
)

// Categories a staff member can choose from.
var Categories = map[string]string{
	"SUSPICIOUS_LOGIN":  "Suspicious sign-in or someone used my account",
	"WRONG_DATA_CHANGE": "A record was changed and I did not do it",
	"DATA_LEAK":         "Personal data may have been shared or exposed",
	"PHISHING":          "Suspicious message asking for my password",
	"LOST_DEVICE":       "Lost or stolen office device",
	"OTHER":             "Other security concern",
}

// Store records and lists reports (the audit logger in production).
type Store interface {
	Record(ctx context.Context, e audit.Event) error
	ListEntity(ctx context.Context, entityType, entityID string, limit int) ([]audit.Entry, error)
}

// Handler serves the security report endpoints.
type Handler struct {
	store Store
	now   func() time.Time
}

// NewHandler creates the security report endpoints.
func NewHandler(store Store) *Handler {
	return &Handler{store: store, now: time.Now}
}

type reportBody struct {
	ReportID        string    `json:"report_id"`
	Category        string    `json:"category"`
	CategoryLabel   string    `json:"category_label"`
	Description     string    `json:"description"`
	ReporterName    string    `json:"reporter_name"`
	ReporterStaffID string    `json:"reporter_staff_id"`
	ReportedAt      time.Time `json:"reported_at"`
}

type reviewBody struct {
	ReportID     string `json:"report_id"`
	ReviewerName string `json:"reviewer_name"`
}

// Report handles POST /api/v1/security/reports (any staff member).
func (h *Handler) Report(w http.ResponseWriter, r *http.Request) {
	user, ok := auth.AuthenticatedUserFromContext(r.Context())
	if !ok {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return
	}
	var request struct {
		Category    string `json:"category"`
		Description string `json:"description"`
	}
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	request.Category = strings.ToUpper(strings.TrimSpace(request.Category))
	request.Description = strings.TrimSpace(request.Description)

	fields := map[string]string{}
	label, known := Categories[request.Category]
	if !known {
		fields["category"] = "Choose what happened."
	}
	switch length := utf8.RuneCountInString(request.Description); {
	case length < minDescription:
		fields["description"] = "Describe what happened (at least 10 characters)."
	case length > maxDescription:
		fields["description"] = "Keep the description under 2000 characters."
	}
	if len(fields) > 0 {
		httpx.JSON(w, http.StatusBadRequest, map[string]any{"error": "Please check the highlighted fields.", "fields": fields})
		return
	}

	report := reportBody{
		ReportID: gocql.TimeUUID().String(), Category: request.Category, CategoryLabel: label,
		Description: request.Description, ReporterName: user.FullName, ReporterStaffID: user.StaffID,
		ReportedAt: h.now().UTC(),
	}
	if err := h.store.Record(r.Context(), audit.Event{
		ActorID: user.UUID(), ActorRole: string(user.Role), Action: ActionReport,
		EntityType: entityType, EntityID: entityID, After: report, IPAddress: httpx.ClientIP(r),
	}); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "The report could not be saved. Please tell the OSCA Head directly.")
		return
	}
	httpx.JSON(w, http.StatusCreated, map[string]string{"report_id": report.ReportID})
}

// ReportView is one report as shown to administrators.
type ReportView struct {
	reportBody
	Reviewed   bool       `json:"reviewed"`
	ReviewedBy string     `json:"reviewed_by,omitempty"`
	ReviewedAt *time.Time `json:"reviewed_at,omitempty"`
}

// List handles GET /api/v1/security/reports (administrators): newest first.
func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	reports, err := h.load(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Security reports are unavailable right now.")
		return
	}
	open := 0
	for _, report := range reports {
		if !report.Reviewed {
			open++
		}
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"items": reports, "open": open})
}

// Review handles POST /api/v1/security/reports/{id}/review (administrators).
func (h *Handler) Review(w http.ResponseWriter, r *http.Request) {
	user, ok := auth.AuthenticatedUserFromContext(r.Context())
	if !ok {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return
	}
	id := r.PathValue("id")
	reports, err := h.load(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Security reports are unavailable right now.")
		return
	}
	for _, report := range reports {
		if report.ReportID != id {
			continue
		}
		if !report.Reviewed {
			if err := h.store.Record(r.Context(), audit.Event{
				ActorID: user.UUID(), ActorRole: string(user.Role), Action: ActionReviewed,
				EntityType: entityType, EntityID: entityID,
				After: reviewBody{ReportID: id, ReviewerName: user.FullName}, IPAddress: httpx.ClientIP(r),
			}); err != nil {
				httpx.Error(w, http.StatusInternalServerError, "The report could not be updated.")
				return
			}
		}
		w.WriteHeader(http.StatusNoContent)
		return
	}
	httpx.Error(w, http.StatusNotFound, "Report not found.")
}

// load reads reports and review marks from the audit log, newest report first.
func (h *Handler) load(ctx context.Context) ([]ReportView, error) {
	entries, err := h.store.ListEntity(ctx, entityType, entityID, listLimit)
	if err != nil {
		return nil, err
	}
	type review struct {
		by string
		at time.Time
	}
	reviews := map[string]review{}
	for _, e := range entries {
		var body reviewBody
		if e.Action == ActionReviewed && e.After != nil && json.Unmarshal([]byte(*e.After), &body) == nil {
			if _, seen := reviews[body.ReportID]; !seen {
				reviews[body.ReportID] = review{by: body.ReviewerName, at: e.EventTime}
			}
		}
	}
	reports := []ReportView{}
	for _, e := range entries {
		var body reportBody
		if e.Action != ActionReport || e.After == nil || json.Unmarshal([]byte(*e.After), &body) != nil {
			continue
		}
		view := ReportView{reportBody: body}
		if rv, ok := reviews[body.ReportID]; ok {
			at := rv.at
			view.Reviewed, view.ReviewedBy, view.ReviewedAt = true, rv.by, &at
		}
		reports = append(reports, view)
	}
	return reports, nil
}

// Reports returns every report with its review state, newest first
// (used by the notification bell; callers must restrict it to administrators).
func (h *Handler) Reports(ctx context.Context) ([]ReportView, error) { return h.load(ctx) }
