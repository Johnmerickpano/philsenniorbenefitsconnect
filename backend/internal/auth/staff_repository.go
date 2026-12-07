package auth

import (
	"context"
	"errors"
	"fmt"
	"regexp"
	"sort"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

var (
	ErrStaffIDTaken   = errors.New("staff ID already exists")
	ErrEmailTaken     = errors.New("email already exists")
	ErrInvalidStaffID = errors.New("staff ID must look like OSCA-0142 (letters, digits and dashes)")
	ErrInvalidEmail   = errors.New("invalid email address")
)

var (
	staffIDPattern = regexp.MustCompile(`^[A-Z0-9][A-Z0-9-]{2,31}$`)
	emailPattern   = regexp.MustCompile(`^[^@\s]+@[^@\s]+\.[^@\s]+$`)
)

// StaffRoles are the roles that may use the OSCA dashboard.
var StaffRoles = []schema.UserRole{schema.RoleSuperAdmin, schema.RoleOSCAAdmin, schema.RoleOSCAStaff}

// IsAdminRole reports whether the role is an administrator (Staff Access, Settings).
func IsAdminRole(role schema.UserRole) bool {
	return role == schema.RoleSuperAdmin || role == schema.RoleOSCAAdmin
}

// IsStaffRole reports whether the role may use the OSCA dashboard.
func IsStaffRole(role schema.UserRole) bool { return isStaffRole(role) }

// RoleLabel is the human-readable role shown in the dashboard header.
func RoleLabel(role schema.UserRole) string {
	switch role {
	case schema.RoleSuperAdmin, schema.RoleOSCAAdmin:
		return "OSCA Head"
	case schema.RoleOSCAStaff:
		return "Administrative Staff"
	default:
		return string(role)
	}
}

// NormalizeStaffID upper-cases and trims a staff ID.
func NormalizeStaffID(value string) string { return strings.ToUpper(strings.TrimSpace(value)) }

// NormalizeEmail lower-cases and trims an e-mail address.
func NormalizeEmail(value string) string { return strings.ToLower(strings.TrimSpace(value)) }

// resolveStaffLogin maps a staff ID or e-mail to a user ID.
func (r *Repository) resolveStaffLogin(ctx context.Context, identifier string) (gocql.UUID, bool, error) {
	var (
		query string
		key   string
	)
	if strings.Contains(identifier, "@") {
		query, key = `SELECT user_id FROM users_by_email WHERE email = ?`, NormalizeEmail(identifier)
	} else {
		query, key = `SELECT user_id FROM users_by_staff_id WHERE staff_id = ?`, NormalizeStaffID(identifier)
	}

	var userID gocql.UUID
	err := r.session.Query(query, key).WithContext(ctx).Scan(&userID)
	if errors.Is(err, gocql.ErrNotFound) {
		return gocql.UUID{}, false, nil
	}
	if err != nil {
		return gocql.UUID{}, false, fmt.Errorf("resolve staff login: %w", err)
	}
	return userID, true, nil
}

// NewStaff describes a staff account to create.
type NewStaff struct {
	StaffID            string
	Email              string
	FullName           string
	Role               schema.UserRole
	PasswordHash       string
	MustChangePassword bool
	CreatedBy          *gocql.UUID
}

// CreateStaff reserves the staff ID and e-mail (LWT) and creates the account.
// The staff ID doubles as the username.
func (r *Repository) CreateStaff(ctx context.Context, input NewStaff) (*schema.User, error) {
	if r == nil || r.session == nil {
		return nil, errors.New("authentication repository is not initialized")
	}

	staffID := NormalizeStaffID(input.StaffID)
	email := NormalizeEmail(input.Email)
	fullName := strings.TrimSpace(input.FullName)

	if !staffIDPattern.MatchString(staffID) {
		return nil, ErrInvalidStaffID
	}
	if email != "" && !emailPattern.MatchString(email) {
		return nil, ErrInvalidEmail
	}
	if fullName == "" || !isStaffRole(input.Role) || input.PasswordHash == "" {
		return nil, ErrInvalidUser
	}

	now := time.Now().UTC()
	user := &schema.User{
		UserID:             gocql.TimeUUID(),
		Username:           staffID,
		StaffID:            &staffID,
		PasswordHash:       input.PasswordHash,
		UserRole:           input.Role,
		FullName:           fullName,
		IsActive:           true,
		MustChangePassword: input.MustChangePassword,
		CreatedAt:          now,
		CreatedBy:          input.CreatedBy,
	}
	if email != "" {
		user.Email = &email
	}

	applied, err := r.session.Query(
		`INSERT INTO users_by_staff_id (staff_id, user_id, created_at) VALUES (?, ?, ?) IF NOT EXISTS`,
		staffID, user.UserID, now,
	).WithContext(ctx).MapScanCAS(map[string]interface{}{})
	if err != nil {
		return nil, fmt.Errorf("reserve staff ID: %w", err)
	}
	if !applied {
		return nil, ErrStaffIDTaken
	}
	releaseStaffID := func() {
		_ = r.session.Query(`DELETE FROM users_by_staff_id WHERE staff_id = ? IF user_id = ?`,
			staffID, user.UserID).WithContext(ctx).Exec()
	}

	if email != "" {
		applied, err = r.session.Query(
			`INSERT INTO users_by_email (email, user_id, created_at) VALUES (?, ?, ?) IF NOT EXISTS`,
			email, user.UserID, now,
		).WithContext(ctx).MapScanCAS(map[string]interface{}{})
		if err != nil || !applied {
			releaseStaffID()
			if err != nil {
				return nil, fmt.Errorf("reserve email: %w", err)
			}
			return nil, ErrEmailTaken
		}
	}
	releaseEmail := func() {
		if email != "" {
			_ = r.session.Query(`DELETE FROM users_by_email WHERE email = ? IF user_id = ?`,
				email, user.UserID).WithContext(ctx).Exec()
		}
	}

	if err := r.CreateUser(ctx, user); err != nil {
		releaseEmail()
		releaseStaffID()
		if errors.Is(err, ErrUsernameTaken) {
			return nil, ErrStaffIDTaken
		}
		return nil, err
	}
	return user, nil
}

// ListStaff returns all dashboard accounts sorted by name.
func (r *Repository) ListStaff(ctx context.Context) ([]schema.User, error) {
	if r == nil || r.session == nil {
		return nil, errors.New("authentication repository is not initialized")
	}
	var users []schema.User
	for _, role := range StaffRoles {
		iter := r.session.Query(`SELECT user_id FROM staff_by_role WHERE user_role = ?`, string(role)).
			WithContext(ctx).Iter()
		var id gocql.UUID
		var ids []gocql.UUID
		for iter.Scan(&id) {
			ids = append(ids, id)
		}
		if err := iter.Close(); err != nil {
			return nil, fmt.Errorf("list staff: %w", err)
		}
		for _, userID := range ids {
			user, err := r.GetUserByID(ctx, userID)
			if errors.Is(err, ErrUserNotFound) {
				continue
			}
			if err != nil {
				return nil, err
			}
			users = append(users, *user)
		}
	}
	sort.Slice(users, func(i, j int) bool {
		return strings.ToLower(users[i].FullName) < strings.ToLower(users[j].FullName)
	})
	return users, nil
}

// CountActiveAdmins counts active administrator accounts.
func (r *Repository) CountActiveAdmins(ctx context.Context) (int, error) {
	staff, err := r.ListStaff(ctx)
	if err != nil {
		return 0, err
	}
	count := 0
	for _, user := range staff {
		if user.IsActive && IsAdminRole(user.UserRole) {
			count++
		}
	}
	return count, nil
}

// SetActive activates or deactivates an account. Deactivation also revokes sessions.
func (r *Repository) SetActive(ctx context.Context, user *schema.User, active bool) error {
	now := time.Now().UTC()
	batch := r.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`UPDATE users_by_id SET is_active = ?, updated_at = ? WHERE user_id = ?`, active, now, user.UserID)
	batch.Query(`UPDATE staff_by_role SET is_active = ? WHERE user_role = ? AND user_id = ?`,
		active, string(user.UserRole), user.UserID)
	if err := r.session.ExecuteBatch(batch); err != nil {
		return fmt.Errorf("set account active: %w", err)
	}
	if !active {
		return r.RevokeAllSessions(ctx, user.UserID)
	}
	return nil
}

