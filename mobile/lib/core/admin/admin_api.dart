// Calls to /api/v1/admin (administrators only): users, PurpleAir keys,
// polling areas, sensors, settings, system status and the activity log.
// Errors come back as AuthError with the server's code (e.g. "key_rejected",
// "name_taken"), which the screens translate.

import 'package:http/http.dart' as http;
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/config/constants.dart';

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.status,
    this.organization,
    this.lastLogin,
  });

  final String id;
  final String email;
  final String fullName;
  final String? organization;
  final String role; // researcher | admin
  final String status; // invited | active | deactivated
  final DateTime? lastLogin;

  factory AdminUser.fromJson(Map<String, dynamic> j) => AdminUser(
        id: j['id'] as String,
        email: j['email'] as String,
        fullName: j['full_name'] as String,
        organization: j['organization'] as String?,
        role: j['role'] as String,
        status: j['status'] as String,
        lastLogin: _time(j['last_login']),
      );
}

class StoredKey {
  const StoredKey({
    required this.id,
    required this.label,
    required this.hint,
    required this.isActive,
    required this.createdAt,
    this.lastCheckedAt,
    this.lastCheckOk,
  });

  final String id;
  final String label;
  final String hint;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? lastCheckedAt;
  final bool? lastCheckOk;

  factory StoredKey.fromJson(Map<String, dynamic> j) => StoredKey(
        id: j['id'] as String,
        label: j['label'] as String,
        hint: j['hint'] as String,
        isActive: j['is_active'] as bool,
        createdAt: _time(j['created_at'])!,
        lastCheckedAt: _time(j['last_checked_at']),
        lastCheckOk: j['last_check_ok'] as bool?,
      );
}

/// The key the poller uses now: "database", "environment" or "none".
class KeyInUse {
  const KeyInUse(this.source, this.hint, this.label);
  final String source;
  final String hint;
  final String? label;

  factory KeyInUse.fromJson(Map<String, dynamic> j) =>
      KeyInUse(j['source'] as String, (j['hint'] as String?) ?? '', j['label'] as String?);
}

class KeyList {
  const KeyList(this.keys, this.inUse, this.encryptionReady);
  final List<StoredKey> keys;
  final KeyInUse inUse;
  final bool encryptionReady;
}

class AreaBounds {
  const AreaBounds({required this.north, required this.south, required this.east, required this.west});
  final double north;
  final double south;
  final double east;
  final double west;

  Map<String, double> toJson() => {'north': north, 'south': south, 'east': east, 'west': west};
}

class Area {
  const Area({
    required this.id,
    required this.name,
    required this.bounds,
    required this.active,
    required this.sensorsStored,
    this.lastPollAt,
    this.lastStatus,
    this.lastSensorCount,
    this.consecutiveFailures = 0,
  });

  final String id;
  final String name;
  final AreaBounds bounds;
  final bool active;
  final int sensorsStored;
  final DateTime? lastPollAt;
  final String? lastStatus; // ok | empty | error
  final int? lastSensorCount;
  final int consecutiveFailures;

  factory Area.fromJson(Map<String, dynamic> j) => Area(
        id: j['id'] as String,
        name: j['name'] as String,
        bounds: AreaBounds(
          north: (j['north'] as num).toDouble(),
          south: (j['south'] as num).toDouble(),
          east: (j['east'] as num).toDouble(),
          west: (j['west'] as num).toDouble(),
        ),
        active: j['active'] as bool,
        sensorsStored: (j['sensors_stored'] as num?)?.toInt() ?? 0,
        lastPollAt: _time(j['last_poll_at']),
        lastStatus: j['last_status'] as String?,
        lastSensorCount: (j['last_sensor_count'] as num?)?.toInt(),
        consecutiveFailures: (j['consecutive_failures'] as num?)?.toInt() ?? 0,
      );
}

class AreaEstimate {
  const AreaEstimate({
    required this.sensors,
    required this.sensorsStored,
    required this.pointsPerMonth,
    this.remainingPoints,
  });

