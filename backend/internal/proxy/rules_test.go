package proxy

import (
	"strings"
	"testing"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

func TestRelationshipDegree(t *testing.T) {
	for _, rel := range []string{"SPOUSE", "SON", "DAUGHTER", "GRANDCHILD", "SIBLING", "PARENT", "PARENT_IN_LAW",
		"CHILD_IN_LAW", "spouse"} {
		if RelationshipDegree(rel) != DegreeSecond {
			t.Errorf("%s should be within the 2nd degree", rel)
		}
	}
	// Allowed but flagged for staff, including the older unspecified IN_LAW.
	for _, rel := range []string{"NIECE", "NEPHEW", "OTHER_RELATIVE", "CAREGIVER", "NEIGHBOR", "OTHER", "IN_LAW", ""} {
		if RelationshipDegree(rel) != DegreeFlagged {
			t.Errorf("%s should be flagged", rel)
		}
	}
	if oneOf("IN_LAW", relationships) {
		t.Error("IN_LAW (unspecified) must not be offered on new registrations")
	}
}

func TestNameKey(t *testing.T) {
	cases := map[string]string{
		"Dela Cruz, Juan  Jr.": "DELA CRUZ JUAN JR",
		"  maria   santos ":    "MARIA SANTOS",
		"Peña-Reyes":           "PEÑA REYES",
		"":                     "",
	}
	for in, want := range cases {
		if got := NameKey(in); got != want {
			t.Errorf("NameKey(%q) = %q, want %q", in, got, want)
		}
	}
}

func TestIDKeyMatchesSameIDOnly(t *testing.T) {
	secret := []byte("test-secret")
	a := IDKey(secret, "UMID", "0111-2345678-9")
	if a == "" || len(a) != 40 {
		t.Fatalf("IDKey = %q", a)
	}
	if b := IDKey(secret, "umid", "011123456789"); b != a {
		t.Error("formatting and case must not change the key")
	}
	if IDKey(secret, "UMID", "0111-2345678-8") == a {
		t.Error("a different number must give a different key")
	}
	if IDKey(secret, "Passport", "0111-2345678-9") == a {
		t.Error("a different ID type must give a different key")
	}
	if IDKey([]byte("other"), "UMID", "0111-2345678-9") == a {
		t.Error("the key must depend on the server secret")
	}
	if strings.Contains(a, "2345678") {
		t.Error("the key must not contain the ID number")
	}
}

func TestSameRepresentative(t *testing.T) {
	withKey := Identity{Name: "Ana Cruz", IDType: "UMID", Last4: "6789", IDKey: "k1"}
	if !SameRepresentative(withKey, Identity{Name: "Ana B. Cruz", IDType: "UMID", Last4: "6789", IDKey: "k1"}) {
		t.Error("same ID key: same person even with a different spelling")
	}
	if SameRepresentative(withKey, Identity{Name: "Ana Cruz", IDType: "UMID", Last4: "6789", IDKey: "k2"}) {
		t.Error("different ID keys: different people")
	}
	older := Identity{Name: "ana  cruz", IDType: "", Last4: "6789"}
	if !SameRepresentative(withKey, older) {
		t.Error("older row: same name and last 4 should match")
	}
	if SameRepresentative(withKey, Identity{Name: "Ana Cruz", IDType: "Passport", Last4: "6789"}) {
		t.Error("different ID types must not match")
	}
	if SameRepresentative(withKey, Identity{Name: "Ben Cruz", Last4: "6789"}) {
		t.Error("different names must not match without an ID key")
	}
	if SameRepresentative(Identity{Name: "Ana"}, Identity{Name: "Ana"}) {
		t.Error("no ID details: never a match")
	}
}

func TestCoverageCountsDistinctOtherSeniors(t *testing.T) {
	ana := Identity{Name: "Ana Cruz", IDType: "UMID", Last4: "6789", IDKey: "k1"}
	s1, s2, s3 := gocql.TimeUUID(), gocql.TimeUUID(), gocql.TimeUUID()
	entries := []Entry{
		{BeneficiaryID: s1.String(), identity: ana},
		{BeneficiaryID: s1.String(), identity: ana}, // two rows, one senior
		{BeneficiaryID: s2.String(), identity: Identity{Name: "Ana Cruz", Last4: "6789"}},
		{BeneficiaryID: s3.String(), identity: Identity{Name: "Someone Else", Last4: "1111"}},
	}
	if got := coverageOf(entries, ana, s3); got != 2 {
		t.Fatalf("coverage = %d, want 2", got)
	}
	if got := coverageOf(entries, ana, s1); got != 1 {
		t.Fatalf("coverage excluding the senior = %d, want 1", got)
	}
}

func TestNormalizeMobile(t *testing.T) {
	cases := map[string]string{
		"09171234567":      "09171234567",
		"0917 123 4567":    "09171234567",
		"+63 917-123-4567": "09171234567",
		"639171234567":     "09171234567",
		"9171234567":       "09171234567",
		"0817123456":       "",
		"0917123456a":      "",
		"12345":            "",
		"":                 "",
	}
	for in, want := range cases {
		if got := NormalizeMobile(in); got != want {
			t.Errorf("NormalizeMobile(%q) = %q, want %q", in, got, want)
		}
	}
	if got := MaskMobile("09171234567"); got != "•••• ••• 567" {
		t.Errorf("MaskMobile = %q", got)
	}
}

func TestReferenceNo(t *testing.T) {
	if got := ReferenceNo(2026, 123); got != "PRX-2026-00123" {
		t.Fatalf("ReferenceNo = %q", got)
	}
}

func TestStatusTransitions(t *testing.T) {
	if !CanDecide(RequestForReview) || CanDecide(RequestIncomplete) || CanDecide(RequestVerified) || CanDecide(RequestDenied) {
		t.Error("only requests for review can be decided")
	}
	if !CanResubmit(RequestIncomplete) || CanResubmit(RequestDenied) || CanResubmit(RequestForReview) ||
		CanResubmit(RequestVerified) {
		t.Error("only incomplete requests can be resent")
	}
}

func TestStageOf(t *testing.T) {
	cases := []struct{ verification, auth, want string }{
		{Verified, "VERIFIED", StageActive},
		{Pending, "PENDING", StageCheckingDocuments},
		{Incomplete, "PENDING", StageAwaitingDocuments},
		{Verified, "REVOKED", StageRevoked},
		{"", "EXPIRED", StageRevoked},
	}
	for _, c := range cases {
		if got := StageOf(c.verification, c.auth); got != c.want {
			t.Errorf("StageOf(%q, %q) = %s, want %s", c.verification, c.auth, got, c.want)
		}
	}
}

func TestSubmitBlockReason(t *testing.T) {
	now := time.Date(2026, 12, 10, 9, 0, 0, 0, time.UTC)
	recent, old := now.Add(-10*24*time.Hour), now.Add(-31*24*time.Hour)
	cases := []struct {
		name   string
		status schema.BeneficiaryStatus
		latest *Latest
		active int
		want   string
	}{
		{"first request", schema.BeneficiaryActive, nil, 0, ""},
		{"deceased", schema.BeneficiaryDeceased, nil, 0, BlockRecordStatus},
		{"transferred", schema.BeneficiaryTransferred, nil, 0, BlockRecordStatus},
		{"for review", schema.BeneficiaryActive, &Latest{Status: RequestForReview}, 0, BlockOpenRequest},
		{"waiting for fix", schema.BeneficiaryActive, &Latest{Status: RequestIncomplete}, 0, BlockOpenRequest},
		{"has representative", schema.BeneficiaryBedriddenProxy, &Latest{Status: RequestVerified}, 1, BlockHasRepresentative},
		{"walk-in representative", schema.BeneficiaryActive, nil, 1, BlockHasRepresentative},
		{"revoked, may ask again", schema.BeneficiaryActive, &Latest{Status: RequestVerified}, 0, ""},
		{"denied recently", schema.BeneficiaryActive, &Latest{Status: RequestDenied, DecidedAt: &recent}, 0, BlockRecentlyDenied},
		{"denied long ago", schema.BeneficiaryActive, &Latest{Status: RequestDenied, DecidedAt: &old}, 0, ""},
	}
	for _, c := range cases {
		if got := SubmitBlockReason(c.status, c.latest, c.active, now); got != c.want {
			t.Errorf("%s: got %q, want %q", c.name, got, c.want)
		}
	}
}

func levels(checks []Check) map[string]string {
	out := map[string]string{}
	for _, c := range checks {
		out[c.Code] = c.Level
	}
	return out
}

func TestEvaluateChecks(t *testing.T) {
	clean := EvaluateChecks(CheckInput{RecordStatus: schema.BeneficiaryActive, Relationship: "DAUGHTER"})
	if Blocked(clean) {
		t.Fatalf("clean request blocked: %+v", clean)
	}
	for code, level := range levels(clean) {
		if level != CheckOK {
			t.Errorf("clean request: %s = %s", code, level)
		}
	}

	flagged := levels(EvaluateChecks(CheckInput{RecordStatus: schema.BeneficiaryActive, Relationship: "NEIGHBOR",
		Duplicates: []string{"PRX-2026-00001 uses the same mobile number for another senior"}}))
	if flagged["RELATIONSHIP"] != CheckWarn || flagged["DUPLICATE"] != CheckWarn {
		t.Errorf("relationship and duplicate should warn: %v", flagged)
	}

	for name, in := range map[string]CheckInput{
		"deceased record":  {RecordStatus: schema.BeneficiaryDeceased, Relationship: "SON"},
		"has one already":  {RecordStatus: schema.BeneficiaryActive, Relationship: "SON", ActiveReps: 1},
		"over the limit":   {RecordStatus: schema.BeneficiaryActive, Relationship: "SON", ActiveReps: 3},
		"covers 2 seniors": {RecordStatus: schema.BeneficiaryActive, Relationship: "SON", OtherSeniors: 2},
	} {
		if !Blocked(EvaluateChecks(in)) {
			t.Errorf("%s: Verified should be blocked", name)
		}
	}
	if Blocked(EvaluateChecks(CheckInput{RecordStatus: schema.BeneficiaryActive, Relationship: "SON", OtherSeniors: 1})) {
		t.Error("covering 1 other senior is allowed")
	}
}

func TestRequestInputNormalize(t *testing.T) {
	in := RequestInput{Condition: "bedridden", RepName: "  Ana   Cruz ", Relationship: "daughter",
		RepMobile: "+63 917 123 4567", IDType: "UMID", IDNumber: "0111-2345678-9", Confirmed: true}
	if errs := in.Normalize(); len(errs) != 0 {
		t.Fatalf("valid input rejected: %v", errs)
	}
	if in.Condition != "BEDRIDDEN" || in.RepName != "Ana Cruz" || in.Relationship != "DAUGHTER" ||
		in.RepMobile != "09171234567" {
		t.Fatalf("not normalized: %+v", in)
	}

	bad := RequestInput{Condition: "OTHER", Relationship: "IN_LAW", RepMobile: "123", IDType: "Library card",
		IDNumber: "12"}
	errs := bad.Normalize()
	for _, field := range []string{"condition_details", "rep_name", "relationship", "rep_mobile", "id_type",
		"id_number", "confirmed"} {
		if errs[field] == "" {
			t.Errorf("expected an error for %s: %v", field, errs)
		}
	}
}

func TestDuplicatesOf(t *testing.T) {
	s1, s2 := gocql.TimeUUID().String(), gocql.TimeUUID().String()
	me := &Request{RequestID: "a", BeneficiaryID: s1, RepName: "Ana Cruz", IDType: "UMID", IDLast4: "6789",
		idKey: "k1", RepMobile: "09171234567"}
	open := []Request{
		*me,
		{RequestID: "b", ReferenceNo: "PRX-2026-00002", BeneficiaryID: s1, RepName: "Ben"},
		{RequestID: "c", ReferenceNo: "PRX-2026-00003", BeneficiaryID: s2, RepName: "Ana C.", IDType: "UMID",
			IDLast4: "6789", idKey: "k1"},
		{RequestID: "d", ReferenceNo: "PRX-2026-00004", BeneficiaryID: s2, RepName: "Carl", RepMobile: "09171234567"},
		{RequestID: "e", ReferenceNo: "PRX-2026-00005", BeneficiaryID: s2, RepName: "Dina", RepMobile: "09990000000"},
	}
	got := strings.Join(duplicatesOf(me, open), "|")
	for _, want := range []string{"PRX-2026-00002", "PRX-2026-00003", "PRX-2026-00004"} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %s in %q", want, got)
		}
	}
	if strings.Contains(got, "PRX-2026-00005") {
		t.Errorf("unrelated request reported: %q", got)
	}
}

func TestDefaultDocsForVerifiedRequest(t *testing.T) {
	bedridden := defaultDocs("BEDRIDDEN")
	if DeriveVerification(bedridden.docs()) != Incomplete || bedridden.DocMed != DocMissing ||
		bedridden.DocPhoto != DocMissing {
		t.Fatalf("bedridden: %+v", bedridden)
	}
	if defaultDocs("MOBILITY_IMPAIRED").DocMed != DocNotRequired {
		t.Fatal("no medical certificate needed for mobility impaired")
	}
}
