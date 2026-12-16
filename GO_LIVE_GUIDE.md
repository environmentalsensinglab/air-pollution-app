# Going live: the step-by-step guide

This guide covers every step from "it runs on the developer's computer" to "the lab owns it and it runs on the internet". Do the steps in order. Each one says **who** does it and **how you know it's done**.

For the background behind a step (options compared, prices, legal notes), follow the link to `LAB_PRODUCTION_GUIDE.md`. People will use the app mostly as a website on their phones, added to the home screen. The phone app stores are not part of this plan.

**Who:**
- **Supervisor:** the lab head, or whoever holds the lab's accounts and pays. Every payment is the supervisor's. Their own step-by-step buying guide is [SUPERVISOR_PURCHASES.md](SUPERVISOR_PURCHASES.md).
- **Developer:** you. You set up what the supervisor bought.
- **Claude:** work done in a coding session, as a pull request you review.

**Golden rules, for every step:**
- **Accounts belong to the lab.** Every account uses the lab email address, never a personal one.
- **Secrets live in two places only:** the lab's password manager and the server's `.env.prod` file. A secret is any password, key, token or recovery code. They never go in chat, email, git, screenshots or documents. The table below says where each one goes.
- **If a secret ends up anywhere else, replace it.** Create a new one and delete the old one. Deleting the message is not enough.
- **2-Step Verification goes on everywhere it is offered.**
- **At least two people can get into every account.**

---

## Where every secret lives

| Secret | Kept in | Notes |
|---|---|---|
| Logins to every service: lab Google, GitHub, registrar, Hetzner, PurpleAir, MapTiler, Backblaze | **Password manager** (Bitwarden, the shared "Air Quality App" collection) | One entry per service, with its 2FA recovery codes in the entry's notes |
| The password manager's own master password | Each person's memory, plus a sealed paper copy kept by the supervisor | Without it nobody can open the vault |
| Lab Google backup codes | Printed and kept by the supervisor, **and** in the vault | Needed if both phones are lost |
| Server settings: database and Redis passwords, `SECRET_KEY`, `DATA_ENCRYPTION_KEYS`, email App Password, MapTiler server key | `/opt/air/.env.prod` **on the server only** (readable by its owner only), and a copy in the vault as a secure note | Created on the server in step 9; never sent anywhere else |
| The PurpleAir key in use | **Inside the app**: Research → Admin options → PurpleAir keys, stored encrypted in the database | The vault keeps a copy. `.env.prod` holds a fallback |
| Backblaze key for backups | `/opt/air/backup.env` on the server (readable by its owner only), and the vault | Limited to the one backup bucket. Kept out of `.env.prod`, so the app's containers never see it |
| The MapTiler **web** key | **Not a secret.** Every visitor's browser sees it, so it is locked to your domain in MapTiler instead | Goes into the web build. Never written in the code (the repository is public) |
| Your SSH key (to log in to the server) | Your own computer only, with a passphrase | Only its public half goes on the server |
| The server's deploy key (to download the code) | The server only | Read-only access to the repository |
| GitHub's deploy key (step 11) | Its private half: GitHub → repository Settings → Secrets and variables → Actions (`DEPLOY_SSH_KEY`). Its public half: the server, locked to the deploy script | It can only upload, deploy, roll back and show status. Never in workflow files |
| Development keys on your computers | `backend/.env` and `mobile/dart_defines.json`, both ignored by git | Use them for development only |

---

## Overview

| # | Step | Who | Roughly how long |
|---|---|---|---|
| 1 | Decide the names and the hosting | Supervisor and developer | 1 meeting |
| 2 | Lab email account and password manager | Supervisor, with developer | 1 hour |
| 3 | Make the code safe to publish | Developer | 1 hour |
| 4 | GitHub organisation, move the code, make it public | Supervisor, then developer | 1 hour |
| 5 | The purchases: domain, server account, backup storage, PurpleAir points | Supervisor (with [SUPERVISOR_PURCHASES.md](SUPERVISOR_PURCHASES.md)) | 1 to 2 hours, one sitting |
| 6 | Set up the services that were bought | Developer | 1 to 2 hours |
| 7 | Finish the remaining code | Claude and developer | A few PRs |
| 8 | Create the server and point the domain at it | Developer | Half a day |
| 9 | Settings file, data and first start | Developer | Half a day |
| 10 | Register the admins and set up the app | Developer and supervisor | 1 hour |
| 11 | Backups and monitoring | Developer | 2 hours |
| 12 | Pilot with testers, then public launch | Everyone | 2 to 4 weeks |
| 13 | Clean up and hand over | Developer and supervisor | 1 hour |

