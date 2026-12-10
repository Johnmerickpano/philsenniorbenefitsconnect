package main

import (
	"context"
	"encoding/json"
	"log"
	"net/http"
	"time"
)

// healthHandler reports whether the API is up and can reach the database.
// The response never includes error details (they are logged instead), so
// it is safe to expose publicly.
func healthHandler(ping func(ctx context.Context) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 3*time.Second)
		defer cancel()

		status, body := http.StatusOK, map[string]string{"status": "ok", "database": "up"}
		if err := ping(ctx); err != nil {
			log.Printf("health: database check failed: %v", err)
			status, body = http.StatusServiceUnavailable, map[string]string{"status": "error", "database": "down"}
		}

		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		w.WriteHeader(status)
		_ = json.NewEncoder(w).Encode(body)
	}
}
