package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"slices"
	"strings"
	"syscall"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/audit"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/auth"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/backup"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/batch"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/beneficiary"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/config"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/dashboard"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/notifications"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/payout"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/proxy"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/public"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/registry"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/review"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/security"
	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/settings"
	"github.com/gocql/gocql"
)

func main() {
	// Local runs read ../.env; in Docker the variables come from env_file.
	config.LoadDotEnv(".env", "../.env")

	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("load configuration: %v", err)
	}

	// Retries with a growing delay (SCYLLA_CONNECT_RETRIES, SCYLLA_CONNECT_RETRY_DELAY),
	// then stops with a clear error and a hint about what to check.
	session, err := database.ConnectWithRetry(cfg)
	if err != nil {
		log.Fatalf("ScyllaDB unavailable, API not started: %v", err)
	}
	defer session.Close()
	log.Printf("ScyllaDB connection established (%s)", database.Describe(cfg))

	// --- Services ---
	authRepository, err := auth.NewRepository(session)
	if err != nil {
		log.Fatalf("initialize authentication repository: %v", err)
	}
	authService, err := auth.NewService(authRepository, cfg)
	if err != nil {
		log.Fatalf("initialize authentication service: %v", err)
	}
	auditLog, err := audit.NewLogger(session)
	if err != nil {
		log.Fatalf("initialize audit log: %v", err)
	}
	beneficiaryRepository, err := beneficiary.NewRepository(session)
	if err != nil {
		log.Fatalf("initialize beneficiary repository: %v", err)
	}
	settingsStore := settings.NewStore(session)
	reviewRepository := review.NewRepository(session)
	reviewService := review.NewService(reviewRepository, beneficiaryRepository, settingsStore, auditLog)
	payoutRepository := payout.NewRepository(session)

	beneficiaryHandler := beneficiary.NewHTTPHandler(beneficiaryRepository)
	sessionHandler := auth.NewSessionHandler(authService, authRepository, auditLog, cfg.CookieSecure)
	staffHandler := auth.NewStaffHandler(authRepository, auditLog)
	registryHandler := registry.NewHandler(beneficiaryRepository, reviewService, settingsStore, auditLog)
	reviewHandler := review.NewHandler(reviewService)
	proxyHandler := proxy.NewHandler(session, beneficiaryRepository, reviewService, auditLog, cfg.JWTAccessSecret)
	payout.BarangayNameOf = registryHandler.BarangayName
	payoutHandler := payout.NewHandler(payoutRepository, beneficiaryRepository, auditLog)
	batchHandler := batch.NewHandler(session, beneficiaryRepository, registryHandler, reviewService,
		payoutRepository, proxyHandler, auditLog)
	dashboardHandler := dashboard.NewHandler(beneficiaryRepository, reviewRepository, proxyHandler, auditLog, authRepository)
	settingsHandler := settings.NewHandler(settingsStore, auditLog, cfg)
	securityHandler := security.NewHandler(auditLog)
	publicHandler := public.NewHandler(session, beneficiaryRepository, payoutRepository, auditLog,
		cfg.JWTAccessSecret, cfg.LookupMaxPerOSCAID)
	publicHandler.Proxies = proxyHandler
	backupHandler := backup.NewHandler(session, cfg.ScyllaKeyspace, auditLog)
	dashboardHandler.LastBackup = func(ctx context.Context) (any, error) { return backupHandler.LastBackup(ctx) }
	notificationHandler := notifications.NewHandler(notifications.Sources{
		OpenFlags: func(ctx context.Context) ([]notifications.ReviewFlag, error) {
			flags, err := reviewRepository.ListOpen(ctx, "")
			if err != nil {
				return nil, err
			}
			out := make([]notifications.ReviewFlag, 0, len(flags))
			for _, f := range flags {
				reason := ""
				if f.Reason != nil {
					reason = *f.Reason
				}
				out = append(out, notifications.ReviewFlag{ID: f.FlagID.String(), Type: f.FlagType,
					BeneficiaryID: f.BeneficiaryID, Reason: reason, RaisedAt: f.RaisedAt})
			}
			return out, nil
		},
		SecurityReports: func(ctx context.Context) ([]notifications.SecurityReport, error) {
			reports, err := securityHandler.Reports(ctx)
			if err != nil {
				return nil, err
			}
			out := make([]notifications.SecurityReport, 0, len(reports))
			for _, r := range reports {
				out = append(out, notifications.SecurityReport{ID: r.ReportID, Category: r.CategoryLabel,
					Reporter: r.ReporterName, ReportedAt: r.ReportedAt, Reviewed: r.Reviewed})
			}
			return out, nil
		},
		PublishedSince: func(ctx context.Context, since time.Time) ([]notifications.PublishedPayout, error) {
			schedules, err := payoutRepository.PublishedSince(ctx, since)
			if err != nil {
				return nil, err
			}
			out := make([]notifications.PublishedPayout, 0, len(schedules))
			for _, s := range schedules {
				out = append(out, notifications.PublishedPayout{ID: s.ScheduleID, Title: s.Title, Date: s.PayoutDate,
					Time: s.PayoutTime, Venue: s.VenueName, PublishedAt: *s.PublishedAt})
			}
			return out, nil
		},
		ProxyRequests: func(ctx context.Context) ([]notifications.ProxyRequest, error) {
			requests, err := proxyHandler.ForReview(ctx)
			if err != nil {
				return nil, err
			}
			out := make([]notifications.ProxyRequest, 0, len(requests))
			for _, p := range requests {
				out = append(out, notifications.ProxyRequest{ID: p.RequestID, ReferenceNo: p.ReferenceNo,
					SeniorName: p.BeneficiaryName, Barangay: p.BarangayName, Resubmitted: p.Resubmitted, At: p.UpdatedAt})
			}
			return out, nil
		},
		BeneficiaryName: func(ctx context.Context, id gocql.UUID) string {
			b, err := beneficiaryRepository.GetByID(ctx, id)
			if err != nil {
				return ""
			}
			return beneficiary.DisplayName(b)
		},
	}, notifications.NewStore(session))

	// --- Access rules (enforced on the server; the UI only mirrors them) ---
	// Authenticate must wrap RequireRoles.
	withRoles := func(roles ...schema.UserRole) func(http.HandlerFunc) http.Handler {
		return func(next http.HandlerFunc) http.Handler {
			return authService.Authenticate(auth.RequireRoles(roles...)(next))
		}
	}
	// Any OSCA staff account (OSCA Head or Administrative Staff).
	staffOnly := withRoles(schema.RoleSuperAdmin, schema.RoleOSCAAdmin, schema.RoleOSCAStaff)
	// Restricted data (full proxy details, restricted export): Administrative Staff clearance or higher.
	recordsOfficer := withRoles(schema.RoleSuperAdmin, schema.RoleOSCAAdmin, schema.RoleOSCAStaff)
	// Staff Access and Settings.
	adminOnly := withRoles(schema.RoleSuperAdmin, schema.RoleOSCAAdmin)

	mux := http.NewServeMux()

	// GET /health: is the API up, and can it reach the database? Use it to check
	// a deployment before a demo. 200 {"status":"ok","database":"up"} or
	// 503 {"status":"error","database":"down"}; details go to the server log only.
	mux.HandleFunc("GET /health", healthHandler(func(ctx context.Context) error { return database.Ping(ctx, session) }))
	mux.HandleFunc("GET /health/live", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("OK"))
	})
	mux.HandleFunc("GET /health/ready", func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 3*time.Second)
		defer cancel()
		if err := database.Ping(ctx, session); err != nil {
			http.Error(w, "database unavailable", http.StatusServiceUnavailable)
			return
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("READY"))
	})

	// Session (cookie-based for the dashboard; Bearer tokens still accepted).
	mux.HandleFunc("POST /api/v1/auth/login", sessionHandler.Login)
	mux.HandleFunc("POST /api/v1/auth/refresh", sessionHandler.Refresh)
	mux.HandleFunc("POST /api/v1/auth/logout", sessionHandler.Logout)
	mux.Handle("GET /api/v1/auth/me", authService.Authenticate(http.HandlerFunc(sessionHandler.Me)))
	mux.Handle("POST /api/v1/auth/change-password", authService.Authenticate(http.HandlerFunc(sessionHandler.ChangePassword)))

	// Reference data, search and dashboard metrics.
	mux.Handle("GET /api/v1/meta", staffOnly(registryHandler.Meta))
	mux.Handle("GET /api/v1/search", staffOnly(registryHandler.Search))
	mux.Handle("GET /api/v1/dashboard/summary", staffOnly(dashboardHandler.Summary))

	// Beneficiary records.
	mux.Handle("GET /api/v1/registry", staffOnly(registryHandler.List))
	mux.Handle("POST /api/v1/registry", staffOnly(registryHandler.Create))
	mux.Handle("GET /api/v1/registry/{id}", staffOnly(registryHandler.Get))
	mux.Handle("PUT /api/v1/registry/{id}", staffOnly(registryHandler.Update))
	mux.Handle("POST /api/v1/beneficiaries/{id}/status", staffOnly(reviewHandler.ChangeStatus))

	// Earlier registry API (kept for existing clients).
	mux.Handle("POST /api/v1/beneficiaries", staffOnly(beneficiaryHandler.Create))
	mux.Handle("GET /api/v1/beneficiaries", staffOnly(beneficiaryHandler.List))
	mux.Handle("GET /api/v1/beneficiaries/search", staffOnly(beneficiaryHandler.Search))
	mux.Handle("GET /api/v1/beneficiaries/{id}", staffOnly(beneficiaryHandler.GetByID))
	mux.Handle("PUT /api/v1/beneficiaries/{id}", staffOnly(beneficiaryHandler.UpdateProfile))

	// Staff review queue.
	mux.Handle("GET /api/v1/review/flags", staffOnly(reviewHandler.List))
	mux.Handle("GET /api/v1/review/counts", staffOnly(reviewHandler.Counts))
	mux.Handle("GET /api/v1/review/flags/{id}", staffOnly(reviewHandler.Get))
	mux.Handle("POST /api/v1/review/flags/{id}/decision", staffOnly(reviewHandler.Decide))
	mux.Handle("PATCH /api/v1/review/flags/{id}/evidence", staffOnly(reviewHandler.Evidence))
	mux.Handle("POST /api/v1/review/flags/{id}/hold-payout", staffOnly(reviewHandler.Hold))

	// Proxy & bedridden registry. Lists are masked; details are restricted and audit-logged.
	mux.Handle("GET /api/v1/proxies", staffOnly(proxyHandler.List))
	mux.Handle("POST /api/v1/proxies", staffOnly(proxyHandler.Register))
	mux.Handle("GET /api/v1/proxies/capacity", staffOnly(proxyHandler.Capacity))
	mux.Handle("GET /api/v1/proxies/{beneficiary}/{rep}", recordsOfficer(proxyHandler.Details))
	mux.Handle("PATCH /api/v1/proxies/{beneficiary}/{rep}", recordsOfficer(proxyHandler.Update))
	mux.Handle("POST /api/v1/proxies/{beneficiary}/{rep}/print", recordsOfficer(proxyHandler.PrintStub))

	// Online representative requests from the senior app (staff review).
	mux.Handle("GET /api/v1/proxy-requests", staffOnly(proxyHandler.ListRequests))
	mux.Handle("GET /api/v1/proxy-requests/counts", staffOnly(proxyHandler.CountsHandler))
	mux.Handle("GET /api/v1/proxy-requests/{id}", recordsOfficer(proxyHandler.RequestDetails))
	mux.Handle("POST /api/v1/proxy-requests/{id}/decision", recordsOfficer(proxyHandler.Decide))
	mux.Handle("GET /api/v1/proxy-requests/{id}/files/{file}", recordsOfficer(proxyHandler.FileHandler))
	mux.Handle("POST /api/v1/proxy-requests/{id}/files/{file}/review", recordsOfficer(proxyHandler.ReviewFile))

	// Payout schedules (feed the senior citizen app once published).
	mux.Handle("GET /api/v1/payouts", staffOnly(payoutHandler.List))
	mux.Handle("POST /api/v1/payouts", staffOnly(payoutHandler.Create))
	mux.Handle("GET /api/v1/payouts/{id}", staffOnly(payoutHandler.Get))
	mux.Handle("PUT /api/v1/payouts/{id}", staffOnly(payoutHandler.Update))
	mux.Handle("POST /api/v1/payouts/{id}/publish", staffOnly(payoutHandler.Publish))
	mux.Handle("POST /api/v1/payouts/{id}/cancel", staffOnly(payoutHandler.Cancel))
	mux.Handle("POST /api/v1/payouts/{id}/claims", staffOnly(payoutHandler.RecordClaim))

	// Excel batch & reports.
	mux.Handle("POST /api/v1/imports", staffOnly(batchHandler.Upload))
	mux.Handle("GET /api/v1/imports/template", staffOnly(batchHandler.Template))
	mux.Handle("GET /api/v1/imports/{id}", staffOnly(batchHandler.Get))
	mux.Handle("POST /api/v1/imports/{id}/confirm", staffOnly(batchHandler.Confirm))
	mux.Handle("POST /api/v1/imports/{id}/cancel", staffOnly(batchHandler.Cancel))
	mux.Handle("GET /api/v1/batch-jobs", staffOnly(batchHandler.Jobs))
	mux.Handle("GET /api/v1/exports/proxy_registry", recordsOfficer(batchHandler.Export))
	mux.Handle("GET /api/v1/exports/{type}", staffOnly(batchHandler.Export))

	// Audit log (all staff) and administration (Admin only).
	// The full audit log (everyone's activity) is for administrators only.
	mux.Handle("GET /api/v1/audit", adminOnly(dashboardHandler.Audit))

	// Security incident reports: any staff member reports; administrators review.
	mux.Handle("POST /api/v1/security/reports", staffOnly(securityHandler.Report))
	mux.Handle("GET /api/v1/security/reports", adminOnly(securityHandler.List))
	mux.Handle("POST /api/v1/security/reports/{id}/review", adminOnly(securityHandler.Review))
	mux.Handle("GET /api/v1/staff", adminOnly(staffHandler.List))
	mux.Handle("POST /api/v1/staff", adminOnly(staffHandler.Create))
	mux.Handle("PATCH /api/v1/staff/{id}", adminOnly(staffHandler.Update))
	mux.Handle("DELETE /api/v1/staff/{id}", adminOnly(staffHandler.Delete))
	mux.Handle("POST /api/v1/staff/{id}/reset-password", adminOnly(staffHandler.ResetPassword))
	mux.Handle("GET /api/v1/settings", adminOnly(settingsHandler.Get))
	mux.Handle("PUT /api/v1/settings", adminOnly(settingsHandler.Put))

	// Notification bell (security report items are added for administrators only).
	mux.Handle("GET /api/v1/notifications", staffOnly(notificationHandler.List))
	mux.Handle("POST /api/v1/notifications/read", staffOnly(notificationHandler.MarkRead))
	mux.Handle("POST /api/v1/notifications/read-all", staffOnly(notificationHandler.MarkAllRead))

	// Full backup and restore (administrators only).
	mux.Handle("GET /api/v1/backup/status", adminOnly(backupHandler.Status))
	mux.Handle("GET /api/v1/backup/export", adminOnly(backupHandler.Export))
	mux.Handle("POST /api/v1/backup/restore", adminOnly(backupHandler.Restore))

	// Senior citizen app: public, read-only, rate-limited.
	mux.HandleFunc("POST /api/v1/public/lookup", publicHandler.Lookup)
	// Representative requests: OSCA ID + birth date in the body, same lockout as the lookup.
	mux.HandleFunc("POST /api/v1/public/proxy-requests", publicHandler.ProxySubmit)
	mux.HandleFunc("POST /api/v1/public/proxy-requests/status", publicHandler.ProxyStatus)
	mux.HandleFunc("POST /api/v1/public/proxy-requests/resubmit", publicHandler.ProxyResubmit)
	mux.HandleFunc("POST /api/v1/public/proxy-requests/files", publicHandler.ProxyUpload)
	mux.HandleFunc("POST /api/v1/public/proxy-requests/files/remove", publicHandler.ProxyRemoveFile)
	mux.HandleFunc("GET /api/v1/public/health", public.Health)
	mux.Handle("GET /api/v1/public/login-stats", dashboard.NewLoginStats(dashboardHandler, cfg.LoginStatsPublic))

	server := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           securityHeaders(cors(cfg.CORSAllowedOrigins, mux)),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      30 * time.Second,
		IdleTimeout:       60 * time.Second,
		MaxHeaderBytes:    1 << 20,
	}

	serverErrors := make(chan error, 1)

	go func() {
		log.Printf("API server listening on %s", cfg.HTTPAddr)
		serverErrors <- server.ListenAndServe()
	}()

	signalCtx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	select {
	case err := <-serverErrors:
		if !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("HTTP server: %v", err)
		}
	case <-signalCtx.Done():
		log.Println("Shutting down API server")

		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()

		if err := server.Shutdown(shutdownCtx); err != nil {
			log.Printf("HTTP shutdown error: %v", err)
		}
	}
}

// cors allows the configured browser origins (the dashboard) to call the API
// with credentials (cookies). Other origins get no CORS headers.
func cors(allowed []string, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		origin := strings.TrimRight(r.Header.Get("Origin"), "/")
		if origin != "" && slices.Contains(allowed, origin) {
			h := w.Header()
			h.Set("Access-Control-Allow-Origin", origin)
			h.Set("Access-Control-Allow-Credentials", "true")
			h.Add("Vary", "Origin")
			if r.Method == http.MethodOptions {
				h.Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
				h.Set("Access-Control-Allow-Headers", "Content-Type, Authorization, "+auth.ClientHeader)
				h.Set("Access-Control-Expose-Headers", "Content-Disposition")
				h.Set("Access-Control-Max-Age", "600")
				w.WriteHeader(http.StatusNoContent)
				return
			}
			h.Set("Access-Control-Expose-Headers", "Content-Disposition")
		}
		next.ServeHTTP(w, r)
	})
}

func securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Frame-Options", "DENY")
		h.Set("Referrer-Policy", "no-referrer")
		next.ServeHTTP(w, r)
	})
}
