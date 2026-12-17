package backup

import (
	"bytes"
	"context"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
	"github.com/xuri/excelize/v2"
)

// scratchKeyspace builds a throwaway keyspace from the migration files, so the
// restore under test cannot touch rows that other tests are using.
func scratchKeyspace(t *testing.T) *gocql.Session {
	t.Helper()
	if os.Getenv("PSBC_INTEGRATION_TEST") != "1" {
		t.Skip("set PSBC_INTEGRATION_TEST=1 to run ScyllaDB integration tests")
	}
	cfg, err := testutil.IntegrationConfig()
	if err != nil {
		t.Fatalf("load configuration: %v", err)
	}
	admin, err := database.NewScyllaSession(cfg)
	if err != nil {
		t.Fatalf("connect to ScyllaDB: %v", err)
	}
	t.Cleanup(admin.Close)

	keyspace := "psbc_backup_itest"
	run := func(stmt string) {
		q := admin.Query(stmt)
		q.SetConsistency(gocql.One)
		if err := q.Exec(); err != nil {
			t.Fatalf("%s: %v", strings.SplitN(stmt, "\n", 2)[0], err)
		}
	}
	run("DROP KEYSPACE IF EXISTS " + keyspace)
	run("CREATE KEYSPACE " + keyspace + " WITH replication = {'class': 'NetworkTopologyStrategy', " +
		"'replication_factor': 1} AND TABLETS = {'enabled': false}")
	files, _ := filepath.Glob("../../migrations/*.cql")
	sort.Strings(files)
	comment := regexp.MustCompile(`(?m)--.*$`)
	for _, file := range files {
		data, err := os.ReadFile(file)
		if err != nil {
			t.Fatal(err)
		}
		text := comment.ReplaceAllString(string(data), "")
		text = regexp.MustCompile(`\bpsbc\.`).ReplaceAllString(text, keyspace+".")
		for _, stmt := range strings.Split(text, ";") {
			if stmt = strings.TrimSpace(stmt); stmt != "" {
				run(stmt)
			}
		}
	}
	t.Cleanup(func() { _ = admin.Query("DROP KEYSPACE IF EXISTS " + keyspace).Exec() })

	cfg.ScyllaKeyspace = keyspace
	session, err := database.NewScyllaSession(cfg)
	if err != nil {
		t.Fatalf("connect to scratch keyspace: %v", err)
	}
	t.Cleanup(session.Close)
	return session
}

func asAdmin(r *http.Request) *http.Request {
	return r.WithContext(auth.WithAuthenticatedUser(r.Context(), auth.AuthenticatedUser{
		UserID: gocql.TimeUUID().String(), Role: schema.RoleOSCAAdmin, FullName: "Backup Tester", StaffID: "ITEST-9",
	}))
}

func restoreRequest(t *testing.T, h *Handler, file []byte, confirm string) *httptest.ResponseRecorder {
	t.Helper()
	var body bytes.Buffer
	form := multipart.NewWriter(&body)
	_ = form.WriteField("confirm", confirm)
	part, _ := form.CreateFormFile("file", "backup.xlsx")
	_, _ = part.Write(file)
	_ = form.Close()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/backup/restore", &body)
	req.Header.Set("Content-Type", form.FormDataContentType())
	rec := httptest.NewRecorder()
	h.Restore(rec, asAdmin(req))
	return rec
}

func count(t *testing.T, s *gocql.Session, query string, args ...any) int {
	t.Helper()
	var n int
	if err := s.Query(query, args...).Scan(&n); err != nil {
		t.Fatalf("%s: %v", query, err)
	}
	return n
}

