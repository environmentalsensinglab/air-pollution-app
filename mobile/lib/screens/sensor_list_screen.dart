/// Sensor List Screen - Display all sensors in a list with AQI color coding

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/l10n/app_localizations.dart';

class SensorListScreen extends StatelessWidget {
  const SensorListScreen({Key? key}) : super(key: key);

  // Convert AQI color hex to Flutter Color
  Color _hexToColor(String hexColor) {
    hexColor = hexColor.replaceFirst('#', '');
    if (hexColor.length == 6) {
      return Color(int.parse('FF' + hexColor, radix: 16));
    } else if (hexColor.length == 8) {
      return Color(int.parse(hexColor, radix: 16));
    }
    return Colors.grey;
  }

  String _getAqiEmoji(String category) {
    switch (category.toLowerCase()) {
      case 'good':
        return '🟢';
      case 'moderate':
        return '🟡';
      case 'unhealthy for sensitive groups':
        return '🟠';
      case 'unhealthy':
        return '🔴';
      case 'very unhealthy':
        return '🟣';
      case 'hazardous':
        return '⚫';
      default:
        return '⚪';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.listTitle),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: Consumer<SensorProvider>(
        builder: (context, sensorProvider, _) {
          if (sensorProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (sensorProvider.sensors.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.sensors, size: 48, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    t.noSensors,
                    style: Theme.of(context).textTheme.bodyLarge,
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

                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border(
                        left: BorderSide(
                          color: _hexToColor(reading.aqiColor),
                          width: 4,
                        ),
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _hexToColor(reading.aqiColor).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _getAqiEmoji(reading.aqiCategory),
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                      title: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sensor.name,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            reading.aqiCategory,
                            style: TextStyle(
                              color: _hexToColor(reading.aqiColor),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'AQI: ${reading.aqiValue}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Text(
                                'PM2.5: ${reading.pm25.toStringAsFixed(1)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'PM2.5  A ${reading.pm25A?.toStringAsFixed(1) ?? '—'} / '
                              'B ${reading.pm25B?.toStringAsFixed(1) ?? '—'}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          if (reading.healthStatus != 'ok')
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '⚠ ${reading.healthStatus}'
                                '${reading.healthReason != null ? ' · ${reading.healthReason}' : ''}',
                                style: const TextStyle(
                                    color: Colors.orange, fontSize: 11),
                              ),
                            ),
                          if (reading.temperatureCelsius != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Temp: ${reading.temperatureCelsius!.toStringAsFixed(1)}°C',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          if (reading.humidity != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'Humidity: ${reading.humidity!.toStringAsFixed(0)}%',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                        ],
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.location_on, color: Colors.blue, size: 20),
                          const SizedBox(height: 4),
                          Text(
                            'View',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${sensor.name}: ${reading.aqiCategory} (${reading.aqiValue})',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
