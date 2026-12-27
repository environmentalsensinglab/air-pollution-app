// Text of the privacy policy, terms of use and accessibility statement, in
// English and Hebrew. DRAFTS: written from what the app actually does (see the
// data inventory in each section) and meant to be reviewed by the university's
// legal office before publication. The organization's details are filled in
// from build settings (core/config/organization.dart).

import 'package:mobile/core/config/organization.dart';

class LegalSection {
  const LegalSection(this.heading, {this.paragraphs = const [], this.bullets = const []});
  final String heading;
  final List<String> paragraphs;
  final List<String> bullets;
}

class LegalDocument {
  const LegalDocument(this.title, this.updated, this.sections, {this.draftNotice});
  final String title;
  final String updated;
  final List<LegalSection> sections;

  /// Shown at the top while the organization's details are missing.
  final String? draftNotice;
}

/// "13 December 2026" / "13 בדצמבר 2026". Bump when any text below changes.
String _updated(bool he) => he ? '27 בדצמבר 2026' : '27 December 2026';

class _Org {
  _Org(this.he, OrganizationInfo o)
      : complete = o.isComplete,
        name = OrganizationInfo.orPlaceholder(
            o.name, he ? 'שם הארגון: יש להשלים' : 'organization name: to be completed'),
        email = OrganizationInfo.orPlaceholder(
            o.contactEmail, he ? 'דוא״ל ליצירת קשר: יש להשלים' : 'contact email: to be completed'),
        // The rest is optional: each sentence is left out when not set.
        address = o.postalAddress,
        a11yName = o.accessibilityCoordinator,
        a11yEmail = o.accessibilityEmail.isNotEmpty
            ? o.accessibilityEmail
            : OrganizationInfo.orPlaceholder(o.contactEmail,
                he ? 'דוא״ל נגישות: יש להשלים' : 'accessibility email: to be completed'),
        venue = o.legalVenue;

  final bool he;
  final bool complete;
  final String name, email, address, a11yName, a11yEmail, venue;

  /// ", <address>" after the contact email.
  String get addressSuffix => address.isEmpty ? '' : ', $address';

  /// [before] the postal address and a full stop, or nothing.
  String addressLine(String before) =>
      address.isEmpty ? '' : ' $before$address.';

  String get coordinator => a11yName.isEmpty
      ? ''
      : (he ? 'רכז/ת הנגישות: $a11yName. ' : 'Accessibility coordinator: $a11yName. ');

  String get courts => venue.isEmpty
      ? ''
      : (he
          ? ' סמכות השיפוט הבלעדית נתונה לבתי המשפט המוסמכים בעיר $venue.'
          : ' The competent courts in $venue have exclusive jurisdiction.');

  String? get notice => complete
      ? null
      : (he
          ? 'טיוטה: פרטי הארגון בסוגריים מרובעים טרם הושלמו, והטקסט טרם נבדק על ידי הגורם המשפטי.'
          : 'Draft: the organization details in square brackets are not filled in yet, and this text has not been reviewed by the legal office.');
}

