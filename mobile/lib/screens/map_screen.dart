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
import 'package:mobile/widgets/sensor_detail_sheet.dart';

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
                    locationProvider.searchError == SearchError.notFound
                        ? t.locationNotFound
                        : t.searchFailed,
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
              urlTemplate: AppConstants.mapTilerStreetsUrl,
              userAgentPackageName: 'com.modiin.airquality',
              maxZoom: 19,
            ),
            RichAttributionWidget(
              alignment: AttributionAlignment.bottomLeft,
              attributions: [
                TextSourceAttribution('MapTiler',
                    onTap: () {}),
                TextSourceAttribution('OpenStreetMap contributors',
                    onTap: () {}),
              ],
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
                final status = reading.healthStatus;
                final value = status == 'offline' ? null : reading.valueFor(param);
                // Stale, unreliable and offline sensors are gray: their number
                // is not a current reading of the air.
                final color = (value == null || reading.isUnhealthy)
                    ? kInactiveGray
                    : colorForParameter(param, value);
                final label = value == null
                    ? '-'
                    : (param == SensorParameter.aqi
                        ? value.toInt().toString()
                        : value.toStringAsFixed(0));
                return Marker(
                  point: LatLng(sensor.latitude, sensor.longitude),
                  width: 46,
                  height: 46,
                  child: GestureDetector(
                    onTap: () => showSensorDetailSheet(context, sensor),
                    child: _SensorMarker(
                      color: color,
                      label: label,
                      status: status,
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

            // Refresh failed: say so instead of silently showing old values
            // as if they were current (or an unexplained empty map).
            if (sensorProvider.error != null)
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    sensorProvider.sensors.isEmpty
                        ? AppLocalizations.of(context).serverUnreachable
                        : AppLocalizations.of(context).offlineBanner,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontSize: 12),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A circular sensor marker. The ring and a small badge show a problem status:
/// a clock for stale data, "!" for unreliable, and a dot for degraded.
class _SensorMarker extends StatelessWidget {
  const _SensorMarker({
    required this.color,
    required this.label,
    required this.status,
  });

  final Color color;
  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final textColor = textColorOn(color);
    final surface = Theme.of(context).colorScheme.surface;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    Widget? badge;
    if (status == 'stale') {
      badge = Icon(Icons.schedule, size: 12, color: surface);
    } else if (status == 'unreliable') {
      badge = Text('!',
          style: TextStyle(
              color: surface, fontSize: 11, fontWeight: FontWeight.w900));
    } else if (status == 'degraded') {
      badge = Text('~',
          style: TextStyle(
              color: surface, fontSize: 12, fontWeight: FontWeight.w900));
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            // Thin outline in the text color keeps the marker legible on any map tile.
            border: Border.all(color: surface, width: 2),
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
        if (badge != null)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: onSurface, shape: BoxShape.circle),
              child: badge,
            ),
          ),
      ],
    );
  }
}


// ---------------------------------------------------------------------------
// IDW heatmap — grid is computed in fixed lat/lon space and cached, so pan/
// zoom only reprojects cached points instead of recomputing the whole IDW
// interpolation every frame (that was the main source of map jank).
// ---------------------------------------------------------------------------

/// Cheap content fingerprint: changes only when the parameter or a sensor's
/// value for it changes — NOT when the camera pans/zooms.
String _heatmapFingerprint(List<Sensor> sensors, SensorParameter parameter) {
  final buf = StringBuffer(parameter.name);
  for (final s in sensors) {
    final r = s.latestReading;
    if (r == null || r.isUnhealthy) continue;
    final v = r.valueFor(parameter);
    if (v == null) continue;
    buf.write('|${s.id}:${v.toStringAsFixed(2)}');
  }
  return buf.toString();
}

class _HeatmapGridPoint {
  final double lat;
  final double lon;
  final Color color;
  const _HeatmapGridPoint(this.lat, this.lon, this.color);
}

class _HeatmapGrid {
  final List<_HeatmapGridPoint> points;
  final double latStep;
  final double lonStep;
  const _HeatmapGrid(this.points, this.latStep, this.lonStep);
}

