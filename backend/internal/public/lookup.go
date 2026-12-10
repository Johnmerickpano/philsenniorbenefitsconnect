// Package public serves the senior citizen app's read-only record lookup.
//
// Privacy rules:
//   - Two identifiers are required: OSCA ID AND birth date.
//   - "Not found" is returned both for an unknown ID and for a wrong birth date,
//     so the endpoint cannot be used to discover which OSCA IDs exist.
//   - Wrong attempts lock the OSCA ID for 1 minute, then 5 minutes, then
//     1 hour (hashed; raw IDs are never stored). See LockoutDuration.
//   - The response contains only what the result screen shows: no address,
//     no internal IDs. Of the authorized representative it shows only the
//     name, relationship and status (never the ID number or mobile number).
//   - The representative request endpoints (proxy_requests.go) check the OSCA
//     ID and birth date the same way, with the same lockout.
package public

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"net/http"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/payout"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/gocql/gocql"
)

var oscaIDPattern = regexp.MustCompile(`^[A-Z0-9][A-Z0-9-]{2,31}$`)

// Handler serves POST /api/v1/public/lookup.
type Handler struct {
	session    *gocql.Session
	records    *beneficiary.Repository
	payouts    *payout.Repository
	audit      *audit.Logger
	hashKey    []byte
	maxPerHour int

	// Proxies serves the authorized-representative card and requests (optional).
	Proxies *proxy.Handler
}

// NewHandler creates the lookup endpoint. secret seeds the OSCA-ID hashing key.
func NewHandler(session *gocql.Session, records *beneficiary.Repository, payouts *payout.Repository,
	auditLog *audit.Logger, secret string, maxPerHour int) *Handler {
	key := sha256.Sum256([]byte("psbc-public-lookup:" + secret))
	return &Handler{session: session, records: records, payouts: payouts, audit: auditLog, hashKey: key[:],
		maxPerHour: maxPerHour}
}

type lookupRequest struct {
	OSCAID    string `json:"osca_id"`
	BirthDate string `json:"birth_date"`
}

// Payout is the upcoming schedule shown in the app.
type Payout struct {
	Date         string    `json:"date"`
	Time         string    `json:"time"`
	Amount       string    `json:"amount"`
	VenueName    string    `json:"venue_name"`
	VenueAddress *string   `json:"venue_address,omitempty"`
	Instructions *string   `json:"instructions,omitempty"`
	UpdatedAt    time.Time `json:"updated_at"`
}

// Result is everything the result screen needs, and nothing more.
type Result struct {
	FullName string `json:"full_name"`
	OSCAID   string `json:"osca_id"`
	Barangay string `json:"barangay"`
	Age      int    `json:"age"`
	Eligible bool   `json:"eligible"`
	// ELIGIBLE | PAYOUT_ON_HOLD | NOT_ACTIVE | UNDER_AGE (the app shows a friendly message).
	EligibilityReason string  `json:"eligibility_reason"`
	Payout            *Payout `json:"payout"`
	// Proxy is the authorized-representative card (request status or the
	// registered representative's name, relationship and stage).
	Proxy *proxy.SeniorProxy `json:"proxy"`
}

const notFoundMessage = "We could not find a record with that OSCA ID and birth date. Please check both and try again."

// Wrong-attempt lockout, per OSCA ID (hashed):
//
//   - Only wrong attempts (unknown ID or wrong birth date) count. A correct
//     lookup clears the history, so seniors checking their own record are
//     never locked out.
//   - After maxPerHour wrong attempts the ID is locked: 1 minute the first
//     time, 5 minutes the second, then 1 hour each time after that.
//   - Lockouts are remembered for 24 hours; wrong attempts for 1 hour.
var lockoutSteps = []time.Duration{time.Minute, 5 * time.Minute, time.Hour}

const (
	lockoutMemory     = 24 * time.Hour
	wrongAttemptTTL   = time.Hour
	lockoutTTLSeconds = int(lockoutMemory / time.Second)
)

// LockoutDuration is how long the n-th lockout (1-based) lasts.
func LockoutDuration(n int) time.Duration {
	switch {
	case n <= 0:
		return 0
	case n > len(lockoutSteps):
		return lockoutSteps[len(lockoutSteps)-1]
	default:
		return lockoutSteps[n-1]
	}
}

func (h *Handler) hashID(oscaID string) string {
	mac := hmac.New(sha256.New, h.hashKey)
	_, _ = mac.Write([]byte(oscaID))
	return hex.EncodeToString(mac.Sum(nil))[:40]
}

func (h *Handler) failKey(oscaID string) string { return "lookup:fail:" + h.hashID(oscaID) }
func (h *Handler) lockKey(oscaID string) string { return "lookup:lock:" + h.hashID(oscaID) }

