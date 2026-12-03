package security

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
)

// TestReportsStoredInAuditLogIntegration runs report -> list -> review against
// the real audit tables (newest first, review marks matched by report ID).
func TestReportsStoredInAuditLogIntegration(t *testing.T) {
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
	logger, err := audit.NewLogger(session)
	if err != nil {
		t.Fatalf("audit logger: %v", err)
	}
	h := NewHandler(logger)

	marker := "itest " + gocql.TimeUUID().String()
	var ids []string
	for _, text := range []string{"first " + marker, "second " + marker} {
		rec := httptest.NewRecorder()
		h.Report(rec, asStaff(httptest.NewRequest(http.MethodPost, "/", strings.NewReader(
			`{"category":"OTHER","description":"`+text+`"}`)), "Integration Tester", "ITEST-1", schema.RoleOSCAStaff))
		if rec.Code != http.StatusCreated {
			t.Fatalf("report: %d %s", rec.Code, rec.Body.String())
		}
		var body map[string]string
		_ = json.Unmarshal(rec.Body.Bytes(), &body)
		ids = append(ids, body["report_id"])
	}

	req := httptest.NewRequest(http.MethodPost, "/", nil)
	req.SetPathValue("id", ids[0])
	rec := httptest.NewRecorder()
	h.Review(rec, asStaff(req, "Integration Admin", "ITEST-0", schema.RoleOSCAAdmin))
	if rec.Code != http.StatusNoContent {
		t.Fatalf("review: %d %s", rec.Code, rec.Body.String())
	}

	reports, err := h.load(context.Background())
	if err != nil {
		t.Fatalf("load: %v", err)
	}
	var mine []ReportView
	for _, r := range reports {
		if strings.HasSuffix(r.Description, marker) {
			mine = append(mine, r)
		}
	}
	if len(mine) != 2 || mine[0].ReportID != ids[1] || mine[1].ReportID != ids[0] {
		t.Fatalf("reports not newest first: %+v", mine)
	}
	if mine[0].Reviewed || !mine[1].Reviewed || mine[1].ReviewedBy != "Integration Admin" {
		t.Fatalf("review state wrong: %+v", mine)
	}
}
