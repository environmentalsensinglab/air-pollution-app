import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/config/organization.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/l10n/legal_texts.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/widgets/history_controls.dart';
import 'package:mobile/widgets/sensor_detail_sheet.dart';
import 'package:mobile/widgets/sensor_status.dart';

Widget _app(
  Widget child, {
  String lang = 'en',
  double textScale = 1.0,
  Brightness brightness = Brightness.light,
}) {
  return MaterialApp(
    locale: Locale(lang),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: ThemeData(
      useMaterial3: true,
      colorScheme:
          ColorScheme.fromSeed(seedColor: Colors.blue, brightness: brightness),
    ),
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: c!,
    ),
    home: Scaffold(body: child),
  );
}

Reading _reading({
  String status = 'ok',
  List<Map<String, dynamic>> reasons = const [],
}) =>
    Reading(
      id: 'r',
      sensorId: 's',
      timestamp: DateTime.now().subtract(const Duration(minutes: 3)),
      pm25: 8.6,
      pm25TenMin: 9.1,
      aqi10Min: 51,
      pm25A: 8.1,
      pm25B: 9.0,
      pm10: 12.0,
      aqiValue: 48,
      aqiCategory: 'Good',
      aqiColor: '#00E400',
      temperatureCelsius: 27.4,
      humidity: 61,
      healthStatus: status,
      healthReasons: reasons,
    );

Sensor _sensor(Reading r) => Sensor(
      id: 's',
      providerSensorId: 1,
      name: 'Modiin - Migdal Oz-2 (a deliberately long sensor name)',
      latitude: 31.8969,
      longitude: 35.0088,
      isActive: true,
      latestReading: r,
    );

String _allText(LegalDocument doc) =>
    doc.sections.expand((s) => [...s.paragraphs, ...s.bullets]).join('\n');

