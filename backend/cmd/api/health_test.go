package main

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestHealthHandler(t *testing.T) {
	cases := []struct {
		name       string
		ping       error
		wantStatus int
		wantBody   string
	}{
		{"database up", nil, http.StatusOK, `{"database":"up","status":"ok"}`},
		{"database down", errors.New("dial tcp 10.0.0.1:9042: connection refused"), http.StatusServiceUnavailable, `{"database":"down","status":"error"}`},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			handler := healthHandler(func(context.Context) error { return tc.ping })
			rec := httptest.NewRecorder()
			handler(rec, httptest.NewRequest(http.MethodGet, "/health", nil))

			if rec.Code != tc.wantStatus {
				t.Fatalf("status = %d, want %d", rec.Code, tc.wantStatus)
			}
			if got := strings.TrimSpace(rec.Body.String()); got != tc.wantBody {
				t.Fatalf("body = %s, want %s", got, tc.wantBody)
			}
			// The error text (addresses, driver messages) must not leak to callers.
			if strings.Contains(rec.Body.String(), "9042") {
				t.Fatal("health response leaked error details")
			}
		})
	}
}
