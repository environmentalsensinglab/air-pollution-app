// Choosing the home place: the device location (read once), a searched
// place, a spot on the map, or one sensor. A point must be inside an area we
// monitor; otherwise there is no data for it and the visitor is told so.
//
// The place is saved on this device only (HomePlaceProvider). The location
// is read once, only after the visitor taps the button, and is not sent to
// the server: the app asks only for the nearest sensors' readings.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/utils/map_interaction.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/providers/home_place.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/browser.dart' as browser;
import 'package:mobile/core/utils/dashboard.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/place_suggestion.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/widgets/history_controls.dart';

/// Null when the point is inside a monitored area, else what to tell the
/// visitor (which areas we cover).
String? outsideAreasMessage(
  AppLocalizations t,
  List<PollingBox> boxes,
  double lat,
  double lon, {
  bool fromLocation = false,
}) {
  if (boxContaining(boxes, lat, lon) != null) return null;
  final areas = boxes.map((b) => b.name).join(', ');
  return fromLocation ? t.locOutside(areas) : t.placeOutside(areas);
}

/// The choices, as a block that the Home tab shows on a first visit and the
/// "Change" page shows later.
class ChoosePlacePanel extends StatefulWidget {
  const ChoosePlacePanel({super.key, this.onSaved, this.showSkip = false});

  /// Called after a place was saved (the page closes itself with it).
  final VoidCallback? onSaved;
  final bool showSkip;

  @override
  State<ChoosePlacePanel> createState() => _ChoosePlacePanelState();
}

class _ChoosePlacePanelState extends State<ChoosePlacePanel> {
  bool _locating = false;
  String? _message;

  void _save(HomePlace place) {
    context.read<HomePlaceProvider>().save(place);
    widget.onSaved?.call();
  }

  Future<void> _useLocation() async {
    final t = AppLocalizations.of(context);
    setState(() {
      _locating = true;
      _message = null;
    });
    try {
      final at = await browser.currentPosition();
      if (!mounted) return;
      final boxes = context.read<SensorProvider>().boxes;
      final outside = outsideAreasMessage(t, boxes, at.lat, at.lon, fromLocation: true);
      if (outside != null) {
        // Not saved: we have nothing to show for a place outside our areas.
        setState(() => _message = outside);
        return;
      }
      _save(HomePlace.fromLocation(at.lat, at.lon, t.myLocationLabel));
    } on browser.LocationException catch (e) {
      if (!mounted) return;
      setState(() => _message = switch (e.reason) {
            browser.LocationFailure.denied => t.locDenied,
            browser.LocationFailure.unsupported => t.locUnsupported,
            _ => t.locUnavailable,
          });
    } catch (_) {
      if (mounted) setState(() => _message = t.locUnavailable);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _open(Widget page) async {
    final place = await Navigator.of(context).push<HomePlace>(
      MaterialPageRoute(builder: (_) => page),
    );
    if (place != null && mounted) _save(place);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget option(IconData icon, String label, VoidCallback? onTap, {bool primary = false}) {
      final child = Row(
        children: [
          Icon(icon, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
        ],
      );
      final style = ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(56)),
        alignment: AlignmentDirectional.centerStart,
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: primary
            ? FilledButton(onPressed: onTap, style: style, child: child)
            : OutlinedButton(onPressed: onTap, style: style, child: child),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.choosePlaceTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(t.choosePlaceBody,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        if (browser.isBrowser) ...[
          option(
            Icons.my_location,
            _locating ? t.locationReading : t.useMyLocation,
            _locating ? null : _useLocation,
            primary: true,
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(t.locationOnceNote,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        ],
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: kBorderRadius,
                ),
                child: Text(_message!, style: TextStyle(color: scheme.onErrorContainer)),
              ),
            ),
          ),
        option(Icons.search, t.searchPlace, () => _open(const PlaceSearchScreen())),
        option(Icons.place_outlined, t.pickOnMap, () => _open(const PickOnMapScreen())),
        option(Icons.sensors, t.followSensor, () => _open(const PickSensorScreen())),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: kBorderRadius,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(child: Text(t.placePrivacyNote, style: theme.textTheme.bodySmall)),
            ],
          ),
        ),
        if (widget.showSkip)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton(
                onPressed: () => context.read<HomePlaceProvider>().skip(),
                child: Text(t.skipWholeArea),
              ),
            ),
          ),
      ],
    );
  }
}

