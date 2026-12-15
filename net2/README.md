# NET2: Host the PhilSenior API online (step by step)

This folder follows the **NET2 Complete Implementation Guide** (Ubuntu Server + MySQL + Node.js + Nginx + Cloudflare Tunnel + Samba).
It is separate from the main Go + ScyllaDB app, so nothing there changes.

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
                                           MySQL  :3306   (mobile_app_db)
```

- **MySQL** keeps the data (the `users` table).
- **Node.js API** is the only thing that talks to MySQL. The phone never talks to MySQL directly.
- **Nginx** stands in front of the API and passes requests to it.
- **Cloudflare Tunnel** gives you a public `https://` address without opening ports on your router.
  The tunnel connects *out* from your VM to Cloudflare, so nobody can connect *in* to ports 3000, 3306 or 8080.
- **Samba** is just a shared folder for computers on your LAN. It is not used by the app.

Every service listens on `127.0.0.1` (inside the VM only). The only way in from the internet is the tunnel.

## What is in this folder

| File | Guide section | What it is |
|---|---|---|
| `database/schema.sql` | 7 | Creates the database, the `mobileuser` account and the `users` table |
| `api/db.js` | 9 | MySQL connection pool |
| `api/app.js` | 10 | Register, login, profile routes |
| `api/server.js` | 10 | Starts the API on 127.0.0.1:3000 |
| `api/.env.example` | 9 | Template for your secrets file |
| `api/test/app.test.js` | 17 | Automatic tests (`npm test`), no MySQL needed |
| `server-config/nginx-mobile-api.conf` | 11 | Nginx reverse proxy |
| `server-config/smb-mobilefiles.conf` | 13 | Samba shared folder |
| `server-config/mobile-api.service` | 15 | Auto-start the API on boot |
| `server-config/firewall.sh` | 16 | UFW firewall rules |
| `server-config/mysqld-bind.cnf` | 16 | Keep MySQL local only |
| `server-config/test-system.sh` | 17 | Checks every part, prints PASS/FAIL |
| `flutter/lib/services/api_service.dart` | 14 | Flutter code that calls the API |

## Small changes from the PDF (and why)

The code is the same as the PDF, with a few safety fixes you can mention in your defense:

1. **Login rate limiting** (the PDF lists it in section 16 but has no code): max 10 login/register tries per IP every 15 minutes.
2. **Email format check** and lowercase emails, so `Juan@x.com` and `juan@x.com` are the same account.
3. **Login never selects `*`**, and profile never returns the password hash.
4. The API **refuses to start** if `JWT_SECRET` was not changed.
5. Routes live in `app.js` so they can be tested without MySQL. `server.js` just starts it.
6. `cors` is not installed: a phone app does not need CORS (it is only for browsers).
7. The Flutter service has a 15 second timeout and friendly error messages when the server is off.

---

## What YOU do on your computer

I can't do these parts for you, because they happen inside your VirtualBox VM and your Cloudflare account.
Tick each one when done. If something fails, copy the error and send it to me.

### Part A. VirtualBox + Ubuntu (guide sections 4 and 5)

1. Download **VirtualBox** and the **Ubuntu Server 24.04 ISO** (links are in the PDF, section 3).
2. Create the VM: name `Ubuntu-Database-Server`, 4096 MB RAM, 2 CPUs, 50 GB VDI dynamic disk, network **NAT**.
3. Install Ubuntu. Username `admin` (if you pick another name, change `admin` in `mobile-api.service` and `smb-mobilefiles.conf`). **Tick "Install OpenSSH server".**
4. After reboot, log in and run:
   ```bash
   sudo apt update && sudo apt upgrade -y
   sudo apt install curl wget git unzip nano net-tools ufw -y
   lsb_release -a
   hostname -I
   ```
   Write down the IP from `hostname -I`.

> Tip: for Samba from Windows (Part G) you will later switch the VM network from NAT to **Bridged Adapter**, so your laptop can see the VM's IP.

### Part B. MySQL (guide sections 6 and 7)

```bash
sudo apt install mysql-server -y
sudo systemctl enable --now mysql
sudo systemctl status mysql        # must say: active (running)
```

Get this repo onto the VM:

```bash
cd ~
git clone https://github.com/Johnmerickpano/philsenniorbenefitsconnect.git
```

Open `~/philsenniorbenefitsconnect/net2/database/schema.sql` with `nano`, **change the password**, then run it:

