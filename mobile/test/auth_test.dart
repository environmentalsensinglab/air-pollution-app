import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/main.dart' show pageFor;
import 'package:mobile/screens/account/link_password_screen.dart';
import 'package:mobile/screens/account/login_screen.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/widgets/account_form.dart';

const _user = {
  'id': '00000000-0000-0000-0000-000000000001',
  'email': 'ada@example.org',
  'full_name': 'Ada Lovelace',
  'organization': 'BGU',
  'role': 'researcher',
  'must_change_password': false,
};

http.Response _json(Object body, [int status = 200, Map<String, String> headers = const {}]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json', ...headers});

/// A fake server: [routes] maps "METHOD /path" to a response.
AuthApi _api(Map<String, http.Response Function(http.Request)> routes, {List<http.Request>? log}) {
  return AuthApi(
    baseUrl: 'http://api.test',
    client: MockClient((request) async {
      log?.add(request);
      final key = '${request.method} ${request.url.path.replaceFirst('/api/v1/auth', '')}';
      final handler = routes[key];
      if (handler == null) return _json({'detail': 'Not Found'}, 404);
      return handler(request);
    }),
  );
}

final _loginOk = {
  'POST /login': (http.Request _) =>
      _json({'access_token': 'tok', 'token_type': 'bearer', 'expires_in': 43200, 'user': _user}),
};

void main() {
  group('AuthApi', () {
    test('login returns the token and the account', () async {
      final log = <http.Request>[];
      final result = await _api(_loginOk, log: log).login(' ada@example.org ', 'pw');
      expect(result.token, 'tok');
      expect(result.account.fullName, 'Ada Lovelace');
      expect(result.account.isAdmin, isFalse);
      expect(jsonDecode(log.single.body), {'email': 'ada@example.org', 'password': 'pw'});
    });

    test('server codes, rate limits and network failures become AuthError codes', () async {
      final api = _api({
        'POST /login': (_) => _json({'detail': 'invalid_credentials'}, 401),
        'POST /password-reset/request': (_) =>
            _json({'detail': 'Too many attempts.'}, 429, {'retry-after': '125'}),
        'GET /invitation': (_) => _json({'detail': 'link_invalid'}, 410),
      });
      await expectLater(api.login('a@b.co', 'x'),
          throwsA(isA<AuthError>().having((e) => e.code, 'code', 'invalid_credentials')));
      await expectLater(api.requestPasswordReset('a@b.co'),
          throwsA(isA<AuthError>()
              .having((e) => e.code, 'code', 'rate_limited')
              .having((e) => e.retryAfter, 'retryAfter', 125)));
      await expectLater(api.invitation('abcdefghijkl'),
          throwsA(isA<AuthError>().having((e) => e.code, 'code', 'link_invalid')));

      final offline = AuthApi(
          baseUrl: 'http://api.test',
          client: MockClient((_) async => throw http.ClientException('offline')));
      await expectLater(offline.login('a@b.co', 'x'),
          throwsA(isA<AuthError>().having((e) => e.code, 'code', 'network')));
    });

    test('logged-in calls send the token as a bearer header', () async {
      final log = <http.Request>[];
      await _api({'GET /me': (_) => _json(_user)}, log: log).me('tok');
      expect(log.single.headers['Authorization'], 'Bearer tok');
    });
  });

  group('AuthProvider', () {
    test('login, then a refused token logs out', () async {
      final auth = AuthProvider(api: _api({
        ..._loginOk,
        'GET /sessions': (_) => _json({'detail': 'Not logged in'}, 401),
      }));
      await auth.login('ada@example.org', 'pw');
      expect(auth.isLoggedIn, isTrue);
      await expectLater(auth.sessions(), throwsA(isA<AuthError>()));
      expect(auth.isLoggedIn, isFalse);
    });

    test('logout forgets the login even if the server cannot be reached', () async {
      final auth = AuthProvider(api: _api({
        ..._loginOk,
        'POST /logout': (_) => throw http.ClientException('offline'),
      }));
      await auth.login('ada@example.org', 'pw');
      await auth.logout();
      expect(auth.isLoggedIn, isFalse);
      expect(auth.account, isNull);
    });

    test('a required password change is cleared once done', () async {
      final auth = AuthProvider(api: _api({
        'POST /login': (_) => _json({
              'access_token': 'tok', 'expires_in': 1,
              'user': {..._user, 'must_change_password': true},
            }),
        'POST /password': (_) => _json({'message': 'password_changed'}),
      }));
      await auth.login('ada@example.org', 'pw');
      expect(auth.mustChangePassword, isTrue);
      await auth.changePassword('pw', 'a much longer one');
      expect(auth.mustChangePassword, isFalse);
    });
  });

  test('emailed links open the right page; unknown addresses open the app', () {
    final invite = pageFor('/invite?token=abc123abc123');
    expect(invite, isA<LinkPasswordScreen>());
    expect((invite as LinkPasswordScreen).purpose, LinkPurpose.invitation);
    expect(invite.token, 'abc123abc123');
    final reset = pageFor('/reset-password?token=xyz') as LinkPasswordScreen;
    expect(reset.purpose, LinkPurpose.reset);
    expect(pageFor('/nowhere'), isA<HomeScreen>());
    expect(pageFor(null), isA<HomeScreen>());
  });

  test('every server error code has its own text in both languages', () {
    const codes = [
      'invalid_credentials', 'account_locked', 'too_short', 'too_long', 'same_as_email',
      'wrong_password', 'same_password', 'link_invalid', 'network', 'unauthorized',
    ];
    for (final lang in ['en', 'he']) {
      final t = AppLocalizations(Locale(lang));
      final generic = t.errGeneric;
      final texts = {for (final c in codes) authErrorText(t, AuthError(c))};
      expect(texts.length, codes.length, reason: lang);
      expect(texts.contains(generic), isFalse, reason: lang);
      expect(authErrorText(t, AuthError('rate_limited', retryAfter: 61)), contains('2'));
    }
  });

  for (final lang in ['en', 'he']) {
    testWidgets('login screen shows the server error ($lang)', (tester) async {
      final auth = AuthProvider(api: _api({
        'POST /login': (_) => _json({'detail': 'invalid_credentials'}, 401),
      }));
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const LoginScreen(),
        ),
      ));
      await tester.pumpAndSettle();
      final t = AppLocalizations(Locale(lang));

      // Empty form: validation, no request.
      await tester.tap(find.widgetWithText(FilledButton, t.loginTitle));
      await tester.pumpAndSettle();
      expect(find.text(t.fieldRequired), findsNWidgets(2));

      await tester.enterText(find.byType(TextFormField).at(0), 'ada@example.org');
      await tester.enterText(find.byType(TextFormField).at(1), 'wrong password');
      await tester.tap(find.widgetWithText(FilledButton, t.loginTitle));
      await tester.pumpAndSettle();
      expect(find.text(t.errInvalidCredentials), findsOneWidget);
      expect(auth.isLoggedIn, isFalse);
    });
  }
}
