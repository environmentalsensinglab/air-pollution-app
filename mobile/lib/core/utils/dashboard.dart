// The Home tab's numbers, computed on the device from data the app already
// has: the latest readings and the hourly averages of the nearest sensors.
//
// A home place that is a point gets the same blend as the map's colored
// surface (surface.dart): PM2.5 is blended and AQI is computed from the blend,
// so the Home tab and the map never disagree. The place itself is never sent
// to the server; only the ids of the nearest sensors are.

import 'dart:math' as math;

import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/core/utils/surface.dart';
import 'package:mobile/models/aggregate.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

/// Great-circle distance in meters.
double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180.0;
  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

/// The monitored area that contains the point, or null when we have no
/// sensors around it.
PollingBox? boxContaining(List<PollingBox> boxes, double lat, double lon) {
  for (final b in boxes) {
    if (lat >= b.south && lat <= b.north && lon >= b.west && lon <= b.east) return b;
  }
  return null;
}

/// A sensor and how far it is from the home place.
class NearbySensor {
  final Sensor sensor;
  final double meters;
  const NearbySensor(this.sensor, this.meters);
}

/// The [count] nearest sensors that have a reading, nearest first.
List<NearbySensor> nearestSensors(
  List<Sensor> sensors,
  double lat,
  double lon, {
  int count = 4,
}) {
  final list = [
    for (final s in sensors)
      if (s.latestReading != null)
        NearbySensor(s, distanceMeters(lat, lon, s.latitude, s.longitude)),
  ]..sort((a, b) => a.meters.compareTo(b.meters));
  return list.take(count).toList();
}

/// The air at the home place now.
class PlaceNow {
  final double pm25;
  final double? temperature;
  final double? humidity;

  /// How many sensors the values were blended from (1 for a sensor place).
  final int sensorCount;

  /// The oldest reading that went into the values.
  final DateTime updated;

  const PlaceNow({
    required this.pm25,
    this.temperature,
    this.humidity,
    required this.sensorCount,
    required this.updated,
  });

  int get aqi => aqiFromPm25(pm25).round();
}

/// The air now at a point, blended from the working sensors nearest to it
/// (the map's method). Null when no sensor nearby is working.
PlaceNow? estimateAtPoint(List<Sensor> sensors, double lat, double lon) {
  final working = [
    for (final s in sensors)
      if (s.latestReading != null &&
          !s.latestReading!.isUnhealthy &&
          !s.latestReading!.differs.contains(SensorParameter.pm25))
        s,
  ];
  if (working.isEmpty) return null;
  // Each measure leaves out the sensors that are off on that measure.
  List<SurfaceSample> samples(SensorParameter p) => [
        for (final s in sensors)
          if (s.latestReading != null &&
              !s.latestReading!.isUnhealthy &&
              !s.latestReading!.differs.contains(p) &&
              s.latestReading!.valueFor(p) != null)
            SurfaceSample(
                s.latitude, s.longitude, s.latestReading!.valueFor(p)!),
      ];
  final pm = interpolateAt(samples(SensorParameter.pm25), lat, lon);
  if (pm == null) return null;
  final used = working.length < kSurfaceNeighbours ? working.length : kSurfaceNeighbours;
  final near = nearestSensors(working, lat, lon, count: used);
  return PlaceNow(
    pm25: pm,
    temperature:
        interpolateAt(samples(SensorParameter.temperature), lat, lon),
    humidity: interpolateAt(samples(SensorParameter.humidity), lat, lon),
    sensorCount: used,
    updated: near
        .map((n) => n.sensor.latestReading!.timestamp)
        .reduce((a, b) => a.isBefore(b) ? a : b),
  );
}

/// The air now at one sensor. Null when its reading should not be read as
/// the current air (stale, unreliable or offline).
PlaceNow? estimateAtSensor(Sensor sensor) {
  final r = sensor.latestReading;
  if (r == null || r.isUnhealthy) return null;
  return PlaceNow(
    pm25: r.pm25,
    temperature: r.temperatureCelsius,
    humidity: r.humidity,
    sensorCount: 1,
    updated: r.timestamp,
  );
}

/// The sensors whose history the Home tab asks for: the one followed sensor,
/// or the ones the map blends at a point.
List<Sensor> sensorsForHistory(List<Sensor> sensors, double lat, double lon) =>
    nearestSensors(
      [
        for (final s in sensors)
          if (!(s.latestReading?.differs.contains(SensorParameter.pm25) ??
              false))
            s,
      ],
      lat,
      lon,
      count: kSurfaceNeighbours,
    )
        .map((n) => n.sensor)
        .toList();

