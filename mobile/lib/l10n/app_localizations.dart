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
