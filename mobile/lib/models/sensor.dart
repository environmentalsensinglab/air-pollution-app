/// Sensor model - represents an air quality sensor from PurpleAir

import 'package:mobile/models/reading.dart';

class Sensor {
  final String id;
  final int providerSensorId;
  final String name;
  final double latitude;
  final double longitude;
  final bool isActive;
  final Reading? latestReading;

  /// Ids of the polling boxes this sensor is inside.
  final List<String> boxIds;

  Sensor({
    required this.id,
    required this.providerSensorId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.isActive,
    this.latestReading,
    this.boxIds = const [],
  });

  Sensor withReading(Reading reading) => Sensor(
        id: id,
        providerSensorId: providerSensorId,
        name: name,
        latitude: latitude,
        longitude: longitude,
        isActive: isActive,
        latestReading: reading,
        boxIds: boxIds,
      );

  // Factory constructor to create from JSON API response
  factory Sensor.fromJson(Map<String, dynamic> json) {
    return Sensor(
      id: json['id'] as String,
      providerSensorId: json['provider_sensor_id'] as int,
      name: json['name'] as String,
      latitude: (json['lat'] as num).toDouble(),
      longitude: (json['lon'] as num).toDouble(),
      isActive: json['is_active'] as bool? ?? true,
      boxIds: (json['box_ids'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      latestReading: json['latest_reading'] != null
          ? Reading.fromJson(json['latest_reading'] as Map<String, dynamic>)
          : null,
    );
  }

  // Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider_sensor_id': providerSensorId,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'is_active': isActive,
      'box_ids': boxIds,
      'latest_reading': latestReading?.toJson(),
    };
  }

  @override
  String toString() =>
      'Sensor(id: $id, name: $name, lat: $latitude, lon: $longitude, aqi: ${latestReading?.aqiValue})';
}
