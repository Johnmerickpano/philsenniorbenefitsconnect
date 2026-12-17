// Package review implements the staff review queue: possible duplicates,
// deceased verification and status changes that need approval. Flags never
// change a record by themselves; a staff decision does, and is audited.
package review

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

var (
	ErrFlagNotFound = errors.New("review flag not found")
	ErrFlagClosed   = errors.New("review flag is already decided")
)

// Flag is a review flag with the fields added in migration 010.
type Flag struct {
	FlagID               gocql.UUID        `json:"flag_id"`
	BeneficiaryID        gocql.UUID        `json:"beneficiary_id"`
	RelatedBeneficiaryID *gocql.UUID       `json:"related_beneficiary_id,omitempty"`
	FlagType             string            `json:"flag_type"`
	Status               string            `json:"status"`
	Source               string            `json:"source"`
	Reason               *string           `json:"reason,omitempty"`
	RaisedBy             gocql.UUID        `json:"raised_by"`
	RaisedAt             time.Time         `json:"raised_at"`
	DecidedBy            *gocql.UUID       `json:"decided_by,omitempty"`
	DecidedAt            *time.Time        `json:"decided_at,omitempty"`
	Decision             *string           `json:"decision,omitempty"`
	DecisionRemarks      *string           `json:"decision_remarks,omitempty"`
	MatchScore           *int              `json:"match_score,omitempty"`
	Evidence             map[string]string `json:"evidence,omitempty"`
	ReportedBy           *string           `json:"reported_by,omitempty"`
	PendingStatus        *string           `json:"pending_status,omitempty"`
	HoldPayout           bool              `json:"hold_payout"`
}

// IsOpen reports whether the flag still awaits a decision.
func (f *Flag) IsOpen() bool {
	return f.Status == string(schema.ReviewFlagOpen) || f.Status == string(schema.ReviewFlagUnderReview)
}

// Repository persists review flags.
type Repository struct {
	session *gocql.Session
}

// NewRepository creates a review repository.
func NewRepository(session *gocql.Session) *Repository { return &Repository{session: session} }

// Insert writes a new flag to all flag tables.
func (r *Repository) Insert(ctx context.Context, f *Flag) error {
	if f.FlagID == (gocql.UUID{}) {
		f.FlagID = gocql.TimeUUID()
	}
	if f.RaisedAt.IsZero() {
		f.RaisedAt = time.Now().UTC()
	}
	if f.Status == "" {
		f.Status = string(schema.ReviewFlagOpen)
	}
	batch := r.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`INSERT INTO review_flags_by_id (flag_id, beneficiary_id, related_beneficiary_id, flag_type,
 status, source, reason, raised_by, raised_at, match_score, evidence, reported_by, pending_status, hold_payout)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		f.FlagID, f.BeneficiaryID, f.RelatedBeneficiaryID, f.FlagType, f.Status, f.Source, f.Reason,
		f.RaisedBy, f.RaisedAt, f.MatchScore, f.Evidence, f.ReportedBy, f.PendingStatus, f.HoldPayout)
	batch.Query(`INSERT INTO review_flags_open (flag_type, raised_at, flag_id, beneficiary_id,
 related_beneficiary_id, status, reason, match_score, pending_status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		f.FlagType, f.RaisedAt, f.FlagID, f.BeneficiaryID, f.RelatedBeneficiaryID, f.Status, f.Reason,
		f.MatchScore, f.PendingStatus)
	batch.Query(`INSERT INTO review_flags_by_beneficiary (beneficiary_id, raised_at, flag_id, flag_type, status)
 VALUES (?, ?, ?, ?, ?)`, f.BeneficiaryID, f.RaisedAt, f.FlagID, f.FlagType, f.Status)
	if f.RelatedBeneficiaryID != nil {
		batch.Query(`INSERT INTO review_flags_by_beneficiary (beneficiary_id, raised_at, flag_id, flag_type, status)
 VALUES (?, ?, ?, ?, ?)`, *f.RelatedBeneficiaryID, f.RaisedAt, f.FlagID, f.FlagType, f.Status)
	}
	if err := r.session.ExecuteBatch(batch); err != nil {
		return fmt.Errorf("insert review flag: %w", err)
	}
	return nil
}

