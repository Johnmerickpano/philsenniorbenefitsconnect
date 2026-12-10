package proxy

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/gocql/gocql"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
)

// Limits of the documents uploaded with an online request.
const (
	MaxFileBytes       = 5 << 20 // per file (the app shrinks photos first)
	MaxFilesPerDoc     = 3       // per requirement, not counting rejected files
	MaxFilesPerRequest = 30      // every upload of one request, rejected ones included
	fileChunkBytes     = 256 << 10
)

// Review of one uploaded file.
const (
	FileUploaded = "UPLOADED" // waiting for staff
	FileAccepted = "ACCEPTED"
	FileRejected = "REJECTED" // a new upload is needed (see the note)
)

// Requirement is one item of OSCA's checklist for a bedridden senior's
// representative. Key is the registry's document column.
type Requirement struct {
	Key      string `json:"key"`
	Label    string `json:"label"`
	Required bool   `json:"required"`
}

// Requirements are OSCA's 8 requirements, in OSCA's order. The same keys are
// used for the uploaded files and for the registry's document checklist.
var Requirements = []Requirement{
	{"doc_med", "Medical certificate or clinical abstract", true},
	{"doc_letter", "Authorization letter", true},
	{"doc_body_photo", "Whole-body picture of the senior", true},
	{"doc_photo", "Proof-of-life picture", true},
	{"doc_osca_id", "Senior's OSCA ID", true},
	{"doc_id", "Representative's valid government ID", true},
	{"doc_relationship", "Proof of relationship", true},
	{"doc_barangay", "Barangay certification (if required)", false},
}

func requirementOf(key string) (Requirement, bool) {
	for _, r := range Requirements {
		if r.Key == key {
			return r, true
		}
	}
	return Requirement{}, false
}

// File is one uploaded document (without its bytes).
type File struct {
	FileID         string     `json:"file_id"`
	DocKey         string     `json:"doc_key"`
	FileName       string     `json:"file_name"`
	ContentType    string     `json:"content_type"`
	Size           int        `json:"size_bytes"`
	Review         string     `json:"review"`
	ReviewNote     string     `json:"review_note"`
	ReviewedByName string     `json:"reviewed_by_name,omitempty"`
	ReviewedAt     *time.Time `json:"reviewed_at,omitempty"`
	UploadedAt     time.Time  `json:"uploaded_at"`
	chunks         int
}

// fileTypes are the accepted file kinds: photos, PDF and Word documents.
// The type is decided from the bytes, not from the name the phone sent.
func fileType(name string, data []byte) (string, bool) {
	ext := strings.ToLower(filepath.Ext(name))
	switch {
	case bytes.HasPrefix(data, []byte{0xFF, 0xD8, 0xFF}):
		return "image/jpeg", true
	case bytes.HasPrefix(data, []byte("\x89PNG\r\n\x1a\n")):
		return "image/png", true
	case bytes.HasPrefix(data, []byte("%PDF-")):
		return "application/pdf", true
	case bytes.HasPrefix(data, []byte("PK\x03\x04")) && ext == ".docx":
		return "application/vnd.openxmlformats-officedocument.wordprocessingml.document", true
	case bytes.HasPrefix(data, []byte{0xD0, 0xCF, 0x11, 0xE0}) && ext == ".doc":
		return "application/msword", true
	}
	return "", false
}

// cleanFileName keeps a short, safe display name.
func cleanFileName(name string) string {
	name = filepath.Base(strings.ReplaceAll(name, "\\", "/"))
	var b strings.Builder
	for _, r := range name {
		if r < 32 || r == '"' || r == '/' || r == '\\' {
			continue
		}
		b.WriteRune(r)
	}
	out := strings.TrimSpace(b.String())
	if runes := []rune(out); len(runes) > 80 {
		out = string(runes[len(runes)-80:])
	}
	if out == "" || out == "." {
		out = "document"
	}
	return out
}

