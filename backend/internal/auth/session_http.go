package auth

import (
	"errors"
	"log"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// MinPasswordLength applies to passwords chosen by staff.
const MinPasswordLength = 10

// SessionHandler serves the cookie-based staff session endpoints.
type SessionHandler struct {
	service      *Service
	repository   *Repository
	audit        *audit.Logger
	cookieSecure bool
}

// NewSessionHandler creates the session endpoints.
func NewSessionHandler(service *Service, repository *Repository, auditLog *audit.Logger, cookieSecure bool) *SessionHandler {
	return &SessionHandler{service: service, repository: repository, audit: auditLog, cookieSecure: cookieSecure}
}

// ProfileResponse is the signed-in staff member as shown in the dashboard header.
type ProfileResponse struct {
	UserID             string  `json:"user_id"`
	FullName           string  `json:"full_name"`
	FirstName          string  `json:"first_name"`
	StaffID            string  `json:"staff_id"`
	Email              *string `json:"email,omitempty"`
	Role               string  `json:"role"`
	RoleLabel          string  `json:"role_label"`
	IsAdmin            bool    `json:"is_admin"`
	MustChangePassword bool    `json:"must_change_password"`
	// Shown on the user's own profile page.
	LastLoginAt *time.Time `json:"last_login_at,omitempty"`
	CreatedAt   *time.Time `json:"created_at,omitempty"`
}

// Profile builds the dashboard profile of a user.
func Profile(user *schema.User) ProfileResponse {
	staffID := user.Username
	if user.StaffID != nil {
		staffID = *user.StaffID
	}
	firstName := user.FullName
	if fields := strings.Fields(user.FullName); len(fields) > 0 {
		firstName = fields[0]
	}
	return ProfileResponse{
		UserID:             user.UserID.String(),
		FullName:           user.FullName,
		FirstName:          firstName,
		StaffID:            staffID,
		Email:              user.Email,
		Role:               string(user.UserRole),
		RoleLabel:          RoleLabel(user.UserRole),
		IsAdmin:            IsAdminRole(user.UserRole),
		MustChangePassword: user.MustChangePassword,
		LastLoginAt:        user.LastLoginAt,
		CreatedAt:          nonZeroTime(user.CreatedAt),
	}
}

func nonZeroTime(t time.Time) *time.Time {
	if t.IsZero() {
		return nil
	}
	return &t
}

// PasswordChangeAdminOnlyMessage: a Records Officer may not change their own password
// (except the temporary one after a reset); an administrator resets it.
const PasswordChangeAdminOnlyMessage = "Only an administrator can change your password. Ask an administrator to reset it in Staff Access."

// rememberCookieName marks a "Keep me signed in on this office device" session,
// so token refreshes keep the cookies persistent.
const rememberCookieName = "psbc_remember"

// setCookies stores the tokens. remember=false issues browser-session cookies
// (no expiry: they are discarded when the browser closes); remember=true keeps
// them until the refresh token expires.
func (h *SessionHandler) setCookies(w http.ResponseWriter, result *LoginResult, remember bool) {
	expires := func(t time.Time) time.Time {
		if remember {
			return t
		}
		return time.Time{}
	}
	http.SetCookie(w, &http.Cookie{
		Name: AccessCookieName, Value: result.AccessToken, Path: "/api",
		Expires: expires(result.AccessExpiresAt), HttpOnly: true, Secure: h.cookieSecure, SameSite: http.SameSiteStrictMode,
	})
	http.SetCookie(w, &http.Cookie{
		Name: RefreshCookieName, Value: result.RefreshToken, Path: "/api/v1/auth",
		Expires: expires(result.RefreshExpiresAt), HttpOnly: true, Secure: h.cookieSecure, SameSite: http.SameSiteStrictMode,
	})
	if remember {
		http.SetCookie(w, &http.Cookie{
			Name: rememberCookieName, Value: "1", Path: "/api/v1/auth",
			Expires: result.RefreshExpiresAt, HttpOnly: true, Secure: h.cookieSecure, SameSite: http.SameSiteStrictMode,
		})
	}
}

func (h *SessionHandler) clearCookies(w http.ResponseWriter) {
	for _, c := range []struct{ name, path string }{
		{AccessCookieName, "/api"}, {RefreshCookieName, "/api/v1/auth"}, {rememberCookieName, "/api/v1/auth"},
	} {
		http.SetCookie(w, &http.Cookie{
			Name: c.name, Value: "", Path: c.path, MaxAge: -1, Expires: time.Unix(0, 0),
			HttpOnly: true, Secure: h.cookieSecure, SameSite: http.SameSiteStrictMode,
		})
	}
}

type staffLoginRequest struct {
	Username string `json:"username"` // staff ID or e-mail
	Password string `json:"password"`
	// "Keep me signed in on this office device".
	Remember bool `json:"remember"`
}

// Login handles POST /api/v1/auth/login. Browser clients (X-PSBC-Client header)
// receive httpOnly cookies only; other API clients also receive the tokens.
func (h *SessionHandler) Login(w http.ResponseWriter, r *http.Request) {
	var request staffLoginRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	identifier := strings.TrimSpace(request.Username)
	if identifier == "" || request.Password == "" {
		httpx.Error(w, http.StatusBadRequest, "staff ID or email and password are required")
		return
	}
	if utf8.RuneCountInString(identifier) > 254 {
		httpx.Error(w, http.StatusBadRequest, "staff ID or email is too long")
		return
	}

	ip := httpx.ClientIP(r)
	result, err := h.service.Login(r.Context(), identifier, request.Password)
	if err == nil && !isStaffRole(result.User.UserRole) {
		// Citizen/representative accounts cannot use the OSCA dashboard.
		err = ErrInvalidCredentials
	}
	if err != nil {
		h.recordFailedLogin(r, identifier, ip, err)
		switch {
		case errors.Is(err, ErrInvalidCredentials):
			httpx.Error(w, http.StatusUnauthorized, "Incorrect staff ID, email or password.")
		case errors.Is(err, ErrAccountLocked):
			httpx.Error(w, http.StatusLocked, "Too many failed attempts. This account is temporarily locked; try again later or contact your OSCA administrator.")
		case errors.Is(err, ErrAccountInactive):
			httpx.Error(w, http.StatusForbidden, "This account has been deactivated. Contact your OSCA administrator.")
		default:
			log.Printf("staff login failed: %v", err)
			httpx.Error(w, http.StatusInternalServerError, "Sign-in could not be completed. Please try again.")
		}
		return
	}

	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: result.User.UserID, ActorRole: string(result.User.UserRole),
		Action: audit.ActionLoginSuccess, EntityType: "user", EntityID: result.User.UserID.String(),
		Result: schema.AuditSuccess, IPAddress: ip,
	})

	h.setCookies(w, result, request.Remember)
	response := map[string]any{"user": Profile(result.User)}
	if r.Header.Get(ClientHeader) == "" {
		response["access_token"] = result.AccessToken
		response["refresh_token"] = result.RefreshToken
		response["token_type"] = result.TokenType
		response["access_expires_at"] = result.AccessExpiresAt
		response["refresh_expires_at"] = result.RefreshExpiresAt
	}
	httpx.JSON(w, http.StatusOK, response)
}

