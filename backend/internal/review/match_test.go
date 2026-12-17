package review

import (
	"testing"
	"time"
)

func date(s string) *time.Time {
	t, _ := time.Parse("2006-01-02", s)
	return &t
}

func TestMatchScore(t *testing.T) {
	base := Person{FirstName: "Teresita", MiddleName: "Bautista", LastName: "Aquino", BirthDate: date("1950-03-14"), BarangayCode: "mobod"}

	cases := []struct {
		name     string
		other    Person
		min, max int
	}{
		{"identical", base, 100, 100},
		{"different middle initial", Person{FirstName: "Teresita", MiddleName: "Villanueva", LastName: "Aquino", BirthDate: date("1950-03-14"), BarangayCode: "mobod"}, 90, 96},
		{"typo in first name, other barangay", Person{FirstName: "Teresitta", MiddleName: "B", LastName: "Aquino", BirthDate: date("1950-03-14"), BarangayCode: "canubay"}, 80, 92},
		{"day and month swapped", Person{FirstName: "Teresita", MiddleName: "B", LastName: "Aquino", BirthDate: date("1950-14-03"), BarangayCode: "mobod"}, 0, 100},
		{"same birthday, different person", Person{FirstName: "Ramon", LastName: "Garcia", BirthDate: date("1950-03-14"), BarangayCode: "mobod"}, 0, 70},
		{"same name, unrelated birth date", Person{FirstName: "Teresita", MiddleName: "B", LastName: "Aquino", BirthDate: date("1961-08-02"), BarangayCode: "mobod"}, 0, 79},
	}
	for _, tc := range cases {
		got := MatchScore(base, tc.other)
		if got < tc.min || got > tc.max {
			t.Errorf("%s: score %d, want %d..%d", tc.name, got, tc.min, tc.max)
		}
		if back := MatchScore(tc.other, base); back != got {
			t.Errorf("%s: score not symmetric (%d vs %d)", tc.name, got, back)
		}
	}
}

func TestPairKeyIsOrderIndependent(t *testing.T) {
	a, b := mustUUID("11111111-1111-1111-1111-111111111111"), mustUUID("22222222-2222-2222-2222-222222222222")
	if PairKey(a, b) != PairKey(b, a) {
		t.Fatal("pair key depends on order")
	}
}
