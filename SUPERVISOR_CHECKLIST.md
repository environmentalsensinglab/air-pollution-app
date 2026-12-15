# What we need from the supervisor / lab head

Only decisions, payments and information that the **supervisor or lab head** provides. Everything the **university** must provide (server, database, email, backups, security answers, D-U-N-S) is in `EMAIL_TO_UNIVERSITY.md`.

**How to buy each item, step by step:** `SUPERVISOR_PURCHASES.md`. **The whole path to production:** `GO_LIVE_GUIDE.md`.

## Needed now

| # | What | Why |
|---|---|---|
| 1 | Buy the domain, registered in the lab's name (about 10 to 15 USD per year), and tell us the name | It is built into the phone apps and cannot change later. Until then we use a free temporary name |
| 2 | Approve the pilot budget: external test server about 6 to 12 EUR per month, backup storage under 1 USD per month; optional map plan 30 USD per month | A test server can be created the same day |
| 3 | Approve sending the email in `EMAIL_TO_UNIVERSITY.md` (and who sends it) | Lead times are weeks |

## For accounts and admin features (Phase 7)

| # | What | Why |
|---|---|---|
| 4 | Real email address of the lab head (the first administrator) | Accounts are created by invitation to real addresses |
| 5 | The first researchers to invite (name, email) | They get the first invitations |
| 6 | A PurpleAir account in the lab's name with a **new** read API key | The lab, not a person, should own the data source |
| 7 | Export policy: who may download data, under what attribution or license, how long exported data may be kept | Export file header and terms of use |
| 8 | Which researcher fields are needed first (raw channels, particle counts, diagnostics) | Order of the explorer features |
| 9 | Which admin options the lab wants (keys, areas, users, hide or rename sensors, retention, audit log, status page) | Avoids building unused screens |

## For the legal pages and public launch

| # | What | Why |
|---|---|---|
| 10 | Lab and university legal name (English and Hebrew), contact email, postal address | Privacy policy, terms, accessibility statement |
| 11 | Accessibility coordinator's name and email (if the university does not name one) | Required by Israeli accessibility rules |
| 12 | Court city for the terms of use | Terms of use |
| 13 | Review of the privacy policy, terms and accessibility drafts, and a native Hebrew proofread | Drafts are not final until reviewed |
| 14 | Product name in English and Hebrew, logo or brand rules | App icon, store listing, page titles |

## For the tester pilot

| # | What | Why |
|---|---|---|
| 15 | About ten testers (names, phone type: Android, iPhone, foldable or flip) and a place for their feedback | Real devices and comments before the public launch |
| 16 | A person at the lab who watches the status page and uptime alerts | Someone other than the developer notices problems |

## For the phone stores (later)

| # | What | Why |
|---|---|---|
| 17 | Payment for Google Play (25 USD once) and Apple (99 USD per year, unless the university gets the waiver) | Store accounts |
| 18 | The permanent app ID (reverse of the domain) and final name | Cannot change after the first upload |
| 19 | A Mac, or approval of a cloud build service (about 0 to 30 USD per month while building) | iPhone apps are built on a Mac |

## The developer's own tasks

- Create new PurpleAir keys now and delete the old ones (older keys are in the repository history).
- Create the Hetzner account with the lab mailbox once the budget is approved, create the server with an SSH key, send the server address.
- Create the temporary DuckDNS name until the domain exists.
- Review each pull request, try the feature, then merge.
- Keep every password, key and recovery code in a password manager, never in chat.

---

# מה אנחנו צריכים מהמנחה / ראש המעבדה

רק החלטות, תשלומים ומידע ש**המנחה או ראש המעבדה** מספקים. כל מה ש**האוניברסיטה** צריכה לספק (שרת, מסד נתונים, דואר, גיבויים, תשובות אבטחה, D-U-N-S) נמצא ב-`EMAIL_TO_UNIVERSITY.md`.

**איך לקנות כל פריט, צעד אחר צעד:** `SUPERVISOR_PURCHASES.md`. **כל הדרך לייצור:** `GO_LIVE_GUIDE.md`.

## נדרש עכשיו