void main() {
  for (final b in Brightness.values) {
    testWidgets('status text has at least 4.5:1 contrast on the surface ($b)',
        (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(_app(
        Builder(builder: (c) {
          ctx = c;
          return const SizedBox();
        }),
        brightness: b,
      ));
      await tester.pumpAndSettle(); // localizations load asynchronously
      final scheme = Theme.of(ctx).colorScheme;
      for (final status in ['ok', 'degraded', 'stale', 'unreliable', 'offline']) {
        expect(contrastRatio(statusColor(ctx, status), scheme.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$status on $b');
      }
      expect(contrastRatio(scheme.onSurfaceVariant, scheme.surface),
          greaterThanOrEqualTo(4.5));
      expect(contrastRatio(scheme.error, scheme.surface),
          greaterThanOrEqualTo(4.5));
    });
  }

  test('badge text is readable on the fill for every health status', () {
    for (final status in ['ok', 'degraded', 'stale', 'unreliable', 'offline']) {
      final fill = aqiFillColor(_reading(status: status));
      expect(contrastRatio(fill, textColorOn(fill)), greaterThanOrEqualTo(4.5),
          reason: status);
    }
  });

  for (final lang in ['en', 'he']) {
    testWidgets('detail sheet fits at 200% text size ($lang)', (tester) async {
      final reading = _reading(status: 'degraded', reasons: [
        {'code': 'channels_disagree', 'percent': 57},
        {'code': 'low_confidence', 'confidence': 60},
      ]);
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(
        Builder(
          builder: (c) => TextButton(
            onPressed: () => showSensorDetailSheet(c, _sensor(reading)),
            child: const Text('open'),
          ),
        ),
        lang: lang,
        textScale: 2.0,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'overflow at 200% text');
    });

    testWidgets('range and averaging controls fit at 200% text size ($lang)',
        (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(
        HistoryControls(selection: const HistorySelection(), onChanged: (_) {}),
        lang: lang,
        textScale: 2.0,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a sensor marker is described in words for a screen reader',
      (tester) async {
    late AppLocalizations t;
    await tester.pumpWidget(_app(Builder(builder: (c) {
      t = AppLocalizations.of(c);
      return const SizedBox();
    })));
    await tester.pumpAndSettle();
    final ok =
        sensorSemanticLabel(t, _sensor(_reading()), _reading(), SensorParameter.aqi);
    expect(ok, contains('AQI 48'));
    expect(ok, contains('Good'));
    final stale = _reading(status: 'stale');
    expect(sensorSemanticLabel(t, _sensor(stale), stale, SensorParameter.aqi),
        contains('Stale'));
    final temp = sensorSemanticLabel(
        t, _sensor(_reading()), _reading(), SensorParameter.temperature);
    expect(temp, contains('27.4'));
    expect(temp, contains('°C'));
  });

  group('legal texts', () {
    const complete = OrganizationInfo(
      name: 'Example University Lab',
      contactEmail: 'air@example.ac.il',
      postalAddress: '1 Example Road',
      accessibilityCoordinator: 'A. Coordinator',
      accessibilityEmail: 'access@example.ac.il',
      legalVenue: 'Tel Aviv',
    );
    const empty = OrganizationInfo(
      name: '',
      contactEmail: '',
      postalAddress: '',
      accessibilityCoordinator: '',
      accessibilityEmail: '',
      legalVenue: '',
    );

    test('every page exists in both languages with the same structure', () {
      for (final build in [privacyPolicy, termsOfUse, accessibilityStatement]) {
        final en = build('en', complete);
        final he = build('he', complete);
        expect(en.sections.length, he.sections.length);
        for (var i = 0; i < en.sections.length; i++) {
          expect(en.sections[i].paragraphs.length,
              he.sections[i].paragraphs.length,
              reason: en.sections[i].heading);
          expect(en.sections[i].bullets.length, he.sections[i].bullets.length,
              reason: en.sections[i].heading);
        }
      }
    });

    test('with the details filled in there is no placeholder or draft notice', () {
      for (final lang in ['en', 'he']) {
        for (final build in [privacyPolicy, termsOfUse, accessibilityStatement]) {
          final doc = build(lang, complete);
          expect(doc.draftNotice, isNull);
          expect(_allText(doc), isNot(contains('[')), reason: '$lang ${doc.title}');
        }
      }
    });

    test('with details missing, visible placeholders and a draft notice appear', () {
      for (final lang in ['en', 'he']) {
        final doc = privacyPolicy(lang, empty);
        expect(doc.draftNotice, isNotNull);
        expect(_allText(doc), contains('['));
      }
    });

    test('with only the name and email, the optional details are left out cleanly', () {
      const basic = OrganizationInfo(
        name: 'Example University Lab',
        contactEmail: 'air@example.ac.il',
        postalAddress: '',
        accessibilityCoordinator: '',
        accessibilityEmail: '',
        legalVenue: '',
      );
      for (final lang in ['en', 'he']) {
        for (final build in [privacyPolicy, termsOfUse, accessibilityStatement]) {
          final doc = build(lang, basic);
          final text = _allText(doc);
          expect(doc.draftNotice, isNull);
          for (final gap in ['[', ': .', ', .', '..']) {
            expect(text, isNot(contains(gap)), reason: '$lang ${doc.title} "$gap"');
          }
          expect(text, contains('air@example.ac.il'), reason: '$lang ${doc.title}');
        }
      }
      expect(_allText(termsOfUse('en', basic)), isNot(contains('courts in')));
      expect(_allText(accessibilityStatement('en', basic)), isNot(contains('coordinator')));
    });

    test('the contact details are printed where people need them', () {
      expect(_allText(privacyPolicy('en', complete)), contains('air@example.ac.il'));
      expect(_allText(termsOfUse('he', complete)), contains('Tel Aviv'));
      expect(_allText(accessibilityStatement('en', complete)),
          contains('access@example.ac.il'));
    });

    test('the privacy policy discloses every outside party the app contacts', () {
      final text = _allText(privacyPolicy('en', complete));
      for (final party in ['MapTiler', 'PurpleAir', 'OpenStreetMap']) {
        expect(text, contains(party));
      }
      expect(text.toLowerCase(), contains('no cookies'));
    });

    test('the accessibility statement does not promise more than is true', () {
      final text = _allText(accessibilityStatement('en', complete));
      expect(text, contains('cannot be fully operated'));
      expect(text, contains('not yet been audited'));
    });
  });
}
