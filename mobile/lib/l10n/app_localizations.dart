// Lightweight hand-written localization (English + Hebrew).
//
// We avoid Flutter's gen_l10n/build_runner step and instead keep a simple
// map-backed lookup. Flutter applies RTL automatically for the 'he' locale, so
// switching locale flips the whole UI direction. Numeric/graph content is left
// in its source form (per product decision) — only UI chrome is translated.

import 'package:flutter/material.dart';
import 'package:mobile/models/reading.dart';

class AppLocalizations {
  final Locale locale;
  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const supportedLocales = [Locale('en'), Locale('he')];

  static const Map<String, Map<String, String>> _values = {
    'en': {
      'appTitle': 'Air Quality',
      'mapTitle': 'Air Quality Map',
      'listTitle': 'Sensors',
      'tableTitle': 'Data Table',
      'graphsTitle': 'Graphs',
      'aboutTitle': 'About',
      'navMap': 'Map',
      'navList': 'Sensors',
      'navTable': 'Table',
      'navGraphs': 'Graphs',
      'navAbout': 'About',
      'refresh': 'Refresh',
      'searchHint': 'Search location (e.g., תל אביב, Modi\'in)',
      'showing': 'Showing',
      'temperature': 'Temperature',
      'humidity': 'Humidity',
      'tenMinAverage': '10-minute average',
      'chartHint': 'Line chart. The same values are listed in the Table tab.',
      'markerHint': 'Opens details',
      'legendRange': 'from {a} to {b}',
      'legalTitle': 'Legal and accessibility',
      'privacyPolicy': 'Privacy policy',
      'termsOfUse': 'Terms of use',
      'accessibilityStatement': 'Accessibility statement',
      'licensesTitle': 'Licenses and attribution',
      'backToApp': 'Back to the app',
      'lastUpdated': 'Last updated',
      'openSourceLicenses': 'Open source licenses',
      'licDataTitle': 'Air quality data',
      'licData': 'Measurements come from public outdoor community sensors of PurpleAir (purpleair.com). Temperature and humidity are estimates of outdoor conditions calculated from the sensor readings.',
      'licMapsTitle': 'Maps',
      'licMaps': 'Map tiles by MapTiler (maptiler.com). Map data: (c) OpenStreetMap contributors, available under the Open Database License (openstreetmap.org/copyright).',
      'licFontsTitle': 'Fonts',
      'licFonts': 'Rubik, copyright The Rubik Project Authors, under the SIL Open Font License 1.1.',
      'licIconsTitle': 'Icons',
      'licIcons': 'Material Icons by Google, under the Apache License 2.0.',
      'licCodeTitle': 'Software',
      'licCode': 'Built with Flutter and open source packages, each under its own license. See the list below.',
      'paramTemp': 'Temp',
      'paramHumidity': 'Humidity',
      'catGood': 'Good',
      'catModerate': 'Moderate',
      'catSensitive': 'Unhealthy for Sensitive Groups',
      'catUnhealthy': 'Unhealthy',
      'catVeryUnhealthy': 'Very Unhealthy',
      'catHazardous': 'Hazardous',
      'catUnknown': 'Unknown',
      'rsNoData': 'No data from either channel',
      'rsBothFlagged': 'Both channels flagged by PurpleAir',
      'rsRemainingNearZero': 'The remaining channel reads near zero',
      'rsRemainingNoParticles': 'The remaining channel counts no particles',
      'rsChannelAMissing': 'Channel A is not reporting',
      'rsChannelBMissing': 'Channel B is not reporting',
      'rsChannelARange': 'Channel A is out of range',
      'rsChannelBRange': 'Channel B is out of range',
      'rsChannelsDisagree': 'Channels A and B disagree ({p}%)',
      'rsLowConfidence': 'Low confidence ({c}%)',
      'rsVeryLowConfidence': 'Very low confidence ({c}%)',
      'rsReadsNearZero': 'reads near zero',
      'colorSurface': 'Color surface',
      'legendLabel': 'Color scale',
      'epaCorrected': 'PM2.5 (EPA-corrected, diagnostic)',
      'area': 'Area',
      'pickSensor': 'Pick a sensor',
      'range6h': '6 h',
      'range24h': '24 h',
      'range7d': '7 d',
      'range30d': '30 d',
      'rangeCustom': 'Custom',
      'customRangeTitle': 'Custom range',
      'rangeFrom': 'From',
      'rangeTo': 'To',
      'apply': 'Apply',
      'cancel': 'Cancel',
      'invalidRange': 'The end must be after the start',
      'averaging': 'Averaging',
      'avgAuto': 'Auto',
      'avgRaw': 'Every reading',
      'avg5m': '5 min',
      'avg10m': '10 min',
      'avg30m': '30 min',
      'avg1h': '1 hour',
      'avg1d': '1 day',
      'selectAll': 'Select all',
      'clearAll': 'Clear',
      'allBoxes': 'All areas',
      'rows': 'rows',
      'historyLoadFailed': 'Could not load history',
      'tooltipSensorsHint': 'Pick at least one sensor and one parameter',
      'statusOk': 'OK',
      'statusDegraded': 'Degraded',
      'statusStale': 'Stale',
      'statusUnreliable': 'Unreliable',
      'statusOffline': 'Offline',
      'estTemperature': 'Estimated temperature',
      'relHumidity': 'Relative humidity',
      'pressure': 'Pressure',
      'location': 'Location',
      'noSensors': 'No sensors available',
      'loading': 'Loading…',
      'sensor': 'Sensor',
      'time': 'Time',
      'status': 'Status',
      'rangeHours': 'Hours',
      'rangeDay': 'Day',
      'rangeWeek': 'Week',
      'selectParameters': 'Parameters',
      'selectSensors': 'Sensors',
      'channelA': 'Channel A',
      'channelB': 'Channel B',
      'average': 'Average',
      'language': 'Language',
      'noData': 'No data for this selection',
      'current': 'Current',
      'history': 'History',
      'aboutAppName': 'Air Quality Monitor',
      'aboutSectionAbout': 'About',
      'aboutBody':
          'This app displays real-time air quality data from PurpleAir sensors. It shows PM2.5 levels, AQI values, and other environmental metrics for monitoring air quality in your area.',
      'aboutSectionFeatures': 'Features',
      'featureSearchTitle': 'Location Search',
      'featureSearchDesc': 'Search by city or address name',
      'featureRealtimeTitle': 'Real-time Data',
      'featureRealtimeDesc': 'Live updates every 5 minutes',
      'featureColorTitle': 'AQI Color Coding',
      'featureColorDesc': 'Easy visual air quality assessment',
      'featureSensorsTitle': 'Sensor Locations',
      'featureSensorsDesc': 'Map view of nearby sensors',
      'featureHistoryTitle': 'Historical Data',
      'featureHistoryDesc': 'Track air quality trends',
      'aboutSectionDataSource': 'Data Source',
      'dataSourceTitle': 'Powered by PurpleAir',
      'dataSourceBody':
          'Real-time air quality data collected from a global network of PurpleAir sensors.',
      'aboutSectionAqiScale': 'AQI Scale',
      'aqiGoodDesc': 'Air quality is satisfactory',
      'aqiModerateDesc': 'Air quality is acceptable',
      'aqiSensitiveDesc':
          'Members of sensitive groups may experience health effects',
      'aqiUnhealthyDesc': 'Everyone may begin to experience health effects',
      'aqiVeryUnhealthyDesc': 'Health warning of emergency conditions',
      'aqiHazardousDesc':
          'Health alert: The entire population is more likely to be affected',
      'offlineBanner': "Can't reach the server. Showing the last data received.",
      'locationNotFound': 'Location not found. Try another search.',
      'serverUnreachable': "Can't reach the server. Retrying automatically…",
      'searchFailed': 'Search failed. Check your connection and try again.',
      'accountSection': 'Account',
      'staffLoginTitle': 'Staff and researcher login',
      'staffLoginHint': 'Only for lab staff and invited researchers. The map and the data are open to everyone without an account.',
      'loginTitle': 'Log in',
      'emailLabel': 'Email',
      'passwordLabel': 'Password',
      'showPassword': 'Show password',
      'hidePassword': 'Hide password',
      'forgotPassword': 'Forgot your password?',
      'logout': 'Log out',
      'roleAdmin': 'Administrator',
      'roleResearcher': 'Researcher',
      'changePassword': 'Change password',
      'currentPassword': 'Current password',
      'newPassword': 'New password',
      'repeatPassword': 'Repeat the new password',
      'passwordRules': 'At least 10 characters. A few unrelated words are easy to remember and hard to guess.',
      'passwordsDiffer': 'The two passwords are different.',
      'passwordChanged': 'Password changed. Your other devices were logged out.',
      'mustChangePassword': 'Choose a new password before you continue.',
      'save': 'Save',
      'devicesTitle': 'Logged-in devices',
      'devicesHint': 'Each login lasts 12 hours. Log out a device you don\'t recognize, then change your password.',
      'thisDevice': 'This device',
      'otherDevice': 'Another device',
      'deviceTimes': 'Logged in {start} · last used {last}',
      'resetTitle': 'Reset password',
      'resetIntro': 'Enter the email address of your account. If it has an account, we will email a link to choose a new password. The link works for 60 minutes.',
      'sendLink': 'Send link',
      'resetSent': 'If this address has an account, a link is on its way. Check your inbox and your spam folder.',
      'chooseNewPassword': 'Choose a new password',
      'setPasswordAndLogin': 'Set password and log in',
      'inviteTitle': 'Set up your account',
      'inviteGreeting': 'Hello {name}. Choose a password for {email} to finish setting up your account.',
      'linkInvalid': 'This link has expired or was already used. Ask the administrator for a new invitation, or request a new reset link.',
      'errInvalidCredentials': 'Wrong email or password.',
      'errAccountLocked': 'Too many wrong passwords, so the account is locked for 30 minutes. You can also reset the password by email.',
      'errTooShort': 'The password must have at least 10 characters.',
      'errTooLong': 'The password is too long.',
      'errSameAsEmail': 'The password can\'t be your email address.',
      'errWrongPassword': 'The current password is wrong.',
      'errSamePassword': 'The new password is the same as the current one.',
      'errRateLimited': 'Too many attempts. Try again in {minutes} minutes.',
      'errNetwork': 'Can\'t reach the server. Check your connection and try again.',
      'errInvalidEmail': 'Enter a valid email address.',
      'errSessionExpired': 'Your login has ended. Please log in again.',
      'errGeneric': 'Something went wrong. Try again.',
      'fieldRequired': 'Required',
      'navResearch': 'Research',
      'resTitle': 'Research data',
      'resIntro': 'Choose sensors, days and columns, look at a preview, then download a file or a script.',
      'resSensors': 'Sensors',
      'resChooseSensors': 'Choose sensors',
      'resSearchSensors': 'Search by name or number',
      'resSelectAll': 'Select all',
      'resHiddenTag': 'hidden from the map',
      'resNoReadings': 'No readings yet',
      'resCoverage': 'Data from {first} to {last}',
      'resAddIndex': 'PurpleAir sensor number',
      'resAdd': 'Add',
      'resAddIndexHint': 'A sensor we don\'t have? Add it by its number (from a map.purpleair.com link). Only the script can fetch it.',
      'resBadIndex': 'Enter the sensor\'s number',
      'resNotOurs': 'from PurpleAir',
      'resDates': 'Days',
      'resFirstDay': 'First day',
      'resLastDay': 'Last day',
      'resLast7': 'Last 7 days',
      'resLast30': 'Last 30 days',
      'resAllData': 'All the data we have',
      'resDayRule': 'Whole days in the chosen time zone. The last day is included.',
      'avg6h': '6 hours',
      'resTimeZone': 'Time zone',
      'resTzIsrael': 'Israel time',
      'resTzUtc': 'UTC',
      'resColumns': 'Columns',
      'resColumnsNote': 'Every file also has the sensor number, name and position, the time in UTC and in local time, how many readings were averaged, and where each row came from. The file\'s header explains every column.',
      'resRawOnly': 'Only with "Every reading"',
      'resGroupPm': 'Particulate matter',
      'resGroupPmChannels': 'Particulate matter per channel',
      'resGroupPmCf1': 'Particulate matter, CF=1',
      'resGroupClimate': 'Temperature, humidity and pressure',
      'resGroupClimateChannels': 'Temperature, humidity and pressure per channel',
      'resGroupCounts': 'Particle counts',
      'resGroupDiagnostics': 'Sensor diagnostics',
      'resAdvanced': 'Script options',
      'resExtraFields': 'Extra PurpleAir fields',
      'resExtraFieldsHint': 'PurpleAir field names we don\'t store, separated by commas. The script fetches them from PurpleAir.',
      'resExtraFieldsBad': 'Use up to 20 PurpleAir field names: lower-case letters, digits, "_" and ".".',
      'resPreview': 'Preview',
      'resDownloadCsv': 'Download CSV',
      'resDownloadJson': 'Download JSON',
      'resDownloadScript': 'Download script',
      'resFilesNote': 'CSV and JSON files hold only our data. The script fetches the rest from PurpleAir with your own PurpleAir key, which stays on your computer.',
      'resNeedsScript': 'Some sensors are not in our database. Download the script, or remove them.',
      'resWebOnly': 'Downloads work on the website. Open the app in a browser to download.',
      'resDownloadStarted': 'The download has started. A large file can take a few minutes.',
      'resNeedSensor': 'Choose at least one sensor.',
      'resNeedField': 'Choose at least one column.',
      'resBadDays': 'The last day can\'t be before the first.',
      'resPreviewRows': '{n} rows.',
      'resPreviewTruncated': 'The first {n} rows. The file has them all.',
      'resTooManyExports': 'You can download up to 20 files an hour. Try again in {minutes} minutes.',
      'resMustChangePassword': 'Choose a new password before using research data.',
      'resNotFound': 'Some sensors are no longer in our database. Reload the page and choose again.',
      'resInvalid': 'The server did not accept this choice. Check the days and columns.',
      'resRetry': 'Try again',
    },
    'he': {
      'appTitle': 'איכות אוויר',
      'mapTitle': 'מפת איכות אוויר',
      'listTitle': 'חיישנים',
      'tableTitle': 'טבלת נתונים',
      'graphsTitle': 'גרפים',
      'aboutTitle': 'אודות',
      'navMap': 'מפה',
      'navList': 'חיישנים',
      'navTable': 'טבלה',
      'navGraphs': 'גרפים',
      'navAbout': 'אודות',
      'refresh': 'רענון',
      'searchHint': 'חיפוש מיקום (לדוגמה: תל אביב, מודיעין)',
      'showing': 'מציג',
      'temperature': 'טמפרטורה',
      'humidity': 'לחות',
      'tenMinAverage': 'ממוצע 10 דקות',
      'chartHint': 'תרשים קווים. אותם ערכים מופיעים בלשונית הטבלה.',
      'markerHint': 'פותח פרטים',
      'legendRange': 'מ-{a} עד {b}',
      'legalTitle': 'משפטי ונגישות',
      'privacyPolicy': 'מדיניות פרטיות',
      'termsOfUse': 'תנאי שימוש',
      'accessibilityStatement': 'הצהרת נגישות',
      'licensesTitle': 'רישיונות וייחוס',
      'backToApp': 'חזרה לאפליקציה',
      'lastUpdated': 'עודכן לאחרונה',
      'openSourceLicenses': 'רישיונות קוד פתוח',
      'licDataTitle': 'נתוני איכות אוויר',
      'licData': 'המדידות מגיעות מחיישנים קהילתיים ציבוריים בחוץ של PurpleAir (purpleair.com). ערכי הטמפרטורה והלחות הם אומדנים של התנאים בחוץ, המחושבים ממדידות החיישן.',
      'licMapsTitle': 'מפות',
      'licMaps': 'אריחי מפה של MapTiler (maptiler.com). נתוני מפה: (c) תורמי OpenStreetMap, ברישיון Open Database License (openstreetmap.org/copyright).',
      'licFontsTitle': 'גופנים',
      'licFonts': 'Rubik, זכויות יוצרים The Rubik Project Authors, ברישיון SIL Open Font License 1.1.',
      'licIconsTitle': 'סמלים',
      'licIcons': 'Material Icons של Google, ברישיון Apache 2.0.',
      'licCodeTitle': 'תוכנה',
      'licCode': 'נבנה עם Flutter וחבילות קוד פתוח, כל אחת ברישיון שלה. ראו את הרשימה למטה.',
      'paramTemp': 'טמפ׳',
      'paramHumidity': 'לחות',
      'catGood': 'טוב',
      'catModerate': 'בינוני',
      'catSensitive': 'לא בריא לקבוצות רגישות',
      'catUnhealthy': 'לא בריא',
      'catVeryUnhealthy': 'לא בריא מאוד',
      'catHazardous': 'מסוכן',
      'catUnknown': 'לא ידוע',
      'rsNoData': 'אין נתונים משני הערוצים',
      'rsBothFlagged': 'PurpleAir סימן את שני הערוצים כפגומים',
      'rsRemainingNearZero': 'הערוץ התקין מודד כמעט אפס',
      'rsRemainingNoParticles': 'הערוץ התקין לא סופר חלקיקים',
      'rsChannelAMissing': 'ערוץ A לא מדווח',
      'rsChannelBMissing': 'ערוץ B לא מדווח',
      'rsChannelARange': 'ערוץ A מחוץ לטווח',
      'rsChannelBRange': 'ערוץ B מחוץ לטווח',
      'rsChannelsDisagree': 'אי-התאמה בין ערוצים A ו-B ({p}%)',
      'rsLowConfidence': 'רמת ביטחון נמוכה ({c}%)',
      'rsVeryLowConfidence': 'רמת ביטחון נמוכה מאוד ({c}%)',
      'rsReadsNearZero': 'מודד כמעט אפס',
      'colorSurface': 'שכבת צבע',
      'legendLabel': 'סולם צבעים',
      'epaCorrected': 'PM2.5 (מתוקן EPA, לאבחון)',
      'area': 'אזור',
      'pickSensor': 'בחרו חיישן',
      'range6h': '6 ש׳',
      'range24h': '24 ש׳',
      'range7d': '7 י׳',
      'range30d': '30 י׳',
      'rangeCustom': 'מותאם אישית',
      'customRangeTitle': 'טווח מותאם אישית',
      'rangeFrom': 'מ',
      'rangeTo': 'עד',
      'apply': 'החל',
      'cancel': 'ביטול',
      'invalidRange': 'הסיום חייב להיות אחרי ההתחלה',
      'averaging': 'ממוצע',
      'avgAuto': 'אוטומטי',
      'avgRaw': 'כל מדידה',
      'avg5m': '5 דקות',
      'avg10m': '10 דקות',
      'avg30m': '30 דקות',
      'avg1h': 'שעה',
      'avg1d': 'יום',
      'selectAll': 'בחר הכול',
      'clearAll': 'נקה',
      'allBoxes': 'כל האזורים',
      'rows': 'שורות',
      'historyLoadFailed': 'לא ניתן לטעון היסטוריה',
      'tooltipSensorsHint': 'בחרו לפחות חיישן אחד ופרמטר אחד',
      'statusOk': 'תקין',
      'statusDegraded': 'איכות מופחתת',
      'statusStale': 'נתונים ישנים',
      'statusUnreliable': 'לא אמין',
      'statusOffline': 'לא מחובר',
      'estTemperature': 'טמפרטורה (משוערת)',
      'relHumidity': 'לחות יחסית',
      'pressure': 'לחץ',
      'location': 'מיקום',
      'noSensors': 'אין חיישנים זמינים',
      'loading': 'טוען…',
      'sensor': 'חיישן',
      'time': 'זמן',
      'status': 'סטטוס',
      'rangeHours': 'שעות',
      'rangeDay': 'יום',
      'rangeWeek': 'שבוע',
      'selectParameters': 'פרמטרים',
      'selectSensors': 'חיישנים',
      'channelA': 'ערוץ A',
      'channelB': 'ערוץ B',
      'average': 'ממוצע',
      'language': 'שפה',
      'noData': 'אין נתונים לבחירה זו',
      'current': 'נוכחי',
      'history': 'היסטוריה',
      'aboutAppName': 'ניטור איכות אוויר',
      'aboutSectionAbout': 'אודות',
      'aboutBody':
          'אפליקציה זו מציגה נתוני איכות אוויר בזמן אמת מחיישני PurpleAir. היא מציגה רמות PM2.5, ערכי מדד איכות אוויר (AQI) ומדדים סביבתיים נוספים לניטור איכות האוויר באזורכם.',
      'aboutSectionFeatures': 'תכונות',
      'featureSearchTitle': 'חיפוש מיקום',
      'featureSearchDesc': 'חיפוש לפי שם עיר או כתובת',
      'featureRealtimeTitle': 'נתונים בזמן אמת',
      'featureRealtimeDesc': 'עדכונים חיים כל 5 דקות',
      'featureColorTitle': 'קידוד צבעים לפי AQI',
      'featureColorDesc': 'הערכת איכות אוויר ויזואלית ונוחה',
      'featureSensorsTitle': 'מיקומי חיישנים',
      'featureSensorsDesc': 'תצוגת מפה של חיישנים סמוכים',
      'featureHistoryTitle': 'נתונים היסטוריים',
      'featureHistoryDesc': 'מעקב אחר מגמות איכות האוויר',
      'aboutSectionDataSource': 'מקור הנתונים',
      'dataSourceTitle': 'מופעל על ידי PurpleAir',
      'dataSourceBody':
          'נתוני איכות אוויר בזמן אמת הנאספים מרשת עולמית של חיישני PurpleAir.',
      'aboutSectionAqiScale': 'סולם מדד איכות האוויר',
      'aqiGoodDesc': 'איכות האוויר משביעת רצון',
      'aqiModerateDesc': 'איכות האוויר מקובלת',
      'aqiSensitiveDesc': 'חברי קבוצות רגישות עלולים לחוות השפעות בריאותיות',
      'aqiUnhealthyDesc': 'כולם עלולים להתחיל לחוות השפעות בריאותיות',
      'aqiVeryUnhealthyDesc': 'אזהרת בריאות למצב חירום',
      'aqiHazardousDesc': 'התרעת בריאות: כלל האוכלוסייה עלול להיפגע',
      'offlineBanner': 'אין חיבור לשרת. מוצגים הנתונים האחרונים שהתקבלו.',
      'locationNotFound': 'המיקום לא נמצא. נסו חיפוש אחר.',
      'serverUnreachable': 'אין חיבור לשרת. מנסה שוב אוטומטית…',
      'searchFailed': 'החיפוש נכשל. בדקו את החיבור ונסו שוב.',
      'accountSection': 'חשבון',
      'staffLoginTitle': 'כניסה לצוות ולחוקרים',
      'staffLoginHint': 'לצוות המעבדה ולחוקרים מוזמנים בלבד. המפה והנתונים פתוחים לכולם ללא חשבון.',
      'loginTitle': 'התחברות',
      'emailLabel': 'דוא״ל',
      'passwordLabel': 'סיסמה',
      'showPassword': 'הצגת הסיסמה',
      'hidePassword': 'הסתרת הסיסמה',
      'forgotPassword': 'שכחתם את הסיסמה?',
      'logout': 'התנתקות',
      'roleAdmin': 'מנהל/ת מערכת',
      'roleResearcher': 'חוקר/ת',
      'changePassword': 'שינוי סיסמה',
      'currentPassword': 'הסיסמה הנוכחית',
      'newPassword': 'סיסמה חדשה',
      'repeatPassword': 'הקלידו שוב את הסיסמה החדשה',
      'passwordRules': 'לפחות 10 תווים. כמה מילים לא קשורות קלות לזכירה וקשות לניחוש.',
      'passwordsDiffer': 'שתי הסיסמאות שונות.',
      'passwordChanged': 'הסיסמה שונתה. המכשירים האחרים שלכם נותקו.',
      'mustChangePassword': 'יש לבחור סיסמה חדשה לפני שממשיכים.',
      'save': 'שמירה',
      'devicesTitle': 'מכשירים מחוברים',
      'devicesHint': 'כל התחברות תקפה ל-12 שעות. נתקו מכשיר שאינכם מזהים, ואז שנו את הסיסמה.',
      'thisDevice': 'המכשיר הזה',
      'otherDevice': 'מכשיר אחר',
      'deviceTimes': 'התחברות {start} · שימוש אחרון {last}',
      'resetTitle': 'איפוס סיסמה',
      'resetIntro': 'הזינו את כתובת הדוא״ל של החשבון. אם קיים חשבון, נשלח אליה קישור לבחירת סיסמה חדשה. הקישור תקף ל-60 דקות.',
      'sendLink': 'שליחת קישור',
      'resetSent': 'אם לכתובת הזאת יש חשבון, הקישור בדרך. בדקו את תיבת הדואר ואת תיקיית הספאם.',
      'chooseNewPassword': 'בחירת סיסמה חדשה',
      'setPasswordAndLogin': 'שמירת הסיסמה והתחברות',
      'inviteTitle': 'הגדרת החשבון',
      'inviteGreeting': 'שלום {name}. בחרו סיסמה עבור {email} כדי להשלים את הגדרת החשבון.',
      'linkInvalid': 'הקישור פג או שכבר נעשה בו שימוש. בקשו מהמנהל הזמנה חדשה, או בקשו קישור איפוס חדש.',
      'errInvalidCredentials': 'כתובת הדוא״ל או הסיסמה שגויים.',
      'errAccountLocked': 'יותר מדי סיסמאות שגויות, ולכן החשבון נעול ל-30 דקות. אפשר גם לאפס את הסיסמה בדוא״ל.',
      'errTooShort': 'הסיסמה צריכה לכלול לפחות 10 תווים.',
      'errTooLong': 'הסיסמה ארוכה מדי.',
      'errSameAsEmail': 'הסיסמה לא יכולה להיות כתובת הדוא״ל.',
      'errWrongPassword': 'הסיסמה הנוכחית שגויה.',
      'errSamePassword': 'הסיסמה החדשה זהה לנוכחית.',
      'errRateLimited': 'יותר מדי ניסיונות. נסו שוב בעוד {minutes} דקות.',
      'errNetwork': 'אין חיבור לשרת. בדקו את החיבור ונסו שוב.',
      'errInvalidEmail': 'הזינו כתובת דוא״ל תקינה.',
      'errSessionExpired': 'ההתחברות הסתיימה. נא להתחבר שוב.',
      'errGeneric': 'משהו השתבש. נסו שוב.',
      'fieldRequired': 'שדה חובה',
      'navResearch': 'מחקר',
      'resTitle': 'נתוני מחקר',
      'resIntro': 'בחרו חיישנים, ימים ועמודות, עיינו בתצוגה מקדימה, ואז הורידו קובץ או סקריפט.',
      'resSensors': 'חיישנים',
      'resChooseSensors': 'בחירת חיישנים',
      'resSearchSensors': 'חיפוש לפי שם או מספר',
      'resSelectAll': 'בחירת הכול',
      'resHiddenTag': 'מוסתר מהמפה',
      'resNoReadings': 'אין עדיין מדידות',
      'resCoverage': 'נתונים מ-{first} עד {last}',
      'resAddIndex': 'מספר חיישן PurpleAir',
      'resAdd': 'הוספה',
      'resAddIndexHint': 'חיישן שאין אצלנו? הוסיפו אותו לפי המספר שלו (מקישור של map.purpleair.com). רק הסקריפט יכול להוריד אותו.',
      'resBadIndex': 'הזינו את מספר החיישן',
      'resNotOurs': 'מ-PurpleAir',
      'resDates': 'ימים',
      'resFirstDay': 'היום הראשון',
      'resLastDay': 'היום האחרון',
      'resLast7': '7 הימים האחרונים',
      'resLast30': '30 הימים האחרונים',
      'resAllData': 'כל הנתונים שיש לנו',
      'resDayRule': 'ימים שלמים לפי אזור הזמן שנבחר. היום האחרון כלול.',
      'avg6h': '6 שעות',
      'resTimeZone': 'אזור זמן',
      'resTzIsrael': 'שעון ישראל',
      'resTzUtc': 'UTC',
      'resColumns': 'עמודות',
      'resColumnsNote': 'כל קובץ כולל גם את מספר החיישן, שמו ומיקומו, את השעה ב-UTC ובשעון המקומי, כמה מדידות נכללו בממוצע, ומאיפה הגיעה כל שורה. הכותרת של הקובץ מסבירה כל עמודה.',
      'resRawOnly': 'רק עם "כל מדידה"',
      'resGroupPm': 'חומר חלקיקי',
      'resGroupPmChannels': 'חומר חלקיקי לפי ערוץ',
      'resGroupPmCf1': 'חומר חלקיקי, CF=1',
      'resGroupClimate': 'טמפרטורה, לחות ולחץ',
      'resGroupClimateChannels': 'טמפרטורה, לחות ולחץ לפי ערוץ',
      'resGroupCounts': 'ספירת חלקיקים',
      'resGroupDiagnostics': 'אבחון החיישן',
      'resAdvanced': 'אפשרויות לסקריפט',
      'resExtraFields': 'שדות PurpleAir נוספים',
      'resExtraFieldsHint': 'שמות של שדות PurpleAir שאיננו שומרים, מופרדים בפסיקים. הסקריפט מוריד אותם מ-PurpleAir.',
      'resExtraFieldsBad': 'עד 20 שמות שדות של PurpleAir: אותיות לטיניות קטנות, ספרות, "_" ו-".".',
      'resPreview': 'תצוגה מקדימה',
      'resDownloadCsv': 'הורדת CSV',
      'resDownloadJson': 'הורדת JSON',
      'resDownloadScript': 'הורדת סקריפט',
      'resFilesNote': 'קובצי CSV ו-JSON כוללים רק את הנתונים שלנו. הסקריפט מוריד את השאר מ-PurpleAir עם מפתח PurpleAir משלכם, שנשאר במחשב שלכם.',
      'resNeedsScript': 'חלק מהחיישנים אינם במאגר שלנו. הורידו את הסקריפט, או הסירו אותם.',
      'resWebOnly': 'ההורדות פועלות באתר. פתחו את האפליקציה בדפדפן כדי להוריד.',
      'resDownloadStarted': 'ההורדה התחילה. קובץ גדול עשוי לקחת כמה דקות.',
      'resNeedSensor': 'בחרו לפחות חיישן אחד.',
      'resNeedField': 'בחרו לפחות עמודה אחת.',
      'resBadDays': 'היום האחרון לא יכול להיות לפני הראשון.',
      'resPreviewRows': '{n} שורות.',
      'resPreviewTruncated': '{n} השורות הראשונות. הקובץ כולל את כולן.',
      'resTooManyExports': 'אפשר להוריד עד 20 קבצים בשעה. נסו שוב בעוד {minutes} דקות.',
      'resMustChangePassword': 'בחרו סיסמה חדשה לפני השימוש בנתוני המחקר.',
      'resNotFound': 'חלק מהחיישנים כבר אינם במאגר שלנו. טענו מחדש את הדף ובחרו שוב.',
      'resInvalid': 'השרת לא קיבל את הבחירה הזו. בדקו את הימים והעמודות.',
      'resRetry': 'לנסות שוב',
    },
  };

