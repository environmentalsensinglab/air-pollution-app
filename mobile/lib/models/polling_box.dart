// A named monitored area: the rectangle the backend polls PurpleAir for.

import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/utils/surface.dart';

class PollingBox {
  final String id;
  final String name;
  final double north;
  final double south;
  final double east;
  final double west;

  const PollingBox({
    required this.id,
    required this.name,
    required this.north,
    required this.south,
    required this.east,
    required this.west,
  });

  factory PollingBox.fromJson(Map<String, dynamic> json) => PollingBox(
        id: json['id'] as String,
        name: json['name'] as String,
        north: (json['north'] as num).toDouble(),
        south: (json['south'] as num).toDouble(),
        east: (json['east'] as num).toDouble(),
        west: (json['west'] as num).toDouble(),
      );

  SurfaceBox toSurfaceBox() =>
      SurfaceBox(south: south, north: north, west: west, east: east);

  /// Used only until the server has answered once.
  static const List<PollingBox> fallback = [
    PollingBox(
      id: 'default',
      name: 'Modiin',
      north: AppConstants.boxNorth,
      south: AppConstants.boxSouth,
      east: AppConstants.boxEast,
      west: AppConstants.boxWest,
    ),
  ];
}