/// Hourly PM2.5 at the place: start of each hour (UTC) -> value. For a point,
/// every hour is blended from the sensors that have a value for that hour;
/// without one ([lat] and [lon] null) it is the mean of the sensors.
Map<DateTime, double> hourlyAtPlace(
  AggregateResult result,
  Map<String, Sensor> sensorsById, {
  double? lat,
  double? lon,
}) {
  final byHour = <DateTime, List<SurfaceSample>>{};
  result.series.forEach((id, series) {
    final s = sensorsById[id];
    if (s == null) return;
    final pm = series.valuesFor(SensorParameter.pm25);
    for (var i = 0; i < series.length; i++) {
      final v = pm[i];
      if (v == null) continue;
      byHour.putIfAbsent(series.times[i], () => []).add(SurfaceSample(s.latitude, s.longitude, v));
    }
  });
  final out = <DateTime, double>{};
  byHour.forEach((hour, samples) {
    // No point (one followed sensor, or the whole area): the plain mean.
    final v = (lat == null || lon == null)
        ? samples.map((x) => x.value).reduce((a, b) => a + b) / samples.length
        : interpolateAt(samples, lat, lon);
    if (v != null) out[hour] = v;
  });
  return out;
}

/// The mean of PM2.5 values, as AQI. Null for no values.
int? aqiOfMean(Iterable<double> pm25) {
  if (pm25.isEmpty) return null;
  final mean = pm25.reduce((a, b) => a + b) / pm25.length;
  return aqiFromPm25(mean).round();
}

/// Today's hours so far, in local time: hour (0-23) -> PM2.5.
Map<int, double> todaySoFar(Map<DateTime, double> hourly, DateTime now) {
  final out = <int, double>{};
  hourly.forEach((t, v) {
    final local = t.toLocal();
    if (local.year == now.year && local.month == now.month && local.day == now.day) {
      out[local.hour] = v;
    }
  });
  return out;
}

/// One day's value for the chosen hour (null when no sensor reported).
class DayAtHour {
  final DateTime day; // local midnight
  final double? pm25;
  const DayAtHour(this.day, this.pm25);
  int? get aqi => pm25 == null ? null : aqiFromPm25(pm25!).round();
}

DateTime _midnight(DateTime t) => DateTime(t.year, t.month, t.day);

/// The value between [hour]:00 and [hour+1]:00 on each of the [days] days
/// before today (oldest first). Today is left out: its hour may not be over.
List<DayAtHour> hourOnPastDays(
  Map<DateTime, double> hourly,
  int hour,
  int days,
  DateTime now,
) {
  final byLocal = <DateTime, double>{};
  hourly.forEach((t, v) {
    final l = t.toLocal();
    byLocal[DateTime(l.year, l.month, l.day, l.hour)] = v;
  });
  final today = _midnight(now);
  return [
    for (var i = days; i >= 1; i--)
      () {
        final day = DateTime(today.year, today.month, today.day - i);
        return DayAtHour(day, byLocal[DateTime(day.year, day.month, day.day, hour)]);
      }(),
  ];
}

/// Robust z-score cut-off (Iglewicz and Hoaglin): a day further than this
/// from the median, in units of the scaled median absolute deviation, is
/// "unusual".
const double kUnusualZ = 3.5;

/// The fewest days with data before a day can be called unusual.
const int kUnusualMinDays = 4;

/// The index in [values] of the one day that stands out from the others, or
/// null. Uses the median and the median absolute deviation, which a single
/// smoky day can't drag along the way it drags a mean. Differences under
/// 1 µg/m³ are never called unusual.
int? unusualDay(List<double?> values) {
  final present = [for (final v in values) ?v];
  if (present.length < kUnusualMinDays) return null;
  double median(List<double> xs) {
    final s = [...xs]..sort();
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
  }

  final med = median(present);
  final mad = math.max(median([for (final v in present) (v - med).abs()]), 1.0);
  int? worst;
  var worstZ = kUnusualZ;
  for (var i = 0; i < values.length; i++) {
    final v = values[i];
    if (v == null) continue;
    final z = 0.6745 * (v - med).abs() / mad;
    if (z > worstZ) {
      worstZ = z;
      worst = i;
    }
  }
  return worst;
}

/// The air now across a whole area: the mean PM2.5 of its working sensors.
PlaceNow? estimateForArea(List<Sensor> sensors) {
  final working = [
    for (final s in sensors)
      if (s.latestReading != null && !s.latestReading!.isUnhealthy) s.latestReading!,
  ];
  if (working.isEmpty) return null;
  double? mean(SensorParameter p) {
    final xs = [
      for (final r in working)
        if (!r.differs.contains(p)) ?r.valueFor(p),
    ];
    return xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;
  }

  return PlaceNow(
    // A median-based mark can never cover every sensor, so there is a value.
    pm25: mean(SensorParameter.pm25)!,
    temperature: mean(SensorParameter.temperature),
    humidity: mean(SensorParameter.humidity),
    sensorCount: working
        .where((r) => !r.differs.contains(SensorParameter.pm25))
        .length,
    updated: working.map((r) => r.timestamp).reduce((a, b) => a.isBefore(b) ? a : b),
  );
}

/// The AQI category (its English name, as the server sends it) for a value.
String aqiCategoryOf(int aqi) {
  if (aqi <= 50) return 'Good';
  if (aqi <= 100) return 'Moderate';
  if (aqi <= 150) return 'Unhealthy for Sensitive Groups';
  if (aqi <= 200) return 'Unhealthy';
  if (aqi <= 300) return 'Very Unhealthy';
  return 'Hazardous';
}
