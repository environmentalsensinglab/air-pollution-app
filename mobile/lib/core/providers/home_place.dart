// The visitor's home place, saved on this device only (no account, never sent
// to the server). Either a point (from search, the device location read once,
// or a spot chosen on the map) or one followed sensor.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PlaceSource { location, search, map, sensor }

class HomePlace {
  final PlaceSource source;
  final double lat;
  final double lon;

  /// What the visitor sees: an address, "My location" or the sensor's name.
  final String label;

  /// Set when the place is one followed sensor.
  final String? sensorId;

  const HomePlace({
    required this.source,
    required this.lat,
    required this.lon,
    required this.label,
    this.sensorId,
  });

  bool get isSensor => sensorId != null;

  /// A device location is kept to 4 decimals (about 10 m): plenty for the
  /// nearest sensors, and less exact than what the browser gave.
  factory HomePlace.fromLocation(double lat, double lon, String label) => HomePlace(
        source: PlaceSource.location,
        lat: double.parse(lat.toStringAsFixed(4)),
        lon: double.parse(lon.toStringAsFixed(4)),
        label: label,
      );

  Map<String, Object?> toJson() => {
        'source': source.name,
        'lat': lat,
        'lon': lon,
        'label': label,
        if (sensorId != null) 'sensor_id': sensorId,
      };

  static HomePlace? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final source = PlaceSource.values.where((s) => s.name == raw['source']);
    final lat = raw['lat'], lon = raw['lon'], label = raw['label'];
    if (source.isEmpty || lat is! num || lon is! num || label is! String) return null;
    return HomePlace(
      source: source.first,
      lat: lat.toDouble(),
      lon: lon.toDouble(),
      label: label,
      sensorId: raw['sensor_id'] as String?,
    );
  }
}

class HomePlaceProvider extends ChangeNotifier {
  HomePlaceProvider(this._prefs) {
    try {
      _place = HomePlace.fromJson(jsonDecode(_prefs.getString(_key) ?? 'null'));
    } catch (_) {
      _place = null; // a damaged entry is the same as none
    }
    _skipped = _prefs.getBool(_skipKey) ?? false;
  }

  static const _key = 'home_place';
  static const _skipKey = 'home_place_skipped';
  final SharedPreferences _prefs;
  HomePlace? _place;
  bool _skipped = false;

  HomePlace? get place => _place;

  /// The visitor chose to see the whole area instead of a place.
  bool get skipped => _skipped;

  void save(HomePlace place) {
    _place = place;
    _skipped = false;
    _prefs.setString(_key, jsonEncode(place.toJson()));
    _prefs.remove(_skipKey);
    notifyListeners();
  }

  /// Forget the place (the privacy text promises this is one tap).
  void clear() {
    _place = null;
    _prefs.remove(_key);
    notifyListeners();
  }

  void skip() {
    _skipped = true;
    _prefs.setBool(_skipKey, true);
    notifyListeners();
  }
}
