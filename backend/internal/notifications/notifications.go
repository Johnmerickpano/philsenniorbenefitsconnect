// Package notifications serves the dashboard bell: a live list built from the
// review queue, security reports (administrators only) and recently published
// payout schedules, with a per-staff "read" mark.
//
// Nothing but the read marks is stored. Who may see what is decided here, on
// the server: security reports are never included for non-administrators, and
// a staff member can only mark items that are in their own list.
package notifications

import (
	"context"
	"fmt"
	"net/http"
	"sort"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// Item kinds.
const (
	KindReview   = "REVIEW"
	KindSecurity = "SECURITY"
	KindPayout   = "PAYOUT"
	// KindProxyRequest: an authorized-representative request from the senior app waits for review.
	KindProxyRequest = "PROXY_REQUEST"
)

const (
	// Most items returned in one list (newest first). The unread count covers all.
	listLimit = 50
	// Published payout schedules stay in the list this long.
	payoutWindow = 30 * 24 * time.Hour
	// Most keys accepted by one mark-as-read request.
	maxMarkKeys = 200
)

// Item is one notification.
type Item struct {
	Key   string    `json:"key"`
	Kind  string    `json:"kind"`
	Title string    `json:"title"`
	Body  string    `json:"body"`
	At    time.Time `json:"at"`
	Link  string    `json:"link"`
	Read  bool      `json:"read"`

	beneficiaryID gocql.UUID // review items: whose record, for the name
}

// ReviewFlag is the part of an open review flag the bell needs.
type ReviewFlag struct {
	ID            string
	Type          string
	BeneficiaryID gocql.UUID
	Reason        string
	RaisedAt      time.Time
}

// SecurityReport is the part of a security report the bell needs.
type SecurityReport struct {
	ID         string
	Category   string
	Reporter   string
	ReportedAt time.Time
	Reviewed   bool
}

// PublishedPayout is the part of a published payout schedule the bell needs.
type PublishedPayout struct {
	ID          string
	Title       string
	Date        string
	Time        string
	Venue       string
	PublishedAt time.Time
}

// ProxyRequest is the part of an online representative request the bell needs.
type ProxyRequest struct {
	ID          string
	ReferenceNo string
	SeniorName  string
	Barangay    string
	Resubmitted bool
	At          time.Time // last activity (submitted or resent)
}

// Sources supplies the live data. Each is a function so tests can stub them.
type Sources struct {
	OpenFlags       func(ctx context.Context) ([]ReviewFlag, error)
	SecurityReports func(ctx context.Context) ([]SecurityReport, error)
	PublishedSince  func(ctx context.Context, since time.Time) ([]PublishedPayout, error)
	// ProxyRequests (optional) lists the online representative requests waiting for review.
	ProxyRequests func(ctx context.Context) ([]ProxyRequest, error)
	// BeneficiaryName (optional) puts the senior's name on review items.
	BeneficiaryName func(ctx context.Context, id gocql.UUID) string
}

// ReadStore keeps the per-staff read marks.
type ReadStore interface {
	ReadKeys(ctx context.Context, userID gocql.UUID) (map[string]bool, error)
	MarkRead(ctx context.Context, userID gocql.UUID, keys []string, at time.Time) error
}

// Handler serves the notification endpoints.
type Handler struct {
	sources Sources
	reads   ReadStore
	now     func() time.Time
}

// NewHandler creates the notification endpoints.
func NewHandler(sources Sources, reads ReadStore) *Handler {
	return &Handler{sources: sources, reads: reads, now: time.Now}
}

// IsAdmin reports whether a role may see security reports.
func IsAdmin(role schema.UserRole) bool {
	return role == schema.RoleSuperAdmin || role == schema.RoleOSCAAdmin
}

var flagTitles = map[string]string{
	string(schema.ReviewPossibleDuplicate):    "Possible duplicate to review",
	string(schema.ReviewDeceasedVerification): "Deceased report to verify",
	string(schema.ReviewStatusChange):         "Status change waiting for approval",
	string(schema.ReviewInconsistentInfo):     "Inconsistent information to check",
	string(schema.ReviewIncompleteRecord):     "Incomplete record to complete",
}

// collect builds every item the user may see, newest first, without read marks.
func (h *Handler) collect(ctx context.Context, role schema.UserRole) ([]Item, error) {
	var items []Item

	flags, err := h.sources.OpenFlags(ctx)
	if err != nil {
		return nil, fmt.Errorf("review queue: %w", err)
	}
	for _, f := range flags {
		title, ok := flagTitles[f.Type]
		if !ok {
			title = "Record to review"
		}
		items = append(items, Item{
			Key: "review:" + f.ID, Kind: KindReview, Title: title, Body: f.Reason, At: f.RaisedAt, Link: "/review",
			beneficiaryID: f.BeneficiaryID,
		})
	}

	// Security reports: administrators only, enforced here.
	if IsAdmin(role) {
		reports, err := h.sources.SecurityReports(ctx)
		if err != nil {
			return nil, fmt.Errorf("security reports: %w", err)
		}
		for _, r := range reports {
			if r.Reviewed {
				continue
			}
			body := r.Category
			if r.Reporter != "" {
				body += " · reported by " + r.Reporter
			}
			items = append(items, Item{
				Key: "security:" + r.ID, Kind: KindSecurity, Title: "Security report to review",
				Body: body, At: r.ReportedAt, Link: "/security",
			})
		}
	}

	if h.sources.ProxyRequests != nil {
		requests, err := h.sources.ProxyRequests(ctx)
		if err != nil {
			return nil, fmt.Errorf("proxy requests: %w", err)
		}
		for _, p := range requests {
			title := "New representative request"
			if p.Resubmitted {
				title = "Representative request resent"
			}
			parts := []string{p.ReferenceNo}
			for _, s := range []string{p.SeniorName, p.Barangay} {
				if s != "" {
					parts = append(parts, s)
				}
			}
			// The key includes the time, so a resent request shows as unread again.
			items = append(items, Item{
				Key:  fmt.Sprintf("proxyreq:%s:%d", p.ID, p.At.Unix()),
				Kind: KindProxyRequest, Title: title, Body: strings.Join(parts, " · "), At: p.At,
				Link: "/proxy-requests?id=" + p.ID,
			})
		}
	}

	payouts, err := h.sources.PublishedSince(ctx, h.now().Add(-payoutWindow))
	if err != nil {
		return nil, fmt.Errorf("payouts: %w", err)
	}
	for _, p := range payouts {
		parts := []string{p.Title}
		if when := strings.TrimSpace(p.Date + " " + p.Time); when != "" {
			parts = append(parts, when)
		}
		if p.Venue != "" {
			parts = append(parts, p.Venue)
		}
		items = append(items, Item{
			Key: "payout:" + p.ID, Kind: KindPayout, Title: "Payout schedule published",
			Body: strings.Join(parts, " · "), At: p.PublishedAt, Link: "/payouts",
		})
	}

	sort.SliceStable(items, func(i, j int) bool { return items[i].At.After(items[j].At) })
	return items, nil
}

func userOf(w http.ResponseWriter, r *http.Request) (auth.AuthenticatedUser, bool) {
	user, ok := auth.AuthenticatedUserFromContext(r.Context())
	if !ok || user.UUID() == (gocql.UUID{}) {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return auth.AuthenticatedUser{}, false
	}
	return user, true
}

// List handles GET /api/v1/notifications.
func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	user, ok := userOf(w, r)
	if !ok {
		return
	}
	items, err := h.collect(r.Context(), user.Role)
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Notifications are unavailable right now.")
		return
	}
	read, err := h.reads.ReadKeys(r.Context(), user.UUID())
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Notifications are unavailable right now.")
		return
	}
	unread := 0
	for i := range items {
		items[i].Read = read[items[i].Key]
		if !items[i].Read {
			unread++
		}
	}
	total := len(items)
	if len(items) > listLimit {
		items = items[:listLimit]
	}
	// Names are looked up only for the items that are shown.
	if h.sources.BeneficiaryName != nil {
		names := map[gocql.UUID]string{}
		for i := range items {
			if items[i].Kind == KindReview {
				items[i].Body = h.reviewBody(r.Context(), items[i], names)
			}
		}
	}
	if items == nil {
		items = []Item{}
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"items": items, "unread": unread, "total": total})
}

