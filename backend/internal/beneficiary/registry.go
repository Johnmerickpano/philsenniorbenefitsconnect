package beneficiary

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

// ListItem is one row of the dashboard's beneficiary table.
type ListItem struct {
	BeneficiaryID string     `json:"beneficiary_id"`
	OSCAID        *string    `json:"osca_id"`
	DisplayName   *string    `json:"display_name"`
	SortName      string     `json:"sort_name"`
	BarangayCode  *string    `json:"barangay_code"`
	BarangayName  *string    `json:"barangay_name"`
	BirthDate     *string    `json:"birth_date"`
	Age           *int       `json:"age"`
	RecordStatus  string     `json:"record_status"`
	ReviewFlag    *string    `json:"review_flag"`
	PayoutHold    bool       `json:"payout_hold"`
	LastClaimAt   *time.Time `json:"last_claim_at"`
	UpdatedAt     *time.Time `json:"updated_at"`
}

// ListFilter selects the listing table.
type ListFilter struct {
	Status       string // "" = all statuses
	BarangayCode string // "" = all barangays
}

func (f ListFilter) query() (string, []any) {
	const cols = `sort_name, beneficiary_id, osca_id, display_name, barangay_name, birth_date,
review_flag, payout_hold, last_claim_at, updated_at`
	switch {
	case f.Status == "" && f.BarangayCode == "":
		return `SELECT ` + cols + `, barangay_code, record_status FROM beneficiaries_city WHERE city_code = ?`,
			[]any{CityCode}
	case f.Status != "" && f.BarangayCode == "":
		return `SELECT ` + cols + `, barangay_code, record_status FROM beneficiaries_city_by_status WHERE record_status = ?`,
			[]any{f.Status}
	case f.Status == "":
		return `SELECT ` + cols + `, barangay_code, record_status FROM beneficiaries_by_barangay WHERE barangay_code = ?`,
			[]any{f.BarangayCode}
	default:
		return `SELECT ` + cols + `, barangay_code, record_status FROM beneficiaries_by_status WHERE record_status = ? AND barangay_code = ?`,
			[]any{f.Status, f.BarangayCode}
	}
}

func scanListItems(iter *gocql.Iter, now time.Time, limit int) []ListItem {
	items := make([]ListItem, 0, limit)
	for {
		var (
			item                ListItem
			id                  gocql.UUID
			birthDate           *time.Time
			hold                *bool
			barangayCode        *string
			recordStatus        string
			oscaID, displayName *string
			barangayName        *string
			reviewFlag          *string
			lastClaim, updated  *time.Time
		)
		if !iter.Scan(&item.SortName, &id, &oscaID, &displayName, &barangayName, &birthDate,
			&reviewFlag, &hold, &lastClaim, &updated, &barangayCode, &recordStatus) {
			break
		}
		item.BeneficiaryID = id.String()
		item.OSCAID, item.DisplayName, item.BarangayName = oscaID, displayName, barangayName
		item.BarangayCode, item.RecordStatus, item.ReviewFlag = barangayCode, recordStatus, reviewFlag
		item.LastClaimAt, item.UpdatedAt = lastClaim, updated
		item.PayoutHold = hold != nil && *hold
		if birthDate != nil {
			formatted := birthDate.Format("2006-01-02")
			age := AgeOn(*birthDate, now)
			item.BirthDate, item.Age = &formatted, &age
		}
		items = append(items, item)
		if limit > 0 && len(items) == limit {
			break
		}
	}
	return items
}

// ListPage returns page (1-based) of the filtered registry. ScyllaDB has no
// OFFSET, so earlier pages are skipped by walking paging states; this is
// cheap at OSCA scale (tens of thousands of rows).
func (r *Repository) ListPage(ctx context.Context, filter ListFilter, page, pageSize int) ([]ListItem, error) {
	if !r.initialized() {
		return nil, errors.New("beneficiary repository is not initialized")
	}
	if page < 1 || pageSize < 1 || pageSize > MaxBeneficiaryPageSize {
		return nil, ErrInvalidBeneficiary
	}
	if filter.Status != "" && !validStatus(schema.BeneficiaryStatus(filter.Status)) {
		return nil, ErrInvalidBeneficiary
	}
	stmt, args := filter.query()
	var state []byte
	now := time.Now()
	for current := 1; ; current++ {
		iter := r.session.Query(stmt, args...).WithContext(ctx).PageSize(pageSize).PageState(state).Iter()
		if current < page {
			// Skip this page (gocql requires a destination for every column).
			_ = scanListItems(iter, now, 0)
			state = iter.PageState()
			if err := iter.Close(); err != nil {
				return nil, fmt.Errorf("list beneficiaries: %w", err)
			}
			if len(state) == 0 {
				return []ListItem{}, nil
			}
			continue
		}
		items := scanListItems(iter, now, pageSize)
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("list beneficiaries: %w", err)
		}
		return items, nil
	}
}

