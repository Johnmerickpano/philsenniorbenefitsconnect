package auth

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
)

// TestChangePasswordEndsOtherSessionsIntegration: after an administrator changes
// their password, sessions signed in with the old password stop working, while
// the browser that changed it gets a fresh, working session.
func TestChangePasswordEndsOtherSessionsIntegration(t *testing.T) {
	if os.Getenv("PSBC_INTEGRATION_TEST") != "1" {
		t.Skip("set PSBC_INTEGRATION_TEST=1 to run ScyllaDB integration tests")
	}
	cfg, err := testutil.IntegrationConfig()
	if err != nil {
		t.Fatalf("load configuration: %v", err)
	}
	cfg.JWTAccessSecret = strings.Repeat("a", 40)
	cfg.JWTRefreshSecret = strings.Repeat("b", 40)
	cfg.AccessTokenTTL, cfg.RefreshTokenTTL = 15*time.Minute, time.Hour
	cfg.MaxFailedLogins, cfg.LockDuration = 5, 15*time.Minute

	session, err := database.NewScyllaSession(cfg)
	if err != nil {
		t.Fatalf("connect to ScyllaDB: %v", err)
	}
	t.Cleanup(func() { session.Close() })
	repository, err := NewRepository(session)
	if err != nil {
		t.Fatalf("create repository: %v", err)
	}
	auditLog, err := audit.NewLogger(session)
	if err != nil {
		t.Fatalf("create audit logger: %v", err)
	}
	service, err := NewService(repository, cfg)
	if err != nil {
		t.Fatalf("create service: %v", err)
	}
	handler := NewSessionHandler(service, repository, auditLog, false)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	const oldPassword, newPassword = "Old-password-123", "New-password-456"
	hash, err := HashPassword(oldPassword)
	if err != nil {
		t.Fatalf("hash: %v", err)
	}
	suffix := strings.ToUpper(strings.ReplaceAll(gocql.TimeUUID().String(), "-", ""))[:10]
	user, err := repository.CreateStaff(ctx, NewStaff{
		StaffID: "ITEST-" + suffix, Email: "itest-" + strings.ToLower(suffix) + "@example.test",
		FullName: "Password Change Test", Role: schema.RoleOSCAAdmin, PasswordHash: hash,
	})
	if err != nil {
		t.Fatalf("create staff: %v", err)
	}
	t.Cleanup(func() { _ = repository.DeleteStaff(context.Background(), user) })

	// Two sessions with the old password: "another device" and "this browser".
	other, err := service.Login(ctx, "ITEST-"+suffix, oldPassword)
	if err != nil {
		t.Fatalf("login (other device): %v", err)
	}
	if _, err := service.Login(ctx, "ITEST-"+suffix, oldPassword); err != nil {
		t.Fatalf("login (this browser): %v", err)
	}

	body := strings.NewReader(`{"current_password":"` + oldPassword + `","new_password":"` + newPassword + `"}`)
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/change-password", body).WithContext(
		context.WithValue(ctx, authenticatedUserKey{}, AuthenticatedUser{UserID: user.UserID.String(), Role: user.UserRole}))
	rec := httptest.NewRecorder()
	handler.ChangePassword(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("change password: status %d, body %s", rec.Code, rec.Body.String())
	}
	var profile ProfileResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &profile); err != nil || profile.StaffID != "ITEST-"+suffix {
		t.Fatalf("change password response = %s (%v)", rec.Body.String(), err)
	}

	// The other device's session no longer works.
	if _, err := service.Refresh(ctx, other.RefreshToken); !errors.Is(err, ErrInvalidToken) {
		t.Fatalf("old session refresh: err = %v, want ErrInvalidToken", err)
	}

	// This browser received a fresh session that does work.
	var fresh string
	for _, c := range rec.Result().Cookies() {
		if c.Name == RefreshCookieName {
			fresh = c.Value
		}
	}
	if fresh == "" {
		t.Fatal("no new refresh cookie after the password change")
	}
	if _, err := service.Refresh(ctx, fresh); err != nil {
		t.Fatalf("new session refresh: %v", err)
	}

	// Old password rejected, new one accepted.
	if _, err := service.Login(ctx, "ITEST-"+suffix, oldPassword); !errors.Is(err, ErrInvalidCredentials) {
		t.Fatalf("login with old password: err = %v, want ErrInvalidCredentials", err)
	}
	if _, err := service.Login(ctx, "ITEST-"+suffix, newPassword); err != nil {
		t.Fatalf("login with new password: %v", err)
	}
}

