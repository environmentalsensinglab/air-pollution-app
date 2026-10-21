// Map Screen - Displays sensors on an interactive map with a value-interpolated
// color surface. The coloring parameter (AQI/PM2.5/PM10/temperature/humidity)
// is selectable; unhealthy sensors are flagged and excluded from the surface.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/core/utils/surface.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/place_suggestion.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/widgets/sensor_detail_sheet.dart';
import 'package:mobile/widgets/sensor_status.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({Key? key}) : super(key: key);

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();
  final FocusNode _searchFocus = FocusNode();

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
    _searchFocus.dispose();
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
        actions: [
          IconButton(
            tooltip: t.colorSurface,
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
                  label: Text(AppLocalizations.of(context).parameterLabel(p)),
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

  /// Latest suggestion request; older answers are ignored when a newer
  /// keystroke has started another one.
  int _searchSeq = 0;

  /// Answers already received this session, so retyping or backspacing to a
  /// text seen before shows suggestions instantly.
  final Map<String, List<PlaceSuggestion>> _suggestCache = {};

  /// Suggestions for the text currently in the box (null = none loaded yet).
  List<PlaceSuggestion>? _loadedFor;
  String _loadedText = '';

  /// Suggestions for [text], waiting [delay] first so fast typing sends one
  /// request instead of one per key.
  Future<List<PlaceSuggestion>> _suggest(String text, {Duration? delay}) async {
    final query = text.trim();
    final locationProvider = context.read<LocationSearchProvider>();
    if (query.length < 2) {
      _loadedFor = null;
      locationProvider.endSearch();
      return const [];
    }
    final id = ++_searchSeq;
    final lang = Localizations.localeOf(context).languageCode;
    final cacheKey = '$lang|${query.toLowerCase()}';
    final cached = _suggestCache[cacheKey];
    if (cached != null) {
      _loadedFor = cached;
      _loadedText = query;
      locationProvider.endSearch();
      return cached;
    }
    if (delay != null) await Future.delayed(delay);
    if (id != _searchSeq || !mounted) return const [];

    locationProvider.beginSearch();
    LatLng? center;
    try {
      center = _mapController.camera.center;
    } catch (_) {}
    try {
      final results = await ApiClient().searchSuggestions(
        query,
        lang: lang,
        nearLat: center?.latitude,
        nearLon: center?.longitude,
      );
      _suggestCache[cacheKey] = results;
      if (id != _searchSeq || !mounted) return const [];
      _loadedFor = results;
      _loadedText = query;
      locationProvider.endSearch(
        error: results.isEmpty && query.length >= 3
            ? SearchError.notFound
            : null,
      );
      return results;
    } catch (_) {
      if (id == _searchSeq && mounted) {
        locationProvider.endSearch(error: SearchError.failed);
      }
      return const [];
    }
  }

  /// Move the map to the chosen place and drop a pin.
  void _goTo(PlaceSuggestion place) {
    final locationProvider = context.read<LocationSearchProvider>();
    final mapProvider = context.read<MapViewProvider>();
    FocusScope.of(context).unfocus();
    locationProvider.selectSuggestion(place);
    if (place.hasBounds) {
      mapProvider.animateToBounds(
        north: place.north!,
        south: place.south!,
        east: place.east!,
        west: place.west!,
      );
    } else {
      mapProvider.updateCenter(place.lat, place.lon);
      mapProvider.setZoom(16);
    }
  }

  /// Enter pressed before the suggestions arrived: wait for them and take the
  /// top one (a city when there is one).
  Future<void> _submit(String text) async {
    final query = text.trim();
    if (query.length < 2) return;
    final ready = _loadedFor != null && _loadedText == query;
    final results = ready ? _loadedFor! : await _suggest(query);
    if (results.isNotEmpty && mounted) _goTo(results.first);
  }

  IconData _iconFor(PlaceKind kind) {
    switch (kind) {
      case PlaceKind.city:
        return Icons.location_city;
      case PlaceKind.area:
        return Icons.holiday_village_outlined;
      case PlaceKind.street:
        return Icons.signpost_outlined;
      case PlaceKind.other:
        return Icons.place_outlined;
    }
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
              LayoutBuilder(
                builder: (context, constraints) => RawAutocomplete<PlaceSuggestion>(
                  textEditingController: _searchController,
                  focusNode: _searchFocus,
                  displayStringForOption: (s) => s.name,
                  optionsBuilder: (value) => _suggest(
                    value.text,
                    delay: const Duration(milliseconds: 150),
                  ),
                  onSelected: _goTo,
                  fieldViewBuilder: (context, controller, focusNode, onSubmitted) {
                    return TextField(
                      controller: controller,
                      focusNode: focusNode,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: t.searchHint,
                        prefixIcon: const Icon(Icons.location_on),
                        // Rebuild ONLY the clear button as the user types,
                        // not the whole map.
                        suffixIcon: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: controller,
                          builder: (context, value, _) {
                            if (value.text.isEmpty)
                              return const SizedBox.shrink();
                            return IconButton(
                              tooltip: t.clearAll,
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                controller.clear();
                                locationProvider.clearSearch();
                                locationProvider.clearPins();
                                context
                                    .read<SensorProvider>()
                                    .fetchLatestReadings();
                              },
                            );
                          },
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                      ),
                      onSubmitted: (text) {
                        // Picks the highlighted suggestion when the list is open.
                        onSubmitted();
                        if (_loadedFor == null || _loadedFor!.isEmpty)
                          _submit(text);
                      },
                    );
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    final scheme = Theme.of(context).colorScheme;
                    final highlighted = AutocompleteHighlightedOption.of(
                      context,
                    );
                    return Align(
                      alignment: AlignmentDirectional.topStart,
                      child: Material(
                        elevation: 0,
                        color: scheme.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                          side: BorderSide(color: scheme.outlineVariant),
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth,
                            minWidth: constraints.maxWidth,
                            maxHeight: 320,
                          ),
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: options.length,
                            itemBuilder: (context, i) {
                              final s = options.elementAt(i);
                              return Semantics(
                                button: true,
                                label: s.label,
                                child: ListTile(
                                  dense: true,
                                  selected: i == highlighted,
                                  selectedTileColor: scheme.secondaryContainer,
                                  leading: Icon(_iconFor(s.kind)),
                                  title: Text(s.name),
                                  subtitle: s.context.isEmpty
                                      ? null
                                      : Text(s.context),
                                  onTap: () => onSelected(s),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (locationProvider.isSearching)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: SizedBox(height: 4, child: LinearProgressIndicator()),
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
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
              urlTemplate: Theme.of(context).brightness == Brightness.dark
                  ? AppConstants.mapTilerDarkUrl
                  : AppConstants.mapTilerStreetsUrl,
              userAgentPackageName: 'com.modiin.airquality',
              // MapTiler's regular raster tiles are 512 px images. Shown at
              // the default 256 px they were shrunk to half size, which made
              // street names tiny at every zoom level. At 512 px (one zoom
              // level lower) they are drawn as designed, and the map needs a
              // quarter of the tile requests.
              tileSize: 512,
              zoomOffset: -1,
              maxZoom: 19,
            ),
            // IDW interpolation surface for the selected parameter
            if (_showHeatmap)
              _SurfaceLayer(
                sensors: sensors,
                boxes: sensorProvider.boxes,
                parameter: param,
              ),

            // Pins for places the user searched
            Consumer<LocationSearchProvider>(
              builder: (context, loc, _) => MarkerLayer(
                markers: loc.pins
                    .map(
                      (p) => Marker(
                        point: LatLng(p.lat, p.lon),
                        width: 40,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: Tooltip(
                          message: p.label,
                          child: const Icon(
                            Icons.location_pin,
                            color: Colors.indigo,
                            size: 36,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),

            // Sensor markers colored by the selected parameter
            MarkerLayer(
              markers: _markerOrder(sensors).map((sensor) {
                final reading = sensor.latestReading!;
                final status = reading.healthStatus;
                final value = status == 'offline'
                    ? null
                    : reading.valueFor(param);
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
                  width: 38,
                  height: 38,
                  // A real button: reachable with Tab, opened with Enter or Space,
                  // with a visible focus ring, and read out by screen readers.
                  child: Semantics(
                    button: true,
                    label: sensorSemanticLabel(
                      AppLocalizations.of(context),
                      sensor,
                      reading,
                      param,
                    ),
                    hint: AppLocalizations.of(context).markerHint,
                    excludeSemantics: true,
                    child: InkResponse(
                      customBorder: const CircleBorder(),
                      containedInkWell: false,
                      radius: 24,
                      onTap: () => showSensorDetailSheet(context, sensor),
                      child: _SensorMarker(
                        color: color,
                        label: label,
                        status: status,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            if (sensorProvider.isLoading)
              const Align(
                alignment: Alignment.topCenter,
                child: LinearProgressIndicator(minHeight: 3),
              ),

            // Refresh failed: say so instead of silently showing old values
            // as if they were current (or an unexplained empty map).
            if (sensorProvider.error != null)
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: kBorderRadius,
                  ),
                  child: Text(
                    sensorProvider.sensors.isEmpty
                        ? AppLocalizations.of(context).serverUnreachable
                        : AppLocalizations.of(context).offlineBanner,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            // Legend for the selected parameter
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MapLegend(parameter: param),
              ),
            ),

            // Attribution is the LAST child so it sits above every other
            // layer and its info button can be tapped.
            RichAttributionWidget(
              alignment: AttributionAlignment.bottomLeft,
              attributions: [
                TextSourceAttribution('MapTiler', onTap: () {}),
                TextSourceAttribution(
                  'OpenStreetMap contributors',
                  onTap: () {},
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// Gray (inactive) markers first so they sit UNDER colored ones: a problem
  /// sensor never covers good data.
  List<Sensor> _markerOrder(List<Sensor> sensors) {
    final sorted = List<Sensor>.of(sensors);
    sorted.sort((a, b) {
      final ia = a.latestReading!.isUnhealthy ? 0 : 1;
      final ib = b.latestReading!.isUnhealthy ? 0 : 1;
      return ia.compareTo(ib);
    });
    return sorted;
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
      badge = Text(
        '!',
        style: TextStyle(
          color: surface,
          fontSize: 11,
          fontWeight: FontWeight.w900,
        ),
      );
    } else if (status == 'degraded') {
      badge = Text(
        '~',
        style: TextStyle(
          color: surface,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            // Thin outline in the text color keeps the marker legible on any map tile.
            border: Border.all(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0x80FFFFFF)
                  : surface,
              width: Theme.of(context).brightness == Brightness.dark ? 1.0 : 2.0,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        if (badge != null)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              width: 16,
              height: 16,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: onSurface,
                shape: BoxShape.circle,
              ),
              child: badge,
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Color surface. The surface is rasterized once per data change into a small
// image covering the whole polling box, then drawn with ONE drawImageRect that
// the map stretches into place, so panning and zooming never recompute it and
// there are no per-cell seams or grid lines.
// ---------------------------------------------------------------------------

/// How opaque the surface is (0 to 1). Low enough that streets and labels
/// still show through.
const double _surfaceOpacity = 0.5;

List<SurfaceSample> _surfaceSamples(List<Sensor> sensors, SensorParameter p) {
  final out = <SurfaceSample>[];
  for (final s in sensors) {
    final r = s.latestReading;
    if (r == null) continue;
    final v = surfaceValueOf(r, p);
    if (v == null) continue;
    out.add(SurfaceSample(s.latitude, s.longitude, v));
  }
  return out;
}

class _SurfaceLayer extends StatefulWidget {
  final List<Sensor> sensors;
  final List<PollingBox> boxes;
  final SensorParameter parameter;
  const _SurfaceLayer({
    required this.sensors,
    required this.boxes,
    required this.parameter,
  });

  @override
  State<_SurfaceLayer> createState() => _SurfaceLayerState();
}

class _SurfaceLayerState extends State<_SurfaceLayer> {
  String? _fingerprint;
  // One image per box. Every box is interpolated from ALL working sensors, so
  // overlapping boxes show identical colors where they meet.
  Map<String, ui.Image> _images = {};
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _rebuildImages();
  }

  @override
  void didUpdateWidget(covariant _SurfaceLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _rebuildImages();
  }

  @override
  void dispose() {
    _generation++;
    for (final img in _images.values) {
      img.dispose();
    }
    super.dispose();
  }

  void _rebuildImages() {
    final samples = _surfaceSamples(widget.sensors, widget.parameter);
    // The version salt makes a hot reload after a rendering change redraw the
    // cached images instead of keeping the old ones.
    final fp = StringBuffer('v3|${widget.parameter.name}');
    for (final b in widget.boxes) {
      fp.write('|${b.id}:${b.north},${b.south},${b.east},${b.west}');
    }
    for (final s in samples) {
      fp.write('|${s.lat},${s.lon}:${s.value.toStringAsFixed(2)}');
    }
    if (fp.toString() == _fingerprint) return;
    _fingerprint = fp.toString();
    final generation = ++_generation;

    if (samples.isEmpty || widget.boxes.isEmpty) {
      for (final img in _images.values) {
        img.dispose();
      }
      _images = {};
      return;
    }

    final pending = <String, ui.Image>{};
    var remaining = widget.boxes.length;
    for (final b in widget.boxes) {
      final box = b.toSurfaceBox();
      final size = surfaceImageSize(box);
      final pixels = rasterizeSurface(
        box: box,
        samples: samples,
        parameter: widget.parameter,
        width: size.width,
        height: size.height,
      );
      ui.decodeImageFromPixels(
        pixels,
        size.width,
        size.height,
        ui.PixelFormat.rgba8888,
        (image) {
          // A newer rebuild (or dispose) happened while this one was decoding.
          if (!mounted || generation != _generation) {
            image.dispose();
            return;
          }
          pending[b.id] = image;
          if (--remaining == 0) {
            setState(() {
              for (final old in _images.values) {
                old.dispose();
              }
              _images = pending;
            });
          }
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    // IgnorePointer: the surface must never swallow taps meant for markers or
    // the attribution button.
    return IgnorePointer(
      child: MobileLayerTransformer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _SurfacePainter(
              boxes: widget.boxes,
              images: _images,
              camera: camera,
            ),
          ),
        ),
      ),
    );
  }
}

class _SurfacePainter extends CustomPainter {
  final List<PollingBox> boxes;
  final Map<String, ui.Image> images;
  final MapCamera camera;
  const _SurfacePainter({
    required this.boxes,
    required this.images,
    required this.camera,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final imagePaint = Paint()
      ..filterQuality = FilterQuality.low; // bilinear: smooth, no grid lines
    // All boxes are drawn into ONE layer and the opacity is applied to the
    // layer as a whole, so where two boxes overlap the color is not doubled.
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = Color.fromRGBO(0, 0, 0, _surfaceOpacity),
    );
    for (final box in boxes) {
      final img = images[box.id];
      if (img == null) continue;
      final nw = camera.getOffsetFromOrigin(LatLng(box.north, box.west));
      final se = camera.getOffsetFromOrigin(LatLng(box.south, box.east));
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromPoints(nw, se),
        imagePaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      !identical(old.images, images) ||
      !identical(old.boxes, boxes) ||
      old.camera != camera;
}

/// Gradient bar with the scale numbers for the selected parameter.
class _MapLegend extends StatelessWidget {
  const _MapLegend({required this.parameter});
  final SensorParameter parameter;

  String _fmt(double v) => v.round().toString();

  @override
  Widget build(BuildContext context) {
    final spec = legendSpecFor(parameter);
    final scheme = Theme.of(context).colorScheme;
    final t = AppLocalizations.of(context);
    final first = spec.labels.first.round().toString();
    final last = spec.labels.last.round().toString();
    return Semantics(
      label:
          '${t.legendLabel}: ${t.parameterLabel(parameter)} '
          '${t.legendRange(first, last)}${parameter.unit.isEmpty ? '' : ' ${parameter.unit}'}',
      excludeSemantics: true,
      child: Container(
        width: 230,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.92),
          borderRadius: kBorderRadius,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 10,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: spec.colors,
                  stops: spec.positions,
                ),
              ),
            ),
            const SizedBox(height: 3),
            // LTR so the scale always reads from low to high, even in Hebrew.
            Directionality(
              textDirection: TextDirection.ltr,
              child: LayoutBuilder(
                builder: (context, c) => SizedBox(
                  height: 14,
                  width: c.maxWidth,
                  child: Stack(
                    children: [
                      for (int i = 0; i < spec.labels.length; i++)
                        Positioned(
                          left: ((spec.positions[i] * c.maxWidth) - 12).clamp(
                            0.0,
                            c.maxWidth - 24,
                          ),
                          width: 24,
                          child: Text(
                            _fmt(spec.labels[i]),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
