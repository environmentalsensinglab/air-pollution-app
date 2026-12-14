# Going live: the step-by-step guide

This guide covers every step from "it runs on the developer's computer" to "the lab owns it and it runs on the internet". Do the steps in order. Each one says **who** does it and **how you know it's done**.

For the background behind a step (options compared, prices, legal notes), follow the link to `LAB_PRODUCTION_GUIDE.md`. Publishing the phone apps comes last and has its own guide (`MOBILE_PUBLISHING.md`).

**Who:**
- **Supervisor:** the lab head, or whoever holds the lab's accounts and pays.
- **Developer:** you.
- **Claude:** work done in a coding session, as a pull request you review.

**Golden rules, for every step:**
- **Accounts belong to the lab.** Every account uses the lab email address, never a personal one.
- **Secrets live in the password manager.** Passwords, keys and recovery codes go only into the lab's password manager and the server's `.env.prod` file. Never put them in chat, email, git or screenshots.
- **2-Step Verification goes on everywhere it is offered.**
- **At least two people can get into every account.**

---

## Overview

| # | Step | Who | Roughly how long |
|---|---|---|---|
| 1 | Decide the names and the hosting | Supervisor and developer | 1 meeting |
| 2 | Lab email account and password manager | Supervisor | 1 hour |
| 3 | GitHub organisation, and move the code into it | Supervisor, then developer | 1 hour |
| 4 | Service accounts in the lab's name (PurpleAir, MapTiler, backups, monitoring) | Supervisor, with developer | 1 to 7 days (PurpleAir may take a few days) |
| 5 | Buy the domain | Supervisor | 1 hour, then up to a day for it to take effect |
| 6 | Finish the remaining code | Claude and developer | A few PRs |
| 7 | Rent the server and prepare it | Supervisor pays, developer sets up | Half a day |
| 8 | Settings file, data and first start | Developer | Half a day |
| 9 | Register the admins and set up the app | Developer and supervisor | 1 hour |
| 10 | Backups and monitoring | Developer | 2 hours |
| 11 | Pilot with testers, then public launch | Everyone | 2 to 4 weeks |
| 12 | Clean up and hand over | Developer and supervisor | 1 hour |
| Later | Phone app stores | Supervisor (university paperwork), developer | Weeks (start the paperwork early) |

---

## Step 1: Decide (supervisor and developer)

These answers are hard to change later, so settle them first.

1. **The app's name** in English and Hebrew. Today it is "Air Quality Monitor" ("ניטור איכות אוויר").
2. **The domain name**, for example `air-quality-lab.org` or `air.<something>.org.il`. It will be printed on QR codes and installed on phones, and a phone that installed the web app must reinstall it if the domain changes. Short, plain English letters, easy to say aloud. Details: `LAB_PRODUCTION_GUIDE.md` section 4.4.
3. **Where the server runs.** Already decided: Hetzner Cloud in Germany or Finland, about 6 EUR a month. It moves to a university server later if the university offers one. If the data must stay in Israel, choose AWS, Google or Azure in Tel Aviv instead; the steps are the same, only the price changes (section 5).
4. **Old data:** import the readings collected since September 2026 into production (recommended), or start empty.
5. **Should the code stay private?** On a free GitHub organisation, a private repository cannot protect `main` (required checks, no direct pushes). Choose one:
   - **Make it public.** It holds no secrets, and public code is easy to cite. Free.
   - **Keep it private and use GitHub Team,** about 4 USD per member per month. GitHub's education programme sometimes gives it free (ask).
   - **Keep it private without protection.** Not recommended.
6. **A second administrator** (for example the supervisor). One is the minimum, but two survive one person leaving.

**Done when:** the answers are written down, ideally in the password manager's notes.

---

## Step 2: The lab account and the password manager (supervisor)

1. **Create one lab Google account** (Gmail), for example `airquality.lab@gmail.com`. It will be:
   - the app's first administrator;
   - the address the app sends emails from;
   - the owner of GitHub, Hetzner, the domain, PurpleAir and MapTiler.
2. **Turn on 2-Step Verification** for it (Google Account → Security). Save the **backup codes**; the supervisor keeps them.
3. **Create a shared password manager vault,** for example Bitwarden, with one shared collection called "Air Quality App". The supervisor and the developer both get access. Everything secret from now on goes there.
4. Put the lab account's password and backup codes in the vault.

**Done when:** you can both open the vault and see the lab account in it.

---

## Step 3: GitHub organisation and moving the code (supervisor, then developer)

