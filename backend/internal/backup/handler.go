package backup

import (
	"context"
	"encoding/json"
	"errors"

	"io"
	"log"
	"net/http"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// Audit actions.
const (
	ActionExport  = "BACKUP_EXPORT"
	ActionRestore = "BACKUP_RESTORE"

	// RestoreConfirmation must be sent with a restore, so it cannot start by accident.
	RestoreConfirmation = "RESTORE"

	maxRestoreBytes = 50 << 20
	lastBackupKey   = "last_backup"
	lastRestoreKey  = "last_restore"
	longRequest     = 15 * time.Minute
)

// Event is the last backup or restore, as shown on the dashboard.
type Event struct {
	At      time.Time `json:"at"`
	ByName  string    `json:"by_name"`
	ByStaff string    `json:"by_staff_id,omitempty"`
	File    string    `json:"file_name,omitempty"`
	Tables  int       `json:"tables"`
	Rows    int64     `json:"rows"`
}

// Handler serves the backup endpoints.
type Handler struct {
	session  *gocql.Session
	keyspace string
	audit    *audit.Logger
	now      func() time.Time
}

// NewHandler creates the backup endpoints.
func NewHandler(session *gocql.Session, keyspace string, auditLog *audit.Logger) *Handler {
	return &Handler{session: session, keyspace: keyspace, audit: auditLog, now: time.Now}
}

func extendDeadlines(w http.ResponseWriter) {
	rc := http.NewResponseController(w)
	_ = rc.SetReadDeadline(time.Now().Add(longRequest))
	_ = rc.SetWriteDeadline(time.Now().Add(longRequest))
}

func (h *Handler) record(r *http.Request, user auth.AuthenticatedUser, action string, result schema.AuditResult,
	after any) {
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: user.UUID(), ActorRole: string(user.Role), Action: action, EntityType: "backup",
		EntityID: "database", Result: result, After: after, IPAddress: httpx.ClientIP(r),
	})
}

func (h *Handler) saveEvent(ctx context.Context, key string, user auth.AuthenticatedUser, e Event) {
	data, _ := json.Marshal(e)
	if err := h.session.Query(`INSERT INTO app_settings (setting_key, setting_value, updated_at, updated_by)
 VALUES (?, ?, ?, ?)`, key, string(data), e.At, user.UUID()).WithContext(ctx).Exec(); err != nil {
		log.Printf("save %s: %v", key, err)
	}
}