LegalDocument privacyPolicy(String lang, OrganizationInfo info) {
  final he = lang == 'he';
  final o = _Org(he, info);
  if (he) {
    return LegalDocument('מדיניות פרטיות', _updated(true), [
      LegalSection('מי אנחנו', paragraphs: [
        'האפליקציה והאתר "ניטור איכות אוויר" מופעלים על ידי ${o.name} ("אנחנו"). הם מציגים מדידות איכות אוויר, טמפרטורה ולחות מחיישנים קהילתיים של PurpleAir באזורים שבחרנו לנטר.',
        'ליצירת קשר בכל נושא פרטיות: ${o.email}.${o.addressLine('כתובת דואר: ')}',
      ]),
      LegalSection('התמצית', bullets: [
        'אין צורך בהרשמה או בהתחברות כדי להשתמש בנתונים.',
        'אין פרסומות, אין כלי ניתוח התנהגות, אין מעקב ואין עוגיות (cookies).',
        'האפליקציה קוראת את מיקום המכשיר רק אם הקשתם על "שימוש במיקום שלי" בלשונית "בית": פעם אחת, באותו רגע, והיא שומרת אותו רק במכשיר שלכם. הוא לעולם לא נשלח אלינו.',
        'איננו מוכרים מידע ואיננו מעבירים אותו לצרכים שיווקיים.',
      ]),
      LegalSection('איזה מידע נאסף ולמה', bullets: [
        'שימוש רגיל: איננו שומרים עליכם מידע מזהה. יומן הבקשות בשרת רושם רק את סוג הבקשה, כתובת הדף ללא פרמטרים, קוד התשובה וזמן הטיפול. הוא אינו כולל כתובת IP ואינו כולל את מה שהקלדתם בחיפוש.',
        'אבטחה: כאשר בקשה נחסמת כחשודה, השרת רושם את כתובת ה-IP וסוג הדפדפן לצורך הגנה על השירות. כדי להגביל ניסיונות חוזרים של התחברות ואיפוס סיסמה, השרת סופר בקשות לפי צורה מוצפנת של כתובת ה-IP וכתובת הדוא״ל (גיבוב עם מפתח, לא הכתובת עצמה), שנמחקת אוטומטית תוך שעה לכל היותר.',
        'חיפוש מקום: הטקסט שהקלדתם נשלח לשרת שלנו ומשם לשירות MapTiler כדי להציע מקומות. איננו שומרים אותו ביומן. תוצאות החיפוש נשמרות בזיכרון זמני עד 24 שעות, ללא קשר אליכם.',
        'מפה: אריחי המפה נטענים ישירות מ-MapTiler (על בסיס נתוני OpenStreetMap). לכן MapTiler מקבלת את כתובת ה-IP שלכם ואת האזור שאתם צופים בו, בכפוף למדיניות הפרטיות שלה.',
        'המקום שלכם בלשונית "בית": המקום שבחרתם (נקודה לפי המיקום שלכם, חיפוש או המפה, מעוגלת לכ-10 מטרים כשמדובר במיקום, או חיישן אחד) נשמר רק במכשיר שלכם. כדי להציג את איכות האוויר שם, האפליקציה מבקשת מהשרת שלנו את המדידות של החיישנים הקרובים אליו, לפי המזהים שלהם, ומבצעת את החישוב בעצמה; המקום עצמו אינו נשלח. השרת שומר את המדידות הממוצעות האלה בזיכרון זמני עד 5 דקות, ללא קשר אליכם. אפשר לשנות את המקום או למחוק אותו בכל עת ("בית" ואז "שינוי").',
        'במכשיר שלכם: נשמרים העדפת השפה, המקום שלכם בלשונית "בית", והאם הסתרתם את ההצעה להוסיף את האפליקציה למסך הבית (אחסון מקומי). מי שמתחבר לחשבון צוות או חוקר באתר, ההתחברות נשמרת בלשונית הדפדפן (אחסון הפעלה) עד להתנתקות או לסגירת הלשונית; באפליקציות לטלפון היא נשמרת רק כל עוד האפליקציה פתוחה. ללא עוגיות.',
        'נתוני החיישנים: המדידות מגיעות מחיישני PurpleAir ציבוריים בחוץ שבעליהם בחרו לפרסם את מיקומם. איננו מציגים פרטים אישיים של בעלי החיישנים. מי שמעוניין שחיישן יוסר מהתצוגה מוזמן לפנות אלינו.',
      ]),
      LegalSection('חשבונות צוות וחוקרים', paragraphs: [
        'חלק קטן מהמשתמשים (צוות המעבדה וחוקרים מוזמנים) מקבלים חשבון, בהזמנה בלבד. עבורם נשמרים שם, כתובת דוא״ל, ארגון (לא חובה), תפקיד, גיבוב של הסיסמה (לא הסיסמה עצמה), מועד ההתחברות האחרונה ומועד שינוי הסיסמה האחרון, ומספר ניסיונות ההתחברות הכושלים האחרונים.',
        'כל התחברות יוצרת רשומת חיבור: מתי התחיל, מתי היה בשימוש לאחרונה ומתי יסתיים. רשומת החיבור אינה כוללת כתובת IP או פרטי מכשיר. קישורי הזמנה ואיפוס סיסמה, וקודי האישור הנשלחים למנהלים בדוא״ל לשינויים רגישים, הם חד־פעמיים ותקפים לזמן מוגבל; נשמרת רק צורה מוצפנת (גיבוב עם מפתח) של כל אחד מהם.',
        'יומן פעילות רושם אירועי חשבון (התחברויות, התחברויות כושלות, הזמנות, שינויי סיסמה), ייצוא נתונים וסקריפטים להורדה שחוקרים ביקשו (מספר החיישנים והימים, המיצוע וסוג הקובץ; לא הנתונים עצמם) ופעולות מנהל, עם המועד והחשבון הנוגע בדבר. הוא אינו כולל כתובות IP או סיסמאות.',
        'המידע משמש לבקרת גישה ולאחריותיות בלבד ונגיש לצוות המנהל של השירות.',
      ]),
      LegalSection('מי מקבל מידע', bullets: [
        'MapTiler: אריחי מפה והצעות חיפוש, כאמור למעלה.',
        'PurpleAir: אנחנו פונים אליה לקבלת נתוני חיישנים. איננו שולחים לה מידע על המשתמשים.',
        'ספק הדוא״ל שלנו: דרכו נשלחות לבעלי החשבונות הודעות הזמנה ואיפוס סיסמה, ולכן הוא מקבל את שם הנמען, כתובת הדוא״ל שלו ואת תוכן ההודעה.',
        'ספק האחסון והרשת של האוניברסיטה, ככל שהם מתפעלים את השרת עבורנו.',
        'איננו מוכרים מידע ואיננו חולקים אותו לפרסום.',
      ]),
      LegalSection('כמה זמן נשמר מידע', bullets: [
        'מדידות החיישנים: עד 365 ימים (ניתן להגדרה על ידי המנהלים).',
        'יומני השרת: מתחלפים אוטומטית ונשמרים תקופה של שבועות בודדים.',
        'מטמון החיפוש: עד 24 שעות. מטמון המדידות הממוצעות של לשונית "בית": עד 5 דקות.',
        'המקום שלכם בלשונית "בית": במכשיר שלכם בלבד, עד שתשנו או תמחקו אותו, או תנקו את נתוני האתר בדפדפן.',
        'חשבונות צוות וחוקרים: עד להסרתם.',
        'רשומות חיבור: נמחקות 30 ימים לאחר סיומן. קישורי הזמנה ואיפוס וקודי אישור: נמחקים 7 ימים לאחר השימוש בהם או פקיעתם.',
        'יומן הפעילות: עד שנה.',
      ]),
      LegalSection('הזכויות שלכם', paragraphs: [
        'לפי חוק הגנת הפרטיות, התשמ״א-1981, זכותכם לעיין במידע אישי שאנו מחזיקים עליכם, לבקש לתקנו או למחקו. מאחר שמשתמשים רגילים אינם מזוהים, זכויות אלה רלוונטיות בעיקר לחשבונות צוות. פנו אלינו בכתובת ${o.email}. ניתן גם לפנות לרשות להגנת הפרטיות.',
      ]),
      LegalSection('אבטחה', paragraphs: [
        'התקשורת מוצפנת (HTTPS), הגישה לנתונים מוגבלת לבעלי הרשאה, והגיבויים נשמרים מחוץ לשרת. אין שיטה מאובטחת לחלוטין, ולכן אנחנו מצמצמים את המידע שנאסף מלכתחילה.',
      ]),
      LegalSection('ילדים', paragraphs: [
        'השירות אינו מיועד לילדים ואינו אוסף מידע אישי ממשתמשים רגילים, כולל ילדים.',
      ]),
      LegalSection('שינויים', paragraphs: [
        'אם נשנה מדיניות זו, נעדכן את התאריך בראש הדף. שינוי מהותי יוצג גם באפליקציה.',
      ]),
    ], draftNotice: o.notice);
  }
  return LegalDocument('Privacy policy', _updated(false), [
    LegalSection('Who we are', paragraphs: [
      'The "Air Quality Monitor" app and website are run by ${o.name} ("we"). They show air quality, temperature and humidity measured by community PurpleAir sensors in the areas we monitor.',
      'For anything about privacy, contact ${o.email}.${o.addressLine('Postal address: ')}',
    ]),
    LegalSection('In short', bullets: [
      'You do not need to register or log in to use the data.',
      'There are no ads, no analytics, no tracking and no cookies.',
      'The app reads your device location only if you tap "Use my location" on the Home tab: once, at that moment, and it keeps it only on your device. It is never sent to us.',
      'We do not sell information or use it for marketing.',
    ]),
    LegalSection('What is collected, and why', bullets: [
      'Normal use: we do not keep information that identifies you. The server request log records only the kind of request, the page address without parameters, the result code and how long it took. It does not contain your IP address or anything you typed in search.',
      'Security: when a request is blocked as suspicious, the server records the IP address and browser type to protect the service. To limit repeated login and password-reset attempts, the server counts requests under a scrambled form of the IP address and email address (a keyed hash, not the address itself), which is deleted automatically within an hour.',
      'Place search: the text you type is sent to our server and from there to the MapTiler service to suggest places. We do not write it to any log. Search results are kept in a temporary cache for up to 24 hours, not linked to you.',
      'Map: map tiles are loaded directly from MapTiler (using OpenStreetMap data). MapTiler therefore receives your IP address and the area you are viewing, under its own privacy policy.',
      'Your place on the Home tab: the place you choose (a point from your location, a search or the map, rounded to about 10 metres for a location, or one sensor) is saved only on your device. To show the air there, the app asks our server for the readings of the sensors nearest to it, by their ids, and does the calculation itself; the place is not sent. The server keeps these averaged readings in a temporary cache for up to 5 minutes, not linked to you. You can change or forget the place at any time (Home, then Change).',
      'On your device: your language choice, your Home place, and whether you hid the "add to home screen" banner are stored (local storage). If you log in to a staff or researcher account on the website, the login is kept in that browser tab (session storage) until you log out or close the tab; the phone apps keep it only while they are open. No cookies.',
      'Sensor data: measurements come from public outdoor PurpleAir sensors whose owners chose to publish their location. We do not show any personal details of the sensor owners. If you want a sensor removed from this display, contact us.',
    ]),
    LegalSection('Staff and researcher accounts', paragraphs: [
      'A small number of users (lab staff and invited researchers) get an account, by invitation only. For them we keep a name, email address, organization (optional), role, a hash of the password (never the password itself), the time of the last login and of the last password change, and the number of recent failed login attempts.',
      'Each login creates a session record: when it started, when it was last used and when it ends. Sessions do not record the IP address or the device. Invitation and password-reset links, and the confirmation codes emailed to administrators for sensitive changes, are single use and expire; only a scrambled form (a keyed hash) of each is stored.',
      'An activity log records account events (logins, failed logins, invitations, password changes), data exports and download scripts requested by researchers (how many sensors and days, the averaging and the file format; not the data itself), and administrator actions, with the time and the account involved. It does not record IP addresses or passwords.',
      'This information is used only for access control and accountability, and is visible to the administrators of the service.',
    ]),
    LegalSection('Who receives information', bullets: [
      'MapTiler: map tiles and search suggestions, as described above.',
      'PurpleAir: we contact them to get sensor data. We send them no information about users.',
      'Our email provider: invitation and password-reset emails to account holders are sent through it, so it receives the recipient\'s name, email address and the message.',
      'The hosting provider and the university network, to the extent they run the server for us.',
      'We do not sell information or share it for advertising.',
    ]),
    LegalSection('How long information is kept', bullets: [
      'Sensor measurements: up to 365 days (an administrator can change this).',
      'Server logs: rotate automatically and are kept for a few weeks at most.',
      'Search cache: up to 24 hours. Cache of averaged readings for the Home tab: up to 5 minutes.',
      'Your Home place: on your device only, until you change or forget it, or clear the browser\'s site data.',
      'Staff and researcher accounts: until removed.',
      'Login sessions: deleted 30 days after they end. Invitation and reset links and confirmation codes: deleted 7 days after they are used or expire.',
      'Activity log: up to one year.',
    ]),
    LegalSection('Your rights', paragraphs: [
      'Under the Israeli Protection of Privacy Law, 5741-1981, you may ask to see personal information we hold about you, and to have it corrected or deleted. Because ordinary visitors are not identified, this mostly concerns staff accounts. Write to ${o.email}. You may also contact the Privacy Protection Authority.',
    ]),
    LegalSection('Security', paragraphs: [
      'Traffic is encrypted (HTTPS), access to data is limited to authorized people, and backups are kept off the server. No system is perfectly secure, so we collect as little as possible in the first place.',
    ]),
    LegalSection('Children', paragraphs: [
      'The service is not aimed at children and collects no personal information from ordinary visitors, including children.',
    ]),
    LegalSection('Changes', paragraphs: [
      'If we change this policy we will update the date at the top. A significant change will also be announced in the app.',
    ]),
  ], draftNotice: o.notice);
}

