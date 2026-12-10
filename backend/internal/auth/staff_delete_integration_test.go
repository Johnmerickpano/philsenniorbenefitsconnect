package auth

import (
	"context"
	"errors"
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

// TestDeleteStaffIntegration covers deleting a mistaken staff account: the
// work check, removal of the account and its reservations, and the audit
// snapshot that keeps naming it afterwards.
func TestDeleteStaffIntegration(t *testing.T) {
	if os.Getenv("PSBC_INTEGRATION_TEST") != "1" {
		t.Skip("set PSBC_INTEGRATION_TEST=1 to run ScyllaDB integration tests")
	}
	cfg, err := testutil.IntegrationConfig()
	if err != nil {
		t.Fatalf("load configuration: %v", err)
	}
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
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	suffix := strings.ToUpper(strings.ReplaceAll(gocql.TimeUUID().String(), "-", ""))[:10]
	staffID := "ITEST-" + suffix
	email := "itest-" + strings.ToLower(suffix) + "@example.test"
	newStaff := func() *schema.User {
		user, err := repository.CreateStaff(ctx, NewStaff{
			StaffID: staffID, Email: email, FullName: "Mistaken Account", Role: schema.RoleOSCAStaff,
			PasswordHash: "$2a$12$integrationtestintegrationtestintegrationtestintegra",
		})
		if err != nil {
			t.Fatalf("create staff: %v", err)
		}
		return user
	}

	user := newStaff()

	// Signing in and out is not work.
	auditLog.MustRecord(ctx, audit.Event{ActorID: user.UserID, ActorRole: string(user.UserRole),
		Action: audit.ActionLoginSuccess, EntityType: "user", EntityID: user.UserID.String()})
	auditLog.MustRecord(ctx, audit.Event{ActorID: user.UserID, ActorRole: string(user.UserRole),
		Action: audit.ActionLogout, EntityType: "user", EntityID: user.UserID.String()})
	worked, err := auditLog.HasRecordedWork(ctx, user.UserID)
	if err != nil || worked {
		t.Fatalf("HasRecordedWork after sign-in only = %v, %v; want false", worked, err)
	}

	if err := repository.DeleteStaff(ctx, user); err != nil {
		t.Fatalf("delete staff: %v", err)
	}
	if _, err := repository.GetUserByID(ctx, user.UserID); !errors.Is(err, ErrUserNotFound) {
		t.Fatalf("GetUserByID after delete: err = %v, want ErrUserNotFound", err)
	}
	if id, found, err := repository.resolveStaffLogin(ctx, staffID); err != nil || found {
		t.Fatalf("staff ID still resolves after delete: %v %v %v", id, found, err)
	}
	if _, found, err := repository.resolveStaffLogin(ctx, email); err != nil || found {
		t.Fatalf("email still resolves after delete: %v %v", found, err)
	}

	// The audit snapshot keeps the name for the audit log.
	auditLog.MustRecord(ctx, audit.Event{ActorID: gocql.TimeUUID(), ActorRole: string(schema.RoleOSCAAdmin),
		Action: "STAFF_DELETE", EntityType: "user", EntityID: user.UserID.String(),
		Before: DeletedStaffSnapshot{StaffID: staffID, FullName: user.FullName, Role: user.UserRole}})
	event, err := auditLog.LatestEntityEvent(ctx, "user", user.UserID.String(), "STAFF_DELETE")
	if err != nil || event == nil || event.Before == nil || !strings.Contains(*event.Before, "Mistaken Account") {
		t.Fatalf("LatestEntityEvent = %+v, %v; want the STAFF_DELETE snapshot", event, err)
	}

	// The staff ID and e-mail can be used again.
	again := newStaff()
	t.Cleanup(func() { _ = repository.DeleteStaff(context.Background(), again) })

	// Recorded work blocks deletion.
	auditLog.MustRecord(ctx, audit.Event{ActorID: again.UserID, ActorRole: string(again.UserRole),
		Action: "RECORD_UPDATE", EntityType: "beneficiary", EntityID: gocql.TimeUUID().String()})
	worked, err = auditLog.HasRecordedWork(ctx, again.UserID)
	if err != nil || !worked {
		t.Fatalf("HasRecordedWork after a record update = %v, %v; want true", worked, err)
	}
}