func (h *Handler) loadEvent(ctx context.Context, key string) (*Event, error) {
	var raw string
	err := h.session.Query(`SELECT setting_value FROM app_settings WHERE setting_key = ?`, key).
		WithContext(ctx).Scan(&raw)
	if errors.Is(err, gocql.ErrNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var e Event
	if json.Unmarshal([]byte(raw), &e) != nil {
		return nil, nil
	}
	return &e, nil
}

// LastBackup returns the most recent backup, or nil if none was made.
func (h *Handler) LastBackup(ctx context.Context) (*Event, error) {
	return h.loadEvent(ctx, lastBackupKey)
}

// Export handles GET /api/v1/backup/export (administrators): every table
// except secrets and short-lived data, in one .xlsx file.
func (h *Handler) Export(w http.ResponseWriter, r *http.Request) {
	user, ok := auth.AuthenticatedUserFromContext(r.Context())
	if !ok {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return
	}
	extendDeadlines(w)
	ctx, cancel := context.WithTimeout(r.Context(), longRequest)
	defer cancel()

	now := h.now()
	tables, err := loadTables(ctx, h.session, h.keyspace)
	if err != nil {
		log.Printf("backup export: %v", err)
		h.record(r, user, ActionExport, schema.AuditFailed, map[string]string{"error": "could not read the table list"})
		httpx.Error(w, http.StatusInternalServerError, "The backup could not be made. Please try again.")
		return
	}
	book, summary, err := writeWorkbook(ctx, h.session, backupTables(tables), now)
	if err != nil {
		log.Printf("backup export: %v", err)
		h.record(r, user, ActionExport, schema.AuditFailed, map[string]string{"error": "could not read the data"})
		httpx.Error(w, http.StatusInternalServerError, "The backup could not be made. Please try again.")
		return
	}
	defer book.Close()

	name := "PSBC-backup-" + now.In(audit.Manila).Format("2006-01-02-1504") + ".xlsx"
	w.Header().Set("Content-Type", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	w.Header().Set("Content-Disposition", `attachment; filename="`+name+`"`)
	w.Header().Set("Cache-Control", "no-store")
	if err := book.Write(w); err != nil {
		log.Printf("backup export write: %v", err)
		h.record(r, user, ActionExport, schema.AuditFailed, map[string]string{"error": "download interrupted"})
		return
	}
	event := Event{At: now.UTC(), ByName: user.FullName, ByStaff: user.StaffID, File: name,
		Tables: summary.Tables, Rows: summary.Rows}
	h.saveEvent(context.WithoutCancel(r.Context()), lastBackupKey, user, event)
	h.record(r, user, ActionExport, schema.AuditSuccess, event)
}

// Restore handles POST /api/v1/backup/restore (administrators), multipart
// fields "file" (.xlsx made by Export) and "confirm" (must be "RESTORE").
// Only missing rows are added; nothing already in the database is changed.
func (h *Handler) Restore(w http.ResponseWriter, r *http.Request) {
	user, ok := auth.AuthenticatedUserFromContext(r.Context())
	if !ok {
		httpx.Error(w, http.StatusUnauthorized, "authentication required")
		return
	}
	extendDeadlines(w)
	r.Body = http.MaxBytesReader(w, r.Body, maxRestoreBytes+1<<20)
	if err := r.ParseMultipartForm(8 << 20); err != nil {
		httpx.Error(w, http.StatusRequestEntityTooLarge, "The backup file must be an .xlsx file of at most 50 MB.")
		return
	}
	defer func() {
		if r.MultipartForm != nil {
			_ = r.MultipartForm.RemoveAll()
		}
	}()
	if strings.TrimSpace(r.FormValue("confirm")) != RestoreConfirmation {
		httpx.Error(w, http.StatusBadRequest, `Type RESTORE to confirm the restore.`)
		return
	}
	file, header, err := r.FormFile("file")
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "Choose the backup .xlsx file to restore.")
		return
	}
	defer file.Close()
	name := filepath.Base(header.Filename)
	if !strings.EqualFold(filepath.Ext(name), ".xlsx") {
		httpx.Error(w, http.StatusBadRequest, "Choose the backup .xlsx file made with \"Export full backup\".")
		return
	}
	data, err := io.ReadAll(io.LimitReader(file, maxRestoreBytes+1))
	if err != nil || len(data) > maxRestoreBytes {
		httpx.Error(w, http.StatusRequestEntityTooLarge, "The backup file must be at most 50 MB.")
		return
	}

	parsed, err := openBackup(data)
	if err != nil {
		h.record(r, user, ActionRestore, schema.AuditFailed, map[string]string{"file_name": name, "error": err.Error()})
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	defer parsed.book.Close()

	ctx, cancel := context.WithTimeout(r.Context(), longRequest)
	defer cancel()
	tables, err := loadTables(ctx, h.session, h.keyspace)
	if err != nil {
		log.Printf("backup restore: %v", err)
		httpx.Error(w, http.StatusInternalServerError, "The restore could not start. Please try again.")
		return
	}
	result, err := restore(ctx, h.session, tables, parsed)
	if err != nil {
		log.Printf("backup restore: %v", err)
		h.record(r, user, ActionRestore, schema.AuditFailed, map[string]string{"file_name": name,
			"error": "stopped before finishing"})
		httpx.Error(w, http.StatusInternalServerError,
			"The restore stopped before finishing. Rows already added are kept; run it again to add the rest.")
		return
	}
	summary := map[string]any{
		"file_name": name, "backup_created_at": result.CreatedAt, "inserted": result.Inserted,
		"already_present": result.Existing, "skipped_conflict": result.Conflict, "invalid": result.Invalid,
	}
	if len(result.Problems) > 0 {
		summary["problems"] = result.Problems
	}
	h.record(r, user, ActionRestore, schema.AuditSuccess, summary)
	h.saveEvent(context.WithoutCancel(r.Context()), lastRestoreKey, user, Event{
		At: h.now().UTC(), ByName: user.FullName, ByStaff: user.StaffID, File: name,
		Tables: len(result.Tables), Rows: result.Inserted,
	})
	httpx.JSON(w, http.StatusOK, result)
}

// Status handles GET /api/v1/backup/status (administrators).
func (h *Handler) Status(w http.ResponseWriter, r *http.Request) {
	last, err := h.loadEvent(r.Context(), lastBackupKey)
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Backup status is unavailable right now.")
		return
	}
	restored, err := h.loadEvent(r.Context(), lastRestoreKey)
	if err != nil {
		httpx.Error(w, http.StatusServiceUnavailable, "Backup status is unavailable right now.")
		return
	}
	excluded := make([]string, 0, len(skippedTables))
	seen := map[string]bool{}
	for _, reason := range skippedTables {
		if !seen[reason] {
			seen[reason] = true
			excluded = append(excluded, reason)
		}
	}
	sort.Strings(excluded)
	httpx.JSON(w, http.StatusOK, map[string]any{
		"last_backup": last, "last_restore": restored, "left_out": excluded,
		"max_restore_mb": maxRestoreBytes >> 20,
	})
}
