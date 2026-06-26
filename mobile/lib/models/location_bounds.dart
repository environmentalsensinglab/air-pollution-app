/// LocationBounds model - represents geographic bounds for a location

class LocationBounds {
  final String query;
  final String displayName;
  final double latitude;
  final double longitude;
  // Nominatim boundingbox order: [min_lat, max_lat, min_lon, max_lon].
  final List<double>? bounds;

  LocationBounds({
    required this.query,
    required this.displayName,
    required this.latitude,
    required this.longitude,
    this.bounds,
  });

  // Map the Nominatim boundingbox order to compass directions.
  double? get south => bounds != null && bounds!.isNotEmpty ? bounds![0] : null;
  double? get north => bounds != null && bounds!.length > 1 ? bounds![1] : null;
  double? get west => bounds != null && bounds!.length > 2 ? bounds![2] : null;
  double? get east => bounds != null && bounds!.length > 3 ? bounds![3] : null;

  // Factory constructor from API response
  factory LocationBounds.fromJson(Map<String, dynamic> json) {
    final boundsRaw = json['bounds'];
    List<double>? bounds;

    if (boundsRaw is List) {
      // Nominatim returns boundingbox values as strings; be tolerant.
      bounds = boundsRaw
          .map((e) => e is num ? e.toDouble() : double.parse(e.toString()))
          .toList();
    }

    return LocationBounds(
      query: json['query'] as String,
      displayName: json['display_name'] as String? ?? '',
      latitude: (json['lat'] as num).toDouble(),
      longitude: (json['lon'] as num).toDouble(),
      bounds: bounds,
    );
  }

  // Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'query': query,
      'display_name': displayName,
      'lat': latitude,
      'lon': longitude,
      'bounds': bounds,
    };
  }

  @override
  String toString() =>
      'LocationBounds(query: $query, lat: $latitude, lon: $longitude)';
}