/// The "Change" page: the same choices, and a way to forget the place.
class ChoosePlaceScreen extends StatelessWidget {
  const ChoosePlaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final hasPlace = context.select<HomePlaceProvider, bool>((p) => p.place != null);
    return Scaffold(
      appBar: AppBar(title: Text(t.homeChange)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ChoosePlacePanel(onSaved: () => Navigator.of(context).pop()),
                if (hasPlace)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton.icon(
                        icon: const Icon(Icons.delete_outline),
                        label: Text(t.forgetPlace),
                        onPressed: () {
                          context.read<HomePlaceProvider>().clear();
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Type a place, pick a suggestion. Returns the place (via Navigator.pop).
class PlaceSearchScreen extends StatefulWidget {
  const PlaceSearchScreen({super.key, this.api});

  /// For tests.
  final ApiClient? api;

  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  final _text = TextEditingController();
  Timer? _debounce;
  List<PlaceSuggestion> _results = const [];
  bool _searching = false;
  String? _message;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(text.trim()));
  }

  Future<void> _search(String query) async {
    final t = AppLocalizations.of(context);
    final id = ++_seq;
    if (query.length < 2) {
      setState(() {
        _results = const [];
        _message = null;
      });
      return;
    }
    setState(() => _searching = true);
    final box = context.read<SensorProvider>().boxes.first;
    try {
      final results = await (widget.api ?? ApiClient()).searchSuggestions(
        query,
        lang: Localizations.localeOf(context).languageCode,
        // The monitored area, not the visitor: rounded to about 10 km anyway.
        nearLat: (box.north + box.south) / 2,
        nearLon: (box.east + box.west) / 2,
      );
      if (!mounted || id != _seq) return;
      setState(() {
        _results = results;
        _message = results.isEmpty && query.length >= 3 ? t.locationNotFound : null;
      });
    } catch (_) {
      if (mounted && id == _seq) setState(() => _message = t.searchFailed);
    } finally {
      if (mounted && id == _seq) setState(() => _searching = false);
    }
  }

  void _pick(PlaceSuggestion p) {
    final t = AppLocalizations.of(context);
    final outside = outsideAreasMessage(t, context.read<SensorProvider>().boxes, p.lat, p.lon);
    if (outside != null) {
      setState(() => _message = outside);
      return;
    }
    Navigator.of(context).pop(
      HomePlace(source: PlaceSource.search, lat: p.lat, lon: p.lon, label: p.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(t.searchPlace)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _text,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t.searchHint,
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : null,
                ),
                onChanged: _changed,
                onSubmitted: (v) {
                  if (_results.isNotEmpty) _pick(_results.first);
                },
              ),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(_message!, style: TextStyle(color: scheme.error)),
                ),
              ),
            Expanded(
              child: ListView(
                children: [
                  for (final p in _results)
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(p.name),
                      subtitle: p.label == p.name ? null : Text(p.label),
                      onTap: () => _pick(p),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Move the map under a fixed pin, then "Use this place". Easier than a long
/// press on a phone, and a click can't land somewhere else: the map is kept
/// out of the semantics tree, where Flutter web would turn a click into a tap
/// at the map's centre (search is the accessible way to choose a place).
class PickOnMapScreen extends StatefulWidget {
  const PickOnMapScreen({super.key});

  @override
  State<PickOnMapScreen> createState() => _PickOnMapScreenState();
}

class _PickOnMapScreenState extends State<PickOnMapScreen> {
  final _map = MapController();
  String? _message;

  void _use() {
    final t = AppLocalizations.of(context);
    final c = _map.camera.center;
    final outside = outsideAreasMessage(t, context.read<SensorProvider>().boxes, c.latitude, c.longitude);
    if (outside != null) {
      setState(() => _message = outside);
      return;
    }
    Navigator.of(context).pop(HomePlace(
      source: PlaceSource.map,
      lat: double.parse(c.latitude.toStringAsFixed(5)),
      lon: double.parse(c.longitude.toStringAsFixed(5)),
      label: t.mapPickLabel,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final boxes = context.watch<SensorProvider>().boxes;
    final place = context.read<HomePlaceProvider>().place;
    final start = place != null
        ? LatLng(place.lat, place.lon)
        : LatLng((boxes.first.north + boxes.first.south) / 2, (boxes.first.east + boxes.first.west) / 2);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(t.mapPickTitle)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(t.mapPickHint),
            ),
            Expanded(
              child: Stack(
                children: [
                  ExcludeSemantics(
                    child: FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: start,
                        initialZoom: 15,
                        minZoom: AppConstants.mapMinZoom,
                        maxZoom: AppConstants.mapMaxZoom,
                        interactionOptions: kMapInteraction,
                        onPositionChanged: (_, _) {
                          if (_message != null) setState(() => _message = null);
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: dark ? AppConstants.mapTilerDarkUrl : AppConstants.mapTilerStreetsUrl,
                          userAgentPackageName: 'com.modiin.airquality',
                          tileSize: 512,
                          zoomOffset: -1,
                          maxZoom: 19,
                        ),
                        // The areas we cover, so the visitor sees where a
                        // place can be.
                        PolygonLayer(polygons: [
                          for (final b in boxes)
                            Polygon(
                              points: [
                                LatLng(b.north, b.west),
                                LatLng(b.north, b.east),
                                LatLng(b.south, b.east),
                                LatLng(b.south, b.west),
                              ],
                              color: scheme.primary.withValues(alpha: 0.06),
                              borderColor: scheme.primary,
                              borderStrokeWidth: 2,
                            ),
                        ]),
                      ],
                    ),
                  ),
                  // The pin's tip marks the map's centre.
                  IgnorePointer(
                    child: Center(
                      child: Transform.translate(
                        offset: const Offset(0, -20),
                        child: Icon(Icons.location_pin, size: 44, color: scheme.primary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(_message!, style: TextStyle(color: scheme.error)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.fromHeight(52))),
                icon: const Icon(Icons.check),
                label: Text(t.mapPickUse),
                onPressed: _use,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Follow one sensor: choose the city, then the sensor.
class PickSensorScreen extends StatefulWidget {
  const PickSensorScreen({super.key});

  @override
  State<PickSensorScreen> createState() => _PickSensorScreenState();
}

class _PickSensorScreenState extends State<PickSensorScreen> {
  String? _sensorId;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final provider = context.watch<SensorProvider>();
    final chosen = provider.sensors.where((s) => s.id == _sensorId);
    return Scaffold(
      appBar: AppBar(title: Text(t.followSensor)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                CitySensorPicker(
                  sensors: provider.sensors,
                  boxes: provider.boxes,
                  selected: _sensorId,
                  onChanged: (id) => setState(() => _sensorId = id),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    style: const ButtonStyle(minimumSize: WidgetStatePropertyAll(Size.fromHeight(52))),
                    onPressed: chosen.isEmpty
                        ? null
                        : () {
                            final s = chosen.first;
                            Navigator.of(context).pop(HomePlace(
                              source: PlaceSource.sensor,
                              lat: s.latitude,
                              lon: s.longitude,
                              label: s.name,
                              sensorId: s.id,
                            ));
                          },
                    child: Text(t.save),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
