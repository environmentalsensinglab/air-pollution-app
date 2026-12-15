# What to buy, and how: a guide for the supervisor

Everything the app needs that costs money, step by step. No technical setup is needed: once you've bought something, the developer sets it up. One sitting of 1 to 2 hours covers it all.

**What it costs in total:** about 6 to 10 EUR a month for the server, 10 to 15 USD a year for the address, and the sensor data (PurpleAir points), which we measure during the pilot. Everything else is free.

## Before you start

- **The lab Google account** (for example `airquality.lab@gmail.com`) exists and you can sign in to it. See `GO_LIVE_GUIDE.md` step 2.
- **The lab's password manager** (Bitwarden) is open. Every password you create goes straight into it.
- **A payment card** the lab can use. Each service emails its invoices to the lab account; forward them to the finance office as usual.
- **The chosen web address** (domain), from step 1 of the guide.

The same three rules apply to every service:
1. **Sign up with the lab Google account.** Where you see "Continue with Google", use it, so there is no extra password to keep.
2. **Otherwise,** let Bitwarden generate the password and save it there right away.
3. **Turn on two-step verification** in the service's security settings, and save its recovery codes in the same Bitwarden entry.

**Never send a password or key to the developer** by chat or email. It's in the shared vault, so just tell them "done".

---

## 1. The web address (domain): buy this first

Buy it first, before anything else. It doesn't depend on the server, and buying early reserves the name. The developer connects it to the server later.

**For `.org` or `.com` (recommended), use Porkbun:**

1. Go to **porkbun.com** and type the chosen name in the search box.
2. Check the result says it's available. Look at **both** prices, the first year and the **renewal**; renewal should be about 10 to 15 USD a year. If the renewal price is much higher, tell the developer before buying.
3. Add it to the cart. **Don't add extras:** no email hosting, website builder or SSL certificate is needed. "WHOIS privacy" is free and already on; leave it on.
4. At checkout, create an account with the lab email and a Bitwarden-generated password.
5. Fill in the contact details as the **lab**: the lab's name, the university's address and the lab email. Then pay.
6. **Confirm the email** Porkbun sends to the lab account. This is required: without it the address stops working after 15 days.
7. In the account:
   - turn on two-step verification;
   - open the domain and check that **Auto Renew** is on.
8. Add a calendar reminder in the lab account one month before the renewal date.

**For `.org.il` or `.co.il`:** use any registrar accredited by ISOC-IL (the list is on isoc.org.il). The steps are the same.

**For a free university address** such as `air.<university>.ac.il`: don't buy anything. Ask the university IT department to create it, and they'll ask the developer for the server's address later.

---

## 2. The server account (Hetzner)

You only open the account and add the card. **Nothing is charged** until the developer creates the server; after that it costs about 6 to 10 EUR a month, billed monthly.

1. Go to **hetzner.com** and choose Cloud → **Sign up**. Register with the lab email.
2. Confirm the email, then fill in the details. Choose an organisation or company account where offered, with the lab's or university's name and address.
3. **Add the payment card.** Hetzner sometimes runs a check on new customers, such as a photo of an ID or a small prepayment. That's normal; follow the instructions on screen.
4. Account → Security: turn on two-step verification.
5. Open the **Cloud Console**. Create a new project called **Air Quality**.
6. In that project, go to **Security → Members → Invite member**. Enter the developer's email and choose the role **Admin**. The developer can then create and manage the server, but can't change billing.
7. **Don't create a server yourself.** The developer does that when the code is ready.

---

## 3. Backup storage (Backblaze B2)

Every night the server saves a copy of all the data here, outside the server, so nothing is lost if the server fails or is hacked. The first 10 GB are free, and we expect to stay under that.

1. Go to **backblaze.com**, choose **B2 Cloud Storage**, then **Sign up**. Use the lab email.
2. **Choose the region "EU Central"** on the sign-up page. It can't be changed later, and it keeps the data in Europe like the server.
3. Turn on two-step verification (My Settings → Security).
4. **Add the payment card** (My Settings → Billing), so the backups don't stop if they ever pass 10 GB.
5. Open **Caps & Alerts** and set a daily cap of **1 USD** for storage. A mistake then can't cost more than that.
6. **Don't create anything else.** The developer creates the backup "bucket" and its key.

---

## 4. Sensor data (PurpleAir points)

The app reads sensor data from PurpleAir, which charges in "points", paid in advance. The number of points needed depends on how many sensors and areas we follow, so we measure it during the pilot first.

1. Go to **develop.purpleair.com** and sign in with the lab Google account.
2. **Now:** buy a small first amount so the pilot can start. The developer will suggest how many (roughly 10 to 20 USD).
3. **After the first week of the pilot,** the developer reads the real weekly use from the app's status page and tells you how many points a year needs. Buy that amount then.
4. Points belong to the account that bought them. If points were bought earlier on someone's personal account, the developer will ask PurpleAir whether they can be moved.

---

## Free, nothing to buy

| Service | What it does |
|---|---|
| GitHub (an organisation, with the code public) | Holds the code |
| MapTiler (free plan) | The map pictures and place search |
| Gmail (an App Password) | Sends invitation and password emails |
| Bitwarden (free plan, two people) | The shared password vault |
| An uptime monitor (Better Stack or UptimeRobot) | Emails us if the site goes down |

## When you're done

Tell the developer: "Done: domain, Hetzner, Backblaze, PurpleAir." Everything they need is in the vault.

## Once a year

- Check the renewal email for the domain. Auto-renew pays it, but make sure the card is still valid.
- Look at the year's Hetzner invoices and the PurpleAir points left.