func TestExportRestoreIntegration(t *testing.T) {
	s := scratchKeyspace(t)
	ctx := context.Background()
	logger, err := audit.NewLogger(s)
	if err != nil {
		t.Fatal(err)
	}
	keyspace := "psbc_backup_itest"
	h := NewHandler(s, keyspace, logger)

	// Synthetic data only: one beneficiary in two tables, one staff account
	// with a password hash, a sign-in token, and a value longer than an Excel cell.
	beneficiaryID, userID := gocql.TimeUUID(), gocql.TimeUUID()
	exec := func(q string, args ...any) {
		if err := s.Query(q, args...).Exec(); err != nil {
			t.Fatalf("%s: %v", q, err)
		}
	}
	exec(`INSERT INTO beneficiaries_by_id (beneficiary_id, osca_id, first_name, last_name, record_status, row_version,
 birth_date) VALUES (?, 'ITEST-0001', 'Test', 'Senior', 'ACTIVE', 3, '1950-03-09')`, beneficiaryID)
	exec(`INSERT INTO beneficiaries_by_osca_id (osca_id, beneficiary_id) VALUES ('ITEST-0001', ?)`, beneficiaryID)
	exec(`INSERT INTO users_by_id (user_id, username, full_name, password_hash, user_role, is_active, failed_login_count)
 VALUES (?, 'itest.user', 'Test User', 'SECRET-HASH-VALUE', 'OSCA_STAFF', true, 0)`, userID)
	exec(`INSERT INTO users_by_username (username, user_id) VALUES ('itest.user', ?)`, userID)
	exec(`INSERT INTO refresh_tokens_by_hash (token_hash, user_id) VALUES ('SECRET-TOKEN-VALUE', ?)`, userID)
	long := strings.Repeat("abcdefghij", 7000) // 70,000 characters
	exec(`INSERT INTO app_settings (setting_key, setting_value) VALUES ('itest_long', ?)`, long)
	exec(`INSERT INTO payout_schedules_by_id (schedule_id, applicable_barangay_codes, title) VALUES (?, {'B1','B2'}, 'Q1')`,
		gocql.TimeUUID())

	// --- Export ---
	rec := httptest.NewRecorder()
	h.Export(rec, asAdmin(httptest.NewRequest(http.MethodGet, "/api/v1/backup/export", nil)))
	if rec.Code != http.StatusOK {
		t.Fatalf("export: %d %s", rec.Code, rec.Body)
	}
	file := rec.Body.Bytes()
	book, err := excelize.OpenReader(bytes.NewReader(file))
	if err != nil {
		t.Fatalf("open export: %v", err)
	}
	for _, sheet := range book.GetSheetList() {
		if strings.HasPrefix(sheet, "refresh_tokens") || strings.HasPrefix(sheet, "activation_codes") {
			t.Fatalf("secret table %s was exported", sheet)
		}
		rows, _ := book.GetRows(sheet)
		for _, row := range rows {
			for _, cell := range row {
				if strings.Contains(cell, "SECRET-") || cell == "password_hash" {
					t.Fatalf("sheet %s contains a secret: %q", sheet, cell)
				}
			}
		}
	}
	_ = book.Close()
	last, err := h.LastBackup(ctx)
	if err != nil || last == nil || last.ByName != "Backup Tester" || last.Rows < 6 {
		t.Fatalf("last backup: %+v %v", last, err)
	}
	if e, err := logger.LatestEntityEvent(ctx, "backup", "database", ActionExport); err != nil || e == nil {
		t.Fatalf("export not in audit log: %v", err)
	}

	// --- Confirmation is required ---
	if rec := restoreRequest(t, h, file, "yes"); rec.Code != http.StatusBadRequest {
		t.Fatalf("restore without RESTORE: want 400, got %d", rec.Code)
	}
	if rec := restoreRequest(t, h, []byte("not a workbook"), RestoreConfirmation); rec.Code != http.StatusBadRequest {
		t.Fatalf("restore of junk: want 400, got %d", rec.Code)
	}

	// --- Nothing missing: nothing is added ---
	result := mustRestore(t, h, file)
	if result.Inserted != 0 || result.Existing == 0 {
		t.Fatalf("restore over full database: %+v", result)
	}

	// --- Lose data, restore it ---
	exec(`DELETE FROM beneficiaries_by_id WHERE beneficiary_id = ?`, beneficiaryID)
	exec(`DELETE FROM beneficiaries_by_osca_id WHERE osca_id = 'ITEST-0001'`)
	exec(`DELETE FROM users_by_id WHERE user_id = ?`, userID)
	exec(`DELETE FROM users_by_username WHERE username = 'itest.user'`)
	exec(`DELETE FROM app_settings WHERE setting_key = 'itest_long'`)
	result = mustRestore(t, h, file)
	if result.Inserted != 5 {
		t.Fatalf("want 5 rows restored, got %+v", result)
	}
	var (
		osca, hash *string
		version    int64
		birth      time.Time
		setting    string
	)
	if err := s.Query(`SELECT osca_id, row_version, birth_date FROM beneficiaries_by_id WHERE beneficiary_id = ?`,
		beneficiaryID).Scan(&osca, &version, &birth); err != nil || *osca != "ITEST-0001" || version != 3 ||
		birth.Format("2006-01-02") != "1950-03-09" {
		t.Fatalf("restored beneficiary: %v %v %v %v", osca, version, birth, err)
	}
	if err := s.Query(`SELECT password_hash FROM users_by_id WHERE user_id = ?`, userID).Scan(&hash); err != nil ||
		hash != nil {
		t.Fatalf("restored user must have no password: %v %v", hash, err)
	}
	if err := s.Query(`SELECT setting_value FROM app_settings WHERE setting_key = 'itest_long'`).Scan(&setting); err != nil ||
		setting != long {
		t.Fatalf("long value not restored whole (%d chars): %v", len(setting), err)
	}
	if n := count(t, s, `SELECT COUNT(*) FROM refresh_tokens_by_hash`); n != 1 {
		t.Fatalf("tokens must not be touched: %d", n)
	}

	// --- Running it again adds nothing (no duplicates) ---
	if result = mustRestore(t, h, file); result.Inserted != 0 {
		t.Fatalf("second restore inserted rows: %+v", result)
	}

	// --- The OSCA ID now belongs to someone else: the old record is skipped ---
	exec(`DELETE FROM beneficiaries_by_id WHERE beneficiary_id = ?`, beneficiaryID)
	exec(`DELETE FROM beneficiaries_by_osca_id WHERE osca_id = 'ITEST-0001'`)
	other := gocql.TimeUUID()
	exec(`INSERT INTO beneficiaries_by_osca_id (osca_id, beneficiary_id) VALUES ('ITEST-0001', ?)`, other)
	result = mustRestore(t, h, file)
	if result.Conflict < 2 || result.Inserted != 0 {
		t.Fatalf("conflicting record: %+v", result)
	}
	if n := count(t, s, `SELECT COUNT(*) FROM beneficiaries_by_id WHERE beneficiary_id = ?`, beneficiaryID); n != 0 {
		t.Fatal("record with a taken OSCA ID was restored")
	}
	var owner gocql.UUID
	_ = s.Query(`SELECT beneficiary_id FROM beneficiaries_by_osca_id WHERE osca_id = 'ITEST-0001'`).Scan(&owner)
	if owner != other {
		t.Fatal("existing OSCA ID owner was changed")
	}
	if e, err := logger.LatestEntityEvent(ctx, "backup", "database", ActionRestore); err != nil || e == nil {
		t.Fatalf("restore not in audit log: %v", err)
	}
}

func mustRestore(t *testing.T, h *Handler, file []byte) Result {
	t.Helper()
	rec := restoreRequest(t, h, file, RestoreConfirmation)
	if rec.Code != http.StatusOK {
		t.Fatalf("restore: %d %s", rec.Code, rec.Body)
	}
	var result Result
	if err := json.Unmarshal(rec.Body.Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	if result.Invalid != 0 {
		t.Fatalf("invalid rows: %+v", result.Problems)
	}
	return result
}