/// IDW (power 2) over a fixed-size grid in lat/lon space, independent of
/// viewport size/zoom — computed once per data/parameter change instead of
/// once per frame.
_HeatmapGrid _computeHeatmapGrid(List<Sensor> sensors, SensorParameter parameter) {
  final xs = <double>[]; // longitude
  final ys = <double>[]; // latitude
  final vals = <double>[];
  for (final s in sensors) {
    final r = s.latestReading;
    if (r == null || r.isUnhealthy) continue;
    final v = r.valueFor(parameter);
    if (v == null) continue;
    xs.add(s.longitude);
    ys.add(s.latitude);
    vals.add(v);
  }
  if (vals.isEmpty) return const _HeatmapGrid([], 0, 0);

  // The expensive IDW computation only runs once per data/parameter change
  // (see _HeatmapLayerState), not per frame, so grid resolution mainly
  // affects visual smoothness now, not pan/zoom performance — 120x120
  // matches the original resolution. Each point still costs one
  // canvas.drawRect() per paint, so if this ever needs to shrink again for
  // frame-time reasons, that's the tradeoff to watch.
  const gridCols = 120;
  const gridRows = 120;
  const radiusMeters = 1000.0;
  const metersPerDegLat = 111320.0;
  const paddingDeg = radiusMeters / metersPerDegLat;

  final minLat = ys.reduce(math.min) - paddingDeg;
  final maxLat = ys.reduce(math.max) + paddingDeg;
  final minLon = xs.reduce(math.min) - paddingDeg;
  final maxLon = xs.reduce(math.max) + paddingDeg;
  final latStep = (maxLat - minLat) / gridRows;
  final lonStep = (maxLon - minLon) / gridCols;
  if (latStep <= 0 || lonStep <= 0) return const _HeatmapGrid([], 0, 0);

  final points = <_HeatmapGridPoint>[];
  for (int row = 0; row <= gridRows; row++) {
    final lat = minLat + row * latStep;
    final metersPerDegLon = metersPerDegLat * math.cos(lat * math.pi / 180.0);
    for (int col = 0; col <= gridCols; col++) {
      final lon = minLon + col * lonStep;

      double sumW = 0, sumWV = 0;
      double? exact;
      for (int i = 0; i < vals.length; i++) {
        final dLatM = (lat - ys[i]) * metersPerDegLat;
        final dLonM = (lon - xs[i]) * metersPerDegLon;
        final d2 = dLatM * dLatM + dLonM * dLonM;
        if (d2 > radiusMeters * radiusMeters) continue;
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
      points.add(_HeatmapGridPoint(lat, lon, colorForParameter(parameter, value)));
    }
  }
  return _HeatmapGrid(points, latStep, lonStep);
}

class _HeatmapLayer extends StatefulWidget {
  final List<Sensor> sensors;
  final SensorParameter parameter;
  const _HeatmapLayer({required this.sensors, required this.parameter});

  @override
  State<_HeatmapLayer> createState() => _HeatmapLayerState();
}

class _HeatmapLayerState extends State<_HeatmapLayer> {
  String? _fingerprint;
  _HeatmapGrid _grid = const _HeatmapGrid([], 0, 0);

  @override
  void initState() {
    super.initState();
    _recompute();
  }

  @override
  void didUpdateWidget(covariant _HeatmapLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only reruns the expensive IDW computation when data/parameter actually
    // changed — pure camera pans/zooms don't reconstruct this widget, so this
    // is never called for them.
    _recompute();
  }

  void _recompute() {
    final fp = _heatmapFingerprint(widget.sensors, widget.parameter);
    if (fp == _fingerprint) return;
    _fingerprint = fp;
    _grid = _computeHeatmapGrid(widget.sensors, widget.parameter);
  }

  @override
  Widget build(BuildContext context) {
    // Reading MapCamera here makes this build() rerun on every pan/zoom, but
    // that only triggers a cheap reprojection in the painter below — the
    // expensive grid computation stays cached in state above.
    final camera = MapCamera.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _HeatmapPainter(grid: _grid, camera: camera),
        size: Size.infinite,
      ),
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  final _HeatmapGrid grid;
  final MapCamera camera;

  const _HeatmapPainter({required this.grid, required this.camera});

  // Overlay opacity (0-255). Kept low so streets/labels stay readable.
  static const int _alpha = 105;

  @override
  void paint(Canvas canvas, Size size) {
    if (grid.points.isEmpty) return;

    final paint = Paint()..style = PaintingStyle.fill;

    // Cell size in screen pixels at the current camera position/zoom, derived
    // from the grid's fixed lat/lon step — cheap, no per-cell IDW math.
    final center = camera.center;
    final p0 = camera.latLngToScreenPoint(center);
    final p1 = camera.latLngToScreenPoint(
      LatLng(center.latitude + grid.latStep, center.longitude + grid.lonStep),
    );
    final cellW = (p1.x - p0.x).abs() + 1;
    final cellH = (p1.y - p0.y).abs() + 1;

    for (final pt in grid.points) {
      final screen = camera.latLngToScreenPoint(LatLng(pt.lat, pt.lon));
      if (screen.x < -cellW ||
          screen.x > size.width + cellW ||
          screen.y < -cellH ||
          screen.y > size.height + cellH) {
        continue; // outside the visible viewport
      }
      paint.color = Color.fromARGB(
        _alpha,
        (pt.color.r * 255).round(),
        (pt.color.g * 255).round(),
        (pt.color.b * 255).round(),
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(screen.x, screen.y),
          width: cellW,
          height: cellH,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      !identical(old.grid, grid) || old.camera != camera;
}