// lockState returns how many lockouts the ID had in the last 24 hours, the
// newest one, and how long it still has to wait (0 when not locked).
func (h *Handler) lockState(ctx context.Context, oscaID string, now time.Time) (int, *gocql.UUID, time.Duration, error) {
	iter := h.session.Query(`SELECT event_id FROM rate_limit_events WHERE bucket_key = ?`, h.lockKey(oscaID)).
		WithContext(ctx).Iter()
	var (
		id     gocql.UUID
		count  int
		latest *gocql.UUID
	)
	for iter.Scan(&id) { // newest first (CLUSTERING ORDER BY event_id DESC)
		if latest == nil {
			copied := id
			latest = &copied
		}
		count++
	}
	if err := iter.Close(); err != nil {
		return 0, nil, 0, err
	}
	if latest == nil {
		return 0, nil, 0, nil
	}
	wait := latest.Time().Add(LockoutDuration(count)).Sub(now)
	if wait < 0 {
		wait = 0
	}
	return count, latest, wait, nil
}

// recordWrongAttempt stores a wrong attempt. When it is the last one allowed
// since the previous lockout, it starts the next lockout and returns its length.
func (h *Handler) recordWrongAttempt(ctx context.Context, oscaID string, lockouts int, latest *gocql.UUID) (time.Duration, error) {
	key := h.failKey(oscaID)
	if err := h.session.Query(`INSERT INTO rate_limit_events (bucket_key, event_id) VALUES (?, ?) USING TTL ?`,
		key, gocql.TimeUUID(), int(wrongAttemptTTL/time.Second)).WithContext(ctx).Exec(); err != nil {
		return 0, err
	}
	var wrong int64
	query := h.session.Query(`SELECT COUNT(*) FROM rate_limit_events WHERE bucket_key = ?`, key)
	if latest != nil { // only attempts after the previous lockout count toward the next one
		query = h.session.Query(`SELECT COUNT(*) FROM rate_limit_events WHERE bucket_key = ? AND event_id > ?`, key, *latest)
	}
	if err := query.WithContext(ctx).Scan(&wrong); err != nil {
		return 0, err
	}
	if wrong < int64(h.maxPerHour) {
		return 0, nil
	}
	if err := h.session.Query(`INSERT INTO rate_limit_events (bucket_key, event_id) VALUES (?, ?) USING TTL ?`,
		h.lockKey(oscaID), gocql.TimeUUID(), lockoutTTLSeconds).WithContext(ctx).Exec(); err != nil {
		return 0, err
	}
	return LockoutDuration(lockouts + 1), nil
}

// clearAttempts forgets wrong attempts and lockouts after a correct lookup.
func (h *Handler) clearAttempts(ctx context.Context, oscaID string) {
	for _, key := range []string{h.failKey(oscaID), h.lockKey(oscaID)} {
		if err := h.session.Query(`DELETE FROM rate_limit_events WHERE bucket_key = ?`, key).
			WithContext(ctx).Exec(); err != nil {
			log.Printf("public lookup: clear attempts: %v", err)
		}
	}
}

// waitText is the English wait time used in the error message ("1 minute").
func waitText(wait time.Duration) string {
	minutes := int((wait + time.Minute - 1) / time.Minute) // round up
	switch {
	case minutes <= 1:
		return "1 minute"
	case minutes < 60:
		return fmt.Sprintf("%d minutes", minutes)
	default:
		return "1 hour"
	}
}

// tooManyTries answers 429 with the remaining wait in Retry-After and the body.
func tooManyTries(w http.ResponseWriter, wait time.Duration) {
	seconds := int((wait + time.Second - 1) / time.Second)
	if seconds < 1 {
		seconds = 1
	}
	w.Header().Set("Retry-After", strconv.Itoa(seconds))
	httpx.JSON(w, http.StatusTooManyRequests, map[string]any{
		"error":               "Too many tries for this OSCA ID. Please wait " + waitText(wait) + ", or visit the OSCA office for help.",
		"retry_after_seconds": seconds,
	})
}

func displayName(b *schema.Beneficiary) string {
	var parts []string
	for _, p := range []*string{b.FirstName, b.LastName, b.Suffix} {
		if p != nil && strings.TrimSpace(*p) != "" {
			parts = append(parts, strings.TrimSpace(*p))
		}
	}
	return strings.Join(parts, " ")
}

