/// State Management using Provider

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile/core/utils/document_language.dart';
import 'package:mobile/core/utils/outliers.dart';
import 'package:mobile/models/place_suggestion.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/location_bounds.dart';
import 'package:mobile/core/services/api_client.dart';

// ============================================================================
// LOCALE PROVIDER - App language (English / Hebrew) with RTL handled by Flutter
// ============================================================================

class LocaleProvider extends ChangeNotifier {
  /// Starts from the user's saved choice; otherwise Hebrew if the device or
  /// browser language is Hebrew, else English.
  LocaleProvider(this._prefs, {required Locale deviceLocale})
      : _locale = Locale(_prefs.getString(_key) ??
            (const {'he', 'iw'}.contains(deviceLocale.languageCode) ? 'he' : 'en')) {
    setDocumentLanguage(_locale.languageCode);
  }

  static const _key = 'locale';
  final SharedPreferences _prefs;
  Locale _locale;
  Locale get locale => _locale;

  void setLocale(Locale locale) {
    if (locale == _locale) return;
    _locale = locale;
    _prefs.setString(_key, locale.languageCode);
    setDocumentLanguage(locale.languageCode);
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
  SensorProvider({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  List<Sensor> _sensors = [];
  List<PollingBox>? _boxes;
  DateTime? _boxesFetchedAt;

  /// The areas change only when an admin edits them, so they are asked for
  /// on the first load and then at most this often (not with every refresh).
  static const boxesMaxAge = Duration(minutes: 30);
  bool _isLoading = false;
  String? _error;
  DateTime? _lastUpdated;
  Future<void>? _inFlight;

  List<Sensor> get sensors => _sensors;

  /// The monitored areas. Until the server has answered once, the built-in
  /// default area is used so the map is never blank.
  List<PollingBox> get boxes => _boxes ?? PollingBox.fallback;

  /// True only while loading with nothing to show yet. Background refreshes
  /// keep the current data on screen instead of blanking it behind a spinner.
  bool get isLoading => _isLoading;

  /// Last refresh error; existing data is kept on screen when this is set.
  String? get error => _error;

  /// When the sensor list was last successfully refreshed.
  DateTime? get lastUpdated => _lastUpdated;

  /// Fetch latest readings for all sensors. Concurrent calls (e.g. a poll
  /// tick during a manual refresh) share the same request.
  Future<void> fetchLatestReadings() {
    return _inFlight ??= _fetchLatest().whenComplete(() => _inFlight = null);
  }

  Future<void> _fetchLatest() async {
    if (_sensors.isEmpty) {
      _isLoading = true;
      notifyListeners();
    }
    try {
      _sensors = markOutliers(await _apiClient.fetchLatestReadings());
      // Boxes change rarely; a failure here must not hide fresh readings.
      final fetchedAt = _boxesFetchedAt;
      if (fetchedAt == null || DateTime.now().difference(fetchedAt) > boxesMaxAge) {
        try {
          _boxes = await _apiClient.fetchBoxes();
          _boxesFetchedAt = DateTime.now();
        } catch (_) {}
      }
      _lastUpdated = DateTime.now();
      _error = null;
    } catch (e) {
      _error = e.toString();
    }
    _isLoading = false;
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

enum SearchError { notFound, failed }

class LocationSearchProvider extends ChangeNotifier {
  LocationBounds? _currentLocation;
  String _searchQuery = '';
  bool _isSearching = false;
  SearchError? _searchError;
  final List<SearchedPin> _pins = [];

  LocationBounds? get currentLocation => _currentLocation;
  String get searchQuery => _searchQuery;
  bool get isSearching => _isSearching;

  /// Why the last search failed; the UI turns this into a localized message.
  SearchError? get searchError => _searchError;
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

  /// The search box started asking the server for suggestions.
  void beginSearch() {
    _isSearching = true;
    _searchError = null;
    notifyListeners();
  }

  /// The suggestions arrived (or failed with [error]).
  void endSearch({SearchError? error}) {
    _isSearching = false;
    _searchError = error;
    notifyListeners();
  }

  /// The user picked [place]: remember it, drop a pin on it.
  void selectSuggestion(PlaceSuggestion place) {
    _searchQuery = place.name;
    _searchError = null;
    _isSearching = false;
    _currentLocation = LocationBounds(
      query: place.name,
      displayName: place.label,
      latitude: place.lat,
      longitude: place.lon,
      // LocationBounds order: [south, north, west, east]
      bounds: place.hasBounds
          ? [place.south!, place.north!, place.west!, place.east!]
          : null,
    );
    addPin(SearchedPin(place.lat, place.lon, place.label));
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
