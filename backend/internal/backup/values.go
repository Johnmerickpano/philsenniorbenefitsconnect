package backup

import (
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/gocql/gocql"
	"gopkg.in/inf.v0"
)

// Cell text formats. Every value is written as text, so Excel never turns an
// ID or a date into a number.
const (
	timestampLayout = "2006-01-02T15:04:05.000Z07:00"
	dateLayout      = "2006-01-02"
)

func supportedType(t string) bool {
	switch t {
	case "text", "varchar", "ascii", "uuid", "timeuuid", "timestamp", "date", "time", "boolean",
		"int", "bigint", "smallint", "tinyint", "decimal", "set<text>", "list<text>", "map<text,text>":
		return true
	}
	return false
}

// scanTarget returns a destination that reads NULL as nil.
func scanTarget(t string) any {
	switch t {
	case "text", "varchar", "ascii":
		return new(*string)
	case "uuid", "timeuuid":
		return new(*gocql.UUID)
	case "timestamp", "date":
		return new(*time.Time)
	case "time":
		return new(*time.Duration)
	case "boolean":
		return new(*bool)
	case "int", "bigint", "smallint", "tinyint":
		return new(*int64)
	case "decimal":
		return new(*inf.Dec)
	case "set<text>", "list<text>":
		return new([]string)
	case "map<text,text>":
		return new(map[string]string)
	}
	return nil
}

// formatValue turns a scanned value into cell text; ok is false for NULL.
func formatValue(t string, target any) (string, bool, error) {
	switch v := target.(type) {
	case **string:
		if *v == nil {
			return "", false, nil
		}
		return **v, true, nil
	case **gocql.UUID:
		if *v == nil {
			return "", false, nil
		}
		return (*v).String(), true, nil
	case **time.Time:
		if *v == nil {
			return "", false, nil
		}
		if t == "date" {
			return (*v).UTC().Format(dateLayout), true, nil
		}
		return (*v).UTC().Format(timestampLayout), true, nil
	case **time.Duration:
		if *v == nil {
			return "", false, nil
		}
		return formatTimeOfDay(**v), true, nil
	case **bool:
		if *v == nil {
			return "", false, nil
		}
		return strconv.FormatBool(**v), true, nil
	case **int64:
		if *v == nil {
			return "", false, nil
		}
		return strconv.FormatInt(**v, 10), true, nil
	case **inf.Dec:
		if *v == nil {
			return "", false, nil
		}
		return (*v).String(), true, nil
	case *[]string:
		if len(*v) == 0 {
			return "", false, nil
		}
		data, err := json.Marshal(*v)
		return string(data), true, err
	case *map[string]string:
		if len(*v) == 0 {
			return "", false, nil
		}
		data, err := json.Marshal(*v)
		return string(data), true, err
	}
	return "", false, fmt.Errorf("unsupported type %s", t)
}

// parseValue turns cell text back into a value for the column type.
func parseValue(t, text string) (any, error) {
	switch t {
	case "text", "varchar", "ascii":
		return text, nil
	case "uuid", "timeuuid":
		return gocql.ParseUUID(text)
	case "timestamp":
		return time.Parse(timestampLayout, text)
	case "date":
		return time.ParseInLocation(dateLayout, text, time.UTC)
	case "time":
		return parseTimeOfDay(text)
	case "boolean":
		return strconv.ParseBool(text)
	case "int", "smallint", "tinyint":
		n, err := strconv.ParseInt(text, 10, 32)
		return int(n), err
	case "bigint":
		return strconv.ParseInt(text, 10, 64)
	case "decimal":
		d, ok := new(inf.Dec).SetString(text)
		if !ok {
			return nil, fmt.Errorf("%q is not a number", text)
		}
		return d, nil
	case "set<text>", "list<text>":
		var list []string
		err := json.Unmarshal([]byte(text), &list)
		return list, err
	case "map<text,text>":
		var m map[string]string
		err := json.Unmarshal([]byte(text), &m)
		return m, err
	}
	return nil, fmt.Errorf("unsupported type %s", t)
}

// formatTimeOfDay writes a CQL time as HH:MM:SS, with nanoseconds only when set.
func formatTimeOfDay(d time.Duration) string {
	h := d / time.Hour
	m := (d % time.Hour) / time.Minute
	s := (d % time.Minute) / time.Second
	ns := d % time.Second
	if ns == 0 {
		return fmt.Sprintf("%02d:%02d:%02d", h, m, s)
	}
	return fmt.Sprintf("%02d:%02d:%02d.%09d", h, m, s, ns)
}

func parseTimeOfDay(text string) (time.Duration, error) {
	main, frac, _ := strings.Cut(text, ".")
	parts := strings.Split(main, ":")
	if len(parts) != 3 {
		return 0, fmt.Errorf("%q is not a time of day", text)
	}
	var total time.Duration
	for i, unit := range []time.Duration{time.Hour, time.Minute, time.Second} {
		n, err := strconv.Atoi(parts[i])
		if err != nil || n < 0 {
			return 0, fmt.Errorf("%q is not a time of day", text)
		}
		total += time.Duration(n) * unit
	}
	if frac != "" {
		if len(frac) > 9 {
			return 0, fmt.Errorf("%q is not a time of day", text)
		}
		n, err := strconv.Atoi(frac + strings.Repeat("0", 9-len(frac)))
		if err != nil {
			return 0, fmt.Errorf("%q is not a time of day", text)
		}
		total += time.Duration(n)
	}
	if total >= 24*time.Hour {
		return 0, fmt.Errorf("%q is not a time of day", text)
	}
	return total, nil
}
