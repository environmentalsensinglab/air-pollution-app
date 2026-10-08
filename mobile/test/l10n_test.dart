import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';

Future<BuildContext> _context(WidgetTester tester, String lang) async {
  late BuildContext captured;
  await tester.pumpWidget(MaterialApp(
    locale: Locale(lang),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(builder: (c) {
      captured = c;
      return const SizedBox();
    }),
  ));
  await tester.pumpAndSettle(); // localizations load asynchronously
  return captured;
}

void main() {
  test('every string exists in both languages and none is empty', () {
    final values = AppLocalizations.debugValues;
    final en = values['en']!.keys.toSet();
    final he = values['he']!.keys.toSet();
    expect(en.difference(he), isEmpty, reason: 'missing in Hebrew');
    expect(he.difference(en), isEmpty, reason: 'missing in English');
    for (final lang in values.keys) {
      values[lang]!.forEach((key, text) {
        expect(text.trim(), isNotEmpty, reason: '$lang.$key is empty');
      });
    }
  });

  test('placeholders match between English and Hebrew', () {
    final values = AppLocalizations.debugValues;
    final re = RegExp(r'\{[a-z]+\}');
    values['en']!.forEach((key, text) {
      final a = re.allMatches(text).map((m) => m[0]).toSet();
      final b = re.allMatches(values['he']![key]!).map((m) => m[0]).toSet();
      expect(a, b, reason: key);
    });
  });

  test('parameter labels: AQI, PM2.5 and PM10 stay Latin; temp and humidity translate', () {
    final en = AppLocalizations(Locale('en'));
    final he = AppLocalizations(Locale('he'));
    for (final p in [SensorParameter.aqi, SensorParameter.pm25, SensorParameter.pm10]) {
      expect(he.parameterLabel(p), en.parameterLabel(p));
    }
    expect(en.parameterLabel(SensorParameter.temperature), 'Temp');
    expect(he.parameterLabel(SensorParameter.temperature), 'טמפ׳');
    expect(he.parameterLabel(SensorParameter.humidity), 'לחות');
  });

  test('AQI category names translate and unknown falls back', () {
    final he = AppLocalizations(Locale('he'));
    expect(he.categoryName('Good'), 'טוב');
    expect(he.categoryName('Unhealthy for Sensitive Groups'), 'לא בריא לקבוצות רגישות');
    expect(he.categoryName('Hazardous'), 'מסוכן');
    expect(he.categoryName('???'), he.catUnknown);
  });

  test('health reasons are composed from codes in each language', () {
    final en = AppLocalizations(Locale('en'));
    final he = AppLocalizations(Locale('he'));
    expect(en.healthReasonText({'code': 'channels_disagree', 'percent': 57}),
        'Channels A and B disagree (57%)');
    expect(he.healthReasonText({'code': 'channels_disagree', 'percent': 57}),
        'אי-התאמה בין ערוצים A ו-B (57%)');
    expect(he.healthReasonText({'code': 'low_confidence', 'confidence': 60}),
        'רמת ביטחון נמוכה (60%)');
    expect(he.healthReasonText({'code': 'both_flagged'}), contains('PurpleAir'));
    expect(en.healthReasonText({'code': 'text', 'text': 'Legacy'}), 'Legacy');
    expect(en.healthReasonText({'code': 'something_new'}), '');
  });

  test('updatedAgo uses minutes, hours and days', () {
    final en = AppLocalizations(Locale('en'));
    final he = AppLocalizations(Locale('he'));
    final now = DateTime.now();
    expect(en.updatedAgo(now), 'Updated just now');
    expect(en.updatedAgo(now.subtract(const Duration(minutes: 5, seconds: 5))), 'Updated 5 min ago');
    expect(en.updatedAgo(now.subtract(const Duration(hours: 3, minutes: 1))), 'Updated 3 h ago');
    expect(en.updatedAgo(now.subtract(const Duration(days: 2, minutes: 1))), 'Updated 2 d ago');
    expect(he.updatedAgo(now.subtract(const Duration(hours: 3, minutes: 1))), 'עודכן לפני 3 שע׳');
  });

  testWidgets('dates put the day first in Hebrew (7 October is 07-10)', (tester) async {
    final t = DateTime(2026, 10, 7, 14, 30);
    final en = await _context(tester, 'en');
    expect(formatDateTime(en, t), '10-07 14:30');
    expect(formatDate(en, t), '10-07');
    final he = await _context(tester, 'he');
    expect(formatDateTime(he, t), '07-10 14:30');
    expect(formatDate(he, t), '07-10');
  });

  test('ltr() isolates a run of numbers and units', () {
    final result = ltr('5.6 µg/m³');
    expect(result.runes.first, 0x2066); // left-to-right isolate
    expect(result.runes.last, 0x2069); // pop directional isolate
    expect(result.substring(1, result.length - 1), '5.6 µg/m³');
  });
}
