/// Polling Service - Automatically fetches fresh sensor data at intervals

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/providers/app_state.dart';

class PollingService {
  Timer? _pollingTimer;
  final SensorProvider sensorProvider;
  final LocationSearchProvider? locationSearchProvider;
  final MapViewProvider? mapViewProvider;

  bool _isPolling = false;

  bool get isPolling => _isPolling;

  PollingService({
    required this.sensorProvider,
    this.locationSearchProvider,
    this.mapViewProvider,
  });

  /// Start polling for sensor data
  void startPolling() {
    if (_isPolling) {
      debugPrint('Polling already started');
      return;
    }

    _isPolling = true;
    debugPrint('Starting polling service...');

    // Fetch immediately
    _fetchSensorData();

    // Then set up recurring timer
    _pollingTimer = Timer.periodic(
      AppConstants.pollingInterval,
      (_) => _fetchSensorData(),
    );
  }

  /// Fetch sensor data based on current location or all sensors
  Future<void> _fetchSensorData() async {
    try {
      final bounds = locationSearchProvider?.getCurrentBounds();

      if (bounds != null) {
        // Fetch sensors within current search bounds
        await sensorProvider.fetchSensorsInBounds(
          north: bounds['north']!,
          south: bounds['south']!,
          east: bounds['east']!,
          west: bounds['west']!,
        );
      } else {
        // Fetch all latest readings
        await sensorProvider.fetchLatestReadings();
      }

      debugPrint(
        'Polling successful: ${sensorProvider.sensors.length} sensors updated',
      );
    } catch (e) {
      debugPrint('Polling error: $e');
    }
  }

  /// Stop polling
  void stopPolling() {
    if (!_isPolling) {
      return;
    }

    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isPolling = false;
    debugPrint('Polling stopped');
  }

  /// Restart polling
  void restartPolling() {
    stopPolling();
    startPolling();
  }

  /// Manual refresh - immediately fetch data
  Future<void> manualRefresh() async {
    debugPrint('Manual refresh triggered');
    await _fetchSensorData();
  }

  /// Update polling interval (for testing)
  void updatePollingInterval(Duration newInterval) {
    stopPolling();
    // Note: In a real app, would update AppConstants or pass duration
    startPolling();
  }

  /// Dispose and cleanup
  void dispose() {
    stopPolling();
  }
}