// verifySenior checks an OSCA ID and birth date the same way for every public
// endpoint: format checks, the wrong-attempt lockout, one "not found" answer
// for an unknown ID and a wrong birth date, and an audit entry under action.
// It writes the error response itself and returns ok=false on any failure.
func (h *Handler) verifySenior(w http.ResponseWriter, r *http.Request, rawOSCAID, rawBirthDate, action string,
) (record *schema.Beneficiary, oscaID string, ok bool) {
	oscaID = strings.ToUpper(strings.TrimSpace(rawOSCAID))
	if !oscaIDPattern.MatchString(oscaID) {
		httpx.Error(w, http.StatusBadRequest, "Please enter your OSCA ID exactly as printed on your card.")
		return nil, "", false
	}
	birthDate, err := time.Parse("2006-01-02", strings.TrimSpace(rawBirthDate))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "Please enter your birth date.")
		return nil, "", false
	}

	ip := httpx.ClientIP(r)
	lockouts, latestLockout, wait, err := h.lockState(r.Context(), oscaID, time.Now())
	if err != nil {
		log.Printf("public lookup rate limit: %v", err)
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
		return nil, "", false
	}
	if wait > 0 {
		h.audit.MustRecord(r.Context(), audit.Event{ActorRole: "PUBLIC", Action: action,
			EntityType: "public_lookup", EntityID: "-", Result: schema.AuditDenied, IPAddress: ip,
			After: map[string]any{"reason": "rate_limited", "lockout": lockouts}})
		tooManyTries(w, wait)
		return nil, "", false
	}

	record, err = h.records.GetByOSCAID(r.Context(), oscaID)
	found := err == nil && record.BirthDate != nil &&
		record.BirthDate.Format("2006-01-02") == birthDate.Format("2006-01-02") &&
		record.RecordStatus != schema.BeneficiaryArchived
	if err != nil && !errors.Is(err, beneficiary.ErrNotFound) {
		httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
		return nil, "", false
	}
	if !found {
		h.audit.MustRecord(r.Context(), audit.Event{ActorRole: "PUBLIC", Action: action,
			EntityType: "public_lookup", EntityID: "-", Result: schema.AuditFailed, IPAddress: ip,
			After: map[string]string{"reason": "not_found"}})
		locked, err := h.recordWrongAttempt(r.Context(), oscaID, lockouts, latestLockout)
		if err != nil {
			log.Printf("public lookup rate limit: %v", err)
		}
		if locked > 0 {
			tooManyTries(w, locked)
			return nil, "", false
		}
		httpx.Error(w, http.StatusNotFound, notFoundMessage)
		return nil, "", false
	}
	h.clearAttempts(r.Context(), oscaID)
	return record, oscaID, true
}

// Lookup handles POST /api/v1/public/lookup.
func (h *Handler) Lookup(w http.ResponseWriter, r *http.Request) {
	var req lookupRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, "Please enter your OSCA ID and birth date.")
		return
	}
	record, oscaID, ok := h.verifySenior(w, r, req.OSCAID, req.BirthDate, "PUBLIC_LOOKUP")
	if !ok {
		return
	}
	ip := httpx.ClientIP(r)

	now := time.Now()
	hold := record.PayoutHold != nil && *record.PayoutHold
	age := beneficiary.AgeOn(*record.BirthDate, now)
	result := Result{
		FullName: displayName(record), OSCAID: oscaID, Age: age,
		Eligible: beneficiary.IsPayoutEligible(string(record.RecordStatus), record.BirthDate, hold, now),
	}
	if record.BarangayName != nil {
		result.Barangay = *record.BarangayName
	}
	switch {
	case result.Eligible:
		result.EligibilityReason = "ELIGIBLE"
	case age < beneficiary.MinimumPensionAge:
		result.EligibilityReason = "UNDER_AGE"
	case hold:
		result.EligibilityReason = "PAYOUT_ON_HOLD"
	default:
		result.EligibilityReason = "NOT_ACTIVE"
	}

	if result.Eligible && record.BarangayCode != nil {
		next, err := h.payouts.NextPublished(r.Context(), *record.BarangayCode, now)
		if err != nil {
			httpx.Error(w, http.StatusServiceUnavailable, "The service is busy. Please try again in a few minutes.")
			return
		}
		if next != nil {
			result.Payout = &Payout{Date: next.Date, Time: next.Time, Amount: next.Amount, VenueName: next.VenueName,
				VenueAddress: next.VenueAddress, Instructions: next.Instructions, UpdatedAt: next.UpdatedAt}
		}
	}

	if h.Proxies != nil {
		view, _, err := h.Proxies.SeniorView(r.Context(), record)
		if err != nil {
			// The rest of the record is still useful: answer without the card.
			log.Printf("public lookup: representative card: %v", err)
		} else {
			result.Proxy = view
		}
	}

	h.audit.MustRecord(r.Context(), audit.Event{ActorRole: "PUBLIC", Action: "PUBLIC_LOOKUP",
		EntityType: "beneficiary", EntityID: record.BeneficiaryID.String(), Result: schema.AuditSuccess, IPAddress: ip,
		After: map[string]any{"eligible": result.Eligible, "payout_shown": result.Payout != nil,
			"proxy_shown": result.Proxy != nil}})
	httpx.JSON(w, http.StatusOK, result)
}

// Health is a tiny public endpoint the app uses to show "no connection" early.
func Health(w http.ResponseWriter, _ *http.Request) {
	httpx.JSON(w, http.StatusOK, map[string]string{"status": "ok", "time": fmt.Sprint(time.Now().Unix())})
}
