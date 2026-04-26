/// Map Screen - Displays sensors on a map with location search

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/models/sensor.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({Key? key}) : super(key: key);

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Air Quality Map'),
        centerTitle: true,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Search Bar
          Container(
            padding: const EdgeInsets.all(16),
            child: Consumer<LocationSearchProvider>(
              builder: (context, locationProvider, _) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Search input
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText:
                            'Search location (e.g., New York, Central Park)',
                        prefixIcon: const Icon(Icons.location_on),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  locationProvider.clearSearch();
                                  context
                                      .read<SensorProvider>()
                                      .fetchLatestReadings();
                                },
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: Colors.grey[100],
                      ),
                      onChanged: (value) {
                        setState(() {});
                      },
                      onSubmitted: (value) async {
                        if (value.isNotEmpty) {
                          await locationProvider.searchLocation(value);

                          if (mounted &&
                              locationProvider.currentLocation != null) {
                            final bounds = locationProvider.getCurrentBounds();
                            if (bounds != null) {
                              await context
                                  .read<SensorProvider>()
                                  .fetchSensorsInBounds(
                                    north: bounds['north']!,
                                    south: bounds['south']!,
                                    east: bounds['east']!,
                                    west: bounds['west']!,
                                  );

                              context.read<MapViewProvider>().animateToBounds(
                                north: bounds['north']!,
                                south: bounds['south']!,
                                east: bounds['east']!,
                                west: bounds['west']!,
                              );
                            }
                          }
                        }
                      },
                    ),
                    // Search result or location info
                    if (locationProvider.isSearching)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: SizedBox(
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    if (locationProvider.currentLocation != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Showing sensors in: ${locationProvider.currentLocation!.displayName}',
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (locationProvider.searchError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          locationProvider.searchError!,
                          style: TextStyle(color: Colors.red, fontSize: 12),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          // Sensor list as map representation
          Expanded(
            child: Consumer<SensorProvider>(
              builder: (context, sensorProvider, _) {
                if (sensorProvider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (sensorProvider.sensors.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.location_off, size: 48, color: Colors.grey),
                        const SizedBox(height: 16),
                        Text(
                          'No sensors found',
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Search for a location or check back in 5 minutes',
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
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
                        vertical: 6,
                      ),
                      child: ListTile(
                        leading: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: _hexToColor(reading.aqiColor),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: Text(
                              '${reading.aqiValue}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                        title: Text(sensor.name),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${reading.aqiCategory} • PM2.5: ${reading.pm25Avg.toStringAsFixed(1)} μg/m³',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Text(
                              'Lat: ${sensor.latitude.toStringAsFixed(4)}, Lon: ${sensor.longitude.toStringAsFixed(4)}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                        trailing: Icon(Icons.location_on, color: Colors.blue),
                        onTap: () {
                          // Could show sensor detail screen here
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${sensor.name}: ${reading.aqiCategory}',
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          context.read<SensorProvider>().fetchLatestReadings();
        },
        tooltip: 'Refresh',
        child: const Icon(Icons.refresh),
      ),
    );
  }
}
