package review

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/settings"
	"github.com/gocql/gocql"
)

// Evidence statuses for documents attached to a flag.
const (
	EvidenceMissing   = "MISSING"
	EvidenceSubmitted = "SUBMITTED"
	EvidenceVerified  = "VERIFIED"
)

// DefaultEvidence lists the documents expected for a requested status.
func DefaultEvidence(status schema.BeneficiaryStatus) map[string]string {
	switch status {
	case schema.BeneficiaryDeceased:
		return map[string]string{"PSA_DEATH_CERTIFICATE": EvidenceMissing, "BARANGAY_REPORT": EvidenceMissing}
	case schema.BeneficiaryTransferred:
		return map[string]string{"TRANSFER_CERTIFICATE": EvidenceMissing}
	default:
		return nil
	}
}

// Service holds review business rules.
type Service struct {
	flags    *Repository
	records  *beneficiary.Repository
	settings *settings.Store
	audit    *audit.Logger
}

// NewService creates the review service.
func NewService(flags *Repository, records *beneficiary.Repository, store *settings.Store, auditLog *audit.Logger) *Service {
	return &Service{flags: flags, records: records, settings: store, audit: auditLog}
}

// Flags exposes the repository (dashboard counts).
func (s *Service) Flags() *Repository { return s.flags }

