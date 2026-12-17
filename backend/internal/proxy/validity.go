package proxy

import (
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
)

// Quarterly validity of an authorization (DSWD Social Pension: proof of life
// is renewed every quarter).
const (
	// ValidityDays is how long an authorization stays valid after it is verified.
	ValidityDays = 90
	// ExpiringSoonDays is how many days before "valid until" the record is flagged.
	ExpiringSoonDays = 14

	ValidityCurrent      = "CURRENT"
	ValidityExpiringSoon = "EXPIRING_SOON"
	ValidityExpired      = "EXPIRED"
)

// Home-visit validation values.
const (
	VisitPending = "PENDING"
	VisitDone    = "VISITED"
	// MaxVisitNotes is the longest validation note accepted.
	MaxVisitNotes = 500
)

// manilaDate is the calendar date of t in Manila, as a UTC midnight (the form
// Cassandra date columns are written and read in).
func manilaDate(t time.Time) time.Time {
	local := t.In(audit.Manila)
	return time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, time.UTC)
}

// DefaultValidUntil is the end of the quarter-long authorization that starts
// when a representative is verified: the verified date + 90 days.
func DefaultValidUntil(verifiedAt time.Time) time.Time {
	return manilaDate(verifiedAt).AddDate(0, 0, ValidityDays)
}

// ValidityOf flags an authorization against its "valid until" date: Expired
// after that date, Expiring soon within 14 days of it, Current otherwise. It
// is empty when there is no end date (registered before quarterly validity).
// Valid until is the last valid day.
func ValidityOf(validUntil *time.Time, now time.Time) string {
	if validUntil == nil {
		return ""
	}
	today := manilaDate(now)
	until := time.Date(validUntil.Year(), validUntil.Month(), validUntil.Day(), 0, 0, 0, 0, time.UTC)
	switch {
	case today.After(until):
		return ValidityExpired
	case !until.After(today.AddDate(0, 0, ExpiringSoonDays)):
		return ValidityExpiringSoon
	default:
		return ValidityCurrent
	}
}

// NeedsHomeVisit says whether the home-visit validation log applies.
func NeedsHomeVisit(condition string, homeVisit bool) bool {
	return homeVisit || strings.EqualFold(condition, "BEDRIDDEN")
}