| # | מה | למה |
|---|---|---|
| 1 | לקנות את הדומיין על שם המעבדה (כ-10 עד 15 דולר בשנה) ולמסור לנו את השם | הוא נבנה לתוך אפליקציות הנייד ולא ניתן לשינוי. עד אז נשתמש בשם זמני חינמי |
| 2 | לאשר תקציב לפיילוט: שרת בדיקה חיצוני כ-6 עד 12 יורו בחודש, אחסון גיבויים מתחת לדולר בחודש; אופציונלי חבילת מפות 30 דולר בחודש | אפשר ליצור שרת בדיקה באותו יום |
| 3 | לאשר את שליחת המכתב מ-`EMAIL_TO_UNIVERSITY.md` (ומי שולח) | זמני ההמתנה הם שבועות |

## לתכונות החשבונות והניהול (שלב 7)

| # | מה | למה |
|---|---|---|
| 4 | כתובת דוא״ל אמיתית של ראש המעבדה (המנהל הראשון) | חשבונות נוצרים בהזמנה לכתובות אמיתיות |
| 5 | החוקרים הראשונים להזמנה (שם, דוא״ל) | הם יקבלו את ההזמנות הראשונות |
| 6 | חשבון PurpleAir על שם המעבדה עם מפתח API **חדש** לקריאה | המעבדה, לא אדם, צריכה להחזיק את מקור הנתונים |
| 7 | מדיניות ייצוא: מי רשאי להוריד נתונים, באיזה ייחוס או רישיון, כמה זמן מותר לשמור | כותרת קובץ הייצוא ותנאי השימוש |
| 8 | אילו שדות חוקרים צריכים קודם (ערוצים גולמיים, ספירת חלקיקים, אבחון) | סדר פיתוח כלי החוקרים |
| 9 | אילו אפשרויות ניהול המעבדה רוצה (מפתחות, אזורים, משתמשים, הסתרה ושינוי שם חיישנים, שמירת נתונים, יומן פעולות, דף מצב) | מונע בניית מסכים מיותרים |

## לדפים המשפטיים ולהשקה הציבורית

| # | מה | למה |
|---|---|---|
| 10 | השם המשפטי של המעבדה והאוניברסיטה (עברית ואנגלית), דוא״ל ליצירת קשר, כתובת דואר | מדיניות פרטיות, תנאי שימוש, הצהרת נגישות |
| 11 | שם ודוא״ל של רכז/ת הנגישות (אם האוניברסיטה לא ממנה) | נדרש לפי כללי הנגישות בישראל |
| 12 | עיר בית המשפט לתנאי השימוש | תנאי שימוש |
| 13 | בדיקת טיוטות מדיניות הפרטיות, תנאי השימוש והנגישות, והגהה בעברית על ידי דובר שפת אם | הטיוטות אינן סופיות עד הבדיקה |
| 14 | שם המוצר בעברית ובאנגלית, סמל או כללי מיתוג | סמל האפליקציה, דף החנות, כותרות |

## לפיילוט עם בודקים

| # | מה | למה |
|---|---|---|
| 15 | כעשרה בודקים (שמות, סוג טלפון: אנדרואיד, אייפון, מתקפל או Flip) ומקום למשוב | מכשירים והערות אמיתיות לפני ההשקה |
| 16 | אדם במעבדה שיעקוב אחרי דף המצב והתראות הזמינות | מישהו שאינו המפתח ישים לב לתקלות |

## לחנויות האפליקציות (בהמשך)

| # | מה | למה |
|---|---|---|
| 17 | תשלום ל-Google Play (25 דולר חד-פעמי) ולאפל (99 דולר בשנה, אלא אם האוניברסיטה מקבלת פטור) | חשבונות החנויות |
| 18 | מזהה האפליקציה הקבוע (היפוך של הדומיין) והשם הסופי | לא ניתן לשינוי אחרי ההעלאה הראשונה |
| 19 | מחשב Mac, או אישור לשירות בנייה בענן (כ-0 עד 30 דולר בחודש בזמן בנייה) | אפליקציות אייפון נבנות על Mac |

## משימות המפתח עצמו

- ליצור מפתחות PurpleAir חדשים ולמחוק את הישנים (מפתחות ישנים בהיסטוריית המאגר).
- לפתוח חשבון Hetzner עם תיבת המעבדה אחרי אישור התקציב, ליצור שרת עם מפתח SSH, ולשלוח את כתובתו.
- ליצור שם זמני ב-DuckDNS עד שיהיה דומיין.
- לסקור כל בקשת מיזוג, לנסות את התכונה ולמזג.
- לשמור כל סיסמה, מפתח וקוד שחזור במנהל סיסמאות, לא בצ׳אט.