func str(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

// PersonOf converts a record for scoring.
func PersonOf(b *schema.Beneficiary) Person {
	return Person{
		FirstName: str(b.FirstName), MiddleName: str(b.MiddleName), LastName: str(b.LastName),
		BirthDate: b.BirthDate, BarangayCode: str(b.BarangayCode),
	}
}

// Match is a scored duplicate candidate.
type Match struct {
	BeneficiaryID gocql.UUID `json:"beneficiary_id"`
	OSCAID        *string    `json:"osca_id"`
	Score         int        `json:"score"`
}

// FindDuplicates returns existing records that score at or above the
// configured threshold against p (excluding exclude).
func (s *Service) FindDuplicates(ctx context.Context, p Person, exclude *gocql.UUID) ([]Match, int, error) {
	cfg, err := s.settings.Get(ctx)
	if err != nil {
		return nil, 0, err
	}
	seen := map[gocql.UUID]bool{}
	if exclude != nil {
		seen[*exclude] = true
	}
	var matches []Match
	consider := func(id gocql.UUID, other Person, oscaID *string) {
		if seen[id] {
			return
		}
		seen[id] = true
		if score := MatchScore(p, other); score >= cfg.DuplicateMatchThreshold {
			matches = append(matches, Match{BeneficiaryID: id, OSCAID: oscaID, Score: score})
		}
	}

	if p.BirthDate != nil {
		candidates, err := s.records.CandidatesByBirthDate(ctx, *p.BirthDate)
		if err != nil {
			return nil, 0, err
		}
		for _, c := range candidates {
			consider(c.BeneficiaryID, Person{FirstName: str(c.FirstName), MiddleName: str(c.MiddleName),
				LastName: str(c.LastName), BirthDate: c.BirthDate, BarangayCode: str(c.BarangayCode)}, c.OSCAID)
		}
	}
	key := beneficiary.NameKey(&schema.Beneficiary{FirstName: &p.FirstName, MiddleName: &p.MiddleName, LastName: &p.LastName})
	ids, err := s.records.CandidatesByNameKey(ctx, key)
	if err != nil {
		return nil, 0, err
	}
	for _, id := range ids {
		if seen[id] {
			continue
		}
		other, err := s.records.GetByID(ctx, id)
		if err != nil {
			continue
		}
		consider(id, PersonOf(other), other.OSCAID)
	}
	return matches, cfg.DuplicateMatchThreshold, nil
}

// RaiseDuplicateFlags flags every likely duplicate of a newly saved record.
func (s *Service) RaiseDuplicateFlags(ctx context.Context, b *schema.Beneficiary, source schema.ReviewFlagSource,
	actor auth.AuthenticatedUser) (int, error) {
	matches, _, err := s.FindDuplicates(ctx, PersonOf(b), &b.BeneficiaryID)
	if err != nil {
		return 0, err
	}
	raised := 0
	for _, m := range matches {
		if decided, err := s.flags.PairDecided(ctx, b.BeneficiaryID, m.BeneficiaryID); err != nil || decided {
			continue
		}
		related := m.BeneficiaryID
		score := m.Score
		reason := fmt.Sprintf("Possible duplicate (%d%% match)", m.Score)
		flag := &Flag{
			BeneficiaryID: b.BeneficiaryID, RelatedBeneficiaryID: &related,
			FlagType: string(schema.ReviewPossibleDuplicate), Source: string(source), Reason: &reason,
			RaisedBy: actor.UUID(), MatchScore: &score,
		}
		if err := s.flags.Insert(ctx, flag); err != nil {
			return raised, err
		}
		s.markListing(ctx, b.BeneficiaryID, actor, schema.ReviewPossibleDuplicate)
		s.markListing(ctx, related, actor, schema.ReviewPossibleDuplicate)
		s.audit.MustRecord(ctx, audit.Event{
			ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "REVIEW_FLAG_RAISED",
			EntityType: "review_flag", EntityID: flag.FlagID.String(),
			After: map[string]any{"type": flag.FlagType, "beneficiary_id": b.BeneficiaryID.String(),
				"related_beneficiary_id": related.String(), "match_score": score, "source": source},
		})
		raised++
	}
	return raised, nil
}

func (s *Service) markListing(ctx context.Context, id gocql.UUID, actor auth.AuthenticatedUser, t schema.ReviewFlagType) {
	value := string(t)
	_, _ = s.records.Apply(ctx, id, actor.UUID(), beneficiary.Mutation{SetReviewFlag: true, ReviewFlag: &value})
}

// refreshListing shows the newest remaining open flag (or none) on the record.
func (s *Service) refreshListing(ctx context.Context, id gocql.UUID, actor auth.AuthenticatedUser) {
	open, err := s.flags.OpenFlagsOf(ctx, id)
	if err != nil {
		return
	}
	var flag *string
	if len(open) > 0 {
		flag = &open[0].FlagType
	}
	_, _ = s.records.Apply(ctx, id, actor.UUID(), beneficiary.Mutation{SetReviewFlag: true, ReviewFlag: flag})
}

// StatusChangeResult tells the client whether the change was applied or queued.
type StatusChangeResult struct {
	Applied bool                `json:"applied"`
	Queued  bool                `json:"queued"`
	FlagID  *string             `json:"flag_id,omitempty"`
	Record  *schema.Beneficiary `json:"record,omitempty"`
}

var ErrPendingChange = errors.New("a status change for this record is already waiting for review")

// RequestStatusChange applies the change or, when Settings require
// verification for the target status, queues it in the review queue.
func (s *Service) RequestStatusChange(ctx context.Context, actor auth.AuthenticatedUser, id gocql.UUID,
	status schema.BeneficiaryStatus, remarks, reportedBy string) (*StatusChangeResult, error) {
	current, err := s.records.GetByID(ctx, id)
	if err != nil {
		return nil, err
	}
	if current.RecordStatus == status {
		return &StatusChangeResult{Applied: true, Record: current}, nil
	}
	cfg, err := s.settings.Get(ctx)
	if err != nil {
		return nil, err
	}

	if !cfg.RequiresVerification(status) {
		updated, err := s.records.Apply(ctx, id, actor.UUID(), beneficiary.Mutation{
			Status: &status, Remarks: remarks, ArchiveReason: &remarks,
		})
		if err != nil {
			return nil, err
		}
		s.audit.MustRecord(ctx, audit.Event{
			ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "BENEFICIARY_STATUS_CHANGE",
			EntityType: "beneficiary", EntityID: id.String(),
			Before: map[string]any{"status": current.RecordStatus}, After: map[string]any{"status": status, "remarks": remarks},
		})
		return &StatusChangeResult{Applied: true, Record: updated}, nil
	}

	open, err := s.flags.OpenFlagsOf(ctx, id)
	if err != nil {
		return nil, err
	}
	for _, f := range open {
		if f.PendingStatus != nil {
			return nil, ErrPendingChange
		}
	}

	flagType := schema.ReviewStatusChange
	if status == schema.BeneficiaryDeceased {
		flagType = schema.ReviewDeceasedVerification
	}
	pending := string(status)
	reason := strings.TrimSpace(remarks)
	flag := &Flag{
		BeneficiaryID: id, FlagType: string(flagType), Source: string(schema.ReviewSourceManual),
		RaisedBy: actor.UUID(), PendingStatus: &pending, Evidence: DefaultEvidence(status),
	}
	if reason != "" {
		flag.Reason = &reason
	}
	if reportedBy = strings.TrimSpace(reportedBy); reportedBy != "" {
		flag.ReportedBy = &reportedBy
	}
	if err := s.flags.Insert(ctx, flag); err != nil {
		return nil, err
	}
	s.markListing(ctx, id, actor, flagType)
	s.audit.MustRecord(ctx, audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "BENEFICIARY_STATUS_CHANGE_REQUESTED",
		EntityType: "beneficiary", EntityID: id.String(),
		Before: map[string]any{"status": current.RecordStatus},
		After:  map[string]any{"requested_status": status, "flag_id": flag.FlagID.String(), "remarks": remarks},
	})
	flagID := flag.FlagID.String()
	return &StatusChangeResult{Queued: true, FlagID: &flagID}, nil
}

