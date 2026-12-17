# NET2: Host the PhilSenior API online (step by step)

This folder follows the **NET2 Complete Implementation Guide** (Ubuntu Server + Node.js + Nginx + Cloudflare Tunnel + Samba),
with one change: the database is **ScyllaDB** instead of MySQL.
It is separate from the main Go app, so nothing there changes.

## The big picture (read this first)

```
 Phone (Flutter app)
     |  HTTPS
     v
 Cloudflare  ──(tunnel, outbound only)──>  Ubuntu VM in VirtualBox
                                             |
                                             v
                                           Nginx  :8080   (reverse proxy)
                                             |
                                             v
                                           Node.js API :3000  (net2/api)
                                             |
                                             v
                                           ScyllaDB :9042  (in Docker, keyspace mobile_app_db)
```

- **ScyllaDB** keeps the data (the users). It runs inside a **Docker container**, which is like a small
  ready-made box with ScyllaDB already installed in it.
- **Node.js API** is the only thing that talks to ScyllaDB. The phone never talks to the database directly.
- **Nginx** stands in front of the API and passes requests to it.
- **Cloudflare Tunnel** gives you a public `https://` address without opening ports on your router.
  The tunnel connects *out* from your VM to Cloudflare, so nobody can connect *in* to ports 3000, 9042 or 8080.
- **Samba** is just a shared folder for computers on your LAN. It is not used by the app.

Every service listens on `127.0.0.1` (inside the VM only). The only way in from the internet is the tunnel.

## MySQL vs ScyllaDB, in plain words

The PDF uses MySQL. ScyllaDB stores data differently, so a few things change.
These are good points to explain in your defense.

| MySQL (the PDF) | ScyllaDB (this folder) | Why |
|---|---|---|
| database `mobile_app_db` | **keyspace** `mobile_app_db` | "Keyspace" is ScyllaDB's word for a database. |
| SQL | **CQL** | CQL looks almost like SQL (`SELECT`, `INSERT`), but has no `JOIN`. |
| `id INT AUTO_INCREMENT` | `id uuid` | ScyllaDB has no auto-increment. Each user gets a random id like `77a07e8a-86a5-...`. |
| one `users` table | two tables: `users` and `users_by_email` | In ScyllaDB you can only look a row up by its primary key. The app looks users up by **email** (register, login) and by **id** (profile), so the user is saved in both tables. |
| `email UNIQUE` | `INSERT ... IF NOT EXISTS` | ScyllaDB has no `UNIQUE`. Because `email` is the primary key of `users_by_email`, the API writes there with `IF NOT EXISTS`. ScyllaDB only writes it if the email is new, so two people can never get the same email, even at the same moment. |
| `password` column | `password_hash` column | Same thing, clearer name: it holds the bcrypt hash, never the real password. |
| `mysql2` package | `cassandra-driver` package | ScyllaDB speaks the same language as Cassandra, so it uses the Cassandra driver for Node.js. |
| `sudo apt install mysql-server` | Docker image `scylladb/scylla` | The ScyllaDB team ships it as a Docker image. |

The tables are in [`database/schema.cql`](database/schema.cql), with comments.

## What is in this folder

| File | Guide section | What it is |
|---|---|---|
| `database/schema.cql` | 7 | Creates the `mobile_app_db` keyspace and the two user tables |
| `database/setup-scylla.sh` | 6, 7 | Starts ScyllaDB in Docker and loads `schema.cql` |
| `api/db.js` | 9 | Connects to ScyllaDB |
| `api/users.js` | 10 | Every CQL query the API runs (create user, find by email, find by id) |
| `api/app.js` | 10 | Register, login, profile routes |
| `api/server.js` | 10 | Connects to ScyllaDB, then starts the API on 127.0.0.1:3000 |
| `api/.env.example` | 9 | Template for your settings and secrets file |
| `api/test/app.test.js` | 17 | Automatic tests (`npm test`), no database needed |
| `api/test/scylla.test.js` | 17 | Tests against the real ScyllaDB (`SCYLLA_TEST=1 npm test`) |
| `server-config/nginx-mobile-api.conf` | 11 | Nginx reverse proxy |
| `server-config/smb-mobilefiles.conf` | 13 | Samba shared folder |
| `server-config/mobile-api.service` | 15 | Auto-start the API on boot |
| `server-config/firewall.sh` | 16 | UFW firewall rules |
| `server-config/test-system.sh` | 17 | Checks every part, prints PASS/FAIL |
| `flutter/lib/services/api_service.dart` | 14 | Flutter code that calls the API |