Steps 3 to 7 can overlap. Step 5 can happen any time before step 8.

---

## Step 1: Decide (supervisor and developer)

These answers are hard to change later, so settle them first.

1. **The app's name** in English and Hebrew. Today it is "Air Quality Monitor" ("ניטור איכות אוויר").
2. **The web address (domain).** It is printed on QR codes and saved on every phone that adds the app to its home screen. If it changes, every phone must add the app again. Keep it short, in plain English letters and easy to say aloud. Choose one of three kinds:
   - **`.org` or `.com`** (for example `air-quality-lab.org`). Easiest to buy, about 10 to 15 USD a year. Recommended.
   - **`.org.il` or `.co.il`.** Bought through an Israeli registrar, and needs an Israeli connection. About 10 to 40 USD a year.
   - **A free sub-address of the university** (for example `air.<university>.ac.il`), from the university's IT department. It costs nothing but takes their time, and the IT department controls it.

   Details: `LAB_PRODUCTION_GUIDE.md` section 4.4.
3. **Where the server runs:** Hetzner Cloud in Germany or Finland, about 5 to 10 EUR a month. If the university later offers a server, it can move there. If the data must stay in Israel, choose AWS, Google or Azure in Tel Aviv instead. The steps are the same, only the price changes (section 5).
4. **Old data:** import the readings collected since September 2026 into production (recommended), or start empty.
5. **The code will be public on GitHub** (decided). Public code is free, can be cited in papers, and gets free protection of `main` and free secret scanning. Step 3 makes sure no secret is published with it.
6. **A second administrator** (for example the supervisor). One is the minimum, but two survive one person leaving.

**Done when:** the answers are written down in the password manager's notes.

---

## Step 2: The lab account and the password manager (supervisor, developer helps)

1. **Create one lab Google account** (Gmail), for example `airquality.lab@gmail.com`. It will be:
   - the app's first administrator;
   - the address the app sends emails from;
   - the owner of GitHub, Hetzner, the domain, PurpleAir, MapTiler and Backblaze.
2. **Turn on 2-Step Verification** (Google Account → Security). Use an authenticator app (Google Authenticator or Microsoft Authenticator) and **scan the same QR code on both the supervisor's and the developer's phones** during setup. Then either of you can sign in. Print the **backup codes**; the supervisor keeps them.
3. **Create a password manager vault.** Bitwarden's free plan for organisations covers two people. Create an organisation and one collection called "Air Quality App", and give both of you access. Everything in the "Where every secret lives" table goes there.
4. Put the lab account's password and backup codes in the vault.

**Done when:** you can both open the vault and see the lab account in it, and both phones show codes for the lab account.

---

## Step 3: Make the code safe to publish (developer)

The scan of the whole history (all 74 commits) found these real keys. They are removed from today's files, but anyone can read old commits of a public repository, so each one must be **made useless** before going public:

1. **The three old PurpleAir keys** (they start `F81C`, `FBAC` and `9BC1`): delete them on develop.purpleair.com.
2. **The MapTiler key** that was written in the app's code:
   - Merge PR #25 (`public-repo-safety`), which takes the key out of the code.
   - In the MapTiler dashboard, create a new key and put it in `mobile/dart_defines.json` on both computers (see README).
   - Delete the old key.
3. **The development `SECRET_KEY`:** if your `backend/.env` uses the example value from the old setup docs, generate a new one. This only matters on your computer.
4. **Check that nothing else is left.** Install gitleaks (Mac: `brew install gitleaks`; Windows: `winget install gitleaks`), then run it in the repository:

   ```bash
   gitleaks git . --config .gitleaks.toml --redact
   ```

   It should list only the keys in points 1 to 3, now dead. From PR #25 on, CI runs the same check on every pull request.
