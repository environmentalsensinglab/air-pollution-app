// Sensor list - every sensor with AQI color coding

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/sensor_detail_sheet.dart';
import 'package:mobile/widgets/sensor_status.dart';
import 'package:mobile/widgets/skeleton.dart';

/// The sensor list (the Table tab's "Current" mode): every sensor with its
/// AQI color; tapping one opens its details at the bottom of the screen.
class SensorListView extends StatelessWidget {
  const SensorListView({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Consumer<SensorProvider>(
        builder: (context, sensorProvider, _) {
          if (sensorProvider.isLoading) {
            return const SkeletonList();
          }

          if (sensorProvider.sensors.isEmpty) {
            final offline = sensorProvider.error != null;
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(offline ? Icons.cloud_off : Icons.sensors,
                      size: 48,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  const SizedBox(height: 16),
                  Text(
                    offline ? t.serverUnreachable : t.noSensors,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  if (offline)
                    TextButton.icon(
                      onPressed: sensorProvider.fetchLatestReadings,
                      icon: const Icon(Icons.refresh),
                      label: Text(t.refresh),
                    ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => sensorProvider.fetchLatestReadings(),
            child: ListView.builder(
              itemCount: sensorProvider.sensors.length,
              itemBuilder: (context, index) {
                final sensor = sensorProvider.sensors[index];
                final reading = sensor.latestReading;

                if (reading == null) {
                  return const SizedBox();
                }

                final reason = statusReason(t, reading);
                final weather = [
                  if (reading.temperatureCelsius != null)
                    '${reading.temperatureCelsius!.toStringAsFixed(1)} °C',
                  if (reading.humidity != null)
                    '${reading.humidity!.toStringAsFixed(0)} %',
                ].join('  ·  ');

                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: AqiBadge(reading: reading),
                    title: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          sensor.name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        CategoryPill(reading: reading),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (reading.healthStatus != 'ok')
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              statusTitle(t, reading.healthStatus) +
                                  (reason != null ? ': $reason' : ''),
                              style: TextStyle(
                                color:
                                    statusColor(context, reading.healthStatus),
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        if (differsNote(t, reading) case final note?)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(note,
                                style: Theme.of(context).textTheme.bodySmall),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          ltr('PM2.5 ${reading.pm25.toStringAsFixed(1)} µg/m³'
                              '  ·  A ${reading.pm25A?.toStringAsFixed(1) ?? '-'}'
                              ' / B ${reading.pm25B?.toStringAsFixed(1) ?? '-'}'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (weather.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(ltr(weather),
                                style: Theme.of(context).textTheme.bodySmall),
                          ),
                      ],
                    ),
                    trailing: Icon(Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    onTap: () => showSensorDetailSheet(context, sensor),
                  ),
                );
              },
            ),
          );
        },
    );
  }
}
