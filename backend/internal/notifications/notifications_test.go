package notifications

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

type memoryReads struct {
	marks map[gocql.UUID]map[string]bool
}

func (m *memoryReads) ReadKeys(_ context.Context, userID gocql.UUID) (map[string]bool, error) {
	out := map[string]bool{}
	for k := range m.marks[userID] {
		out[k] = true
	}
	return out, nil
}

func (m *memoryReads) MarkRead(_ context.Context, userID gocql.UUID, keys []string, _ time.Time) error {
	if m.marks[userID] == nil {
		m.marks[userID] = map[string]bool{}
	}
	for _, k := range keys {
		m.marks[userID][k] = true
	}
	return nil
}

var (
	now        = time.Date(2026, 12, 8, 9, 0, 0, 0, time.UTC)
	someone    = gocql.TimeUUID()
	staffUser  = auth.AuthenticatedUser{UserID: gocql.TimeUUID().String(), Role: schema.RoleOSCAStaff, FullName: "Test Staff"}
	adminUser  = auth.AuthenticatedUser{UserID: gocql.TimeUUID().String(), Role: schema.RoleOSCAAdmin, FullName: "Test Head"}
	reportsHit int
)

func testHandler() *Handler {
	reportsHit = 0
	h := NewHandler(Sources{
		OpenFlags: func(context.Context) ([]ReviewFlag, error) {
			return []ReviewFlag{{ID: "f1", Type: string(schema.ReviewPossibleDuplicate), BeneficiaryID: someone,
				Reason: "Same name and birth date", RaisedAt: now.Add(-3 * time.Hour)}}, nil
		},
		SecurityReports: func(context.Context) ([]SecurityReport, error) {
			reportsHit++
			return []SecurityReport{
				{ID: "r1", Category: "Suspicious sign-in", Reporter: "Test Staff", ReportedAt: now.Add(-time.Hour)},
				{ID: "r0", Category: "Other", ReportedAt: now.Add(-48 * time.Hour), Reviewed: true},
			}, nil
		},
		PublishedSince: func(_ context.Context, since time.Time) ([]PublishedPayout, error) {
			if !since.Equal(now.Add(-payoutWindow)) {
				return nil, nil
			}
			return []PublishedPayout{{ID: "p1", Title: "Q1 pension", Date: "2027-01-15", Time: "08:00",
				Venue: "City Hall", PublishedAt: now.Add(-2 * time.Hour)}}, nil
		},
		BeneficiaryName: func(_ context.Context, id gocql.UUID) string {
			if id == someone {
				return "Juan Test"
			}
			return ""
		},
	}, &memoryReads{marks: map[gocql.UUID]map[string]bool{}})
	h.now = func() time.Time { return now }
	return h
}

type listBody struct {
	Items  []Item `json:"items"`
	Unread int    `json:"unread"`
	Total  int    `json:"total"`
}

func call(t *testing.T, handler http.HandlerFunc, method, body string, user auth.AuthenticatedUser) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(method, "/api/v1/notifications", strings.NewReader(body))
	req = req.WithContext(auth.WithAuthenticatedUser(req.Context(), user))
	rec := httptest.NewRecorder()
	handler(rec, req)
	return rec
}

func list(t *testing.T, h *Handler, user auth.AuthenticatedUser) listBody {
	t.Helper()
	rec := call(t, h.List, http.MethodGet, "", user)
	if rec.Code != http.StatusOK {
		t.Fatalf("list: %d %s", rec.Code, rec.Body)
	}
	var body listBody
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
		t.Fatal(err)
	}
	return body
}

func TestStaffNeverSeesSecurityReports(t *testing.T) {
	h := testHandler()
	body := list(t, h, staffUser)
	if reportsHit != 0 {
		t.Fatal("security reports were read for a non-administrator")
	}
	if body.Total != 2 || body.Unread != 2 {
		t.Fatalf("want 2 items (review + payout), got %+v", body)
	}
	for _, item := range body.Items {
		if item.Kind == KindSecurity {
			t.Fatal("staff list contains a security report")
		}
	}
	// Newest first: payout (2 h ago) before review (3 h ago).
	if body.Items[0].Key != "payout:p1" || body.Items[1].Key != "review:f1" {
		t.Fatalf("order: %+v", body.Items)
	}
	if body.Items[1].Body != "Juan Test · Same name and birth date" {
		t.Fatalf("review body: %q", body.Items[1].Body)
	}
	if body.Items[0].Body != "Q1 pension · 2027-01-15 08:00 · City Hall" {
		t.Fatalf("payout body: %q", body.Items[0].Body)
	}

	// Marking a security item is refused for staff, even with a valid report ID.
	rec := call(t, h.MarkRead, http.MethodPost, `{"keys":["security:r1"]}`, staffUser)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("staff marking security item: want 404, got %d", rec.Code)
	}
}

