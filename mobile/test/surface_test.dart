import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/core/utils/surface.dart';
import 'package:mobile/models/reading.dart';

void main() {
  const box = SurfaceBox(south: 31.86, north: 31.94, west: 34.97, east: 35.06);

  test('interpolation returns a sensor value exactly at the sensor', () {
    final samples = [
      const SurfaceSample(31.90, 35.00, 10),
      const SurfaceSample(31.91, 35.02, 50),
      const SurfaceSample(31.88, 35.03, 90),
    ];
    expect(interpolateAt(samples, 31.91, 35.02), 50);
    expect(interpolateAt([samples.first], 31.0, 35.0), 10);
    expect(interpolateAt(const [], 31.9, 35.0), isNull);
  });

  test('interpolation stays within the range of the sensor values', () {
    final samples = [
      for (int i = 0; i < 12; i++)
        SurfaceSample(31.87 + i * 0.005, 34.98 + (i % 4) * 0.02, 5.0 + i * 3),
    ];
    for (double lat = 31.86; lat <= 31.94; lat += 0.01) {
      for (double lon = 34.97; lon <= 35.06; lon += 0.01) {
        final v = interpolateAt(samples, lat, lon)!;
        expect(v, inInclusiveRange(5.0, 38.0));
      }
    }
  });

  test('only the 5 nearest sensors matter: a far sensor changes nothing', () {
    final near = [
      for (int i = 0; i < 6; i++)
        SurfaceSample(31.90 + i * 0.002, 35.00 + i * 0.002, 20.0 + i),
    ];
    final withFar = [...near, const SurfaceSample(31.60, 35.50, 999)];
    expect(interpolateAt(withFar, 31.901, 35.001),
        closeTo(interpolateAt(near, 31.901, 35.001)!, 1e-9));
  });

  test('surface is smooth: neighbouring pixels differ only slightly', () {
    final samples = [
      const SurfaceSample(31.88, 34.99, 5),
      const SurfaceSample(31.90, 35.02, 30),
      const SurfaceSample(31.92, 35.00, 12),
      const SurfaceSample(31.89, 35.05, 45),
      const SurfaceSample(31.87, 35.03, 20),
      const SurfaceSample(31.93, 35.04, 8),
      const SurfaceSample(31.91, 34.98, 25),
    ];
    var maxStep = 0.0;
    double? prev;
    for (double lon = 34.97; lon <= 35.06; lon += 0.0005) {
      final v = interpolateAt(samples, 31.90, lon)!;
      if (prev != null) maxStep = maxStep < (v - prev).abs() ? (v - prev).abs() : maxStep;
      prev = v;
    }
    expect(maxStep, lessThan(1.5)); // no jumps where the nearest set changes
  });

  test('rasterized surface is opaque everywhere and sized to the box', () {
    // Modiin's box is slightly wider than tall in Web Mercator.
    const modiin = SurfaceBox(
        south: 31.866191, north: 31.934687, west: 34.970291, east: 35.056475);
    final size = surfaceImageSize(modiin);
    expect(size.width, 160);
    expect(size.height, inInclusiveRange(140, 155));
    final px = rasterizeSurface(
      box: modiin,
      samples: const [
        SurfaceSample(31.88, 34.99, 5),
        SurfaceSample(31.92, 35.04, 30),
      ],
      parameter: SensorParameter.aqi,
      width: size.width,
      height: size.height,
    );
    expect(px.length, size.width * size.height * 4);
    for (int i = 3; i < px.length; i += 4) {
      expect(px[i], 255);
    }
  });

  test('AQI surface colors through PM2.5, so a blend is a real AQI', () {
    expect(colorForSurfaceValue(SensorParameter.aqi, 9.0),
        colorForParameter(SensorParameter.aqi, 50));
    expect(colorForSurfaceValue(SensorParameter.temperature, 20),
        colorForParameter(SensorParameter.temperature, 20));
  });
}