  String _t(String key) =>
      _values[locale.languageCode]?[key] ?? _values['en']![key] ?? key;

  String get appTitle => _t('appTitle');
  String get mapTitle => _t('mapTitle');
  String get listTitle => _t('listTitle');
  String get tableTitle => _t('tableTitle');
  String get graphsTitle => _t('graphsTitle');
  String get aboutTitle => _t('aboutTitle');
  String get navMap => _t('navMap');
  String get navList => _t('navList');
  String get navTable => _t('navTable');
  String get navGraphs => _t('navGraphs');
  String get navAbout => _t('navAbout');
  String get refresh => _t('refresh');
  String get searchHint => _t('searchHint');
  String get showing => _t('showing');
  String get temperature => _t('temperature');
  String get humidity => _t('humidity');
  String get tenMinAverage => _t('tenMinAverage');
  String get chartHint => _t('chartHint');
  String get markerHint => _t('markerHint');
  String legendRange(String a, String b) =>
      _t('legendRange').replaceAll('{a}', a).replaceAll('{b}', b);
  String get legalTitle => _t('legalTitle');
  String get privacyPolicy => _t('privacyPolicy');
  String get termsOfUse => _t('termsOfUse');
  String get accessibilityStatement => _t('accessibilityStatement');
  String get licensesTitle => _t('licensesTitle');
  String get backToApp => _t('backToApp');
  String get lastUpdated => _t('lastUpdated');
  String get openSourceLicenses => _t('openSourceLicenses');
  String get licDataTitle => _t('licDataTitle');
  String get licData => _t('licData');
  String get licMapsTitle => _t('licMapsTitle');
  String get licMaps => _t('licMaps');
  String get licFontsTitle => _t('licFontsTitle');
  String get licFonts => _t('licFonts');
  String get licIconsTitle => _t('licIconsTitle');
  String get licIcons => _t('licIcons');
  String get licCodeTitle => _t('licCodeTitle');
  String get licCode => _t('licCode');
  String get paramTemp => _t('paramTemp');
  String get paramHumidity => _t('paramHumidity');
  String get catGood => _t('catGood');
  String get catModerate => _t('catModerate');
  String get catSensitive => _t('catSensitive');
  String get catUnhealthy => _t('catUnhealthy');
  String get catVeryUnhealthy => _t('catVeryUnhealthy');
  String get catHazardous => _t('catHazardous');
  String get catUnknown => _t('catUnknown');
  String get rsNoData => _t('rsNoData');
  String get rsBothFlagged => _t('rsBothFlagged');
  String get rsRemainingNearZero => _t('rsRemainingNearZero');
  String get rsRemainingNoParticles => _t('rsRemainingNoParticles');
  String get rsChannelAMissing => _t('rsChannelAMissing');
  String get rsChannelBMissing => _t('rsChannelBMissing');
  String get rsChannelARange => _t('rsChannelARange');
  String get rsChannelBRange => _t('rsChannelBRange');
  String get rsReadsNearZero => _t('rsReadsNearZero');
  String get colorSurface => _t('colorSurface');
  String get legendLabel => _t('legendLabel');
  String get epaCorrected => _t('epaCorrected');
  String get area => _t('area');
  String get pickSensor => _t('pickSensor');
  String get range6h => _t('range6h');
  String get range24h => _t('range24h');
  String get range7d => _t('range7d');
  String get range30d => _t('range30d');
  String get rangeCustom => _t('rangeCustom');
  String get customRangeTitle => _t('customRangeTitle');
  String get rangeFrom => _t('rangeFrom');
  String get rangeTo => _t('rangeTo');
  String get apply => _t('apply');
  String get cancel => _t('cancel');
  String get invalidRange => _t('invalidRange');
  String get averaging => _t('averaging');
  String get avgAuto => _t('avgAuto');
  String get avgRaw => _t('avgRaw');
  String get avg5m => _t('avg5m');
  String get avg10m => _t('avg10m');
  String get avg30m => _t('avg30m');
  String get avg1h => _t('avg1h');
  String get avg1d => _t('avg1d');
  String get selectAll => _t('selectAll');
  String get clearAll => _t('clearAll');
  String get allBoxes => _t('allBoxes');
  String get rows => _t('rows');
  String get historyLoadFailed => _t('historyLoadFailed');
  String get tooltipSensorsHint => _t('tooltipSensorsHint');
  String get statusOk => _t('statusOk');
  String get statusDegraded => _t('statusDegraded');
  String get statusStale => _t('statusStale');
  String get statusUnreliable => _t('statusUnreliable');
  String get statusOffline => _t('statusOffline');
  String get estTemperature => _t('estTemperature');
  String get relHumidity => _t('relHumidity');
  String get pressure => _t('pressure');
  String get location => _t('location');
  String get noSensors => _t('noSensors');
  String get loading => _t('loading');
  String get sensor => _t('sensor');
  String get time => _t('time');
  String get status => _t('status');
  String get rangeHours => _t('rangeHours');
  String get rangeDay => _t('rangeDay');
  String get rangeWeek => _t('rangeWeek');
  String get selectParameters => _t('selectParameters');
  String get selectSensors => _t('selectSensors');
  String get channelA => _t('channelA');
  String get channelB => _t('channelB');
  String get average => _t('average');
  String get language => _t('language');
  String get noData => _t('noData');
  String get current => _t('current');
  String get history => _t('history');
  String get aboutAppName => _t('aboutAppName');
  String get aboutSectionAbout => _t('aboutSectionAbout');
  String get aboutBody => _t('aboutBody');
  String get aboutSectionFeatures => _t('aboutSectionFeatures');
  String get featureSearchTitle => _t('featureSearchTitle');
  String get featureSearchDesc => _t('featureSearchDesc');
  String get featureRealtimeTitle => _t('featureRealtimeTitle');
  String get featureRealtimeDesc => _t('featureRealtimeDesc');
  String get featureColorTitle => _t('featureColorTitle');
  String get featureColorDesc => _t('featureColorDesc');
  String get featureSensorsTitle => _t('featureSensorsTitle');
  String get featureSensorsDesc => _t('featureSensorsDesc');
  String get featureHistoryTitle => _t('featureHistoryTitle');
  String get featureHistoryDesc => _t('featureHistoryDesc');
  String get aboutSectionDataSource => _t('aboutSectionDataSource');
  String get dataSourceTitle => _t('dataSourceTitle');
  String get dataSourceBody => _t('dataSourceBody');
  String get aboutSectionAqiScale => _t('aboutSectionAqiScale');
  String get aqiGoodDesc => _t('aqiGoodDesc');
  String get aqiModerateDesc => _t('aqiModerateDesc');
  String get aqiSensitiveDesc => _t('aqiSensitiveDesc');
  String get aqiUnhealthyDesc => _t('aqiUnhealthyDesc');
  String get aqiVeryUnhealthyDesc => _t('aqiVeryUnhealthyDesc');
  String get aqiHazardousDesc => _t('aqiHazardousDesc');
  String get offlineBanner => _t('offlineBanner');
  String get locationNotFound => _t('locationNotFound');
  String get serverUnreachable => _t('serverUnreachable');
  String get searchFailed => _t('searchFailed');
  String get accountSection => _t('accountSection');
  String get staffLoginTitle => _t('staffLoginTitle');
  String get staffLoginHint => _t('staffLoginHint');
  String get loginTitle => _t('loginTitle');
  String get emailLabel => _t('emailLabel');
  String get passwordLabel => _t('passwordLabel');
  String get showPassword => _t('showPassword');
  String get hidePassword => _t('hidePassword');
  String get forgotPassword => _t('forgotPassword');
  String get logout => _t('logout');
  String get roleAdmin => _t('roleAdmin');
  String get roleResearcher => _t('roleResearcher');
  String get changePassword => _t('changePassword');
  String get currentPassword => _t('currentPassword');
  String get newPassword => _t('newPassword');
  String get repeatPassword => _t('repeatPassword');
  String get passwordRules => _t('passwordRules');
  String get passwordsDiffer => _t('passwordsDiffer');
  String get passwordChanged => _t('passwordChanged');
  String get mustChangePassword => _t('mustChangePassword');
  String get save => _t('save');
  String get devicesTitle => _t('devicesTitle');
  String get devicesHint => _t('devicesHint');
  String get thisDevice => _t('thisDevice');
  String get otherDevice => _t('otherDevice');
  String get resetTitle => _t('resetTitle');
  String get resetIntro => _t('resetIntro');
  String get sendLink => _t('sendLink');
  String get resetSent => _t('resetSent');
  String get chooseNewPassword => _t('chooseNewPassword');
  String get setPasswordAndLogin => _t('setPasswordAndLogin');
  String get inviteTitle => _t('inviteTitle');
  String get linkInvalid => _t('linkInvalid');
  String get errInvalidCredentials => _t('errInvalidCredentials');
  String get errAccountLocked => _t('errAccountLocked');
  String get errTooShort => _t('errTooShort');
  String get errTooLong => _t('errTooLong');
  String get errSameAsEmail => _t('errSameAsEmail');
  String get errWrongPassword => _t('errWrongPassword');
  String get errSamePassword => _t('errSamePassword');
  String get errNetwork => _t('errNetwork');
  String get errInvalidEmail => _t('errInvalidEmail');
  String get errSessionExpired => _t('errSessionExpired');
  String get errGeneric => _t('errGeneric');
  String get fieldRequired => _t('fieldRequired');
  String get navResearch => _t('navResearch');
  String get resTitle => _t('resTitle');
  String get resIntro => _t('resIntro');
  String get resSensors => _t('resSensors');
  String get resChooseSensors => _t('resChooseSensors');
  String get resSearchSensors => _t('resSearchSensors');
  String get resSelectAll => _t('resSelectAll');
  String get resHiddenTag => _t('resHiddenTag');
  String get resNoReadings => _t('resNoReadings');
  String get resAddIndex => _t('resAddIndex');
  String get resAdd => _t('resAdd');
  String get resAddIndexHint => _t('resAddIndexHint');
  String get resBadIndex => _t('resBadIndex');
  String get resNotOurs => _t('resNotOurs');
  String get resDates => _t('resDates');
  String get resFirstDay => _t('resFirstDay');
  String get resLastDay => _t('resLastDay');
  String get resLast7 => _t('resLast7');
  String get resLast30 => _t('resLast30');
  String get resAllData => _t('resAllData');
  String get resDayRule => _t('resDayRule');
  String get avg6h => _t('avg6h');
  String get resTimeZone => _t('resTimeZone');
  String get resTzIsrael => _t('resTzIsrael');
  String get resTzUtc => _t('resTzUtc');
  String get resColumns => _t('resColumns');
  String get resColumnsNote => _t('resColumnsNote');
  String get resRawOnly => _t('resRawOnly');
  String get resAdvanced => _t('resAdvanced');
  String get resExtraFields => _t('resExtraFields');
  String get resExtraFieldsHint => _t('resExtraFieldsHint');
  String get resExtraFieldsBad => _t('resExtraFieldsBad');
  String get resPreview => _t('resPreview');
  String get resDownloadCsv => _t('resDownloadCsv');
  String get resDownloadJson => _t('resDownloadJson');
  String get resDownloadScript => _t('resDownloadScript');
  String get resFilesNote => _t('resFilesNote');
  String get resNeedsScript => _t('resNeedsScript');
  String get resWebOnly => _t('resWebOnly');
  String get resDownloadStarted => _t('resDownloadStarted');
  String get resNeedSensor => _t('resNeedSensor');
  String get resNeedField => _t('resNeedField');
  String get resBadDays => _t('resBadDays');
  String get resMustChangePassword => _t('resMustChangePassword');
  String get resNotFound => _t('resNotFound');
  String get resInvalid => _t('resInvalid');
  String get resRetry => _t('resRetry');
  String resCoverage(String first, String last) =>
      _t('resCoverage').replaceAll('{first}', first).replaceAll('{last}', last);
  String resPreviewRows(int n) => _t('resPreviewRows').replaceAll('{n}', '$n');
  String resPreviewTruncated(int n) => _t('resPreviewTruncated').replaceAll('{n}', '$n');
  String resTooManyExports(int minutes) =>
      _t('resTooManyExports').replaceAll('{minutes}', '$minutes');

