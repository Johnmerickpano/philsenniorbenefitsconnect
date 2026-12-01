# PhilSenior Benefits Connect

OSCA Oroquieta City: senior citizen registry, payout schedules and a public record lookup.

| Part | Tech | Folder |
|---|---|---|
| API | Go 1.27 + ScyllaDB 6.2 (Docker) | `backend/` |
| OSCA staff dashboard | Flutter Web | `frontend/apps/dashboard/` |
| Senior citizen app | Flutter (Android / iOS) | `frontend/apps/mobile/` |
| Shared design system and API client | Dart packages | `frontend/packages/psbc_ui`, `frontend/packages/psbc_api` |

**State management:** both Flutter apps use **Riverpod** (`flutter_riverpod` 3). App state lives in `lib/providers.dart` of each app:
- **Dashboard:** sign-in state, the router, reference data, and one provider per screen.
- **Mobile:** the lookup controller and the language.

After a change, call `ref.refreshData()` to reload every screen. Text fields, the open tab and dialog busy flags stay as local widget state. The shared `psbc_ui` design package does not depend on Riverpod.

The database starts **empty**. Nothing in the apps is hardcoded: every number, row and badge comes from the API.

---

## Run checklist

Run the commands from the project root in **PowerShell** unless a different folder is shown.

### 0. Prerequisites
- Docker Desktop
- Flutter 3.47+ (`flutter doctor`), with Chrome or Edge for the dashboard and Android Studio or an emulator for the app
- Node.js 20+ (only for the end-to-end API test)
- Go 1.27 (optional: only to run the backend outside Docker)

### 1. Configure `.env`
```powershell
copy .env.example .env
# Generate two different secrets (run twice) and paste them into JWT_ACCESS_SECRET / JWT_REFRESH_SECRET:
node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"
```
Fill in the first administrator: `PSBC_ADMIN_STAFF_ID`, `PSBC_ADMIN_FULL_NAME`, optional `PSBC_ADMIN_EMAIL`, and `PSBC_ADMIN_PASSWORD` (10+ characters).

### 2. Start the database and apply migrations
```powershell
docker compose up -d
docker compose ps                       # psbc-scylla must be "healthy"
powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\migrate.ps1
```

### 3. Start the API
```powershell
docker compose --profile backend up -d --build
curl http://localhost:8080/health/ready  # READY
```

### 4. Create the first admin login (once)
```powershell
docker compose --profile backend run --rm --no-deps --entrypoint /usr/local/bin/createadmin backend
```
This reads `PSBC_ADMIN_*` from `.env`. It refuses to run if an active administrator already exists. The admin must choose a new password at first sign-in. Afterwards, **delete `PSBC_ADMIN_PASSWORD` from `.env`** and create every other account in the dashboard under **Staff Access**.

> Without Docker: `cd backend; go run ./cmd/createadmin` (reads `../.env`).

### 5. Run the OSCA web dashboard
```powershell
cd frontend
flutter pub get
cd apps\dashboard
copy config\dev.example.json config\dev.json     # API_BASE_URL = http://localhost:8080
flutter run -d chrome --web-port 5000 --dart-define-from-file=config/dev.json
```
Open http://localhost:5000 and sign in with the staff ID (or email) and password from step 4.
- Port 5000 must match `CORS_ALLOWED_ORIGINS` in `.env`.
- If you use Edge instead of Chrome, run with `-d edge`.

**Production build:** `flutter build web --release --dart-define-from-file=config/prod.json`.
- Serve `build/web` over **HTTPS** on the same site as the API.
- Set `APP_ENV=production` (secure cookies) and `CORS_ALLOWED_ORIGINS=https://your-dashboard-host`.

### 6. Run the senior citizen app
```powershell
cd frontend\apps\mobile
copy config\dev.example.json config\dev.json
flutter run --dart-define-from-file=config/dev.json
```
Set `API_BASE_URL` in `config/dev.json` for where the app runs:
- **Android emulator:** `http://10.0.2.2:8080`
- **Real phone on the same Wi-Fi:** `http://<your PC's LAN IP>:8080`. Allow port 8080 through Windows Firewall.
- **Release builds:** an `https://` URL. Plain http is allowed in debug builds only.

The app needs camera permission for **Scan OSCA ID / QR code**. People can also type their OSCA ID instead.

