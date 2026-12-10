// Package settings stores administrator-editable application settings.
package settings

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// Settings are the editable values.
type Settings struct {
	// Possible duplicates scoring at or above this are flagged (50-100).
	DuplicateMatchThreshold int `json:"duplicate_match_threshold"`
	// Status changes to these statuses go to the review queue first.
	StatusesRequiringVerification []string `json:"statuses_requiring_verification"`
}

// Defaults are used until an administrator saves settings.
func Defaults() Settings {
	return Settings{
		DuplicateMatchThreshold: 80,
		StatusesRequiringVerification: []string{
			string(schema.BeneficiaryDeceased),
			string(schema.BeneficiaryTransferred),
			string(schema.BeneficiaryArchived),
		},
	}
}

const settingsKey = "app"

// Store reads and writes settings.
type Store struct {
	session *gocql.Session
}

// NewStore creates a settings store.
func NewStore(session *gocql.Session) *Store { return &Store{session: session} }

// Get returns the saved settings or the defaults.
func (s *Store) Get(ctx context.Context) (Settings, error) {
	var raw string
	err := s.session.Query(`SELECT setting_value FROM app_settings WHERE setting_key = ?`, settingsKey).
		WithContext(ctx).Scan(&raw)
	if errors.Is(err, gocql.ErrNotFound) {
		return Defaults(), nil
	}
	if err != nil {
		return Settings{}, fmt.Errorf("read settings: %w", err)
	}
	value := Defaults()
	if err := json.Unmarshal([]byte(raw), &value); err != nil {
		return Defaults(), nil
	}
	return value, nil
}

// RequiresVerification reports whether a change to status must be reviewed first.
func (s Settings) RequiresVerification(status schema.BeneficiaryStatus) bool {
	for _, value := range s.StatusesRequiringVerification {
		if value == string(status) {
			return true
		}
	}
	return false
}

func (s Settings) validate() error {
	if s.DuplicateMatchThreshold < 50 || s.DuplicateMatchThreshold > 100 {
		return errors.New("duplicate_match_threshold must be between 50 and 100")
	}
	valid := map[string]bool{}
	for _, status := range schema.AllBeneficiaryStatuses {
		valid[string(status)] = true
	}
	for _, status := range s.StatusesRequiringVerification {
		if !valid[status] {
			return fmt.Errorf("unknown status %q", status)
		}
	}
	return nil
}

// Handler serves GET/PUT /api/v1/settings (Admin only).
type Handler struct {
	store *Store
	audit *audit.Logger
	cfg   config.Config
}

// NewHandler creates the settings endpoints.
func NewHandler(store *Store, auditLog *audit.Logger, cfg config.Config) *Handler {
	return &Handler{store: store, audit: auditLog, cfg: cfg}
}

type response struct {
	Settings
	// Read-only security policy, configured through environment variables.
	Security map[string]any `json:"security"`
}

func (h *Handler) respond(w http.ResponseWriter, value Settings) {
	httpx.JSON(w, http.StatusOK, response{Settings: value, Security: map[string]any{
		"max_failed_logins":          h.cfg.MaxFailedLogins,
		"lock_duration_minutes":      int(h.cfg.LockDuration / time.Minute),
		"access_token_minutes":       int(h.cfg.AccessTokenTTL / time.Minute),
		"refresh_token_hours":        int(h.cfg.RefreshTokenTTL / time.Hour),
		"public_lookup_max_per_hour": h.cfg.LookupMaxPerOSCAID,
	}})
}

// Get handles GET /api/v1/settings.
func (h *Handler) Get(w http.ResponseWriter, r *http.Request) {
	value, err := h.store.Get(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load settings")
		return
	}
	h.respond(w, value)
}

// Put handles PUT /api/v1/settings.
func (h *Handler) Put(w http.ResponseWriter, r *http.Request) {
	var value Settings
	if err := httpx.Decode(w, r, &value); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	if value.StatusesRequiringVerification == nil {
		value.StatusesRequiringVerification = []string{}
	}
	if err := value.validate(); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	before, _ := h.store.Get(r.Context())
	raw, _ := json.Marshal(value)
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	if err := h.store.session.Query(`INSERT INTO app_settings (setting_key, setting_value, updated_at, updated_by)
 VALUES (?, ?, ?, ?)`, settingsKey, string(raw), time.Now().UTC(), actor.UUID()).WithContext(r.Context()).Exec(); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not save settings")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "SETTINGS_UPDATE",
		EntityType: "settings", EntityID: settingsKey, Before: before, After: value, IPAddress: httpx.ClientIP(r),
	})
	h.respond(w, value)
}
