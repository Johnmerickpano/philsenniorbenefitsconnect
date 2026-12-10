package beneficiary

import (
	"fmt"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

// CityCode is the partition key of the city-wide listing tables and matches
// barangays_by_city.city_code.
const CityCode = "oroquieta-city"

var manila = func() *time.Location {
	loc, err := time.LoadLocation("Asia/Manila")
	if err != nil {
		return time.FixedZone("PHT", 8*60*60)
	}
	return loc
}()

// YearQuarter returns e.g. "2026-Q4" for t in Philippine time.
func YearQuarter(t time.Time) string {
	local := t.In(manila)
	return fmt.Sprintf("%d-Q%d", local.Year(), (int(local.Month())-1)/3+1)
}

// AgeOn returns the age in completed years on the given day.
func AgeOn(birthDate time.Time, day time.Time) int {
	day = day.In(manila)
	age := day.Year() - birthDate.Year()
	if day.Month() < birthDate.Month() ||
		(day.Month() == birthDate.Month() && day.Day() < birthDate.Day()) {
		age--
	}
	return age
}

// NameKey is the normalized "last|first|middle" key used for duplicate checks.
func NameKey(b *schema.Beneficiary) string {
	return strings.Join([]string{
		normalizeSearchText(optionalStringValue(b.LastName)),
		normalizeSearchText(optionalStringValue(b.FirstName)),
		normalizeSearchText(optionalStringValue(b.MiddleName)),
	}, "|")
}

// addListingUpserts writes the current state of b into every listing table.
func addListingUpserts(batch *gocql.Batch, b *schema.Beneficiary, reviewFlag *string) {
	name := ListName(b)
	sortName := optionalStringValue(b.SortName)
	status := string(b.RecordStatus)

	if b.BarangayCode != nil {
		batch.Query(`INSERT INTO beneficiaries_by_barangay (
barangay_code, sort_name, beneficiary_id, osca_id, display_name, birth_date,
record_status, review_flag, updated_at, barangay_name, payout_hold, last_claim_at
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			*b.BarangayCode, sortName, b.BeneficiaryID, b.OSCAID, name, b.BirthDate,
			status, reviewFlag, b.UpdatedAt, b.BarangayName, b.PayoutHold, b.LastClaimAt)

		batch.Query(`INSERT INTO beneficiaries_by_status (
record_status, barangay_code, sort_name, beneficiary_id, osca_id, display_name,
birth_date, review_flag, updated_at, barangay_name, payout_hold, last_claim_at
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			status, *b.BarangayCode, sortName, b.BeneficiaryID, b.OSCAID, name,
			b.BirthDate, reviewFlag, b.UpdatedAt, b.BarangayName, b.PayoutHold, b.LastClaimAt)
	}

	batch.Query(`INSERT INTO beneficiaries_city (
city_code, sort_name, beneficiary_id, osca_id, display_name, barangay_code, barangay_name,
birth_date, record_status, review_flag, payout_hold, last_claim_at, updated_at
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		CityCode, sortName, b.BeneficiaryID, b.OSCAID, name, b.BarangayCode, b.BarangayName,
		b.BirthDate, status, reviewFlag, b.PayoutHold, b.LastClaimAt, b.UpdatedAt)

	batch.Query(`INSERT INTO beneficiaries_city_by_status (
record_status, sort_name, beneficiary_id, osca_id, display_name, barangay_code, barangay_name,
birth_date, review_flag, payout_hold, last_claim_at, updated_at
) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		status, sortName, b.BeneficiaryID, b.OSCAID, name, b.BarangayCode, b.BarangayName,
		b.BirthDate, reviewFlag, b.PayoutHold, b.LastClaimAt, b.UpdatedAt)
}

// addListingDeletes removes listing rows of old whose primary key differs in
// updated. Rows whose key is unchanged are left for the upsert (a delete and
// an insert of the same key in one batch would leave the row deleted).
func addListingDeletes(batch *gocql.Batch, old, updated *schema.Beneficiary) {
	oldSort, newSort := optionalStringValue(old.SortName), optionalStringValue(updated.SortName)
	oldStatus, newStatus := string(old.RecordStatus), string(updated.RecordStatus)
	oldBrgy, newBrgy := optionalStringValue(old.BarangayCode), optionalStringValue(updated.BarangayCode)
	id := old.BeneficiaryID

	if old.BarangayCode != nil {
		if updated.BarangayCode == nil || oldBrgy != newBrgy || oldSort != newSort {
			batch.Query(`DELETE FROM beneficiaries_by_barangay WHERE barangay_code = ? AND sort_name = ? AND beneficiary_id = ?`,
				oldBrgy, oldSort, id)
		}
		if updated.BarangayCode == nil || oldBrgy != newBrgy || oldSort != newSort || oldStatus != newStatus {
			batch.Query(`DELETE FROM beneficiaries_by_status WHERE record_status = ? AND barangay_code = ? AND sort_name = ? AND beneficiary_id = ?`,
				oldStatus, oldBrgy, oldSort, id)
		}
	}
	if oldSort != newSort {
		batch.Query(`DELETE FROM beneficiaries_city WHERE city_code = ? AND sort_name = ? AND beneficiary_id = ?`,
			CityCode, oldSort, id)
	}
	if oldSort != newSort || oldStatus != newStatus {
		batch.Query(`DELETE FROM beneficiaries_city_by_status WHERE record_status = ? AND sort_name = ? AND beneficiary_id = ?`,
			oldStatus, oldSort, id)
	}
}

// addDuplicateIndexStatements maintains the duplicate-candidate lookups.
// old is nil on create.
func addDuplicateIndexStatements(batch *gocql.Batch, old, updated *schema.Beneficiary) {
	newKey := NameKey(updated)
	if old != nil {
		if old.BirthDate != nil && (updated.BirthDate == nil || !old.BirthDate.Equal(*updated.BirthDate)) {
			batch.Query(`DELETE FROM beneficiaries_by_birth_date WHERE birth_date = ? AND beneficiary_id = ?`,
				*old.BirthDate, old.BeneficiaryID)
		}
		if oldKey := NameKey(old); oldKey != newKey {
			batch.Query(`DELETE FROM beneficiaries_by_name_key WHERE name_key = ? AND beneficiary_id = ?`,
				oldKey, old.BeneficiaryID)
		}
		if old.NCSCRegNo != nil && optionalStringValue(old.NCSCRegNo) != optionalStringValue(updated.NCSCRegNo) {
			batch.Query(`DELETE FROM beneficiaries_by_ncsc WHERE ncsc_reg_no = ? AND beneficiary_id = ?`,
				*old.NCSCRegNo, old.BeneficiaryID)
		}
	}

	if updated.BirthDate != nil {
		batch.Query(`INSERT INTO beneficiaries_by_birth_date (birth_date, beneficiary_id, barangay_code,
first_name, last_name, middle_name, ncsc_reg_no, osca_id, record_status) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
			*updated.BirthDate, updated.BeneficiaryID, updated.BarangayCode, updated.FirstName,
			updated.LastName, updated.MiddleName, updated.NCSCRegNo, updated.OSCAID, string(updated.RecordStatus))
	}
	if newKey != "||" {
		batch.Query(`INSERT INTO beneficiaries_by_name_key (name_key, beneficiary_id, barangay_code,
birth_date, osca_id, record_status) VALUES (?, ?, ?, ?, ?, ?)`,
			newKey, updated.BeneficiaryID, updated.BarangayCode, updated.BirthDate, updated.OSCAID,
			string(updated.RecordStatus))
	}
	if updated.NCSCRegNo != nil {
		batch.Query(`INSERT INTO beneficiaries_by_ncsc (ncsc_reg_no, beneficiary_id, osca_id, record_status)
VALUES (?, ?, ?, ?)`, *updated.NCSCRegNo, updated.BeneficiaryID, updated.OSCAID, string(updated.RecordStatus))
	}
}

// MinimumPensionAge is the age at which a senior citizen may receive the pension.
const MinimumPensionAge = 60

// IsPayoutEligible reports whether a record should appear on payout lists:
// an active / verified / bedridden-with-proxy record, 60 or older, with no
// payout hold. This is the system's workflow rule, not an official OSCA or
// DSWD eligibility determination.
func IsPayoutEligible(status string, birthDate *time.Time, payoutHold bool, now time.Time) bool {
	switch schema.BeneficiaryStatus(status) {
	case schema.BeneficiaryActive, schema.BeneficiaryVerified, schema.BeneficiaryBedriddenProxy:
	default:
		return false
	}
	return !payoutHold && birthDate != nil && AgeOn(*birthDate, now) >= MinimumPensionAge
}

// ListName formats a name for registry tables: "Dela Cruz, Rosario M. Jr."
func ListName(b *schema.Beneficiary) *string {
	last := strings.TrimSpace(optionalStringValue(b.LastName))
	first := strings.TrimSpace(optionalStringValue(b.FirstName))
	if last == "" && first == "" {
		return nil
	}
	name := last
	if first != "" {
		if name != "" {
			name += ", "
		}
		name += first
	}
	if middle := []rune(strings.TrimSpace(optionalStringValue(b.MiddleName))); len(middle) > 0 {
		name += " " + string(middle[0]) + "."
	}
	if suffix := strings.TrimSpace(optionalStringValue(b.Suffix)); suffix != "" {
		name += " " + suffix
	}
	return &name
}
