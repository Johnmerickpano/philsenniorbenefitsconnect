# Hosting with ScyllaDB Cloud (database) + Railway (backend and dashboard)

No credit or debit card needed. Result:
- **Backend API** on Railway → used by the senior app on any phone, any network.
- **Staff dashboard** on Railway → staff sign in from any browser.
- **Database** on ScyllaDB Cloud (free trial).

> **The trial ends.** When the ScyllaDB Cloud trial expires the cluster and all its
> data are deleted. Plan it around your demo/defense, and export what you need
> (Reports → Excel) before it ends.

## 1. ScyllaDB Cloud cluster
1. Sign up at <https://cloud.scylladb.com> and start the **free trial**. Choose
   **i4i.large** — it runs the longest (**96 hours**, counted from launch). Launch it
   only when you are ready to demo.
2. Region: the same area as the Railway backend (the backend makes several database
   calls per request, so they should be close). Choosing a region in Railway needs
   a paid plan, so check where your Railway service runs (service Settings → Region)
   and pick the matching AWS region here.
3. **Allowed IPs**: add
   - your PC's public IP (needed for step 2), and
   - `0.0.0.0/0` — Railway has no fixed outgoing IP on the free plan. The database
     still requires the username and password. If the console refuses `0.0.0.0/0`,
     the backend cannot reach the database from Railway's free plan (a fixed
     outgoing IP needs a paid Railway plan).
4. Open the cluster's **Connect** tab and copy into **`.env.cloud`** in the project root (never committed; your normal `.env` stays local):
   ```
   SCYLLA_HOSTS=node-0...,node-1...,node-2...
   SCYLLA_PORT=9042
   SCYLLA_DC=<datacenter name exactly as shown, e.g. AWS_AP_SOUTHEAST_1>
   SCYLLA_USER=<username>
   SCYLLA_PASS=<password>
   ```

## 2. Create the tables and the first OSCA Head (on your PC, Docker Desktop running)
From the project folder in PowerShell:
```powershell
powershell -ExecutionPolicy Bypass -File .\infrastructure\deploy\cloud-migrate.ps1
powershell -ExecutionPolicy Bypass -File .\infrastructure\deploy\cloud-create-admin.ps1
```
The first creates every table (run it again after future updates; finished steps are
skipped). The second asks for the OSCA Head's staff ID, name, email and a temporary
password (nothing is saved).

Your normal `.env` is not touched, so the local Docker setup keeps working.

## 3. Push the project to GitHub
Commit and push (the repository can be private). `.env` is never pushed.

## 4. Railway: backend service
1. <https://railway.com> → **New Project → Deploy from GitHub repo** → your repo.
2. Service **Settings**:
   - **Root Directory:** `/backend`
   - **Config as Code → Railway Config File:** `/backend/railway.json`
3. **Variables** (Raw Editor), with your values:
   ```
   APP_ENV=production
   SCYLLA_HOSTS=<same as .env.cloud>
   SCYLLA_PORT=9042
   SCYLLA_DC=<same as .env.cloud>
   SCYLLA_USER=<same as .env.cloud>
   SCYLLA_PASS=<same as .env.cloud>
   SCYLLA_KEYSPACE=psbc
   SCYLLA_PIN_HOST=false
   SCYLLA_CONNECT_RETRIES=10
   JWT_ACCESS_SECRET=<random, 32+ characters>
   JWT_REFRESH_SECRET=<a different random value, 32+ characters>
   COOKIE_SECURE=true
   LOGIN_STATS_PUBLIC=true
   LOOKUP_MAX_PER_OSCA_ID=5
   ```
   Make each JWT secret with (run twice):
   `node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"`
4. **Settings → Networking → Generate Domain**. Open `https://<backend>.up.railway.app/health`:
   it should say `"database":"up"`.

## 5. Railway: dashboard service
1. In the same project: **New → GitHub Repo** → the same repo again.
2. Settings: Root Directory **empty** (repository root); Config File `/railway.json`.
3. Variables: `API_UPSTREAM=https://<backend>.up.railway.app`
4. **Generate Domain** → this is the staff address. The first build takes 10–20 minutes.
5. Back in the **backend** service, add
   `CORS_ALLOWED_ORIGINS=https://<dashboard>.up.railway.app`.

## 6. Senior app for everyone
Create `frontend/apps/mobile/config/cloud.json`:
```json
{ "API_BASE_URL": "https://<backend>.up.railway.app" }
```
```powershell
cd frontend\apps\mobile
flutter build apk --release --dart-define-from-file=config/cloud.json
```
Share `build\app\outputs\flutter-apk\app-release.apk` (Messenger, Google Drive).

## Notes
- Railway's free plan lets services sleep when unused: the first request after a
  quiet period takes a few seconds.
- Every push to GitHub redeploys both services.