// SetRole moves the account to another staff role.
func (r *Repository) SetRole(ctx context.Context, user *schema.User, role schema.UserRole) error {
	if !isStaffRole(role) {
		return ErrInvalidUser
	}
	now := time.Now().UTC()
	batch := r.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`UPDATE users_by_id SET user_role = ?, updated_at = ? WHERE user_id = ?`, string(role), now, user.UserID)
	batch.Query(`DELETE FROM staff_by_role WHERE user_role = ? AND user_id = ?`, string(user.UserRole), user.UserID)
	batch.Query(`INSERT INTO staff_by_role (user_role, user_id, username, full_name, is_active, staff_id, email)
 VALUES (?, ?, ?, ?, ?, ?, ?)`, string(role), user.UserID, user.Username, user.FullName, user.IsActive, user.StaffID, user.Email)
	if err := r.session.ExecuteBatch(batch); err != nil {
		return fmt.Errorf("set account role: %w", err)
	}
	// Force a fresh login so the new role takes effect everywhere.
	return r.RevokeAllSessions(ctx, user.UserID)
}

// SetTemporaryPassword stores a new hash and requires a change at next login.
func (r *Repository) SetTemporaryPassword(ctx context.Context, userID gocql.UUID, passwordHash string) error {
	err := r.session.Query(`UPDATE users_by_id SET password_hash = ?, must_change_password = true,
 failed_login_count = 0, locked_until = null, updated_at = ? WHERE user_id = ?`,
		passwordHash, time.Now().UTC(), userID).WithContext(ctx).Exec()
	if err != nil {
		return fmt.Errorf("set temporary password: %w", err)
	}
	return r.RevokeAllSessions(ctx, userID)
}