// Get loads one flag.
func (r *Repository) Get(ctx context.Context, id gocql.UUID) (*Flag, error) {
	f := &Flag{}
	var hold *bool
	err := r.session.Query(`SELECT flag_id, beneficiary_id, related_beneficiary_id, flag_type, status, source,
 reason, raised_by, raised_at, decided_by, decided_at, decision, decision_remarks, match_score, evidence,
 reported_by, pending_status, hold_payout FROM review_flags_by_id WHERE flag_id = ?`, id).WithContext(ctx).Scan(
		&f.FlagID, &f.BeneficiaryID, &f.RelatedBeneficiaryID, &f.FlagType, &f.Status, &f.Source, &f.Reason,
		&f.RaisedBy, &f.RaisedAt, &f.DecidedBy, &f.DecidedAt, &f.Decision, &f.DecisionRemarks, &f.MatchScore,
		&f.Evidence, &f.ReportedBy, &f.PendingStatus, &hold)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, ErrFlagNotFound
	}
	if err != nil {
		return nil, fmt.Errorf("get review flag: %w", err)
	}
	f.HoldPayout = hold != nil && *hold
	return f, nil
}

// ListOpen returns all open flags (optionally of one type), newest first.
// The open working set is small (decided flags move out), so it is read whole.
func (r *Repository) ListOpen(ctx context.Context, flagType string) ([]Flag, error) {
	types := schema.AllReviewFlagTypes
	if flagType != "" {
		types = []schema.ReviewFlagType{schema.ReviewFlagType(flagType)}
	}
	var ids []gocql.UUID
	for _, t := range types {
		iter := r.session.Query(`SELECT flag_id FROM review_flags_open WHERE flag_type = ?`, string(t)).
			WithContext(ctx).Iter()
		var id gocql.UUID
		for iter.Scan(&id) {
			ids = append(ids, id)
		}
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("list open flags: %w", err)
		}
	}
	flags := make([]Flag, 0, len(ids))
	for _, id := range ids {
		f, err := r.Get(ctx, id)
		if errors.Is(err, ErrFlagNotFound) {
			continue
		}
		if err != nil {
			return nil, err
		}
		flags = append(flags, *f)
	}
	sort.Slice(flags, func(i, j int) bool { return flags[i].RaisedAt.After(flags[j].RaisedAt) })
	return flags, nil
}

// CountOpen counts open flags per type.
func (r *Repository) CountOpen(ctx context.Context) (map[string]int64, error) {
	counts := map[string]int64{}
	for _, t := range schema.AllReviewFlagTypes {
		var n int64
		if err := r.session.Query(`SELECT COUNT(*) FROM review_flags_open WHERE flag_type = ?`, string(t)).
			WithContext(ctx).Scan(&n); err != nil {
			return nil, fmt.Errorf("count open flags: %w", err)
		}
		counts[string(t)] = n
	}
	return counts, nil
}

// OpenFlagsOf returns the open flags that involve a beneficiary.
func (r *Repository) OpenFlagsOf(ctx context.Context, beneficiaryID gocql.UUID) ([]Flag, error) {
	iter := r.session.Query(`SELECT flag_id, status FROM review_flags_by_beneficiary WHERE beneficiary_id = ?`,
		beneficiaryID).WithContext(ctx).Iter()
	var (
		id     gocql.UUID
		status string
		ids    []gocql.UUID
	)
	for iter.Scan(&id, &status) {
		if status == string(schema.ReviewFlagOpen) || status == string(schema.ReviewFlagUnderReview) {
			ids = append(ids, id)
		}
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("list beneficiary flags: %w", err)
	}
	var flags []Flag
	for _, flagID := range ids {
		f, err := r.Get(ctx, flagID)
		if err != nil {
			continue
		}
		if f.IsOpen() {
			flags = append(flags, *f)
		}
	}
	return flags, nil
}

