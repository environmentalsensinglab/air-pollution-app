// Shared sensor detail bottom sheet — used by both the map screen (tapping a
// marker) and the sensor list screen (tapping a row), so both entry points
// show the same real detail view instead of one falling back to a SnackBar.

import 'package:flutter/material.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

Color hexToColor(String hexColor) {
  final h = hexColor.replaceFirst('#', '');
  if (h.length == 6) return Color(int.parse('FF$h', radix: 16));
  if (h.length == 8) return Color(int.parse(h, radix: 16));
  return Colors.grey;
}

/// Show the sensor detail bottom sheet. No-ops if the sensor has no reading.
void showSensorDetailSheet(BuildContext context, Sensor sensor) {
  final reading = sensor.latestReading;
  if (reading == null) return;
  final t = AppLocalizations.of(context);
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) {
      final color = hexToColor(reading.aqiColor);
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      '${reading.aqiValue}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sensor.name,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(reading.aqiCategory,
                          style: TextStyle(
                              color: color, fontWeight: FontWeight.w600)),
                      Text(t.updatedAgo(reading.timestamp),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                SensorHealthChip(reading: reading),
              ],
            ),
            const SizedBox(height: 16),
            // Headline PM2.5 is the latest real-time reading; the 10-minute
            // average (PurpleAir's default map averaging) sits beneath it.
            SensorDetailRow(
              'PM2.5',
              _abAvg(reading.pm25A, reading.pm25B, reading.pm25, 'µg/m³'),
            ),
            if (reading.pm25TenMin != null)
              SensorDetailRow(
                t.tenMinAverage,
                'AQI ${reading.aqi10Min ?? '-'} · PM2.5 ${reading.pm25TenMin!.toStringAsFixed(1)} µg/m³',
              ),
            if (reading.pm25Corrected != null)
              SensorDetailRow(
                'PM2.5 (EPA-corrected)',
                '${reading.pm25Corrected!.toStringAsFixed(1)} µg/m³ · diagnostic only',
              ),
            SensorDetailRow(
              'PM10',
              _abAvg(reading.pm10A, reading.pm10B, reading.pm10, 'µg/m³'),
            ),
            if (reading.temperatureCelsius != null)
              SensorDetailRow(
                t.temperature,
                _abAvg(reading.temperatureA, reading.temperatureB,
                    reading.temperatureCelsius, '°C'),
              ),
            if (reading.humidity != null)
              SensorDetailRow(
                t.humidity,
                _abAvg(reading.humidityA, reading.humidityB, reading.humidity,
                    '%'),
              ),
            SensorDetailRow(t.location,
                '${sensor.latitude.toStringAsFixed(4)}°N, ${sensor.longitude.toStringAsFixed(4)}°E'),
            if (reading.healthReason != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(reading.healthReason!,
                    style: const TextStyle(color: Colors.orange, fontSize: 12)),
              ),
          ],
        ),
      );
    },
  );
}

/// Format an "A / B (avg)" string, skipping missing channels.
String _abAvg(double? a, double? b, double? avg, String unit) {
  String f(double? v) => v == null ? '—' : v.toStringAsFixed(1);
  return 'A ${f(a)} / B ${f(b)}  ·  ${f(avg)} $unit';
}

class SensorHealthChip extends StatelessWidget {
  const SensorHealthChip({super.key, required this.reading});
  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final status = reading.healthStatus;
    if (status == 'ok') {
      return const Icon(Icons.check_circle, color: Colors.green, size: 20);
    }
    final color = status == 'offline'
        ? Colors.red
        : (status == 'stale' ? Colors.grey : Colors.orange);
    return Chip(
      label: Text(status, style: const TextStyle(fontSize: 11)),
      backgroundColor: color.withValues(alpha: 0.15),
      labelStyle: TextStyle(color: color),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

class SensorDetailRow extends StatelessWidget {
  const SensorDetailRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: Colors.grey)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
