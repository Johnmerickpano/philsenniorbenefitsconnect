// Package backup exports every table to one Excel workbook and restores such a
// workbook without creating duplicates (administrators only).
//
// What is left out of a backup:
//   - secrets: password hashes, refresh tokens, activation codes;
//   - short-lived working data: rate-limit events, idempotency keys, cached
//     dashboard figures, migration bookkeeping.
//
// Restored staff accounts have no password: an administrator resets it.
package backup

import (
	"context"
	"fmt"
	"sort"
	"strings"

	"github.com/gocql/gocql"
)

// FormatMarker and FormatVersion identify a backup workbook.
const (
	FormatMarker  = "PSBC_BACKUP"
	FormatVersion = "1"
)

// skippedTables are never exported or restored, with the reason.
var skippedTables = map[string]string{
	"refresh_tokens_by_hash":     "sign-in tokens (secret)",
	"refresh_tokens_by_user":     "sign-in tokens (secret)",
	"activation_codes_by_hash":   "activation codes (secret)",
	"rate_limit_events":          "short-lived sign-in limits",
	"idempotency_keys":           "short-lived request keys",
	"dashboard_metrics_cache":    "cached figures, recomputed",
	"schema_migrations":          "database version bookkeeping",
	"notification_reads_by_user": "notification read marks",
	"proxy_request_files":        "uploaded request documents (too large for a workbook; copy the database)",
	"proxy_file_chunks":          "uploaded request documents (too large for a workbook; copy the database)",
}

// excludedColumn reports whether a column is never exported or restored.
func excludedColumn(name string) bool {
	return strings.Contains(name, "password") || strings.HasSuffix(name, "token_hash") || name == "code_hash"
}

type column struct {
	name     string
	kind     string // partition_key | clustering | regular | static
	position int
	cqlType  string
}

type table struct {
	name    string
	columns []column // key columns first (in key order), then the rest by name
	byName  map[string]column
}

func (t *table) keyColumns() []string {
	var keys []string
	for _, c := range t.columns {
		if c.kind == "partition_key" || c.kind == "clustering" {
			keys = append(keys, c.name)
		}
	}
	return keys
}

// exportColumns are the columns written to the workbook.
func (t *table) exportColumns() []column {
	var out []column
	for _, c := range t.columns {
		if !excludedColumn(c.name) {
			out = append(out, c)
		}
	}
	return out
}

// loadTables reads the keyspace's tables and columns from system_schema.
func loadTables(ctx context.Context, session *gocql.Session, keyspace string) (map[string]*table, error) {
	iter := session.Query(`SELECT table_name, column_name, kind, position, type FROM system_schema.columns
 WHERE keyspace_name = ?`, keyspace).WithContext(ctx).Iter()
	tables := map[string]*table{}
	var (
		tableName, columnName, kind, cqlType string
		position                             int
	)
	for iter.Scan(&tableName, &columnName, &kind, &position, &cqlType) {
		t, ok := tables[tableName]
		if !ok {
			t = &table{name: tableName, byName: map[string]column{}}
			tables[tableName] = t
		}
		c := column{name: columnName, kind: kind, position: position, cqlType: strings.ReplaceAll(cqlType, " ", "")}
		t.columns = append(t.columns, c)
		t.byName[columnName] = c
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("read table list: %w", err)
	}
	rank := map[string]int{"partition_key": 0, "clustering": 1, "static": 2, "regular": 3}
	for _, t := range tables {
		sort.SliceStable(t.columns, func(i, j int) bool {
			a, b := t.columns[i], t.columns[j]
			if rank[a.kind] != rank[b.kind] {
				return rank[a.kind] < rank[b.kind]
			}
			if a.kind == "partition_key" || a.kind == "clustering" {
				return a.position < b.position
			}
			return a.name < b.name
		})
		if _, skip := skippedTables[t.name]; skip {
			continue // never exported, so its column types do not matter
		}
		for _, c := range t.columns {
			if !supportedType(c.cqlType) {
				return nil, fmt.Errorf("table %s column %s has type %s, which backups do not support yet",
					t.name, c.name, c.cqlType)
			}
		}
	}
	return tables, nil
}

// backupTables lists the tables that are exported, by name.
func backupTables(tables map[string]*table) []*table {
	var out []*table
	for name, t := range tables {
		if _, skip := skippedTables[name]; !skip {
			out = append(out, t)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].name < out[j].name })
	return out
}

// entity describes a record that ScyllaDB keeps in a main table plus copies
// ("projections") keyed by status, name, etc. If the record already exists,
// a restore leaves the record and all its copies alone, so an old copy can
// never show up next to the current one.
type entity struct {
	root        string
	key         []string
	projections []string
}

var entities = []entity{
	{root: "beneficiaries_by_id", key: []string{"beneficiary_id"}, projections: []string{
		"beneficiaries_by_osca_id", "beneficiary_search", "beneficiaries_by_barangay", "beneficiaries_by_status",
		"beneficiaries_by_birth_date", "beneficiaries_by_name_key", "beneficiaries_by_ncsc", "beneficiaries_city",
		"beneficiaries_city_by_status", "beneficiaries_by_created_quarter",
	}},
	{root: "users_by_id", key: []string{"user_id"}, projections: []string{
		"users_by_username", "users_by_staff_id", "users_by_email", "staff_by_role",
	}},
	{root: "payout_schedules_by_id", key: []string{"schedule_id"}, projections: []string{
		"schedules_by_quarter_status", "schedules_by_barangay",
	}},
	{root: "review_flags_by_id", key: []string{"flag_id"}, projections: []string{
		"review_flags_open", "review_flags_closed", "review_flags_by_beneficiary",
	}},
	{root: "concerns_by_id", key: []string{"concern_id"}, projections: []string{
		"concerns_open", "concerns_by_beneficiary",
	}},
	{root: "import_batches_by_id", key: []string{"batch_id"}, projections: []string{"import_batches_by_month"}},
	{root: "representatives_by_beneficiary", key: []string{"beneficiary_id", "rep_id"}, projections: []string{
		"proxy_registry",
	}},
	{root: "proxy_requests_by_id", key: []string{"request_id"}, projections: []string{
		"proxy_requests_by_status", "proxy_requests_by_beneficiary", "proxy_request_events",
	}},
}

// unique values that must not be taken over by a different record: when the
// backup's OSCA ID (or username, staff ID, email) now belongs to someone else,
// every row of the backup's record is skipped.
type uniqueValue struct {
	table    string
	valueCol string
	idCol    string
}

var uniqueValues = []uniqueValue{
	{table: "beneficiaries_by_osca_id", valueCol: "osca_id", idCol: "beneficiary_id"},
	{table: "users_by_username", valueCol: "username", idCol: "user_id"},
	{table: "users_by_staff_id", valueCol: "staff_id", idCol: "user_id"},
	{table: "users_by_email", valueCol: "email", idCol: "user_id"},
}
