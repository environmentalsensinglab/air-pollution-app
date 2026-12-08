# Email to the university: what we need from them

Only things that the university itself must provide or answer. Things your supervisor decides or pays for (domain, budget, administrators, legal details of the lab) are in `SUPERVISOR_CHECKLIST.md`.

Fill in the `<…>` parts, delete what does not apply, copy the lab head. Send to the IT department; send section 6 to the research or legal office.

Order of importance: 1 (server) and 3 (email) first; 2, 4, 5 are quick questions; 6 can wait until the app stores.

---

## English version

**Subject:** Request for a server and email resources for the air quality monitoring app of `<lab name>`

Dear `<name>`,

Our lab (`<lab name>`, `<department>`) runs a web and mobile application that shows real-time air quality from public PurpleAir sensors in `<Modiin and nearby areas>`. A first version works on a developer's computer, and we are moving it into the lab's and the university's ownership so it does not depend on one person. We plan a pilot with about ten testers in the coming weeks. The lab will register the public web address itself.

Please tell us which of the following the university can provide, and roughly how long each takes. Anything you cannot provide, we will arrange ourselves.

**1. Server**
- A Linux virtual machine, Ubuntu Server 24.04 LTS preferred: 2 vCPU, 4 GB RAM, 60 GB SSD.
- Docker Engine with the Compose plugin allowed on it. The whole system runs in six containers started by one command.
- A public IPv4 address. Inbound access: ports 80 and 443 open to the internet (the website), and SSH (port 22) for two named administrators.
- Outbound access: the server must be able to open HTTPS connections to the internet, specifically to `api.purpleair.com` (sensor data, every 5 minutes), `api.maptiler.com` (place search) and `github.com` plus the usual package registries (installing updates). Please confirm outgoing traffic from the server is not blocked.
- Who applies operating system security updates, how are incidents handled, and is a snapshot of the machine included?

**2. Database**
- The database (PostgreSQL) is planned to run as a container on the same virtual machine. It needs about 5 GB per year of data. Is that acceptable, or does the university require a separate managed database service? If so, which one and how do we get access?

**3. Email**
- (a) A shared role mailbox, for example `airquality@<university domain>`, readable by at least two people. It will be the owner and recovery address of the lab's service accounts (GitHub organization, PurpleAir, map provider, app stores).
- (b) Optional: a way for the application to send email, meaning SMTP details (server, port, user name, password or app password, sender address). Volume is about 100 messages per month: login invitations and confirmation codes for the lab's researchers and administrators. If the university cannot provide this, we will use an external email service.

**4. Backups**
- Where can nightly database backups (about 5 GB each, kept 30 days) be stored off the server, for example a university file share or object storage? If there is none, we will use an external provider.

**5. Data location and security**
- Must the data be stored in Israel or on university infrastructure? (It is public air quality measurements plus a small number of staff accounts: email, name and a password hash.)
- Are there security requirements for a server exposed to the internet: vulnerability scans, firewall rules, logging, a security review form, a named security contact?

**6. Later, before the phone app stores (not urgent)**
- The university's exact legal name (English and Hebrew) and its D-U-N-S number if it has one; if not, who can request it (free). Apple and Google require it for organization developer accounts.
- The name and position of the person with authority to register the university with Apple and Google.
- Whether the university is an accredited institution eligible for Apple's developer fee waiver.
- A contact in the legal office to review our privacy policy and terms of use (we have drafts), and the accessibility coordinator's name and email, which Israeli accessibility regulations require us to publish.
- Brand rules or approval to show the university's name in the app and in the app stores.

**Contacts and timing**
- Who is the technical contact on your side, and what is the expected lead time for each item?
- May we start the pilot on a temporary external server while these are being arranged, and move to the university server later?

Thank you for your help. We are happy to meet or call.

Kind regards,
`<name>`, `<role>`
`<lab>`, `<university>`
`<email>`, `<phone>`

---

## גרסה בעברית

**נושא:** בקשה לשרת ולמשאבי דואר עבור אפליקציית ניטור איכות האוויר של `<שם המעבדה>`

שלום `<שם>`,

המעבדה שלנו (`<שם המעבדה>`, `<המחלקה>`) מפעילה אפליקציית אינטרנט וניידים שמציגה איכות אוויר בזמן אמת מחיישני PurpleAir ציבוריים באזור `<מודיעין והסביבה>`. גרסה ראשונה פועלת על מחשב של מפתח, ואנחנו מעבירים אותה לבעלות המעבדה והאוניברסיטה כדי שלא תהיה תלויה באדם אחד. אנו מתכננים פיילוט עם כעשרה בודקים בשבועות הקרובים. את הכתובת הציבורית של האתר תרשום המעבדה בעצמה.

