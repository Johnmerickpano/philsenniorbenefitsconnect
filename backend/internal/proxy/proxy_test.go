package proxy

import "testing"

func TestDeriveVerification(t *testing.T) {
	cases := []struct {
		name string
		docs Docs
		want string
	}{
		{"all verified", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified}, Verified},
		{"medical not required", Docs{Letter: DocVerified, ID: DocVerified, Med: DocNotRequired}, Verified},
		{"one submitted", Docs{Letter: DocVerified, ID: DocSubmitted, Med: DocNotRequired}, Pending},
		{"letter missing", Docs{Letter: DocMissing, ID: DocVerified, Med: DocVerified}, Incomplete},
		{"medical unset", Docs{Letter: DocVerified, ID: DocVerified}, Incomplete},
		// Registrations from before the extra documents existed keep their status.
		{"older registration", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified}, Verified},
		{"proof of life missing", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, Life: DocMissing}, Incomplete},
		{"osca id submitted", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, OSCAID: DocSubmitted}, Pending},
		{"all six done", Docs{DocVerified, DocVerified, DocNotRequired, DocVerified, DocNotRequired, DocVerified, "", "", ""}, Verified},
		// The photo was added last: empty on older rows ("not recorded").
		{"photo missing", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, Photo: DocMissing}, Incomplete},
		{"photo submitted", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, Photo: DocSubmitted}, Pending},
		{"all seven done", Docs{DocVerified, DocVerified, DocNotRequired, DocVerified, DocVerified, DocVerified, DocVerified, "", ""}, Verified},
		// OSCA's 8 requirements: the whole-body picture and barangay certification came last.
		{"body photo missing", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, BodyPhoto: DocMissing}, Incomplete},
		{"barangay not required", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, Barangay: DocNotRequired}, Verified},
		{"all eight done", Docs{Letter: DocVerified, ID: DocVerified, Med: DocVerified, OSCAID: DocVerified, Relationship: DocVerified,
			Photo: DocVerified, BodyPhoto: DocVerified, Barangay: DocNotRequired}, Verified},
	}
	for _, tc := range cases {
		if got := DeriveVerification(tc.docs); got != tc.want {
			t.Errorf("%s: DeriveVerification(%+v) = %s, want %s", tc.name, tc.docs, got, tc.want)
		}
	}
}

func TestValidateDocsDefaults(t *testing.T) {
	fresh := registerRequest{}
	if errs := validateDocs(&fresh, true); len(errs) != 0 {
		t.Fatalf("unexpected errors: %v", errs)
	}
	if fresh.DocOSCAID != DocMissing || fresh.DocRel != DocMissing || fresh.DocPhoto != DocMissing ||
		fresh.DocBodyPhoto != DocMissing || fresh.DocBarangay != DocNotRequired || fresh.DocLife != "" {
		t.Fatalf("new registration should default the 8 requirements (barangay: not required; old proof of life: unrecorded): %+v", fresh)
	}
	older := registerRequest{DocLetter: DocVerified, DocID: DocVerified, DocMed: DocVerified}
	validateDocs(&older, false)
	if older.DocLife != "" {
		t.Fatalf("older registration should keep later documents unrecorded, got %q", older.DocLife)
	}
	bad := registerRequest{DocLife: "MAYBE"}
	if errs := validateDocs(&bad, true); errs["doc_life"] == "" {
		t.Fatal("expected an error for an unknown document status")
	}
}

func TestParseLifeDate(t *testing.T) {
	errs := map[string]string{}
	if got := parseLifeDate("2026-11-30", errs); got == nil || len(errs) != 0 {
		t.Fatalf("valid date rejected: %v", errs)
	}
	if parseLifeDate("3000-01-01", errs); errs["proof_of_life_date"] == "" {
		t.Fatal("future date accepted")
	}
	errs = map[string]string{}
	if parseLifeDate("30/11/2026", errs); errs["proof_of_life_date"] == "" {
		t.Fatal("bad format accepted")
	}
	if parseLifeDate("", map[string]string{}) != nil {
		t.Fatal("empty date should be nil")
	}
}

func TestLast4KeepsOnlyFourCharacters(t *testing.T) {
	if got := last4("1234-5678-9012"); got != "9012" {
		t.Fatalf("last4 = %q", got)
	}
	last := "4471"
	if got := Mask(&last); got != "••••4471" {
		t.Fatalf("Mask = %q", got)
	}
}
