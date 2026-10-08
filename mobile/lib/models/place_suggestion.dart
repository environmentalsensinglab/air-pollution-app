// One place suggestion from the search box (a city, an area or a street).

enum PlaceKind { city, area, street, other }

class PlaceSuggestion {
  final String id;
  final String name;
  final String context; // e.g. "Tel Aviv" for a street, "" for a city
  final PlaceKind kind;
  final double lat;
  final double lon;
  final double? west;
  final double? south;
  final double? east;
  final double? north;

  const PlaceSuggestion({
    required this.id,
    required this.name,
    required this.context,
    required this.kind,
    required this.lat,
    required this.lon,
    this.west,
    this.south,
    this.east,
    this.north,
  });

  factory PlaceSuggestion.fromJson(Map<String, dynamic> json) {
    final bbox = (json['bbox'] as List<dynamic>?)
        ?.map((e) => (e as num).toDouble())
        .toList();
    final hasBox = bbox != null && bbox.length == 4;
    return PlaceSuggestion(
      id: json['id'] as String? ?? '${json['name']}',
      name: json['name'] as String,
      context: json['context'] as String? ?? '',
      kind: switch (json['type']) {
        'city' => PlaceKind.city,
        'area' => PlaceKind.area,
        'street' => PlaceKind.street,
        _ => PlaceKind.other,
      },
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
      west: hasBox ? bbox[0] : null,
      south: hasBox ? bbox[1] : null,
      east: hasBox ? bbox[2] : null,
      north: hasBox ? bbox[3] : null,
    );
  }

  bool get hasBounds =>
      west != null && south != null && east != null && north != null;

  /// "Herzl, Ramat Gan" or just "Eilat".
  String get label => context.isEmpty ? name : '$name, $context';
}