1. **Supervisor:**
   - Sign up for GitHub with the lab email and turn on 2FA.
   - Create a free **organisation**, for example `airquality-lab`.
   - Add a second owner (the supervisor's own GitHub user).
   - Invite the developer as a **member**. During the move the developer needs permission to create repositories in the organisation; make them an owner temporarily if necessary.
   - Organisation settings → Authentication security → **require two-factor authentication**.
2. **Developer:** in the repository, go to Settings → General → Danger Zone → **Transfer ownership**, and type the organisation's name. GitHub redirects the old address, so nothing breaks.
3. **Developer: on every computer with a copy** (Mac and Windows):

   ```bash
   git remote set-url origin https://github.com/<org>/<repo>.git
   ```

4. **Developer:** in the moved repository, set the protection on `main` again (Settings → Branches or Rules):
   - pull request required;
   - the `backend` and `mobile` checks must pass;
   - no force pushes.

   On a private repository this needs the plan chosen in step 1.5.
5. **Supervisor:** if the developer was made a temporary owner, change them back to a member.

**Done when:** a test pull request in the new place shows green `backend` and `mobile` checks, and `main` is protected.

Details: `LAB_PRODUCTION_GUIDE.md` section 7.

---

## Step 4: Service accounts in the lab's name (supervisor, developer helps)

Open each one with the lab email and turn on 2FA. Put every login and key in the vault.

| Service | What to do | Cost |
|---|---|---|
| **PurpleAir** (the sensor data) | Sign up at develop.purpleair.com, create a project and a **READ** API key. Points are tied to the account that bought them, so email PurpleAir (`contact@purpleair.com`) to ask how to move or buy points for the lab's account. **Before launch, check real usage.** The app's own estimate for 17 sensors every 5 minutes is up to about 8 million points a month (an upper bound). The admin status page shows the points left. | Roughly 1 USD per 100,000 points (check) |
| **MapTiler** (map tiles and place search) | Sign up at cloud.maptiler.com. The free plan gives one key; the 30 USD per month plan gives separate keys, so the web app's key can be locked to your domain. Start free. | 0 or 30 USD per month |
| **Backblaze B2** (backup storage, outside the server) | Create a **private** bucket, for example `air-quality-backups`, and an application key limited to that bucket. | Cents per month |
| **Uptime monitor** (alerts when the site is down) | Better Stack or UptimeRobot, free plan. You set it up in step 10, once the site exists. | Free |

Email for invitations and password resets needs no new service: it is sent from the lab Gmail with an **App Password**, created in step 8.

**Done when:** each service is in the vault with 2FA on, and you have a PurpleAir READ key for the lab.

---

## Step 5: Buy the domain (supervisor)

1. Buy the name chosen in step 1, **registered to the lab** (lab email as the contact).
   - **`.com` or `.org`:** any big registrar, for example Cloudflare Registrar, Porkbun or Namecheap. About 10 to 15 USD a year.
   - **`.org.il` or `.co.il`:** an Israeli registrar accredited by ISOC-IL. About 10 to 40 USD a year (check). These need a connection to Israel.
2. Turn on **auto-renew**, the **registrar lock**, and 2FA on the registrar account. Add a calendar reminder a month before the renewal date anyway.
3. Don't create any DNS records yet. You do that in step 7, once the server has an address.

**Done when:** the domain shows in the registrar account with auto-renew on.

---

## Step 6: Finish the remaining code (Claude and developer)

These are the roadmap steps still open in `HANDOVER.md`. Each is a branch and a pull request you try and merge.

1. **Admin screens:** PR #23, in review now.
2. **Performance** (`phase-p-performance`): measure, then speed up the slow parts.
3. **Public dashboard, install guide and phone layout** (`phase-r-dashboard-pwa`): the Home tab and "add to home screen". Claude shows you the layout first.
4. **Deploy kit** (`phase-d-deploy`). This is what makes steps 7 to 10 mostly copy and paste:
   - a server setup script;
   - a nightly backup script with a restore test;
   - an automatic deploy from GitHub;
   - a one-page guide for testers in English and Hebrew.
5. **Identity** (a small PR, once step 1 is decided):
   - the app's name;
   - the domain in the settings;
   - the icon;
   - the organisation's name, contact email and address, which the privacy, terms and accessibility pages print.

**Done when:** all of these are merged and CI is green.

---

## Step 7: Rent the server and prepare it (supervisor pays, developer sets up)

1. **Supervisor:** open a **Hetzner Cloud** account with the lab email, turn on 2FA and add a payment method. Invite the developer to the project as a member.
2. **Developer:** create the server.
   - **Image:** Ubuntu 24.04.
   - **Size:** 2 vCPU and 4 GB RAM, such as CX23 (Hetzner renames plans; choose by these numbers).
   - **Location:** Germany or Finland.
   - **SSH key:** add yours at creation time. Never use password login.
   - **Backups:** turn on Hetzner's own backups (about 20 % on top of the price).
3. **Developer:** prepare the machine. The setup script from step 6.4 will do this; until it exists, follow `LAB_PRODUCTION_GUIDE.md` section 6.1:
   - updates, and automatic security updates;
   - a firewall that allows only ports 22, 80 and 443;
   - a normal user, with root login and password login switched off;
   - Docker with the Compose plugin.
4. **Supervisor or developer:** in the registrar's DNS, add an **A record** from the domain to the server's IPv4 address, and an **AAAA record** for its IPv6 address. Wait until `nslookup <domain>` shows the server's address; it takes minutes to a few hours. HTTPS can't start before this.
5. **Developer:** give the server read-only access to the code with a **deploy key**: create a key on the server, then add it under the repository's Settings → Deploy keys, with write access off. Then clone the code into `/opt/air`. Details: section 6.3.

**Done when:** you can log in to the server with your SSH key, `nslookup` shows the server's address, and the code is in `/opt/air`.

---

## Step 8: Settings file, data, first start (developer)

Everything here happens **on the server**, so secrets never leave it except into the vault.

1. **Create the settings file:**

   ```bash
   cd /opt/air && cp .env.prod.example .env.prod && chmod 600 .env.prod
   ```

   Fill in every value. The template explains each one, and section 17 lists them all.
   - **Passwords and keys:** generate `POSTGRES_PASSWORD`, `REDIS_PASSWORD` and `SECRET_KEY` with the command in the file.
   - **Encryption key:** create `DATA_ENCRYPTION_KEYS` with the one-line command in the file. It writes the key straight into the file without showing it. Losing it means the saved PurpleAir keys must be entered again.
   - **Your domain:** put it in `SITE_ADDRESS`, `CORS_ORIGINS`, `ALLOWED_HOSTS` and `PUBLIC_APP_URL` (with `https://` where the template shows it).
   - **API keys:** `PURPLEAIR_API_KEY` is the lab's READ key and `MAPTILER_SERVER_KEY` is the MapTiler key.
   - **Email:** in the lab Google account, go to Security → **App passwords** (needs 2-Step Verification) and create one called "Air Quality server". Put it in `SMTP_PASSWORD`, put the lab Gmail address in `SMTP_USERNAME`, and leave port `587` as it is.
   - **Name for exports:** set `ORGANIZATION_NAME` to the lab's name, which researcher exports credit.
2. **Copy the finished file into the vault** as a secure note.
3. **Old data** (if step 1.4 said import), **before the first start**. The API sets up an empty database the first time it starts, so the import comes first.
   - On the Mac, dump the database and copy the file to the server privately.
   - On the server, start only the database, restore the dump, then continue.
   - Commands: `LAB_PRODUCTION_GUIDE.md` section 6.8.
   - Afterwards delete every copy of the dump, including the `backup-*.dump` files in the Mac's project folder. They contain account password hashes.
4. **Build the web app and start everything.** Use the build command in section 6.5 with your domain and the MapTiler key. Once the deploy kit exists it does this for you. Then:

   ```bash
   docker compose -f docker-compose.prod.yml --env-file .env.prod up -d --build
   ```

5. **Check it works:**
   - `https://<domain>` opens with a padlock and shows the map;
   - `https://<domain>/health` answers OK;
   - `docker compose -f docker-compose.prod.yml ps` shows every container healthy;
   - after 5 to 10 minutes the sensors show fresh values.

**Done when:** all four checks pass.

---

## Step 9: Register the admins and set up the app (developer and supervisor)

There is no sign-up page. The first admin is created on the server, and everyone else is invited from the app.

1. **Developer: create the first admin,** the lab account:

   ```bash
   cd /opt/air
   docker compose -f docker-compose.prod.yml exec api python create_admin.py --email <lab gmail> --name "<Lab name>"
   ```

   It asks for a password (at least 10 characters). Generate one in the vault and keep it there.
2. **Log in** at `https://<domain>` with the lab account. The **Admin** tab appears.
3. **Admin → PurpleAir keys:** add the lab's READ key with "Use it now" ticked. The app checks it with PurpleAir and stores it encrypted. From then on the key in `.env.prod` is only a fallback.
4. **Admin → Polling areas:** check that the Modiin area is there. Add more areas: search the place on the map, then use its outline or tap two corners, and press **check sensors and cost** before saving.
5. **Admin → Settings:** confirm the polling interval (5 minutes) and retention (365 days).
6. **Admin → Users → Invite:** invite the supervisor as **Administrator** (step 1.6), then the researchers as **Researcher**. Each gets an email with a link valid for 72 hours.
7. **Test the email:** invite a spare address of your own and check that the email arrives. If it doesn't, look in spam, then check the `SMTP_*` settings and the API log.
8. **Admin → System status:** everything is green, and PurpleAir points are shown.

**Done when:** two admins can log in, a researcher accepted an invitation, and the status page is all normal.

---

## Step 10: Safety nets (developer)

1. **Nightly backups** of the database to Backblaze. Use the backup script from the deploy kit (step 6.4), or the one in section 6.7, scheduled with cron.
2. **A restore test** right away: restore last night's backup into a scratch database and open the app against it. A backup counts only after a restore works. Repeat every three months.
3. **Uptime monitor:** watch `https://<domain>/health` and the home page. Send alerts to the lab email and the developer's phone.
4. **Calendar reminders,** in the lab account's calendar:
   - domain renewal;
   - the quarterly restore test;
   - a monthly check of PurpleAir points and MapTiler usage;
   - the 2027 upgrade of PostgreSQL 15, which is supported until November 2027.

**Done when:** a backup file appears in Backblaze every morning, one restore has worked, and stopping the site for a minute sends an alert.

---

## Step 11: Pilot, then public (everyone)

1. Send the one-page tester guide (from the deploy kit) to 5 to 15 testers. They open the site on their phones and add it to the home screen.
2. Collect feedback for 2 to 4 weeks. Bugs become PRs, released as in "Updating after launch" below.
3. Watch the admin status page and the PurpleAir points weekly.
4. Before announcing publicly, check that the privacy, terms and accessibility pages show the lab's real details (step 6.5).

**Done when:** the testers' issues are fixed and the supervisor approves the public launch.

---

## Step 12: Clean up and hand over (developer and supervisor)

1. **Delete the three old PurpleAir keys** on develop.purpleair.com (they start `F81C`, `FBAC` and `9BC1`).
2. **Restrict the MapTiler keys** to the domain, if the plan allows.
3. **Delete local copies of production data:** dumps and exported files on the Mac and the Windows PC.
4. **Fill in the handover table** (`LAB_PRODUCTION_GUIDE.md` section 16) in the vault: each account, its owners and its renewal date.
5. **Two lab people** can each log in to the server, the vault, GitHub and the app.
6. **When the developer leaves:** remove them from the GitHub organisation, the vault, Hetzner and the server's `authorized_keys`. Then change any secret they could read; changing `SECRET_KEY` logs everyone out.

**Done when:** the supervisor can do every task in section 9 of the lab guide without the developer.

---

## Updating after launch

1. Change → pull request → green checks → you try it → merge.
2. If the PR says it contains a database migration, **back up the database first.**
3. Deploy. Once the deploy kit exists, this is automatic. Until then, run `git pull` on the server, rebuild the web app and run the `up -d --build` command (section 8.2).
4. To roll back, go to the previous version. If a migration ran, restore the backup taken in point 2 (section 8.3).

## Later: the phone app stores

The web app installs on phones from the browser, so the stores are optional. If the lab wants them:

1. **Start the D-U-N-S request early** (free, up to 30 working days). It goes through the university, not the lab.
2. **Open the store accounts:** Google Play costs 25 USD once. Apple costs 99 USD a year, which accredited universities may have waived. Both are opened in the university's name.
3. **Fix the permanent app ID.** It can never change after the first upload.
4. Then follow `MOBILE_PUBLISHING.md`.

## What it costs, roughly

| Item | Cost |
|---|---|
| Server (Hetzner, with its backups) | about 7 to 8 EUR a month |
| Domain | about 10 to 40 USD a year |
| Backups (Backblaze) | cents a month |
| MapTiler | free, or 30 USD a month for separate keys |
| PurpleAir | depends on points used; measure first |
| Email, monitoring, GitHub (public or Free) | free |
| GitHub Team (only if private with protection) | about 4 USD per member a month |
| Phone stores (optional) | Google 25 USD once; Apple 99 USD a year, may be waived |

Prices change: check the provider's page before paying.
