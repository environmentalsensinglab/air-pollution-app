/// Map Screen - Displays sensors on an interactive map with AQI colour surface

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/models/sensor.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({Key? key}) : super(key: key);

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MapViewProvider>().addListener(_onMapViewChanged);
    });
  }

  @override
  void dispose() {
    context.read<MapViewProvider>().removeListener(_onMapViewChanged);
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _onMapViewChanged() {
    final mv = context.read<MapViewProvider>();
    _mapController.move(LatLng(mv.latitude, mv.longitude), mv.zoom);
  }

  static Color _hexToColor(String hexColor) {
    final h = hexColor.replaceFirst('#', '');
    if (h.length == 6) return Color(int.parse('FF$h', radix: 16));
    if (h.length == 8) return Color(int.parse(h, radix: 16));
    return Colors.grey;
  }

  void _showSensorSheet(BuildContext context, Sensor sensor) {
    final reading = sensor.latestReading;
    if (reading == null) return;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        final color = _hexToColor(reading.aqiColor);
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
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _DetailRow('PM2.5',
                  '${reading.pm25Avg.toStringAsFixed(1)} μg/m³'),
              _DetailRow('Location',
                  '${sensor.latitude.toStringAsFixed(4)}°N, ${sensor.longitude.toStringAsFixed(4)}°E'),
            ],
          ),
        );
      },
    );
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
          _buildSearchBar(),
          Expanded(child: _buildMap()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<SensorProvider>().fetchLatestReadings(),
        tooltip: 'Refresh',
        child: const Icon(Icons.refresh),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Consumer<LocationSearchProvider>(
        builder: (context, locationProvider, _) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search location (e.g., תל אביב, Modi\'in)',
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
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (value) async {
                  if (value.isNotEmpty) {
                    final sensorProvider = context.read<SensorProvider>();
                    final mapProvider = context.read<MapViewProvider>();
                    await locationProvider.searchLocation(value);
                    if (!mounted) return;
                    if (locationProvider.currentLocation != null) {
                      final bounds = locationProvider.getCurrentBounds();
                      if (bounds != null) {
                        await sensorProvider.fetchSensorsInBounds(
                          north: bounds['north']!,
                          south: bounds['south']!,
                          east: bounds['east']!,
                          west: bounds['west']!,
                        );
                        if (mounted) {
                          mapProvider.animateToBounds(
                            north: bounds['north']!,
                            south: bounds['south']!,
                            east: bounds['east']!,
                            west: bounds['west']!,
                          );
                        }
                      }
                    }
                  }
                },
              ),
              if (locationProvider.isSearching)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: SizedBox(height: 18, child: LinearProgressIndicator()),
                ),
              if (locationProvider.currentLocation != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Showing: ${locationProvider.currentLocation!.displayName}',
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (locationProvider.searchError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    locationProvider.searchError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMap() {
    return Consumer<SensorProvider>(
      builder: (context, sensorProvider, _) {
        final sensors = sensorProvider.sensors
            .where((s) => s.latestReading != null)
            .toList();

        return FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: LatLng(
              AppConstants.defaultMapLatitude,
              AppConstants.defaultMapLongitude,
            ),
            initialZoom: AppConstants.defaultMapZoom,
            minZoom: AppConstants.mapMinZoom,
            maxZoom: AppConstants.mapMaxZoom,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.mobile',
              maxZoom: 19,
            ),

            // IDW interpolation heatmap layer
            _AqiHeatmapLayer(sensors: sensors),

            // Sensor markers with AQI value
            MarkerLayer(
              markers: sensors.map((sensor) {
                final reading = sensor.latestReading!;
                final color = _hexToColor(reading.aqiColor);
                return Marker(
                  point: LatLng(sensor.latitude, sensor.longitude),
                  width: 44,
                  height: 44,
                  child: GestureDetector(
                    onTap: () => _showSensorSheet(context, sensor),
                    child: Container(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          '${reading.aqiValue}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            if (sensorProvider.isLoading)
              const ColoredBox(
                color: Colors.black12,
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// IDW heatmap — one widget per map, accesses MapCamera from the FlutterMap tree
// ---------------------------------------------------------------------------

class _AqiHeatmapLayer extends StatelessWidget {
  final List<Sensor> sensors;
  const _AqiHeatmapLayer({required this.sensors});

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _HeatmapPainter(sensors: sensors, camera: camera),
        size: Size.infinite,
      ),
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  final List<Sensor> sensors;
  final MapCamera camera;

  const _HeatmapPainter({required this.sensors, required this.camera});

  // Influence radius in degrees (~0.15° ≈ 15 km).
  // Points farther than this from every sensor are left transparent.
  static const double _maxDist = 0.15;
  static const double _maxDist2 = _maxDist * _maxDist;

  // Grid resolution in logical pixels — smaller = smoother but slower.
  static const double _cell = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (sensors.isEmpty) return;

    final cols = (size.width / _cell).ceil() + 1;
    final rows = (size.height / _cell).ceil() + 1;
    final paint = Paint()..style = PaintingStyle.fill;

    for (int col = 0; col <= cols; col++) {
      for (int row = 0; row <= rows; row++) {
        final cx = col * _cell + _cell * 0.5;
        final cy = row * _cell + _cell * 0.5;
        final ll = camera.pointToLatLng(math.Point(cx, cy));
        final color = _idwColor(ll.latitude, ll.longitude);
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(
          Rect.fromLTWH(col * _cell, row * _cell, _cell, _cell),
          paint,
        );
      }
    }
  }

  /// IDW: weighted-average AQI colour from all sensors within _maxDist.
  /// Returns null (transparent) if no sensor is close enough.
  Color? _idwColor(double lat, double lon) {
    double sumW = 0, r = 0, g = 0, b = 0;

    for (final sensor in sensors) {
      final reading = sensor.latestReading;
      if (reading == null) continue;

      final dlat = lat - sensor.latitude;
      final dlon = lon - sensor.longitude;
      final dist2 = dlat * dlat + dlon * dlon;

      if (dist2 > _maxDist2) continue;

      if (dist2 < 1e-10) {
        // Exactly on a sensor — return its colour immediately
        final c = _hexToColor(reading.aqiColor);
        return Color.fromARGB(
            160,
            (c.r * 255).round(),
            (c.g * 255).round(),
            (c.b * 255).round());
      }

      final w = 1.0 / dist2; // IDW power = 2
      final c = _hexToColor(reading.aqiColor);
      r += c.r * 255.0 * w;
      g += c.g * 255.0 * w;
      b += c.b * 255.0 * w;
      sumW += w;
    }

    if (sumW == 0) return null;
    return Color.fromARGB(
      160,
      (r / sumW).clamp(0, 255).round(),
      (g / sumW).clamp(0, 255).round(),
      (b / sumW).clamp(0, 255).round(),
    );
  }

  static Color _hexToColor(String hex) {
    final h = hex.replaceFirst('#', '');
    if (h.length == 6) return Color(int.parse('FF$h', radix: 16));
    if (h.length == 8) return Color(int.parse(h, radix: 16));
    return Colors.grey;
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      !identical(old.sensors, sensors) || old.camera != camera;
}

// ---------------------------------------------------------------------------

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(label,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: Colors.grey)),
          ),
          Text(value),
        ],
      ),
    );
  }
}