  final int sensors;
  final int sensorsStored;
  final int pointsPerMonth;
  final int? remainingPoints;

  factory AreaEstimate.fromJson(Map<String, dynamic> j) => AreaEstimate(
        sensors: (j['sensors'] as num).toInt(),
        sensorsStored: (j['sensors_stored'] as num).toInt(),
        pointsPerMonth: (j['points_per_month_estimate'] as num).toInt(),
        remainingPoints: (j['remaining_points'] as num?)?.toInt(),
      );
}

class AdminSensor {
  const AdminSensor({
    required this.index,
    required this.purpleAirName,
    required this.hidden,
    this.displayName,
    this.lastReading,
  });

  final int index;
  final String purpleAirName;
  final String? displayName;
  final bool hidden;
  final DateTime? lastReading;

  String get name => (displayName == null || displayName!.isEmpty) ? purpleAirName : displayName!;

  factory AdminSensor.fromJson(Map<String, dynamic> j) => AdminSensor(
        index: (j['sensor_index'] as num).toInt(),
        purpleAirName: (j['purpleair_name'] as String?) ?? '',
        displayName: j['display_name'] as String?,
        hidden: j['hidden'] as bool? ?? false,
        lastReading: _time(j['last_reading']),
      );
}

class AdminSettings {
  const AdminSettings({
    required this.pollingIntervalSeconds,
    required this.retentionDays,
    required this.intervalMin,
    required this.intervalMax,
    required this.retentionMin,
    required this.retentionMax,
  });

  final int pollingIntervalSeconds;
  final int retentionDays;
  final int intervalMin;
  final int intervalMax;
  final int retentionMin;
  final int retentionMax;

  factory AdminSettings.fromJson(Map<String, dynamic> j) {
    final limits = j['limits'] as Map<String, dynamic>;
    final interval = limits['polling_interval_seconds'] as Map<String, dynamic>;
    final retention = limits['data_retention_days'] as Map<String, dynamic>;
    return AdminSettings(
      pollingIntervalSeconds: (j['polling_interval_seconds'] as num).toInt(),
      retentionDays: (j['data_retention_days'] as num).toInt(),
      intervalMin: (interval['min'] as num).toInt(),
      intervalMax: (interval['max'] as num).toInt(),
      retentionMin: (retention['min'] as num).toInt(),
      retentionMax: (retention['max'] as num).toInt(),
    );
  }
}

/// The answer to a retention change: new settings, or "a code was emailed".
class RetentionResult {
  const RetentionResult({this.settings, this.codeMinutes});
  final AdminSettings? settings;
  final int? codeMinutes;
  bool get codeSent => codeMinutes != null;
}

class PollRunInfo {
  const PollRunInfo({
    required this.area,
    required this.startedAt,
    required this.status,
    required this.sensors,
    required this.inserted,
    this.error,
  });

  final String area;
  final DateTime startedAt;
  final String status;
  final int sensors;
  final int inserted;
  final String? error;

  factory PollRunInfo.fromJson(Map<String, dynamic> j) => PollRunInfo(
        area: j['area'] as String,
        startedAt: _time(j['started_at'])!,
        status: j['status'] as String,
        sensors: (j['sensors'] as num?)?.toInt() ?? 0,
        inserted: (j['inserted'] as num?)?.toInt() ?? 0,
        error: j['error'] as String?,
      );
}

class SystemStatus {
  const SystemStatus({
    required this.pollerRunning,
    required this.failures24h,
    required this.recentPolls,
    required this.areas,
    required this.databaseBytes,
    required this.sensors,
    required this.keyInUse,
    this.lastBeat,
    this.readingsEstimate,
    this.redisBytes,
    this.remainingPoints,
  });

  final bool pollerRunning;
  final DateTime? lastBeat;
  final int failures24h;
  final List<PollRunInfo> recentPolls;
  final List<Area> areas;
  final int databaseBytes;
  final int? readingsEstimate;
  final int sensors;
  final int? redisBytes;
  final KeyInUse keyInUse;
  final int? remainingPoints;

