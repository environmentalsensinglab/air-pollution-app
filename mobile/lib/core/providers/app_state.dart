/// State Management using Provider

import 'package:flutter/widgets.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/location_bounds.dart';
import 'package:mobile/core/services/api_client.dart';

// ============================================================================
// LOCALE PROVIDER - App language (English / Hebrew) with RTL handled by Flutter
// ============================================================================

class LocaleProvider extends ChangeNotifier {
  Locale _locale = const Locale('en');
  Locale get locale => _locale;

  void setLocale(Locale locale) {
    if (locale == _locale) return;
    _locale = locale;
    notifyListeners();
  }

  void toggle() {
    setLocale(_locale.languageCode == 'he'
        ? const Locale('en')
        : const Locale('he'));
  }
}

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

/// A location the user searched for, kept so we can drop a pin on the map.
class SearchedPin {
  final double lat;
  final double lon;
  final String label;
  const SearchedPin(this.lat, this.lon, this.label);
}

class LocationSearchProvider extends ChangeNotifier {
  final ApiClient _apiClient = ApiClient();

  LocationBounds? _currentLocation;
  String _searchQuery = '';
  bool _isSearching = false;
  String? _searchError;
  final List<SearchedPin> _pins = [];

  LocationBounds? get currentLocation => _currentLocation;
  String get searchQuery => _searchQuery;
  bool get isSearching => _isSearching;
  String? get searchError => _searchError;
  List<SearchedPin> get pins => List.unmodifiable(_pins);

  /// Drop a pin for a searched location (keeps the most recent 10).
  void addPin(SearchedPin pin) {
    _pins.add(pin);
    if (_pins.length > 10) _pins.removeAt(0);
    notifyListeners();
  }

  void clearPins() {
    _pins.clear();
    notifyListeners();
  }

  /// Search for a location by name. [nearLat]/[nearLon] = current map center,
  /// used to bias results toward what the user is viewing.
  Future<void> searchLocation(String query,
      {double? nearLat, double? nearLon}) async {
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
      _currentLocation = await _apiClient.searchLocation(
        query,
        nearLat: nearLat,
        nearLon: nearLon,
      );
      _isSearching = false;
      final loc = _currentLocation;
      if (loc != null) {
        addPin(SearchedPin(loc.latitude, loc.longitude, loc.displayName));
      }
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

  // Which parameter the map colors sensors/heatmap by.
  SensorParameter _selectedParameter = SensorParameter.aqi;

  // Bumped only when the VIEWPORT should move (search/recenter/zoom buttons).
  // The map listener moves the camera only when this changes, so non-viewport
  // updates (like changing the coloring parameter) don't yank the user back.
  int _moveSeq = 0;

  double get latitude => _currentLatitude;
  double get longitude => _currentLongitude;
  double get zoom => _currentZoom;
  SensorParameter get selectedParameter => _selectedParameter;
  int get moveSeq => _moveSeq;

  /// Change the coloring parameter (AQI, PM2.5, PM10, temperature, humidity).
  /// Does NOT bump moveSeq, so the map stays where the user left it.
  void setParameter(SensorParameter p) {
    if (p == _selectedParameter) return;
    _selectedParameter = p;
    notifyListeners();
  }

  /// Update map center
  void updateCenter(double lat, double lon) {
    _currentLatitude = lat;
    _currentLongitude = lon;
    _moveSeq++;
    notifyListeners();
  }

  /// Update zoom level
  void setZoom(double z) {
    _currentZoom = z.clamp(3.0, 19.0);
    _moveSeq++;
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

    // Calculate appropriate zoom level based on bounds. Finer tiers so a
    // street-sized bounding box zooms in to street level (~16-17) instead of
    // stopping at neighborhood zoom.
    final latDiff = (north - south).abs();
    final lonDiff = (east - west).abs();
    final maxDiff = latDiff > lonDiff ? latDiff : lonDiff;

    if (maxDiff > 10) {
      _currentZoom = 8;
    } else if (maxDiff > 5) {
      _currentZoom = 10;
    } else if (maxDiff > 1) {
      _currentZoom = 12;
    } else if (maxDiff > 0.1) {
      _currentZoom = 13;
    } else if (maxDiff > 0.03) {
      _currentZoom = 15;
    } else if (maxDiff > 0.008) {
      _currentZoom = 16;
    } else {
      _currentZoom = 17; // street-sized bbox
    }

    _moveSeq++;
    notifyListeners();
  }

  /// Reset to default location (Modi'in, Israel)
  void resetToDefault() {
    _currentLatitude = 31.8969;
    _currentLongitude = 35.0088;
    _currentZoom = 13.0;
    _moveSeq++;
    notifyListeners();
  }
}
