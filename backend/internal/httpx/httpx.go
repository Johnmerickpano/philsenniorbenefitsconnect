// Package httpx holds small JSON/HTTP helpers shared by the API packages.
package httpx

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net"
	"net/http"
	"strconv"
	"strings"
)

// ErrorBody is the JSON error envelope used by every endpoint.
type ErrorBody struct {
	Error string `json:"error"`
}

// JSON writes value as JSON with the given status.
func JSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(value); err != nil {
		log.Printf("write JSON response: %v", err)
	}
}

// Error writes {"error": message}.
func Error(w http.ResponseWriter, status int, message string) {
	JSON(w, status, ErrorBody{Error: message})
}

// Decode reads exactly one JSON object (max 1 MiB) and rejects unknown fields.
func Decode(w http.ResponseWriter, r *http.Request, destination any) error {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<20)
	defer r.Body.Close()

	decoder := json.NewDecoder(r.Body)
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(destination); err != nil {
		return errors.New("invalid JSON request")
	}
	var extra any
	if err := decoder.Decode(&extra); !errors.Is(err, io.EOF) {
		return errors.New("request must contain one JSON object")
	}
	return nil
}

// ClientIP returns the connection's remote IP. Forwarded headers are ignored
// on purpose: they are client-controlled unless a trusted proxy is configured.
func ClientIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

// Page parses page_size (1..max, default def) and an opaque base64 cursor.
func Page(r *http.Request, def, max int) (int, []byte, error) {
	size := def
	if raw := strings.TrimSpace(r.URL.Query().Get("page_size")); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 || parsed > max {
			return 0, nil, errors.New("invalid page_size")
		}
		size = parsed
	}
	var state []byte
	if raw := strings.TrimSpace(r.URL.Query().Get("cursor")); raw != "" {
		decoded, err := base64.RawURLEncoding.DecodeString(raw)
		if err != nil {
			return 0, nil, errors.New("invalid cursor")
		}
		state = decoded
	}
	return size, state, nil
}

// Cursor encodes a Scylla paging state for clients ("" when there is no next page).
func Cursor(state []byte) string {
	if len(state) == 0 {
		return ""
	}
	return base64.RawURLEncoding.EncodeToString(state)
}