  factory SystemStatus.fromJson(Map<String, dynamic> j) {
    final poller = j['poller'] as Map<String, dynamic>;
    return SystemStatus(
      pollerRunning: poller['running'] as bool,
      lastBeat: _time(poller['last_beat']),
      failures24h: (j['failures_24h'] as num).toInt(),
      recentPolls: [
        for (final p in j['recent_polls'] as List<dynamic>) PollRunInfo.fromJson(p as Map<String, dynamic>)
      ],
      areas: [for (final a in j['areas'] as List<dynamic>) Area.fromJson(a as Map<String, dynamic>)],
      databaseBytes: (j['database_bytes'] as num).toInt(),
      readingsEstimate: (j['readings_estimate'] as num?)?.toInt(),
      sensors: (j['sensors'] as num).toInt(),
      redisBytes: (j['redis_bytes'] as num?)?.toInt(),
      keyInUse: KeyInUse.fromJson(j['purpleair_key'] as Map<String, dynamic>),
      remainingPoints: (j['remaining_points'] as num?)?.toInt(),
    );
  }
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.at,
    required this.action,
    this.actorName,
    this.actorEmail,
    this.targetType,
    this.targetId,
    this.details,
  });

  final int id;
  final DateTime at;
  final String action;
  final String? actorName;
  final String? actorEmail;
  final String? targetType;
  final String? targetId;
  final Map<String, dynamic>? details;

  factory AuditEntry.fromJson(Map<String, dynamic> j) {
    final actor = j['actor'] as Map<String, dynamic>?;
    return AuditEntry(
      id: (j['id'] as num).toInt(),
      at: _time(j['at'])!,
      action: j['action'] as String,
      actorName: actor?['name'] as String?,
      actorEmail: actor?['email'] as String?,
      targetType: j['target_type'] as String?,
      targetId: j['target_id'] as String?,
      details: j['details'] as Map<String, dynamic>?,
    );
  }
}

class AuditPage {
  const AuditPage(this.entries, this.nextBefore, this.actions);
  final List<AuditEntry> entries;
  final int? nextBefore;
  final List<String> actions;
}

class AdminApi {
  AdminApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _base = '${baseUrl ?? AppConstants.apiBaseUrl}${AppConstants.apiVersion}/admin';

  final http.Client _client;
  final String _base;

  Future<dynamic> _call(String token, String method, String path,
          {Object? body, Map<String, String>? query}) =>
      sendJson(_client, method, Uri.parse('$_base$path').replace(queryParameters: query),
          body: body, token: token, timeout: const Duration(seconds: 30));

  // Users
  Future<List<AdminUser>> users(String t) async =>
      [for (final u in await _call(t, 'GET', '/users') as List<dynamic>) AdminUser.fromJson(u as Map<String, dynamic>)];

  Future<AdminUser> invite(String t,
          {required String email, required String fullName, required String role, String? organization}) async =>
      AdminUser.fromJson(await _call(t, 'POST', '/users/invite', body: {
        'email': email.trim(),
        'full_name': fullName.trim(),
        'role': role,
        if (organization != null && organization.trim().isNotEmpty) 'organization': organization.trim(),
      }) as Map<String, dynamic>);

  Future<AdminUser> changeUser(String t, String id, {String? role, bool? active}) async =>
      AdminUser.fromJson(await _call(t, 'PATCH', '/users/$id', body: {
        'role': ?role,
        'active': ?active,
      }) as Map<String, dynamic>);

  // PurpleAir keys
  Future<KeyList> keys(String t) async {
    final data = await _call(t, 'GET', '/keys') as Map<String, dynamic>;
    return KeyList(
      [for (final k in data['keys'] as List<dynamic>) StoredKey.fromJson(k as Map<String, dynamic>)],
      KeyInUse.fromJson(data['in_use'] as Map<String, dynamic>),
      data['encryption_ready'] as bool? ?? false,
    );
  }

  /// Returns PurpleAir's remaining points, if it says.
  Future<int?> addKey(String t, {required String label, required String key, bool activate = true}) async {
    final data = await _call(t, 'POST', '/keys', body: {'label': label.trim(), 'key': key.trim(), 'activate': activate})
        as Map<String, dynamic>;
    return (data['remaining_points'] as num?)?.toInt();
  }

