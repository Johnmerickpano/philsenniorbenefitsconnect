package public

import (
	"context"
	"errors"
	"io"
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

// FileUploadsPerDay is how many documents one OSCA ID may upload in 24 hours.
const FileUploadsPerDay = 60

func (h *Handler) uploadKey(oscaID string) string { return "proxyfile:" + h.hashID(oscaID) }

// ProxyUpload handles POST /api/v1/public/proxy-requests/files (multipart:
// osca_id, birth_date, doc_key, file): one document for the senior's open
// online request.
func (h *Handler) ProxyUpload(w http.ResponseWriter, r *http.Request) {
	if !h.proxiesReady(w) {
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, proxy.MaxFileBytes+1<<20)
	if err := r.ParseMultipartForm(1 << 20); err != nil {
		httpx.Error(w, http.StatusRequestEntityTooLarge, "The file is too large. The limit is 5 MB.")
		return
	}
	defer func() {
		if r.MultipartForm != nil {
			_ = r.MultipartForm.RemoveAll()
		}
	}()
	record, oscaID, ok := h.verifySenior(w, r, r.FormValue("osca_id"), r.FormValue("birth_date"), "PUBLIC_PROXY_UPLOAD")
	if !ok {
		return
	}
	var sent int64
	if err := h.session.Query(`SELECT COUNT(*) FROM rate_limit_events WHERE bucket_key = ?`, h.uploadKey(oscaID)).
		WithContext(r.Context()).Scan(&sent); err != nil {
		log.Printf("proxy upload rate limit: %v", err)
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
		return
	}
	if sent >= FileUploadsPerDay {
		httpx.JSON(w, http.StatusTooManyRequests, map[string]any{
			"error":  "You have uploaded the most files allowed today. Please try again tomorrow, or visit the OSCA office.",
			"reason": "DAILY_LIMIT",
		})
		return
	}
	file, header, err := r.FormFile("file")
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "Please choose a file.")
		return
	}
	defer file.Close()
	data, err := io.ReadAll(io.LimitReader(file, proxy.MaxFileBytes+1))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "The file could not be read. Please try again.")
		return
	}
	saved, err := h.Proxies.UploadFromApp(r.Context(), record, r.FormValue("doc_key"), header.Filename, data,
		httpx.ClientIP(r))
	if h.proxyFileError(w, err) {
		return
	}
	if err := h.session.Query(`INSERT INTO rate_limit_events (bucket_key, event_id) VALUES (?, ?) USING TTL ?`,
		h.uploadKey(oscaID), gocql.TimeUUID(), int(submitMemory/time.Second)).WithContext(r.Context()).Exec(); err != nil {
		log.Printf("proxy upload rate limit: %v", err)
	}
	httpx.JSON(w, http.StatusCreated, saved)
}

// ProxyRemoveFile handles POST /api/v1/public/proxy-requests/files/remove
// {"osca_id", "birth_date", "file_id"}: removes a file OSCA has not accepted.
func (h *Handler) ProxyRemoveFile(w http.ResponseWriter, r *http.Request) {
	if !h.proxiesReady(w) {
		return
	}
	var body struct {
		OSCAID    string `json:"osca_id"`
		BirthDate string `json:"birth_date"`
		FileID    string `json:"file_id"`
	}
	if err := httpx.Decode(w, r, &body); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Please try again.")
		return
	}
	record, _, ok := h.verifySenior(w, r, body.OSCAID, body.BirthDate, "PUBLIC_PROXY_REMOVE_FILE")
	if !ok {
		return
	}
	err := h.Proxies.RemoveFromApp(r.Context(), record, body.FileID, httpx.ClientIP(r))
	if h.proxyFileError(w, err) {
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// proxyFileError writes the response for a failed file call; false if err is nil.
func (h *Handler) proxyFileError(w http.ResponseWriter, err error) bool {
	var rule *proxy.RuleError
	switch {
	case err == nil:
		return false
	case errors.As(err, &rule):
		status := http.StatusConflict
		if rule.Reason == "FILE_TOO_LARGE" {
			status = http.StatusRequestEntityTooLarge
		} else if rule.Reason == "FILE_TYPE" || rule.Reason == "EMPTY_FILE" || rule.Reason == "UNKNOWN_DOCUMENT" {
			status = http.StatusUnprocessableEntity
		}
		httpx.JSON(w, status, map[string]any{"error": rule.Message, "reason": rule.Reason})
	default:
		log.Printf("public proxy file: %v", err)
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
	}
	return true
}