```bash
nano ~/philsenniorbenefitsconnect/net2/database/schema.sql
sudo mysql < ~/philsenniorbenefitsconnect/net2/database/schema.sql
mysql -u mobileuser -p mobile_app_db -e "SHOW TABLES;"   # should show: users
```

**What just happened:** you made a database, a user that can only touch that database, and the `users` table.

### Part C. Node.js API (guide sections 8, 9, 10)

```bash
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt install nodejs -y
node -v && npm -v

cp -r ~/philsenniorbenefitsconnect/net2/api ~/mobile-api
cd ~/mobile-api
npm install
npm test                       # all tests should pass

cp .env.example .env
openssl rand -hex 32           # copy the long text it prints
nano .env                      # put that text in JWT_SECRET, and your MySQL password in DB_PASSWORD
chmod 600 .env                 # only you can read the secrets file

node server.js                 # should print: API running on port 3000
```

In a **second terminal** (Alt+F2 on the VM, or SSH):

```bash
curl http://127.0.0.1:3000/
# {"message":"Mobile Application API is running"}
```

Stop the API with Ctrl+C. In Part F it will run on its own.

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
sudo cp ~/philsenniorbenefitsconnect/net2/server-config/mobile-api.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now mobile-api
sudo systemctl status mobile-api          # active (running)
curl http://127.0.0.1:8080/               # Nginx -> API works
sudo systemctl enable mysql nginx cloudflared
```

See the API's log any time: `sudo journalctl -u mobile-api -f`

### Part G. Samba shared folder (guide section 13, optional)

```bash
sudo apt install samba samba-common-bin -y
sudo mkdir -p /srv/samba/mobile-files
sudo smbpasswd -a admin
sudo sh -c 'cat ~admin/philsenniorbenefitsconnect/net2/server-config/smb-mobilefiles.conf >> /etc/samba/smb.conf'
sudo chown -R admin:admin /srv/samba/mobile-files
sudo chmod -R 770 /srv/samba/mobile-files
sudo testparm
sudo systemctl restart smbd && sudo systemctl enable smbd
```

From Windows File Explorer type `\\VM-IP\MobileFiles` (VM network must be **Bridged** for this).

### Part H. Firewall and MySQL lock-down (guide section 16)

Open `server-config/firewall.sh` and change `192.168.1.0/24` to your own LAN (if `hostname -I` says `192.168.0.25`, use `192.168.0.0/24`). Then:

```bash
sudo bash ~/philsenniorbenefitsconnect/net2/server-config/firewall.sh
grep bind-address /etc/mysql/mysql.conf.d/mysqld.cnf     # must be 127.0.0.1
sudo systemctl restart mysql
```

### Part I. Test everything (guide section 17)

```bash
bash ~/philsenniorbenefitsconnect/net2/server-config/test-system.sh https://api.YOUR-DOMAIN
```

It prints PASS/FAIL for MySQL, Node, Nginx, Cloudflare, firewall, register, login, and profile.
Screenshot the output for your documentation. Then check the database:

```bash
mysql -u mobileuser -p mobile_app_db -e "SELECT id, fullname, email, created_at FROM users;"
```

### Part J. Flutter (guide section 14)

1. In your Flutter project: `flutter pub add http`
2. Copy `flutter/lib/services/api_service.dart` into `lib/services/`.
3. Change `baseUrl` to `https://api.YOUR-DOMAIN`.
4. Call it from your login/register buttons like in `flutter/lib/services/usage_example.dart`.
5. Test on a real phone using **mobile data** to prove it works from outside your network.

## Common problems

| Problem | Fix |
|---|---|
| `API running` never shows, error about `JWT_SECRET` | You didn't change it in `.env`. Run `openssl rand -hex 32` and paste it in. |
| `Access denied for user 'mobileuser'` | Password in `.env` is not the same as in `schema.sql`. |
| `curl :8080` gives `502 Bad Gateway` | Nginx is fine but the API is off: `sudo systemctl status mobile-api`. |
| Public URL gives Cloudflare error 1033 | Tunnel is down: `sudo systemctl status cloudflared`. |
| Login says `Too many attempts` | Rate limit. Wait 15 minutes or restart the API. |
| Windows can't open `\\IP\MobileFiles` | Switch VM network to Bridged, use the new IP, check the firewall LAN range. |
