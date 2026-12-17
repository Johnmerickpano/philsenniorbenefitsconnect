package dashboard

import (
	"net/http"
	"sync"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
)

// LoginStats serves GET /api/v1/public/login-stats: three city-wide totals for
// the sign-in page (no names, no per-barangay data). Cached for a minute so
// the public page cannot be used to load the database. Disabled with
// LOGIN_STATS_PUBLIC=false.
type LoginStats struct {
	h       *Handler
	enabled bool

	mu      sync.Mutex
	cached  map[string]int64
	expires time.Time
}

// NewLoginStats creates the endpoint.
func NewLoginStats(h *Handler, enabled bool) *LoginStats { return &LoginStats{h: h, enabled: enabled} }

func (s *LoginStats) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if !s.enabled {
		httpx.Error(w, http.StatusNotFound, "not available")
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.cached == nil || time.Now().After(s.expires) {
		counts, err := s.h.records.StatusCounts(r.Context(), "")
		if err != nil {
			httpx.Error(w, http.StatusServiceUnavailable, "statistics unavailable")
			return
		}
		flags, err := s.h.flags.CountOpen(r.Context())
		if err != nil {
			httpx.Error(w, http.StatusServiceUnavailable, "statistics unavailable")
			return
		}
		var review int64
		for _, n := range flags {
			review += n
		}
		s.cached = map[string]int64{
			"beneficiary_records": counts["ALL"],
			"active_pensioners":   counts[string(schema.BeneficiaryActive)],
			"awaiting_review":     review,
		}
		s.expires = time.Now().Add(time.Minute)
	}
	httpx.JSON(w, http.StatusOK, s.cached)
}
