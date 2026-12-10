// Who is logged in, if anyone. Public use of the app never needs a login;
// this is only for lab staff and invited researchers.

import 'package:flutter/foundation.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/token_store.dart' as store;

class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthApi? api}) : _api = api ?? AuthApi();

  final AuthApi _api;
  AuthApi get api => _api;

  String? _token;
  Account? _account;
  bool _restoring = false;

  Account? get account => _account;
  bool get isLoggedIn => _account != null && _token != null;

  /// True while a saved login is being checked with the server at start-up.
  bool get isRestoring => _restoring;

  /// Logged in but must choose a new password before doing anything else.
  bool get mustChangePassword => _account?.mustChangePassword ?? false;

  /// Bring back the login from this browser tab after a page reload, if it is
  /// still valid.
  Future<void> restore() async {
    final saved = store.readToken();
    if (saved == null) return;
    _restoring = true;
    notifyListeners();
    try {
      _account = await _api.me(saved);
      _token = saved;
    } on AuthError catch (e) {
      // A server that can't be reached keeps the token for the next try;
      // a refused token is dropped.
      if (e.code != 'network') store.writeToken(null);
    }
    _restoring = false;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    adopt(await _api.login(email, password));
  }

  /// Use the login returned by accepting an invitation or resetting a password.
  void adopt(LoginResult result) {
    _token = result.token;
    _account = result.account;
    store.writeToken(result.token);
    notifyListeners();
  }

  Future<void> logout() async {
    final token = _token;
    _clear();
    if (token != null) {
      try {
        await _api.logout(token);
      } on AuthError {
        // Already invalid or unreachable: the token is forgotten here anyway.
      }
    }
  }

  void _clear() {
    _token = null;
    _account = null;
    store.writeToken(null);
    notifyListeners();
  }

  /// Run a logged-in call with the token; a refused token (expired, logged
  /// out elsewhere, account deactivated) logs out here as well.
  Future<T> authorized<T>(Future<T> Function(String token) call) async {
    final token = _token;
    if (token == null) throw AuthError('unauthorized', status: 401);
    try {
      return await call(token);
    } on AuthError catch (e) {
      if (e.status == 401) _clear();
      rethrow;
    }
  }

  Future<void> changePassword(String current, String next) async {
    await authorized((t) => _api.changePassword(t, current, next));
    _account = _account?.copyWith(mustChangePassword: false);
    notifyListeners();
  }

  Future<List<SessionInfo>> sessions() => authorized(_api.sessions);

  Future<void> revokeSession(String id) => authorized((t) => _api.revokeSession(t, id));
}
