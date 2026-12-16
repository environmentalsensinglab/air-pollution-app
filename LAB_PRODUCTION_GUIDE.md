# Air Quality Monitor: Lab Production Guide

Everything needed to move this app out of the developer's computer and into the lab's hands: which accounts and memberships to open, who opens them, what they cost, how to set up the server, how to ship updates, how to keep it running, and how to publish the iPhone and Android apps.

Prices and policies in this guide were researched in October 2026 and are marked **(verify)** where sources disagreed or change often. Check the provider's own page before paying.

---

## 0. How to read this guide

Every task is tagged with who does it:

| Tag | Who |
|---|---|
| **[DEV]** | The developer (you). Technical setup, running commands. |
| **[LAB]** | The lab head or a lab administrator. Holds accounts, pays, makes decisions. |
| **[IT]** | University IT. Servers, domains, email, network. |
| **[LEGAL]** | University legal or research office. Contracts, privacy, official registrations. |
| **[CLAUDE]** | Work that can be done in a coding session (code, config, documents). |

Sections:

1. [The short version](#1-the-short-version)
2. [Decisions and answers needed first](#2-decisions-and-answers-needed-first) (names and domain: see 4.4)
3. [Ownership rules](#3-ownership-rules)
4. [Master list of accounts and memberships](#4-master-list-of-accounts-and-memberships)
5. [Hosting and the database: where the app runs](#5-hosting-where-the-app-runs) (the database options are in 5.5)
6. [Setting up the server, step by step](#6-setting-up-the-server-step-by-step)
7. [Moving the code to the lab (GitHub)](#7-moving-the-code-to-the-lab-github)
8. [Shipping updates: the release process](#8-shipping-updates-the-release-process)
9. [Running it: the operations runbook](#9-running-it-the-operations-runbook)
10. [Security checklist](#10-security-checklist)
11. [Mobile apps: Android and iOS](#11-mobile-apps-android-and-ios)
12. [Legal and compliance (Israel)](#12-legal-and-compliance-israel)
13. [Costs](#13-costs)
14. [Order of operations and lead times](#14-order-of-operations-and-lead-times)
15. [How this connects to the login and admin phase (7a)](#15-how-this-connects-to-the-login-and-admin-phase-7a)
16. [Handover checklist](#16-handover-checklist)
17. [Appendix: every setting the server reads](#17-appendix-every-setting-the-server-reads)
18. [Appendix: sources](#18-appendix-sources)

---

## 1. The short version

**What the app is made of**

- A **web app** (Flutter) that anyone can open in a browser, and optional **iPhone and Android apps** built from the same code.
- A **server** that every 5 minutes asks PurpleAir for the sensors inside the monitored areas and stores the readings in a **database**.
- Everything the server needs runs in 6 small programs started by one command (Docker Compose): the web server with automatic HTTPS (Caddy), the API, two background workers, the database (PostgreSQL) and a cache (Redis). The database can stay on the same server (recommended) or move to a managed service later: see section 5.5.

**What the lab must own** (details in section 4)

1. A shared lab email address and a shared password manager. Everything else hangs off these.
2. A GitHub organization that owns the code.
3. A server (university VM or a cloud server) and a domain name.
4. A PurpleAir account with an API key (read access).
5. A MapTiler account (map tiles and place search).
6. An outgoing-email service (for login codes and invitations).
7. Backup storage.
8. For phones: an Apple Developer organization account and a Google Play organization account, which both need a free D-U-N-S number for the university.

**Rough cost** (section 13): from about **0 USD per month** if the university hosts everything, to about **45 to 60 USD per month** if the lab runs it independently on a cloud server with a paid map plan. Phone stores add **99 USD per year** (Apple, possibly waived for universities) and **25 USD once** (Google).

**Decide early** (section 4.4): the product name, the permanent domain and the app ID. The domain and app ID are baked into the phone apps and are very hard to change later.

**What can start this week** (section 14): the lab email, password manager, GitHub organization, the D-U-N-S request (it takes the longest) and the question to University IT about hosting and a domain.

---

## 2. Decisions and answers needed first

Fill these in (or send them to the developer). Anything unknown stays a placeholder in the files and can be filled in later.

| # | Question | Who answers | Answer |
|---|---|---|---|
| 1 | Official name of the university and the lab (in English and Hebrew) | LAB | |
| 2 | Is the university an accredited educational institution? (matters for the Apple fee waiver) | LEGAL | |
| 3 | Who is the lab head (name, email)? This person becomes the first administrator. | LAB | |
| 4 | Who is the second administrator (name, email)? Never rely on one person. | LAB | |
| 5 | Can University IT host a server (virtual machine) for the app? What do they offer: OS, resources, public address, who maintains it? | IT | |
| 6 | Can University IT provide a subdomain (for example `air.<lab>.<university>.ac.il`)? | IT | |
| 7 | Can University IT provide an outgoing-email relay (SMTP) for the app, or a shared mailbox? | IT | |
| 8 | Who in the university has legal authority to sign up the university with Apple and Google (needed for the phone apps)? | LEGAL | |
| 9 | Is there a D-U-N-S number for the university already? | LEGAL | |
| 10 | Monthly budget for running costs, and who pays (lab card, university purchasing)? | LAB | |
| 11 | Should the app be public to everyone or restricted (it is public today)? | LAB | |
| 12 | Which cities or areas beyond Modiin should be monitored in the first year? | LAB | |
| 13 | Where must data be stored (a country or university requirement)? | LEGAL / IT | |
| 14 | Who will be the long-term technical contact after the developer leaves? | LAB | |
| 15 | Does the university require or offer a managed PostgreSQL database (version 15 or newer)? If not, the database stays on the server (recommended). | IT | |
| 16 | Should the existing history (readings since mid-September 2026) be imported into production, or should production start empty? | LAB | |
| 17 | What should the app be called, in English and in Hebrew? Does the university or lab have brand rules or a logo that must be used? (section 4.4) | LAB | |
| 18 | Which domain or subdomain will be permanent? (it is baked into the phone apps) | LAB / IT | |
| 19 | Which role email addresses can be created (contact, privacy, accessibility coordinator)? | IT / LAB | |

---

## 3. Ownership rules

These rules are what makes the app survive people leaving.

1. **Every account is registered to the lab or university, never to a person's private email.** Use a shared lab address (for example `airquality@<lab-domain>`) as the account email and recovery email wherever possible.
2. **At least two people can administer every account.** A single owner is a single point of failure.
3. **Passwords and recovery codes live in a shared password manager vault**, not in chat, email or a spreadsheet.
4. **Two-step login (2FA) is on everywhere it is offered**, using an authenticator app or security keys held by more than one person, with recovery codes in the vault.
5. **The developer gets delegated access, not ownership.** Accounts are created by the lab and the developer is invited as a member, so access can be removed in one click when the work ends.
6. **No secrets in the code repository.** Keys and passwords go into the server's `.env.prod` file and the password manager, never into git.
7. **One written record.** Section 16 is filled in and kept in the vault: who owns which account, renewal dates, and what to do if each person leaves.

---

## 4. Master list of accounts and memberships

### 4.1 The table

Priority: **1** = needed before launch, **2** = needed before launch but can wait a few weeks, **3** = needed only for the phone apps or later.

| # | Account or membership | What it is for | Who creates it | Owned by | Cost | Lead time | Priority |
|---|---|---|---|---|---|---|---|
| A | Shared lab email address | Recovery email for every other account | IT / LAB | Lab | Free (university) | Days | 1 |
| B | Shared password manager | Holds all passwords, keys and recovery codes | LAB | Lab | Free to about 4 USD per user per month | 1 day | 1 |
| C | GitHub organization | Owns the code, runs automatic tests | LAB (DEV helps) | Lab | Free (see 4.3) | 1 day | 1 |
| D | Domain name or university subdomain | The web address (for example `air.example.ac.il`) | IT or LAB | University or lab | Free as subdomain, about 10 to 40 USD per year for an own domain | 1 to 14 days | 1 |
| E | Server (virtual machine) | Runs the whole app | IT or LAB | University or lab | 0 to about 40 USD per month | 1 to 14 days | 1 |
| F | Backup storage | Nightly copies of the database | LAB (DEV sets up) | Lab | Under 1 USD per month | 1 day | 1 |
| G | PurpleAir account and API key | The source of all sensor data | LAB | Lab | 1 USD per 100,000 points (see 4.2) | 1 to 7 days | 1 |
| H | MapTiler account | Map tiles and place search | LAB | Lab | Free or 30 USD per month | 1 day | 1 |
| I | Outgoing email service (SMTP) | Login codes and invitations | IT or LAB | Lab | Free for this volume | 1 day | 2 |
| J | Uptime monitoring | Tells you when the site is down | LAB (DEV sets up) | Lab | Free to about 10 USD per month | 1 hour | 2 |
| K | D-U-N-S number | Required by Apple and Google for organization accounts | LEGAL | University | Free | Up to 30 business days | 3 (start early) |
| L | Apple Developer Program (organization) | Publishing on the App Store | LEGAL / LAB | University | 99 USD per year, may be waived | 1 to 4 weeks after D-U-N-S | 3 |
| M | Google Play Console (organization) | Publishing on Google Play | LEGAL / LAB | University | 25 USD once | 1 to 3 weeks after D-U-N-S | 3 |
| N | A Mac (or a cloud Mac build service) | Building the iPhone app | DEV | Lab | Own a Mac, or about 0 to 30 USD per month | Days | 3 |
| O | Managed PostgreSQL database (optional) | Only if the university requires one or wants no database administration | IT or LAB | University or lab | Often free from the university, else about 15 to 40 USD per month | Days | Optional (see 5.5) |

### 4.2 How to set up each one

**A. Shared lab email address** [IT / LAB]
- Ask University IT for a role mailbox such as `airquality@<university domain>` that at least two people can read. It must be on the university's domain: Apple and Google require a work email on the organization's domain for organization accounts.
- If the university cannot do this, a Google Workspace account on the lab's own domain also works (about 6 to 7 USD per user per month, check current price).
- Do not use a personal Gmail address as the owner of anything.

**B. Password manager** [LAB]
- **Bitwarden** (recommended): free for personal use, "Teams" plan about 4 USD per user per month for shared vaults (verify). Open source, runs in browser and phone.
- Alternative: 1Password Teams or a university-provided manager. Ask IT first.
- Create one shared vault called "Air Quality App". Put in it: every account login, every recovery code, the `.env.prod` file contents, the Android signing key and its passwords.

**C. GitHub organization** [LAB creates, DEV helps]
- Create a free organization at github.com (for example `<lab>-airquality`). Add the lab head and a second person as **Owners** and the developer as a **Member** with write access.
- Turn on 2FA for every member (Organization settings, Authentication security, require two-factor authentication).
- Transfer the repository: see section 7.
- Private repositories and branch protection: on the free plan, branch protection rules and required checks work on **public** repositories only. If the repository is private, they need GitHub Team (about 4 USD per user per month) **(verify)**. Universities can sometimes get Team features free through GitHub Education. Ask whether the code should be public: it contains no secrets and public code makes the project easier to cite and share.

**D. Domain name** [IT / LAB]
- **Best option:** a subdomain of the university domain given by University IT. No cost, trusted by users, no renewal to remember. Ask for an `A` record pointing at the server's address.
- **Own domain:** `.org.il` or `.co.il` are registered through Israeli registrars (roughly 10 to 40 USD per year, verify at a registrar, the registry is ISOC-IL and needs a connection to Israel). A `.com` is about 12 to 15 USD per year at any registrar. Register it in the lab's name with the shared lab email, turn on auto-renew and registrar lock.
- DNS: use the registrar's DNS, or Cloudflare (free). The app does not need Cloudflare's proxy: Caddy gets its own HTTPS certificates.
- Needed record: `A` (and `AAAA` if the server has IPv6) for the chosen name, pointing to the server's public address.

**E. Server** [IT or LAB]: see section 5.

**F. Backup storage** [LAB]
- **Backblaze B2** (recommended): about 6.95 USD per terabyte per month, first 10 GB free (verify). The database is a few gigabytes, so the cost is cents.
- Alternatives: a university file share or object storage, or a second cloud provider. The rule is: backups must be **outside the server** they protect.
- Create a bucket (private), and an application key limited to that bucket. Store the key in the vault.

**G. PurpleAir** [LAB]
- Create an account at develop.purpleair.com in the lab's name (shared email). Create a project and a **READ** API key.
- PurpleAir bills by **points**: roughly 1 USD per 100,000 points, with a free allotment for new accounts (verify on their page). Each request costs points depending on how many sensors and fields it returns. The developer's current account has a very large point balance. **Points belong to the account that bought them**, so ask PurpleAir support (`contact@purpleair.com`) how the lab's new account can receive points or a research arrangement, rather than sharing the developer's personal key.
- Measure real usage in the PurpleAir dashboard after one week of production and set a low-balance reminder.
- In Phase 7c the administrator will add and replace API keys from inside the app. The key from the environment file is the first one.

**H. MapTiler** [LAB]
- Create an account at cloud.maptiler.com in the lab's name.
- **Free plan:** 0 USD, 100,000 requests and 5,000 sessions per month, **one API key only**, described as for non-commercial use (verify the terms for a university research tool). The one-key limit means the same key serves map tiles and place search, so it is visible inside the web app and cannot be locked to the website address.
- **Flex plan:** 30 USD per month, 500,000 requests, 25,000 sessions, up to 1,000 keys, commercial use. This allows separate keys: one for the web app (restricted to the lab's domain), one unrestricted key used only by the server for place search, and one for phone apps.
- The app was changed to use larger map tiles, which cut tile requests to about a quarter, so the free quota goes further. Place search results are cached for a day.
- Recommendation: start on Free with one key if the university confirms non-commercial use, move to Flex if usage nears the limits or a second key is needed.

**I. Outgoing email (SMTP)** [IT or LAB]
- Used for: one-time codes for risky admin actions, invitations to researchers, password resets. Volume is tiny (well under 100 messages per month).
- Options, best first:
  1. **University SMTP relay** (ask IT): free and trusted. Needs host, port, a username and password for the role mailbox.
  2. **Brevo**: free plan about 300 emails per day, SMTP relay included (verify).
  3. **Resend**: free plan about 3,000 emails per month and 100 per day, one domain (verify).
  4. **Amazon SES**: about 0.10 USD per 1,000 emails after a free period.
- For options 2 to 4 add the provider's DNS records (SPF and DKIM) to the domain so mail does not land in spam.
- Never use a person's mailbox password. Use an app password or the provider's SMTP key, stored in the vault.

**J. Uptime monitoring** [LAB / DEV]
- **Better Stack** free plan (about 10 monitors, 3-minute checks, verify) or **UptimeRobot** (the free plan is limited to non-commercial use and 5-minute checks, verify).
- Monitor `https://<domain>/health` and the home page, with alerts to the shared lab email and the developer's phone.

**K. D-U-N-S number** [LEGAL]
- A 9-digit company identifier from Dun & Bradstreet. **Free.** In Israel it is handled by D&B Israel (dbisrael.co.il), by phone or email. Normal processing can take up to 30 business days, with a paid fast option.
- The university may already have one. Ask the finance, procurement or research office first. The legal entity is the **university or its research company**, not the lab.
- Do not pay third-party websites that charge for it.

**L. Apple Developer Program, organization** [LEGAL / LAB]: see section 11.

**M. Google Play Console, organization** [LEGAL / LAB]: see section 11.

**N. A Mac** [DEV]: see section 11.

### 4.3 Things you do NOT need

- **Firebase, push notifications, analytics or crash-reporting services:** the app has none, which also simplifies the privacy policy.
- **A managed database or Kubernetes:** one server with Docker Compose is enough for this size. A managed database is an option later if the university requires it.
- **A load balancer or CDN:** not needed. Caddy serves the web app and handles HTTPS.
- **Paid certificates:** HTTPS certificates are automatic and free (Let's Encrypt, through Caddy).

### 4.4 Names and identity: decide these early

Names look small but several of them are **very hard to change later**: the app ID can never change once an app is uploaded, and a domain baked into published phone apps forces every user to update if it changes. Decide the first three below before anything is published.

**What is set today (all are placeholders from development)**

| Item | Current value | Problem |
|---|---|---|
| App name, English | "Air Quality Monitor" (short form "Air Quality") | Generic, probably fine, but nothing says who runs it |
| App name, Hebrew | "ניטור איכות אוויר" (short "איכות אוויר") | Same |
| Android and iOS app ID | `com.example.mobile` | A development placeholder. **It cannot be used for the stores.** |
| Project and package name | `mobile`, description "A new Flutter project." | Internal only, cosmetic, tidied in the cleanup phase |
| Map request identifier | `com.modiin.airquality` | Internal, will follow the final app ID |
| Domain | none yet (the app runs on `localhost`) | Needed before launch |
| Web page title, icon and install name | "Air Quality Monitor" with the green wind icon | Fine until the lab chooses its own branding |
| Version | 1.0.0+1 | Raised on every store upload |

**The identity decisions**

| # | Decision | Where it shows | Can it change later? | Recommendation |
|---|---|---|---|---|
| 1 | **Product name** (English and Hebrew), plus a one-line description for the stores | Browser tab, phone home screen, store listing, About page, emails | Yes, but old links and reviews are tied to it | Descriptive and not tied to one city, since more cities are planned: for example "<Lab or university> Air Quality" or a short coined name. The stores limit the title to about 30 characters. Avoid "PurpleAir" or "Purple" in the name (their trademark) and anything that sounds like an official government monitoring station. Check the Israeli trademark register and both stores for a clash. |
| 2 | **Domain or subdomain** | Everywhere: links, QR codes, emails, store listings, privacy policy | **Hard.** Phone apps contain the address, so changing it needs an app update, and the old address must keep redirecting for years | Pick the permanent name now. Best: a university subdomain such as `air.<lab>.<university>.ac.il` (free, trusted, nothing to renew). Keep it short, in plain English letters, easy to say aloud. Do not use a Hebrew-letter domain for the main address. |
| 3 | **App ID** (reverse of a domain the university or lab controls, for example `il.ac.<university>.<lab>.airquality`) | Only inside the stores and the code | **Never**, after the first upload | Derive it from the domain in (2). One ID for Android and iOS. |
| 4 | **Publisher name** | Under the app name in both stores | Rarely | The university's legal name, as in its D-U-N-S record. With a personal account it would be a person's name, which is why an organization account is recommended. |
| 5 | **Email addresses**: sender of login codes, contact for questions, privacy contact, accessibility coordinator | Emails, privacy policy, accessibility statement, store listings | Yes | Role addresses on the university domain, not people: for example `airquality@...` (everything), optionally separate `privacy@...` and `accessibility@...` that forward to the same people. |
| 6 | **Logo and icon** | App icon, browser tab, store listing, emails | Yes | The current icon was generated for development. Ask whether the university or lab has brand rules or a logo that must be used, and whether co-branding needs approval. Store icons must be 512 by 512 pixels with no transparency problems. |
| 7 | **Data attribution wording** | About page, footer, store description | Yes | "Data from PurpleAir community sensors. Maps: MapTiler, OpenStreetMap contributors." (exact wording must follow the providers' terms) |
| 8 | **Support and marketing web addresses** | Store listings | Yes | Both can be the same: the app's address plus `/privacy` and a contact page |
| 9 | **Code names**: GitHub organization and repository, internal package names | Developer-facing only | Yes (GitHub redirects renames) | Rename the repository to something descriptive when it moves to the organization (section 7). The package names are tidied once the final product name is known. |
| 10 | **Languages of the store listing** | Store pages | Yes | English and Hebrew, as in the app |

**Address layout.** One domain serves everything: the web app at `https://<domain>/`, the data service at `https://<domain>/api/...`, and the privacy and accessibility pages inside the app. The login and admin screens are part of the same app (role-based), so there is no second address to name.

**What is changed in the code once these are decided** [CLAUDE]: the app name in all the places above, the app ID in the Android and iOS projects, the web title and install name, the icon files, the sender name on emails, the About and attribution texts, and the server address and allowed hosts in the settings. It takes one coding session and one pull request, and it is easiest **before** the phone apps are built.

**Checklist for the person deciding (usually the lab head with University IT):**

- [ ] Product name chosen in English and Hebrew and checked against the stores and the trademark register
- [ ] Domain or subdomain agreed with IT and pointing at the server
- [ ] App ID agreed (derived from the domain)
- [ ] Publisher name taken from the university's D-U-N-S record
- [ ] Role email addresses created
- [ ] Logo and brand rules received (or "use the generated icon for now")

---

## 5. Hosting: where the app runs

### 5.1 What the server must provide

- Linux (Ubuntu Server 24.04 LTS recommended), a public IPv4 address, and ports **80** and **443** open to the internet, plus **22** (SSH) for administrators only.
- **2 virtual CPUs, 4 GB RAM, 40 GB disk** is comfortable. 2 GB RAM runs it but leaves no room. The database stays under about 4 GB for 50 sensors with one year of data (measured, see 5.5).
- Docker Engine with the Compose plugin.
- Ability to keep it updated and to restore it from backup.

### 5.2 Options compared

| Option | Monthly cost | Where | Pros | Cons |
|---|---|---|---|---|
| **University VM** | Often free | University | No cost, university network, IT may patch the OS | You depend on IT response times; check Docker is allowed and ports 80/443 are reachable |
| **Hetzner Cloud** | about 6 to 12 EUR for 2 vCPU and 4 GB (verify: prices rose in 2026) | Germany, Finland (no Israel region) | Cheapest solid option, simple | Data stays in the EU, not Israel |
| **DigitalOcean** | 12 to 24 USD (2 GB at 12, 2 vCPU 4 GB at 24) | Frankfurt, Amsterdam, London and others (no Israel) | Very easy, good docs | More expensive |
| **AWS (Tel Aviv, il-central-1)** | roughly 20 to 40 USD for a 2 vCPU and 4 GB instance (check the AWS calculator) | Israel | Data in Israel | Complicated billing and setup |
| **Google Cloud (Tel Aviv, me-west1)** | roughly 40 USD for a small instance (third-party figure, verify) | Israel | Data in Israel | Same |
| **Azure (Israel Central)** | similar to AWS | Israel | Data in Israel, many universities already have Azure agreements | Same |

### 5.3 Recommendation

1. **Ask University IT first** (question 5 in section 2). If they give a Linux VM with 2 CPUs, 4 GB RAM, 40 GB disk and Docker, use it.
2. **Otherwise Hetzner Cloud**: a 2 vCPU and 4 GB shared-CPU server in Germany or Finland, with its paid backups switched on. The data in this app is public air-quality measurements plus a handful of staff accounts, so storing it in the EU is normally acceptable; confirm with [LEGAL] (question 13).
3. **If data must stay in Israel:** AWS, Google Cloud or Azure in their Tel Aviv regions, or an Israeli hosting provider. The software is identical; only the first setup differs.

### 5.4 What runs on the server (for IT)

The file `docker-compose.prod.yml` starts these containers on one machine:

| Container | Purpose | Exposed to internet |
|---|---|---|
| `web` (Caddy) | Serves the web app, proxies `/api`, gets HTTPS certificates | Yes, ports 80 and 443 |
| `api` | The application programming interface | No |
| `worker` | Background jobs (polling PurpleAir) | No |
| `beat` | Scheduler, wakes the worker every minute | No |
| `postgres` | The database | No |
| `redis` | Cache and job queue (password protected) | No |

Outbound connections the server makes: PurpleAir (`api.purpleair.com`), MapTiler (`api.maptiler.com`, for place search), the outgoing mail server, and GitHub or Docker Hub during updates.

### 5.5 The database: where it lives and the options

**What it is.** The app stores everything in one **PostgreSQL 15** database: sensors, every reading (about 18 sensors every 5 minutes), the monitored areas and, after Phase 7, user accounts and the audit log. The schema is created and upgraded automatically by the app's migrations when the API starts. A second small program, **Redis**, holds only temporary things (cache and job queue). Redis can be lost or reset at any time without losing data, so it needs no backup.

**How big it gets (measured on the real database in October 2026).** One stored reading takes about 720 bytes including its indexes. A sensor reports about 288 readings per day, so:

| Monitored sensors | Readings per year | Database size with 365 days kept | Server disk that is comfortable |
|---|---|---|---|
| 18 (Modiin today) | about 1.9 million | about 1.4 GB | 40 GB |
| 50 (two or three cities) | about 5.3 million | about 3.8 GB (allow 6 GB with overhead) | 40 GB |
| 100 | about 10.5 million | about 7.6 GB (allow 12 GB) | 80 GB |
| 200 | about 21 million | about 15 GB (allow 25 GB) | 80 to 160 GB |

With retention fixed at one year, the size levels off after the first year, because old rows are deleted daily. Keeping two or three years of history simply multiplies the numbers. Tens of millions of rows with the existing indexes are routine for PostgreSQL: graphs and exports ask for one sensor and a time range, which the (sensor, time) index answers directly.

**Is a container on the same server enough?** Yes, for 35 to 50 sensors and well beyond. The things that would make you reconsider are not size: they are (a) a university rule that requires a managed database, (b) hundreds of sensors with several years of history, (c) many researchers running large exports at the same moment, or (d) the lab wanting nobody to administer a database at all. None of these is expected for this project.

**Who owns the database.** Today it is a Docker container on the developer's own computer, with its data in a Docker volume on that machine, so it exists nowhere else and belongs to no lab account. In production the database is part of the lab's server: whoever owns the server account owns the database, and the data is protected by the nightly off-server backups the lab owns. Ownership therefore moves in two steps: the lab creates the server and backup accounts (section 4), then the developer imports the existing history into it (section 6.8) and deletes the local copy once the lab confirms. The database user and password live only in the lab's vault. Also check the PurpleAir terms of use for storing and showing their data and for required attribution; accepting those terms under the lab's own PurpleAir account (item G) makes the lab, not a person, the licensee.

**Option A: PostgreSQL in a container on the same server (recommended to start)**

| | |
|---|---|
| What it is | The `postgres` container already defined in `docker-compose.prod.yml`, data on a Docker volume on the server's disk |
| Cost | 0 extra (uses the server you already pay for) |
| Pros | Simplest, fastest (no network hop), nothing more to open an account for, identical to what runs on the developer's computer |
| Cons | You are responsible for backups, updates and disk space. If the server is lost, only your off-server backups save the data. |
| When it fits | One lab app of this size, which is exactly this case |

**Option B: a managed PostgreSQL service (the provider runs, patches and backs up the database)**

| Provider | Approximate cost | Notes |
|---|---|---|
| University database service | Often free | Ask IT. Needs PostgreSQL 15 or newer, a database and a user, and the server able to reach it. |
| DigitalOcean Managed Databases | from about 15 USD per month (verify) | Daily backups with point-in-time recovery, no Israel region |
| AWS RDS for PostgreSQL (Tel Aviv region available) | roughly 15 to 40 USD per month for a small instance plus storage (verify with the AWS calculator) | Data can stay in Israel |
| Azure Database for PostgreSQL (Israel Central) | similar to RDS (verify) | Many universities already have Azure agreements |
| Hetzner | not offered as a managed service | Use option A there |

Choose B only if the university requires a managed database or wants the lab to have no database administration at all. To use it: create the database and a dedicated user, allow connections only from the app server's address, require encrypted connections, set `DATABASE_URL` in `.env.prod` to the provider's address (and remove the `postgres` service from the compose file), and keep the provider's automatic backups plus your own nightly dump.

**Recommendation.** Start with option A and good off-server backups (section 6.7). Move to B later only if a requirement appears: the app does not care, since it only needs a connection address. Switching later means restoring a dump into the new database (section 6.8) and changing one setting.

**Rules for either option**

1. **Never open the database port (5432) to the internet.** In the compose file it is reachable only from the other containers. For administration use an SSH connection to the server, then `docker compose exec postgres psql ...`.
2. **A unique strong password** for the database user, kept in the vault.
3. **Backups outside the server, tested.** A copy on the same disk does not count (section 6.7 and 9.4).
4. **Watch the disk.** The uptime monitor alone will not notice a disk filling up: check `df -h` monthly (section 9.1), and keep at least 30 percent free.
5. **Major version upgrades** (for example 15 to 16 or 17) are deliberate maintenance: take a dump, start a new empty database of the newer version, restore the dump, test, then switch. Do not change the image tag casually. PostgreSQL 15 is supported by its makers until November 2027, so plan the upgrade for 2027.
6. **Schema changes only through the app's migrations** (the API applies them at start). Never edit tables by hand in production.
7. **Retention is a setting, not a manual delete.** A daily job removes readings older than `DATA_RETENTION_DAYS`. Lowering it deletes research data for good.
8. **Access by people.** Researchers never need database access: exports come from the app (Phase 7b). Only the technical contact should have shell access to the server.

---

## 6. Setting up the server, step by step

These steps are for the **[DEV]** with **[IT]** help. Commands run on the server unless stated.

### 6.1 Prepare the machine

1. Create the server (or receive it from IT). Choose Ubuntu Server 24.04 LTS.
2. Add your **SSH public key** at creation time. Do not use password login.
3. Log in and update:

```bash
sudo apt update && sudo apt -y upgrade
```

4. Turn on the firewall (allow only SSH, web):

```bash
sudo ufw allow 22/tcp && sudo ufw allow 80/tcp && sudo ufw allow 443/tcp && sudo ufw allow 443/udp && sudo ufw --force enable   # 443/udp: HTTP/3
```

5. Turn on automatic security updates:

```bash
sudo apt -y install unattended-upgrades && sudo dpkg-reconfigure -plow unattended-upgrades
```

6. Create a normal user for running the app (do not run it as root), and disable root and password SSH login (edit `/etc/ssh/sshd_config`: `PermitRootLogin no`, `PasswordAuthentication no`, then `sudo systemctl restart ssh`). Keep a second SSH session open while testing so you cannot lock yourself out.
7. Install Docker Engine and the Compose plugin by following Docker's official Ubuntu instructions (docs.docker.com/engine/install/ubuntu), then add your user to the `docker` group.

### 6.2 Point the domain at the server

Create the `A` record (section 4.2, D) and wait until `nslookup <domain>` shows the server's address. Caddy needs this to obtain the HTTPS certificate.

### 6.3 Get the code onto the server

Use a **read-only deploy key** so the server can pull code without a person's password:

1. On the server: `ssh-keygen -t ed25519 -f ~/.ssh/air_deploy -N ""`
2. In the GitHub repository: Settings, Deploy keys, Add deploy key, paste `~/.ssh/air_deploy.pub`, leave "Allow write access" off.
3. Clone into `/opt/air` (or the user's home):

```bash
git clone git@github.com:<org>/<repo>.git /opt/air
```

(Configure `~/.ssh/config` so GitHub uses the `air_deploy` key.)

### 6.4 Create the production settings file

1. Copy the template and edit it (never commit it):

```bash
cd /opt/air && cp .env.prod.example .env.prod && chmod 600 .env.prod
```

2. Fill every value. Section 17 lists each one and where it comes from. Generate secrets with:

```bash
python3 -c "import secrets; print(secrets.token_urlsafe(48))"
```

3. Copy the finished file into the **password manager** as a secure note.
4. The API refuses to start in production if `DEBUG` is on, if `SECRET_KEY` is weak, or if `CORS_ORIGINS` or `ALLOWED_HOSTS` contain `*`. This is on purpose.

### 6.5 Build the web app and start everything

Normally GitHub does this (`.github/workflows/deploy.yml`, set up in `GO_LIVE_GUIDE.md` step 11): it builds the web app with the production settings, uploads it, and runs `deploy/deploy.sh` on the server. The settings it builds with are repository variables and secrets: `DOMAIN`, `MAPTILER_WEB_KEY`, `ORG_NAME`, `CONTACT_EMAIL`, `POSTAL_ADDRESS`, `ACCESSIBILITY_COORDINATOR`, `ACCESSIBILITY_EMAIL`, `LEGAL_VENUE`. The `ORG_NAME` and following settings are printed on the privacy policy, terms and accessibility pages, so fill them in before the public launch.

By hand, from your computer (Git Bash on Windows), at a commit that is on `main`:

```bash
cd mobile && flutter build web --release --no-web-resources-cdn --dart-define-from-file=dart_defines.prod.json && cd ..
deploy/precompress.sh mobile/build/web
SHA=$(git rev-parse HEAD)
tar -czf - -C mobile/build/web . | ssh air@<server> "mkdir -p /opt/air/web/incoming && cat > /opt/air/web/incoming/$SHA.tar.gz"
ssh air@<server> "/opt/air/deploy/deploy.sh deploy $SHA"
```

`--no-web-resources-cdn` makes the app serve its own rendering engine instead of loading it from Google's servers (no third-party request, and the privacy policy depends on it). `deploy/precompress.sh` writes `.br` and `.gz` copies, which Caddy serves to browsers that accept them; the first visit is about a quarter smaller. Install `brotli` for the `.br` copies (`brew install brotli`).

`deploy/deploy.sh` copies the database first, switches the code and the web app (Caddy serves `/opt/air/web/current`, which points at one build in `web/releases/`), starts everything, and checks it from the server. If a check fails it puts the previous version back by itself. The API applies database migrations when it starts. The first poll of PurpleAir happens within a minute.

### 6.6 Check it works

1. Open `https://<domain>` in a browser: the map loads with a valid padlock.
2. `https://<domain>/health` returns OK.
3. On the server: `docker compose -f docker-compose.prod.yml ps` shows all containers healthy.
4. After 5 minutes the sensors on the map show current values.
5. Check the logs for errors: `docker compose -f docker-compose.prod.yml logs --tail 100 api worker beat`.
6. Create the first administrator (the lab account) from the server, then log in at `https://<domain>`:
   `docker compose -f docker-compose.prod.yml exec api python create_admin.py --email <lab address>`
   It asks for a password (at least 10 characters). Other people are invited from the app.

### 6.7 Backups (set this up the same day)

`deploy/backup.sh` copies the database every night to the backup storage (section 4.2, F): it checks that each copy can be read back, uploads it to Backblaze B2, and keeps **30 nightly and 12 monthly** copies (the one from the 1st of each month), plus the last 3 on the server. The setup script already scheduled it in cron (01:00 UTC); it starts once the key is in place:

```bash
cd /opt/air && cp deploy/backup.env.example backup.env && chmod 600 backup.env && nano backup.env
deploy/backup.sh          # once by hand, now
deploy/restore-test.sh    # proves the copy restores, in a throwaway database
```

- `backup.env` holds the B2 key and is kept apart from `.env.prod`, so the app's containers never see it.
- **A backup is only real after a restore test.** `deploy/restore-test.sh` runs every three months from cron (log: `backups/restore-test.log`); a person should read the result.
- Set `BACKUP_PING_URL` to a heartbeat monitor, so a night without a backup raises an alert.
- Also turn on the cloud provider's server snapshots (Hetzner "Backups" is about 20 percent of the server price).

### 6.8 Moving the existing data from the developer's computer to production

Today the database lives only on the developer's computer and holds real history (readings since mid-September 2026). Decide first:

- **Import it (recommended).** The history is useful to researchers and costs nothing to keep. Rows stored before October 2026 are marked as the older method (`ingest_version` empty); newer rows are marked 2, so exports can tell them apart.
- **Start fresh.** Simpler, but the production app begins with an empty history.

To import, do this once, **before** the first start of the API:

1. On the developer's computer, from the repository folder, make the dump inside the database container and copy it out. Don't redirect it with `>`: in Windows PowerShell that corrupts the binary file. `docker compose` finds the container whatever the folder is called.

```bash
docker compose exec -T postgres pg_dump -U air_user -d air_db -Fc -f /tmp/air_db_import.dump
docker compose cp postgres:/tmp/air_db_import.dump ./air_db_import.dump
```

The dump contains the user accounts (password hashes): move it privately and delete every copy after the import.

2. Copy it to the server: `scp air_db_import.dump <user>@<server>:/opt/air/`
3. On the server, start only the database, restore, then start everything:

```bash
cd /opt/air && docker compose -f docker-compose.prod.yml --env-file .env.prod up -d postgres
docker compose -f docker-compose.prod.yml exec -T postgres sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner' < air_db_import.dump
docker compose -f docker-compose.prod.yml --env-file .env.prod up -d --build
```

4. Check in the app that the graphs show the old history, then delete the dump file from the server and from the developer's computer (it is a full copy of the data).

The same procedure moves the data between servers or into a managed database later (change only where the restore command connects).

---

## 7. Moving the code to the lab (GitHub)

**[LAB]** creates the organization, **[DEV]** transfers the repository.

1. The lab creates the GitHub organization (section 4.2, C) with at least two Owners and 2FA required.
2. The developer opens the repository, Settings, Danger Zone, **Transfer ownership**, and types the organization name. GitHub redirects the old address to the new one, so existing links keep working.
3. In the organization, add the developer as a Member or Outside collaborator (write access only).
4. Re-check after the transfer:
   - Branch protection on `main` (pull request required, status checks `backend` and `mobile` required, force pushes blocked).
   - Actions are enabled and the latest run is green.
   - Update the local copy: `git remote set-url origin https://github.com/<org>/<repo>.git`.
5. Add the server's deploy key (section 6.3) in the new location.
6. Update the address in the README and the guide if it is mentioned.
7. Keep the old personal account's access only until the first deployment from the new location works, then remove it.

---

## 8. Shipping updates: the release process

### 8.1 The flow (already in use)

1. Work happens on a branch named `phase-N-topic` or `fix-...`.
2. A pull request is opened into `main`. The automatic checks must pass: backend tests, Flutter analysis and tests, the web build and the Docker image build.
3. A person tries the change and approves.
4. Merge into `main`.
5. Tag a release: `git tag -a v1.1.0 -m "..." && git push origin v1.1.0` (the existing `v1.0-baseline` is the first marker).
6. Deploy to the server (8.2).

### 8.2 Deploying a release

Merging into `main` deploys by itself, about 10 minutes after the checks pass (`.github/workflows/deploy.yml`). In order:

1. CI passed on the commit, including `production-stack`, which starts the whole production setup and proves that a broken version rolls back.
2. GitHub builds the web app and uploads it to the server.
3. The server (`deploy/deploy.sh`) copies the database to `backups/pre-deploy/` (the last 5 are kept), switches to the new code and web app, and checks the site, including that the poller runs. If anything fails, the previous version comes back, with the database copy restored if a migration ran.
4. GitHub checks the live site from outside; if that fails, it asks the server to go back. A failed deploy fails the run, and GitHub emails about it.

To deploy by hand, see section 6.5. `deploy/deploy.sh status` shows what is deployed.

### 8.3 Rolling back

```bash
ssh air@<server> /opt/air/deploy/deploy.sh rollback
```

It goes back to the version before the last deploy: code, web app, and, only if a migration ran, the database copy taken just before that deploy (readings collected since that deploy are then lost; otherwise they are kept). To go further back, restore a nightly copy (section 9.4) and then deploy the matching commit (Actions → Deploy → Run workflow, with its sha).

### 8.4 What the deploy key can do

GitHub logs in as `air` with a key of its own. On the server that key is locked to `deploy/ssh-gate.sh`: it can upload a web build, deploy a commit that is on `main`, roll back, and show the status. It cannot open a shell or read files.

---

## 9. Running it: the operations runbook

### 9.1 Who does what

| Task | How often | Who |
|---|---|---|
| Check the uptime monitor alerts | Continuous (email and phone) | DEV / LAB technical contact |
| Look at the admin status page (Phase 7c): last poll per area, key health | Weekly | LAB technical contact |
| Apply OS security updates (automatic) and reboot when asked | Monthly | IT / DEV |
| Update the app to the newest release | When released | DEV |
| Update Docker base images (rebuild with `--build`) | Quarterly | DEV |
| Restore test of the latest backup | Quarterly | DEV with LAB witness |
| Renew domain, check certificates (automatic), review accounts and members | Yearly, with the calendar reminders in section 16 | LAB |
| Check PurpleAir point balance and MapTiler usage | Monthly | LAB |

### 9.2 Everyday commands (on the server, in `/opt/air`)

| What | Command |
|---|---|
| Status of everything | `docker compose -f docker-compose.prod.yml ps` |
| Recent logs of one part | `docker compose -f docker-compose.prod.yml logs --tail 200 -f api` |
| Restart one part | `docker compose -f docker-compose.prod.yml restart worker` |
| Restart everything | `docker compose -f docker-compose.prod.yml --env-file .env.prod up -d` |
| Disk space | `df -h` and `docker system df` |
| Free old Docker leftovers | `docker image prune -f` |

### 9.3 When something goes wrong

| Symptom | Check first | Usual fix |
|---|---|---|
| Site does not open | `docker compose ... ps`, then `logs web` | Restart `web`; check the domain still points at the server; check the disk is not full |
| Map shows old data, "no update for N min" | `logs worker` and `logs beat`; admin status page | Restart `worker` and `beat`; check the PurpleAir key and point balance |
| Poll errors 401 or 403 | The PurpleAir key was revoked or out of points | Add a valid key (Phase 7c admin screen, or `.env.prod`) and restart |
| Place search shows an error | `MAPTILER_SERVER_KEY` missing or the key is over quota | Fix the key; check usage on cloud.maptiler.com |
| Login codes never arrive | Mail settings, spam folder | Check the SMTP account and DNS records |
| Disk full | `df -h`, `docker system df` | Prune images; check log size; raise the disk |
| Certificate error | `logs web` | The domain no longer points to the server, or ports 80/443 are blocked |
| After a reboot nothing runs | `docker compose ps` | Containers restart automatically; if not, run the `up -d` command |

### 9.4 Restoring from a backup

1. Stop the writers: `docker compose -f docker-compose.prod.yml stop api worker beat`.
2. Download the wanted dump from the backup storage to the server.
3. Restore (this replaces the current data):

```bash
docker compose -f docker-compose.prod.yml exec -T postgres sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists' < air_YYYY-MM-DD.dump
```

4. Start again: `docker compose -f docker-compose.prod.yml --env-file .env.prod up -d`.
5. Practice this on a scratch machine quarterly so that the first time is not during an emergency.

### 9.5 Planned changes you may be asked for

- **Add a monitored area:** Phase 7c lets an administrator enter the four corners of a new area in the app, no server work needed.
- **Replace the PurpleAir key:** also an admin screen in Phase 7c.
- **Change how long data is kept:** the admin setting (default 365 days). Lowering it deletes research data permanently, so it asks for an emailed confirmation code.

---

## 10. Security checklist

- [ ] Server login by SSH key only, root login off, firewall allows only 22 (ideally restricted to university addresses), 80 and 443.
- [ ] Automatic security updates on.
- [ ] `.env.prod` has mode 600, exists only on the server and in the vault, and is never committed.
- [ ] Every secret was freshly generated for production (not reused from development).
- [ ] 2FA on GitHub, the registrar, PurpleAir, MapTiler, the cloud provider, the backup storage, Apple and Google.
- [ ] At least two owners on every account.
- [ ] Database and Redis are not reachable from the internet (the compose file already keeps them internal).
- [ ] Backups run nightly and a restore has been tested.
- [ ] The MapTiler web key is restricted to the lab's domain if the plan allows (Flex).
- [ ] Offboarding: when someone leaves, remove them from GitHub, the password manager, the server (`~/.ssh/authorized_keys`), PurpleAir, MapTiler and the stores, then rotate any secret they could read.
- [ ] Rotation: change `SECRET_KEY` and database passwords yearly or after any suspected leak (changing `SECRET_KEY` logs everyone out).

---

## 11. Mobile apps: Android and iOS

The phone apps are the same Flutter code. They only need the web version running first, because they talk to the same server.

### 11.1 Decisions before building

| Decision | Why it matters | Who |
|---|---|---|
| **The permanent app ID**, for example `il.ac.<university>.<lab>.airquality` | It can never change after the first upload to either store. Use a reverse of a domain the university or lab controls. | LAB decides, DEV applies it |
| **App name** shown on phones ("Air Quality Monitor" today, with a Hebrew name optional) | Store listing | LAB |
| **Publisher name** | Shown on the store. With an organization account it is the university. | LEGAL |
| **iPad support** | If on, Apple also requires iPad screenshots. iPhone-only is simpler. | LAB |
| **Reviewer login** | Once login exists (Phase 7), the stores need a test account for the reviewers. | DEV |

### 11.2 Accounts

**Both stores require a D-U-N-S number for an organization account.** Start the D-U-N-S request first (section 4.2, K), because everything else waits on it. Registering as an organization rather than a person also shows the university as the publisher and avoids the extra testing rule that Google applies to new personal accounts.

#### Apple Developer Program (organization)

- **Cost:** 99 USD per year. Apple states that **accredited educational institutions worldwide** can enroll with a **fee waiver**: ask the university (question 2) and use Apple's fee waiver page.
- **Requirements** (from Apple): the university as a legal entity (not a lab, trade name or branch), a free D-U-N-S number, a person with legal authority to bind the organization (or a reference who can confirm it), a work email on the organization's domain, a public working website for the organization, and an Apple Account with 2FA. Apple may phone to verify and may ask for notarized documents.
- **Steps:** [LEGAL / LAB] enroll at developer.apple.com/programs/enroll with the organization's details, wait for Apple's verification email, accept the agreement, pay (or complete the waiver). Add the developer as a team member with the App Manager or Developer role.
- **Lead time:** about 1 to 4 weeks after the D-U-N-S exists (Apple does not publish a fixed time).

#### Google Play Console (organization)

- **Cost:** 25 USD, once.
- **Requirements** (from Google): a D-U-N-S number and identity verification of the organization. Google's documentation does not specify a testing rule for organization accounts; **new personal accounts** must run a closed test with at least 12 testers for 14 continuous days before production. Confirm in Play Console that an organization account is not asked for this, and if it is, recruit 12 lab members and friends as testers.
- **Steps:** [LEGAL / LAB] register at play.google.com/console as an Organization, complete verification, pay, then invite the developer with the Release manager role.
- **Lead time:** about 1 to 3 weeks after the D-U-N-S exists.

### 11.3 Android: build and publish

1. **[DEV] Create the upload key once** and back it up in the vault (losing it means no more updates):

```bash
keytool -genkey -v -keystore airquality-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

2. **[CLAUDE]** wires the key into the build (a git-ignored `key.properties` and a release signing configuration) and applies the permanent app ID.
3. Build the bundle:

```bash
cd mobile && flutter build appbundle --release --dart-define=API_BASE_URL=https://<domain> --dart-define=MAPTILER_KEY=<map key>
```

4. **[LAB / DEV] In Play Console:** create the app, fill in the store listing (title and descriptions in English and Hebrew, at least 2 phone screenshots, a 1024x500 feature image, the 512x512 icon), the content rating, the target audience, the ads declaration (none), the Data safety form (no personal data collected from regular users), and the **privacy policy URL** (Phase 8 produces the page). Upload the bundle to **Internal testing** first, then Closed testing, then Production. Play App Signing is on by default: Google holds the final key, you hold the upload key.

### 11.4 iOS: build and publish

1. **A Mac with Xcode is required** to build iOS apps. Options: a lab Mac, a borrowed Mac, or a cloud build service (Codemagic, or GitHub Actions macOS runners). Cloud services cost roughly 0 to 30 USD per month for occasional builds (verify).
2. In Xcode choose the organization team, keep "Automatically manage signing" on, and confirm the permanent bundle ID.
3. Build and upload:

```bash
cd mobile && flutter build ipa --release --dart-define=API_BASE_URL=https://<domain> --dart-define=MAPTILER_KEY=<map key>
```

Upload with Apple's Transporter app (or from Xcode Organizer).
4. **[LAB / DEV] In App Store Connect:** create the app with the same bundle ID, add screenshots (6.9 inch iPhone; iPad too if supported), description, privacy policy URL and the App Privacy answers (data not collected from regular users). Test through **TestFlight**, then submit for review (usually 1 to 3 days).

### 11.5 Before each store release

- [ ] The web backend is live on HTTPS (release builds refuse plain `http://`).
- [ ] A map key suitable for apps is used (section 4.2, H). MapTiler keys cannot be locked to an app, so treat the app's key as public.
- [ ] The version in `mobile/pubspec.yaml` is increased (for example `1.0.1+2`; the number after the plus must always go up).
- [ ] The privacy policy and accessibility statement pages exist (Phase 8).
- [ ] A reviewer test account is ready and written in the review notes (after Phase 7).
- [ ] Store texts exist in English and Hebrew.

### 11.6 Updating the phone apps later

Server changes ship to everyone instantly. Phone app changes need a new build, a version bump and store review. Plan phone releases separately and less often than web releases.

---

## 12. Legal and compliance (Israel)

This is a summary to prepare questions for [LEGAL], not legal advice.

| Topic | What applies | What the app does |
|---|---|---|
| **Privacy law** | Israel's Protection of Privacy Law was amended (Amendment 13, in force since 14 August 2025): the duty to register most databases was narrowed to high-risk cases (for example very large sensitive databases or data brokers), a privacy officer is required only above certain thresholds, and the Privacy Protection Authority has stronger enforcement powers. | Public air-quality data plus a few staff accounts (name, email, role). No tracking, no advertising. Likely well below the registration and officer thresholds. [LEGAL] should confirm this in writing. |
| **Privacy policy** | Needed for the stores and for transparency. | Phase 8 writes it in English and Hebrew from the real data inventory. Needs the lab's legal name, contact email and postal address. |
| **Terms of use** | Informational use only, not medical advice, no warranty, data attribution. | Phase 8. |
| **Accessibility** | Israeli equal-rights regulations require public-facing websites to follow Israeli Standard 5568 at level AA (aligned with WCAG), with an accessibility statement naming a coordinator and a way to send feedback. Check with [LEGAL] whether and how this applies to a university research app and to mobile apps. | Phase 8: semantic labels, keyboard use, contrast checks, statement page. Needs the name and email of the accessibility coordinator. |
| **Cookies** | The app sets no cookies and no tracking. | No cookie banner is needed; the privacy policy says so. |
| **Data sources and licenses** | PurpleAir data, MapTiler and OpenStreetMap map data, fonts. | Attribution is shown in the app. Phase 8 adds a licenses page. |
| **Research ethics** | If exported data is used in publications, check the university's data policy. | Exports mark which rows used the older averaging method. |
| **Where data is stored** | Some universities require storage in Israel. | Question 13 in section 2 decides the hosting region. |

---

## 13. Costs

All prices in USD unless marked EUR, before tax, **(verify)** before buying.

### 13.1 One-time

| Item | Cost |
|---|---|
| D-U-N-S number | Free |
| Google Play registration | 25 |
| Domain (only if you buy one) | 10 to 40 per year |
| An Android upload key | Free |

### 13.2 Recurring, by scenario

| Item | A. University hosts (minimum) | B. Independent cloud (recommended if IT cannot host) |
|---|---|---|
| Server | 0 | about 7 to 14 (Hetzner, 2 vCPU and 4 GB, plus 20 percent for server backups) |
| Domain | 0 (subdomain) | about 1 to 3 per month (10 to 40 per year) |
| Backup storage | 0 to 1 | under 1 |
| Managed database (only if required) | 0 (university service) | about 15 to 40 on top, otherwise 0 (database stays on the server) |
| MapTiler | 0 (Free, one key, non-commercial) | 30 (Flex, separate keys) |
| Outgoing email | 0 (university relay or free tier) | 0 (free tier) |
| Uptime monitoring | 0 | 0 |
| Password manager | 0 | about 4 per user |
| PurpleAir points | from existing balance | about 1 per 100,000 points used (measure first) |
| **Approximate monthly total** | **0 to 5** | **45 to 60** |

### 13.3 Phone stores (yearly)

| Item | Cost |
|---|---|
| Apple Developer Program | 99 per year (may be waived for accredited educational institutions) |
| Mac build (cloud service, if you have no Mac) | about 0 to 30 per month, only while building |
| Google Play | 0 after the 25 one-time fee |

### 13.4 How costs grow

- More monitored areas mean more PurpleAir points and more database space, roughly in proportion to the number of sensors.
- More visitors mean more MapTiler requests: this is the first limit the free plan hits.
- The server size only needs to grow if many areas or many simultaneous researchers are added.

---

## 14. Order of operations and lead times

**This week**

1. [LAB] Shared lab mailbox and password manager.
2. [LAB] GitHub organization with two owners and 2FA.
3. [LEGAL] D-U-N-S request (the longest wait, up to about 6 weeks): ask the university first.
4. [DEV] Send University IT the questions on hosting, a subdomain and email relay (section 2, questions 5 to 7), and agree the product name, domain and app ID (section 4.4).
5. [LAB] PurpleAir and MapTiler accounts in the lab's name.

**Next 2 weeks**

6. [IT / LAB] Server created, domain pointing at it.
7. [DEV] Section 6: first deployment with real HTTPS, backups running, monitoring on, and the existing data imported if wanted (6.8).
8. [DEV] Transfer the repository to the organization (section 7).

**Then**

9. [CLAUDE / DEV] The login and admin phase (7a, 7b, 7c) and the compliance pages (Phase 8), so the app is ready for the public.
10. [LEGAL / LAB] Apple and Google organization accounts as soon as the D-U-N-S arrives.
11. [DEV] Phone builds and store submissions (section 11).

---

## 15. How this connects to the login and admin phase (7a)

Phase 7a builds accounts, login, roles and emailed one-time codes. It cannot be finished or tested for real without several items from this guide:

| 7a needs | From this guide | Without it |
|---|---|---|
| A lab email account the server can send from | Item I (SMTP) | Codes can only be printed to the developer's screen. This works for testing but not for the lab. |
| The lab head's real email | Section 2, question 3 | The first administrator cannot be created for real |
| A second administrator | Section 2, question 4 | One person could lock the lab out of its own admin screens |
| A permanent domain with HTTPS | Items D and E | Login works locally, but passwords and codes must never travel over plain HTTP in production |
| The password manager | Item B | Admin passwords and the server `.env.prod` have no safe home |
| Settings for secrets | Section 17: `SECRET_KEY` and the new `DATA_ENCRYPTION_KEYS` | API keys entered by an administrator in Phase 7c cannot be stored encrypted |

**Suggested order:** finish this guide (Phase 2), collect the answers in section 2, then do Phase 7a using the real email account and the lab head's address. In the meantime Phase 7a can be built and tested locally with emails printed to the console, and switched to the real mail account with one setting.

---

## 16. Handover checklist

Keep a filled copy in the password manager. Update it when anything changes.

| Item | Account email | Owners (at least 2) | Renewal date | 2FA on | Recovery codes in vault |
|---|---|---|---|---|---|
| Shared lab mailbox | | | | | |
| Password manager | | | | | |
| GitHub organization | | | n/a | | |
| Domain / subdomain | | | | | |
| Server / cloud account | | | | | |
| Backup storage | | | | | |
| Managed database (if used) | | | | | |
| PurpleAir | | | | | |
| MapTiler | | | | | |
| Outgoing email service | | | | | |
| Uptime monitoring | | | | | |
| D-U-N-S number | | | n/a | n/a | n/a |
| Apple Developer Program | | | | | |
| Google Play Console | | | n/a | | |
| Android upload key and passwords | | | n/a | n/a | |

Handover is complete when:

- [ ] The repository lives in the lab's GitHub organization and the developer has member access only.
- [ ] The site works at its permanent address with HTTPS.
- [ ] Two lab people can log in as administrators (after Phase 7).
- [ ] Two lab people can log in to the server.
- [ ] A restore from backup has been tested in front of a lab person.
- [ ] Section 9 has been walked through with the lab technical contact.
- [ ] All secrets are in the vault and not in anyone's personal files.
- [ ] Calendar reminders exist for renewals (domain, Apple, certificates are automatic, backup test).

---

## 17. Appendix: every setting the server reads

These go in `.env.prod` on the server (template: `.env.prod.example`). Never commit the real file.

| Setting | What it is | Where the value comes from |
|---|---|---|
| `POSTGRES_DB`, `POSTGRES_USER` | Database name and user | You choose (for example `air_db`, `air_user`) |
| `POSTGRES_PASSWORD` | Database password | Generate a random value |
| `REDIS_PASSWORD` | Cache password | Generate a random value |
| `SITE_ADDRESS` | The domain, for example `air.example.ac.il` | Item D |
| `ENVIRONMENT` | `production` | Fixed |
| `DEBUG` | `false` | Fixed |
| `SECRET_KEY` | Signs login tokens, at least 32 random characters | Generate a random value |
| `CORS_ORIGINS` | JSON list with `https://<domain>` | Same domain |
| `ALLOWED_HOSTS` | JSON list with the domain | Same domain |
| `DATA_RETENTION_DAYS` | How many days of readings are kept (default 365) | Lab decision |
| `PURPLEAIR_API_KEY` | PurpleAir READ key | Item G |
| `PURPLEAIR_BBOX_*` | First monitored area (Modiin by default); used once to create the first area, later areas are managed in the admin screens | Lab decision |
| `MAPTILER_SERVER_KEY` | MapTiler key used by the server for place search | Item H |
| `SEARCH_BBOX` | Area place search is limited to, `west,south,east,north` (default: Israel and surroundings) | Lab decision |
| `PUBLIC_APP_URL` | `https://<domain>`; invitation and password-reset links start with it | Same domain |
| `EMAIL_BACKEND` | `smtp` in production (`console` only prints emails) | - |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM_NAME` | Outgoing email for invitations and password resets; port 587 | Item I |
| `DATA_ENCRYPTION_KEYS` | Encrypts stored PurpleAir keys (added in Phase 7c) | Generated once, stored in the vault |

Build-time settings for the web and phone apps (not on the server):

| Setting | Meaning |
|---|---|
| `API_BASE_URL` | The public address of the server, for example `https://air.example.ac.il` |
| `MAPTILER_KEY` | The map key shipped inside the app (public by nature) |

---

## 18. Appendix: sources

Researched October 2026. Third-party comparison sites are marked; always confirm on the provider's own page.

- Apple, enrollment requirements and fees: https://developer.apple.com/support/enrollment/ (organization needs a D-U-N-S number, legal entity, authority, work email and website; 99 USD per year; accredited educational institutions worldwide can enroll with a fee waiver)
- Google Play, organization accounts: https://support.google.com/googleplay/android-developer/answer/13634885 (D-U-N-S required and free to obtain)
- Google Play closed-testing rule for new personal accounts: third-party summaries, for example https://www.rapidnative.com/deploy/google-play-12-tester-requirement (verify against Play Console help)
- D-U-N-S: https://www.dnb.com/duns/get-a-duns.html (free, up to 30 business days) and D&B Israel https://dbisrael.co.il/en/business-promotion/optimization/duns-number/
- MapTiler plans: https://www.maptiler.com/cloud/pricing/ (Free: 1 key, 100k requests; Flex 30 USD per month: 1,000 keys, 500k requests)
- Hetzner Cloud: https://www.hetzner.com/cloud/ and the price notes at https://docs.hetzner.cloud/whats-new (2026 price changes; locations Germany, Finland, Singapore, USA)
- DigitalOcean droplets: https://www.digitalocean.com/pricing/droplets (no Israel region)
- AWS Tel Aviv region: https://aws-pricing.com/il-central-1.html (third party); Google Cloud Tel Aviv: https://gcloud-compute.com/me-west1.html (third party)
- Backblaze B2: https://egresscost.com/backblaze-b2 and https://costbench.com/software/cloud-infrastructure/backblaze-b2/ (third party; 6.95 USD per TB per month)
- Email services: https://dreamlit.ai/blog/best-sendgrid-alternatives (third party; Brevo about 300 per day, Resend 3,000 per month)
- Uptime monitoring: https://notifier.so/guides/uptimerobot-pricing-2026/ (third party; UptimeRobot free plan non-commercial)
- PurpleAir points and pricing: community and third-party summaries; official pages at develop.purpleair.com (verify directly, the pricing page did not load in research)
- Israel privacy law Amendment 13: https://iapp.org/news/a/israel-marks-a-new-era-in-privacy-law-amendment-13-ushers-in-sweeping-reform and https://www.mondaq.com/privacy-protection/1709950/major-amendment-to-privacy-law-in-israel
- Israel accessibility: https://regulations.clym.io/israeli-standard-5568-is-5568 (third party) and university accessibility statements such as https://english.tau.ac.il/node/2386
- Israeli domains: https://www.domaindetails.com/tlds/il (third party; registry ISOC-IL)
