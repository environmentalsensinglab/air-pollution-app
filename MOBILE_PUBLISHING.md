# Publishing the Android & iOS apps

> The full picture (every account, who owns it, costs, server, backups, ownership rules) is in [LAB_PRODUCTION_GUIDE.md](LAB_PRODUCTION_GUIDE.md). This file is the phone-specific checklist and is kept consistent with section 11 of that guide.

The web version ships first. This is everything needed to publish the mobile apps later: what's already done, which accounts to open, and the exact steps. Items marked **(you)** need your identity, payment or physical access; everything else can be done in a coding session.

## Already done

- Release builds work: Android release APK verified (network permission, plain HTTP disabled), iOS config ready.
- App name ("Air Quality Monitor"), icon (all sizes, including Android adaptive icons) and web/PWA icons.
- Build-time server address: `--dart-define=API_BASE_URL=https://<your domain>`.
- iOS export-compliance flag set (HTTPS only), so App Store Connect won't ask on every upload.

## Costs

| Item | Cost |
|---|---|
| Google Play developer account | $25 once |
| D-U-N-S number (needed for organization accounts on both stores) | Free |
| Apple Developer Program | $99 / year (Apple offers a fee waiver to accredited educational institutions worldwide: ask the university) |
| A Mac with Xcode (required to build iOS) | own one, borrow one, or a cloud Mac / CI service (e.g. Codemagic, GitHub Actions macOS runners) |

## Step 1 — Decide the permanent app ID

It can never change after the first upload to either store. You chose a lab/institution domain: use the reverse of a domain the lab controls, e.g. `il.ac.<university>.<lab>.airquality`. Once decided, a session updates it in:

- `mobile/android/app/build.gradle.kts` → `namespace` and `applicationId` (and move `MainActivity.kt` to the matching package folder)
- `mobile/ios/Runner.xcodeproj/project.pbxproj` → `PRODUCT_BUNDLE_IDENTIFIER`

## Step 2 — Open the accounts (you)

**Account type matters.** Both stores offer *personal* and *organization* accounts:

- **Organization** (recommended if the lab publishes it): the store listing shows the university as publisher. Requires a **D-U-N-S number** for the legal entity, which is the university or its research company, not the lab (free from Dun & Bradstreet, in Israel through D&B Israel; normal processing can take up to 30 business days; universities often have one already: ask the finance or research office). Apple also needs a work email on the organization's domain, a public website, and a person with legal authority. Verification can take weeks, so start the D-U-N-S request first.
- **Personal**: faster, but your own name is shown as the publisher. On Google Play, new personal accounts must also run a **closed test with at least 12 testers for 14 consecutive days** before they can publish to production (check the current numbers in Play Console — Google has changed them before).

Then:
1. **Google Play Console** — https://play.google.com/console → pay $25, verify identity.
2. **Apple Developer Program** — https://developer.apple.com/programs/enroll → needs an Apple ID with two-factor authentication; pay $99/year.

## Step 3 — Write a privacy policy (you, ~30 min)

Both stores require a public privacy-policy URL. For this app it's short — it can be a page on the lab's website. It should state:

- No accounts or sign-up for regular users; no personal data is collected or stored.
- Place searches typed into the app are sent to our server and, to find suggestions, to the MapTiler geocoding service; the text is not stored or logged by our server.
- Map tiles are loaded from MapTiler; air-quality data comes from PurpleAir sensors.
- The server keeps standard request logs (IP address) for security and abuse prevention.
- Contact email for questions.

## Step 4 — Android release

1. **Create the upload signing key (you)** — once, and back it up somewhere safe (password manager + offline copy). Losing it means you can't update the app.
   ```bash
   keytool -genkey -v -keystore airquality-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Keep the `.jks` file and its passwords **out of git**.
2. **Wire it into the build** (a session can do this): a git-ignored `mobile/android/key.properties` pointing at the keystore, and a `release` signing config in `build.gradle.kts` (release builds currently use the debug key, which Google Play rejects).
3. **Build the bundle**:
   ```bash
   cd mobile
   flutter build appbundle --release --dart-define=API_BASE_URL=https://<your domain>
   ```
   Output: `mobile/build/app/outputs/bundle/release/app-release.aab`.
4. **Play Console (you)**: create the app, then complete:
   - Store listing: title, short and full description (English + Hebrew), at least 2 phone screenshots, feature graphic (1024×500), icon (512×512 — `mobile/assets/icon/icon.png` scaled down).
   - Content rating questionnaire, target audience, ads declaration (none).
   - Data safety form: no data collected or shared (see privacy policy).
   - Privacy policy URL.
   - Upload the `.aab` to **Internal testing** first, then Closed testing → Production. Play App Signing is on by default: Google holds the final signing key; yours is the upload key.

## Step 5 — iOS release (needs a Mac)

1. On the Mac: install Xcode and Flutter, clone the repo, run `flutter pub get`, then open `mobile/ios/Runner.xcworkspace`.
2. In Xcode → Runner target → *Signing & Capabilities*: choose your team; leave "Automatically manage signing" on; confirm the bundle ID from Step 1.
3. **Decide on iPad**: the project currently allows iPad, which means App Store review also requires iPad screenshots. To ship iPhone-only, set *Supported Destinations* to iPhone in Xcode.
4. **Build and upload**:
   ```bash
   cd mobile
   flutter build ipa --release --dart-define=API_BASE_URL=https://<your domain>
   ```
   Upload `build/ios/ipa/*.ipa` with Apple's **Transporter** app (or Xcode → Organizer).
5. **App Store Connect (you)** — https://appstoreconnect.apple.com: create the app record (same bundle ID), add screenshots (6.9" iPhone; iPad too if supported), description, privacy policy URL, and the "App Privacy" answers (data not collected). Test via **TestFlight**, then submit for review (usually 1–3 days).

## Step 6 — Before the first mobile release

- [ ] Backend live on HTTPS (see `README.md` → Production deployment). Mobile release builds refuse plain `http://`.
- [ ] Create a separate production MapTiler key and restrict it to your domain and app IDs (MapTiler dashboard → key → allowed origins / bundle IDs); build with `--dart-define=MAPTILER_KEY=...`.
- [ ] Bump `version:` in `mobile/pubspec.yaml` for every store upload (e.g. `1.0.1+2` — the number after `+` must always increase).
- [ ] If the researcher login exists by then, the stores need a test account for reviewers.