  /// Null when the key works; otherwise the reason ("key_rejected", "key_not_read").
  Future<String?> checkKey(String t, String id) async {
    final data = await _call(t, 'POST', '/keys/$id/check') as Map<String, dynamic>;
    return data['ok'] == true ? null : (data['reason'] as String? ?? 'key_rejected');
  }

  Future<void> activateKey(String t, String id) => _call(t, 'POST', '/keys/$id/activate');
  Future<void> deactivateKey(String t, String id) => _call(t, 'POST', '/keys/$id/deactivate');
  Future<void> deleteKey(String t, String id) => _call(t, 'DELETE', '/keys/$id');

  // Polling areas
  Future<List<Area>> areas(String t) async =>
      [for (final a in await _call(t, 'GET', '/areas') as List<dynamic>) Area.fromJson(a as Map<String, dynamic>)];

  Future<AreaEstimate> estimate(String t, AreaBounds b) async =>
      AreaEstimate.fromJson(await _call(t, 'POST', '/areas/estimate', body: b.toJson()) as Map<String, dynamic>);

  Future<Area> addArea(String t, String name, AreaBounds b) async => Area.fromJson(
      await _call(t, 'POST', '/areas', body: {'name': name.trim(), ...b.toJson()}) as Map<String, dynamic>);

  Future<Area> changeArea(String t, String id, {String? name, AreaBounds? bounds, bool? active}) async =>
      Area.fromJson(await _call(t, 'PATCH', '/areas/$id', body: {
        if (name != null) 'name': name.trim(),
        'bounds': ?bounds?.toJson(),
        'active': ?active,
      }) as Map<String, dynamic>);

  Future<void> deleteArea(String t, String id) => _call(t, 'DELETE', '/areas/$id');

  // Sensors
  Future<List<AdminSensor>> sensors(String t) async => [
        for (final s in await _call(t, 'GET', '/sensors') as List<dynamic>)
          AdminSensor.fromJson(s as Map<String, dynamic>)
      ];

  Future<AdminSensor> changeSensor(String t, int index, {String? displayName, bool? hidden}) async =>
      AdminSensor.fromJson(await _call(t, 'PATCH', '/sensors/$index', body: {
        'display_name': ?displayName,
        'hidden': ?hidden,
      }) as Map<String, dynamic>);

  // Settings
  Future<AdminSettings> settings(String t) async =>
      AdminSettings.fromJson(await _call(t, 'GET', '/settings') as Map<String, dynamic>);

  Future<AdminSettings> setPollingInterval(String t, int seconds) async => AdminSettings.fromJson(
      await _call(t, 'PUT', '/settings/polling-interval', body: {'seconds': seconds}) as Map<String, dynamic>);

  Future<RetentionResult> setRetention(String t, int days, {String? code}) async {
    final data = await _call(t, 'POST', '/settings/retention', body: {
      'days': days,
      if (code != null) 'code': code.trim(),
    }) as Map<String, dynamic>;
    if (data['code_sent'] == true) return RetentionResult(codeMinutes: (data['minutes'] as num?)?.toInt() ?? 15);
    return RetentionResult(settings: AdminSettings.fromJson(data));
  }

  // Status and the activity log
  Future<SystemStatus> status(String t) async =>
      SystemStatus.fromJson(await _call(t, 'GET', '/status') as Map<String, dynamic>);

  Future<AuditPage> audit(String t, {String? action, int? before, int limit = 50}) async {
    final data = await _call(t, 'GET', '/audit', query: {
      'action': ?action,
      if (before != null) 'before': '$before',
      'limit': '$limit',
    }) as Map<String, dynamic>;
    return AuditPage(
      [for (final e in data['entries'] as List<dynamic>) AuditEntry.fromJson(e as Map<String, dynamic>)],
      (data['next_before'] as num?)?.toInt(),
      [for (final a in data['actions'] as List<dynamic>) a as String],
    );
  }
}
