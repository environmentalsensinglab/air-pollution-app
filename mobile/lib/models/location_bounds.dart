/// LocationBounds model - represents geographic bounds for a location

class LocationBounds {
  final String query;
  final String displayName;
  final double latitude;
  final double longitude;
  final List<double>?
  bounds; // [min_lon, min_lat, max_lon, max_lat] from Nominatim

  LocationBounds({
    required this.query,
    required this.displayName,
    required this.latitude,
    required this.longitude,
    this.bounds,
  });

  // Get the bounding box coordinates
  double? get north => bounds != null && bounds!.length > 3 ? bounds![3] : null;
  double? get south => bounds != null && bounds!.length > 1 ? bounds![1] : null;
  double? get east => bounds != null && bounds!.length > 2 ? bounds![2] : null;
  double? get west => bounds != null ? bounds![0] : null;

  // Factory constructor from API response
  factory LocationBounds.fromJson(Map<String, dynamic> json) {
    final boundsRaw = json['bounds'];
    List<double>? bounds;

    if (boundsRaw != null && boundsRaw is List) {
      bounds = boundsRaw.map((e) => (e as num).toDouble()).toList();
    }

    return LocationBounds(
      query: json['query'] as String,
      displayName: json['display_name'] as String,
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
