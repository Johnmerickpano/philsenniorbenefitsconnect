package public

import (
	"context"
	"errors"
	"log"
	"net/http"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/gocql/gocql"
)

// Authorized-representative requests from the senior app. Every call carries
// the OSCA ID and birth date in the body (never in the URL) and goes through
// verifySenior, so it has the same lockout as the lookup.

// SubmitsPerDay is how many requests (new or resent) one OSCA ID may send in 24 hours.
const SubmitsPerDay = 3

const submitMemory = 24 * time.Hour

type proxyStatusBody struct {
	OSCAID    string `json:"osca_id"`
	BirthDate string `json:"birth_date"`
}

type proxySubmitBody struct {
	OSCAID    string `json:"osca_id"`
	BirthDate string `json:"birth_date"`
	proxy.RequestInput
}

func (h *Handler) submitKey(oscaID string) string { return "proxyreq:" + h.hashID(oscaID) }

// submitsToday counts the requests this OSCA ID sent in the last 24 hours.
func (h *Handler) submitsToday(ctx context.Context, oscaID string) (int64, error) {
	var n int64
	err := h.session.Query(`SELECT COUNT(*) FROM rate_limit_events WHERE bucket_key = ?`, h.submitKey(oscaID)).
		WithContext(ctx).Scan(&n)
	return n, err
}

func (h *Handler) recordSubmit(ctx context.Context, oscaID string) {
	if err := h.session.Query(`INSERT INTO rate_limit_events (bucket_key, event_id) VALUES (?, ?) USING TTL ?`,
		h.submitKey(oscaID), gocql.TimeUUID(), int(submitMemory/time.Second)).WithContext(ctx).Exec(); err != nil {
		log.Printf("proxy request rate limit: %v", err)
	}
}

func (h *Handler) proxiesReady(w http.ResponseWriter) bool {
	if h.Proxies == nil {
		httpx.Error(w, http.StatusServiceUnavailable, "This service is not available right now.")
		return false
	}
	return true
}

// ProxyStatus handles POST /api/v1/public/proxy-requests/status
// {"osca_id", "birth_date"}: the representative card and the latest request
// with its timeline.
func (h *Handler) ProxyStatus(w http.ResponseWriter, r *http.Request) {
	if !h.proxiesReady(w) {
		return
	}
	var body proxyStatusBody
	if err := httpx.Decode(w, r, &body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Please enter your OSCA ID and birth date.")
		return
	}
	record, _, ok := h.verifySenior(w, r, body.OSCAID, body.BirthDate, "PUBLIC_PROXY_STATUS")
	if !ok {
		return
	}
	view, request, err := h.Proxies.SeniorStatus(r.Context(), record)
	if err != nil {
		log.Printf("public proxy status: %v", err)
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"proxy": view, "request": request})
}

// ProxySubmit handles POST /api/v1/public/proxy-requests: a new request.
func (h *Handler) ProxySubmit(w http.ResponseWriter, r *http.Request) {
	h.proxyWrite(w, r, false)
}

// ProxyResubmit handles POST /api/v1/public/proxy-requests/resubmit: fix and
// resend a request that staff marked Incomplete.
func (h *Handler) ProxyResubmit(w http.ResponseWriter, r *http.Request) {
	h.proxyWrite(w, r, true)
}

func (h *Handler) proxyWrite(w http.ResponseWriter, r *http.Request, resubmit bool) {
	if !h.proxiesReady(w) {
		return
	}
	var body proxySubmitBody
	if err := httpx.Decode(w, r, &body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Please fill in the form again.")
		return
	}
	action := "PUBLIC_PROXY_SUBMIT"
	if resubmit {
		action = "PUBLIC_PROXY_RESUBMIT"
	}
	record, oscaID, ok := h.verifySenior(w, r, body.OSCAID, body.BirthDate, action)
	if !ok {
		return
	}
	sent, err := h.submitsToday(r.Context(), oscaID)
	if err != nil {
		log.Printf("proxy request rate limit: %v", err)
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
		return
	}
	if sent >= SubmitsPerDay {
		httpx.JSON(w, http.StatusTooManyRequests, map[string]any{
			"error":  "You have sent the most requests allowed today. Please try again tomorrow, or visit the OSCA office.",
			"reason": "DAILY_LIMIT",
		})
		return
	}
	ip := httpx.ClientIP(r)
	var request *proxy.Request
	if resubmit {
		request, err = h.Proxies.ResubmitFromApp(r.Context(), record, body.RequestInput, ip)
	} else {
		request, err = h.Proxies.SubmitFromApp(r.Context(), record, body.RequestInput, ip)
	}
	var fields proxy.FieldErrors
	var rule *proxy.RuleError
	switch {
	case errors.As(err, &fields):
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{
			"error": "Please correct the highlighted fields.", "fields": fields})
		return
	case errors.As(err, &rule):
		httpx.JSON(w, http.StatusConflict, map[string]any{"error": rule.Message, "reason": rule.Reason,
			"can_submit_after": rule.After})
		return
	case err != nil:
		log.Printf("public proxy request: %v", err)
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
		return
	}
	h.recordSubmit(r.Context(), oscaID)
	status := http.StatusCreated
	if resubmit {
		status = http.StatusOK
	}
	httpx.JSON(w, status, map[string]any{"reference_no": request.ReferenceNo, "status": request.Status,
		"submitted_at": request.SubmittedAt, "updated_at": request.UpdatedAt})
}
