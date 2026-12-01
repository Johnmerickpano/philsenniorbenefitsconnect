package proxy

import "testing"

func TestDeriveVerification(t *testing.T) {
	cases := []struct{ letter, id, med, want string }{
		{DocVerified, DocVerified, DocVerified, Verified},
		{DocVerified, DocVerified, DocNotRequired, Verified},
		{DocVerified, DocSubmitted, DocNotRequired, Pending},
		{DocMissing, DocVerified, DocVerified, Incomplete},
		{DocVerified, DocVerified, "", Incomplete},
	}
	for _, tc := range cases {
		if got := DeriveVerification(tc.letter, tc.id, tc.med); got != tc.want {
			t.Errorf("DeriveVerification(%s,%s,%s) = %s, want %s", tc.letter, tc.id, tc.med, got, tc.want)
		}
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