// reviewBody puts the beneficiary's name in front of a review item's reason.
func (h *Handler) reviewBody(ctx context.Context, item Item, cache map[gocql.UUID]string) string {
	id := item.beneficiaryID
	if id == (gocql.UUID{}) {
		return item.Body
	}
	name, seen := cache[id]
	if !seen {
		name = h.sources.BeneficiaryName(ctx, id)
		cache[id] = name
	}
	switch {
	case name == "":
		return item.Body
	case item.Body == "":
		return name
	default:
		return name + " · " + item.Body
	}
}

// MarkRead handles POST /api/v1/notifications/read {"keys": [...]}.
// Only keys of items in the caller's own list are accepted, so a staff member
// cannot mark (or probe for) security report items.
func (h *Handler) MarkRead(w http.ResponseWriter, r *http.Request) {
	user, ok := userOf(w, r)
	if !ok {
		return
	}
	var request struct {
		Keys []string `json:"keys"`
	}
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	if len(request.Keys) == 0 || len(request.Keys) > maxMarkKeys {
		httpx.Error(w, http.StatusBadRequest, fmt.Sprintf("Send between 1 and %d notification keys.", maxMarkKeys))
		return
	}
	items, err := h.collect(r.Context(), user.Role)
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Notifications are unavailable right now.")
		return
	}
	visible := make(map[string]bool, len(items))
	for _, item := range items {
		visible[item.Key] = true
	}
	keys := make([]string, 0, len(request.Keys))
	seen := map[string]bool{}
	for _, key := range request.Keys {
		if !visible[key] {
			httpx.Error(w, http.StatusNotFound, "That notification is no longer available.")
			return
		}
		if !seen[key] {
			seen[key] = true
			keys = append(keys, key)
		}
	}
	if err := h.reads.MarkRead(r.Context(), user.UUID(), keys, h.now().UTC()); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "Could not mark the notification as read.")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// MarkAllRead handles POST /api/v1/notifications/read-all: every item now in
// the caller's list is marked read.
func (h *Handler) MarkAllRead(w http.ResponseWriter, r *http.Request) {
	user, ok := userOf(w, r)
	if !ok {
		return
	}
	items, err := h.collect(r.Context(), user.Role)
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Notifications are unavailable right now.")
		return
	}
	read, err := h.reads.ReadKeys(r.Context(), user.UUID())
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Notifications are unavailable right now.")
		return
	}
	var keys []string
	for _, item := range items {
		if !read[item.Key] {
			keys = append(keys, item.Key)
		}
	}
	if len(keys) > 0 {
		if err := h.reads.MarkRead(r.Context(), user.UUID(), keys, h.now().UTC()); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "Could not mark the notifications as read.")
			return
		}
	}
	httpx.JSON(w, http.StatusOK, map[string]int{"marked": len(keys)})
}
