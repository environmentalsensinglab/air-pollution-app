# Email to the university: hosting and account resources

Ready to send. Fill in the parts in angle brackets, delete what does not apply, and attach `LAB_PRODUCTION_GUIDE.md` (or its section 5 and 4.2) if they want details. An English and a Hebrew version follow; send the one the recipient prefers, or both.

Before sending, the lab head should confirm: the lab name, who the email goes to (IT department, research office, legal office: items 1 to 5 usually go to IT, item 6 to legal or the research office), and that the lab head is copied.

---

## English version

**Subject:** Request for hosting and account resources for the air quality monitoring app of `<lab name>`

Dear `<name>`,

Our lab (`<lab name>`, `<department>`) runs a web and mobile application that shows real-time air quality from public community PurpleAir sensors in `<Modiin and nearby areas>`. It has history graphs, data export for researchers and administrator tools. A first version works and we are now moving it from a developer's computer into the lab's and the university's ownership, so that it keeps running without depending on one person. We would like to start a pilot with about ten testers within the next few weeks.

We ask for your help with the resources below. For any item the university cannot provide, we will arrange it ourselves (and pay for it from the lab budget); please just tell us which, and roughly how long each item takes.

**1. Server**
- A Linux virtual machine, Ubuntu Server 24.04 LTS preferred, with 2 vCPU, 4 GB RAM and 60 GB SSD.
- Permission to run Docker Engine with the Compose plugin (the whole application runs as six containers started by one command).
- A public IPv4 address, inbound ports 80 and 443 open to the internet, and SSH (port 22) for two named administrators.
- Outbound HTTPS to `api.purpleair.com`, `api.maptiler.com`, `github.com` and the usual package registries.
- Please tell us who applies operating system security updates, how incidents are handled, and whether a snapshot or backup of the machine is included.

**2. Domain**
- A permanent sub-domain of the university domain, for example `air.<lab>.<university>.ac.il`, with an A record pointing to the server (and AAAA if it has IPv6), and either DNS access or a contact who can change it quickly.
- The name will be built into the phone apps and printed on materials, so it must not change later.

**3. Email**
- (a) A shared role mailbox, for example `airquality@<university domain>`, readable by at least two people. It will be the owner and recovery address of all the service accounts (GitHub organization, PurpleAir, map provider, app stores).
- (b) A way for the application to send email: an SMTP relay or sending account (host, port, user name and password or app password, sender address). Volume is small, about 100 messages per month, for login invitations and confirmation codes.
- (c) Optionally, the role addresses `privacy@` and `accessibility@` forwarding to us, for the privacy policy and the accessibility statement.

**4. Backups**
- Off-server storage for nightly database backups (about 5 GB, kept 30 days), for example a university file share or object storage. If this is not possible we will use an external storage provider.

**5. Data location and security**
- Must the data be stored in Israel? (The data is public air quality measurements plus a small number of staff accounts.)
- Do you have security requirements for a service exposed to the internet: vulnerability scanning, firewall rules, logging, a security review form?
- Do you require a managed PostgreSQL service, or may the database run in a container on the virtual machine?

**6. Legal and registrations**
- (a) The university's exact legal name (English and Hebrew) and its D-U-N-S number, if it has one; if not, who can request it (it is free). Apple and Google require a D-U-N-S number for organization developer accounts.
- (b) The name and position of the person who has authority to sign up the university with Apple and Google, and who can be named as a reference.
- (c) Whether the university is an accredited institution eligible for Apple's developer fee waiver.
- (d) A contact for reviewing the privacy policy and terms of use (we have drafts), and the name and email of the accessibility coordinator that the Israeli accessibility regulations require.
- (e) Any brand rules, logo, or approval needed to show the university and lab names in the app and in the app stores.

**7. Accounts in the lab's name**
- We will open the GitHub organization, PurpleAir and map provider accounts with the shared mailbox. Please confirm who approves payments: about USD 30 per month for the map provider if its free plan is not allowed for this use, and about USD 10 per month for hosting if the university cannot host.

**8. Contacts and timing**
- Who is the technical contact on your side, and what is the expected lead time for each item above?
- Can we start with a pilot of about ten testers, using temporary resources, while these items are being arranged?

A short description of how the system works: one server runs six small programs (a web server with automatic HTTPS, the API, two background workers that collect sensor data every five minutes, a PostgreSQL database and a cache). The public app needs no login; researchers and administrators log in by invitation. The full list of accounts, costs and steps is in the attached lab guide.

Thank you for your help. We are happy to meet or call to go through the details.

Kind regards,
`<name>`, `<role>`
`<lab>`, `<university>`
`<email>`, `<phone>`

---

## גרסה בעברית

**נושא:** בקשה למשאבי אחסון וחשבונות עבור אפליקציית ניטור איכות האוויר של `<שם המעבדה>`

שלום `<שם>`,

המעבדה שלנו (`<שם המעבדה>`, `<המחלקה>`) מפעילה אפליקציית אינטרנט וניידים שמציגה איכות אוויר בזמן אמת מחיישנים קהילתיים ציבוריים של PurpleAir באזור `<מודיעין והסביבה>`. היא כוללת גרפים היסטוריים, ייצוא נתונים לחוקרים וכלי ניהול. גרסה ראשונה כבר פועלת, ואנחנו מעבירים אותה ממחשב של מפתח אחד לבעלות של המעבדה והאוניברסיטה, כדי שתמשיך לפעול בלי להיות תלויה באדם אחד. אנחנו רוצים להתחיל פיילוט עם כעשרה בודקים בשבועות הקרובים.

