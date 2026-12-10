// Calls to /api/v1/research (researchers and administrators): the column
// catalog, the sensors we hold, a preview, and short-lived download links.
//
// Files are never fetched through the app: a year of data can be hundreds
// of megabytes. The app asks for a link valid for 2 minutes and the browser
// saves the file itself.

import 'package:http/http.dart' as http;
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/config/constants.dart';

/// One exportable column.
class ResearchField {
  const ResearchField({
    required this.name,
    required this.group,
    required this.unit,
    required this.averaged,
    required this.isDefault,
  });

  final String name;
  final String group;
  final String unit;

  /// False for per-reading values (flags, status, uptime): raw only.
  final bool averaged;
  final bool isDefault;

  factory ResearchField.fromJson(Map<String, dynamic> j) => ResearchField(
        name: j['name'] as String,
        group: j['group'] as String,
        unit: (j['unit'] as String?) ?? '',
        averaged: j['averaged'] as bool? ?? true,
        isDefault: j['default'] as bool? ?? false,
      );
}

/// A sensor we hold, with the first and last stored reading.
class ResearchSensor {
  const ResearchSensor({
    required this.index,
    required this.name,
    required this.hidden,
    this.firstReading,
    this.lastReading,
  });

  final int index;
  final String name;
  final bool hidden;
  final DateTime? firstReading;
  final DateTime? lastReading;

  static DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

  factory ResearchSensor.fromJson(Map<String, dynamic> j) => ResearchSensor(
        index: j['sensor_index'] as int,
        name: (j['name'] as String?) ?? '',
        hidden: j['hidden'] as bool? ?? false,
        firstReading: _time(j['first_reading']),
        lastReading: _time(j['last_reading']),
      );
}

/// What the researcher chose. Days are whole days in [timeZone]; [to] is
/// included.
class ResearchQuery {
  const ResearchQuery({
    required this.sensors,
    required this.from,
    required this.to,
    required this.bucket,
    required this.fields,
    required this.timeZone,
  });

  final List<int> sensors;
  final DateTime from;
  final DateTime to;
  final String bucket;
  final List<String> fields;
  final String timeZone;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, String> toParams() => {
        'sensors': sensors.join(','),
        'start': _day(from),
        'end': _day(DateTime(to.year, to.month, to.day + 1)),
        'bucket': bucket,
        'fields': fields.join(','),
        'tz': timeZone,
      };
}

/// The first rows of an export.
class ResearchPreview {
  const ResearchPreview(this.columns, this.rows, this.truncated);
  final List<String> columns;
  final List<Map<String, dynamic>> rows;
  final bool truncated;
}

class ResearchApi {
  ResearchApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _base = '${baseUrl ?? AppConstants.apiBaseUrl}${AppConstants.apiVersion}/research';

  final http.Client _client;
  final String _base;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$_base$path').replace(queryParameters: query);

  Future<List<ResearchField>> fields(String token) async {
    final data = await sendJson(_client, 'GET', _uri('/fields'), token: token) as Map<String, dynamic>;
    return [
      for (final f in data['fields'] as List<dynamic>) ResearchField.fromJson(f as Map<String, dynamic>)
    ];
  }

  Future<List<ResearchSensor>> sensors(String token) async {
    final data = await sendJson(_client, 'GET', _uri('/sensors'), token: token) as List<dynamic>;
    return [for (final s in data) ResearchSensor.fromJson(s as Map<String, dynamic>)];
  }

  Future<ResearchPreview> preview(String token, ResearchQuery q, {int limit = 500}) async {
    final data = await sendJson(
      _client,
      'GET',
      _uri('/readings', {...q.toParams(), 'limit': '$limit'}),
      token: token,
      timeout: const Duration(seconds: 60),
    ) as Map<String, dynamic>;
    final columns = [for (final c in data['columns'] as List<dynamic>) c as String];
    // Each row is a list in the order of [columns].
    final rows = [
      for (final r in data['rows'] as List<dynamic>)
        {for (var i = 0; i < columns.length; i++) columns[i]: (r as List<dynamic>)[i]}
    ];
    return ResearchPreview(columns, rows, data['truncated'] as bool? ?? false);
  }

  /// A link to the export ([format] csv or json) or, with [script], the
  /// download script. Valid for 2 minutes, for this account only.
  Future<String> downloadLink(
    String token,
    ResearchQuery q, {
    String format = 'csv',
    bool script = false,
    List<String> extraFields = const [],
  }) async {
    final params = {
      ...q.toParams(),
      'kind': script ? 'script' : 'export',
      if (!script) 'format': format,
      if (script && extraFields.isNotEmpty) 'extra_fields': extraFields.join(','),
    };
    final data = await sendJson(_client, 'POST', _uri('/download-link', params), token: token)
        as Map<String, dynamic>;
    return data['url'] as String;
  }
}
