// Averaged history for one or more sensors, as returned by
// GET /readings/aggregate (column arrays per sensor).

import 'package:mobile/models/reading.dart';

class AggregateSeries {
  final List<DateTime> times; // start of each bucket, UTC
  final Map<String, List<double?>> columns;
  final List<int> counts; // readings averaged into each bucket

  const AggregateSeries(this.times, this.columns, this.counts);

  /// Server field name for each parameter shown in the app.
  static String fieldFor(SensorParameter p) {
    switch (p) {
      case SensorParameter.aqi:
        return 'aqi';
      case SensorParameter.pm25:
        return 'pm2_5';
      case SensorParameter.pm10:
        return 'pm10_0';
      case SensorParameter.temperature:
        return 'temperature_c';
      case SensorParameter.humidity:
        return 'humidity';
    }
  }

  List<double?> valuesFor(SensorParameter p) =>
      columns[fieldFor(p)] ?? List<double?>.filled(times.length, null);

  int get length => times.length;
}

class AggregateResult {
  final String bucket; // the averaging the server used
  final Map<String, AggregateSeries> series; // sensor id -> series

  const AggregateResult(this.bucket, this.series);

  factory AggregateResult.fromJson(Map<String, dynamic> json) {
    final series = <String, AggregateSeries>{};
    (json['series'] as Map<String, dynamic>).forEach((id, raw) {
      final cols = raw as Map<String, dynamic>;
      final times = (cols['t'] as List<dynamic>)
          .map((e) => DateTime.parse(e as String).toUtc())
          .toList();
      final columns = <String, List<double?>>{};
      cols.forEach((key, value) {
        if (key == 't' || key == 'n') return;
        columns[key] = (value as List<dynamic>)
            .map((e) => e == null ? null : (e as num).toDouble())
            .toList();
      });
      final counts = (cols['n'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList();
      series[id] = AggregateSeries(times, columns, counts);
    });
    return AggregateResult(json['bucket'] as String, series);
  }
}