5. **Your email address:** every commit shows the author's email, and all of them use your personal Gmail. If you'd rather it weren't public from now on, go to GitHub → Settings → Emails, turn on "Keep my email address private", and run `git config --global user.email <the noreply address GitHub shows>`. Old commits keep the old address.

**Done when:** the old keys are deleted at PurpleAir and MapTiler, PR #25 is merged, and gitleaks finds nothing new.

---

## Step 4: GitHub organisation, moving the code, going public (supervisor, then developer)

1. **Supervisor:**
   - Sign up for GitHub with the lab email and turn on 2FA.
   - Create a free **organisation**, for example `airquality-lab`.
   - Add a second owner: the supervisor's own GitHub user.
   - Invite the developer as an **owner** for the move. They become a member again in point 6.
   - Organisation settings → Authentication security → **require two-factor authentication**.
2. **Developer:** in the repository, go to Settings → General → Danger Zone → **Transfer ownership**, and type the organisation's name. GitHub redirects the old address, so nothing breaks.
3. **Developer: on every computer with a copy** (Mac and Windows):

   ```bash
   git remote set-url origin https://github.com/<org>/<repo>.git
   ```

4. **Developer:** only after step 3 is done, go to Settings → General → Danger Zone → **Change visibility → Public**.
5. **Developer:** in the now-public repository:
   - **Settings → Code security:** turn on **Secret scanning** and **Push protection**. GitHub will then refuse a push that contains a known kind of key.
   - **Settings → Rules** (or Branches): protect `main`. Require a pull request, require the `backend`, `mobile` and `secrets` checks to pass, and block force pushes.
6. **Supervisor:** change the developer back from owner to member, with the **Maintain** role on the repository.

**Done when:** the repository is public under the organisation, a test pull request shows green `backend`, `mobile` and `secrets` checks, and `main` is protected.

Details: `LAB_PRODUCTION_GUIDE.md` section 7.

---

## Step 5: The purchases (supervisor)

The supervisor does all the buying in one sitting with **[SUPERVISOR_PURCHASES.md](SUPERVISOR_PURCHASES.md)**: plain step-by-step instructions, with no technical setup in them. Each account is opened with the lab Google account, and each login goes into the vault. The supervisor then tells you "done"; the passwords are already in the vault, so nothing secret is sent.

What is bought, and why:

| What | Why | When |
|---|---|---|
| **The domain** | The app's address | **First, and early.** It needs nothing else, and buying it early reserves the name. Its records are pointed at the server later, in step 8 |
| **A Hetzner account with a payment card** | The server | Any time before step 8. The account itself costs nothing: Hetzner charges by the hour only once a server exists, and you create the server in step 8 |
| **A Backblaze B2 account** | Backup storage, explained below | Any time before step 11. The first 10 GB are free, which is probably all you'll ever use |
| **PurpleAir points** | The sensor data | Before the pilot. The amount comes from real use (step 12) |

MapTiler stays on the free plan, and GitHub, email and monitoring are free.

### What "backup storage" means

Every night the server saves a copy of the database (all readings, accounts and settings) as one file. That copy must live **outside the server**. If the server breaks, is hacked, or someone deletes data by mistake, the copy is still there and the app can be rebuilt from it in about an hour.

Hetzner's own backups (turned on in step 8) are a second safety net: a picture of the whole server, kept by Hetzner. They sit in the same account, though, so if that account is locked or broken into, they go with it. Backblaze B2 is a separate company that stores files. Ours is a private "bucket" (a folder only the server's key can write to), and a year of nightly copies fits in the free 10 GB.

---

## Step 6: Set up the services that were bought (developer)

Log in to each one with the lab account (from the vault). Turn on 2FA where the supervisor hasn't, and save every key you create in the vault.

1. **Domain:** in the registrar's account, check that **auto-renew** and the **registrar lock** are on, and that the contact email is the lab's. Don't add any records yet (step 8).
2. **PurpleAir:**
   - On develop.purpleair.com, sign in with the lab account, create a project and a **READ** API key.
   - Save the key in the vault. It goes into the app in step 10.
   - Points are tied to the account that bought them. If the old points are in a personal account, email `contact@purpleair.com` to ask whether they can be moved.