func (h *SessionHandler) recordFailedLogin(r *http.Request, identifier, ip string, cause error) {
	event := audit.Event{
		Action: audit.ActionLoginFailed, EntityType: "login", EntityID: strings.ToLower(identifier),
		Result: schema.AuditFailed, IPAddress: ip,
	}
	reason := "invalid_credentials"
	switch {
	case errors.Is(cause, ErrAccountLocked):
		reason, event.Result = "account_locked", schema.AuditDenied
	case errors.Is(cause, ErrAccountInactive):
		reason, event.Result = "account_inactive", schema.AuditDenied
	case !errors.Is(cause, ErrInvalidCredentials):
		reason = "server_error"
	}
	event.After = map[string]string{"reason": reason}
	// Attribute the attempt to the account when the identifier exists.
	if user, err := h.repository.GetUserByUsername(r.Context(), identifier); err == nil {
		event.ActorID, event.ActorRole = user.UserID, string(user.UserRole)
		event.EntityType, event.EntityID = "user", user.UserID.String()
	}
	h.audit.MustRecord(r.Context(), event)
}

// Refresh handles POST /api/v1/auth/refresh using the refresh cookie (or a JSON body).
func (h *SessionHandler) Refresh(w http.ResponseWriter, r *http.Request) {
	raw := ""
	if cookie, err := r.Cookie(RefreshCookieName); err == nil {
		raw = cookie.Value
	}
	if raw == "" && r.ContentLength > 0 {
		var body refreshRequest
		if err := httpx.Decode(w, r, &body); err != nil {
			httpx.Error(w, http.StatusBadRequest, err.Error())
			return
		}
		raw = strings.TrimSpace(body.RefreshToken)
	}
	if raw == "" {
		httpx.Error(w, http.StatusUnauthorized, "session expired")
		return
	}

	result, err := h.service.Refresh(r.Context(), raw)
	if err != nil {
		h.clearCookies(w)
		if errors.Is(err, ErrInvalidToken) || errors.Is(err, ErrAccountInactive) {
			httpx.Error(w, http.StatusUnauthorized, "session expired")
			return
		}
		log.Printf("session refresh failed: %v", err)
		httpx.Error(w, http.StatusInternalServerError, "session could not be refreshed")
		return
	}
	_, rememberErr := r.Cookie(rememberCookieName)
	h.setCookies(w, result, rememberErr == nil)
	httpx.JSON(w, http.StatusOK, map[string]any{"user": Profile(result.User)})
}

