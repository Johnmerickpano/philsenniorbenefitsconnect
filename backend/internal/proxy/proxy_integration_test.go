package proxy

import (
	"context"
	"encoding/json"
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
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/settings"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
)

// TestRegisterDocumentsAndLimitIntegration registers representatives against the
// test keyspace: the extra documents are stored, missing ones keep the proxy
// Incomplete, and a fourth active representative is refused.
func TestRegisterDocumentsAndLimitIntegration(t *testing.T) {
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
	reviewService := review.NewService(review.NewRepository(session), records, settings.NewStore(session), auditLog)
	h := NewHandler(session, records, reviewService, auditLog)

	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	bid := gocql.TimeUUID()
	oscaID := "IT-PROXY-" + bid.String()
	first, last, barangay := "Proxy", "Integration", "IT-BRG-"+bid.String()
	b := &schema.Beneficiary{BeneficiaryID: bid, OSCAID: &oscaID, FirstName: &first, LastName: &last,
		BarangayCode: &barangay, RecordStatus: schema.BeneficiaryActive}
	if err := records.Create(ctx, b); err != nil {
		t.Fatalf("create beneficiary: %v", err)
	}
	defer func() {
		c, done := context.WithTimeout(context.Background(), 10*time.Second)
		defer done()
		for _, s := range VerificationStatuses {
			_ = session.Query(`DELETE FROM proxy_registry WHERE verification_status = ? AND sort_name = ? AND beneficiary_id = ?`,
				s, str(b.SortName), bid).WithContext(c).Exec()
		}
		_ = session.Query(`DELETE FROM representatives_by_beneficiary WHERE beneficiary_id = ?`, bid).WithContext(c).Exec()
		_ = session.Query(`DELETE FROM beneficiaries_by_id WHERE beneficiary_id = ?`, bid).WithContext(c).Exec()
		_ = session.Query(`DELETE FROM beneficiaries_by_osca_id WHERE osca_id = ?`, oscaID).WithContext(c).Exec()
	}()

	actor := auth.AuthenticatedUser{UserID: gocql.TimeUUID().String(), Role: schema.RoleOSCAStaff,
		FullName: "Integration Officer", StaffID: "IT-0001"}
	register := func(body map[string]any) *httptest.ResponseRecorder {
		body["beneficiary_id"] = bid.String()
		raw, _ := json.Marshal(body)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/proxies", strings.NewReader(string(raw)))
		req = req.WithContext(auth.WithAuthenticatedUser(ctx, actor))
		rec := httptest.NewRecorder()
		h.Register(rec, req)
		return rec
	}
	base := func(name string) map[string]any {
		return map[string]any{"rep_name": name, "relationship": "CAREGIVER", "id_type": "PhilSys National ID",
			"id_number": "1234-5678-9012", "beneficiary_condition": "SEVERELY_ILL", "home_visit": true,
			"doc_letter": DocVerified, "doc_id": DocVerified, "doc_med": DocNotRequired,
			"doc_osca_id": DocVerified, "doc_relationship": DocVerified, "doc_life": DocVerified,
			"proof_of_life_date": time.Now().UTC().Format("2006-01-02")}
	}

	// Free-text ID types are no longer accepted.
	bad := base("Wrong ID")
	bad["id_type"] = "Library card"
	if rec := register(bad); rec.Code != http.StatusUnprocessableEntity || !strings.Contains(rec.Body.String(), "id_type") {
		t.Fatalf("unknown ID type: %d %s", rec.Code, rec.Body.String())
	}

	// All six documents done: Verified, and the extra documents are stored.
	rec := register(base("Ana Verified"))
	if rec.Code != http.StatusCreated || !strings.Contains(rec.Body.String(), `"verification_status":"VERIFIED"`) {
		t.Fatalf("verified registration: %d %s", rec.Code, rec.Body.String())
	}
	var created struct {
		RepID string `json:"rep_id"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &created)
	rid, _ := gocql.ParseUUID(created.RepID)
	d, _, err := h.loadDetails(ctx, bid, rid)
	if err != nil {
		t.Fatalf("load details: %v", err)
	}
	if d.DocOSCAID != DocVerified || d.DocRelationship != DocVerified || d.DocLife != DocVerified ||
		d.ProofOfLifeDate == nil || str(d.BeneficiaryCondition) != "SEVERELY_ILL" {
		t.Fatalf("extra documents not stored: %+v", d)
	}

	// Proof of life missing: saved, but Incomplete (cannot claim).
	missing := base("Ben Incomplete")
	missing["doc_life"] = DocMissing
	if rec := register(missing); rec.Code != http.StatusCreated ||
		!strings.Contains(rec.Body.String(), `"verification_status":"INCOMPLETE"`) {
		t.Fatalf("incomplete registration: %d %s", rec.Code, rec.Body.String())
	}

	// Third is allowed, the fourth active representative is refused.
	if rec := register(base("Cora Third")); rec.Code != http.StatusCreated {
		t.Fatalf("third representative: %d %s", rec.Code, rec.Body.String())
	}
	if n, err := h.ActiveCount(ctx, bid); err != nil || n != MaxPerBeneficiary {
		t.Fatalf("ActiveCount = %d, %v; want %d", n, err, MaxPerBeneficiary)
	}
	if rec := register(base("Dan Fourth")); rec.Code != http.StatusConflict {
		t.Fatalf("fourth representative should be refused: %d %s", rec.Code, rec.Body.String())
	}

	// Capacity endpoint reports the same numbers.
	capRec := httptest.NewRecorder()
	h.Capacity(capRec, httptest.NewRequest(http.MethodGet, "/api/v1/proxies/capacity?beneficiary_id="+bid.String(), nil))
	if capRec.Code != http.StatusOK || !strings.Contains(capRec.Body.String(), `"active":3`) ||
		!strings.Contains(capRec.Body.String(), `"max":3`) {
		t.Fatalf("capacity: %d %s", capRec.Code, capRec.Body.String())
	}
}