// Decision actions.
const (
	ActionNotDuplicate = "NOT_DUPLICATE"
	ActionMerge        = "MERGE"
	ActionApprove      = "APPROVE"
	ActionReject       = "REJECT"
)

var ErrInvalidDecision = errors.New("invalid decision for this flag")

// Decide applies a staff decision to an open flag.
func (s *Service) Decide(ctx context.Context, actor auth.AuthenticatedUser, flagID gocql.UUID, action string,
	keepID *gocql.UUID, remarks string) (*Flag, error) {
	flag, err := s.flags.Get(ctx, flagID)
	if err != nil {
		return nil, err
	}
	if !flag.IsOpen() {
		return nil, ErrFlagClosed
	}
	remarks = strings.TrimSpace(remarks)
	isDuplicate := flag.FlagType == string(schema.ReviewPossibleDuplicate) && flag.RelatedBeneficiaryID != nil
	auditAfter := map[string]any{"decision": action, "remarks": remarks}

	switch {
	case isDuplicate && action == ActionNotDuplicate:
		if err := s.flags.Close(ctx, flag, schema.ReviewFlagDismissed, action, remarks, actor.UUID(), "NOT_DUPLICATE"); err != nil {
			return nil, err
		}

	case isDuplicate && action == ActionMerge:
		if keepID == nil || (*keepID != flag.BeneficiaryID && *keepID != *flag.RelatedBeneficiaryID) {
			return nil, fmt.Errorf("%w: choose which of the two records to keep", ErrInvalidDecision)
		}
		archiveID := flag.BeneficiaryID
		if *keepID == flag.BeneficiaryID {
			archiveID = *flag.RelatedBeneficiaryID
		}
		kept, err := s.records.GetByID(ctx, *keepID)
		if err != nil {
			return nil, err
		}
		reason := "Merged into " + str(kept.OSCAID)
		if remarks != "" {
			reason += ": " + remarks
		}
		archived := schema.BeneficiaryArchived
		if _, err := s.records.Apply(ctx, archiveID, actor.UUID(), beneficiary.Mutation{
			Status: &archived, ArchiveReason: &reason, Remarks: reason,
		}); err != nil {
			return nil, err
		}
		if err := s.flags.Close(ctx, flag, schema.ReviewFlagResolved, action, remarks, actor.UUID(), "MERGED"); err != nil {
			return nil, err
		}
		auditAfter["kept_beneficiary_id"] = keepID.String()
		auditAfter["archived_beneficiary_id"] = archiveID.String()

	case !isDuplicate && flag.PendingStatus != nil && action == ActionApprove:
		status := schema.BeneficiaryStatus(*flag.PendingStatus)
		reason := "Approved review: " + strings.TrimSpace(str(flag.Reason)+" "+remarks)
		if _, err := s.records.Apply(ctx, flag.BeneficiaryID, actor.UUID(), beneficiary.Mutation{
			Status: &status, Remarks: reason, ArchiveReason: &reason,
		}); err != nil {
			return nil, err
		}
		if err := s.flags.Close(ctx, flag, schema.ReviewFlagResolved, action, remarks, actor.UUID(), ""); err != nil {
			return nil, err
		}
		auditAfter["applied_status"] = status

	case !isDuplicate && action == ActionReject:
		if err := s.flags.Close(ctx, flag, schema.ReviewFlagDismissed, action, remarks, actor.UUID(), ""); err != nil {
			return nil, err
		}
		if flag.HoldPayout {
			release := false
			_, _ = s.records.Apply(ctx, flag.BeneficiaryID, actor.UUID(), beneficiary.Mutation{PayoutHold: &release})
		}

	default:
		return nil, ErrInvalidDecision
	}

	s.refreshListing(ctx, flag.BeneficiaryID, actor)
	if flag.RelatedBeneficiaryID != nil {
		s.refreshListing(ctx, *flag.RelatedBeneficiaryID, actor)
	}
	s.audit.MustRecord(ctx, audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "REVIEW_DECISION",
		EntityType: "review_flag", EntityID: flag.FlagID.String(),
		Before: map[string]any{"type": flag.FlagType, "status": flag.Status}, After: auditAfter,
	})
	return s.flags.Get(ctx, flagID)
}