## Small changes from the PDF (and why)

Besides switching to ScyllaDB, the code is the same as the PDF, with a few safety fixes you can mention in your defense:

1. **Login rate limiting** (the PDF lists it in section 16 but has no code): max 10 login/register tries per IP every 15 minutes.
2. **Email format check** and lowercase emails, so `Juan@x.com` and `juan@x.com` are the same account.
3. **Login never selects `*`**, and profile never returns the password hash.
4. The API **refuses to start** if `JWT_SECRET` was not changed.
5. Routes live in `app.js` and queries in `users.js`, so the routes can be tested without a database.
6. `cors` is not installed: a phone app does not need CORS (it is only for browsers).
7. The Flutter service has a 15 second timeout and friendly error messages when the server is off.

---

## What YOU do on your computer

I can't do these parts for you, because they happen inside your VirtualBox VM and your Cloudflare account.
Tick each one when done. If something fails, take a photo of the error and send it.

> **Typing tips, since copy-paste doesn't work in the VM window yet:**
> - Press **Tab** to finish long names for you. Type `~/phil` then Tab and it becomes `~/philsenniorbenefitsconnect/`.
> - Press the **Up arrow** to get your last command back, so you can fix a typo instead of retyping.
> - Lines starting with `#` are notes for you. Don't type them.
> - Letters and spaces must match exactly. Linux cares about capitals.

### Part A. VirtualBox + Ubuntu (guide sections 4 and 5)

1. Download **VirtualBox** and the **Ubuntu Server 26.04 ISO**.
2. Create the VM: name `Ubuntu-Database-Server`, 4096 MB RAM, 2 CPUs, 50 GB VDI dynamic disk, network **NAT**.
3. Install Ubuntu. Username `johnmerickpano` (if you pick another name, change it in `mobile-api.service` and `smb-mobilefiles.conf`). **Tick "Install OpenSSH server".**
4. After reboot, log in and run:
   ```bash
   sudo apt update
   sudo apt upgrade -y
   sudo apt install curl git nano ufw -y
   hostname -I
   ```
   Write down the IP from `hostname -I` (with NAT it is `10.0.2.15`).

> Tip: for Samba from Windows (Part G) you will later switch the VM network from NAT to **Bridged Adapter**, so your laptop can see the VM's IP.

### Part B. ScyllaDB in Docker (guide sections 6 and 7)

**1. Install Docker** (the program that runs containers):

```bash
sudo apt install docker.io -y
sudo systemctl enable --now docker
sudo docker run hello-world
```

The last command should print `Hello from Docker!`.

**2. Get this repo onto the VM:**

```bash
cd ~
git clone https://github.com/Johnmerickpano/philsenniorbenefitsconnect.git
```

**3. Start ScyllaDB and make the tables.** One script does it all:

```bash
cd ~/philsenniorbenefitsconnect/net2/database
sudo bash setup-scylla.sh
```

The first time, it downloads ScyllaDB (a few minutes), then waits about a minute for it to start.
At the end it should print:

```
Tables in mobile_app_db:
users  users_by_email
```

