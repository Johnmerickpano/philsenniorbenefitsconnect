package auth

import (
	"errors"
	"net/http"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// StaffHandler serves the Admin-only Staff Access endpoints.
type StaffHandler struct {
	repository *Repository
	audit      *audit.Logger
}

// NewStaffHandler creates the staff management endpoints.
func NewStaffHandler(repository *Repository, auditLog *audit.Logger) *StaffHandler {
	return &StaffHandler{repository: repository, audit: auditLog}
}

// StaffMember is a staff account as listed on the Staff Access page.
type StaffMember struct {
	ProfileResponse
	IsActive    bool       `json:"is_active"`
	LockedUntil *time.Time `json:"locked_until,omitempty"`
	LastLoginAt *time.Time `json:"last_login_at,omitempty"`
	CreatedAt   time.Time  `json:"created_at"`
}

func staffMember(user *schema.User) StaffMember {
	member := StaffMember{
		ProfileResponse: Profile(user), IsActive: user.IsActive,
		LastLoginAt: user.LastLoginAt, CreatedAt: user.CreatedAt,
	}
	if user.LockedUntil != nil && user.LockedUntil.After(time.Now()) {
		member.LockedUntil = user.LockedUntil
	}
	return member
}

func (h *StaffHandler) record(r *http.Request, action string, target *schema.User, before, after any) {
	actor, _ := AuthenticatedUserFromContext(r.Context())
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: action,
		EntityType: "user", EntityID: target.UserID.String(), Before: before, After: after,
		IPAddress: httpx.ClientIP(r),
	})
}

// List handles GET /api/v1/staff.
func (h *StaffHandler) List(w http.ResponseWriter, r *http.Request) {
	users, err := h.repository.ListStaff(r.Context())
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not list staff")
		return
	}
	members := make([]StaffMember, 0, len(users))
	for i := range users {
		members = append(members, staffMember(&users[i]))
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"data": members})
}

type createStaffRequest struct {
	StaffID           string `json:"staff_id"`
	FullName          string `json:"full_name"`
	Email             string `json:"email"`
	Role              string `json:"role"`
	TemporaryPassword string `json:"temporary_password"`
}

// Create handles POST /api/v1/staff. New accounts must change their password at first login.
func (h *StaffHandler) Create(w http.ResponseWriter, r *http.Request) {
	var request createStaffRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	role := schema.UserRole(request.Role)
	if !isStaffRole(role) {
		httpx.Error(w, http.StatusBadRequest, "role must be OSCA_ADMIN or OSCA_STAFF")
		return
	}
	if err := ValidateNewPassword(request.TemporaryPassword, &schema.User{Username: NormalizeStaffID(request.StaffID)}); err != nil {
		httpx.Error(w, http.StatusBadRequest, "temporary "+err.Error())
		return
	}
	hash, err := HashPassword(request.TemporaryPassword)
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	actor, _ := AuthenticatedUserFromContext(r.Context())
	createdBy := actor.UUID()
	user, err := h.repository.CreateStaff(r.Context(), NewStaff{
		StaffID: request.StaffID, Email: request.Email, FullName: request.FullName, Role: role,
		PasswordHash: hash, MustChangePassword: true, CreatedBy: &createdBy,
	})
	switch {
	case errors.Is(err, ErrStaffIDTaken), errors.Is(err, ErrEmailTaken):
		httpx.Error(w, http.StatusConflict, err.Error())
		return
	case errors.Is(err, ErrInvalidStaffID), errors.Is(err, ErrInvalidEmail):
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	case errors.Is(err, ErrInvalidUser):
		httpx.Error(w, http.StatusBadRequest, "full name, staff ID and role are required")
		return
	case err != nil:
		httpx.Error(w, http.StatusInternalServerError, "could not create staff account")
		return
	}
	h.record(r, "STAFF_CREATE", user, nil, map[string]any{
		"staff_id": request.StaffID, "full_name": user.FullName, "role": user.UserRole,
	})
	httpx.JSON(w, http.StatusCreated, staffMember(user))
}

func (h *StaffHandler) loadTarget(w http.ResponseWriter, r *http.Request) (*schema.User, bool) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid staff account ID")
		return nil, false
	}
	user, err := h.repository.GetUserByID(r.Context(), id)
	if err != nil || !isStaffRole(user.UserRole) {
		httpx.Error(w, http.StatusNotFound, "staff account not found")
		return nil, false
	}
	return user, true
}

type updateStaffRequest struct {
	IsActive *bool   `json:"is_active"`
	Role     *string `json:"role"`
}