### 7. Tests
```powershell
powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\test-backend.ps1     # Go unit + integration tests (Docker)
powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\api-smoke-test.ps1   # 77 end-to-end API checks
cd frontend; flutter analyze apps packages
cd apps\mobile; flutter test; cd ..\dashboard; flutter test; cd ..\..\packages\psbc_ui; flutter test
```
Integration and smoke tests use a separate **`psbc_test`** keyspace and a throwaway backend container on port 8081. They refuse to touch the live `psbc` keyspace.

---

## Roles and access (enforced by the API)

| | Administrator (`OSCA_ADMIN`) | Records Officer (`OSCA_STAFF`) |
|---|---|---|
| Dashboard, records, review queue, payouts, Excel batch, audit log | ✓ | ✓ |
| Full proxy details and restricted proxy export (every view audit-logged) | ✓ | ✓ |
| Staff Access and Settings | ✓ | — (HTTP 403) |

**Sessions**
- Session tokens live in httpOnly, `SameSite=Strict` cookies.
- Every state-changing browser request must carry the `X-PSBC-Client` header, and only allow-listed origins may send it (CSRF protection).
- Access tokens last 15 minutes and are refreshed automatically. A session ends at sign-out or when the refresh token expires (`REFRESH_TOKEN_TTL_HOURS`).

**Sign-in protection**
- After `AUTH_MAX_FAILED_LOGINS` failed attempts, the account is locked for `AUTH_LOCK_DURATION`.
- Every sign-in, failed sign-in and sign-out is written to the Audit Log.

## Public lookup (senior citizen app)
`POST /api/v1/public/lookup` with `{osca_id, birth_date}`:
- **Two identifiers required.** It returns the same "not found" answer for an unknown ID and for a wrong birth date, so nobody can probe which IDs exist.
- **Rate-limited per OSCA ID** (`LOOKUP_MAX_PER_OSCA_ID` per hour). Hashed keys are stored, never raw IDs.
- **Minimal response:** only what the result screen shows (name, OSCA ID, barangay, age, eligibility, next *published* payout). No address, no proxy data, no internal IDs.

**"Eligible"** is the system's workflow rule, not an official DSWD determination: status Active, Verified or Bedridden/Proxy, age 60+, and no payout hold.

## Status changes that need verification
Settings → *Status changes that need verification* (default: Deceased, Transferred, Archived).
- Changes to these statuses are **queued in the Review Queue** and only applied when a staff member approves them.
- Deceased reports carry a document checklist (PSA death certificate, barangay report) and a *Hold payout* option.
- Possible duplicates are scored 0–100. Flagging starts at the threshold set in Settings (default 80). They can be compared side by side, then merged (the extra record is archived) or marked *Not a duplicate*, so the pair is never flagged again.

## Excel masterlist import
1. **Upload** an `.xlsx` (a template is downloadable on the Excel page).
2. Every row is validated: required fields, age 60+, a real Oroquieta barangay, and a unique OSCA ID.
3. Rows are compared with existing records and with each other for possible duplicates.
4. **Preview** the result. **Nothing is saved until you confirm.**
5. The same file cannot be imported twice.

## Database operations
| Task | Command |
|---|---|
| Apply migrations | `infrastructure\scripts\migrate.ps1` (add `-Keyspace psbc_test` for the test keyspace) |
| Delete all data rows (keeps schema, migration history and the barangay list) | `infrastructure\scripts\wipe-data.ps1 -Force` |
| Backup taken before the Nov 27, 2026 wipe | `C:\Users\ronel\PSBC-backups\2026-11-27-prewipe\` (kept outside the project and OneDrive; holds personal data) |

**Restoring the pre-wipe backup:**
- `schema.cql`: the schema at backup time.
- `csv\<table>.csv`: restore a table with `docker cp` into the container, then `cqlsh -e "COPY psbc.<table> FROM '/tmp/<table>.csv' WITH HEADER=true"`.
- `scylla-data-with-snapshot.tgz`: the raw data directory, including the snapshot `prewipe-20261127`.

`docker compose down -v` deletes the local database volume.

## Languages
- **OSCA staff dashboard:** English only. It has no language switcher, including on the sign-in screen.
- **Senior citizen app:** ENG, Bisaya (CEB) and Filipino (FIL), switchable on every screen. Any text without a translation falls back to English.

The Bisaya and Filipino text in `frontend/packages/psbc_ui/lib/src/translations.dart` was drafted during development and **should be reviewed by a native speaker at OSCA**.
