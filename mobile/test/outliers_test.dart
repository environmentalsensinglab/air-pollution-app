import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/dashboard.dart';
import 'package:mobile/core/utils/outliers.dart';
import 'package:mobile/core/utils/surface.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

/// Sensor [i], about 100 m east of the one before it.
Sensor _sensor(
  int i, {
  double pm25 = 26,
  double temperature = 20,
  String health = 'ok',
}) =>
    Sensor(
      id: 's$i',
      providerSensorId: i,
      name: 'S$i',
      latitude: 31.9,
      longitude: 35.0 + i * 0.001,
      isActive: true,
      latestReading: Reading(
        id: 'r$i',
        sensorId: 's$i',
        timestamp: DateTime.now(),
        pm25: pm25,
        temperatureCelsius: temperature,
        aqiValue: 0,
        aqiCategory: 'Good',
        aqiColor: '#00e400',
        healthStatus: health,
      ),
    );

Set<SensorParameter> _differs(List<Sensor> s, int i) =>
    markOutliers(s)[i].latestReading!.differs;

void main() {
  // AQI 160 is about 68 µg/m³, AQI 80 about 26.
  test('a sensor far above its neighbours is marked for PM2.5 and AQI', () {
    final sensors = [_sensor(0, pm25: 68), for (var i = 1; i < 5; i++) _sensor(i)];
    expect(_differs(sensors, 0), {SensorParameter.pm25, SensorParameter.aqi});
    expect(_differs(sensors, 1), isEmpty);
  });

  test('each measure is judged on its own', () {
    final sensors = [
      _sensor(0, temperature: 29),
      for (var i = 1; i < 5; i++) _sensor(i),
    ];
    expect(_differs(sensors, 0), {SensorParameter.temperature});
  });

  test('ordinary differences are left alone', () {
    // 14 µg/m³ apart, and 30 % apart on a smoky day.
    for (final (mine, others) in [(19.0, 5.0), (130.0, 100.0)]) {
      final sensors = [
        _sensor(0, pm25: mine),
        for (var i = 1; i < 5; i++) _sensor(i, pm25: others),
      ];
      expect(_differs(sensors, 0), isEmpty);
    }
  });

  test('too few working neighbours means no judgement', () {
    final sensors = [
      _sensor(0, pm25: 90),
      _sensor(1),
      _sensor(2),
      _sensor(3, health: 'stale'),
    ];
    expect(_differs(sensors, 0), isEmpty);
  });

  test('a marked value stays out of the map colors and the Home value', () {
    final sensors = markOutliers([
      _sensor(0, pm25: 68),
      for (var i = 1; i < 5; i++) _sensor(i),
    ]);
    final off = sensors.first.latestReading!;
    expect(surfaceValueOf(off, SensorParameter.aqi), isNull);
    expect(surfaceValueOf(off, SensorParameter.temperature), 20);
    final here = estimateAtPoint(sensors, 31.9, 35.0)!;
    expect(here.pm25, closeTo(26, 0.01));
    expect(estimateForArea(sensors)!.pm25, closeTo(26, 0.01));
  });
}
