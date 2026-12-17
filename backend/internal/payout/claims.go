package payout

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// Claim methods.
const (
	MethodSelf           = "SELF"
	MethodRepresentative = "REPRESENTATIVE"
)

// Claim is a recorded claim.
type Claim struct {
	BeneficiaryID string    `json:"beneficiary_id"`
	Method        string    `json:"method"`
	RecordedAt    time.Time `json:"recorded_at"`
	RepID         *string   `json:"rep_id,omitempty"`
}

// Claims returns every claim of a schedule keyed by beneficiary.
func (r *Repository) Claims(ctx context.Context, id gocql.UUID) (map[gocql.UUID]Claim, error) {
	out := map[gocql.UUID]Claim{}
	for _, method := range []string{MethodSelf, MethodRepresentative} {
		iter := r.session.Query(`SELECT beneficiary_id, recorded_at, rep_id FROM payout_claims_by_schedule_method
 WHERE schedule_id = ? AND claim_method = ?`, id, method).WithContext(ctx).Iter()
		var (
			bid      gocql.UUID
			recorded time.Time
			rep      *gocql.UUID
		)
		for iter.Scan(&bid, &recorded, &rep) {
			claim := Claim{BeneficiaryID: bid.String(), Method: method, RecordedAt: recorded}
			if rep != nil {
				value := rep.String()
				claim.RepID = &value
			}
			out[bid] = claim
			rep = nil
		}
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("list claims: %w", err)
		}
	}
	return out, nil
}

// ClaimCounts counts claims per method.
func (r *Repository) ClaimCounts(ctx context.Context, id gocql.UUID) (map[string]int64, error) {
	counts := map[string]int64{}
	var total int64
	for _, method := range []string{MethodSelf, MethodRepresentative} {
		var n int64
		if err := r.session.Query(`SELECT COUNT(*) FROM payout_claims_by_schedule_method WHERE schedule_id = ? AND claim_method = ?`,
			id, method).WithContext(ctx).Scan(&n); err != nil {
			return nil, fmt.Errorf("count claims: %w", err)
		}
		counts[method] = n
		total += n
	}
	counts["ALL"] = total
	return counts, nil
}

type claimRequest struct {
	OSCAID string `json:"osca_id"`
	Method string `json:"method"`
}

// RecordClaim handles POST /api/v1/payouts/{id}/claims.
func (h *Handler) RecordClaim(w http.ResponseWriter, r *http.Request) {
	id, ok := scheduleID(w, r)
	if !ok {
		return
	}
	var req claimRequest
	if err := httpx.Decode(w, r, &req); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	if req.Method != MethodSelf && req.Method != MethodRepresentative {
		httpx.Error(w, http.StatusBadRequest, "method must be SELF or REPRESENTATIVE")
		return
	}
	s, err := h.repo.Get(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusNotFound, "schedule not found")
		return
	}
	if s.Status != string(schema.PayoutSchedulePublished) {
		httpx.Error(w, http.StatusConflict, "Claims can only be recorded for a published schedule.")
		return
	}
	b, err := h.records.GetByOSCAID(r.Context(), strings.ToUpper(strings.TrimSpace(req.OSCAID)))
	if errors.Is(err, beneficiary.ErrNotFound) {
		httpx.Error(w, http.StatusNotFound, "No record has this OSCA ID.")
		return
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the record")
		return
	}
	inSchedule := false
	for _, code := range s.BarangayCodes {
		inSchedule = inSchedule || (b.BarangayCode != nil && *b.BarangayCode == code)
	}
	if !inSchedule {
		httpx.Error(w, http.StatusConflict, "This beneficiary's barangay is not covered by this schedule.")
		return
	}
	if !beneficiary.IsPayoutEligible(string(b.RecordStatus), b.BirthDate, b.PayoutHold != nil && *b.PayoutHold, time.Now()) {
		httpx.Error(w, http.StatusConflict, "This beneficiary is not eligible for payout (status, age or payout hold).")
		return
	}
	claims, err := h.repo.Claims(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not check existing claims")
		return
	}
	if existing, claimed := claims[b.BeneficiaryID]; claimed {
		httpx.Error(w, http.StatusConflict, "Already claimed on "+existing.RecordedAt.In(manila).Format("Jan 2, 2006 3:04 PM")+".")
		return
	}

	var repID *gocql.UUID
	if req.Method == MethodRepresentative {
		var rid gocql.UUID
		iter := h.repo.session.Query(`SELECT rep_id, auth_status FROM representatives_by_beneficiary WHERE beneficiary_id = ?`,
			b.BeneficiaryID).WithContext(r.Context()).Iter()
		var status string
		for iter.Scan(&rid, &status) {
			if status == string(schema.RepresentativeVerified) {
				found := rid
				repID = &found
				break
			}
		}
		_ = iter.Close()
		if repID == nil {
			httpx.Error(w, http.StatusConflict, "This beneficiary has no verified representative in the proxy registry.")
			return
		}
	}

	actor := actorOf(r)
	now := time.Now().UTC()
	batch := h.repo.session.NewBatch(gocql.LoggedBatch).WithContext(r.Context())
	batch.Query(`INSERT INTO payout_claims_by_schedule_method (schedule_id, claim_method, beneficiary_id, rep_id,
 recorded_by, recorded_at) VALUES (?, ?, ?, ?, ?, ?)`, id, req.Method, b.BeneficiaryID, repID, actor.UUID(), now)
	batch.Query(`INSERT INTO payout_claims_by_beneficiary (beneficiary_id, recorded_at, schedule_id, claim_method, rep_id)
 VALUES (?, ?, ?, ?, ?)`, b.BeneficiaryID, now, id, req.Method, repID)
	if err := h.repo.session.ExecuteBatch(batch); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not record the claim")
		return
	}
	_, _ = h.records.Apply(r.Context(), b.BeneficiaryID, actor.UUID(), beneficiary.Mutation{LastClaimAt: &now})
	h.record(r, "PAYOUT_CLAIM_RECORDED", id.String(), nil, map[string]any{
		"beneficiary_id": b.BeneficiaryID.String(), "method": req.Method,
	})
	counts, _ := h.repo.ClaimCounts(r.Context(), id)
	httpx.JSON(w, http.StatusCreated, map[string]any{"claims": counts, "beneficiary_id": b.BeneficiaryID.String()})
}