// Each iterates every row of the filtered registry (used by exports and reports).
func (r *Repository) Each(ctx context.Context, filter ListFilter, fn func(ListItem) error) error {
	stmt, args := filter.query()
	iter := r.session.Query(stmt, args...).WithContext(ctx).PageSize(500).Iter()
	now := time.Now()
	for {
		batch := scanListItems(iter, now, 1)
		if len(batch) == 0 {
			break
		}
		if err := fn(batch[0]); err != nil {
			_ = iter.Close()
			return err
		}
	}
	if err := iter.Close(); err != nil {
		return fmt.Errorf("iterate beneficiaries: %w", err)
	}
	return nil
}

func (r *Repository) count(ctx context.Context, stmt string, args ...any) (int64, error) {
	var n int64
	if err := r.session.Query(stmt, args...).WithContext(ctx).Scan(&n); err != nil {
		return 0, fmt.Errorf("count beneficiaries: %w", err)
	}
	return n, nil
}

// StatusCounts returns the count per status plus "ALL" (city-wide or for one barangay).
func (r *Repository) StatusCounts(ctx context.Context, barangayCode string) (map[string]int64, error) {
	counts := map[string]int64{}
	var total int64
	for _, status := range schema.AllBeneficiaryStatuses {
		var (
			n   int64
			err error
		)
		if barangayCode == "" {
			n, err = r.count(ctx, `SELECT COUNT(*) FROM beneficiaries_city_by_status WHERE record_status = ?`, string(status))
		} else {
			n, err = r.count(ctx, `SELECT COUNT(*) FROM beneficiaries_by_status WHERE record_status = ? AND barangay_code = ?`,
				string(status), barangayCode)
		}
		if err != nil {
			return nil, err
		}
		counts[string(status)] = n
		total += n
	}
	counts["ALL"] = total
	return counts, nil
}

// CountAddedInQuarter counts records created in a quarter such as "2026-Q4".
func (r *Repository) CountAddedInQuarter(ctx context.Context, yearQuarter string) (int64, error) {
	return r.count(ctx, `SELECT COUNT(*) FROM beneficiaries_by_created_quarter WHERE year_quarter = ?`, yearQuarter)
}

// Mutation changes server-managed fields of a record.
type Mutation struct {
	Status        *schema.BeneficiaryStatus
	PayoutHold    *bool
	LastClaimAt   *time.Time
	ArchiveReason *string
	// ReviewFlag replaces the listing review flag when SetReviewFlag is true.
	SetReviewFlag bool
	ReviewFlag    *string
	Remarks       string // stored in status history
}

// Apply changes status / payout hold / last claim / review flag of a record
// with optimistic concurrency (retried on conflicts) and refreshes every
// projection. Status changes are appended to beneficiary_status_history.
func (r *Repository) Apply(ctx context.Context, id gocql.UUID, by gocql.UUID, m Mutation) (*schema.Beneficiary, error) {
	if !r.initialized() {
		return nil, errors.New("beneficiary repository is not initialized")
	}
	if m.Status != nil && !validStatus(*m.Status) {
		return nil, ErrInvalidBeneficiary
	}
	for attempt := 0; attempt < 3; attempt++ {
		current, err := r.GetByID(ctx, id)
		if err != nil {
			return nil, err
		}
		reviewFlag, err := r.readReviewFlag(ctx, current)
		if err != nil {
			return nil, err
		}
		if m.SetReviewFlag {
			reviewFlag = m.ReviewFlag
		}

		updated := *current
		now := time.Now().UTC()
		updated.UpdatedAt, updated.UpdatedBy = &now, &by
		updated.RowVersion = current.RowVersion + 1
		if m.Status != nil {
			updated.RecordStatus = *m.Status
			if *m.Status == schema.BeneficiaryArchived {
				updated.ArchivedAt, updated.ArchivedBy = &now, &by
				updated.ArchiveReason = normalizeOptionalString(m.ArchiveReason)
			}
		}
		if m.PayoutHold != nil {
			updated.PayoutHold = m.PayoutHold
		}
		if m.LastClaimAt != nil {
			updated.LastClaimAt = m.LastClaimAt
		}

		applied, err := r.session.Query(`UPDATE beneficiaries_by_id SET record_status = ?, payout_hold = ?,
 last_claim_at = ?, archived_at = ?, archived_by = ?, archive_reason = ?, updated_at = ?, updated_by = ?,
 row_version = ? WHERE beneficiary_id = ? IF row_version = ?`,
			string(updated.RecordStatus), updated.PayoutHold, updated.LastClaimAt, updated.ArchivedAt,
			updated.ArchivedBy, updated.ArchiveReason, updated.UpdatedAt, updated.UpdatedBy,
			updated.RowVersion, id, current.RowVersion,
		).WithContext(ctx).MapScanCAS(map[string]interface{}{})
		if err != nil {
			return nil, fmt.Errorf("update beneficiary: %w", err)
		}
		if !applied {
			continue
		}

		batch := r.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
		addProfileProjectionStatements(batch, current, &updated, reviewFlag)
		if m.Status != nil && *m.Status != current.RecordStatus {
			old := string(current.RecordStatus)
			var remarks *string
			if text := strings.TrimSpace(m.Remarks); text != "" {
				remarks = &text
			}
			batch.Query(`INSERT INTO beneficiary_status_history (beneficiary_id, changed_at, event_id,
 old_status, new_status, changed_by, remarks) VALUES (?, ?, ?, ?, ?, ?, ?)`,
				id, now, gocql.TimeUUID(), &old, string(updated.RecordStatus), by, remarks)
		}
		if err := r.session.ExecuteBatch(batch); err != nil {
			return nil, fmt.Errorf("beneficiary updated, but projection refresh failed: %w", err)
		}
		return &updated, nil
	}
	return nil, ErrVersionConflict
}

