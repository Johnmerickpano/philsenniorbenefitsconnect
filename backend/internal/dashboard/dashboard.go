// Package dashboard serves the summary metrics and the audit log page.
package dashboard

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/gocql/gocql"
)

// Handler serves the dashboard metrics and audit log.
type Handler struct {
	records *beneficiary.Repository
	flags   *review.Repository
	proxies *proxy.Handler
	audit   *audit.Logger
	users   *auth.Repository

	// LastBackup, when set, adds the most recent full backup to the summary.
	LastBackup func(ctx context.Context) (any, error)
}

// NewHandler creates the dashboard endpoints.
func NewHandler(records *beneficiary.Repository, flags *review.Repository, proxies *proxy.Handler,
	auditLog *audit.Logger, users *auth.Repository) *Handler {
	return &Handler{records: records, flags: flags, proxies: proxies, audit: auditLog, users: users}
}

// Summary handles GET /api/v1/dashboard/summary. All figures are live counts.
func (h *Handler) Summary(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	quarter := beneficiary.YearQuarter(time.Now())
	counts, err := h.records.StatusCounts(ctx, "")
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load metrics")
		return
	}
	added, err := h.records.CountAddedInQuarter(ctx, quarter)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load metrics")
		return
	}
	flagCounts, err := h.flags.CountOpen(ctx)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load metrics")
		return
	}
	proxyCounts, err := h.proxies.Counts(ctx)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load metrics")
		return
	}
	var flagged int64
	for _, n := range flagCounts {
		flagged += n
	}
	duplicates := flagCounts[string(schema.ReviewPossibleDuplicate)]
	deceased := flagCounts[string(schema.ReviewDeceasedVerification)]

	var lastBackup any
	if h.LastBackup != nil {
		// A failure here only hides the line; the figures still load.
		lastBackup, _ = h.LastBackup(ctx)
	}

	httpx.JSON(w, http.StatusOK, map[string]any{
		"last_backup":        lastBackup,
		"quarter":            quarter,
		"total_records":      counts["ALL"],
		"added_this_quarter": added,
		"active_pensioners":  counts[string(schema.BeneficiaryActive)],
		"status_counts":      counts,
		"representative_claims": map[string]int64{
			"total":                   proxyCounts["ALL"],
			"awaiting_document_check": proxyCounts[proxy.Pending] + proxyCounts[proxy.Incomplete],
			"verified":                proxyCounts[proxy.Verified],
		},
		"flagged": map[string]int64{
			"total":           flagged,
			"duplicates":      duplicates,
			"deceased_checks": deceased,
			"other":           flagged - duplicates - deceased,
		},
		"generated_at": time.Now().UTC(),
	})
}

// deletedStaffName names a staff account that was deleted, from the snapshot
// kept in its STAFF_DELETE audit event. Empty when there is none.
func (h *Handler) deletedStaffName(ctx context.Context, userID string) (name, staffID string) {
	event, err := h.audit.LatestEntityEvent(ctx, "user", userID, "STAFF_DELETE")
	if err != nil || event == nil || event.Before == nil {
		return "", ""
	}
	var snapshot auth.DeletedStaffSnapshot
	if json.Unmarshal([]byte(*event.Before), &snapshot) != nil || snapshot.FullName == "" {
		return "", ""
	}
	return snapshot.FullName + " (deleted)", snapshot.StaffID
}

type auditRow struct {
	audit.Entry
	ActorName    string `json:"actor_name"`
	ActorStaffID string `json:"actor_staff_id"`
}

// Audit handles GET /api/v1/audit?date=YYYY-MM-DD&cursor=&page_size=.
func (h *Handler) Audit(w http.ResponseWriter, r *http.Request) {
	day := time.Now().In(audit.Manila)
	if raw := r.URL.Query().Get("date"); raw != "" {
		parsed, err := time.ParseInLocation("2006-01-02", raw, audit.Manila)
		if err != nil {
			httpx.Error(w, http.StatusBadRequest, "date must use YYYY-MM-DD")
			return
		}
		day = parsed
	}
	size, state, err := httpx.Page(r, 50, 200)
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	entries, next, err := h.audit.ListDay(r.Context(), day, size, state)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the audit log")
		return
	}
	names := map[string][2]string{}
	rows := make([]auditRow, 0, len(entries))
	for _, e := range entries {
		row := auditRow{Entry: e}
		if cached, ok := names[e.ActorID]; ok {
			row.ActorName, row.ActorStaffID = cached[0], cached[1]
		} else if id, err := gocql.ParseUUID(e.ActorID); err == nil && id != (gocql.UUID{}) {
			if user, err := h.users.GetUserByID(r.Context(), id); err == nil {
				profile := auth.Profile(user)
				row.ActorName, row.ActorStaffID = profile.FullName, profile.StaffID
			} else if errors.Is(err, auth.ErrUserNotFound) {
				row.ActorName, row.ActorStaffID = h.deletedStaffName(r.Context(), e.ActorID)
			}
			names[e.ActorID] = [2]string{row.ActorName, row.ActorStaffID}
		}
		if row.ActorName == "" {
			switch {
			case e.ActorRole == "SYSTEM":
				row.ActorName = "System"
			case e.Action == "PUBLIC_LOOKUP":
				row.ActorName = "Senior citizen app"
			default:
				row.ActorName = "Unknown / signed out"
			}
		}
		rows = append(rows, row)
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"data": rows, "date": day.Format("2006-01-02"),
		"next_cursor": httpx.Cursor(next)})
}
