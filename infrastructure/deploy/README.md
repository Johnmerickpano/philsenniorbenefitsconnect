# Free cloud server (Oracle Cloud Always Free)

Runs the database, the API and automatic HTTPS on one free server, so the senior
app works on any phone and any network, even with your laptop off.

## 1. Create the Oracle Cloud account
1. Go to <https://www.oracle.com/cloud/free/> and click **Start for free**.
2. **Home region:** choose **Singapore** (closest). It cannot be changed later, and
   Always Free servers only run in the home region.
3. A credit or debit card is asked for to verify you. Always Free resources are
   not charged.

## 2. Create the server
Menu → **Compute → Instances → Create instance**:
- **Image:** Canonical **Ubuntu 24.04**.
- **Shape:** Ampere → **VM.Standard.A1.Flex**, **2 OCPU / 12 GB** memory
  (the free limit is 4 OCPU / 24 GB in total).
- **Add SSH keys:** *Generate a key pair* → **Save private key**. Keep the file
  safe (for example `C:\Users\<you>\.ssh\psbc-oracle.key`); it is the only way in.
- Click **Create**. Copy the **Public IP address** when it is running.

If you get **"Out of capacity"**: try another *Availability domain*, try again
later, or use 1 OCPU / 6 GB.

## 3. Open the web ports
Instance page → **Subnet** link → **Security Lists** → *Default Security List* →
**Add Ingress Rules**, twice:
- Source CIDR `0.0.0.0/0`, IP Protocol **TCP**, Destination port **80**
- Source CIDR `0.0.0.0/0`, IP Protocol **TCP**, Destination port **443**

## 4. Upload the project (on your PC, PowerShell, from the project folder)
Allow only your user to read the key, otherwise ssh refuses it:
```powershell
icacls C:\Users\<you>\.ssh\psbc-oracle.key /inheritance:r /grant:r "$($env:USERNAME):R"
powershell -ExecutionPolicy Bypass -File .\infrastructure\deploy\upload.ps1 -Server ubuntu@<PUBLIC-IP> -Key C:\Users\<you>\.ssh\psbc-oracle.key
```

## 5. Start it (on the server)
```powershell
ssh -i C:\Users\<you>\.ssh\psbc-oracle.key ubuntu@<PUBLIC-IP>
```
then:
```bash
cd ~/psbc/infrastructure/deploy
bash setup-server.sh      # installs Docker, opens the firewall, starts everything
bash create-admin.sh      # first administrator (asks for the details)
```
At the end it prints `READY: https://<ip-with-dashes>.sslip.io`. That is the
server's address (free, with a real HTTPS certificate).

## 6. Build the app for everyone
Create `frontend/apps/mobile/config/cloud.json`:
```json
{ "API_BASE_URL": "https://<ip-with-dashes>.sslip.io" }
```
Build:
```powershell
cd frontend\apps\mobile
flutter build apk --release --dart-define-from-file=config/cloud.json
```
Share `build\app\outputs\flutter-apk\app-release.apk` with your members
(Messenger, Google Drive). They must allow "Install unknown apps".

## 7. Staff dashboard on Railway
The dashboard is built from `frontend/apps/dashboard/Dockerfile` (set in
`/railway.json`). Railway serves it and forwards every `/api` call to the Oracle
server, so staff use one address and the login cookies keep working.

1. Push the project to GitHub (the repository can stay private).
2. <https://railway.com> → **New Project → Deploy from GitHub repo** → pick the repo.
3. Service → **Variables** → add
   `API_UPSTREAM` = `https://<ip-with-dashes>.sslip.io` (the Oracle address from step 5).
4. Service → **Settings → Networking → Generate Domain**. Staff open that
   `https://….up.railway.app` address.

The first build takes 10–20 minutes (it downloads Flutter); later builds are faster.
Every push to GitHub rebuilds it automatically.

## Updating the server later
Run `upload.ps1` again, then on the server:
```bash
cd ~/psbc/infrastructure/deploy && sudo docker compose up -d --build
```
New migrations are applied automatically; the data and `.env` are kept.

## Good to know
- The data lives only on this server. Oracle may reclaim an Always Free server
  that sits almost idle for 7 days. Upgrading the account to *Pay As You Go*
  stops that, and you are still not charged while you stay within the free limits.
- Useful commands on the server: `sudo docker compose ps`,
  `sudo docker compose logs --tail 50 backend`.
