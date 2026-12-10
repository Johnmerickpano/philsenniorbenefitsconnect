package proxy

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"strings"
	"time"
	"unicode"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
)

// OSCA / DSWD rules for authorized representatives.
const (
	// MaxPerBeneficiary is how many active (not revoked) authorized
	// representatives one senior may have. Seniors registered with more
	// before this rule keep them (shown as over the limit); no new one can be
	// added until staff revoke the extra ones.
	MaxPerBeneficiary = 1
	// MaxSeniorsPerRep is how many seniors one person may represent.
	MaxSeniorsPerRep = 2
	// DenialCooldown is how long after a denial the senior may send a new online request.
	DenialCooldown = 30 * 24 * time.Hour
)

// Request statuses (online review). They are separate from the registry's
// document statuses (VERIFIED / PENDING / INCOMPLETE).
const (
	RequestForReview  = "FOR_REVIEW"
	RequestVerified   = "VERIFIED"
	RequestIncomplete = "INCOMPLETE"
	RequestDenied     = "DENIED"
)

// RequestStatuses are the request-list partitions.
var RequestStatuses = []string{RequestForReview, RequestIncomplete, RequestVerified, RequestDenied}

// Sources of a representative.
const (
	SourceApp    = "APP"
	SourceWalkIn = "WALK_IN"
)

// SourceOf maps an empty (older) source to Walk-in.
func SourceOf(s string) string {
	if s == "" {
		return SourceWalkIn
	}
	return s
}

// Representative stages shown to the senior and on the request page, derived
// from the registry's document status.
const (
	StageAwaitingDocuments = "AWAITING_DOCUMENTS"
	StageCheckingDocuments = "DOCUMENTS_CHECKING"
	StageActive            = "ACTIVE"
	StageRevoked           = "REVOKED"
)

// StageOf turns the registry document status and authorization status into a stage.
func StageOf(verification, authStatus string) string {
	switch {
	case authStatus == string(schema.RepresentativeRevoked) || authStatus == "EXPIRED":
		return StageRevoked
	case verification == Verified:
		return StageActive
	case verification == Pending:
		return StageCheckingDocuments
	default:
		return StageAwaitingDocuments
	}
}

// Relationship degrees.
const (
	DegreeSecond  = "SECOND_DEGREE"
	DegreeFlagged = "FLAGGED"
)

// secondDegree are relatives within the 2nd degree of consanguinity or affinity.
var secondDegree = map[string]bool{
	"SPOUSE": true, "SON": true, "DAUGHTER": true, "GRANDCHILD": true, "SIBLING": true,
	"PARENT": true, "PARENT_IN_LAW": true, "CHILD_IN_LAW": true,
}

// relationships are the values accepted on new registrations and requests.
// IN_LAW (unspecified) is no longer offered; older rows keep it and are flagged.
var relationships = []string{"SPOUSE", "SON", "DAUGHTER", "GRANDCHILD", "SIBLING", "PARENT", "PARENT_IN_LAW",
	"CHILD_IN_LAW", "NIECE", "NEPHEW", "OTHER_RELATIVE", "CAREGIVER", "NEIGHBOR", "OTHER"}

// RelationshipDegree says whether a relationship is within the 2nd degree.
// Anything else is allowed but flagged: staff decide, and a barangay
// caretaker certificate is needed as proof.
func RelationshipDegree(relationship string) string {
	if secondDegree[strings.ToUpper(strings.TrimSpace(relationship))] {
		return DegreeSecond
	}
	return DegreeFlagged
}

// NameKey normalizes a person's name for matching: upper case, letters and
// digits only, single spaces ("Dela Cruz, Juan  Jr." -> "DELA CRUZ JUAN JR").
func NameKey(name string) string {
	var b strings.Builder
	space := false
	for _, r := range strings.ToUpper(name) {
		switch {
		case unicode.IsLetter(r) || unicode.IsDigit(r):
			if space && b.Len() > 0 {
				b.WriteByte(' ')
			}
			space = false
			b.WriteRune(r)
		default:
			space = true
		}
	}
	return b.String()
}

