package backup

import (
	"strings"
	"testing"
	"time"

	"github.com/gocql/gocql"
	"gopkg.in/inf.v0"
)

func TestValuesRoundTrip(t *testing.T) {
	id := gocql.TimeUUID()
	ts := time.Date(2026, 12, 8, 1, 2, 3, 456_000_000, time.UTC)
	day := time.Date(1950, 3, 9, 0, 0, 0, 0, time.UTC)
	clock := 8*time.Hour + 30*time.Minute
	dec, _ := new(inf.Dec).SetString("1500.50")
	text := "Dela Cruz, Juan"
	yes := true
	n := int64(42)

	cases := []struct {
		cqlType string
		target  any
		want    string
	}{
		{"text", &[]*string{&text}[0], text},
		{"uuid", &[]*gocql.UUID{&id}[0], id.String()},
		{"timestamp", &[]*time.Time{&ts}[0], "2026-12-08T01:02:03.456Z"},
		{"date", &[]*time.Time{&day}[0], "1950-03-09"},
		{"time", &[]*time.Duration{&clock}[0], "08:30:00"},
		{"boolean", &[]*bool{&yes}[0], "true"},
		{"bigint", &[]*int64{&n}[0], "42"},
		{"decimal", &[]*inf.Dec{dec}[0], "1500.50"},
		{"set<text>", &[]string{"B1", "B2"}, `["B1","B2"]`},
		{"map<text,text>", &map[string]string{"k": "v"}, `{"k":"v"}`},
	}
	for _, c := range cases {
		got, ok, err := formatValue(c.cqlType, c.target)
		if err != nil || !ok || got != c.want {
			t.Fatalf("%s: format = %q, %v, %v; want %q", c.cqlType, got, ok, err, c.want)
		}
		value, err := parseValue(c.cqlType, got)
		if err != nil {
			t.Fatalf("%s: parse %q: %v", c.cqlType, got, err)
		}
		again := scanTarget(c.cqlType)
		// Re-format the parsed value through the same path to compare as text.
		switch v := value.(type) {
		case string:
			*again.(**string) = &v
		case gocql.UUID:
			*again.(**gocql.UUID) = &v
		case time.Time:
			*again.(**time.Time) = &v
		case time.Duration:
			*again.(**time.Duration) = &v
		case bool:
			*again.(**bool) = &v
		case int64:
			*again.(**int64) = &v
		case *inf.Dec:
			*again.(**inf.Dec) = v
		case []string:
			*again.(*[]string) = v
		case map[string]string:
			*again.(*map[string]string) = v
		}
		if text, _, _ := formatValue(c.cqlType, again); text != c.want {
			t.Fatalf("%s: round trip gave %q, want %q", c.cqlType, text, c.want)
		}
	}
}

func TestNullsAreEmptyCells(t *testing.T) {
	for _, cqlType := range []string{"text", "uuid", "timestamp", "date", "time", "boolean", "int", "decimal",
		"set<text>", "map<text,text>"} {
		if _, ok, err := formatValue(cqlType, scanTarget(cqlType)); ok || err != nil {
			t.Fatalf("%s: NULL should be an empty cell (ok=%v err=%v)", cqlType, ok, err)
		}
	}
}

func TestParseRejectsBadValues(t *testing.T) {
	for cqlType, text := range map[string]string{
		"uuid": "not-a-uuid", "timestamp": "yesterday", "date": "09/03/1950", "time": "25:00:00",
		"boolean": "maybe", "int": "4.5", "decimal": "abc", "set<text>": "B1,B2",
	} {
		if _, err := parseValue(cqlType, text); err == nil {
			t.Fatalf("%s %q: expected an error", cqlType, text)
		}
	}
}

func TestSheetNamesFitExcel(t *testing.T) {
	long := "beneficiaries_by_created_quarter" // 32 characters
	name := sheetName(long, 7)
	if len(name) > 31 || !strings.HasSuffix(name, "~7") {
		t.Fatalf("sheet name %q", name)
	}
	if sheetName("users_by_id", 1) != "users_by_id" {
		t.Fatal("short names must stay as they are")
	}
}

func TestPasswordsAndTokensNeverExported(t *testing.T) {
	for _, name := range []string{"password_hash", "token_hash", "replaced_by_token_hash", "code_hash"} {
		if !excludedColumn(name) {
			t.Fatalf("column %s must be excluded", name)
		}
	}
	for _, name := range []string{"refresh_tokens_by_hash", "refresh_tokens_by_user", "activation_codes_by_hash"} {
		if _, ok := skippedTables[name]; !ok {
			t.Fatalf("table %s must be skipped", name)
		}
	}
	if excludedColumn("file_hash") || excludedColumn("osca_id") {
		t.Fatal("ordinary columns must be kept")
	}
}
