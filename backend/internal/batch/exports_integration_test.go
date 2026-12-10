package batch

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/payout"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/registry"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/settings"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
	"github.com/xuri/excelize/v2"
)

// TestExportsIntegration generates the four official reports from the test
// database and checks the header, the columns and the signatories.
func TestExportsIntegration(t *testing.T) {
	if os.Getenv("PSBC_INTEGRATION_TEST") != "1" {
		t.Skip("set PSBC_INTEGRATION_TEST=1 to run ScyllaDB integration tests")
	}
	cfg, err := testutil.IntegrationConfig()
	if err != nil {
		t.Fatalf("load config: %v", err)
	}
	session, err := database.NewScyllaSession(cfg)
	if err != nil {
		t.Fatalf("connect to ScyllaDB: %v", err)
	}
	defer session.Close()
	records, err := beneficiary.NewRepository(session)
	if err != nil {
		t.Fatal(err)
	}
	auditLog, err := audit.NewLogger(session)
	if err != nil {
		t.Fatal(err)
	}
	store := settings.NewStore(session)
	reviewService := review.NewService(review.NewRepository(session), records, store, auditLog)
	h := NewHandler(session, records, registry.NewHandler(records, reviewService, store, auditLog), reviewService,
		payout.NewRepository(session), proxy.NewHandler(session, records, reviewService, auditLog, "integration-secret"),
		auditLog)
	actor := auth.AuthenticatedUser{UserID: gocql.TimeUUID().String(), Role: schema.RoleOSCAAdmin,
		FullName: "Export Officer", StaffID: "IT-0002"}
	quarter := beneficiary.YearQuarter(time.Now())

	cases := []struct {
		kind, file, title, firstCol, lastCol string
	}{
		{"masterlist", "Masterlist_", "MASTERLIST OF REGISTERED SENIOR CITIZENS", "SEQ. NO.", "REMARKS"},
		{"quarterly", "Quarterly_Report_" + quarter, "SOCIAL PENSION PAYROLL MASTERLIST", "NO.", "DATE PAID"},
		{"liquidation", "Liquidation_" + quarter, "CASH DISBURSEMENT & LIQUIDATION REPORT", "NO.",
			"REASON FOR UNCLAIMED / REMARKS"},
		{"proxy_registry", "Proxy_Registry_RESTRICTED_", "AUTHORIZED REPRESENTATIVES & BEDRIDDEN BENEFICIARIES REGISTRY",
			"REF. NO.", "VERIFIED BY (OSCA STAFF)"},
	}
	for _, c := range cases {
		t.Run(c.kind, func(t *testing.T) {
			ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
			defer cancel()
			req := httptest.NewRequest(http.MethodGet, "/api/v1/exports/"+c.kind+"?quarter="+quarter, nil)
			req.SetPathValue("type", c.kind)
			req = req.WithContext(auth.WithAuthenticatedUser(ctx, actor))
			rec := httptest.NewRecorder()
			h.Export(rec, req)
			if rec.Code != http.StatusOK {
				t.Fatalf("status %d: %s", rec.Code, rec.Body.String())
			}
			if cd := rec.Header().Get("Content-Disposition"); !strings.Contains(cd, c.file) {
				t.Fatalf("file name: %s", cd)
			}
			book, err := excelize.OpenReader(rec.Body)
			if err != nil {
				t.Fatalf("open workbook: %v", err)
			}
			defer book.Close()
			sheet := book.GetSheetName(0)
			rows, err := book.GetRows(sheet)
			if err != nil || len(rows) < 8 {
				t.Fatalf("rows: %v %d", err, len(rows))
			}
			if rows[0][0] != "REPUBLIC OF THE PHILIPPINES" ||
				rows[3][0] != "City of Oroquieta, Province of Misamis Occidental" {
				t.Fatalf("agency header: %q / %q", rows[0][0], rows[3][0])
			}
			if !strings.HasPrefix(rows[4][0], c.title) || !strings.Contains(rows[4][0], "Period Covered: ") {
				t.Fatalf("title row: %q", rows[4][0])
			}
			header := rows[6]
			if header[0] != c.firstCol || header[len(header)-1] != c.lastCol {
				t.Fatalf("columns: %v", header)
			}
			var all strings.Builder
			for _, row := range rows {
				all.WriteString(strings.Join(row, "|") + "\n")
			}
			text := all.String()
			for _, want := range []string{"Prepared by:", "Verified by:", "Noted / Approved by:", "CSWDO"} {
				if !strings.Contains(text, want) {
					t.Fatalf("missing %q", want)
				}
			}
			if c.kind == "liquidation" && !strings.Contains(text, "Total Unclaimed Cash for Return to DSWD FO-X (PHP)") {
				t.Fatal("liquidation summary box")
			}
			if c.kind == "quarterly" && !strings.Contains(text, "GRAND TOTAL") {
				t.Fatal("payroll grand total")
			}
		})
	}
}
