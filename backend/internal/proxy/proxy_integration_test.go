package proxy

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
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/settings"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/testutil"
	"github.com/gocql/gocql"
)

type integration struct {
	t        *testing.T
	ctx      context.Context
	session  *gocql.Session
	records  *beneficiary.Repository
	h        *Handler
	actor    auth.AuthenticatedUser
	seniors  []*schema.Beneficiary
	requests []gocql.UUID
}

func setupIntegration(t *testing.T) *integration {
	t.Helper()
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
	records, err := beneficiary.NewRepository(session)
	if err != nil {
		t.Fatal(err)
	}
	auditLog, err := audit.NewLogger(session)
	if err != nil {
		t.Fatal(err)
	}
	reviewService := review.NewService(review.NewRepository(session), records, settings.NewStore(session), auditLog)
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	it := &integration{t: t, ctx: ctx, session: session, records: records,
		h: NewHandler(session, records, reviewService, auditLog, "integration-secret"),
		actor: auth.AuthenticatedUser{UserID: gocql.TimeUUID().String(), Role: schema.RoleOSCAStaff,
			FullName: "Integration Officer", StaffID: "IT-0001"}}
	t.Cleanup(func() {
		it.cleanup()
		cancel()
		session.Close()
	})
	return it
}

func (it *integration) senior(label string) *schema.Beneficiary {
	bid := gocql.TimeUUID()
	oscaID := "IT-PROXY-" + bid.String()
	first, last, barangay := label, "Integration", "IT-BRG-"+bid.String()
	b := &schema.Beneficiary{BeneficiaryID: bid, OSCAID: &oscaID, FirstName: &first, LastName: &last,
		BarangayCode: &barangay, RecordStatus: schema.BeneficiaryActive}
	if err := it.records.Create(it.ctx, b); err != nil {
		it.t.Fatalf("create beneficiary: %v", err)
	}
	it.seniors = append(it.seniors, b)
	return b
}

func (it *integration) cleanup() {
	c, done := context.WithTimeout(context.Background(), 20*time.Second)
	defer done()
	for _, id := range it.requests {
		if r, err := it.h.loadRequest(c, id); err == nil {
			_ = it.session.Query(`DELETE FROM proxy_requests_by_status WHERE status = ? AND updated_at = ? AND request_id = ?`,
				r.Status, r.UpdatedAt, id).WithContext(c).Exec()
		}
		_ = it.session.Query(`DELETE FROM proxy_request_events WHERE request_id = ?`, id).WithContext(c).Exec()
		if files, err := it.h.requestFiles(c, id); err == nil {
			for _, f := range files {
				fid, _ := gocql.ParseUUID(f.FileID)
				_ = it.session.Query(`DELETE FROM proxy_file_chunks WHERE file_id = ?`, fid).WithContext(c).Exec()
			}
		}
		_ = it.session.Query(`DELETE FROM proxy_request_files WHERE request_id = ?`, id).WithContext(c).Exec()
		_ = it.session.Query(`DELETE FROM proxy_requests_by_id WHERE request_id = ?`, id).WithContext(c).Exec()
	}
	for _, b := range it.seniors {
		for _, s := range VerificationStatuses {
			_ = it.session.Query(`DELETE FROM proxy_registry WHERE verification_status = ? AND sort_name = ? AND beneficiary_id = ?`,
				s, str(b.SortName), b.BeneficiaryID).WithContext(c).Exec()
		}
		_ = it.session.Query(`DELETE FROM proxy_requests_by_beneficiary WHERE beneficiary_id = ?`, b.BeneficiaryID).WithContext(c).Exec()
		_ = it.session.Query(`DELETE FROM representatives_by_beneficiary WHERE beneficiary_id = ?`, b.BeneficiaryID).WithContext(c).Exec()
		_ = it.session.Query(`DELETE FROM beneficiaries_by_id WHERE beneficiary_id = ?`, b.BeneficiaryID).WithContext(c).Exec()
		_ = it.session.Query(`DELETE FROM beneficiaries_by_osca_id WHERE osca_id = ?`, str(b.OSCAID)).WithContext(c).Exec()
	}
}

