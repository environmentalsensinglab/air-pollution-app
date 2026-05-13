/// API Client - Handles all HTTP communication with the backend

import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/location_bounds.dart';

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

  /// Construct full URL from endpoint
  String _buildUrl(String endpoint, {Map<String, String>? queryParams}) {
    String url =
        '${AppConstants.apiBaseUrl}${AppConstants.apiVersion}$endpoint';
    if (queryParams != null && queryParams.isNotEmpty) {
      url +=
          '?' + queryParams.entries.map((e) => '${e.key}=${e.value}').join('&');
    }
    return url;
  }

  /// Fetch all sensors with their latest readings
  Future<List<Sensor>> fetchLatestReadings({
    double? north,
    double? south,
    double? east,
    double? west,
  }) async {
    try {
      final Map<String, String> queryParams = {};

      if (north != null && south != null && east != null && west != null) {
        queryParams['north'] = north.toString();
        queryParams['south'] = south.toString();
        queryParams['east'] = east.toString();
        queryParams['west'] = west.toString();
      }

      // Call /sensors/with-readings endpoint instead of /readings/latest
      final url = _buildUrl(
        '/sensors/with-readings',
        queryParams: queryParams.isNotEmpty ? queryParams : null,
      );
      final response = await _httpClient
          .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
          .timeout(
            Duration(milliseconds: AppConstants.httpTimeoutMs),
            onTimeout: () => throw ApiException('Request timeout'),
          );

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
    } catch (e) {
      throw ApiException('Error fetching readings: $e');
    }
  }

  /// Search for location by name (city, street, coordinates)
  Future<LocationBounds> searchLocation(String query) async {
    try {
      final Map<String, String> queryParams = {
        'query': Uri.encodeComponent(query),
      };

      final url = _buildUrl(
        AppConstants.mapBoundsEndpoint,
        queryParams: queryParams,
      );
      final response = await _httpClient
          .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
          .timeout(
            Duration(milliseconds: AppConstants.httpTimeoutMs),
            onTimeout: () => throw ApiException('Request timeout'),
          );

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
    } catch (e) {
      throw ApiException('Error searching location: $e');
    }
  }

  /// Get sensors within geographic bounds
  Future<Map<String, dynamic>> getSensorsInBounds({
    required double north,
    required double south,
    required double east,
    required double west,
  }) async {
    try {
      final Map<String, String> queryParams = {
        'north': north.toString(),
        'south': south.toString(),
        'east': east.toString(),
        'west': west.toString(),
      };

      final url = _buildUrl(
        AppConstants.mapSensorsEndpoint,
        queryParams: queryParams,
      );
      final response = await _httpClient
          .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
          .timeout(
            Duration(milliseconds: AppConstants.httpTimeoutMs),
            onTimeout: () => throw ApiException('Request timeout'),
          );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data as Map<String, dynamic>;
      } else {
        throw ApiException(
          'Failed to get sensors: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw ApiException('Error getting sensors in bounds: $e');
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

      final endpoint = '${AppConstants.readingsEndpoint}/sensor/$sensorId';
      final url = _buildUrl(endpoint, queryParams: queryParams);

      final response = await _httpClient
          .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
          .timeout(
            Duration(milliseconds: AppConstants.httpTimeoutMs),
            onTimeout: () => throw ApiException('Request timeout'),
          );

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data
            .map((item) => Reading.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        throw ApiException(
          'Failed to fetch sensor history: ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      throw ApiException('Error fetching sensor history: $e');
    }
  }

  /// Health check endpoint
  Future<bool> checkHealth() async {
    try {
      final url = '${AppConstants.apiBaseUrl}/health';
      final response = await _httpClient
          .get(Uri.parse(url))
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
