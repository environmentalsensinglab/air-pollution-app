// Calls to /api/v1/auth: login, logout, account, sessions, passwords,
// invitations. Errors come back as [AuthError] with the server's stable code
// (e.g. "invalid_credentials", "too_short", "link_invalid"), which the
// screens translate.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mobile/core/config/constants.dart';

class AuthError implements Exception {
  AuthError(this.code, {this.status, this.retryAfter});

  /// Server code, or "network" (no answer), "rate_limited" (429),
  /// "unauthorized" (401 on a logged-in call), "server" (anything else).
  final String code;
  final int? status;

  /// Seconds to wait, for "rate_limited".
  final int? retryAfter;

  @override
  String toString() => 'AuthError($code, $status)';
}

/// One JSON call to our API. Errors come back as [AuthError]: the server's
/// code when it sends one (a lower-case word), otherwise by status.
Future<dynamic> sendJson(
  http.Client client,
  String method,
  Uri uri, {
  Object? body,
  String? token,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final headers = <String, String>{
    'Accept': 'application/json',
    if (body != null) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
  http.Response response;
  try {
    final encoded = body == null ? null : jsonEncode(body);
    final request = switch (method) {
      'GET' => client.get(uri, headers: headers),
      'PUT' => client.put(uri, headers: headers, body: encoded),
      'PATCH' => client.patch(uri, headers: headers, body: encoded),
      'DELETE' => client.delete(uri, headers: headers),
      _ => client.post(uri, headers: headers, body: encoded),
    };
    response = await request.timeout(timeout);
  } catch (_) {
    throw AuthError('network');
  }
  final status = response.statusCode;
  dynamic data;
  try {
    data = response.body.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
  } catch (_) {
    data = null;
  }
  if (status >= 200 && status < 300) return data;
  if (status == 429) {
    throw AuthError('rate_limited',
        status: status, retryAfter: int.tryParse(response.headers['retry-after'] ?? ''));
  }
  final detail = data is Map ? data['detail'] : null;
  if (detail is String && RegExp(r'^[a-z_]+$').hasMatch(detail)) {
    throw AuthError(detail, status: status);
  }
  if (status == 401) throw AuthError('unauthorized', status: status);
  if (status == 422) throw AuthError('invalid_input', status: status);
  throw AuthError('server', status: status);
}

class Account {
  const Account({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.mustChangePassword,
    this.organization,
  });

  final String id;
  final String email;
  final String fullName;
  final String? organization;
  final String role;
  final bool mustChangePassword;

  bool get isAdmin => role == 'admin';

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        id: j['id'] as String,
        email: j['email'] as String,
        fullName: j['full_name'] as String,
        organization: j['organization'] as String?,
        role: j['role'] as String,
        mustChangePassword: j['must_change_password'] as bool? ?? false,
      );

  Account copyWith({bool? mustChangePassword}) => Account(
        id: id,
        email: email,
        fullName: fullName,
        organization: organization,
        role: role,
        mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      );
}

class LoginResult {
  const LoginResult(this.token, this.account);
  final String token;
  final Account account;
}

class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.createdAt,
    required this.expiresAt,
    required this.isCurrent,
    this.lastActivity,
  });

  final String id;
  final DateTime createdAt;
  final DateTime? lastActivity;
  final DateTime expiresAt;
  final bool isCurrent;

  factory SessionInfo.fromJson(Map<String, dynamic> j) => SessionInfo(
        id: j['id'] as String,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        lastActivity: j['last_activity'] == null
            ? null
            : DateTime.parse(j['last_activity'] as String).toLocal(),
        expiresAt: DateTime.parse(j['expires_at'] as String).toLocal(),
        isCurrent: j['is_current'] as bool? ?? false,
      );
}

class Invitation {
  const Invitation(this.email, this.fullName);
  final String email;
  final String fullName;
}

class AuthApi {
  AuthApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _base = '${baseUrl ?? AppConstants.apiBaseUrl}${AppConstants.apiVersion}/auth';

  final http.Client _client;
  final String _base;

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    String? token,
    Map<String, String>? query,
  }) {
    var uri = Uri.parse('$_base$path');
    if (query != null) uri = uri.replace(queryParameters: query);
    return sendJson(_client, method, uri, body: body, token: token);
  }

  LoginResult _login(dynamic data) => LoginResult(
        data['access_token'] as String,
        Account.fromJson(data['user'] as Map<String, dynamic>),
      );

  Future<LoginResult> login(String email, String password) async =>
      _login(await _send('POST', '/login', body: {'email': email.trim(), 'password': password}));

  Future<void> logout(String token) => _send('POST', '/logout', token: token);

  Future<Account> me(String token) async =>
      Account.fromJson(await _send('GET', '/me', token: token) as Map<String, dynamic>);

  Future<List<SessionInfo>> sessions(String token) async {
    final data = await _send('GET', '/sessions', token: token) as List<dynamic>;
    return data.map((s) => SessionInfo.fromJson(s as Map<String, dynamic>)).toList();
  }

  Future<void> revokeSession(String token, String sessionId) =>
      _send('POST', '/sessions/$sessionId/revoke', token: token);

  Future<void> changePassword(String token, String current, String next) => _send(
      'POST', '/password', token: token, body: {'current_password': current, 'new_password': next});

  Future<void> requestPasswordReset(String email) =>
      _send('POST', '/password-reset/request', body: {'email': email.trim()});

  Future<LoginResult> confirmPasswordReset(String linkToken, String password) async => _login(
      await _send('POST', '/password-reset/confirm', body: {'token': linkToken, 'password': password}));

  Future<Invitation> invitation(String linkToken) async {
    final data = await _send('GET', '/invitation', query: {'token': linkToken});
    return Invitation(data['email'] as String, data['full_name'] as String);
  }

  Future<LoginResult> acceptInvitation(String linkToken, String password) async => _login(
      await _send('POST', '/invitation/accept', body: {'token': linkToken, 'password': password}));
}