func (it *integration) do(handler http.HandlerFunc, method, path string, body any, pathValues map[string]string) *httptest.ResponseRecorder {
	raw, _ := json.Marshal(body)
	req := httptest.NewRequest(method, path, strings.NewReader(string(raw)))
	for k, v := range pathValues {
		req.SetPathValue(k, v)
	}
	req = req.WithContext(auth.WithAuthenticatedUser(it.ctx, it.actor))
	rec := httptest.NewRecorder()
	handler(rec, req)
	return rec
}

func (it *integration) register(b *schema.Beneficiary, body map[string]any) *httptest.ResponseRecorder {
	body["beneficiary_id"] = b.BeneficiaryID.String()
	rec := it.do(it.h.Register, http.MethodPost, "/api/v1/proxies", body, nil)
	var created struct {
		RequestID string `json:"request_id"`
	}
	if json.Unmarshal(rec.Body.Bytes(), &created) == nil {
		if id, err := gocql.ParseUUID(created.RequestID); err == nil {
			it.requests = append(it.requests, id)
		}
	}
	return rec
}

func walkIn(name, idNumber string) map[string]any {
	return map[string]any{"rep_name": name, "relationship": "CAREGIVER", "id_type": "PhilSys National ID",
		"id_number": idNumber, "beneficiary_condition": "SEVERELY_ILL", "home_visit": true,
		"doc_letter": DocVerified, "doc_id": DocVerified, "doc_med": DocNotRequired,
		"doc_osca_id": DocVerified, "doc_relationship": DocVerified, "doc_life": DocVerified,
		"doc_photo": DocVerified, "doc_body_photo": DocVerified, "proof_of_life_date": time.Now().UTC().Format("2006-01-02")}
}

