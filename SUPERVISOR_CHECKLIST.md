# What we need from the supervisor / lab head

One list, in the order the work needs it. "Blocks" says what cannot be finished without the item. Items marked **now** are free, quick and unblock everything else. Your own tasks (the developer's) are in the last section.

## Needed now (this week)

| # | What | Why | Blocks |
|---|---|---|---|
| 1 | Send the university request (`EMAIL_TO_UNIVERSITY.md`) to IT, the research office and legal, with the lab head copied | Lead times are weeks (domain, VM, D-U-N-S) | Permanent server, domain, store accounts |
| 2 | Decide who is the second administrator besides the lab head | One person must never be the only one who can manage accounts | First real administrator accounts |
| 3 | Approve the pilot budget: server about 6 to 12 EUR per month (if the university cannot host), backup storage under 1 USD per month, optional domain about 10 to 15 USD per year, optional map plan 30 USD per month | A server can be created the same day it is approved | Tester deployment |
| 4 | Decide who buys the domain (and register it in the lab's name with the shared lab mailbox), or confirm the university will provide a sub-domain | The name is built into phone apps and cannot change later | Final web address, app ID, store listings |
| 5 | Create (or have IT create) the shared lab mailbox, readable by two people | It becomes the owner and recovery address of every account | All service accounts below |

## For the account and admin features (Phase 7)

| # | What | Why |
|---|---|---|
| 6 | The lab head's real email address (first administrator) and the second administrator's | Accounts are created by invitation to real addresses |
| 7 | The list of first researchers to invite (name, email) | They get the first invitations |
| 8 | A PurpleAir account in the lab's name and a **new** API key (read access). The key used today is personal and older keys must be revoked | The lab, not a person, should own the data source and its points |
| 9 | The lab's sending-email account (SMTP host, port, user, password or app password, sender address), or confirmation to start with console emails (codes appear in the server log) until it exists | Real invitation and confirmation emails |
| 10 | Policy for exports: who may download data (all researchers, or after approval), under what attribution or license, how long exported data may be kept | Wording in the export file header and the terms of use |
| 11 | Which researcher fields are needed first (raw sensor channels, particle counts, diagnostics) | Order of the explorer features |
| 12 | Which admin options the lab actually wants (keys, areas, users, sensor hiding and renaming, retention, audit log, status page): the developer will show the screen layout before building | Avoids building unused screens |

## For the legal pages and the public launch

| # | What | Why |
|---|---|---|
| 13 | The lab and university legal name (English and Hebrew), contact email, postal address | Printed on the privacy policy, terms and accessibility statement |
| 14 | The accessibility coordinator's name and email | Required by the Israeli accessibility rules and printed on the statement |
| 15 | The court city for the terms of use (governing law is Israeli law) | Terms of use |
| 16 | The university legal office's review of the privacy policy, terms and accessibility statement drafts, and a Hebrew proofread by a native reader | The drafts are not final until reviewed |
| 17 | Brand rules or a logo, and the product name in English and Hebrew | App icon, store listing, page titles |
| 18 | Whether the data must stay in Israel, and whether the university requires a managed database | Chooses the hosting region and database setup |

## For the tester pilot

| # | What | Why |
|---|---|---|
| 19 | About ten testers (names, phone type: Android, iPhone, foldable or flip) and a place to collect feedback (a shared mailbox or a form) | Real devices and real comments before the public launch |
| 20 | A person at the lab who will watch the status page and the uptime alerts during the pilot | Someone other than the developer notices problems |

## For the phone stores (later)

| # | What | Why |
|---|---|---|
| 21 | The D-U-N-S number of the university (free, up to 30 business days) and the person with legal authority to sign up with Apple and Google | Both stores require it for organization accounts |
| 22 | Whether the university can use Apple's developer fee waiver (accredited institutions) | Saves 99 USD per year |
| 23 | Payment method for the Google Play registration (25 USD once) and, if no waiver, Apple (99 USD per year) | Store accounts |
| 24 | The permanent app ID (reverse of the domain, for example `il.ac.<university>.<lab>.airquality`) and the final name | Can never be changed after the first upload |
| 25 | A Mac, or approval of a cloud build service (about 0 to 30 USD per month while building) | iPhone apps can only be built on a Mac |

## The developer's own tasks (not for the supervisor)

- Create new PurpleAir keys now and delete the old ones (older keys were committed to the repository history).
- Create the Hetzner account with the lab mailbox once the budget is approved, create the server with an SSH key, and send the server address.
- Create the temporary DuckDNS name until the domain exists.
- Review each pull request, try the feature, then merge.
- Keep every password, key and recovery code in the shared password manager, never in chat.

---

# מה אנחנו צריכים מהמנחה / ראש המעבדה

רשימה אחת לפי סדר הצורך. "חוסם" אומר מה אי אפשר לסיים בלעדיו. פריטים של **עכשיו** הם חינמיים, מהירים, ומשחררים את כל השאר.

## נדרש עכשיו (השבוע)

| # | מה | למה | חוסם |
|---|---|---|---|
| 1 | לשלוח לאוניברסיטה את הבקשה (`EMAIL_TO_UNIVERSITY.md`) למחלקת המחשוב, למשרד המחקר ולגורם המשפטי, עם ראש המעבדה בעותק | זמני ההמתנה הם שבועות (דומיין, מכונה, D-U-N-S) | שרת קבוע, דומיין, חשבונות חנויות |
| 2 | להחליט מי המנהל השני לצד ראש המעבדה | אסור שאדם אחד יהיה היחיד שמנהל חשבונות | חשבונות מנהלים אמיתיים |
| 3 | לאשר תקציב לפיילוט: שרת כ-6 עד 12 יורו בחודש (אם האוניברסיטה לא יכולה לארח), אחסון גיבויים מתחת לדולר בחודש, דומיין אופציונלי כ-10 עד 15 דולר בשנה, חבילת מפות אופציונלית 30 דולר בחודש | אפשר ליצור שרת ביום האישור | פריסה לבודקים |
| 4 | להחליט מי קונה את הדומיין (ורושם על שם המעבדה עם התיבה המשותפת), או לאשר שהאוניברסיטה תספק תת-דומיין | השם נבנה לתוך אפליקציות הנייד ולא ניתן לשינוי | כתובת אינטרנט סופית, מזהה האפליקציה, דפי החנויות |
| 5 | ליצור (או לבקש מהמחשוב) תיבת דואר משותפת של המעבדה שקוראים שני אנשים | היא הופכת לבעלים ולכתובת השחזור של כל החשבונות | כל חשבונות השירות |

## לתכונות החשבונות והניהול (שלב 7)

| # | מה | למה |
|---|---|---|
| 6 | כתובת הדוא״ל האמיתית של ראש המעבדה (מנהל ראשון) ושל המנהל השני | חשבונות נוצרים בהזמנה לכתובות אמיתיות |
| 7 | רשימת החוקרים הראשונים להזמנה (שם, דוא״ל) | הם יקבלו את ההזמנות הראשונות |
| 8 | חשבון PurpleAir על שם המעבדה ומפתח API **חדש** (קריאה בלבד). המפתח הנוכחי אישי, ומפתחות ישנים צריכים להתבטל | המעבדה, לא אדם, צריכה להחזיק את מקור הנתונים ואת הנקודות שלו |
| 9 | חשבון שליחת הדואר של המעבדה (שרת SMTP, פורט, משתמש, סיסמה או סיסמת אפליקציה, כתובת שולח), או אישור להתחיל עם הודעות בלוג השרת עד שיהיה | הודעות הזמנה ואישור אמיתיות |
| 10 | מדיניות ייצוא: מי רשאי להוריד נתונים (כל החוקרים או באישור), באיזה ייחוס או רישיון, כמה זמן מותר לשמור נתונים שיוצאו | נוסח כותרת הקובץ ותנאי השימוש |
| 11 | אילו שדות חוקרים צריכים קודם (ערוצי חיישן גולמיים, ספירת חלקיקים, אבחון) | סדר פיתוח כלי החוקרים |
| 12 | אילו אפשרויות ניהול המעבדה באמת רוצה (מפתחות, אזורים, משתמשים, הסתרה ושינוי שם של חיישנים, שמירת נתונים, יומן פעולות, דף מצב): המפתח יציג את מבנה המסכים לפני הבנייה | מונע בניית מסכים שאין בהם צורך |

## לדפים המשפטיים ולהשקה הציבורית

| # | מה | למה |
|---|---|---|
| 13 | השם המשפטי של המעבדה והאוניברסיטה (עברית ואנגלית), דוא״ל ליצירת קשר, כתובת דואר | מודפס במדיניות הפרטיות, בתנאי השימוש ובהצהרת הנגישות |
| 14 | שם ודוא״ל של רכז/ת הנגישות | נדרש לפי כללי הנגישות בישראל ומופיע בהצהרה |
| 15 | עיר בית המשפט לתנאי השימוש (הדין החל הוא הישראלי) | תנאי שימוש |
| 16 | בדיקת הגורם המשפטי באוניברסיטה את טיוטות מדיניות הפרטיות, תנאי השימוש והצהרת הנגישות, והגהה בעברית על ידי דובר שפת אם | הטיוטות אינן סופיות עד הבדיקה |
| 17 | כללי מיתוג או סמל, ושם המוצר בעברית ובאנגלית | סמל האפליקציה, דף החנות, כותרות |
| 18 | האם הנתונים חייבים להישאר בישראל, והאם האוניברסיטה דורשת מסד נתונים מנוהל | בוחר את אזור האחסון ואת מבנה מסד הנתונים |

## לפיילוט עם בודקים

| # | מה | למה |
|---|---|---|
| 19 | כעשרה בודקים (שמות, סוג טלפון: אנדרואיד, אייפון, מתקפל או Flip) ומקום לאיסוף משוב (תיבה משותפת או טופס) | מכשירים והערות אמיתיות לפני ההשקה |
| 20 | אדם במעבדה שיעקוב אחרי דף המצב והתראות הזמינות בזמן הפיילוט | מישהו שאינו המפתח ישים לב לתקלות |

## לחנויות האפליקציות (בהמשך)

| # | מה | למה |
|---|---|---|
| 21 | מספר D-U-N-S של האוניברסיטה (ללא תשלום, עד 30 ימי עסקים) ומי שמוסמך לרשום אותה אצל אפל וגוגל | שתי החנויות דורשות זאת לחשבון ארגוני |
| 22 | האם האוניברסיטה יכולה לנצל פטור מדמי חבר של אפל (מוסדות מוכרים) | חוסך 99 דולר בשנה |
| 23 | אמצעי תשלום לרישום ב-Google Play (25 דולר חד-פעמי) ואם אין פטור, גם לאפל (99 דולר בשנה) | חשבונות החנויות |
| 24 | מזהה האפליקציה הקבוע (היפוך של הדומיין, למשל `il.ac.<אוניברסיטה>.<מעבדה>.airquality`) והשם הסופי | לא ניתן לשינוי אחרי ההעלאה הראשונה |
| 25 | מחשב Mac, או אישור לשירות בנייה בענן (כ-0 עד 30 דולר בחודש בזמן בנייה) | אפליקציות אייפון נבנות רק על Mac |

## משימות המפתח עצמו (לא עבור המנחה)

- ליצור מפתחות PurpleAir חדשים ולמחוק את הישנים (מפתחות ישנים נשמרו בהיסטוריית המאגר).
- לפתוח חשבון Hetzner עם תיבת המעבדה אחרי אישור התקציב, ליצור שרת עם מפתח SSH, ולשלוח את כתובת השרת.
- ליצור שם זמני ב-DuckDNS עד שיהיה דומיין.
- לסקור כל בקשת מיזוג, לנסות את התכונה ולמזג.
- לשמור כל סיסמה, מפתח וקוד שחזור במנהל הסיסמאות המשותף, לא בצ׳אט.
