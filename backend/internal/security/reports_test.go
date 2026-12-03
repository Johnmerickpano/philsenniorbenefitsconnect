package security

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

// memoryStore keeps audit events newest first, like audit_by_entity.
type memoryStore struct{ entries []audit.Entry }

func (m *memoryStore) Record(_ context.Context, e audit.Event) error {
	raw, _ := json.Marshal(e.After)
	after := string(raw)
	m.entries = append([]audit.Entry{{
		EventID: gocql.TimeUUID().String(), EventTime: time.Now(), ActorID: e.ActorID.String(),
		Action: e.Action, EntityType: e.EntityType, EntityID: e.EntityID, After: &after,
	}}, m.entries...)
	return nil
}

func (m *memoryStore) ListEntity(_ context.Context, entityType, entityID string, limit int) ([]audit.Entry, error) {
	var out []audit.Entry
	for _, e := range m.entries {
		if e.EntityType == entityType && e.EntityID == entityID && len(out) < limit {
			out = append(out, e)
		}
	}
	return out, nil
}

func asStaff(r *http.Request, name, staffID string, role schema.UserRole) *http.Request {
	return r.WithContext(auth.WithAuthenticatedUser(r.Context(), auth.AuthenticatedUser{
		UserID: gocql.TimeUUID().String(), Role: role, FullName: name, StaffID: staffID,
	}))
}

func TestReportValidationListAndReview(t *testing.T) {
	store := &memoryStore{}
	h := NewHandler(store)

	send := func(body string) *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		h.Report(rec, asStaff(httptest.NewRequest(http.MethodPost, "/api/v1/security/reports", strings.NewReader(body)),
			"Rhea Officer", "OSCA-0002", schema.RoleOSCAStaff))
		return rec
	}

	// Invalid: unknown category and a too-short description.
	rec := send(`{"category":"nope","description":"short"}`)
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), `"category"`) ||
		!strings.Contains(rec.Body.String(), `"description"`) {
		t.Fatalf("invalid report: %d %s", rec.Code, rec.Body.String())
	}
	if len(store.entries) != 0 {
		t.Fatal("an invalid report was saved")
	}

	// Valid report is recorded with the reporter's name.
	rec = send(`{"category":"suspicious_login","description":"Someone signed in to my account at night."}`)
	if rec.Code != http.StatusCreated {
		t.Fatalf("valid report: %d %s", rec.Code, rec.Body.String())
	}
	var created map[string]string
	_ = json.Unmarshal(rec.Body.Bytes(), &created)

	list := func() (items []ReportView, open int) {
		rec := httptest.NewRecorder()
		h.List(rec, httptest.NewRequest(http.MethodGet, "/api/v1/security/reports", nil))
		var body struct {
			Items []ReportView `json:"items"`
			Open  int          `json:"open"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("list: %v (%s)", err, rec.Body.String())
		}
		return body.Items, body.Open
	}
	items, open := list()
	if len(items) != 1 || open != 1 || items[0].ReportID != created["report_id"] ||
		items[0].ReporterName != "Rhea Officer" || items[0].CategoryLabel == "" || items[0].Reviewed {
		t.Fatalf("list after report = %+v (open %d)", items, open)
	}

	// An administrator marks it reviewed (twice: only one review is recorded).
	for range 2 {
		rec = httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodPost, "/api/v1/security/reports/"+created["report_id"]+"/review", nil)
		req.SetPathValue("id", created["report_id"])
		h.Review(rec, asStaff(req, "Ada Admin", "OSCA-0001", schema.RoleOSCAAdmin))
		if rec.Code != http.StatusNoContent {
			t.Fatalf("review: %d %s", rec.Code, rec.Body.String())
		}
	}
	items, open = list()
	if open != 0 || !items[0].Reviewed || items[0].ReviewedBy != "Ada Admin" {
		t.Fatalf("after review = %+v (open %d)", items, open)
	}
	if len(store.entries) != 2 {
		t.Fatalf("audit events = %d, want 2 (report + one review)", len(store.entries))
	}

	// Unknown report id.
	rec = httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/security/reports/x/review", nil)
	req.SetPathValue("id", "x")
	h.Review(rec, asStaff(req, "Ada Admin", "OSCA-0001", schema.RoleOSCAAdmin))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("unknown report review: %d", rec.Code)
	}
}