// TestRecordsOfficerPasswordChangeIntegration: a Administrative Staff cannot change
// their own password, except the temporary one an administrator set.
func TestRecordsOfficerPasswordChangeIntegration(t *testing.T) {
	if os.Getenv("PSBC_INTEGRATION_TEST") != "1" {
		t.Skip("set PSBC_INTEGRATION_TEST=1 to run ScyllaDB integration tests")
	}
	cfg, err := testutil.IntegrationConfig()
	if err != nil {
		t.Fatalf("load configuration: %v", err)
	}
	cfg.JWTAccessSecret, cfg.JWTRefreshSecret = strings.Repeat("a", 40), strings.Repeat("b", 40)
	cfg.AccessTokenTTL, cfg.RefreshTokenTTL = 15*time.Minute, time.Hour
	cfg.MaxFailedLogins, cfg.LockDuration = 5, 15*time.Minute
	session, err := database.NewScyllaSession(cfg)
	if err != nil {
		t.Fatalf("connect to ScyllaDB: %v", err)
	}
	t.Cleanup(func() { session.Close() })
	repository, _ := NewRepository(session)
	auditLog, _ := audit.NewLogger(session)
	service, err := NewService(repository, cfg)
	if err != nil {
		t.Fatalf("create service: %v", err)
	}
	handler := NewSessionHandler(service, repository, auditLog, false)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	hash, _ := HashPassword("Officer-pass-123")
	suffix := strings.ToUpper(strings.ReplaceAll(gocql.TimeUUID().String(), "-", ""))[:10]
	officer, err := repository.CreateStaff(ctx, NewStaff{
		StaffID: "ITEST-" + suffix, Email: "itest-" + strings.ToLower(suffix) + "@example.test",
		FullName: "Officer Password Test", Role: schema.RoleOSCAStaff, PasswordHash: hash,
	})
	if err != nil {
		t.Fatalf("create staff: %v", err)
	}
	t.Cleanup(func() { _ = repository.DeleteStaff(context.Background(), officer) })

	change := func(current, next string) *httptest.ResponseRecorder {
		body := strings.NewReader(`{"current_password":"` + current + `","new_password":"` + next + `"}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/change-password", body).WithContext(
			context.WithValue(ctx, authenticatedUserKey{}, AuthenticatedUser{UserID: officer.UserID.String(), Role: officer.UserRole}))
		rec := httptest.NewRecorder()
		handler.ChangePassword(rec, req)
		return rec
	}

	// Blocked, and the password stays the same.
	if rec := change("Officer-pass-123", "Officer-new-456"); rec.Code != http.StatusForbidden ||
		!strings.Contains(rec.Body.String(), "Only the OSCA Head") {
		t.Fatalf("officer change: %d %s, want 403", rec.Code, rec.Body.String())
	}
	if _, err := service.Login(ctx, "ITEST-"+suffix, "Officer-pass-123"); err != nil {
		t.Fatalf("original password should still work: %v", err)
	}

	// After an administrator resets it, the officer sets their own password once.
	temp, _ := HashPassword("Temporary-pass-1")
	if err := repository.SetTemporaryPassword(ctx, officer.UserID, temp); err != nil {
		t.Fatalf("reset: %v", err)
	}
	if rec := change("Temporary-pass-1", "Officer-own-789"); rec.Code != http.StatusOK {
		t.Fatalf("change of temporary password: %d %s, want 200", rec.Code, rec.Body.String())
	}
	// ...and is blocked again afterwards.
	if rec := change("Officer-own-789", "Officer-again-000"); rec.Code != http.StatusForbidden {
		t.Fatalf("second change: %d, want 403", rec.Code)
	}
	if _, err := service.Login(ctx, "ITEST-"+suffix, "Officer-own-789"); err != nil {
		t.Fatalf("login with the officer's chosen password: %v", err)
	}
}
