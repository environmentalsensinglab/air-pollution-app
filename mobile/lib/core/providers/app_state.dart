/// State Management using Provider

import 'package:flutter/foundation.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/models/location_bounds.dart';
import 'package:mobile/core/services/api_client.dart';

// ============================================================================
// SENSOR PROVIDER - Manages list of sensors and latest readings
// ============================================================================

class SensorProvider extends ChangeNotifier {
  final ApiClient _apiClient = ApiClient();

  List<Sensor> _sensors = [];
  bool _isLoading = false;
  String? _error;

  List<Sensor> get sensors => _sensors;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Fetch latest readings for all sensors, optionally in a geographic area
  Future<void> fetchLatestReadings({
    double? north,
    double? south,
    double? east,
    double? west,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _sensors = await _apiClient.fetchLatestReadings(
        north: north,
        south: south,
        east: east,
        west: west,
      );
      _isLoading = false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
    }
    notifyListeners();
  }

  /// Get sensors within bounds
  Future<void> fetchSensorsInBounds({
    required double north,
    required double south,
    required double east,
    required double west,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _apiClient.getSensorsInBounds(
        north: north,
        south: south,
        east: east,
        west: west,
      );

      // Parse sensors from the response
      final List<dynamic> sensorsData = result['sensors'] ?? [];
      _sensors = sensorsData
          .map((item) => Sensor.fromJson(item as Map<String, dynamic>))
          .toList();

      _isLoading = false;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
    }
    notifyListeners();
  }

  /// Clear error message
  void clearError() {
    _error = null;
    notifyListeners();
  }
}

// ============================================================================
// LOCATION SEARCH PROVIDER - Manages location searches and bounds
// ============================================================================

class LocationSearchProvider extends ChangeNotifier {
  final ApiClient _apiClient = ApiClient();

  LocationBounds? _currentLocation;
  String _searchQuery = '';
  bool _isSearching = false;
  String? _searchError;

  LocationBounds? get currentLocation => _currentLocation;
  String get searchQuery => _searchQuery;
  bool get isSearching => _isSearching;
  String? get searchError => _searchError;

  /// Search for a location by name
  Future<void> searchLocation(String query) async {
    if (query.isEmpty) {
      _searchError = 'Please enter a search query';
      notifyListeners();
      return;
    }

    _searchQuery = query;
    _isSearching = true;
    _searchError = null;
    notifyListeners();

    try {
      _currentLocation = await _apiClient.searchLocation(query);
      _isSearching = false;
    } catch (e) {
      _searchError = e.toString();
      _isSearching = false;
    }
    notifyListeners();
  }

  /// Clear search
  void clearSearch() {
    _searchQuery = '';
    _currentLocation = null;
    _searchError = null;
    notifyListeners();
  }

  /// Get current bounds for map queries
  Map<String, double>? getCurrentBounds() {
    if (_currentLocation?.north == null ||
        _currentLocation?.south == null ||
        _currentLocation?.east == null ||
        _currentLocation?.west == null) {
      return null;
    }

    return {
      'north': _currentLocation!.north!,
      'south': _currentLocation!.south!,
      'east': _currentLocation!.east!,
      'west': _currentLocation!.west!,
    };
  }
}

// ============================================================================
// MAP VIEW PROVIDER - Manages map viewport and navigation
// ============================================================================

class MapViewProvider extends ChangeNotifier {
  double _currentLatitude = 31.8969; // Modi'in, Israel
  double _currentLongitude = 35.0088;
  double _currentZoom = 13.0;

  double get latitude => _currentLatitude;
  double get longitude => _currentLongitude;
  double get zoom => _currentZoom;

  /// Update map center
  void updateCenter(double lat, double lon) {
    _currentLatitude = lat;
    _currentLongitude = lon;
    notifyListeners();
  }

  /// Update zoom level
  void setZoom(double z) {
    _currentZoom = z.clamp(3.0, 19.0);
    notifyListeners();
  }

  /// Zoom in
  void zoomIn() {
    setZoom(_currentZoom + 1);
  }

  /// Zoom out
  void zoomOut() {
    setZoom(_currentZoom - 1);
  }

  /// Animate to bounds
  void animateToBounds({
    required double north,
    required double south,
    required double east,
    required double west,
  }) {
    _currentLatitude = (north + south) / 2;
    _currentLongitude = (east + west) / 2;

    // Calculate appropriate zoom level based on bounds
    final latDiff = north - south;
    final lonDiff = east - west;
    final maxDiff = latDiff > lonDiff ? latDiff : lonDiff;

    // Simple zoom calculation (can be refined)
    if (maxDiff > 10) {
      _currentZoom = 8;
    } else if (maxDiff > 5) {
      _currentZoom = 10;
    } else if (maxDiff > 1) {
      _currentZoom = 12;
    } else {
      _currentZoom = 14;
    }

    notifyListeners();
  }

  /// Reset to default location (Modi'in, Israel)
  void resetToDefault() {
    _currentLatitude = 31.8969;
    _currentLongitude = 35.0088;
    _currentZoom = 13.0;
    notifyListeners();
  }
}