// SetEvidence records document statuses (Review documents).
func (s *Service) SetEvidence(ctx context.Context, actor auth.AuthenticatedUser, flagID gocql.UUID,
	evidence map[string]string) (*Flag, error) {
	flag, err := s.flags.Get(ctx, flagID)
	if err != nil {
		return nil, err
	}
	if !flag.IsOpen() {
		return nil, ErrFlagClosed
	}
	for key, value := range evidence {
		if strings.TrimSpace(key) == "" || len(key) > 64 ||
			(value != EvidenceMissing && value != EvidenceSubmitted && value != EvidenceVerified) {
			return nil, fmt.Errorf("%w: evidence values must be MISSING, SUBMITTED or VERIFIED", ErrInvalidDecision)
		}
	}
	if err := s.flags.SetEvidence(ctx, flagID, evidence); err != nil {
		return nil, err
	}
	s.audit.MustRecord(ctx, audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "REVIEW_EVIDENCE_UPDATE",
		EntityType: "review_flag", EntityID: flagID.String(), Before: flag.Evidence, After: evidence,
	})
	return s.flags.Get(ctx, flagID)
}

// HoldPayout places or releases a payout hold on the flagged record.
func (s *Service) HoldPayout(ctx context.Context, actor auth.AuthenticatedUser, flagID gocql.UUID, hold bool) (*Flag, error) {
	flag, err := s.flags.Get(ctx, flagID)
	if err != nil {
		return nil, err
	}
	if !flag.IsOpen() {
		return nil, ErrFlagClosed
	}
	if _, err := s.records.Apply(ctx, flag.BeneficiaryID, actor.UUID(), beneficiary.Mutation{PayoutHold: &hold}); err != nil {
		return nil, err
	}
	if err := s.flags.SetHoldPayout(ctx, flagID, hold); err != nil {
		return nil, err
	}
	action := "PAYOUT_HOLD"
	if !hold {
		action = "PAYOUT_HOLD_RELEASED"
	}
	s.audit.MustRecord(ctx, audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: action,
		EntityType: "beneficiary", EntityID: flag.BeneficiaryID.String(),
		After: map[string]any{"flag_id": flagID.String(), "hold": hold, "at": time.Now().UTC()},
	})
	return s.flags.Get(ctx, flagID)
}