func (h *Handler) requestFiles(ctx context.Context, requestID gocql.UUID) ([]File, error) {
	iter := h.session.Query(`SELECT file_id, doc_key, file_name, content_type, size_bytes, chunk_count, review,
 review_note, reviewed_by_name, reviewed_at, uploaded_at FROM proxy_request_files WHERE request_id = ?`, requestID).
		WithContext(ctx).Iter()
	files := []File{}
	for {
		var (
			f                     File
			id                    gocql.UUID
			key, name, ctype, rev *string
			note, by              *string
			size, chunks          *int
			uploaded              *time.Time
		)
		if !iter.Scan(&id, &key, &name, &ctype, &size, &chunks, &rev, &note, &by, &f.ReviewedAt, &uploaded) {
			break
		}
		f.FileID, f.DocKey, f.FileName, f.ContentType = id.String(), str(key), str(name), str(ctype)
		f.Review, f.ReviewNote, f.ReviewedByName = str(rev), str(note), str(by)
		if size != nil {
			f.Size = *size
		}
		if chunks != nil {
			f.chunks = *chunks
		}
		if uploaded != nil {
			f.UploadedAt = *uploaded
		}
		files = append(files, f)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("list request files: %w", err)
	}
	return files, nil
}

// storeFile saves one upload. The bytes go first, the file row last, so a
// failed upload never shows up as a file.
func (h *Handler) storeFile(ctx context.Context, requestID gocql.UUID, docKey, name string, data []byte) (*File, error) {
	if _, ok := requirementOf(docKey); !ok {
		return nil, &RuleError{Reason: "UNKNOWN_DOCUMENT", Message: "Choose which requirement this file is for."}
	}
	if len(data) == 0 {
		return nil, &RuleError{Reason: "EMPTY_FILE", Message: "The file is empty. Please choose it again."}
	}
	if len(data) > MaxFileBytes {
		return nil, &RuleError{Reason: "FILE_TOO_LARGE", Message: "The file is too large. The limit is 5 MB."}
	}
	ctype, ok := fileType(name, data)
	if !ok {
		return nil, &RuleError{Reason: "FILE_TYPE",
			Message: "Send a photo (JPG or PNG), a PDF or a Word document."}
	}
	existing, err := h.requestFiles(ctx, requestID)
	if err != nil {
		return nil, err
	}
	sameDoc := 0
	for _, f := range existing {
		if f.DocKey == docKey && f.Review != FileRejected {
			sameDoc++
		}
	}
	if sameDoc >= MaxFilesPerDoc {
		return nil, &RuleError{Reason: "TOO_MANY_FILES",
			Message: "This requirement already has 3 files. Remove one before adding another."}
	}
	if len(existing) >= MaxFilesPerRequest {
		return nil, &RuleError{Reason: "TOO_MANY_FILES",
			Message: "This request has too many files. Please visit the OSCA office."}
	}
	fileID := gocql.TimeUUID()
	chunks := 0
	for start := 0; start < len(data); start += fileChunkBytes {
		end := min(start+fileChunkBytes, len(data))
		if err := h.session.Query(`INSERT INTO proxy_file_chunks (file_id, chunk_no, data) VALUES (?, ?, ?)`,
			fileID, chunks, data[start:end]).WithContext(ctx).Exec(); err != nil {
			_ = h.session.Query(`DELETE FROM proxy_file_chunks WHERE file_id = ?`, fileID).Exec()
			return nil, fmt.Errorf("save file: %w", err)
		}
		chunks++
	}
	f := &File{FileID: fileID.String(), DocKey: docKey, FileName: cleanFileName(name), ContentType: ctype,
		Size: len(data), Review: FileUploaded, UploadedAt: h.stamp(), chunks: chunks}
	if err := h.session.Query(`INSERT INTO proxy_request_files (request_id, file_id, doc_key, file_name, content_type,
 size_bytes, chunk_count, review, uploaded_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		requestID, fileID, f.DocKey, f.FileName, f.ContentType, f.Size, chunks, f.Review, f.UploadedAt).
		WithContext(ctx).Exec(); err != nil {
		_ = h.session.Query(`DELETE FROM proxy_file_chunks WHERE file_id = ?`, fileID).Exec()
		return nil, fmt.Errorf("save file: %w", err)
	}
	return f, nil
}

func findFile(files []File, id string) *File {
	for i := range files {
		if files[i].FileID == id {
			return &files[i]
		}
	}
	return nil
}

// fileContent reads the bytes of a file.
func (h *Handler) fileContent(ctx context.Context, f *File) ([]byte, error) {
	id, err := gocql.ParseUUID(f.FileID)
	if err != nil {
		return nil, err
	}
	iter := h.session.Query(`SELECT data FROM proxy_file_chunks WHERE file_id = ?`, id).WithContext(ctx).Iter()
	data := make([]byte, 0, f.Size)
	var part []byte
	for iter.Scan(&part) {
		data = append(data, part...)
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("read file: %w", err)
	}
	if len(data) != f.Size {
		return nil, errors.New("file is incomplete")
	}
	return data, nil
}

// DocumentCheck tells staff whether every required document was uploaded and
// accepted. Verified is blocked until it passes.
func DocumentCheck(files []File) Check {
	var missing, waiting []string
	for _, req := range Requirements {
		accepted, pending := false, false
		for _, f := range files {
			if f.DocKey != req.Key {
				continue
			}
			accepted = accepted || f.Review == FileAccepted
			pending = pending || f.Review == FileUploaded
		}
		switch {
		case pending:
			waiting = append(waiting, req.Label)
		case req.Required && !accepted:
			missing = append(missing, req.Label)
		}
	}
	switch {
	case len(waiting) > 0:
		return Check{"DOCUMENTS", CheckBlock, "Accept or reject each uploaded file: " + strings.Join(waiting, ", ") + "."}
	case len(missing) > 0:
		return Check{"DOCUMENTS", CheckBlock, "Not yet uploaded and accepted: " + strings.Join(missing, ", ") + "."}
	}
	return Check{"DOCUMENTS", CheckOK, "Every required document was uploaded and accepted."}
}

// acceptedKeys are the checklist items (in checklist order) with at least one
// accepted file: their digital copy was verified online.
func acceptedKeys(files []File) []string {
	keys := []string{}
	for _, req := range Requirements {
		for _, f := range files {
			if f.DocKey == req.Key && f.Review == FileAccepted {
				keys = append(keys, req.Key)
				break
			}
		}
	}
	return keys
}

// ---------- Senior app ----------

// openAppRequest is the senior's latest online request if files may still be
// added or removed (being reviewed or waiting for a fix).
func (h *Handler) openAppRequest(ctx context.Context, b *schema.Beneficiary) (*Request, gocql.UUID, error) {
	r, err := h.latestRequest(ctx, b.BeneficiaryID)
	if err != nil {
		return nil, gocql.UUID{}, err
	}
	if r == nil || r.Source != SourceApp || (r.Status != RequestForReview && r.Status != RequestIncomplete) {
		return nil, gocql.UUID{}, &RuleError{Reason: "NO_OPEN_REQUEST",
			Message: "There is no open request to add documents to."}
	}
	id, _ := gocql.ParseUUID(r.RequestID)
	return r, id, nil
}

// UploadFromApp adds a document to the senior's open online request.
func (h *Handler) UploadFromApp(ctx context.Context, b *schema.Beneficiary, docKey, name string, data []byte,
	ip string) (*File, error) {
	r, id, err := h.openAppRequest(ctx, b)
	if err != nil {
		return nil, err
	}
	f, err := h.storeFile(ctx, id, docKey, name, data)
	if err != nil {
		return nil, err
	}
	h.audit.MustRecord(ctx, audit.Event{ActorRole: "PUBLIC", Action: "PROXY_FILE_UPLOAD",
		EntityType: "proxy_request", EntityID: r.RequestID, Result: schema.AuditSuccess, IPAddress: ip,
		After: map[string]any{"reference_no": r.ReferenceNo, "doc_key": docKey, "file_id": f.FileID,
			"content_type": f.ContentType, "size_bytes": f.Size}})
	return f, nil
}

// RemoveFromApp deletes a file the senior uploaded, unless staff accepted it.
func (h *Handler) RemoveFromApp(ctx context.Context, b *schema.Beneficiary, fileID, ip string) error {
	r, id, err := h.openAppRequest(ctx, b)
	if err != nil {
		return err
	}
	files, err := h.requestFiles(ctx, id)
	if err != nil {
		return err
	}
	f := findFile(files, fileID)
	if f == nil {
		return &RuleError{Reason: "FILE_NOT_FOUND", Message: "That file was not found."}
	}
	if f.Review == FileAccepted {
		return &RuleError{Reason: "FILE_ACCEPTED", Message: "OSCA already accepted this file."}
	}
	fid, _ := gocql.ParseUUID(f.FileID)
	if err := h.session.Query(`DELETE FROM proxy_request_files WHERE request_id = ? AND file_id = ?`, id, fid).
		WithContext(ctx).Exec(); err != nil {
		return fmt.Errorf("remove file: %w", err)
	}
	_ = h.session.Query(`DELETE FROM proxy_file_chunks WHERE file_id = ?`, fid).WithContext(ctx).Exec()
	h.audit.MustRecord(ctx, audit.Event{ActorRole: "PUBLIC", Action: "PROXY_FILE_REMOVE",
		EntityType: "proxy_request", EntityID: r.RequestID, Result: schema.AuditSuccess, IPAddress: ip,
		After: map[string]any{"reference_no": r.ReferenceNo, "doc_key": f.DocKey, "file_id": f.FileID}})
	return nil
}

// ---------- Staff ----------

func (h *Handler) staffFile(w http.ResponseWriter, r *http.Request) (*Request, gocql.UUID, *File, bool) {
	id, ok := requestID(w, r)
	if !ok {
		return nil, id, nil, false
	}
	req, err := h.loadRequest(r.Context(), id)
	if errors.Is(err, ErrRequestNotFound) {
		httpx.Error(w, http.StatusNotFound, "request not found")
		return nil, id, nil, false
	}
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the request")
		return nil, id, nil, false
	}
	files, err := h.requestFiles(r.Context(), id)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not load the files")
		return nil, id, nil, false
	}
	f := findFile(files, r.PathValue("file"))
	if f == nil {
		httpx.Error(w, http.StatusNotFound, "file not found")
		return nil, id, nil, false
	}
	return req, id, f, true
}

// FileHandler handles GET /api/v1/proxy-requests/{id}/files/{file}: the file
// itself, for staff only. Every view is audit-logged.
func (h *Handler) FileHandler(w http.ResponseWriter, r *http.Request) {
	req, id, f, ok := h.staffFile(w, r)
	if !ok {
		return
	}
	data, err := h.fileContent(r.Context(), f)
	if err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not read the file")
		return
	}
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_FILE_VIEW",
		EntityType: "proxy_request", EntityID: id.String(), IPAddress: httpx.ClientIP(r),
		After: map[string]any{"reference_no": req.ReferenceNo, "file_id": f.FileID, "doc_key": f.DocKey},
	})
	w.Header().Set("Content-Type", f.ContentType)
	w.Header().Set("Content-Length", strconv.Itoa(len(data)))
	w.Header().Set("Content-Disposition", fmt.Sprintf(`inline; filename="%s"`, f.FileName))
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(data)
}

// ReviewFile handles POST /api/v1/proxy-requests/{id}/files/{file}/review
// {"review": "ACCEPTED" | "REJECTED", "note": "..."}. A rejection needs a note
// the senior will read. Only while the request waits for a decision.
func (h *Handler) ReviewFile(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Review string `json:"review"`
		Note   string `json:"note"`
	}
	if err := httpx.Decode(w, r, &body); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	review := strings.ToUpper(strings.TrimSpace(body.Review))
	note := strings.TrimSpace(body.Note)
	if review != FileAccepted && review != FileRejected {
		httpx.Error(w, http.StatusBadRequest, "review must be ACCEPTED or REJECTED")
		return
	}
	if review == FileRejected && note == "" {
		msg := "Write what is wrong with the file, so the senior can send a better one."
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": msg, "fields": map[string]string{"note": msg}})
		return
	}
	if len([]rune(note)) > 300 {
		httpx.JSON(w, http.StatusUnprocessableEntity, map[string]any{"error": "The note is too long.",
			"fields": map[string]string{"note": "Use at most 300 characters."}})
		return
	}
	if review == FileAccepted {
		note = ""
	}
	req, id, f, ok := h.staffFile(w, r)
	if !ok {
		return
	}
	if !CanDecide(req.Status) {
		httpx.Error(w, http.StatusConflict, "This request was already decided.")
		return
	}
	actor, _ := auth.AuthenticatedUserFromContext(r.Context())
	now := h.stamp()
	fid, _ := gocql.ParseUUID(f.FileID)
	if err := h.session.Query(`UPDATE proxy_request_files SET review = ?, review_note = ?, reviewed_by_name = ?,
 reviewed_at = ? WHERE request_id = ? AND file_id = ?`, review, note, actor.FullName, now, id, fid).
		WithContext(r.Context()).Exec(); err != nil {
		httpx.Error(w, http.StatusInternalServerError, "could not save the review")
		return
	}
	h.audit.MustRecord(r.Context(), audit.Event{
		ActorID: actor.UUID(), ActorRole: string(actor.Role), Action: "PROXY_FILE_REVIEW",
		EntityType: "proxy_request", EntityID: id.String(), IPAddress: httpx.ClientIP(r),
		Before: map[string]any{"review": f.Review},
		After: map[string]any{"reference_no": req.ReferenceNo, "file_id": f.FileID, "doc_key": f.DocKey,
			"review": review, "note": note},
	})
	f.Review, f.ReviewNote, f.ReviewedByName, f.ReviewedAt = review, note, actor.FullName, &now
	httpx.JSON(w, http.StatusOK, f)
}
