// Lightweight hand-written localization (English + Hebrew).
//
// We avoid Flutter's gen_l10n/build_runner step and instead keep a simple
// map-backed lookup. Flutter applies RTL automatically for the 'he' locale, so
// switching locale flips the whole UI direction. Numeric/graph content is left
// in its source form (per product decision) — only UI chrome is translated.

import 'package:flutter/material.dart';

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
      'featureSearchTitle': '🗺️ Location Search',
      'featureSearchDesc': 'Search by city or address name',
      'featureRealtimeTitle': '📊 Real-time Data',
      'featureRealtimeDesc': 'Live updates every 5 minutes',
      'featureColorTitle': '🎨 AQI Color Coding',
      'featureColorDesc': 'Easy visual air quality assessment',
      'featureSensorsTitle': '📍 Sensor Locations',
      'featureSensorsDesc': 'Map view of nearby sensors',
      'featureHistoryTitle': '📈 Historical Data',
      'featureHistoryDesc': 'Track air quality trends',
      'aboutSectionDataSource': 'Data Source',
      'dataSourceTitle': 'Powered by PurpleAir',
      'dataSourceBody':
          'Real-time air quality data collected from a global network of PurpleAir sensors.',
      'aboutSectionAqiScale': 'AQI Scale',
      'aqiGoodLabel': '🟢 Good',
      'aqiGoodDesc': 'Air quality is satisfactory',
      'aqiModerateLabel': '🟡 Moderate',
      'aqiModerateDesc': 'Air quality is acceptable',
      'aqiSensitiveLabel': '🟠 Unhealthy for Sensitive Groups',
      'aqiSensitiveDesc':
          'Members of sensitive groups may experience health effects',
      'aqiUnhealthyLabel': '🔴 Unhealthy',
      'aqiUnhealthyDesc': 'Everyone may begin to experience health effects',
      'aqiVeryUnhealthyLabel': '🟣 Very Unhealthy',
      'aqiVeryUnhealthyDesc': 'Health warning of emergency conditions',
      'aqiHazardousLabel': '⚫ Hazardous',
      'aqiHazardousDesc':
          'Health alert: The entire population is more likely to be affected',
      'offlineBanner': "Can't reach the server — showing the last data received",
      'locationNotFound': 'Location not found. Try another search.',
      'serverUnreachable': "Can't reach the server. Retrying automatically…",
      'searchFailed': 'Search failed. Check your connection and try again.',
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
      'featureSearchTitle': '🗺️ חיפוש מיקום',
      'featureSearchDesc': 'חיפוש לפי שם עיר או כתובת',
      'featureRealtimeTitle': '📊 נתונים בזמן אמת',
      'featureRealtimeDesc': 'עדכונים חיים כל 5 דקות',
      'featureColorTitle': '🎨 קידוד צבעים לפי AQI',
      'featureColorDesc': 'הערכת איכות אוויר ויזואלית ונוחה',
      'featureSensorsTitle': '📍 מיקומי חיישנים',
      'featureSensorsDesc': 'תצוגת מפה של חיישנים סמוכים',
      'featureHistoryTitle': '📈 נתונים היסטוריים',
      'featureHistoryDesc': 'מעקב אחר מגמות איכות האוויר',
      'aboutSectionDataSource': 'מקור הנתונים',
      'dataSourceTitle': 'מופעל על ידי PurpleAir',
      'dataSourceBody':
          'נתוני איכות אוויר בזמן אמת הנאספים מרשת עולמית של חיישני PurpleAir.',
      'aboutSectionAqiScale': 'סולם מדד איכות האוויר',
      'aqiGoodLabel': '🟢 טוב',
      'aqiGoodDesc': 'איכות האוויר משביעת רצון',
      'aqiModerateLabel': '🟡 בינוני',
      'aqiModerateDesc': 'איכות האוויר מקובלת',
      'aqiSensitiveLabel': '🟠 לא בריא לקבוצות רגישות',
      'aqiSensitiveDesc': 'חברי קבוצות רגישות עלולים לחוות השפעות בריאותיות',
      'aqiUnhealthyLabel': '🔴 לא בריא',
      'aqiUnhealthyDesc': 'כולם עלולים להתחיל לחוות השפעות בריאותיות',
      'aqiVeryUnhealthyLabel': '🟣 לא בריא מאוד',
      'aqiVeryUnhealthyDesc': 'אזהרת בריאות למצב חירום',
      'aqiHazardousLabel': '⚫ מסוכן',
      'aqiHazardousDesc': 'התרעת בריאות: כלל האוכלוסייה עלול להיפגע',
      'offlineBanner': 'אין חיבור לשרת — מוצגים הנתונים האחרונים שהתקבלו',
      'locationNotFound': 'המיקום לא נמצא. נסו חיפוש אחר.',
      'serverUnreachable': 'אין חיבור לשרת. מנסה שוב אוטומטית…',
      'searchFailed': 'החיפוש נכשל. בדקו את החיבור ונסו שוב.',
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
  String get aqiGoodLabel => _t('aqiGoodLabel');
  String get aqiGoodDesc => _t('aqiGoodDesc');
  String get aqiModerateLabel => _t('aqiModerateLabel');
  String get aqiModerateDesc => _t('aqiModerateDesc');
  String get aqiSensitiveLabel => _t('aqiSensitiveLabel');
  String get aqiSensitiveDesc => _t('aqiSensitiveDesc');
  String get aqiUnhealthyLabel => _t('aqiUnhealthyLabel');
  String get aqiUnhealthyDesc => _t('aqiUnhealthyDesc');
  String get aqiVeryUnhealthyLabel => _t('aqiVeryUnhealthyLabel');
  String get aqiVeryUnhealthyDesc => _t('aqiVeryUnhealthyDesc');
  String get aqiHazardousLabel => _t('aqiHazardousLabel');
  String get aqiHazardousDesc => _t('aqiHazardousDesc');
  String get offlineBanner => _t('offlineBanner');
  String get locationNotFound => _t('locationNotFound');
  String get serverUnreachable => _t('serverUnreachable');
  String get searchFailed => _t('searchFailed');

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

  /// "Updated 3 min ago" for a reading/refresh time.
  String updatedAgo(DateTime time) {
    final mins = DateTime.now().difference(time).inMinutes;
    if (locale.languageCode == 'he') {
      return mins < 1 ? 'עודכן כרגע' : 'עודכן לפני $mins דק׳';
    }
    return mins < 1 ? 'Updated just now' : 'Updated $mins min ago';
  }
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