  /// A research column group from the server's group name.
  String resGroup(String group) {
    const keys = {
      'pm': 'resGroupPm',
      'pm_channels': 'resGroupPmChannels',
      'pm_cf1': 'resGroupPmCf1',
      'climate': 'resGroupClimate',
      'climate_channels': 'resGroupClimateChannels',
      'counts': 'resGroupCounts',
      'diagnostics': 'resGroupDiagnostics',
    };
    final key = keys[group];
    return key == null ? group : _t(key);
  }
  String deviceTimes(String start, String last) =>
      _t('deviceTimes').replaceAll('{start}', start).replaceAll('{last}', last);
  String inviteGreeting(String name, String email) =>
      _t('inviteGreeting').replaceAll('{name}', name).replaceAll('{email}', email);
  String errRateLimited(int minutes) =>
      _t('errRateLimited').replaceAll('{minutes}', '$minutes');

  /// "3 sensors" in the sensor picker header.
  String sensorsSelected(int n) =>
      locale.languageCode == 'he' ? '$n נבחרו' : '$n selected';

  /// "No update for 23 min" (stale sensors).
  String noUpdateFor(int mins) {
    final text = mins >= 120
        ? (locale.languageCode == 'he' ? '${mins ~/ 60} שעות' : '${mins ~/ 60} h')
        : (locale.languageCode == 'he' ? '$mins דק׳' : '$mins min');
    return locale.languageCode == 'he' ? 'אין עדכון כבר $text' : 'No update for $text';
  }

