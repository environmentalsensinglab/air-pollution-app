// Interpolated color surface for the map.
//
// Every pixel of the polling box gets a value blended from the 5 nearest
// working sensors, with distance weights that fall smoothly to zero at the
// 6th-nearest sensor (modified Shepard), so the surface has no seams or
// bullseyes where the set of nearest sensors changes. AQI is interpolated as
// PM2.5 and converted afterwards, so a blend of two sensors is a real AQI.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/models/reading.dart';

/// A rectangle on the map (a polling box).
class SurfaceBox {
  final double south, north, west, east;
  const SurfaceBox({
    required this.south,
    required this.north,
    required this.west,
    required this.east,
  });
}

/// One working sensor's value at a point.
class SurfaceSample {
  final double lat, lon, value;
  const SurfaceSample(this.lat, this.lon, this.value);
}

/// How many nearest sensors take part in each pixel.
const int kSurfaceNeighbours = 5;

const double _metersPerDegLat = 111320.0;

/// The value a reading contributes to the surface for [parameter]. AQI is
/// interpolated as PM2.5 (see [colorForSurfaceValue]).
double? surfaceValueOf(Reading r, SensorParameter parameter) {
  if (r.isUnhealthy || r.differs.contains(parameter)) return null;
  return parameter == SensorParameter.aqi ? r.pm25 : r.valueFor(parameter);
}

/// Color of an interpolated [value] (as returned by [surfaceValueOf]).
Color colorForSurfaceValue(SensorParameter parameter, double value) =>
    parameter == SensorParameter.aqi
        ? colorForParameter(SensorParameter.pm25, value)
        : colorForParameter(parameter, value);

/// Modified-Shepard blend of the [k] nearest [samples] at ([lat], [lon]).
/// Returns null when there are no samples.
double? interpolateAt(
  List<SurfaceSample> samples,
  double lat,
  double lon, {
  int k = kSurfaceNeighbours,
}) {
  if (samples.isEmpty) return null;
  if (samples.length == 1) return samples.first.value;

  final metersPerDegLon = _metersPerDegLat * math.cos(lat * math.pi / 180.0);
  final dist = <double>[];
  for (final s in samples) {
    final dy = (lat - s.lat) * _metersPerDegLat;
    final dx = (lon - s.lon) * metersPerDegLon;
    dist.add(math.sqrt(dx * dx + dy * dy));
  }
  final order = List<int>.generate(samples.length, (i) => i)
    ..sort((a, b) => dist[a].compareTo(dist[b]));

  if (dist[order.first] < 1.0) return samples[order.first].value;

  final used = math.min(k, samples.length);
  // Radius where the weights reach zero: the (k+1)-th nearest sensor, or a bit
  // beyond the farthest one when there are not that many sensors.
  final radius = samples.length > k
      ? dist[order[k]]
      : dist[order[used - 1]] * 1.25;

  double sumW = 0, sumWV = 0;
  for (int i = 0; i < used; i++) {
    final d = dist[order[i]];
    final f = 1.0 / d - 1.0 / radius;
    final w = f > 0 ? f * f : 0.0;
    sumW += w;
    sumWV += w * samples[order[i]].value;
  }
  if (sumW <= 0) {
    double mean = 0;
    for (int i = 0; i < used; i++) {
      mean += samples[order[i]].value;
    }
    return mean / used;
  }
  return sumWV / sumW;
}

double _mercatorY(double latDeg) {
  final r = latDeg * math.pi / 180.0;
  return math.log(math.tan(math.pi / 4 + r / 2));
}

double _latFromMercatorY(double y) =>
    (2 * math.atan(math.exp(y)) - math.pi / 2) * 180.0 / math.pi;

/// Pixel size (width, height) for a surface image whose longest side is
/// [longSide], matching the box's shape in Web Mercator.
({int width, int height}) surfaceImageSize(SurfaceBox box, {int longSide = 160}) {
  final w = (box.east - box.west) * math.pi / 180.0;
  final h = _mercatorY(box.north) - _mercatorY(box.south);
  final aspect = h <= 0 ? 1.0 : w / h;
  if (aspect >= 1) {
    return (width: longSide, height: math.max(2, (longSide / aspect).round()));
  }
  return (width: math.max(2, (longSide * aspect).round()), height: longSide);
}

/// Premultiplied RGBA pixels covering [box]. Rows are evenly spaced in Mercator
/// y so the image lines up when it is stretched over the projected box. The
/// outermost [featherPx] pixels fade to transparent, so the surface has soft
/// edges instead of a hard border and nothing is colored outside the box.
Uint8List rasterizeSurface({
  required SurfaceBox box,
  required List<SurfaceSample> samples,
  required SensorParameter parameter,
  required int width,
  required int height,
  int featherPx = 24,
}) {
  final out = Uint8List(width * height * 4);
  if (samples.isEmpty) return out;
  final yNorth = _mercatorY(box.north);
  final ySouth = _mercatorY(box.south);
  for (int row = 0; row < height; row++) {
    final lat = _latFromMercatorY(yNorth + (row + 0.5) / height * (ySouth - yNorth));
    for (int col = 0; col < width; col++) {
      final lon = box.west + (col + 0.5) / width * (box.east - box.west);
      final v = interpolateAt(samples, lat, lon);
      if (v == null) continue;
      final c = colorForSurfaceValue(parameter, v);
      final i = (row * width + col) * 4;
      final a = _edgeAlpha(col, row, width, height, featherPx);
      out[i] = (c.r * 255 * a).round();
      out[i + 1] = (c.g * 255 * a).round();
      out[i + 2] = (c.b * 255 * a).round();
      out[i + 3] = (255 * a).round();
    }
  }
  return out;
}

/// 0..1 opacity of a pixel: 1 inside, easing to 0 over [feather] pixels at the
/// outer edge (smoothstep, so the fade has no visible start or end line).
double _edgeAlpha(int col, int row, int width, int height, int feather) {
  if (feather <= 0) return 1.0;
  final d = math.min(
    math.min(col + 0.5, width - col - 0.5),
    math.min(row + 0.5, height - row - 0.5),
  );
  final t = (d / feather).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}