אנו מבקשים את עזרתכם במשאבים הבאים. כל פריט שהאוניברסיטה אינה יכולה לספק, נסדר בעצמנו (ונממן מתקציב המעבדה). נשמח רק לדעת איזה פריט וכמה זמן לוקח כל אחד.

**1. שרת**
- מכונה וירטואלית עם לינוקס, רצוי Ubuntu Server 24.04 LTS, עם 2 ליבות, 4 GB זיכרון ו-60 GB אחסון SSD.
- אישור להריץ Docker Engine עם תוסף Compose (כל המערכת רצה בשישה מכולות שמופעלות בפקודה אחת).
- כתובת IPv4 ציבורית, פורטים נכנסים 80 ו-443 פתוחים לאינטרנט, ו-SSH (פורט 22) לשני מנהלים בשמם.
- תקשורת יוצאת ב-HTTPS אל `api.purpleair.com`, `api.maptiler.com`, `github.com` ומאגרי החבילות הרגילים.
- נבקש לדעת מי מעדכן את מערכת ההפעלה מבחינת אבטחה, איך מטופלים תקלות, והאם כלול גיבוי או צילום מצב של המכונה.

**2. דומיין**
- תת-דומיין קבוע של דומיין האוניברסיטה, למשל `air.<מעבדה>.<אוניברסיטה>.ac.il`, עם רשומת A לשרת (ו-AAAA אם יש IPv6), וגישה ל-DNS או איש קשר שיכול לשנות במהירות.
- השם ייבנה לתוך אפליקציות הנייד ויודפס בחומרים, ולכן לא ניתן לשנותו בהמשך.

**3. דואר אלקטרוני**
- (א) תיבת דואר משותפת בעלת תפקיד, למשל `airquality@<דומיין האוניברסיטה>`, שלפחות שני אנשים קוראים. היא תהיה הבעלים וכתובת השחזור של כל חשבונות השירות (ארגון GitHub, PurpleAir, ספק המפות, חנויות האפליקציות).
- (ב) דרך לשליחת דואר מהאפליקציה: שרת SMTP או חשבון שליחה (שרת, פורט, שם משתמש וסיסמה או סיסמת אפליקציה, כתובת שולח). היקף קטן, כ-100 הודעות בחודש, להזמנות התחברות וקודי אישור.
- (ג) אופציונלי: כתובות `privacy@` ו-`accessibility@` שמועברות אלינו, למדיניות הפרטיות ולהצהרת הנגישות.

**4. גיבויים**
- אחסון מחוץ לשרת לגיבוי לילי של מסד הנתונים (כ-5 GB, נשמר 30 יום), למשל שיתוף קבצים או אחסון אובייקטים של האוניברסיטה. אם אין אפשרות כזו נשתמש בספק אחסון חיצוני.

**5. מיקום נתונים ואבטחה**
- האם חובה לשמור את הנתונים בישראל? (הנתונים הם מדידות איכות אוויר ציבוריות ומספר קטן של חשבונות צוות.)
- האם יש דרישות אבטחה לשירות החשוף לאינטרנט: סריקת פגיעויות, כללי חומת אש, רישום, טופס סקירת אבטחה?
- האם נדרש שירות PostgreSQL מנוהל, או שמותר להריץ את מסד הנתונים במכולה על המכונה הווירטואלית?

**6. משפטי ורישומים**
- (א) השם המשפטי המדויק של האוניברסיטה (בעברית ובאנגלית) ומספר D-U-N-S אם קיים. אם לא, מי יכול לבקש אותו (ללא תשלום). אפל וגוגל דורשות מספר D-U-N-S לחשבון מפתח ארגוני.
- (ב) שם ותפקיד של מי שמוסמך לרשום את האוניברסיטה אצל אפל וגוגל, ויכול לשמש כממליץ.
- (ג) האם האוניברסיטה מוסד מוכר שזכאי לפטור מדמי חבר במפתחי אפל.
- (ד) איש קשר לבדיקת מדיניות הפרטיות ותנאי השימוש (יש לנו טיוטות), ושם וכתובת דוא״ל של רכז הנגישות שדורשות תקנות הנגישות בישראל.
- (ה) כללי מיתוג, סמל, או אישור נדרש להצגת שמות האוניברסיטה והמעבדה באפליקציה ובחנויות.

**7. חשבונות על שם המעבדה**
- נפתח את ארגון GitHub וחשבונות PurpleAir וספק המפות עם התיבה המשותפת. נבקש לאשר מי מאשר תשלומים: כ-30 דולר בחודש לספק המפות אם החבילה החינמית אינה מותרת לשימוש הזה, וכ-10 דולר בחודש לאחסון אם האוניברסיטה אינה יכולה לארח.

**8. אנשי קשר ולוחות זמנים**
- מי איש הקשר הטכני אצלכם, וכמה זמן צפוי לכל פריט?
- האם נוכל להתחיל פיילוט של כעשרה בודקים עם משאבים זמניים בזמן שמסדרים את הפריטים?

תיאור קצר של המערכת: שרת אחד מריץ שש תוכנות קטנות (שרת אינטרנט עם HTTPS אוטומטי, ממשק API, שני תהליכי רקע שאוספים נתוני חיישנים כל חמש דקות, מסד נתונים PostgreSQL ומטמון). האפליקציה הציבורית אינה דורשת התחברות. חוקרים ומנהלים מתחברים בהזמנה. הרשימה המלאה של החשבונות, העלויות והצעדים נמצאת במדריך המצורף.

תודה על העזרה. נשמח להיפגש או לשוחח כדי לעבור על הפרטים.

בברכה,
`<שם>`, `<תפקיד>`
`<מעבדה>`, `<אוניברסיטה>`
`<דוא״ל>`, `<טלפון>`
