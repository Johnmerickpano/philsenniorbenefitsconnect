package review

import (
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/httpx"
	"github.com/gocql/gocql"
)

// Handler serves the review queue endpoints.
type Handler struct {
	service *Service
}

// NewHandler creates the review endpoints.
func NewHandler(service *Service) *Handler { return &Handler{service: service} }

// RecordSummary is the side-by-side view of a record in the queue.
type RecordSummary struct {
	BeneficiaryID string     `json:"beneficiary_id"`
	OSCAID        *string    `json:"osca_id"`
	DisplayName   string     `json:"display_name"`
	LastName      *string    `json:"last_name"`
	FirstName     *string    `json:"first_name"`
	MiddleName    *string    `json:"middle_name"`
	Suffix        *string    `json:"suffix"`
	BirthDate     *string    `json:"birth_date"`
	Age           *int       `json:"age"`
	Sex           *string    `json:"sex"`
	CivilStatus   *string    `json:"civil_status"`
	NCSCRegNo     *string    `json:"ncsc_reg_no"`
	BarangayName  *string    `json:"barangay_name"`
	RecordStatus  string     `json:"record_status"`
	PayoutHold    bool       `json:"payout_hold"`
	LastClaimAt   *time.Time `json:"last_claim_at"`
	CreatedAt     *time.Time `json:"created_at"`
}

// Summarize builds a RecordSummary.
func Summarize(b *schema.Beneficiary) RecordSummary {
	name := str(b.LastName)
	if first := str(b.FirstName); first != "" {
		name += ", " + first
	}
	if middle := str(b.MiddleName); middle != "" {
		name += " " + middle[:1] + "."
	}
	if suffix := str(b.Suffix); suffix != "" {
		name += " " + suffix
	}
	summary := RecordSummary{
		BeneficiaryID: b.BeneficiaryID.String(), OSCAID: b.OSCAID, DisplayName: name,
		LastName: b.LastName, FirstName: b.FirstName, MiddleName: b.MiddleName, Suffix: b.Suffix,
		Sex: b.Sex, CivilStatus: b.CivilStatus, NCSCRegNo: b.NCSCRegNo, BarangayName: b.BarangayName,
		RecordStatus: string(b.RecordStatus), PayoutHold: b.PayoutHold != nil && *b.PayoutHold,
		LastClaimAt: b.LastClaimAt, CreatedAt: b.CreatedAt,
	}
	if b.BirthDate != nil {
		formatted := b.BirthDate.Format("2006-01-02")
		age := beneficiary.AgeOn(*b.BirthDate, time.Now())
		summary.BirthDate, summary.Age = &formatted, &age
	}
	return summary
}

type flagView struct {
	Flag
	Beneficiary *RecordSummary `json:"beneficiary"`
	Related     *RecordSummary `json:"related,omitempty"`
}

func (h *Handler) view(r *http.Request, f *Flag) flagView {
	out := flagView{Flag: *f}
	if b, err := h.service.records.GetByID(r.Context(), f.BeneficiaryID); err == nil {
		summary := Summarize(b)
		out.Beneficiary = &summary
	}
	if f.RelatedBeneficiaryID != nil {
		if b, err := h.service.records.GetByID(r.Context(), *f.RelatedBeneficiaryID); err == nil {
			summary := Summarize(b)
			out.Related = &summary
		}
	}
	return out
}

func actorOf(r *http.Request) auth.AuthenticatedUser {
	user, _ := auth.AuthenticatedUserFromContext(r.Context())
	return user
}

func (h *Handler) writeError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, ErrFlagNotFound), errors.Is(err, beneficiary.ErrNotFound):
		httpx.Error(w, http.StatusNotFound, err.Error())
	case errors.Is(err, ErrFlagClosed), errors.Is(err, ErrPendingChange), errors.Is(err, beneficiary.ErrVersionConflict):
		httpx.Error(w, http.StatusConflict, err.Error())
	case errors.Is(err, ErrInvalidDecision), errors.Is(err, beneficiary.ErrInvalidBeneficiary):
		httpx.Error(w, http.StatusBadRequest, err.Error())
	default:
		httpx.Error(w, http.StatusInternalServerError, "review action could not be completed")
	}
}

// List handles GET /api/v1/review/flags?type=&limit=.
func (h *Handler) List(w http.ResponseWriter, r *http.Request) {
	flagType := r.URL.Query().Get("type")
	if flagType != "" {
		valid := false
		for _, t := range schema.AllReviewFlagTypes {
			valid = valid || string(t) == flagType
		}
		if !valid {
			httpx.Error(w, http.StatusBadRequest, "unknown flag type")
			return
		}
	}
	flags, err := h.service.flags.ListOpen(r.Context(), flagType)
	if err != nil {
		h.writeError(w, err)
		return
	}
	limit := len(flags)
	if raw := r.URL.Query().Get("limit"); raw != "" {
		var parsed int
		if _, scanErr := fmtSscan(raw, &parsed); scanErr == nil && parsed > 0 && parsed < limit {
			limit = parsed
		}
	}
	views := make([]flagView, 0, limit)
	for i := 0; i < limit; i++ {
		views = append(views, h.view(r, &flags[i]))
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"data": views, "total": len(flags)})
}