// DeleteStaff permanently removes a staff account: its sessions, the account
// row, the staff listing and the username, staff ID and e-mail reservations
// (so they can be used again). Audit events that mention it are kept.
func (r *Repository) DeleteStaff(ctx context.Context, user *schema.User) error {
	if r == nil || r.session == nil {
		return errors.New("authentication repository is not initialized")
	}
	if err := r.RevokeAllSessions(ctx, user.UserID); err != nil {
		return err
	}
	batch := r.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`DELETE FROM staff_by_role WHERE user_role = ? AND user_id = ?`, string(user.UserRole), user.UserID)
	batch.Query(`DELETE FROM users_by_id WHERE user_id = ?`, user.UserID)
	batch.Query(`DELETE FROM refresh_tokens_by_user WHERE user_id = ?`, user.UserID)
	if err := r.session.ExecuteBatch(batch); err != nil {
		return fmt.Errorf("delete staff account: %w", err)
	}
	// Release the unique reservations, but only if they still point at this account.
	release := []struct{ query, key string }{
		{`DELETE FROM users_by_username WHERE username = ? IF user_id = ?`, user.Username},
	}
	if user.StaffID != nil && *user.StaffID != "" {
		release = append(release, struct{ query, key string }{
			`DELETE FROM users_by_staff_id WHERE staff_id = ? IF user_id = ?`, *user.StaffID})
	}
	if user.Email != nil && *user.Email != "" {
		release = append(release, struct{ query, key string }{
			`DELETE FROM users_by_email WHERE email = ? IF user_id = ?`, *user.Email})
	}
	for _, q := range release {
		if _, err := r.session.Query(q.query, q.key, user.UserID).WithContext(ctx).
			MapScanCAS(map[string]interface{}{}); err != nil {
			return fmt.Errorf("release staff reservation: %w", err)
		}
	}
	return nil
}

// RevokeAllSessions revokes every refresh token of the user.
func (r *Repository) RevokeAllSessions(ctx context.Context, userID gocql.UUID) error {
	iter := r.session.Query(`SELECT token_hash FROM refresh_tokens_by_user WHERE user_id = ?`, userID).
		WithContext(ctx).Iter()
	var hash string
	var hashes []string
	for iter.Scan(&hash) {
		hashes = append(hashes, hash)
	}
	if err := iter.Close(); err != nil {
		return fmt.Errorf("list sessions: %w", err)
	}
	for _, tokenHash := range hashes {
		if err := r.RevokeRefreshToken(ctx, tokenHash); err != nil && !errors.Is(err, ErrInvalidToken) {
			return err
		}
	}
	return nil
}
