import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/models/reading.dart';

void main() {
  test('AQI gradient hits the stop colors exactly', () {
    for (final stop in aqiStops) {
      expect(colorForParameter(SensorParameter.aqi, stop.v), stop.c);
    }
    // Past the ends the end color is kept.
    expect(colorForParameter(SensorParameter.aqi, -5), aqiStops.first.c);
    expect(colorForParameter(SensorParameter.aqi, 480), aqiStops.last.c);
  });

  test('AQI gradient blends between stops', () {
    final mid = colorForParameter(SensorParameter.aqi, 25);
    expect(mid, Color.lerp(aqiStops[0].c, aqiStops[1].c, 0.5));
  });

  test('temperature and humidity stops are exact', () {
    for (final stop in temperatureStops) {
      expect(colorForParameter(SensorParameter.temperature, stop.v), stop.c);
    }
    for (final stop in humidityStops) {
      expect(colorForParameter(SensorParameter.humidity, stop.v), stop.c);
    }
    expect(colorForParameter(SensorParameter.temperature, -30),
        temperatureStops.first.c);
    expect(colorForParameter(SensorParameter.humidity, 100),
        humidityStops.last.c);
  });

  test('PM2.5 and PM10 are colored through their AQI sub-index', () {
    expect(aqiFromPm25(9.0), closeTo(50, 0.001));
    expect(aqiFromPm25(35.4), closeTo(100, 0.001));
    expect(aqiFromPm25(225.4), closeTo(300, 0.001));
    expect(aqiFromPm10(54), closeTo(50, 0.001));
    expect(colorForParameter(SensorParameter.pm25, 9.0),
        colorForParameter(SensorParameter.aqi, 50));
    expect(colorForParameter(SensorParameter.pm10, 154),
        colorForParameter(SensorParameter.aqi, 100));
  });

  test('text color gives at least 4.5:1 contrast on every gradient color', () {
    for (final p in SensorParameter.values) {
      for (final stop in legendStopsFor(p)) {
        final bg = stop.c;
        expect(contrastRatio(bg, textColorOn(bg)), greaterThanOrEqualTo(4.5),
            reason: '$p at ${stop.v}');
      }
    }
    // The old failures: white on yellow, white on orange.
    expect(textColorOn(const Color(0xFFFFFF00)), isNot(const Color(0xFFFFFFFF)));
    expect(textColorOn(kInactiveGray), isNot(const Color(0xFFFFFFFF)));
  });
}