// Counts handles GET /api/v1/review/counts.
func (h *Handler) Counts(w http.ResponseWriter, r *http.Request) {
	counts, err := h.service.flags.CountOpen(r.Context())
	if err != nil {
		h.writeError(w, err)
		return
	}
	var total int64
	for _, n := range counts {
		total += n
	}
	httpx.JSON(w, http.StatusOK, map[string]any{"total": total, "by_type": counts})
}

func flagID(w http.ResponseWriter, r *http.Request) (gocql.UUID, bool) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid flag ID")
		return gocql.UUID{}, false
	}
	return id, true
}

// Get handles GET /api/v1/review/flags/{id}.
func (h *Handler) Get(w http.ResponseWriter, r *http.Request) {
	id, ok := flagID(w, r)
	if !ok {
		return
	}
	flag, err := h.service.flags.Get(r.Context(), id)
	if err != nil {
		h.writeError(w, err)
		return
	}
	httpx.JSON(w, http.StatusOK, h.view(r, flag))
}

type decisionRequest struct {
	Action            string  `json:"action"`
	KeepBeneficiaryID *string `json:"keep_beneficiary_id"`
	Remarks           string  `json:"remarks"`
}

// Decide handles POST /api/v1/review/flags/{id}/decision.
func (h *Handler) Decide(w http.ResponseWriter, r *http.Request) {
	id, ok := flagID(w, r)
	if !ok {
		return
	}
	var request decisionRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	var keep *gocql.UUID
	if request.KeepBeneficiaryID != nil {
		parsed, err := gocql.ParseUUID(*request.KeepBeneficiaryID)
		if err != nil {
			httpx.Error(w, http.StatusBadRequest, "invalid keep_beneficiary_id")
			return
		}
		keep = &parsed
	}
	flag, err := h.service.Decide(r.Context(), actorOf(r), id, request.Action, keep, request.Remarks)
	if err != nil {
		h.writeError(w, err)
		return
	}
	httpx.JSON(w, http.StatusOK, h.view(r, flag))
}

type evidenceRequest struct {
	Evidence map[string]string `json:"evidence"`
}

// Evidence handles PATCH /api/v1/review/flags/{id}/evidence.
func (h *Handler) Evidence(w http.ResponseWriter, r *http.Request) {
	id, ok := flagID(w, r)
	if !ok {
		return
	}
	var request evidenceRequest
	if err := httpx.Decode(w, r, &request); err != nil || len(request.Evidence) == 0 {
		httpx.Error(w, http.StatusBadRequest, "evidence is required")
		return
	}
	flag, err := h.service.SetEvidence(r.Context(), actorOf(r), id, request.Evidence)
	if err != nil {
		h.writeError(w, err)
		return
	}
	httpx.JSON(w, http.StatusOK, h.view(r, flag))
}

type holdRequest struct {
	Hold bool `json:"hold"`
}

// Hold handles POST /api/v1/review/flags/{id}/hold-payout.
func (h *Handler) Hold(w http.ResponseWriter, r *http.Request) {
	id, ok := flagID(w, r)
	if !ok {
		return
	}
	var request holdRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	flag, err := h.service.HoldPayout(r.Context(), actorOf(r), id, request.Hold)
	if err != nil {
		h.writeError(w, err)
		return
	}
	httpx.JSON(w, http.StatusOK, h.view(r, flag))
}

type statusRequest struct {
	Status     string `json:"status"`
	Remarks    string `json:"remarks"`
	ReportedBy string `json:"reported_by"`
}

// ChangeStatus handles POST /api/v1/beneficiaries/{id}/status.
// Changes to statuses that require verification are queued for review.
func (h *Handler) ChangeStatus(w http.ResponseWriter, r *http.Request) {
	id, err := gocql.ParseUUID(r.PathValue("id"))
	if err != nil {
		httpx.Error(w, http.StatusBadRequest, "invalid beneficiary ID")
		return
	}
	var request statusRequest
	if err := httpx.Decode(w, r, &request); err != nil {
		httpx.Error(w, http.StatusBadRequest, err.Error())
		return
	}
	status := schema.BeneficiaryStatus(request.Status)
	valid := false
	for _, s := range schema.AllBeneficiaryStatuses {
		valid = valid || s == status
	}
	if !valid {
		httpx.Error(w, http.StatusBadRequest, "unknown status")
		return
	}
	if len(request.Remarks) > 500 || len(request.ReportedBy) > 200 {
		httpx.Error(w, http.StatusBadRequest, "remarks are too long")
		return
	}
	result, err := h.service.RequestStatusChange(r.Context(), actorOf(r), id, status, request.Remarks, request.ReportedBy)
	if err != nil {
		h.writeError(w, err)
		return
	}
	code := http.StatusOK
	if result.Queued {
		code = http.StatusAccepted
	}
	httpx.JSON(w, code, result)
}

func fmtSscan(raw string, out *int) (int, error) { return fmt.Sscan(raw, out) }