3. **MapTiler:**
   - Sign in at cloud.maptiler.com with the lab account.
   - Create the key for the website and, under "Allowed HTTP origins", allow only your domain plus `http://localhost:8080` (for development).
   - If the plan allows a second key, create one for the server's place search (`MAPTILER_SERVER_KEY`). The free plan gives one key; then use the same key for both.
4. **Backblaze B2:**
   - Buckets → **Create a bucket**: name it `air-quality-backups` (names are global; add something if it's taken), choose **Private**, and turn encryption on.
   - How many nightly copies are kept is set by the backup script (step 7.4), not here.
   - Application Keys → **Add a new key**: allow access to that bucket only, with read and write. The key is shown **once**, so copy it straight into the vault. The server uses it in step 11.

**Done when:** the vault has the PurpleAir READ key, the MapTiler key (locked to your domain) and the Backblaze key, and the domain shows auto-renew on.

---

## Step 7: Finish the remaining code (Claude and developer)

These are the roadmap steps still open in `HANDOVER.md`. Each is a branch and a pull request you try and merge.

1. **Admin screens:** PR #23. **Repository safety:** PR #25.
2. **Performance** (`phase-p-performance`): measure, then speed up the slow parts.
3. **Home page, phone layout and "add to home screen"** (`phase-r-dashboard-pwa`). This matters most, since phones are the main way people will use the app. Claude shows you the layout first.
4. **Deploy kit** (`phase-d-deploy`, done). It makes steps 8 to 11 mostly copy and paste:
   - `deploy/setup-server.sh`: prepares the server;
   - `deploy/deploy.sh`: backs up the database, deploys, checks, and goes back by itself on failure;
   - `deploy/backup.sh` and `deploy/restore-test.sh`: nightly copies to Backblaze, and the proof they restore;
   - `.github/workflows/deploy.yml`: deploys every merge to main;
   - [TESTER_GUIDE.md](TESTER_GUIDE.md): the one-page guide for testers, in English and Hebrew.
5. **Identity** (a small PR, once step 1 is decided):
   - the app's name;
   - the domain in the settings;
   - the icon;
   - the organisation's name, contact email and address, which the privacy, terms and accessibility pages print.

**Done when:** all of these are merged and CI is green.

---

## Step 8: Create the server and point the domain at it (developer)

1. **Create the server** in Hetzner Cloud Console → the project → **Add server**:
   - **Location:** Germany (Falkenstein or Nuremberg) or Finland (Helsinki).
   - **Image:** Ubuntu 24.04.
   - **Type:** shared vCPU, x86, **2 vCPU and 4 GB RAM** (CX23 at the time of writing; Hetzner renames plans, so choose by these numbers).
   - **Networking:** public IPv4 and IPv6 both on.
   - **SSH key:** add yours (the public half, `~/.ssh/id_ed25519.pub`; create it first with `ssh-keygen -t ed25519` if you don't have one). Never use password login.
   - **Backups:** on (about 20 % on top of the price).
   - **Name:** `air-prod`.

   Write the server's **IPv4** and **IPv6** addresses in the vault.
2. **Prepare the machine** with the setup script. Log in as root once, read the script, then run it with the repository's address:

   ```bash
   ssh root@<server IPv4>
   curl -fsSLO https://raw.githubusercontent.com/<org>/<repo>/main/deploy/setup-server.sh
   less setup-server.sh
   bash setup-server.sh https://github.com/<org>/<repo>.git
   ```

   It does, and is safe to run again:
   - updates, and automatic security updates from then on;
   - a firewall that allows only ports 22, 80 and 443 (443 for both TCP and UDP; UDP carries HTTP/3);
   - the user `air`, which gets your SSH key; root login and password login are then switched off;
   - Docker with the Compose plugin, git, brotli and rclone;
   - 2 GB of swap;
   - the code in `/opt/air`;
   - the nightly backup and the quarterly restore test in cron (they wait until step 11 gives them a key).

   From now on log in as `ssh air@<server IPv4>`.
3. **Point the domain at the server.** In the registrar's account, open the domain's **DNS** settings:
   - Delete any "parking" records the registrar created for the bare domain or `www`.
   - Add an **A** record: host `@` (the bare domain), value = the server's IPv4.
   - Add an **AAAA** record: host `@`, value = the server's IPv6.
   - Optionally add the same two for host `www`.
   - Leave the TTL at the default.

   Wait until `nslookup <domain>` shows the server's address. It takes minutes to a few hours, and HTTPS can't start before it.
4. **The code** is already in `/opt/air`: the setup script cloned it. The repository is public, so the server needs no key to download it.

**Done when:** you can log in as `air` with your SSH key, `nslookup` shows the server's address, and the code is in `/opt/air`.

---

## Step 9: Settings file, data, first start (developer)

Everything here happens **on the server**, so the secrets never leave it, except for the copy in the vault.

1. **Create the settings file:**

   ```bash
   cd /opt/air && cp .env.prod.example .env.prod && chmod 600 .env.prod
   ```

   Fill in every value. The template explains each one, and section 17 lists them all.
   - **Passwords and keys:** generate `POSTGRES_PASSWORD`, `REDIS_PASSWORD` and `SECRET_KEY` with the command in the file.
   - **Encryption key:** create `DATA_ENCRYPTION_KEYS` with the one-line command in the file. It writes the key straight into the file without showing it. Losing it means the saved PurpleAir keys must be entered again.
   - **Your domain:** put it in `SITE_ADDRESS`, `CORS_ORIGINS`, `ALLOWED_HOSTS` and `PUBLIC_APP_URL` (with `https://` where the template shows it).
   - **API keys:** `PURPLEAIR_API_KEY` is the lab's READ key (the fallback) and `MAPTILER_SERVER_KEY` is the MapTiler key.
   - **Email:** in the lab Google account, go to Security → **App passwords** (needs 2-Step Verification) and create one called "Air Quality server". Put it in `SMTP_PASSWORD`, put the lab Gmail address in `SMTP_USERNAME`, and leave port `587` as it is.
   - **Name for exports:** set `ORGANIZATION_NAME` to the lab's name, which researcher exports credit.
2. **Copy the finished file into the vault** as a secure note. Open it with `nano` and copy it in; it must never pass through chat or email.
3. **Old data** (if step 1.4 said import), **before the first start**. The API sets up an empty database the first time it starts, so the import comes first.
   - On the Mac, dump the database and copy the file to the server with `scp`.
   - On the server, start only the database, restore the dump, then continue.
   - Commands: `LAB_PRODUCTION_GUIDE.md` section 6.8.
   - Afterwards delete every copy of the dump, including the `backup-*.dump` files in the Mac's project folder. They contain account password hashes.
4. **The first start** is the first deploy from GitHub. Set up the deploy (step 11, point 1), then in GitHub open **Actions → Deploy → Run workflow** on `main`. GitHub builds the web app with your domain and MapTiler key, sends it to the server, and the server starts everything and checks it. The run takes about 10 minutes the first time, while the server builds its images.

   Without GitHub (for example to test before the deploy key exists): build the web app on your Mac, send it, and deploy by hand:

   ```bash
   # On the Mac, from the project folder, at the commit that is on main:
   cd mobile && flutter build web --release --no-web-resources-cdn --dart-define-from-file=dart_defines.prod.json && cd ..
   deploy/precompress.sh mobile/build/web
   SHA=$(git rev-parse HEAD)
   tar -czf - -C mobile/build/web . | ssh air@<server> "mkdir -p /opt/air/web/incoming && cat > /opt/air/web/incoming/$SHA.tar.gz"
   ssh air@<server> "/opt/air/deploy/deploy.sh deploy $SHA"
   ```

   (`dart_defines.prod.json` holds `API_BASE_URL` = `https://<domain>` and the MapTiler web key; it is ignored by git.)

5. **Check it works.** The deploy already checked the site from the server. Also check by hand:
   - `https://<domain>` opens with a padlock and shows the map;
   - `https://<domain>/api/v1/health/data` answers `"ok":true` after 5 to 10 minutes (it needs the PurpleAir key from step 10);
   - `/opt/air/deploy/deploy.sh status` shows every container running.

**Done when:** all three checks pass.

---

## Step 10: Register the admins and set up the app (developer and supervisor)

There is no sign-up page. The first admin is created on the server, and everyone else is invited from the app.

1. **Developer: create the first admin,** the lab account:

   ```bash
   cd /opt/air
   docker compose -f docker-compose.prod.yml exec api python create_admin.py --email <lab gmail> --name "<Lab name>"
   ```

   It asks for a password (at least 10 characters). Generate one in the vault and keep it there.
2. **Log in** at `https://<domain>` with the lab account. The **Research** tab appears, with **Admin options** at its top.
3. **Research → Admin options → PurpleAir keys:** add the lab's READ key with "Use it now" ticked. The app checks it with PurpleAir and stores it encrypted.
4. **Research → Admin options → Polling areas:**
   - Check that the Modiin area is there.
   - To add an area, search for the place on the map, then use its outline or tap two corners.
   - Press **check sensors and cost** before saving.
5. **Research → Admin options → Settings:** confirm the polling interval (5 minutes) and retention (365 days).
6. **Research → Admin options → Users → Invite:**
   - Invite the supervisor as **Administrator** (step 1.6).
   - Then invite the researchers as **Researcher**.

   Each person gets an email with a link valid for 72 hours.
7. **Test the email:** invite a spare address of your own and check that the email arrives. If it doesn't, look in spam, then check the `SMTP_*` settings and the API log (`docker compose -f docker-compose.prod.yml logs api`).
8. **Research → Admin options → System status:** everything is green, and PurpleAir points are shown.

**Done when:** two admins can log in, a researcher accepted an invitation, and the status page is all normal.

---

## Step 11: Safety nets (developer)

1. **Automatic deploys from GitHub.** Every merge to `main` then reaches the site by itself, about 10 minutes after CI passes.
   - **The deploy key.** On your own computer, create a key used only by GitHub: `ssh-keygen -t ed25519 -N "" -C github-deploy -f ~/air-deploy-key`. Put its public half on the server, locked to the deploy script:

     ```bash
     ssh air@<server> "sudo bash /opt/air/deploy/setup-server.sh --deploy-key '$(cat ~/air-deploy-key.pub)'"
     ```

   - **GitHub settings** (repository → Settings → Secrets and variables → Actions). Secrets: `DEPLOY_SSH_KEY` (paste the whole private file `~/air-deploy-key`) and `MAPTILER_WEB_KEY`. Variables: `DOMAIN` (just the name, like `air.example.org`), `DEPLOY_HOST` (the server's IPv4), `DEPLOY_KNOWN_HOSTS` (the output of `ssh-keyscan -t ed25519 <server IPv4>`), the lab details `ORG_NAME`, `CONTACT_EMAIL`, `POSTAL_ADDRESS`, `ACCESSIBILITY_COORDINATOR`, `ACCESSIBILITY_EMAIL`, `LEGAL_VENUE`, and last `DEPLOY_ENABLED` = `true`.
   - Then **delete `~/air-deploy-key` from your computer**: GitHub has it now, and a new one can always be made.
   - **Required check:** Settings → Branches → the rule for `main` → add `production-stack` to the required checks. It starts the whole production setup for every pull request and proves a broken version rolls back, so nothing that can't start reaches `main`.

   What a deploy does: the server copies its database; switches to the new code and web app; checks the site from the server, including that the poller runs; and if anything fails, puts the previous version back (restoring the copy if a migration ran). GitHub then checks the live site from outside and, if that fails, asks the server to go back. A failed deploy fails the run, and GitHub emails whoever merged.
2. **Nightly backups to Backblaze:**

   ```bash
   cd /opt/air && cp deploy/backup.env.example backup.env && chmod 600 backup.env && nano backup.env
   ```

   Fill in the Backblaze key from step 6.4 and the bucket name. Cron already runs `deploy/backup.sh` at 01:00 UTC. It keeps 30 nightly copies and 12 monthly ones (the copy from the 1st of each month), checks each copy before uploading it, and keeps the last 3 on the server as well. Run it once now by hand: `deploy/backup.sh`.
3. **A restore test right away:** `deploy/restore-test.sh`. It downloads the newest copy, loads it into a throwaway database (the live one is never touched), and prints what it found. A backup counts only after a restore works. Cron repeats it every three months, in `backups/restore-test.log`.
4. **Uptime monitor:** a free Better Stack or UptimeRobot account (sign up with the lab account). Watch three things, with alerts to the lab email and the developer's phone:
   - `https://<domain>/api/v1/health/data`: answers 503 when the database is down, the poller has stopped, or no new data arrived for three polling intervals (for example when the PurpleAir points run out);
   - `https://<domain>/`: the web app itself;
   - a **heartbeat** for the backups: put its address in `BACKUP_PING_URL` in `backup.env`. The backup pings it every night, so a night without a backup raises an alert.
4. **Calendar reminders,** in the lab account's calendar:
   - domain renewal;
   - the quarterly restore test;
   - a monthly check of PurpleAir points and MapTiler usage;
   - the 2027 upgrade of PostgreSQL 15, which is supported until November 2027.

**Done when:**
- a merged pull request reaches the site by itself;
- a backup file appears in Backblaze every morning;
- one restore has worked;
- stopping the site for a minute sends an alert.

---

## Step 12: Pilot, then public (everyone)

1. Send [TESTER_GUIDE.md](TESTER_GUIDE.md) (fill in the domain and the feedback address first) to 5 to 15 testers, with both Android phones and iPhones. They open the site on their phones and add it to the home screen.
2. Collect feedback for 2 to 4 weeks. Bugs become PRs, released as in "Updating after launch" below.
3. **Watch the PurpleAir points weekly** on the admin status page. After a week, multiply that week's use by 4.3 to get the monthly use, and tell the supervisor how many points to buy for a year.
4. Before announcing publicly, check that the privacy, terms and accessibility pages show the lab's real details (step 7.5).

**Done when:** the testers' issues are fixed and the supervisor approves the public launch.

---

## Step 13: Clean up and hand over (developer and supervisor)

1. **Delete local copies of production data:** dumps and exported files on the Mac and the Windows PC.
2. **Fill in the handover table** (`LAB_PRODUCTION_GUIDE.md` section 16) in the vault: each account, its owners and its renewal date.
3. **Two lab people** can each log in to the server, the vault, GitHub and the app.
4. **When the developer leaves:**
   - Remove them from the GitHub organisation, the vault, the Hetzner project and the server's `~/.ssh/authorized_keys`.
   - Then change every secret they could read: remove their phone from the lab Google account's 2-Step Verification and change its password, replace the App Password, and change `SECRET_KEY` (this logs everyone out).

**Done when:** the supervisor can do every task in section 9 of the lab guide without the developer.

---

## Updating after launch

1. Change → pull request → green checks → you try it → merge.
2. The merge deploys itself (step 11). The server copies the database before every deploy, so a migration needs no manual backup; the last 5 copies stay in `/opt/air/backups/pre-deploy/`.
3. To go back to the version before the last deploy: `ssh air@<server> /opt/air/deploy/deploy.sh rollback`. It restores the pre-deploy copy only if a migration ran, so readings collected since are kept otherwise.
4. To deploy an older commit of `main` on purpose: Actions → Deploy → Run workflow, with that commit's sha. If the database was migrated since, restore a copy first (`LAB_PRODUCTION_GUIDE.md` section 8.3).

## What it costs, roughly

| Item | Who pays | Cost |
|---|---|---|
| Server (Hetzner, with its backups) | Supervisor | about 6 to 10 EUR a month |
| Domain | Supervisor | about 10 to 15 USD a year (`.org`/`.com`), up to 40 USD for `.il` |
| PurpleAir points | Supervisor | depends on use; measure in the pilot (step 12) |
| Backup storage (Backblaze B2) | Supervisor's card, but free under 10 GB | 0, or cents a month |
| MapTiler | Free plan | 0 (30 USD a month only if separate keys are ever needed) |
| GitHub (public), email, monitoring, password manager | Free plans | 0 |

Prices change: check the provider's page before paying.
