// A sensor can work perfectly and still be wrong about the air: one next to a
// grill, a heater or in the sun reads far from everything around it. Each
// measure is compared with the nearest working sensors; a value far from their
// median is marked and kept out of the map colors and the Home value.

import 'dart:math' as math;

import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

/// How many of the nearest sensors are compared with, how far away they may
/// be, and how many are needed before anything can be called unusual.
const int kOutlierNeighbours = 5;
const double kOutlierRadiusMeters = 5000;
const int kOutlierMinNeighbours = 3;

/// How far from the neighbours' median a value must be. PM2.5 and PM10 must be
/// both this many µg/m³ and this share of the median away, so that neither
/// small numbers nor busy days set it off. AQI follows PM2.5.
const double kOutlierPm = 15;
const double kOutlierPmShare = 0.5;
const double kOutlierTemperature = 5;
const double kOutlierHumidity = 20;

bool _far(SensorParameter p, double value, double median) {
  final off = (value - median).abs();
  return switch (p) {
    SensorParameter.temperature => off > kOutlierTemperature,
    SensorParameter.humidity => off > kOutlierHumidity,
    _ => off > kOutlierPm && off > median * kOutlierPmShare,
  };
}

double _meters(Sensor a, Sensor b) {
  const perDegree = 111320.0;
  final dy = (a.latitude - b.latitude) * perDegree;
  final dx = (a.longitude - b.longitude) *
      perDegree *
      math.cos(a.latitude * math.pi / 180);
  return math.sqrt(dx * dx + dy * dy);
}

/// The same sensors, with each reading told which measures differ from the
/// sensors around it.
List<Sensor> markOutliers(List<Sensor> sensors) {
  final working = [
    for (final s in sensors)
      if (s.latestReading != null && !s.latestReading!.isUnhealthy) s,
  ];
  final found = <String, Set<SensorParameter>>{};
  for (final s in working) {
    final near = [
      for (final o in working)
        if (o.id != s.id) (sensor: o, meters: _meters(s, o)),
    ]..sort((a, b) => a.meters.compareTo(b.meters));
    for (final p in const [
      SensorParameter.pm25,
      SensorParameter.pm10,
      SensorParameter.temperature,
      SensorParameter.humidity,
    ]) {
      final value = s.latestReading!.valueFor(p);
      if (value == null) continue;
      final values = [
        for (final n in near)
          if (n.meters <= kOutlierRadiusMeters)
            ?n.sensor.latestReading!.valueFor(p),
      ].take(kOutlierNeighbours).toList()..sort();
      if (values.length < kOutlierMinNeighbours) continue;
      final m = values.length ~/ 2;
      final median =
          values.length.isOdd ? values[m] : (values[m - 1] + values[m]) / 2;
      if (!_far(p, value, median)) continue;
      found.putIfAbsent(s.id, () => {}).addAll([
        p,
        if (p == SensorParameter.pm25) SensorParameter.aqi,
      ]);
    }
  }
  return [
    for (final s in sensors)
      if (found[s.id] case final differs?)
        s.withReading(s.latestReading!.withDiffers(differs))
      else
        s,
  ];
}
