package review

import (
	"strings"
	"time"
	"unicode"

	"golang.org/x/text/unicode/norm"
)

// Person is the subset of a record used for duplicate scoring.
type Person struct {
	FirstName    string
	MiddleName   string
	LastName     string
	BirthDate    *time.Time
	BarangayCode string
}

func normalize(value string) string {
	var b strings.Builder
	for _, r := range norm.NFD.String(value) {
		if unicode.Is(unicode.Mn, r) {
			continue
		}
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(unicode.ToLower(r))
		}
	}
	return b.String()
}

// jaroWinkler returns a similarity between 0 and 1.
func jaroWinkler(a, b string) float64 {
	if a == b {
		if a == "" {
			return 0
		}
		return 1
	}
	ra, rb := []rune(a), []rune(b)
	la, lb := len(ra), len(rb)
	if la == 0 || lb == 0 {
		return 0
	}
	window := max(la, lb)/2 - 1
	if window < 0 {
		window = 0
	}
	matchA, matchB := make([]bool, la), make([]bool, lb)
	matches := 0
	for i := range ra {
		start, end := max(0, i-window), min(lb, i+window+1)
		for j := start; j < end; j++ {
			if !matchB[j] && ra[i] == rb[j] {
				matchA[i], matchB[j] = true, true
				matches++
				break
			}
		}
	}
	if matches == 0 {
		return 0
	}
	transpositions, k := 0, 0
	for i := range ra {
		if !matchA[i] {
			continue
		}
		for !matchB[k] {
			k++
		}
		if ra[i] != rb[k] {
			transpositions++
		}
		k++
	}
	m := float64(matches)
	jaro := (m/float64(la) + m/float64(lb) + (m-float64(transpositions)/2)/m) / 3
	prefix := 0
	for i := 0; i < min(4, la, lb) && ra[i] == rb[i]; i++ {
		prefix++
	}
	return jaro + float64(prefix)*0.1*(1-jaro)
}

// MatchScore estimates (0-100) how likely two records are the same person.
//
//	birth date: 35 exact, 20 if day/month swapped or only the day differs
//	last name 25, first name 25 (Jaro-Winkler, counted only above 0.7)
//	middle name 5 (same initial), barangay 10
func MatchScore(a, b Person) int {
	score := 0.0
	if a.BirthDate != nil && b.BirthDate != nil {
		x, y := a.BirthDate.UTC(), b.BirthDate.UTC()
		switch {
		case x.Equal(y):
			score += 35
		case x.Year() == y.Year() && int(x.Month()) == y.Day() && x.Day() == int(y.Month()):
			score += 20
		case x.Year() == y.Year() && x.Month() == y.Month():
			score += 20
		}
	}
	score += 25 * nameSimilarity(a.LastName, b.LastName)
	score += 25 * nameSimilarity(a.FirstName, b.FirstName)
	ma, mb := normalize(a.MiddleName), normalize(b.MiddleName)
	switch {
	case ma != "" && mb != "" && ma[0] == mb[0]:
		score += 5
	case ma == "" || mb == "":
		score += 2.5
	}
	if a.BarangayCode != "" && a.BarangayCode == b.BarangayCode {
		score += 10
	}
	if score > 100 {
		score = 100
	}
	return int(score + 0.5)
}

// nameSimilarity rescales Jaro-Winkler so unrelated names score ~0: only
// similarity above 0.7 (typos, missing letters) counts.
func nameSimilarity(a, b string) float64 {
	jw := jaroWinkler(normalize(a), normalize(b))
	if jw <= 0.7 {
		return 0
	}
	return (jw - 0.7) / 0.3
}
