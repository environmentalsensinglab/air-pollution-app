import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/activity_screen.dart';
import 'package:mobile/screens/admin/admin_common.dart';
import 'package:mobile/screens/admin/admin_home_screen.dart';
import 'package:mobile/screens/admin/areas_screen.dart';
import 'package:mobile/screens/admin/keys_screen.dart';
import 'package:mobile/screens/admin/settings_screen.dart';
import 'package:mobile/screens/admin/users_screen.dart';

http.Response _json(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

const _me = {
  'id': 'u-me', 'email': 'me@example.org', 'full_name': 'Ada Admin', 'organization': null,
  'role': 'admin', 'status': 'active', 'created_at': '2026-12-01T10:00:00+00:00',
  'last_login': '2026-12-13T08:00:00+00:00',
};

/// A fake /api/v1/admin with just enough state for the screens.
class FakeAdmin {
  final log = <http.Request>[];
  final users = <Map<String, dynamic>>[
    _me,
    {
      'id': 'u-2', 'email': 'rina@example.org', 'full_name': 'Rina Researcher', 'organization': 'BGU',
      'role': 'researcher', 'status': 'active', 'created_at': '2026-12-02T10:00:00+00:00', 'last_login': null,
    },
  ];
  int retention = 365;
  bool codePending = false;

  Map<String, dynamic> get settings => {
        'polling_interval_seconds': 300,
        'data_retention_days': retention,
        'limits': {
          'polling_interval_seconds': {'default': 300, 'min': 60, 'max': 3600},
          'data_retention_days': {'default': 365, 'min': 30, 'max': 3650},
        },
      };

  late final client = MockClient((r) async {
    log.add(r);
    final path = r.url.path.replaceFirst('/api/v1/admin', '');
    final body = r.body.isEmpty ? null : jsonDecode(r.body) as Map<String, dynamic>;
    switch ('${r.method} $path') {
      case 'GET /status':
        return _json({
          'poller': {'last_beat': '2026-12-13T09:58:00+00:00', 'running': true},
          'failures_24h': 0,
          'recent_polls': [
            {'area': 'Modiin', 'started_at': '2026-12-13T09:55:00+00:00', 'status': 'ok', 'sensors': 17,
             'inserted': 17, 'duration_ms': 800, 'error': null},
          ],
          'areas': [
            {'id': 'a1', 'name': 'Modiin', 'north': 31.93, 'south': 31.86, 'east': 35.05, 'west': 34.97,
             'active': true, 'sensors_stored': 17, 'last_poll_at': '2026-12-13T09:55:00+00:00',
             'last_success_at': null, 'last_status': 'ok', 'last_sensor_count': 17, 'consecutive_failures': 0},
          ],
          'database_bytes': 52428800,
          'readings_estimate': 12000,
          'sensors': 17,
          'redis_bytes': 1048576,
          'purpleair_key': {'source': 'environment', 'hint': '0000', 'label': null},
          'remaining_points': 750000,
        });
      case 'GET /users':
        return _json(users);
      case 'POST /users/invite':
        if (users.any((u) => u['email'] == body!['email'] && u['status'] == 'active')) {
          return _json({'detail': 'account_exists'}, 409);
        }
        final u = {
          'id': 'u-${users.length + 1}', 'email': body!['email'], 'full_name': body['full_name'],
          'organization': body['organization'], 'role': body['role'], 'status': 'invited',
          'created_at': '2026-12-13T10:00:00+00:00', 'last_login': null,
        };
        users.add(u);
        return _json(u, 201);
      case 'GET /keys':
        return _json({
          'keys': [],
          'in_use': {'source': 'environment', 'hint': '0000', 'label': null},
          'encryption_ready': true,
        });
      case 'POST /keys':
        return _json({'detail': 'key_not_read'}, 400);
      case 'GET /settings':
        return _json(settings);
      case 'POST /settings/retention':
        final days = body!['days'] as int;
        if (days < retention && body['code'] == null) {
          codePending = true;
          return _json({'code_sent': true, 'minutes': 15}, 202);
        }
        if (days < retention && body['code'] != '123456') return _json({'detail': 'code_invalid'}, 400);
        retention = days;
        return _json(settings);
      case 'POST /areas/estimate':
        return _json({
          'sensors': 3, 'sensors_stored': 1, 'fields_per_poll': 55, 'polling_interval_seconds': 300,
          'polls_per_month': 8640, 'points_per_month_estimate': 3 * 55 * 8640, 'remaining_points': 750000,
        });
    }
    return _json({'detail': 'Not Found'}, 404);
  });

  late final api = AdminApi(baseUrl: 'http://api.test', client: client);
}

Future<AuthProvider> _admin() async {
  final auth = AuthProvider(
    api: AuthApi(
      baseUrl: 'http://api.test',
      client: MockClient((_) async => _json({
            'access_token': 'tok',
            'expires_in': 43200,
            'user': {..._me, 'must_change_password': false},
          })),
    ),
  );
  await auth.login('me@example.org', 'pw');
  return auth;
}

Future<void> _pump(WidgetTester tester, AuthProvider auth, Widget home, {String lang = 'en'}) async {
  tester.view.physicalSize = const Size(900, 2000);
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
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final lang in ['en', 'he']) {
    testWidgets('admin home shows the summary and the sections ($lang)', (tester) async {
      final t = AppLocalizations(Locale(lang));
      final fake = FakeAdmin();
      await _pump(tester, await _admin(), AdminHomeScreen(api: fake.api), lang: lang);
      expect(find.text(t.admAllOk), findsOneWidget);
      expect(find.text(t.admRemainingPoints(formatCount(750000))), findsOneWidget);
      for (final s in [t.admUsers, t.admKeys, t.admAreas, t.admSensors, t.admSettings, t.admActivity]) {
        expect(find.text(s), findsOneWidget);
      }
      expect(fake.log.single.headers['Authorization'], 'Bearer tok');
    });
  }

  testWidgets('invite a researcher; your own row has no actions', (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final fake = FakeAdmin();
    await _pump(tester, await _admin(), UsersScreen(api: fake.api));

    expect(find.text('Ada Admin (${t.admYou})'), findsOneWidget);
    await tester.tap(find.text('Ada Admin (${t.admYou})'));
    await tester.pumpAndSettle();
    expect(find.text(t.admDeactivate), findsNothing);

    await tester.tap(find.text(t.admInvite));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, t.admFullName), 'Noa Newcomer');
    await tester.enterText(find.widgetWithText(TextFormField, t.emailLabel), 'noa@example.org');
    await tester.tap(find.text(t.admSendInvite));
    await tester.pumpAndSettle();

    final sent = fake.log.lastWhere((r) => r.url.path.endsWith('/users/invite'));
    expect(jsonDecode(sent.body), {'email': 'noa@example.org', 'full_name': 'Noa Newcomer', 'role': 'researcher'});
    expect(find.text(t.admInviteSent), findsOneWidget);
    expect(find.text('Noa Newcomer'), findsOneWidget);
    expect(find.text(t.admInvited), findsOneWidget);
  });

  testWidgets('a key PurpleAir rejects shows why, in the dialog', (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final fake = FakeAdmin();
    await _pump(tester, await _admin(), KeysScreen(api: fake.api));
    expect(find.textContaining(t.admKeyFromEnv), findsOneWidget);

    await tester.tap(find.text(t.admAddKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, t.admKeyLabel), 'Lab');
    await tester.enterText(find.widgetWithText(TextFormField, t.admKeyValue), 'WRITE-KEY-1234');
    await tester.tap(find.text(t.admCheckAndSave));
    await tester.pumpAndSettle();
    expect(find.text(t.admErrKeyNotRead), findsOneWidget);
  });

  testWidgets('an area: typed edges are checked, then estimated', (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final fake = FakeAdmin();
    await _pump(tester, await _admin(), AreaEditor(api: fake.api));

    // The map is the default; the coordinate fields are one tap away.
    expect(find.text(t.admAreaTapFirst), findsOneWidget);
    expect(find.widgetWithText(TextField, t.admNorth), findsNothing);
    await tester.tap(find.text(t.admTypeEdges));
    await tester.pumpAndSettle();
    expect(find.text(t.admHideEdges), findsOneWidget);

    Future<void> edges(String n, String s, String e, String w) async {
      await tester.enterText(find.widgetWithText(TextField, t.admNorth), n);
      await tester.enterText(find.widgetWithText(TextField, t.admSouth), s);
      await tester.enterText(find.widgetWithText(TextField, t.admEast), e);
      await tester.enterText(find.widgetWithText(TextField, t.admWest), w);
      await tester.pumpAndSettle();
    }

    await edges('31.0', '31.9', '35.0', '34.9');
    expect(find.text(t.admAreaBadShape), findsOneWidget);
    await edges('34.5', '31.9', '35.0', '34.9');
    expect(find.text(t.admAreaTooBig), findsOneWidget);
    await edges('31.92', '31.87', '35.04', '34.98');
    expect(find.text(t.admAreaBadShape), findsNothing);
    // 0.05 degrees of latitude is about 5.6 km; 0.06 of longitude at 31.9 N about 5.7 km.
    expect(find.text(t.admAreaSize('5.6', '5.7')), findsOneWidget);

    await tester.tap(find.text(t.admEstimate));
    await tester.pumpAndSettle();
    final sent = jsonDecode(fake.log.last.body);
    expect(sent, {'north': 31.92, 'south': 31.87, 'east': 35.04, 'west': 34.98});
    expect(find.text(t.admEstimateSensors(3, 1)), findsOneWidget);
    expect(find.text(t.admEstimatePoints(formatCount(3 * 55 * 8640))), findsOneWidget);
  });

  testWidgets('lowering retention asks for the emailed code', (tester) async {
    final t = AppLocalizations(const Locale('en'));
    final fake = FakeAdmin();
    await _pump(tester, await _admin(), SettingsScreen(api: fake.api));

    await tester.enterText(find.widgetWithText(TextField, t.admDays), '90');
    await tester.tap(find.text(t.admSave));
    await tester.pumpAndSettle();
    expect(find.text(t.admCodeBody(90, 15)), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, t.admCode), '000000');
    await tester.tap(find.text(t.admConfirm));
    await tester.pumpAndSettle();
    expect(find.text(t.admErrCodeInvalid), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, t.admCode), '123456');
    await tester.tap(find.text(t.admConfirm));
    await tester.pumpAndSettle();
    expect(fake.retention, 90);
    expect(find.text(t.admCodeTitle), findsNothing);
  });

  test('every admin error code and logged action has its own text in both languages', () {
    const codes = [
      'not_found', 'not_yourself', 'last_admin', 'account_exists', 'email_failed', 'key_rejected',
      'key_not_read', 'key_in_use', 'purpleair_unreachable', 'encryption_key_missing',
      'encryption_key_changed', 'no_purpleair_key', 'name_taken', 'out_of_range', 'code_invalid',
    ];
    const actions = [
      'login', 'login_failed', 'account_locked', 'session_revoked', 'password_changed',
      'password_reset_requested', 'password_reset', 'user_invited', 'invitation_accepted',
      'user_role_changed', 'user_deactivated', 'user_reactivated', 'purpleair_key_added',
      'purpleair_key_activated', 'purpleair_key_deactivated', 'purpleair_key_deleted', 'area_added',
      'area_changed', 'area_deleted', 'sensor_changed', 'setting_changed', 'research_export', 'research_script',
    ];
    for (final lang in ['en', 'he']) {
      final t = AppLocalizations(Locale(lang));
      final texts = {for (final c in codes) adminErrorText(t, AuthError(c))};
      expect(texts.length, codes.length, reason: lang);
      expect(texts.contains(t.errGeneric), isFalse, reason: lang);
      final names = {for (final a in actions) t.auditAction(a)};
      expect(names.length, actions.length, reason: lang);
      expect(names.intersection(actions.toSet()), isEmpty, reason: '$lang: untranslated action');
      expect(t.auditAction('something_new'), 'something_new');
    }
  });

  test('sizes and counts read left to right', () {
    expect(formatBytes(52428800), contains('50 MB'));
    expect(formatBytes(1536), contains('1.5 KB'));
    expect(formatCount(1234567), contains('1,234,567'));
  });

  test('activity details read as words, not raw keys', () {
    final t = AppLocalizations(const Locale('en'));
    String d(String action, Map<String, dynamic> details, [String? target]) => auditDetails(
        t, AuditEntry(id: 1, at: DateTime(2026), action: action, targetId: target, details: details));

    final interval = d('setting_changed', {'from': 300, 'to': 600}, 'polling_interval_seconds');
    expect(interval, startsWith(t.admInterval));
    expect(interval, allOf(contains(t.admMinutes(5)), contains(t.admMinutes(10))));
    expect(d('setting_changed', {'from': 365, 'to': 200}, 'data_retention_days'),
        allOf(startsWith(t.admRetention), contains(t.admDaysN(200))));
    expect(d('user_role_changed', {'from': 'researcher', 'to': 'admin'}),
        '${t.admRoleResearcher} ${t.admArrow} ${t.admRoleAdmin}');
    expect(d('sensor_changed', {'hidden': true, 'display_name': 'Center'}),
        '${t.admHidden}, ${t.admDisplayName}: Center');
    expect(d('sensor_changed', {'display_name': null}), t.admNameFromPurpleAir);
    expect(d('area_changed', {'bounds': true, 'active': false}), '${t.admEdgesChanged}, ${t.admPaused}');
    expect(d('purpleair_key_added', {'hint': 'abcd', 'active': true}), contains('abcd'));
    expect(d('research_export', {'sensors': 2, 'days': 1.5, 'bucket': '1h', 'fields': 4}),
        t.admDetResearch(2, 1.5, '1h', 4));
    expect(d('login', {}), '');
    final he = AppLocalizations(const Locale('he'));
    expect(auditDetails(he, AuditEntry(id: 1, at: DateTime(2026), action: 'setting_changed',
            targetId: 'data_retention_days', details: {'from': 365, 'to': 200})),
        '${he.admRetention}: ${he.admDaysN(365)} ← ${he.admDaysN(200)}');
  });
}
