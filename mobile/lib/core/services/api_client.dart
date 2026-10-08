/// API Client - Handles all HTTP communication with the backend

import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/location_bounds.dart';
import 'package:mobile/models/aggregate.dart';
import 'package:mobile/models/polling_box.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => 'ApiException: $message (status: $statusCode)';
}

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();

  late http.Client _httpClient;

  factory ApiClient() {
    return _instance;
  }

  ApiClient._internal() {
    _httpClient = http.Client();
  }

  /// Builds a Uri with properly percent-encoded query parameters (handles Unicode).
  Uri _buildUri(String endpoint, {Map<String, String>? queryParams}) {
    final base = Uri.parse(
        '${AppConstants.apiBaseUrl}${AppConstants.apiVersion}$endpoint');
    if (queryParams == null || queryParams.isEmpty) return base;
    return base.replace(queryParameters: queryParams);
  }

  /// GET with a timeout and up to [AppConstants.apiRetryAttempts] retries.
  /// Only retries on timeouts and 5xx responses (transient) — a 4xx means the
  /// request itself is wrong and retrying won't help.
  Future<http.Response> _getWithRetry(Uri uri) async {
    ApiException? lastError;
    for (var attempt = 1; attempt <= AppConstants.apiRetryAttempts; attempt++) {
      try {
        final response = await _httpClient
            // "Accept", not "Content-Type": a GET has no body, and a
            // Content-Type header makes browsers send an extra CORS
            // preflight request before every cross-origin call.
            .get(uri, headers: {'Accept': 'application/json'})
            .timeout(
              Duration(milliseconds: AppConstants.httpTimeoutMs),
              onTimeout: () => throw ApiException('Request timeout'),
            );
        if (response.statusCode >= 500 &&
            attempt < AppConstants.apiRetryAttempts) {
          lastError = ApiException(
            'Server error: ${response.statusCode}',
            statusCode: response.statusCode,
          );
          continue;
        }
        return response;
      } on ApiException catch (e) {
        lastError = e;
      } catch (e) {
        lastError = ApiException('Network error: $e');
      }
      if (attempt < AppConstants.apiRetryAttempts) {
        await Future.delayed(Duration(milliseconds: 300 * attempt));
      }
    }
    throw lastError ?? ApiException('Request failed');
  }

  /// Fetch all sensors with their latest readings
  Future<List<Sensor>> fetchLatestReadings() async {
    try {
      final response = await _getWithRetry(_buildUri('/sensors/with-readings'));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((item) => Sensor.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        throw ApiException(
          'Failed to fetch readings: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
    } on ApiException {
      rethrow; // keep the status code (e.g. 404) for callers
    } catch (e) {
      throw ApiException('Error fetching readings: $e');
    }
  }

  /// The monitored areas (polling boxes).
  Future<List<PollingBox>> fetchBoxes() async {
    try {
      final response = await _getWithRetry(_buildUri('/boxes/'));
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((item) => PollingBox.fromJson(item as Map<String, dynamic>))
            .toList();
      }
      throw ApiException(
        'Failed to fetch boxes: ${response.statusCode}',
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Error fetching boxes: $e');
    }
  }

  /// Search for location by name — passes query raw so Uri handles encoding.
  /// [nearLat]/[nearLon] (the current map center) bias results toward what the
  /// user is looking at, so a street name resolves to the nearby city.
  Future<LocationBounds> searchLocation(
    String query, {
    double? nearLat,
    double? nearLon,
  }) async {
    try {
      final params = {'query': query};
      if (nearLat != null && nearLon != null) {
        params['near_lat'] = nearLat.toString();
        params['near_lon'] = nearLon.toString();
      }
      final uri = _buildUri(
        AppConstants.mapBoundsEndpoint,
        queryParams: params,
      );
      final response = await _getWithRetry(uri);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return LocationBounds.fromJson(data as Map<String, dynamic>);
      } else if (response.statusCode == 404) {
        throw ApiException('Location not found', statusCode: 404);
      } else {
        throw ApiException(
          'Failed to search location: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
    } on ApiException {
      rethrow; // keep the status code (e.g. 404) for callers
    } catch (e) {
      throw ApiException('Error searching location: $e');
    }
  }

  /// Fetch historical readings for a specific sensor
  Future<List<Reading>> fetchSensorReadingsHistory(
    String sensorId, {
    DateTime? startTime,
    DateTime? endTime,
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      final Map<String, String> queryParams = {
        'limit': limit.toString(),
        'offset': offset.toString(),
      };

      if (startTime != null) {
        queryParams['start_time'] = startTime.toIso8601String();
      }
      if (endTime != null) {
        queryParams['end_time'] = endTime.toIso8601String();
      }

      final uri = _buildUri(
        '${AppConstants.readingsEndpoint}/sensor/$sensorId',
        queryParams: queryParams,
      );
      final response = await _getWithRetry(uri);

      if (response.statusCode == 200) {
        // /readings/sensor/{id} returns a PaginatedReadings object: {items, total, ...}
        final decoded = json.decode(response.body);
        final List<dynamic> items = decoded is Map<String, dynamic>
            ? (decoded['items'] as List<dynamic>? ?? [])
            : (decoded as List<dynamic>);
        return items
            .map((item) => Reading.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        throw ApiException(
          'Failed to fetch sensor history: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
    } on ApiException {
      rethrow; // keep the status code (e.g. 404) for callers
    } catch (e) {
      throw ApiException('Error fetching sensor history: $e');
    }
  }

  /// Readings averaged into time buckets for the graphs and the table.
  /// [bucket] null lets the server choose by range length. A 422 carries the
  /// server's explanation (e.g. too many points) in [ApiException.message].
  Future<AggregateResult> fetchAggregate({
    required List<String> sensorIds,
    required DateTime start,
    required DateTime end,
    String? bucket,
    String tz = 'Asia/Jerusalem',
  }) async {
    final params = {
      'sensor_ids': sensorIds.join(','),
      'start': start.toUtc().toIso8601String(),
      'end': end.toUtc().toIso8601String(),
      'tz': tz,
      if (bucket != null) 'bucket': bucket,
    };
    try {
      final uri = _buildUri('${AppConstants.readingsEndpoint}/aggregate',
          queryParams: params);
      final response = await _getWithRetry(uri);
      if (response.statusCode == 200) {
        return AggregateResult.fromJson(
            json.decode(response.body) as Map<String, dynamic>);
      }
      var message = 'Failed to fetch history: ${response.statusCode}';
      if (response.statusCode == 422) {
        try {
          message = (json.decode(response.body) as Map)['detail'].toString();
        } catch (_) {}
      }
      throw ApiException(message, statusCode: response.statusCode);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Error fetching history: $e');
    }
  }

  /// Health check endpoint
  Future<bool> checkHealth() async {
    try {
      final uri = Uri.parse('${AppConstants.apiBaseUrl}/health');
      final response = await _httpClient
          .get(uri)
          .timeout(
            Duration(milliseconds: AppConstants.httpTimeoutMs),
            onTimeout: () => throw ApiException('Request timeout'),
          );
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  /// Dispose of resources
  void dispose() {
    _httpClient.close();
  }
}
