// Command createadmin creates the FIRST OSCA administrator account after a
// fresh install or a data wipe. Credentials are read from the environment
// (.env), never from code:
//
//	PSBC_ADMIN_STAFF_ID   e.g. OSCA-0001
//	PSBC_ADMIN_FULL_NAME  e.g. the OSCA head's full name
//	PSBC_ADMIN_EMAIL      optional
//	PSBC_ADMIN_PASSWORD   at least 10 characters (change it after first login)
//
// It refuses to run when any active administrator already exists. Further
// staff accounts are created from the dashboard's Staff Access page.
package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"os"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

func main() {
	config.LoadDotEnv(".env", "../.env")

	staffID := strings.TrimSpace(os.Getenv("PSBC_ADMIN_STAFF_ID"))
	fullName := strings.TrimSpace(os.Getenv("PSBC_ADMIN_FULL_NAME"))
	email := strings.TrimSpace(os.Getenv("PSBC_ADMIN_EMAIL"))
	password := os.Getenv("PSBC_ADMIN_PASSWORD")

	if staffID == "" || fullName == "" || password == "" {
		log.Fatal("PSBC_ADMIN_STAFF_ID, PSBC_ADMIN_FULL_NAME and PSBC_ADMIN_PASSWORD must be set (see .env.example)")
	}
	if err := auth.ValidateNewPassword(password, &schema.User{Username: auth.NormalizeStaffID(staffID)}); err != nil {
		log.Fatalf("PSBC_ADMIN_PASSWORD: %v", err)
	}

	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("load configuration: %v", err)
	}
	session, err := database.NewScyllaSession(cfg)
	if err != nil {
		log.Fatalf("connect to ScyllaDB: %v", err)
	}
	defer session.Close()

	repository, err := auth.NewRepository(session)
	if err != nil {
		log.Fatalf("initialize repository: %v", err)
	}
	auditLog, err := audit.NewLogger(session)
	if err != nil {
		log.Fatalf("initialize audit log: %v", err)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	admins, err := repository.CountActiveAdmins(ctx)
	if err != nil {
		log.Fatalf("check existing OSCA Head accounts: %v", err)
	}
	if admins > 0 {
		log.Fatal("an active OSCA Head account already exists; create more accounts from Staff Access in the dashboard")
	}

	hash, err := auth.HashPassword(password)
	if err != nil {
		log.Fatalf("hash password: %v", err)
	}

	user, err := repository.CreateStaff(ctx, auth.NewStaff{
		StaffID: staffID, Email: email, FullName: fullName, Role: schema.RoleOSCAAdmin,
		PasswordHash: hash, MustChangePassword: true,
	})
	if err != nil {
		if errors.Is(err, auth.ErrStaffIDTaken) || errors.Is(err, auth.ErrEmailTaken) {
			log.Fatalf("%v; no account was changed", err)
		}
		log.Fatalf("create OSCA Head account: %v", err)
	}

	auditLog.MustRecord(ctx, audit.Event{
		ActorID: gocql.UUID{}, ActorRole: "SYSTEM", Action: "STAFF_CREATE", EntityType: "user",
		EntityID: user.UserID.String(),
		After:    map[string]any{"staff_id": *user.StaffID, "role": user.UserRole, "source": "createadmin"},
	})

	fmt.Printf("OSCA Head account created.\n  Staff ID: %s\n  Name:     %s\n", *user.StaffID, user.FullName)
	fmt.Println("Sign in at the dashboard; you will be asked to choose a new password.")
	fmt.Println("You can now remove PSBC_ADMIN_PASSWORD from .env.")
}