// Logout handles POST /api/v1/auth/logout. It works even when the access
// token has expired: the user is identified through the refresh cookie.
// The cookies are always cleared.
func (h *SessionHandler) Logout(w http.ResponseWriter, r *http.Request) {
	if r.Header.Get(ClientHeader) == "" && r.Header.Get("Authorization") == "" {
		httpx.Error(w, http.StatusForbidden, "missing "+ClientHeader+" header")
		return
	}

	var (
		actorID   gocql.UUID
		actorRole string
	)
	if cookie, err := r.Cookie(RefreshCookieName); err == nil && cookie.Value != "" {
		hash := h.service.tokens.HashRefreshToken(cookie.Value)
		if token, err := h.repository.GetRefreshToken(r.Context(), hash); err == nil {
			actorID = token.UserID
			if user, err := h.repository.GetUserByID(r.Context(), token.UserID); err == nil {
				actorRole = string(user.UserRole)
			}
		}
		_ = h.repository.RevokeRefreshToken(r.Context(), hash)
	}
	if actorID != (gocql.UUID{}) {
		h.audit.MustRecord(r.Context(), audit.Event{
			ActorID: actorID, ActorRole: actorRole, Action: audit.ActionLogout,
			EntityType: "user", EntityID: actorID.String(), IPAddress: httpx.ClientIP(r),
		})
	}
	h.clearCookies(w)
	w.WriteHeader(http.StatusNoContent)
}

// Me handles GET /api/v1/auth/me.
func (h *SessionHandler) Me(w http.ResponseWriter, r *http.Request) {
	current, ok := AuthenticatedUserFromContext(r.Context())
	if !ok {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return
	}
	user, err := h.repository.GetUserByID(r.Context(), current.UUID())
	if err != nil {
		httpx.Error(w, http.StatusUnauthorized, "account is unavailable")
		return
	}
	httpx.JSON(w, http.StatusOK, Profile(user))
}

type changePasswordRequest struct {
	CurrentPassword string `json:"current_password"`
	NewPassword     string `json:"new_password"`
}

// ValidateNewPassword enforces the staff password policy.
func ValidateNewPassword(password string, user *schema.User) error {
	if utf8.RuneCountInString(password) < MinPasswordLength {
		return errors.New("password must be at least 10 characters")
	}
	if len([]byte(password)) > 72 {
		return errors.New("password must be at most 72 bytes")
	}
	lower := strings.ToLower(password)
	if user != nil && (strings.Contains(lower, strings.ToLower(user.Username)) ||
		(user.StaffID != nil && strings.Contains(lower, strings.ToLower(*user.StaffID)))) {
		return errors.New("password must not contain your staff ID")
	}
	return nil
}

// ChangePassword handles POST /api/v1/auth/change-password.
func (h *SessionHandler) ChangePassword(w http.ResponseWriter, r *http.Request) {
	current, ok := AuthenticatedUserFromContext(r.Context())
	if !ok {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return
	}
	var request changePasswordRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	user, err := h.repository.GetUserByID(r.Context(), current.UUID())
	if err != nil {
		httpx.Error(w, http.StatusUnauthorized, "account is unavailable")
		return
	}
	// Only administrators change their own password at will. Records Officers ask
	// an administrator (Staff Access > Reset password); after a reset they still
	// choose their own password at the next sign-in (MustChangePassword), so the
	// administrator never knows it.
	if !IsAdminRole(user.UserRole) && !user.MustChangePassword {
		httpx.Error(w, http.StatusForbidden, PasswordChangeAdminOnlyMessage)
		return
	}
	if !VerifyPassword(request.CurrentPassword, user.PasswordHash) {
		httpx.Error(w, http.StatusBadRequest, "Current password is incorrect.")
		return
	}
	if request.NewPassword == request.CurrentPassword {
		httpx.Error(w, http.StatusBadRequest, "New password must be different from the current one.")
		return
	}
	if err := ValidateNewPassword(request.NewPassword, user); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	hash, err := HashPassword(request.NewPassword)
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := h.repository.UpdatePassword(r.Context(), user.UserID, hash); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "password could not be changed")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: user.UserID, ActorRole: string(user.UserRole), Action: audit.ActionPasswordChange,
		EntityType: "user", EntityID: user.UserID.String(), IPAddress: httpx.ClientIP(r),
	})
	// A changed password ends every session (another device may know the old
	// password), then this browser gets a fresh session so the user stays signed in.
	if err := h.repository.RevokeAllSessions(r.Context(), user.UserID); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "password changed, but other sessions could not be signed out; sign in again")
		return
	}
	user.MustChangePassword = false
	result, err := h.service.IssueSession(r.Context(), user)
	if err != nil {
		h.clearCookies(w)
		httpx.Error(w, http.StatusInternalServerError, "password changed; please sign in again")
		return
	}
	_, remember := r.Cookie(rememberCookieName)
	h.setCookies(w, result, remember == nil)
	httpx.JSON(w, http.StatusOK, Profile(user))
}
