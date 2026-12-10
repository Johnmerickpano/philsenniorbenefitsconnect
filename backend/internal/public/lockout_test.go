package public

import (
	"context"
	"crypto/sha256"
	"os"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
)

func TestLockoutDurationSteps(t *testing.T) {
	for n, want := range map[int]time.Duration{
		0: 0, 1: time.Minute, 2: 5 * time.Minute, 3: time.Hour, 4: time.Hour, 10: time.Hour,
	} {
		if got := LockoutDuration(n); got != want {
			t.Errorf("LockoutDuration(%d) = %v, want %v", n, got, want)
		}
	}
}

func TestWaitText(t *testing.T) {
	for wait, want := range map[time.Duration]string{
		10 * time.Second: "1 minute", time.Minute: "1 minute", 61 * time.Second: "2 minutes",
		5 * time.Minute: "5 minutes", 59 * time.Minute: "59 minutes", time.Hour: "1 hour",
	} {
		if got := waitText(wait); got != want {
			t.Errorf("waitText(%v) = %q, want %q", wait, got, want)
		}
	}
}

// TestLockoutIntegration walks one OSCA ID through the first two lockouts
// and checks that a correct lookup clears them.
func TestLockoutIntegration(t *testing.T) {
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
	key := sha256.Sum256([]byte("lockout-test"))
	h := &Handler{session: session, hashKey: key[:], maxPerHour: 3}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	id := "ITEST-" + gocql.TimeUUID().String()[:8]
	t.Cleanup(func() { h.clearAttempts(context.Background(), id) })

	wrong := func() time.Duration {
		t.Helper()
		lockouts, latest, wait, err := h.lockState(ctx, id, time.Now())
		if err != nil {
			t.Fatalf("lockState: %v", err)
		}
		if wait > 0 {
			t.Fatalf("attempt made while locked (%v left)", wait)
		}
		locked, err := h.recordWrongAttempt(ctx, id, lockouts, latest)
		if err != nil {
			t.Fatalf("recordWrongAttempt: %v", err)
		}
		return locked
	}

	// First lockout after 3 wrong attempts: 1 minute.
	for i := 1; i <= 2; i++ {
		if locked := wrong(); locked != 0 {
			t.Fatalf("wrong attempt %d locked the ID (%v)", i, locked)
		}
	}
	if locked := wrong(); locked != time.Minute {
		t.Fatalf("third wrong attempt: lockout %v, want 1m", locked)
	}
	if _, _, wait, _ := h.lockState(ctx, id, time.Now()); wait <= 0 || wait > time.Minute {
		t.Fatalf("wait during first lockout = %v, want (0, 1m]", wait)
	}

	// Once the minute has passed, the next 3 wrong attempts give 5 minutes.
	later := time.Now().Add(61 * time.Second)
	lockouts, latest, wait, err := h.lockState(ctx, id, later)
	if err != nil || wait != 0 || lockouts != 1 {
		t.Fatalf("after first lockout: lockouts=%d wait=%v err=%v", lockouts, wait, err)
	}
	var locked time.Duration
	for i := 0; i < 3; i++ {
		if locked, err = h.recordWrongAttempt(ctx, id, lockouts, latest); err != nil {
			t.Fatalf("recordWrongAttempt: %v", err)
		}
	}
	if locked != 5*time.Minute {
		t.Fatalf("second lockout = %v, want 5m", locked)
	}
	if n, _, _, _ := h.lockState(ctx, id, time.Now()); n != 2 {
		t.Fatalf("lockouts recorded = %d, want 2", n)
	}

	// A correct lookup clears everything.
	h.clearAttempts(ctx, id)
	if n, _, wait, _ := h.lockState(ctx, id, time.Now()); n != 0 || wait != 0 {
		t.Fatalf("after clear: lockouts=%d wait=%v, want 0, 0", n, wait)
	}
}