LegalDocument termsOfUse(String lang, OrganizationInfo info) {
  final he = lang == 'he';
  final o = _Org(he, info);
  if (he) {
    return LegalDocument('תנאי שימוש', _updated(true), [
      LegalSection('מטרת השירות', paragraphs: [
        'השירות של ${o.name} מציג מידע על איכות אוויר למטרות הסברה, מחקר ועניין כללי. הוא אינו תחנת ניטור רשמית ואינו מחליף מידע או הנחיות של המשרד להגנת הסביבה או של גורם רשמי אחר.',
      ]),
      LegalSection('אין ייעוץ רפואי או בטיחותי', paragraphs: [
        'המידע אינו ייעוץ רפואי. אין להסתמך עליו לבדו בהחלטות בריאות או בטיחות. בעלי מצבים רפואיים רגישים מוזמנים להתייעץ עם רופא ולפעול לפי הנחיות רשמיות.',
      ]),
      LegalSection('דיוק וזמינות', bullets: [
        'המדידות מגיעות מחיישנים קהילתיים זולים שעלולים להיות לא מדויקים, לא מכוילים או תקולים. חיישן שסומן כלא אמין או ישן מוצג באפור.',
        'ערכי הטמפרטורה והלחות הם אומדנים של התנאים בחוץ, המחושבים ממדידות החיישן.',
        'המפה מציגה אינטרפולציה בין חיישנים. איננו מבטיחים שהערך בנקודה מסוימת זהה למדידה בפועל.',
        'השירות ניתן "כפי שהוא", ללא אחריות מכל סוג, וייתכנו הפסקות או שינויים.',
      ]),
      LegalSection('נתונים וייחוס', paragraphs: [
        'הנתונים מבוססים על חיישני PurpleAir. המפות מבוססות על MapTiler ועל נתוני OpenStreetMap (© תורמי OpenStreetMap). שימוש חוזר בנתונים כפוף לתנאים של ספקים אלה. חוקרים המעוניינים בנתונים מוזמנים לפנות אלינו.',
      ]),
      LegalSection('שימוש הוגן', bullets: [
        'אין לפגוע בשירות, לעקוף הגבלות או לבצע איסוף אוטומטי מוגזם של נתונים.',
        'חשבון צוות או חוקר הוא אישי ואין להעבירו לאחר.',
      ]),
      LegalSection('קניין רוחני', paragraphs: [
        'התוכנה והתצוגה שייכות ל-${o.name} או לבעלי הרישיונות שלהן. רכיבי צד שלישי כפופים לרישיונותיהם (ראו דף הרישיונות).',
      ]),
      LegalSection('הגבלת אחריות', paragraphs: [
        'במידה המותרת בדין, ${o.name} אינה אחראית לנזק הנובע משימוש בשירות או מהסתמכות על המידע בו.',
      ]),
      LegalSection('שינויים', paragraphs: [
        'אנו רשאים לעדכן תנאים אלה. התאריך בראש הדף מציג את העדכון האחרון.',
      ]),
      LegalSection('דין וסמכות שיפוט', paragraphs: [
        'על תנאים אלה יחול הדין הישראלי.${o.courts}',
      ]),
      LegalSection('יצירת קשר', paragraphs: [
        '${o.email}${o.addressSuffix}.',
      ]),
    ], draftNotice: o.notice);
  }
  return LegalDocument('Terms of use', _updated(false), [
    LegalSection('Purpose of the service', paragraphs: [
      'The service run by ${o.name} shows air quality information for education, research and general interest. It is not an official monitoring station and does not replace information or guidance from the Ministry of Environmental Protection or any other official body.',
    ]),
    LegalSection('Not medical or safety advice', paragraphs: [
      'The information is not medical advice. Do not rely on it alone for health or safety decisions. People with sensitive medical conditions should consult a doctor and follow official guidance.',
    ]),
    LegalSection('Accuracy and availability', bullets: [
      'Measurements come from low-cost community sensors that can be inaccurate, uncalibrated or faulty. A sensor marked unreliable or stale is shown in gray.',
      'Temperature and humidity values are estimates of outdoor conditions, calculated from the sensor readings.',
      'The map shows an interpolation between sensors. We do not promise that the value at a given spot matches an actual measurement there.',
      'The service is provided "as is", without warranty of any kind, and may be interrupted or changed.',
    ]),
    LegalSection('Data and attribution', paragraphs: [
      'Data is based on PurpleAir sensors. Maps are based on MapTiler and OpenStreetMap data (© OpenStreetMap contributors). Reuse of the data is subject to the terms of these providers. Researchers who want data are welcome to contact us.',
    ]),
    LegalSection('Fair use', bullets: [
      'Do not harm the service, bypass its limits or collect data automatically in excessive amounts.',
      'A staff or researcher account is personal and must not be shared.',
    ]),
    LegalSection('Intellectual property', paragraphs: [
      'The software and its presentation belong to ${o.name} or its licensors. Third-party components are under their own licenses (see the Licenses page).',
    ]),
    LegalSection('Limitation of liability', paragraphs: [
      'To the extent permitted by law, ${o.name} is not liable for any damage arising from use of the service or reliance on its information.',
    ]),
    LegalSection('Changes', paragraphs: [
      'We may update these terms. The date at the top shows the latest update.',
    ]),
    LegalSection('Governing law and courts', paragraphs: [
      'These terms are governed by Israeli law.${o.courts}',
    ]),
    LegalSection('Contact', paragraphs: [
      '${o.email}${o.addressSuffix}.',
    ]),
  ], draftNotice: o.notice);
}