// TestRegisterDocumentsAndLimitIntegration: documents are stored, one
// representative per senior, and one representative covers at most 2 seniors.
func TestRegisterDocumentsAndLimitIntegration(t *testing.T) {
	it := setupIntegration(t)
	first := it.senior("Proxy")

	// Free-text ID types are not accepted.
	bad := walkIn("Wrong ID", "1234-5678-9012")
	bad["id_type"] = "Library card"
	if rec := it.register(first, bad); rec.Code != http.StatusUnprocessableEntity || !strings.Contains(rec.Body.String(), "id_type") {
		t.Fatalf("unknown ID type: %d %s", rec.Code, rec.Body.String())
	}

	// All documents done: Verified, walk-in, flagged relationship, with a reference number.
	rec := it.register(first, walkIn("Ana Verified", "1234-5678-9012"))
	body := rec.Body.String()
	if rec.Code != http.StatusCreated || !strings.Contains(body, `"verification_status":"VERIFIED"`) ||
		!strings.Contains(body, `"reference_no":"PRX-`) || !strings.Contains(body, `"relationship_degree":"FLAGGED"`) {
		t.Fatalf("verified registration: %d %s", rec.Code, body)
	}
	var created struct {
		RepID string `json:"rep_id"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &created)
	rid, _ := gocql.ParseUUID(created.RepID)
	d, _, err := it.h.loadDetails(it.ctx, first.BeneficiaryID, rid)
	if err != nil {
		t.Fatalf("load details: %v", err)
	}
	if d.DocOSCAID != DocVerified || d.DocPhoto != DocVerified || d.ProofOfLifeDate == nil ||
		d.Source != SourceWalkIn || d.Stage != StageActive || d.RequestID == nil {
		t.Fatalf("details not stored: %+v", d)
	}

	// A second representative for the same senior is refused.
	if rec := it.register(first, walkIn("Ben Second", "9999-0000-1111")); rec.Code != http.StatusConflict {
		t.Fatalf("second representative should be refused: %d %s", rec.Code, rec.Body.String())
	}
	capRec := httptest.NewRecorder()
	it.h.Capacity(capRec, httptest.NewRequest(http.MethodGet,
		"/api/v1/proxies/capacity?beneficiary_id="+first.BeneficiaryID.String(), nil).WithContext(it.ctx))
	if capRec.Code != http.StatusOK || !strings.Contains(capRec.Body.String(), `"active":1`) ||
		!strings.Contains(capRec.Body.String(), `"max":1`) {
		t.Fatalf("capacity: %d %s", capRec.Code, capRec.Body.String())
	}

	// The same person may represent a second senior, but not a third.
	if rec := it.register(it.senior("Second"), walkIn("Ana Verified", "1234 5678 9012")); rec.Code != http.StatusCreated {
		t.Fatalf("second senior: %d %s", rec.Code, rec.Body.String())
	}
	if rec := it.register(it.senior("Third"), walkIn("Ana Verified", "123456789012")); rec.Code != http.StatusConflict ||
		!strings.Contains(rec.Body.String(), "covers 2 seniors") {
		t.Fatalf("third senior should be refused: %d %s", rec.Code, rec.Body.String())
	}
}

// TestOnlineRequestFlowIntegration: submit, mark incomplete, resend, verify;
// a walk-in is refused while the online request is open.
func TestOnlineRequestFlowIntegration(t *testing.T) {
	it := setupIntegration(t)
	b := it.senior("Online")
	input := RequestInput{Condition: "BEDRIDDEN", HomeVisit: true, RepName: "Carla Online", Relationship: "DAUGHTER",
		RepMobile: "0917 123 4567", IDType: "UMID", IDNumber: "0111-2345678-9", Confirmed: true}

	view, _, err := it.h.SeniorView(it.ctx, b)
	if err != nil || !view.CanSubmit || view.RequestStatus != "" || view.Stage != "" {
		t.Fatalf("empty card: %+v %v", view, err)
	}
	r, err := it.h.SubmitFromApp(it.ctx, b, input, "127.0.0.1")
	if err != nil {
		t.Fatalf("submit: %v", err)
	}
	id, _ := gocql.ParseUUID(r.RequestID)
	it.requests = append(it.requests, id)
	if r.Status != RequestForReview || !strings.HasPrefix(r.ReferenceNo, "PRX-") || r.IDLast4 != "6789" {
		t.Fatalf("submitted: %+v", r)
	}
	var rule *RuleError
	if _, err := it.h.SubmitFromApp(it.ctx, b, input, "127.0.0.1"); !errors.As(err, &rule) || rule.Reason != BlockOpenRequest {
		t.Fatalf("second submit should be refused: %v", err)
	}
	if rec := it.register(b, walkIn("Walk In", "5555-6666-7777")); rec.Code != http.StatusConflict ||
		!strings.Contains(rec.Body.String(), r.ReferenceNo) {
		t.Fatalf("walk-in during an open request: %d %s", rec.Code, rec.Body.String())
	}

	decide := func(decision, note string) *httptest.ResponseRecorder {
		return it.do(it.h.Decide, http.MethodPost, "/api/v1/proxy-requests/"+r.RequestID+"/decision",
			map[string]string{"decision": decision, "note": note}, map[string]string{"id": r.RequestID})
	}
	if rec := decide(RequestIncomplete, ""); rec.Code != http.StatusUnprocessableEntity {
		t.Fatalf("incomplete without a note: %d %s", rec.Code, rec.Body.String())
	}
	if rec := decide(RequestIncomplete, "The ID number is unreadable."); rec.Code != http.StatusOK {
		t.Fatalf("mark incomplete: %d %s", rec.Code, rec.Body.String())
	}
	view, _, _ = it.h.SeniorView(it.ctx, b)
	if view.RequestStatus != RequestIncomplete || view.StaffNote != "The ID number is unreadable." {
		t.Fatalf("card after incomplete: %+v", view)
	}
	if rec := decide(RequestVerified, ""); rec.Code != http.StatusConflict {
		t.Fatalf("an incomplete request cannot be decided: %d %s", rec.Code, rec.Body.String())
	}

	if _, err := it.h.ResubmitFromApp(it.ctx, b, input, "127.0.0.1"); err != nil {
		t.Fatalf("resubmit: %v", err)
	}
	if rec := decide(RequestVerified, ""); rec.Code != http.StatusConflict || !strings.Contains(rec.Body.String(), "DOCUMENTS") {
		t.Fatalf("verify without documents must be refused: %d %s", rec.Code, rec.Body.String())
	}
	it.uploadAndAccept(b, r.RequestID)
	verifiedRec := decide(RequestVerified, "")
	if verifiedRec.Code != http.StatusOK {
		t.Fatalf("verify: %d %s", verifiedRec.Code, verifiedRec.Body.String())
	}
	defer it.checkHardcopyStage(b, r.ReferenceNo, verifiedRec.Body.Bytes())
	view, request, err := it.h.SeniorStatus(it.ctx, b)
	if err != nil || view.Stage != StageAwaitingDocuments || view.Source != SourceApp || request == nil ||
		request.Status != RequestVerified {
		t.Fatalf("card after verify: %+v %+v %v", view, request, err)
	}
	var kinds []string
	for _, e := range request.Timeline {
		kinds = append(kinds, e.EventType)
		if e.ActorName != "" {
			t.Fatalf("staff names must not reach the app: %+v", e)
		}
	}
	if got := strings.Join(kinds, ","); got != "SUBMITTED,MARKED_INCOMPLETE,RESUBMITTED,VERIFIED" {
		t.Fatalf("timeline = %s", got)
	}
	if n, _ := it.h.ActiveCount(it.ctx, b.BeneficiaryID); n != 1 {
		t.Fatalf("verified request should register the representative, active = %d", n)
	}
}

// checkHardcopyStage: a representative verified online waits for the paper
// originals (digital copies marked), becomes Active with a quarter-long
// validity once staff verify them, records a home visit, and only then has a
// claim stub to print.
func (it *integration) checkHardcopyStage(b *schema.Beneficiary, reference string, decision []byte) {
	t := it.t
	var body struct {
		Request struct {
			RepID string `json:"rep_id"`
		} `json:"request"`
	}
	_ = json.Unmarshal(decision, &body)
	rid, err := gocql.ParseUUID(body.Request.RepID)
	if err != nil {
		t.Fatalf("decision has no representative: %s", decision)
	}
	paths := map[string]string{"beneficiary": b.BeneficiaryID.String(), "rep": rid.String()}
	url := "/api/v1/proxies/" + b.BeneficiaryID.String() + "/" + rid.String()

	d, _, err := it.h.loadDetails(it.ctx, b.BeneficiaryID, rid)
	if err != nil {
		t.Fatalf("load details: %v", err)
	}
	if d.Stage != StageAwaitingDocuments || d.DocLetter != DocMissing || d.ValidUntil != nil || d.Validity != "" ||
		d.ReferenceNo != reference || len(d.OnlineAccepted) != 7 {
		t.Fatalf("awaiting hardcopy: %+v", d)
	}
	if rec := it.do(it.h.PrintStub, http.MethodPost, url+"/print", nil, paths); rec.Code != http.StatusConflict {
		t.Fatalf("no stub before Active: %d %s", rec.Code, rec.Body.String())
	}

	// Staff cannot change the end date by hand.
	if rec := it.do(it.h.Update, http.MethodPatch, url, map[string]any{"valid_until": "2030-01-01"}, paths); rec.Code !=
		http.StatusUnprocessableEntity || !strings.Contains(rec.Body.String(), "valid_until") {
		t.Fatalf("staff override: %d %s", rec.Code, rec.Body.String())
	}

	docs := map[string]any{"visit_status": VisitDone, "visited_on": manilaDate(time.Now()).Format("2006-01-02"),
		"visit_notes": "Seen in bed with the daughter."}
	for _, key := range []string{"doc_letter", "doc_id", "doc_med", "doc_osca_id", "doc_relationship", "doc_photo",
		"doc_body_photo"} {
		docs[key] = DocVerified
	}
	if rec := it.do(it.h.Update, http.MethodPatch, url, docs, paths); rec.Code != http.StatusOK {
		t.Fatalf("originals verified: %d %s", rec.Code, rec.Body.String())
	}
	d, _, _ = it.h.loadDetails(it.ctx, b.BeneficiaryID, rid)
	want := DefaultValidUntil(time.Now()).Format("2006-01-02")
	if d.Stage != StageActive || d.ValidUntil == nil || *d.ValidUntil != want || d.Validity != ValidityCurrent ||
		d.VisitStatus != VisitDone || d.VisitValidatedByName != "Integration Officer" || d.VisitedOn == nil {
		t.Fatalf("active after originals: %+v (want valid until %s)", d, want)
	}
	rec := it.do(it.h.PrintStub, http.MethodPost, url+"/print", nil, paths)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), reference) ||
		!strings.Contains(rec.Body.String(), `"printed_by":"Integration Officer"`) {
		t.Fatalf("claim stub: %d %s", rec.Code, rec.Body.String())
	}
}

// uploadAndAccept uploads one file for every required document from the app,
// checks a large file comes back whole, and accepts each file as staff.
func (it *integration) uploadAndAccept(b *schema.Beneficiary, requestID string) {
	it.t.Helper()
	big := append([]byte("%PDF-1.7\n"), make([]byte, 600<<10)...) // 3 chunks
	var rule *RuleError
	if _, err := it.h.UploadFromApp(it.ctx, b, "doc_med", "x.exe", []byte("MZ\x90"), "127.0.0.1"); !errors.As(err, &rule) ||
		rule.Reason != "FILE_TYPE" {
		it.t.Fatalf("an executable must be refused: %v", err)
	}
	wrong, err := it.h.UploadFromApp(it.ctx, b, "doc_med", "blurred.jpg", []byte("\xFF\xD8\xFFblurred"), "127.0.0.1")
	if err != nil {
		it.t.Fatalf("upload: %v", err)
	}
	if err := it.h.RemoveFromApp(it.ctx, b, wrong.FileID, "127.0.0.1"); err != nil {
		it.t.Fatalf("remove: %v", err)
	}
	for _, req := range Requirements {
		if !req.Required {
			continue
		}
		f, err := it.h.UploadFromApp(it.ctx, b, req.Key, req.Key+".pdf", big, "127.0.0.1")
		if err != nil {
			it.t.Fatalf("upload %s: %v", req.Key, err)
		}
		rec := it.do(it.h.FileHandler, http.MethodGet, "/", nil, map[string]string{"id": requestID, "file": f.FileID})
		if rec.Code != http.StatusOK || rec.Body.Len() != len(big) || rec.Header().Get("Content-Type") != "application/pdf" {
			it.t.Fatalf("download %s: %d, %d bytes", req.Key, rec.Code, rec.Body.Len())
		}
		if rec := it.do(it.h.ReviewFile, http.MethodPost, "/", map[string]string{"review": FileRejected},
			map[string]string{"id": requestID, "file": f.FileID}); rec.Code != http.StatusUnprocessableEntity {
			it.t.Fatalf("reject without a note: %d %s", rec.Code, rec.Body.String())
		}
		if rec := it.do(it.h.ReviewFile, http.MethodPost, "/", map[string]string{"review": FileAccepted},
			map[string]string{"id": requestID, "file": f.FileID}); rec.Code != http.StatusOK {
			it.t.Fatalf("accept %s: %d %s", req.Key, rec.Code, rec.Body.String())
		}
	}
	_, request, err := it.h.SeniorStatus(it.ctx, b)
	if err != nil || len(request.Files) != 7 {
		it.t.Fatalf("app should list 7 files: %v", err)
	}
	for _, f := range request.Files {
		if f.ReviewedByName != "" {
			it.t.Fatalf("staff names must not reach the app: %+v", f)
		}
	}
}