// ReviewFlagOf returns the review flag currently shown on the record's listing rows.
func (r *Repository) ReviewFlagOf(ctx context.Context, b *schema.Beneficiary) (*string, error) {
	return r.readReviewFlag(ctx, b)
}

// StatusHistoryEntry is one change in a record's status timeline.
type StatusHistoryEntry struct {
	ChangedAt time.Time `json:"changed_at"`
	OldStatus *string   `json:"old_status"`
	NewStatus string    `json:"new_status"`
	ChangedBy string    `json:"changed_by"`
	Remarks   *string   `json:"remarks"`
}

// StatusHistory returns the newest status changes of a record.
func (r *Repository) StatusHistory(ctx context.Context, id gocql.UUID, limit int) ([]StatusHistoryEntry, error) {
	iter := r.session.Query(`SELECT changed_at, old_status, new_status, changed_by, remarks
 FROM beneficiary_status_history WHERE beneficiary_id = ? LIMIT ?`, id, limit).WithContext(ctx).Iter()
	var (
		entries []StatusHistoryEntry
		entry   StatusHistoryEntry
		by      gocql.UUID
	)
	for iter.Scan(&entry.ChangedAt, &entry.OldStatus, &entry.NewStatus, &by, &entry.Remarks) {
		entry.ChangedBy = by.String()
		entries = append(entries, entry)
		entry = StatusHistoryEntry{}
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("status history: %w", err)
	}
	return entries, nil
}

// Candidate is a possible duplicate found through a lookup table.
type Candidate struct {
	BeneficiaryID gocql.UUID
	FirstName     *string
	MiddleName    *string
	LastName      *string
	BirthDate     *time.Time
	BarangayCode  *string
	OSCAID        *string
	RecordStatus  string
}

// CandidatesByBirthDate returns every record born on the given date.
func (r *Repository) CandidatesByBirthDate(ctx context.Context, birthDate time.Time) ([]Candidate, error) {
	iter := r.session.Query(`SELECT beneficiary_id, first_name, middle_name, last_name, barangay_code,
 osca_id, record_status FROM beneficiaries_by_birth_date WHERE birth_date = ? LIMIT 500`, birthDate).
		WithContext(ctx).Iter()
	var out []Candidate
	for {
		c := Candidate{BirthDate: &birthDate}
		if !iter.Scan(&c.BeneficiaryID, &c.FirstName, &c.MiddleName, &c.LastName, &c.BarangayCode,
			&c.OSCAID, &c.RecordStatus) {
			break
		}
		out = append(out, c)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("duplicate candidates by birth date: %w", err)
	}
	return out, nil
}

// CandidatesByNameKey returns records with the same normalized full name.
func (r *Repository) CandidatesByNameKey(ctx context.Context, nameKey string) ([]gocql.UUID, error) {
	iter := r.session.Query(`SELECT beneficiary_id FROM beneficiaries_by_name_key WHERE name_key = ? LIMIT 100`, nameKey).
		WithContext(ctx).Iter()
	var (
		ids []gocql.UUID
		id  gocql.UUID
	)
	for iter.Scan(&id) {
		ids = append(ids, id)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("duplicate candidates by name: %w", err)
	}
	return ids, nil
}

// Barangay is a reference barangay of the city.
type Barangay struct {
	Code      string `json:"code"`
	Name      string `json:"name"`
	SortOrder int    `json:"-"`
}

// Barangays returns the city's barangays in official order.
func (r *Repository) Barangays(ctx context.Context) ([]Barangay, error) {
	iter := r.session.Query(`SELECT barangay_code, barangay_name, sort_order FROM barangays_by_city WHERE city_code = ?`,
		CityCode).WithContext(ctx).Iter()
	var (
		out     []Barangay
		code    string
		name    string
		sortPtr *int
	)
	for iter.Scan(&code, &name, &sortPtr) {
		b := Barangay{Code: code, Name: name}
		if sortPtr != nil {
			b.SortOrder = *sortPtr
		}
		out = append(out, b)
		sortPtr = nil
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("list barangays: %w", err)
	}
	sortBarangays(out)
	return out, nil
}

func sortBarangays(list []Barangay) {
	for i := 1; i < len(list); i++ {
		for j := i; j > 0 && list[j].SortOrder < list[j-1].SortOrder; j-- {
			list[j], list[j-1] = list[j-1], list[j]
		}
	}
}