// normalizeIDNumber keeps only the letters and digits of an ID number, upper case.
func normalizeIDNumber(idNumber string) string {
	var kept []rune
	for _, r := range idNumber {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			kept = append(kept, unicode.ToUpper(r))
		}
	}
	return string(kept)
}

// IDKey is a keyed hash of the ID type and full ID number. It matches the same
// ID exactly but cannot be turned back into the number.
func IDKey(secret []byte, idType, idNumber string) string {
	number := normalizeIDNumber(idNumber)
	if len(secret) == 0 || number == "" {
		return ""
	}
	mac := hmac.New(sha256.New, secret)
	_, _ = mac.Write([]byte(strings.ToUpper(strings.TrimSpace(idType)) + "|" + number))
	return hex.EncodeToString(mac.Sum(nil))[:40]
}

// Identity is what tells two representatives apart.
type Identity struct {
	Name, IDType, Last4, IDKey string
}

// SameRepresentative reports whether two registrations are the same person.
// When both have the keyed ID hash, it decides. Older rows (no hash) match on
// the same normalized name and last four ID characters, and the same ID type
// when both are known.
func SameRepresentative(a, b Identity) bool {
	if a.IDKey != "" && b.IDKey != "" {
		return a.IDKey == b.IDKey
	}
	if a.Last4 == "" || !strings.EqualFold(a.Last4, b.Last4) {
		return false
	}
	if a.IDType != "" && b.IDType != "" && !strings.EqualFold(a.IDType, b.IDType) {
		return false
	}
	return NameKey(a.Name) != "" && NameKey(a.Name) == NameKey(b.Name)
}

// NormalizeMobile accepts a Philippine mobile number (09XXXXXXXXX,
// 9XXXXXXXXX, +639XXXXXXXXX or 639XXXXXXXXX, spaces and dashes allowed) and
// returns it as 09XXXXXXXXX, or "" when it is not one.
func NormalizeMobile(raw string) string {
	var digits []rune
	for _, r := range raw {
		switch {
		case r >= '0' && r <= '9':
			digits = append(digits, r)
		case r == ' ' || r == '-' || r == '(' || r == ')' || (r == '+' && len(digits) == 0):
		default:
			return ""
		}
	}
	d := string(digits)
	switch {
	case len(d) == 12 && strings.HasPrefix(d, "639"):
		d = "0" + d[2:]
	case len(d) == 10 && strings.HasPrefix(d, "9"):
		d = "0" + d
	}
	if len(d) != 11 || !strings.HasPrefix(d, "09") {
		return ""
	}
	return d
}

// MaskMobile shows only the last three digits of a mobile number.
func MaskMobile(mobile string) string {
	if len(mobile) < 3 {
		return ""
	}
	return "•••• ••• " + mobile[len(mobile)-3:]
}

// ReferenceNo formats a request reference number, e.g. PRX-2026-00123.
func ReferenceNo(year int, n int64) string {
	return fmt.Sprintf("PRX-%d-%05d", year, n)
}

// CanDecide reports whether staff may decide a request in this status.
func CanDecide(status string) bool { return status == RequestForReview }

// CanResubmit reports whether the senior may fix and resend a request.
func CanResubmit(status string) bool { return status == RequestIncomplete }

// Latest is the part of a senior's newest request the submission rule needs.
type Latest struct {
	Status    string
	DecidedAt *time.Time
}

// Reasons a senior cannot send a new online request ("" when they can).
const (
	BlockOpenRequest       = "OPEN_REQUEST"       // a request is being reviewed or waits for a fix
	BlockHasRepresentative = "HAS_REPRESENTATIVE" // the senior already has an active representative
	BlockRecentlyDenied    = "RECENTLY_DENIED"    // denied less than DenialCooldown ago
	BlockRecordStatus      = "RECORD_STATUS"      // deceased, archived or transferred record
)