// Update handles PATCH /api/v1/staff/{id} (activate/deactivate, change role).
func (h *StaffHandler) Update(w http.ResponseWriter, r *http.Request) {
	var request updateStaffRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	target, ok := h.loadTarget(w, r)
	if !ok {
		return
	}
	actor, _ := AuthenticatedUserFromContext(r.Context())
	if target.UserID == actor.UUID() {
		httpx.Error(w, http.StatusBadRequest, "You cannot change your own access. Another OSCA Head account must do it.")
		return
	}

	removesAdmin := IsAdminRole(target.UserRole) && target.IsActive &&
		((request.IsActive != nil && !*request.IsActive) ||
			(request.Role != nil && !IsAdminRole(schema.UserRole(*request.Role))))
	if removesAdmin {
		count, err := h.repository.CountActiveAdmins(r.Context())
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not update staff account")
			return
		}
		if count <= 1 {
			httpx.Error(w, http.StatusConflict, "At least one active OSCA Head account is required.")
			return
		}
	}

	if request.Role != nil && schema.UserRole(*request.Role) != target.UserRole {
		role := schema.UserRole(*request.Role)
		if !isStaffRole(role) {
			httpx.Error(w, http.StatusBadRequest, "role must be OSCA_ADMIN or OSCA_STAFF")
			return
		}
		if err := h.repository.SetRole(r.Context(), target, role); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not change role")
			return
		}
		h.record(r, "STAFF_ROLE_CHANGE", target, map[string]any{"role": target.UserRole}, map[string]any{"role": role})
		target.UserRole = role
	}
	if request.IsActive != nil && *request.IsActive != target.IsActive {
		if err := h.repository.SetActive(r.Context(), target, *request.IsActive); err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not update account status")
			return
		}
		action := "STAFF_DEACTIVATE"
		if *request.IsActive {
			action = "STAFF_ACTIVATE"
		}
		h.record(r, action, target, map[string]any{"is_active": target.IsActive}, map[string]any{"is_active": *request.IsActive})
		target.IsActive = *request.IsActive
	}
	httpx.JSON(w, http.StatusOK, staffMember(target))
}

// staffHasWorkMessage: the account made recorded changes, so it may only be deactivated.
const staffHasWorkMessage = "This account has recorded work in the audit log, so it cannot be deleted. " +
	"Deactivate it instead to keep its history traceable."

// Delete handles DELETE /api/v1/staff/{id}: removes an account created by
// mistake. Accounts that did any recorded work (anything besides signing in
// and out) must be deactivated instead, so the audit log keeps naming them.
func (h *StaffHandler) Delete(w http.ResponseWriter, r *http.Request) {
	target, ok := h.loadTarget(w, r)
	if !ok {
		return
	}
	actor, _ := AuthenticatedUserFromContext(r.Context())
	if target.UserID == actor.UUID() {
		httpx.Error(w, http.StatusBadRequest, "You cannot delete your own account. Another OSCA Head account must do it.")
		return
	}
	if IsAdminRole(target.UserRole) && target.IsActive {
		count, err := h.repository.CountActiveAdmins(r.Context())
		if err != nil {
			httpx.Error(w, http.StatusInternalServerError, "could not delete staff account")
			return
		}
		if count <= 1 {
			httpx.Error(w, http.StatusConflict, "At least one active OSCA Head account is required.")
			return
		}
	}
	worked, err := h.audit.HasRecordedWork(r.Context(), target.UserID)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not check the account's activity")
		return
	}
	if worked {
		httpx.Error(w, http.StatusConflict, staffHasWorkMessage)
		return
	}
	if err := h.repository.DeleteStaff(r.Context(), target); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not delete staff account")
		return
	}
	// The snapshot lets the audit log keep naming this account after it is gone.
	h.record(r, "STAFF_DELETE", target, DeletedStaffSnapshot{
		StaffID: Profile(target).StaffID, FullName: target.FullName, Email: target.Email, Role: target.UserRole,
	}, nil)
	w.WriteHeader(http.StatusNoContent)
}

// DeletedStaffSnapshot is the "before" value of a STAFF_DELETE audit event.
type DeletedStaffSnapshot struct {
	StaffID  string          `json:"staff_id"`
	FullName string          `json:"full_name"`
	Email    *string         `json:"email,omitempty"`
	Role     schema.UserRole `json:"role"`
}

type resetPasswordRequest struct {
	TemporaryPassword string `json:"temporary_password"`
}

// ResetPassword handles POST /api/v1/staff/{id}/reset-password.
func (h *StaffHandler) ResetPassword(w http.ResponseWriter, r *http.Request) {
	var request resetPasswordRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	target, ok := h.loadTarget(w, r)
	if !ok {
		return
	}
	if err := ValidateNewPassword(request.TemporaryPassword, target); err != nil {
		httpx.Error(w, http.StatusBadRequest, "temporary "+err.Error())
		return
	}
	hash, err := HashPassword(request.TemporaryPassword)
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := h.repository.SetTemporaryPassword(r.Context(), target.UserID, hash); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not reset password")
		return
	}
	h.record(r, "STAFF_PASSWORD_RESET", target, nil, nil)
	w.WriteHeader(http.StatusNoContent)
}