func TestAdminSeesOpenSecurityReportsAndMarksRead(t *testing.T) {
	h := testHandler()
	body := list(t, h, adminUser)
	if body.Total != 3 || body.Unread != 3 || body.Items[0].Key != "security:r1" {
		t.Fatalf("admin list: %+v", body)
	}
	if body.Items[0].Link != "/security" || !strings.Contains(body.Items[0].Body, "reported by Test Staff") {
		t.Fatalf("security item: %+v", body.Items[0])
	}

	rec := call(t, h.MarkRead, http.MethodPost, `{"keys":["security:r1","security:r1"]}`, adminUser)
	if rec.Code != http.StatusNoContent {
		t.Fatalf("mark read: %d %s", rec.Code, rec.Body)
	}
	body = list(t, h, adminUser)
	if body.Unread != 2 || !body.Items[0].Read {
		t.Fatalf("after mark read: %+v", body)
	}
	// Read marks are per person.
	if staff := list(t, h, staffUser); staff.Unread != 2 {
		t.Fatalf("staff unread changed: %+v", staff)
	}

	rec = call(t, h.MarkAllRead, http.MethodPost, "", adminUser)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"marked":2`) {
		t.Fatalf("mark all: %d %s", rec.Code, rec.Body)
	}
	if body = list(t, h, adminUser); body.Unread != 0 {
		t.Fatalf("after mark all: %+v", body)
	}
}

func TestMarkReadValidation(t *testing.T) {
	h := testHandler()
	for _, body := range []string{`{"keys":[]}`, `{}`, `{"keys":["review:unknown"]}`} {
		rec := call(t, h.MarkRead, http.MethodPost, body, staffUser)
		if rec.Code != http.StatusBadRequest && rec.Code != http.StatusNotFound {
			t.Fatalf("%s: want 400/404, got %d", body, rec.Code)
		}
	}
	rec := call(t, h.List, http.MethodGet, "", auth.AuthenticatedUser{})
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("no user: want 401, got %d", rec.Code)
	}
}

func TestProxyRequestsAppearAndResentOnesAreUnreadAgain(t *testing.T) {
	h := testHandler()
	resent := false
	h.sources.ProxyRequests = func(context.Context) ([]ProxyRequest, error) {
		at := now.Add(-30 * time.Minute)
		if resent {
			at = now.Add(-5 * time.Minute)
		}
		return []ProxyRequest{{ID: "q1", ReferenceNo: "PRX-2026-00001", SeniorName: "Dela Cruz, Juan",
			Barangay: "Poblacion", Resubmitted: resent, At: at}}, nil
	}
	find := func(body listBody) *Item {
		for i := range body.Items {
			if body.Items[i].Kind == KindProxyRequest {
				return &body.Items[i]
			}
		}
		return nil
	}
	item := find(list(t, h, staffUser))
	if item == nil || item.Title != "New representative request" || item.Link != "/proxy-requests?id=q1" ||
		!strings.Contains(item.Body, "PRX-2026-00001") || !strings.Contains(item.Body, "Poblacion") {
		t.Fatalf("proxy request item: %+v", item)
	}
	if rec := call(t, h.MarkRead, http.MethodPost, `{"keys":["`+item.Key+`"]}`, staffUser); rec.Code != http.StatusNoContent {
		t.Fatalf("mark read: %d %s", rec.Code, rec.Body)
	}
	if again := find(list(t, h, staffUser)); again == nil || !again.Read {
		t.Fatalf("item should be read: %+v", again)
	}
	resent = true
	item = find(list(t, h, staffUser))
	if item == nil || item.Read || item.Title != "Representative request resent" {
		t.Fatalf("a resent request should be unread again: %+v", item)
	}
}
