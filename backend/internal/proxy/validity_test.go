package proxy

import (
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
)

func date(s string) time.Time {
	t, err := time.Parse("2006-01-02", s)
	if err != nil {
		panic(err)
	}
	return t
}

func ptr[T any](v T) *T { return &v }

func TestDefaultValidUntilIsVerifiedDatePlus90(t *testing.T) {
	// 2026-03-01 20:00 UTC is already 2026-03-02 in Manila.
	got := DefaultValidUntil(time.Date(2026, 3, 1, 20, 0, 0, 0, time.UTC))
	if want := date("2026-05-31"); !got.Equal(want) {
		t.Fatalf("DefaultValidUntil = %s, want %s", got.Format("2006-01-02"), want.Format("2006-01-02"))
	}
}

func TestValidityOf(t *testing.T) {
	now := time.Date(2026, 6, 1, 2, 0, 0, 0, time.UTC) // 2026-06-01 in Manila
	cases := []struct {
		until *time.Time
		want  string
	}{
		{nil, ""},
		{ptr(date("2026-07-01")), ValidityCurrent},
		{ptr(date("2026-06-16")), ValidityCurrent},
		{ptr(date("2026-06-15")), ValidityExpiringSoon},
		{ptr(date("2026-06-01")), ValidityExpiringSoon}, // last valid day
		{ptr(date("2026-05-31")), ValidityExpired},
	}
	for _, c := range cases {
		if got := ValidityOf(c.until, now); got != c.want {
			label := "nil"
			if c.until != nil {
				label = c.until.Format("2006-01-02")
			}
			t.Errorf("ValidityOf(%s) = %q, want %q", label, got, c.want)
		}
	}
}

func TestNeedsHomeVisit(t *testing.T) {
	if !NeedsHomeVisit("BEDRIDDEN", false) || !NeedsHomeVisit("OTHER", true) || NeedsHomeVisit("OTHER", false) {
		t.Fatal("home visit applies to bedridden seniors or when a visit is needed")
	}
}

func TestValidityChange(t *testing.T) {
	now := time.Date(2026, 6, 1, 2, 0, 0, 0, time.UTC)
	pending := &Details{Entry: Entry{VerificationStatus: Pending}, ValidFrom: ptr("2026-05-01")}

	errs := map[string]string{}
	write, until := validityChange(pending, nil, schema.RoleOSCAStaff, Verified, now, errs)
	if !write || until == nil || until.Format("2006-01-02") != "2026-08-30" || len(errs) > 0 {
		t.Fatalf("becoming Active sets verified date + 90: write=%v until=%v errs=%v", write, until, errs)
	}

	kept := &Details{Entry: Entry{VerificationStatus: Pending}, ValidUntil: ptr("2026-12-31")}
	if write, _ := validityChange(kept, nil, schema.RoleOSCAStaff, Verified, now, errs); write {
		t.Fatal("an existing end date is kept")
	}

	errs = map[string]string{}
	if write, _ := validityChange(pending, ptr("2026-09-30"), schema.RoleOSCAStaff, Verified, now, errs); write ||
		errs["valid_until"] == "" {
		t.Fatal("staff cannot override the date")
	}

	errs = map[string]string{}
	write, until = validityChange(pending, ptr("2026-09-30"), schema.RoleOSCAAdmin, Verified, now, errs)
	if !write || until.Format("2006-01-02") != "2026-09-30" || len(errs) > 0 {
		t.Fatalf("the OSCA Head can override: %v %v", until, errs)
	}

	errs = map[string]string{}
	if validityChange(pending, ptr("2026-04-01"), schema.RoleOSCAAdmin, Verified, now, errs); errs["valid_until"] == "" {
		t.Fatal("valid until before valid from is refused")
	}

	verified := &Details{Entry: Entry{VerificationStatus: Verified}, VerifiedAt: ptr(date("2026-01-10")),
		ValidUntil: ptr("2026-12-31")}
	errs = map[string]string{}
	write, until = validityChange(verified, ptr(""), schema.RoleOSCAAdmin, Verified, now, errs)
	if !write || until.Format("2006-01-02") != "2026-04-10" {
		t.Fatalf("an empty override resets to verified date + 90: %v", until)
	}
}

func TestHomeVisitChange(t *testing.T) {
	now := time.Date(2026, 6, 1, 2, 0, 0, 0, time.UTC)
	actor := auth.AuthenticatedUser{UserID: "11111111-1111-1111-1111-111111111111", FullName: "Ana Cruz"}
	d := &Details{}

	errs := map[string]string{}
	if write, _ := homeVisitChange(d, updateRequest{}, actor, now, errs); write {
		t.Fatal("no visit fields, nothing to write")
	}

	errs = map[string]string{}
	homeVisitChange(d, updateRequest{VisitStatus: ptr("VISITED")}, actor, now, errs)
	if errs["visited_on"] == "" {
		t.Fatal("a visit needs its date")
	}

	errs = map[string]string{}
	homeVisitChange(d, updateRequest{VisitStatus: ptr("VISITED"), VisitedOn: ptr("2026-06-02")}, actor, now, errs)
	if errs["visited_on"] == "" {
		t.Fatal("a visit date in the future is refused")
	}

	errs = map[string]string{}
	write, v := homeVisitChange(d, updateRequest{VisitStatus: ptr("visited"), VisitedOn: ptr("2026-06-01"),
		VisitNotes: ptr("  Senior seen in bed. ")}, actor, now, errs)
	if !write || len(errs) > 0 || v.status != VisitDone || v.notes != "Senior seen in bed." ||
		v.byName == nil || *v.byName != "Ana Cruz" || v.on.Format("2006-01-02") != "2026-06-01" {
		t.Fatalf("visit recorded with the staff name: %+v %v", v, errs)
	}

	done := &Details{VisitStatus: VisitDone, VisitedOn: ptr("2026-06-01"), VisitNotes: "ok"}
	errs = map[string]string{}
	if write, _ := homeVisitChange(done, updateRequest{VisitStatus: ptr("VISITED"), VisitedOn: ptr("2026-06-01"),
		VisitNotes: ptr("ok")}, actor, now, errs); write {
		t.Fatal("unchanged visit is not rewritten (keeps who validated it)")
	}

	errs = map[string]string{}
	write, v = homeVisitChange(done, updateRequest{VisitStatus: ptr("PENDING")}, actor, now, errs)
	if !write || v.on != nil || v.by != nil {
		t.Fatalf("back to pending clears the date and validator: %+v", v)
	}

	errs = map[string]string{}
	homeVisitChange(d, updateRequest{VisitStatus: ptr("MAYBE")}, actor, now, errs)
	if errs["visit_status"] == "" {
		t.Fatal("unknown visit status refused")
	}
}

func TestAcceptedKeysInChecklistOrder(t *testing.T) {
	files := []File{
		{DocKey: "doc_id", Review: FileAccepted},
		{DocKey: "doc_med", Review: FileAccepted},
		{DocKey: "doc_letter", Review: FileRejected},
		{DocKey: "doc_med", Review: FileAccepted},
	}
	got := acceptedKeys(files)
	if len(got) != 2 || got[0] != "doc_med" || got[1] != "doc_id" {
		t.Fatalf("acceptedKeys = %v", got)
	}
}
