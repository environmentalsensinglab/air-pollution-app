import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/research/research_api.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/research_screen.dart';

http.Response _json(Object body, [int status = 200, Map<String, String> headers = const {}]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json', ...headers});

const _fields = {
  'fields': [
    {'name': 'aqi', 'group': 'pm', 'unit': '', 'averaged': true, 'default': true},
    {'name': 'pm2_5', 'group': 'pm', 'unit': 'µg/m³', 'averaged': true, 'default': true},
    {'name': 'pm2_5_a', 'group': 'pm_channels', 'unit': 'µg/m³', 'averaged': true, 'default': false},
    {'name': 'confidence', 'group': 'diagnostics', 'unit': '%', 'averaged': false, 'default': false},
  ],
  'groups': {},
  'buckets': {},
};

const _sensors = [
  {
    'sensor_index': 100, 'name': 'Alpha roof', 'latitude': 31.2, 'longitude': 34.8, 'hidden': true,
    'first_reading': '2026-03-01T10:02:00+00:00', 'last_reading': '2026-03-03T10:02:00+00:00',
  },
  {
    'sensor_index': 200, 'name': 'Beta', 'latitude': 31.3, 'longitude': 34.8, 'hidden': false,
    'first_reading': null, 'last_reading': null,
  },
];

ResearchApi _api(List<http.Request> log, {Map<String, http.Response>? override}) => ResearchApi(
      baseUrl: 'http://api.test',
      client: MockClient((request) async {
        log.add(request);
        final path = request.url.path.replaceFirst('/api/v1/research', '');
        if (override != null && override.containsKey(path)) return override[path]!;
        switch (path) {
          case '/fields':
            return _json(_fields);
          case '/sensors':
            return _json(_sensors);
          case '/readings':
            return _json({
              'columns': ['sensor_index', 'timestamp_utc', 'aqi', 'pm2_5', 'n', 'source'],
              'rows': [
                [100, '2026-03-01T10:00:00Z', 40, 9.5, 12, 'our_database'],
                [100, '2026-03-01T11:00:00Z', 52, 12.5, 12, 'our_database'],
              ],
              'truncated': true,
            });
          case '/download-link':
            return _json({'url': 'http://api.test/api/v1/research/download?ticket=x', 'expires_in': 120});
        }
        return _json({'detail': 'Not Found'}, 404);
      }),
    );

AuthProvider _researcher({bool mustChange = false, String role = 'researcher'}) => AuthProvider(
      api: AuthApi(
        baseUrl: 'http://api.test',
        client: MockClient((_) async => _json({
              'access_token': 'tok',
              'expires_in': 43200,
              'user': {
                'id': '00000000-0000-0000-0000-000000000001', 'email': 'r@example.org',
                'full_name': 'R', 'role': role, 'must_change_password': mustChange,
              },
            })),
      ),
    );

Future<void> _pump(WidgetTester tester, AuthProvider auth, ResearchApi api, String lang) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: auth,
    child: MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('en'), Locale('he')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: ResearchScreen(api: api),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('a query is whole days: the last day is included', () {
    final q = ResearchQuery(
      sensors: const [100, 987654],
      from: DateTime(2026, 2, 27),
      to: DateTime(2026, 2, 28),
      bucket: '1h',
      fields: const ['aqi', 'pm2_5'],
      timeZone: 'Asia/Jerusalem',
    );
    expect(q.toParams(), {
      'sensors': '100,987654',
      'start': '2026-02-27',
      'end': '2026-03-01',
      'bucket': '1h',
      'fields': 'aqi,pm2_5',
      'tz': 'Asia/Jerusalem',
    });
  });

  test('download links ask for the export or the script with the same choice', () async {
    final log = <http.Request>[];
    final api = _api(log);
    final q = ResearchQuery(
      sensors: const [100], from: DateTime(2026, 3, 1), to: DateTime(2026, 3, 1),
      bucket: 'raw', fields: const ['aqi'], timeZone: 'UTC',
    );
    final url = await api.downloadLink('tok', q, format: 'json');
    expect(url, contains('ticket='));
    expect(log.last.method, 'POST');
    expect(log.last.headers['Authorization'], 'Bearer tok');
    expect(log.last.url.queryParameters['kind'], 'export');
    expect(log.last.url.queryParameters['format'], 'json');

    await api.downloadLink('tok', q, script: true, extraFields: const ['voc']);
    expect(log.last.url.queryParameters['kind'], 'script');
    expect(log.last.url.queryParameters['extra_fields'], 'voc');
    expect(log.last.url.queryParameters.containsKey('format'), isFalse);
  });

  for (final lang in ['en', 'he']) {
    testWidgets('choose sensors, preview the data ($lang)', (tester) async {
      final t = AppLocalizations(Locale(lang));
      final log = <http.Request>[];
      final auth = _researcher();
      await auth.login('r@example.org', 'pw');
      await _pump(tester, auth, _api(log), lang);

      // Nothing chosen yet: the preview waits for a sensor.
      expect(find.text(t.resNeedSensor), findsOneWidget);

      await tester.tap(find.text(t.resChooseSensors));
      await tester.pumpAndSettle();
      expect(find.textContaining(t.resHiddenTag), findsOneWidget);
      expect(find.text(t.resNoReadings), findsOneWidget);
      await tester.tap(find.textContaining('Alpha roof'));
      await tester.tap(find.text(t.apply));
      await tester.pumpAndSettle();
      expect(find.text(t.resNeedSensor), findsNothing);

      await tester.tap(find.text(t.resPreview).first);
      await tester.pumpAndSettle();
      final preview = log.lastWhere((r) => r.url.path.endsWith('/readings'));
      expect(preview.url.queryParameters['sensors'], '100');
      expect(preview.url.queryParameters['fields'], 'aqi,pm2_5');
      expect(preview.url.queryParameters['bucket'], '1h');
      expect(find.text(t.resPreviewTruncated(2)), findsOneWidget);
      expect(find.text('12.5'), findsOneWidget); // in the table
      expect(find.text('100'), findsWidgets); // whole numbers without decimals
    });
  }

  testWidgets('per-reading columns need "every reading"; outside sensors need the script',
      (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final log = <http.Request>[];
    final auth = _researcher();
    await auth.login('r@example.org', 'pw');
    await _pump(tester, auth, _api(log), 'en');

    await tester.tap(find.text(t.resGroup('diagnostics')));
    await tester.pumpAndSettle();
    expect(find.text(t.resRawOnly), findsOneWidget);
    await tester.tap(find.text(t.avgRaw));
    await tester.pumpAndSettle();
    expect(find.text(t.resRawOnly), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, t.resAddIndex), '987654');
    await tester.tap(find.text(t.resAdd));
    await tester.pumpAndSettle();
    expect(find.textContaining('#987654'), findsOneWidget);
    // Our files can't hold it; the preview stays off and says why.
    expect(find.text(t.resNeedsScript), findsOneWidget);
    final previewButton = tester.widget<ButtonStyleButton>(
        find.ancestor(of: find.text(t.resPreview), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(previewButton.onPressed, isNull);
  });

  testWidgets('too many exports and a required password change are explained', (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final auth = _researcher(mustChange: true);
    await auth.login('r@example.org', 'pw');
    await _pump(tester, auth, _api([]), 'en');
    expect(find.text(t.resMustChangePassword), findsOneWidget);

    for (final lang in ['en', 'he']) {
      final tl = AppLocalizations(Locale(lang));
      expect(tl.resTooManyExports(3), contains('3'));
      expect(tl.resTooManyExports(3), isNot(tl.errGeneric));
      for (final g in ['pm', 'pm_channels', 'pm_cf1', 'climate', 'climate_channels', 'counts', 'diagnostics']) {
        expect(tl.resGroup(g), isNot(g), reason: '$lang $g');
      }
    }
  });

  testWidgets('administrators open the admin pages from Research; researchers do not see them',
      (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final researcher = _researcher();
    await researcher.login('r@example.org', 'pw');
    await _pump(tester, researcher, _api([]), 'en');
    expect(find.text(t.adminOptions), findsNothing);
    expect(find.byTooltip(t.adminOptions), findsNothing);

    final admin = _researcher(role: 'admin');
    await admin.login('r@example.org', 'pw');
    await _pump(tester, admin, _api([]), 'en');
    expect(find.text(t.adminOptions), findsOneWidget);
    expect(find.byTooltip(t.adminOptions), findsOneWidget);
  });
}
