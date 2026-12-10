package auth

import (
	"context"
	"errors"
	"net/http"
	"strings"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

type authenticatedUserKey struct{}

// AuthenticatedUser contains the identity and current role of an authenticated account.
type AuthenticatedUser struct {
	UserID   string
	Role     schema.UserRole
	FullName string
	StaffID  string
}

// UUID returns the authenticated user's ID as a UUID (zero UUID if malformed).
func (u AuthenticatedUser) UUID() gocql.UUID {
	id, _ := gocql.ParseUUID(u.UserID)
	return id
}

// Cookie and header names used by the browser dashboard.
const (
	AccessCookieName  = "psbc_access"
	RefreshCookieName = "psbc_refresh"
	// ClientHeader must accompany every state-changing request authenticated by
	// cookie. Browsers cannot send custom headers cross-site without a CORS
	// preflight, which only allow-listed origins pass (CSRF protection).
	ClientHeader = "X-PSBC-Client"
)

func isSafeMethod(method string) bool {
	return method == http.MethodGet || method == http.MethodHead || method == http.MethodOptions
}

// accessToken returns the token from the Authorization header or the cookie.
func accessToken(r *http.Request) (token string, fromCookie bool, ok bool) {
	if header := r.Header.Get("Authorization"); header != "" {
		parts := strings.Fields(header)
		if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") {
			return "", false, false
		}
		return parts[1], false, true
	}
	if cookie, err := r.Cookie(AccessCookieName); err == nil && cookie.Value != "" {
		return cookie.Value, true, true
	}
	return "", false, false
}

// WithAuthenticatedUser returns a context carrying the user, as Authenticate does
// (used by handler tests).
func WithAuthenticatedUser(ctx context.Context, user AuthenticatedUser) context.Context {
	return context.WithValue(ctx, authenticatedUserKey{}, user)
}

// AuthenticatedUserFromContext returns the authenticated principal from a request context.
func AuthenticatedUserFromContext(ctx context.Context) (AuthenticatedUser, bool) {
	user, ok := ctx.Value(authenticatedUserKey{}).(AuthenticatedUser)
	return user, ok
}

// Authenticate validates the access token and revalidates the account against the database.
func (s *Service) Authenticate(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if s == nil || s.tokens == nil || s.repository == nil {
			writeJSON(w, http.StatusInternalServerError, errorResponse{
				Error: "authentication service unavailable",
			})
			return
		}

		rawToken, fromCookie, ok := accessToken(r)
		if !ok {
			writeJSON(w, http.StatusUnauthorized, errorResponse{
				Error: "valid bearer access token required",
			})
			return
		}

		if fromCookie && !isSafeMethod(r.Method) && r.Header.Get(ClientHeader) == "" {
			writeJSON(w, http.StatusForbidden, errorResponse{
				Error: "missing " + ClientHeader + " header",
			})
			return
		}

		claims, err := s.tokens.ValidateAccessToken(rawToken)
		if err != nil {
			writeJSON(w, http.StatusUnauthorized, errorResponse{
				Error: "invalid or expired access token",
			})
			return
		}

		userID, err := gocql.ParseUUID(claims.Subject)
		if err != nil {
			writeJSON(w, http.StatusUnauthorized, errorResponse{
				Error: "invalid access token identity",
			})
			return
		}

		account, err := s.repository.GetUserByID(r.Context(), userID)
		if err != nil {
			if errors.Is(err, ErrUserNotFound) {
				writeJSON(w, http.StatusUnauthorized, errorResponse{
					Error: "account is unavailable",
				})
				return
			}

			writeJSON(w, http.StatusServiceUnavailable, errorResponse{
				Error: "authentication temporarily unavailable",
			})
			return
		}

		if account == nil || account.UserID != userID || !account.IsActive ||
			!isValidRole(account.UserRole) {
			writeJSON(w, http.StatusUnauthorized, errorResponse{
				Error: "account is unavailable",
			})
			return
		}

		// Accounts with a temporary password may only change it (or sign out).
		if account.MustChangePassword && !passwordChangeAllowedPath(r.URL.Path) {
			writeJSON(w, http.StatusForbidden, errorResponse{
				Error: "password change required",
			})
			return
		}

		user := AuthenticatedUser{
			UserID:   account.UserID.String(),
			Role:     account.UserRole,
			FullName: account.FullName,
		}
		if account.StaffID != nil {
			user.StaffID = *account.StaffID
		}

		ctx := context.WithValue(r.Context(), authenticatedUserKey{}, user)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func passwordChangeAllowedPath(path string) bool {
	switch path {
	case "/api/v1/auth/me", "/api/v1/auth/change-password", "/api/v1/auth/logout":
		return true
	default:
		return false
	}
}

// RequireRoles permits requests only when the authenticated user's role is allowed.
// Apply Authenticate before this middleware.
func RequireRoles(allowedRoles ...schema.UserRole) func(http.Handler) http.Handler {
	allowed := make(map[schema.UserRole]struct{}, len(allowedRoles))
	for _, role := range allowedRoles {
		if isValidRole(role) {
			allowed[role] = struct{}{}
		}
	}

	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			user, ok := AuthenticatedUserFromContext(r.Context())
			if !ok {
				writeJSON(w, http.StatusUnauthorized, errorResponse{
					Error: "authentication required",
				})
				return
			}

			if _, permitted := allowed[user.Role]; !permitted {
				writeJSON(w, http.StatusForbidden, errorResponse{
					Error: "insufficient permissions",
				})
				return
			}

			next.ServeHTTP(w, r)
		})
	}
}