// SubmitBlockReason decides whether a senior may send a new online request.
func SubmitBlockReason(recordStatus schema.BeneficiaryStatus, latest *Latest, activeReps int, now time.Time) string {
	if InactiveRecord(recordStatus) {
		return BlockRecordStatus
	}
	if latest != nil && (latest.Status == RequestForReview || latest.Status == RequestIncomplete) {
		return BlockOpenRequest
	}
	if activeReps >= MaxPerBeneficiary {
		return BlockHasRepresentative
	}
	if latest != nil && latest.Status == RequestDenied && latest.DecidedAt != nil &&
		now.Sub(*latest.DecidedAt) < DenialCooldown {
		return BlockRecentlyDenied
	}
	return ""
}

// InactiveRecord reports whether a record status rules out a representative.
func InactiveRecord(s schema.BeneficiaryStatus) bool {
	return s == schema.BeneficiaryDeceased || s == schema.BeneficiaryArchived || s == schema.BeneficiaryTransferred
}

// Check levels.
const (
	CheckOK    = "OK"
	CheckWarn  = "WARN"  // staff decide
	CheckBlock = "BLOCK" // Verified is not allowed
)

// Check is one automatic check shown in the review panel.
type Check struct {
	Code    string `json:"code"`
	Level   string `json:"level"`
	Message string `json:"message"`
}

// CheckInput is what the automatic checks look at.
type CheckInput struct {
	RecordStatus schema.BeneficiaryStatus
	// ActiveReps is how many active representatives the senior already has.
	ActiveReps   int
	Relationship string
	// OtherSeniors is how many other seniors the representative already covers.
	OtherSeniors int
	// Duplicates describes other open requests that look like this one.
	Duplicates []string
}

// EvaluateChecks runs the automatic checks for a request.
func EvaluateChecks(in CheckInput) []Check {
	var checks []Check
	if InactiveRecord(in.RecordStatus) {
		checks = append(checks, Check{"RECORD_ACTIVE", CheckBlock,
			fmt.Sprintf("The senior's record is %s. A representative cannot be approved.", strings.ToLower(string(in.RecordStatus)))})
	} else {
		checks = append(checks, Check{"RECORD_ACTIVE", CheckOK, "The senior's record is active."})
	}
	switch {
	case in.ActiveReps > MaxPerBeneficiary:
		checks = append(checks, Check{"ONE_REPRESENTATIVE", CheckBlock, fmt.Sprintf(
			"The senior already has %d active representatives (over the limit of %d). Revoke the extra ones first.",
			in.ActiveReps, MaxPerBeneficiary)})
	case in.ActiveReps >= MaxPerBeneficiary:
		checks = append(checks, Check{"ONE_REPRESENTATIVE", CheckBlock,
			"The senior already has an active representative. Revoke it before approving another."})
	default:
		checks = append(checks, Check{"ONE_REPRESENTATIVE", CheckOK, "The senior has no other active representative."})
	}
	if RelationshipDegree(in.Relationship) == DegreeSecond {
		checks = append(checks, Check{"RELATIONSHIP", CheckOK, "The relative is within the 2nd degree."})
	} else {
		checks = append(checks, Check{"RELATIONSHIP", CheckWarn,
			"Not a relative within the 2nd degree. Staff must decide, and a barangay caretaker certificate is required."})
	}
	if in.OtherSeniors >= MaxSeniorsPerRep {
		checks = append(checks, Check{"REP_COVERAGE", CheckBlock, fmt.Sprintf(
			"This representative already covers %d seniors (the maximum is %d).", in.OtherSeniors, MaxSeniorsPerRep)})
	} else {
		checks = append(checks, Check{"REP_COVERAGE", CheckOK, fmt.Sprintf(
			"This representative covers %d other senior(s) (the maximum is %d).", in.OtherSeniors, MaxSeniorsPerRep)})
	}
	if len(in.Duplicates) > 0 {
		checks = append(checks, Check{"DUPLICATE", CheckWarn, "Possible duplicate: " + strings.Join(in.Duplicates, "; ")})
	} else {
		checks = append(checks, Check{"DUPLICATE", CheckOK, "No similar open request found."})
	}
	return checks
}

// Blocked reports whether any check rules out Verified.
func Blocked(checks []Check) bool {
	for _, c := range checks {
		if c.Level == CheckBlock {
			return true
		}
	}
	return false
}
