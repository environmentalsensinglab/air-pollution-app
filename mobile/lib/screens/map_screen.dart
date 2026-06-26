// Map Screen - Displays sensors on an interactive map with a value-interpolated
// color surface. The coloring parameter (AQI/PM2.5/PM10/temperature/humidity)
// is selectable; unhealthy sensors are flagged and excluded from the surface.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({Key? key}) : super(key: key);

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();

  // Lets the user turn the color surface off for maximum responsiveness.
  bool _showHeatmap = true;
  // Tracks the last viewport move we applied, so non-viewport provider updates
  // (e.g. changing the coloring parameter) don't snap the camera back.
  int _lastMoveSeq = 0;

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
    // Only move the camera for real viewport changes (search / recenter / zoom
    // buttons) — not for parameter changes, which would yank the user away.
    if (mv.moveSeq == _lastMoveSeq) return;
    _lastMoveSeq = mv.moveSeq;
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
    final t = AppLocalizations.of(context);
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
                  _HealthChip(reading: reading),
                ],
              ),
              const SizedBox(height: 16),
              // A / B / average for PM2.5
              _DetailRow(
                'PM2.5',
                _abAvg(reading.pm25A, reading.pm25B, reading.pm25, 'µg/m³'),
              ),
              _DetailRow(
                'PM10',
                _abAvg(reading.pm10A, reading.pm10B, reading.pm10, 'µg/m³'),
              ),
              if (reading.temperatureCelsius != null)
                _DetailRow(
                  t.temperature,
                  _abAvg(reading.temperatureA, reading.temperatureB,
                      reading.temperatureCelsius, '°C'),
                ),
              if (reading.humidity != null)
                _DetailRow(
                  t.humidity,
                  _abAvg(reading.humidityA, reading.humidityB,
                      reading.humidity, '%'),
                ),
              _DetailRow(t.location,
                  '${sensor.latitude.toStringAsFixed(4)}°N, ${sensor.longitude.toStringAsFixed(4)}°E'),
              if (reading.healthReason != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(reading.healthReason!,
                      style: const TextStyle(
                          color: Colors.orange, fontSize: 12)),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Format an "A / B (avg)" string, skipping missing channels.
  static String _abAvg(double? a, double? b, double? avg, String unit) {
    String f(double? v) => v == null ? '—' : v.toStringAsFixed(1);
    return 'A ${f(a)} / B ${f(b)}  ·  ${f(avg)} $unit';
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.mapTitle),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Heatmap',
            icon: Icon(_showHeatmap ? Icons.layers : Icons.layers_clear),
            onPressed: () => setState(() => _showHeatmap = !_showHeatmap),
          ),
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildParameterSelector(),
          Expanded(child: _buildMap()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.read<SensorProvider>().fetchLatestReadings(),
        tooltip: t.refresh,
        child: const Icon(Icons.refresh),
      ),
    );
  }

  Widget _buildParameterSelector() {
    return Consumer<MapViewProvider>(
      builder: (context, mv, _) {
        return SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: SensorParameter.values.map((p) {
              final selected = p == mv.selectedParameter;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(p.key),
                  selected: selected,
                  onSelected: (_) => mv.setParameter(p),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildSearchBar() {
    final t = AppLocalizations.of(context);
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
                  hintText: t.searchHint,
                  prefixIcon: const Icon(Icons.location_on),
                  // Rebuild ONLY the clear button as the user types, instead of
                  // setState() which would rebuild the whole map (causing lag).
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (context, value, _) {
                      if (value.text.isEmpty) return const SizedBox.shrink();
                      return IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          locationProvider.clearSearch();
                          locationProvider.clearPins();
                          context.read<SensorProvider>().fetchLatestReadings();
                        },
                      );
                    },
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onSubmitted: (value) async {
                  if (value.isNotEmpty) {
                    final sensorProvider = context.read<SensorProvider>();
                    final mapProvider = context.read<MapViewProvider>();
                    // Bias the search toward what the user is currently viewing.
                    LatLng? center;
                    try {
                      center = _mapController.camera.center;
                    } catch (_) {}
                    await locationProvider.searchLocation(
                      value,
                      nearLat: center?.latitude,
                      nearLon: center?.longitude,
                    );
                    if (!mounted) return;
                    if (locationProvider.currentLocation != null) {
                      final loc = locationProvider.currentLocation!;
                      final bounds = locationProvider.getCurrentBounds();
                      // Just move/zoom the map to the searched place. We keep the
                      // full sensor list loaded so the color surface stays
                      // visible (restricting to the search bbox would drop every
                      // sensor when searching a street with none on it).
                      if (bounds != null) {
                        mapProvider.animateToBounds(
                          north: bounds['north']!,
                          south: bounds['south']!,
                          east: bounds['east']!,
                          west: bounds['west']!,
                        );
                      } else {
                        mapProvider.updateCenter(loc.latitude, loc.longitude);
                        mapProvider.setZoom(16);
                      }
                      // Ensure all sensors are present (in case a previous action
                      // cleared them) without waiting/blocking the pan.
                      if (sensorProvider.sensors.isEmpty) {
                        sensorProvider.fetchLatestReadings();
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
                    '${t.showing}: ${locationProvider.currentLocation!.displayName}',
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
    return Consumer2<SensorProvider, MapViewProvider>(
      builder: (context, sensorProvider, mapView, _) {
        final param = mapView.selectedParameter;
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

            // IDW interpolation surface for the selected parameter
            if (_showHeatmap)
              _HeatmapLayer(sensors: sensors, parameter: param),

            // Pins for places the user searched
            Consumer<LocationSearchProvider>(
              builder: (context, loc, _) => MarkerLayer(
                markers: loc.pins
                    .map((p) => Marker(
                          point: LatLng(p.lat, p.lon),
                          width: 40,
                          height: 40,
                          alignment: Alignment.topCenter,
                          child: Tooltip(
                            message: p.label,
                            child: const Icon(Icons.location_pin,
                                color: Colors.indigo, size: 36),
                          ),
                        ))
                    .toList(),
              ),
            ),

            // Sensor markers colored by the selected parameter
            MarkerLayer(
              markers: sensors.map((sensor) {
                final reading = sensor.latestReading!;
                final value = reading.valueFor(param);
                final color = value == null
                    ? Colors.grey
                    : colorForParameter(param, value);
                final label = value == null
                    ? '—'
                    : (param == SensorParameter.aqi
                        ? value.toInt().toString()
                        : value.toStringAsFixed(0));
                return Marker(
                  point: LatLng(sensor.latitude, sensor.longitude),
                  width: 46,
                  height: 46,
                  child: GestureDetector(
                    onTap: () => _showSensorSheet(context, sensor),
                    child: _SensorMarker(
                      color: color,
                      label: label,
                      flagged: reading.healthStatus != 'ok',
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

/// A circular sensor marker. When [flagged] it shows a warning badge to
/// indicate the sensor is degraded/stale/offline.
class _SensorMarker extends StatelessWidget {
  const _SensorMarker({
    required this.color,
    required this.label,
    required this.flagged,
  });

  final Color color;
  final String label;
  final bool flagged;

  @override
  Widget build(BuildContext context) {
    // Pick a legible text color: black on bright fills (green/yellow), white on
    // dark fills (red/purple/maroon).
    final textColor =
        color.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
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
              label,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        ),
        if (flagged)
          const Positioned(
            top: -2,
            right: -2,
            child: Icon(Icons.warning, size: 16, color: Colors.amber),
          ),
      ],
    );
  }
}

class _HealthChip extends StatelessWidget {
  const _HealthChip({required this.reading});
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

// ---------------------------------------------------------------------------
// IDW heatmap — one widget per map, accesses MapCamera from the FlutterMap tree
// ---------------------------------------------------------------------------

class _HeatmapLayer extends StatelessWidget {
  final List<Sensor> sensors;
  final SensorParameter parameter;
  const _HeatmapLayer({required this.sensors, required this.parameter});

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _HeatmapPainter(
          sensors: sensors,
          camera: camera,
          parameter: parameter,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  final List<Sensor> sensors;
  final MapCamera camera;
  final SensorParameter parameter;

  const _HeatmapPainter({
    required this.sensors,
    required this.camera,
    required this.parameter,
  });

  // Metric influence radius: 1 km. Cells farther than this from every
  // (healthy) sensor are left transparent.
  static const double _radiusMeters = 1000.0;

  // Grid resolution in logical pixels — smaller = smoother but slower.
  static const double _cell = 6.0;

  // Overlay opacity (0-255). Kept low so streets/labels stay readable.
  static const int _alpha = 105;

  @override
  void paint(Canvas canvas, Size size) {
    if (sensors.isEmpty) return;

    // Convert the 1 km influence radius to pixels for the current zoom using
    // the web-mercator meters-per-pixel. Working in screen-pixel space lets us
    // project each sensor ONCE (below) instead of doing an expensive lat/lng
    // inverse for every grid cell — the key to smooth pan/zoom.
    final lat = camera.center.latitude;
    final metersPerPixel = 156543.03392804097 *
        math.cos(lat * math.pi / 180.0) /
        math.pow(2, camera.zoom);
    if (metersPerPixel <= 0) return;
    final radiusPx2 = math.pow(_radiusMeters / metersPerPixel, 2).toDouble();

    // Project the healthy, in-parameter sensors to screen pixels once.
    final xs = <double>[];
    final ys = <double>[];
    final vals = <double>[];
    for (final s in sensors) {
      final r = s.latestReading;
      if (r == null || r.isUnhealthy) continue;
      final v = r.valueFor(parameter);
      if (v == null) continue;
      final p = camera.latLngToScreenPoint(LatLng(s.latitude, s.longitude));
      xs.add(p.x);
      ys.add(p.y);
      vals.add(v);
    }
    if (vals.isEmpty) return;

    final cols = (size.width / _cell).ceil() + 1;
    final rows = (size.height / _cell).ceil() + 1;
    final paint = Paint()..style = PaintingStyle.fill;

    for (int col = 0; col <= cols; col++) {
      final cx = col * _cell + _cell * 0.5;
      for (int row = 0; row <= rows; row++) {
        final cy = row * _cell + _cell * 0.5;

        // IDW (power 2) over sensors within the pixel radius.
        double sumW = 0, sumWV = 0;
        double? exact;
        for (int i = 0; i < vals.length; i++) {
          final dx = cx - xs[i];
          final dy = cy - ys[i];
          final d2 = dx * dx + dy * dy;
          if (d2 > radiusPx2) continue;
          if (d2 < 1.0) {
            exact = vals[i];
            break;
          }
          final w = 1.0 / d2;
          sumW += w;
          sumWV += w * vals[i];
        }

        final value = exact ?? (sumW > 0 ? sumWV / sumW : null);
        if (value == null) continue;

        final c = colorForParameterSmooth(parameter, value);
        paint.color = Color.fromARGB(
          _alpha,
          (c.r * 255).round(),
          (c.g * 255).round(),
          (c.b * 255).round(),
        );
        canvas.drawRect(
          Rect.fromLTWH(col * _cell, row * _cell, _cell, _cell),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      !identical(old.sensors, sensors) ||
      old.camera != camera ||
      old.parameter != parameter;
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