LegalDocument accessibilityStatement(String lang, OrganizationInfo info) {
  final he = lang == 'he';
  final o = _Org(he, info);
  if (he) {
    return LegalDocument('הצהרת נגישות', _updated(true), [
      LegalSection('המחויבות שלנו', paragraphs: [
        '${o.name} רואה חשיבות בכך שכלל הציבור, כולל אנשים עם מוגבלות, יוכלו להשתמש בשירות. אנו שואפים לעמוד בתקן הישראלי ת״י 5568 ברמת AA, המבוסס על הנחיות WCAG.',
      ]),
      LegalSection('מה עשינו', bullets: [
        'תיוג לקורא מסך לכפתורים, לסמלים, לסמני החיישנים על המפה ולמקרא הצבעים.',
        'כל הפקדים הרגילים ניתנים להפעלה במקלדת, כולל תיבת החיפוש והצעותיה (חיצים, Enter ו-Esc), בחירת טווח זמן ובחירת חיישנים.',
        'ניגודיות טקסט של לפחות 4.5:1, כולל טקסט על צבעי המפה, ועל סימון חיישנים לא תקינים.',
        'הצבע אינו האמצעי היחיד להעברת מידע: ערכים מוצגים כמספרים, ומצב חיישן מוצג בטקסט.',
        'תמיכה בעברית ובכיוון כתיבה מימין לשמאל, ובהגדלת טקסט במערכת ההפעלה.',
        'כל מידע המפה זמין גם בלשוניות "חיישנים" ו-"טבלה", שאינן תלויות במפה.',
      ]),
      LegalSection('מגבלות ידועות', bullets: [
        'המפה האינטראקטיבית אינה מתאימה להפעלה מלאה במקלדת או בקורא מסך. השתמשו בלשונית "טבלה" (מצב "נוכחי"), שמציגה את אותם נתונים. גם בחירת מקום על המפה בלשונית "בית" דורשת עכבר או מגע; אפשר לבחור מקום בחיפוש, לפי המיקום שלכם או לפי חיישן.',
        'שכבת הצבע המשוערכת על המפה היא ויזואלית בלבד. ערכי החיישנים עצמם נגישים בטקסט.',
        'אריחי המפה מגיעים מספק חיצוני ותוויות הרחובות בהם אינן נגישות לקורא מסך.',
        'הגרפים הם ויזואליים. הנתונים שמאחוריהם זמינים בלשונית "טבלה".',
      ]),
      LegalSection('בדיקות', paragraphs: [
        'השירות נבדק בבדיקה עצמית ובבדיקות אוטומטיות של ניגודיות, תיוג והגדלת טקסט. טרם בוצעה בדיקה על ידי מומחה נגישות חיצוני.',
      ]),
      LegalSection('נתקלתם בבעיה?', paragraphs: [
        'נשמח לשמוע ולתקן. ${o.coordinator}דוא״ל: ${o.a11yEmail}.${o.addressLine('כתובת: ')} אנו שואפים להשיב תוך 14 ימים. אנא ציינו את הדף, את המכשיר ואת הטכנולוגיה המסייעת שבה השתמשתם.',
      ]),
    ], draftNotice: o.notice);
  }
  return LegalDocument('Accessibility statement', _updated(false), [
    LegalSection('Our commitment', paragraphs: [
      '${o.name} wants everyone, including people with disabilities, to be able to use this service. We aim to meet Israeli Standard 5568 at level AA, which is based on the WCAG guidelines.',
    ]),
    LegalSection('What we have done', bullets: [
      'Screen reader labels on buttons, icons, the sensor markers on the map and the color legend.',
      'All regular controls can be used with a keyboard, including the search box and its suggestions (arrow keys, Enter and Esc), the time range picker and the sensor picker.',
      'Text contrast of at least 4.5:1, including text on the map colors and on markers of faulty sensors.',
      'Color is never the only way information is given: values are shown as numbers and a sensor\'s condition is written out.',
      'Support for Hebrew and right-to-left layout, and for increasing text size in the operating system.',
      'Everything shown on the map is also available in the Sensors and Table tabs, which do not depend on the map.',
    ]),
    LegalSection('Known limitations', bullets: [
      'The interactive map cannot be fully operated with a keyboard or a screen reader. Use the Table tab (Current), which shows the same data. Choosing a place on the map on the Home tab also needs a mouse or touch; a place can be chosen by search, by your location or by sensor instead.',
      'The interpolated color layer on the map is visual only. The sensor values themselves are available as text.',
      'Map tiles come from an outside provider and the street names in them are not available to screen readers.',
      'Graphs are visual. The data behind them is in the Table tab.',
    ]),
    LegalSection('How it was checked', paragraphs: [
      'The service was checked by self-assessment and by automated tests for contrast, labels and larger text. It has not yet been audited by an outside accessibility expert.',
    ]),
    LegalSection('Found a problem?', paragraphs: [
      'We want to hear about it and fix it. ${o.coordinator}Email: ${o.a11yEmail}.${o.addressLine('Address: ')} We aim to reply within 14 days. Please tell us the page, your device and the assistive technology you used.',
    ]),
  ], draftNotice: o.notice);
}