נשמח לדעת מה מהפריטים הבאים האוניברסיטה יכולה לספק, וכמה זמן לוקח כל אחד. מה שלא תוכלו לספק, נסדר בעצמנו.

**1. שרת**
- מכונה וירטואלית עם לינוקס, רצוי Ubuntu Server 24.04 LTS: 2 ליבות, 4 GB זיכרון, 60 GB SSD.
- אישור להריץ עליה Docker Engine עם תוסף Compose. כל המערכת רצה בשישה מכולות שמופעלות בפקודה אחת.
- כתובת IPv4 ציבורית. גישה נכנסת: פורטים 80 ו-443 פתוחים לאינטרנט (האתר), ו-SSH (פורט 22) לשני מנהלים בשמם.
- גישה יוצאת: השרת צריך להיות מסוגל לפתוח חיבורי HTTPS החוצה לאינטרנט, בעיקר אל `api.purpleair.com` (נתוני חיישנים, כל 5 דקות), `api.maptiler.com` (חיפוש מקומות) ו-`github.com` ומאגרי החבילות הרגילים (התקנת עדכונים). נבקש לאשר שתעבורה יוצאת מהשרת אינה חסומה.
- מי מעדכן את מערכת ההפעלה מבחינת אבטחה, איך מטופלות תקלות, והאם כלול צילום מצב של המכונה?

**2. מסד נתונים**
- מסד הנתונים (PostgreSQL) מתוכנן לרוץ כמכולה על אותה מכונה וירטואלית. הוא צריך כ-5 GB בשנה. האם זה מקובל, או שהאוניברסיטה דורשת שירות מסד נתונים מנוהל נפרד? אם כן, איזה ואיך מקבלים גישה?

**3. דואר אלקטרוני**
- (א) תיבת דואר משותפת בעלת תפקיד, למשל `airquality@<דומיין האוניברסיטה>`, שלפחות שני אנשים קוראים. היא תהיה הבעלים וכתובת השחזור של חשבונות השירות של המעבדה (ארגון GitHub, PurpleAir, ספק המפות, חנויות האפליקציות).
- (ב) אופציונלי: דרך לשליחת דואר מהאפליקציה, כלומר פרטי SMTP (שרת, פורט, שם משתמש, סיסמה או סיסמת אפליקציה, כתובת שולח). היקף של כ-100 הודעות בחודש: הזמנות התחברות וקודי אישור לחוקרים ולמנהלים של המעבדה. אם האוניברסיטה לא יכולה לספק, נשתמש בשירות דואר חיצוני.

**4. גיבויים**
- היכן אפשר לשמור מחוץ לשרת גיבויים לילים של מסד הנתונים (כ-5 GB כל אחד, נשמרים 30 יום), למשל שיתוף קבצים או אחסון אובייקטים של האוניברסיטה? אם אין, נשתמש בספק חיצוני.

**5. מיקום נתונים ואבטחה**
- האם הנתונים חייבים להישמר בישראל או בתשתית של האוניברסיטה? (מדובר במדידות איכות אוויר ציבוריות ומספר קטן של חשבונות צוות: דוא״ל, שם וגיבוב סיסמה.)
- האם יש דרישות אבטחה לשרת החשוף לאינטרנט: סריקות פגיעויות, כללי חומת אש, רישום, טופס סקירת אבטחה, איש קשר לאבטחה?

**6. בהמשך, לפני חנויות האפליקציות (לא דחוף)**
- השם המשפטי המדויק של האוניברסיטה (עברית ואנגלית) ומספר D-U-N-S אם קיים. אם לא, מי יכול לבקש אותו (ללא תשלום). אפל וגוגל דורשות זאת לחשבון מפתח ארגוני.
- שם ותפקיד של מי שמוסמך לרשום את האוניברסיטה אצל אפל וגוגל.
- האם האוניברסיטה מוסד מוכר שזכאי לפטור מדמי חבר במפתחי אפל.
- איש קשר במשרד המשפטי לבדיקת מדיניות הפרטיות ותנאי השימוש (יש לנו טיוטות), ושם וכתובת דוא״ל של רכז הנגישות, שתקנות הנגישות בישראל מחייבות לפרסם.
- כללי מיתוג או אישור להצגת שם האוניברסיטה באפליקציה ובחנויות.

**אנשי קשר ולוחות זמנים**
- מי איש הקשר הטכני אצלכם, וכמה זמן צפוי לכל פריט?
- האם נוכל להתחיל את הפיילוט על שרת חיצוני זמני בזמן שמסדרים את הפריטים, ולעבור לשרת האוניברסיטה בהמשך?

תודה על העזרה. נשמח להיפגש או לשוחח.

בברכה,
`<שם>`, `<תפקיד>`
`<מעבדה>`, `<אוניברסיטה>`
`<דוא״ל>`, `<טלפון>`