**What just happened:** the script ran ScyllaDB in a container named `scylla`, with
1 CPU core and 1 GB of RAM, single node, datacenter `datacenter1`. Port 9042 (ScyllaDB's port) is open
**only inside the VM**. The data is kept in a Docker volume called `scylla-data`, so it survives restarts.
Then it loaded `schema.cql`, which made the `mobile_app_db` keyspace and the two tables.
Open `setup-scylla.sh` with `nano` to read what each line does.

**4. Look inside ScyllaDB yourself** (optional, good for screenshots):

```bash
sudo docker exec -it scylla cqlsh
```

You get a `cqlsh>` prompt. Try:

```sql
USE mobile_app_db;
DESCRIBE TABLES;
SELECT * FROM users;
exit
```

Handy Docker commands:

| Command | What it does |
|---|---|
| `sudo docker ps` | Is the `scylla` container running? |
| `sudo docker logs scylla` | ScyllaDB's messages, for when something breaks |
| `sudo docker restart scylla` | Restart ScyllaDB |

### Part C. Node.js API (guide sections 8, 9, 10)

```bash
sudo apt install nodejs npm -y
node -v
```

`node -v` must say **v22 or higher**. If it is lower, install Node 22 from NodeSource instead:
`curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -` then `sudo apt install nodejs -y`.

```bash
cp -r ~/philsenniorbenefitsconnect/net2/api ~/mobile-api
cd ~/mobile-api
npm install
npm test
```

`npm test` should end with `fail 0`. Now test against the real ScyllaDB:

```bash
SCYLLA_TEST=1 npm test
```

That should also end with `fail 0` and `skipped 0`.

Make your settings file:

```bash
cp .env.example .env
openssl rand -hex 32
nano .env
chmod 600 .env
```

`openssl rand -hex 32` prints a long random text. In `nano`, put that text after `JWT_SECRET=`
(you will have to type it, so take your time; any long random text works).
Save with **Ctrl+O, Enter**, quit with **Ctrl+X**. The ScyllaDB lines are already right.
`chmod 600` makes the file readable only by you.

```bash
node server.js
```

It should print:

```
Connected to ScyllaDB
API running on port 3000
```

Press **Alt+F2** for a second console on the VM, log in, and run:

```bash
curl http://127.0.0.1:3000/
```

You should see `{"message":"Mobile Application API is running"}`.
Go back with **Alt+F1** and stop the API with **Ctrl+C**. In Part F it will run on its own.

### Part D. Nginx (guide section 11)

```bash
sudo apt install nginx -y
sudo systemctl enable --now nginx
sudo cp ~/philsenniorbenefitsconnect/net2/server-config/nginx-mobile-api.conf /etc/nginx/sites-available/mobile-api
sudo ln -s /etc/nginx/sites-available/mobile-api /etc/nginx/sites-enabled/mobile-api
sudo nginx -t                  # must say: syntax is ok / test is successful
sudo systemctl reload nginx
```

Test it later, after Part F starts the API: `curl http://127.0.0.1:8080/`

### Part E. Cloudflare Tunnel (guide section 12) — needs your account

You need:
- A free **Cloudflare account**: https://dash.cloudflare.com/
- A **domain you own**, added to Cloudflare (cheap `.xyz` or `.site` domains work). Cloudflare will tell you to change the domain's nameservers at the place you bought it. That can take a few hours.

Then:
1. Cloudflare dashboard → **Zero Trust** → **Networks** → **Tunnels** → **Create a tunnel** → type **Cloudflared**.
2. Name it `mobile-app-server`. Pick **Debian / 64-bit**.
3. Cloudflare shows a command like `sudo cloudflared service install eyJ...`. Run those commands **on the VM**. Keep that token secret (never put it in GitHub).
4. Add a **public hostname**: subdomain `api`, your domain, type **HTTP**, URL `localhost:8080`.
5. On your phone (mobile data, Wi-Fi off) open `https://api.YOUR-DOMAIN/` and you should see the "API is running" message.

> No domain yet? For a quick demo you can run `cloudflared tunnel --url http://localhost:8080`. It prints a random `https://….trycloudflare.com` address that works until you stop it. Good for testing, but the PDF expects a named tunnel on your own domain.

### Part F. Auto start on boot (guide section 15)

```bash
cd ~/philsenniorbenefitsconnect/net2/server-config
sudo cp mobile-api.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now mobile-api
sudo systemctl status mobile-api
curl http://127.0.0.1:8080/
sudo systemctl enable docker nginx cloudflared
```

`status` should say **active (running)**. Press `q` to leave it.
ScyllaDB starts on boot by itself (the script used `--restart always`).

See the API's log any time: `sudo journalctl -u mobile-api -f`

### Part G. Samba shared folder (guide section 13, optional)

```bash
sudo apt install samba samba-common-bin -y
sudo mkdir -p /srv/samba/mobile-files
sudo smbpasswd -a johnmerickpano
cd ~/philsenniorbenefitsconnect/net2/server-config
sudo sh -c 'cat smb-mobilefiles.conf >> /etc/samba/smb.conf'
sudo chown -R johnmerickpano:johnmerickpano /srv/samba/mobile-files
sudo chmod -R 770 /srv/samba/mobile-files
sudo testparm
sudo systemctl restart smbd
sudo systemctl enable smbd
```

From Windows File Explorer type `\\VM-IP\MobileFiles` (VM network must be **Bridged** for this).

### Part H. Firewall (guide section 16)

Open `server-config/firewall.sh` with `nano` and change `192.168.1.0/24` to your own LAN
(if `hostname -I` says `192.168.0.25`, use `192.168.0.0/24`). Then:

```bash
cd ~/philsenniorbenefitsconnect/net2/server-config
sudo bash firewall.sh
ss -ltn | grep 9042
```

The last line must show `127.0.0.1:9042`. That means ScyllaDB only accepts connections from inside the VM
(the PDF does the same for MySQL with `bind-address = 127.0.0.1`).

> **Why not just block 9042 in UFW?** Docker skips UFW rules for the ports it opens. So the safe way is
> what `setup-scylla.sh` does: `-p 127.0.0.1:9042:9042`, which only opens the port inside the VM.

**Optional extra: ScyllaDB passwords.** Out of the box ScyllaDB has no password, which is OK here because
only the VM itself can reach it. If your teacher wants one, ask me and I'll add the steps
(it needs ScyllaDB started with `--authenticator PasswordAuthenticator`, then `DB_USER` and `DB_PASSWORD` in `.env`;
the API already supports them).

### Part I. Test everything (guide section 17)

```bash
cd ~/philsenniorbenefitsconnect/net2/server-config
bash test-system.sh https://api.YOUR-DOMAIN
```

It prints PASS/FAIL for ScyllaDB, Node, Nginx, Cloudflare, firewall, register, login, and profile.
Screenshot the output for your documentation. Then look at the saved users:

```bash
sudo docker exec -it scylla cqlsh -e "SELECT id, fullname, email, created_at FROM mobile_app_db.users;"
```

### Part J. Flutter (guide section 14)

This is already done in the real PhilSenior app, `frontend/apps/mobile/`:

| File | What it does |
|---|---|
| `lib/services/api_service.dart` | `ApiService.register`, `login`, `getProfile` (http + jsonEncode/jsonDecode) |
| `lib/services/token_storage.dart` | Saves the login token in secure storage (Android Keystore), not SharedPreferences |
| `lib/account_screens.dart` | Sign in, Create an account and My account screens |
| `lib/home_screen.dart` | New button **Sign in or create an account** under "How we protect your data" |

The packages `http` and `flutter_secure_storage` are already in `pubspec.yaml` (that is what `flutter pub add` does).

**Where to change the server address.** A Quick Tunnel gets a new address each time it restarts.
Open `frontend/apps/mobile/lib/services/api_service.dart` and change the `defaultValue` line
(no `/` at the end). Or leave the file alone and pass it when you run:

```powershell
flutter run --dart-define=NET2_API_URL=https://NEW-ADDRESS.trycloudflare.com
```

**Run it** (from the project root, in PowerShell):

```powershell
cd frontend
flutter pub get
cd apps\mobile
flutter run
```

Then tap **Sign in or create an account** on the home screen, create an account (password 8+ characters),
sign in, and you will see your name and email from `GET /api/profile`.
Test on a real phone using **mobile data** to prove it works from outside your network.

`flutter/lib/services/` in this folder is the same code as a plain copy-paste example for the guide.

### Part K. "Check my record" in the senior app (OSCA backend)

The app's home screen looks up a senior by **OSCA ID + birth date**. That lookup does not use the
Node API: it uses the OSCA backend (Go, in `backend/`). This part runs it on the same VM, using your
`scylla` container with its own keyspace `psbc`, and adds 5 **demo** seniors so you can test.

```bash
cd ~/philsenniorbenefitsconnect
git checkout main
git pull
sudo bash net2/osca/setup-osca-backend.sh
sudo cp net2/server-config/nginx-mobile-api.conf /etc/nginx/sites-available/mobile-api
sudo nginx -t && sudo systemctl reload nginx
```

Check it (should print `Juan Dela Cruz`):

```bash
curl -s -X POST http://127.0.0.1:8080/api/v1/public/lookup -H 'Content-Type: application/json' -d '{"osca_id":"DEMO-0001","birth_date":"1950-03-15"}'
```

Demo seniors to type in the app:

| OSCA ID | Birth date |
|---|---|
| DEMO-0001 | March 15, 1950 |
| DEMO-0002 | July 22, 1948 |
| DEMO-0003 | November 2, 1955 |
| DEMO-0004 | January 30, 1945 |
| DEMO-0005 | September 9, 1952 |

Then rebuild the APK on your PC with your tunnel address (one address is enough for the lookup and sign in):

```powershell
cd frontend\apps\mobile
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-TUNNEL.trycloudflare.com
```

The backend restarts by itself after a reboot (`--restart always`). Its secrets are in `/etc/psbc/backend.env`.
If it fails: `sudo docker logs psbc-backend`.

### Part L. OSCA staff web dashboard

The dashboard is where OSCA staff add and edit senior records. It is served by Nginx on the VM at
`https://YOUR-TUNNEL.trycloudflare.com/dashboard/`, from the same address as the API, so its
sign-in cookies work. Do Part K first.

**1. On your PC** (PowerShell), build it and copy it to the VM:

```powershell
cd C:\Users\ronel\philsenniorbenefitsconnect\frontend\apps\dashboard
flutter build web --release --no-web-resources-cdn --base-href /dashboard/ --dart-define=API_BASE_URL=same-origin
scp -P 2222 -r build\web johnmerickpano@127.0.0.1:~/dashboard-web
```

`same-origin` means the dashboard uses whatever address it was opened from, so you do **not** rebuild it
when the tunnel address changes. (To copy a newer build later, first delete the old one on the VM:
`rm -rf ~/dashboard-web`.)

**2. On the VM** (SSH):

```bash
cd ~/philsenniorbenefitsconnect
git pull
sudo bash net2/osca/setup-dashboard.sh ~/dashboard-web
sudo cp net2/server-config/nginx-mobile-api.conf /etc/nginx/sites-available/mobile-api
sudo nginx -t && sudo systemctl reload nginx
```

The script asks for the first OSCA Head account: staff ID (Enter for `OSCA-0001`), full name and a
password of 10+ characters that does not contain the staff ID.

**3.** Open `https://YOUR-TUNNEL.trycloudflare.com/dashboard/` in Chrome, sign in, and choose a new password.
You will see the 5 demo seniors under **Beneficiary Records**. Records you add there can be looked up in the app.

## Common problems

| Problem | Fix |
|---|---|
| `setup-scylla.sh` says ScyllaDB did not start | Run `sudo docker logs scylla` and look at the last lines. If it mentions memory, give the VM more RAM (4096 MB). |
| `permission denied ... docker.sock` | You forgot `sudo` in front of `docker`. |
| `Could not start the API: All host(s) tried for query failed` | ScyllaDB is off or still starting. Check `sudo docker ps`, wait a minute, try again. |
| `Keyspace 'mobile_app_db' does not exist` | The tables were not made. Run `sudo bash setup-scylla.sh` again. |
| `API running` never shows, error about `JWT_SECRET` | You didn't change it in `.env`. Run `openssl rand -hex 32` and put it in. |
| `curl :8080` gives `502 Bad Gateway` | Nginx is fine but the API is off: `sudo systemctl status mobile-api`. |
| Public URL gives Cloudflare error 1033 | Tunnel is down: `sudo systemctl status cloudflared`. |
| Login says `Too many attempts` | Rate limit. Wait 15 minutes or restart the API. |
| Windows can't open `\\IP\MobileFiles` | Switch VM network to Bridged, use the new IP, check the firewall LAN range. |
