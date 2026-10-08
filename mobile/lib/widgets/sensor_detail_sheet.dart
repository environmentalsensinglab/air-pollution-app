// Shared sensor detail bottom sheet — used by both the map screen (tapping a
// marker) and the sensor list screen (tapping a row), so both entry points
// show the same real detail view instead of one falling back to a SnackBar.

import 'package:flutter/material.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/widgets/sensor_status.dart';

/// Show the sensor detail bottom sheet. No-ops if the sensor has no reading.
void showSensorDetailSheet(BuildContext context, Sensor sensor) {
  final reading = sensor.latestReading;
  if (reading == null) return;
  final t = AppLocalizations.of(context);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AqiBadge(reading: reading),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sensor.name,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      CategoryPill(reading: reading),
                      const SizedBox(height: 4),
                      Text(t.updatedAgo(reading.timestamp),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            // Status directly under the header: bold title, reason beneath.
            StatusBlock(reading: reading),
            const SizedBox(height: 16),
            // Headline PM2.5 is the latest real-time reading; the 10-minute
            // average (PurpleAir's default map averaging) sits beneath it.
            SensorDetailRow(
              'PM2.5',
              ltr(_abAvg(reading.pm25A, reading.pm25B, reading.pm25, 'µg/m³')),
            ),
            if (reading.pm25TenMin != null)
              SensorDetailRow(
                t.tenMinAverage,
                ltr('AQI ${reading.aqi10Min ?? '-'} · PM2.5 ${reading.pm25TenMin!.toStringAsFixed(1)} µg/m³'),
              ),
            if (reading.pm25Corrected != null)
              SensorDetailRow(
                t.epaCorrected,
                ltr('${reading.pm25Corrected!.toStringAsFixed(1)} µg/m³'),
              ),
            SensorDetailRow(
              'PM10',
              ltr(_abAvg(reading.pm10A, reading.pm10B, reading.pm10, 'µg/m³')),
            ),
            // Temperature and humidity are estimated ambient values; the raw
            // sensor-housing readings are for researchers only.
            if (reading.temperatureCelsius != null)
              SensorDetailRow(
                t.estTemperature,
                ltr('${reading.temperatureCelsius!.toStringAsFixed(1)} °C'),
              ),
            if (reading.humidity != null)
              SensorDetailRow(
                t.relHumidity,
                ltr('${reading.humidity!.toStringAsFixed(0)} %'),
              ),
            SensorDetailRow(t.location,
                ltr('${sensor.latitude.toStringAsFixed(4)}° N, ${sensor.longitude.toStringAsFixed(4)}° E')),
          ],
        ),
      );
    },
  );
}

/// Format an "A / B (avg)" string, skipping missing channels.
String _abAvg(double? a, double? b, double? avg, String unit) {
  String f(double? v) => v == null ? '-' : v.toStringAsFixed(1);
  return 'A ${f(a)} / B ${f(b)}  ·  ${f(avg)} $unit';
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