  /// Label for a parameter: AQI, PM2.5 and PM10 are the same in both languages.
  String parameterLabel(SensorParameter p) {
    switch (p) {
      case SensorParameter.aqi:
        return 'AQI';
      case SensorParameter.pm25:
        return 'PM2.5';
      case SensorParameter.pm10:
        return 'PM10';
      case SensorParameter.temperature:
        return paramTemp;
      case SensorParameter.humidity:
        return paramHumidity;
    }
  }

  /// AQI category name from the server's English name.
  String categoryName(String english) {
    switch (english.toLowerCase()) {
      case 'good':
        return catGood;
      case 'moderate':
        return catModerate;
      case 'unhealthy for sensitive groups':
        return catSensitive;
      case 'unhealthy':
        return catUnhealthy;
      case 'very unhealthy':
        return catVeryUnhealthy;
      case 'hazardous':
        return catHazardous;
      default:
        return catUnknown;
    }
  }

  /// One health reason from the server ({code, ...params}) in this language.
  /// Unknown codes fall back to the server's English text.
  String healthReasonText(Map<String, dynamic> reason) {
    final code = reason['code'];
    String fill(String key, Map<String, Object?> params) {
      var text = _t(key);
      params.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
      return text;
    }

    switch (code) {
      case 'no_data':
        return rsNoData;
      case 'both_flagged':
        return rsBothFlagged;
      case 'remaining_near_zero':
        return rsRemainingNearZero;
      case 'remaining_no_particles':
        return rsRemainingNoParticles;
      case 'channel_a_missing':
        return rsChannelAMissing;
      case 'channel_b_missing':
        return rsChannelBMissing;
      case 'channel_a_range':
        return rsChannelARange;
      case 'channel_b_range':
        return rsChannelBRange;
      case 'channels_disagree':
        return reason['percent'] == null
            ? fill('rsChannelsDisagree', {}).replaceAll(' ({p}%)', '')
            : fill('rsChannelsDisagree', {'p': reason['percent']});
      case 'low_confidence':
        return fill('rsLowConfidence', {'c': reason['confidence']});
      case 'very_low_confidence':
        return fill('rsVeryLowConfidence', {'c': reason['confidence']});
      case 'reads_near_zero':
        return rsReadsNearZero;
      case 'text':
        return '${reason['text']}';
      default:
        return '';
    }
  }

  /// "Updated 3 min ago" for a reading/refresh time.
  String updatedAgo(DateTime time) {
    final mins = DateTime.now().difference(time).inMinutes;
    final he = locale.languageCode == 'he';
    if (mins < 1) return he ? 'עודכן כרגע' : 'Updated just now';
    if (mins < 60) return he ? 'עודכן לפני $mins דק׳' : 'Updated $mins min ago';
    final hours = mins ~/ 60;
    if (hours < 24) return he ? 'עודכן לפני $hours שע׳' : 'Updated $hours h ago';
    final days = hours ~/ 24;
    return he ? 'עודכן לפני $days ימים' : 'Updated $days d ago';
  }

  /// All strings, for tests that check both languages are complete.
  static Map<String, Map<String, String>> get debugValues => _values;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      ['en', 'he'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