// PairDecided reports whether two records were already judged (not a duplicate / merged).
func (r *Repository) PairDecided(ctx context.Context, a, b gocql.UUID) (bool, error) {
	var decision string
	err := r.session.Query(`SELECT decision FROM duplicate_pair_decisions WHERE pair_key = ?`, PairKey(a, b)).
		WithContext(ctx).Scan(&decision)
	if errors.Is(err, gocql.ErrNotFound) {
		return false, nil
	}
	if err != nil {
		return false, fmt.Errorf("check pair decision: %w", err)
	}
	return true, nil
}

// PairKey is the order-independent key of two records.
func PairKey(a, b gocql.UUID) string {
	x, y := a.String(), b.String()
	if x > y {
		x, y = y, x
	}
	return x + ":" + y
}

// Close records a decision and moves the flag out of the open working set.
func (r *Repository) Close(ctx context.Context, f *Flag, status schema.ReviewFlagStatus, decision, remarks string,
	by gocql.UUID, pairDecision string) error {
	now := time.Now().UTC()
	var remarksPtr *string
	if remarks != "" {
		remarksPtr = &remarks
	}
	applied, err := r.session.Query(`UPDATE review_flags_by_id SET status = ?, decided_by = ?, decided_at = ?,
 decision = ?, decision_remarks = ? WHERE flag_id = ? IF status IN ('OPEN', 'UNDER_REVIEW')`,
		string(status), by, now, decision, remarksPtr, f.FlagID).WithContext(ctx).MapScanCAS(map[string]interface{}{})
	if err != nil {
		return fmt.Errorf("decide review flag: %w", err)
	}
	if !applied {
		return ErrFlagClosed
	}

	batch := r.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`DELETE FROM review_flags_open WHERE flag_type = ? AND raised_at = ? AND flag_id = ?`,
		f.FlagType, f.RaisedAt, f.FlagID)
	batch.Query(`INSERT INTO review_flags_closed (flag_type, month_bucket, decided_at, flag_id, beneficiary_id,
 status, decision) VALUES (?, ?, ?, ?, ?, ?, ?)`, f.FlagType, now.Format("2006-01"), now, f.FlagID,
		f.BeneficiaryID, string(status), decision)
	batch.Query(`UPDATE review_flags_by_beneficiary SET status = ? WHERE beneficiary_id = ? AND raised_at = ? AND flag_id = ?`,
		string(status), f.BeneficiaryID, f.RaisedAt, f.FlagID)
	if f.RelatedBeneficiaryID != nil {
		batch.Query(`UPDATE review_flags_by_beneficiary SET status = ? WHERE beneficiary_id = ? AND raised_at = ? AND flag_id = ?`,
			string(status), *f.RelatedBeneficiaryID, f.RaisedAt, f.FlagID)
		if pairDecision != "" {
			batch.Query(`INSERT INTO duplicate_pair_decisions (pair_key, decided_at, decided_by, decision, flag_id,
 remarks, rule) VALUES (?, ?, ?, ?, ?, ?, ?)`, PairKey(f.BeneficiaryID, *f.RelatedBeneficiaryID), now, by,
				pairDecision, f.FlagID, remarksPtr, "MATCH_SCORE")
		}
	}
	if err := r.session.ExecuteBatch(batch); err != nil {
		return fmt.Errorf("move decided flag: %w", err)
	}
	return nil
}

// SetEvidence updates document statuses of a flag.
func (r *Repository) SetEvidence(ctx context.Context, id gocql.UUID, evidence map[string]string) error {
	if err := r.session.Query(`UPDATE review_flags_by_id SET evidence = evidence + ? WHERE flag_id = ?`,
		evidence, id).WithContext(ctx).Exec(); err != nil {
		return fmt.Errorf("update evidence: %w", err)
	}
	return nil
}

// SetHoldPayout records whether the flag holds the beneficiary's payout.
func (r *Repository) SetHoldPayout(ctx context.Context, id gocql.UUID, hold bool) error {
	if err := r.session.Query(`UPDATE review_flags_by_id SET hold_payout = ? WHERE flag_id = ?`, hold, id).
		WithContext(ctx).Exec(); err != nil {
		return fmt.Errorf("update payout hold: %w", err)
	}
	return nil
}
