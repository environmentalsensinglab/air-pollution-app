// Polling areas: the list, pause and resume, and an editor where the area
// is drawn on the map (tap two opposite corners, after jumping to a place if
// needed) or, optionally, typed, with the sensors inside and the PurpleAir
// points it would use shown before saving.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/utils/map_interaction.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/place_suggestion.dart';
import 'package:mobile/screens/admin/admin_common.dart';
import 'package:mobile/screens/admin/status_screen.dart' show areaStatusTile;
import 'package:mobile/widgets/account_form.dart';

/// The server refuses larger areas (they cost too many points).
const maxAreaDegrees = 2.0;

class AreasScreen extends StatefulWidget {
  const AreasScreen({super.key, required this.api});
  final AdminApi api;

  @override
  State<AreasScreen> createState() => _AreasScreenState();
}

class _AreasScreenState extends State<AreasScreen> {
  final _loader = GlobalKey<AdminLoaderState<List<Area>>>();
  List<Area> _areas = const [];

  Future<void> _edit([Area? area]) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => AreaEditor(api: widget.api, area: area, others: [
        for (final a in _areas)
          if (a.id != area?.id) a
      ]),
    ));
    if (saved == true) _loader.currentState?.reload();
  }

  Future<void> _toggle(Area a) async {
    final t = AppLocalizations.of(context);
    if (await adminAction(context, (tok) => widget.api.changeArea(tok, a.id, active: !a.active),
        done: a.active ? t.admAreaPaused : t.admAreaResumed)) {
      _loader.currentState?.reload();
    }
  }

  Future<void> _delete(Area a) async {
    final t = AppLocalizations.of(context);
    if (!await confirm(context, t.admAreaDeleteTitle, t.admAreaDeleteBody(a.name), t.admDelete, destructive: true)) {
      return;
    }
    if (!mounted) return;
    if (await adminAction(context, (tok) => widget.api.deleteArea(tok, a.id), done: t.admDeleted)) {
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AdminPage(
      title: t.admAreas,
      fab: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(t.admAddArea),
      ),
      body: AdminLoader<List<Area>>(
        key: _loader,
        load: widget.api.areas,
        builder: (context, areas, _) {
          _areas = areas;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            children: [
              Text(t.admAreasExplain, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              if (areas.isEmpty) Text(t.admNoAreas),
              for (final a in areas)
                areaStatusTile(
                  context,
                  a,
                  onTap: () => _edit(a),
                  trailing: PopupMenuButton<String>(
                    tooltip: t.admMore,
                    onSelected: (v) => switch (v) {
                      'edit' => _edit(a),
                      'toggle' => _toggle(a),
                      _ => _delete(a),
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text(t.admEdit)),
                      PopupMenuItem(value: 'toggle', child: Text(a.active ? t.admPause : t.admResume)),
                      PopupMenuItem(value: 'delete', child: Text(t.admDelete)),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class AreaEditor extends StatefulWidget {
  const AreaEditor({super.key, required this.api, this.area, this.others = const []});
  final AdminApi api;
  final Area? area;
  final List<Area> others;

  @override
  State<AreaEditor> createState() => _AreaEditorState();
}

class _AreaEditorState extends State<AreaEditor> {
  late final _name = TextEditingController(text: widget.area?.name);
  final _n = TextEditingController();
  final _s = TextEditingController();
  final _e = TextEditingController();
  final _w = TextEditingController();
  final _map = MapController();
  final _place = TextEditingController();
  LatLng? _corner; // first tapped corner, waiting for the second
  bool _typing = false; // the coordinate fields are shown
  List<PlaceSuggestion>? _places; // null: no search shown
  PlaceSuggestion? _picked; // the place jumped to, offered as an outline
  Timer? _debounce;
  int _searchSeq = 0;
  AreaEstimate? _estimate;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final b = widget.area?.bounds;
    if (b != null) _setBounds(b);
  }

  @override
  void dispose() {
    for (final c in [_name, _n, _s, _e, _w, _place]) {
      c.dispose();
    }
    _debounce?.cancel();
    _map.dispose();
    super.dispose();
  }

  static String _fmt(double v) => v.toStringAsFixed(5);

  void _setBounds(AreaBounds b) {
    _n.text = _fmt(b.north);
    _s.text = _fmt(b.south);
    _e.text = _fmt(b.east);
    _w.text = _fmt(b.west);
  }

  /// The typed bounds, or null when incomplete.
  AreaBounds? get _bounds {
    final v = [_n, _s, _e, _w].map((c) => double.tryParse(c.text.trim())).toList();
    if (v.any((x) => x == null)) return null;
    return AreaBounds(north: v[0]!, south: v[1]!, east: v[2]!, west: v[3]!);
  }

  String? _boundsProblem(AppLocalizations t) {
    final b = _bounds;
    if (b == null) return t.admAreaDraw;
    if (b.north <= b.south || b.east <= b.west) return t.admAreaBadShape;
    if (b.north > 90 || b.south < -90 || b.east > 180 || b.west < -180) return t.admAreaBadShape;
    if (b.north - b.south > maxAreaDegrees || b.east - b.west > maxAreaDegrees) return t.admAreaTooBig;
    return null;
  }

  void _tap(LatLng p) {
    setState(() {
      _estimate = null;
      if (_corner == null) {
        _corner = p;
        return;
      }
      final a = _corner!;
      _corner = null;
      _setBounds(AreaBounds(
        north: math.max(a.latitude, p.latitude),
        south: math.min(a.latitude, p.latitude),
        east: math.max(a.longitude, p.longitude),
        west: math.min(a.longitude, p.longitude),
      ));
    });
  }

  void _searchChanged(String text) {
    _debounce?.cancel();
    final q = text.trim();
    if (q.length < 2) {
      setState(() => _places = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    final seq = ++_searchSeq;
    final lang = Localizations.localeOf(context).languageCode;
    LatLng? near;
    try {
      near = _map.camera.center;
    } catch (_) {}
    try {
      final found = await ApiClient().searchSuggestions(q,
          lang: lang, nearLat: near?.latitude, nearLon: near?.longitude);
      if (mounted && seq == _searchSeq) setState(() => _places = found.take(5).toList());
    } catch (_) {
      if (mounted && seq == _searchSeq) setState(() => _places = const []);
    }
  }

  /// Moves the map to the place; its outline can then be used as the area.
  void _goTo(PlaceSuggestion p) {
    FocusScope.of(context).unfocus();
    setState(() {
      _places = null;
      _place.text = p.label;
      _picked = _outline(p) == null ? null : p;
    });
    final o = _outline(p);
    if (o != null) {
      _map.fitCamera(CameraFit.bounds(
          bounds: LatLngBounds(LatLng(o.south, o.west), LatLng(o.north, o.east)),
          padding: const EdgeInsets.all(24)));
    } else {
      _map.move(LatLng(p.lat, p.lon), 13);
    }
  }

  static AreaBounds? _outline(PlaceSuggestion p) {
    final (n, s, e, w) = (p.north, p.south, p.east, p.west);
    if (n == null || s == null || e == null || w == null || n <= s || e <= w) return null;
    return AreaBounds(north: n, south: s, east: e, west: w);
  }

  void _useOutline() {
    final o = _outline(_picked!);
    if (o == null) return;
    setState(() {
      _corner = null;
      _estimate = null;
      _setBounds(o);
    });
  }

  /// "About 13 km north to south and 14 km east to west".
  String? _sizeText(AppLocalizations t, AreaBounds b) {
    if (b.north <= b.south || b.east <= b.west) return null;
    const kmPerDegree = 111.32;
    final ns = (b.north - b.south) * kmPerDegree;
    final ew = (b.east - b.west) * kmPerDegree * math.cos((b.north + b.south) / 2 * math.pi / 180);
    String km(double v) => v < 10 ? v.toStringAsFixed(1) : v.round().toString();
    return t.admAreaSize(km(ns), km(ew));
  }

  Future<void> _run(Future<void> Function(String token) action) async {
    final auth = context.read<AuthProvider>();
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.authorized(action);
    } catch (e) {
      if (mounted) setState(() => _error = adminErrorText(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _estimateNow() => _run((tok) async {
        final e = await widget.api.estimate(tok, _bounds!);
        if (mounted) setState(() => _estimate = e);
      });

  Future<void> _save() async {
    final t = AppLocalizations.of(context);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = t.admAreaNeedsName);
      return;
    }
    await _run((tok) async {
      final area = widget.area;
      if (area == null) {
        await widget.api.addArea(tok, _name.text, _bounds!);
      } else {
        await widget.api.changeArea(tok, area.id, name: _name.text, bounds: _bounds);
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  List<LatLng> _ring(AreaBounds b) => [
        LatLng(b.north, b.west),
        LatLng(b.north, b.east),
        LatLng(b.south, b.east),
        LatLng(b.south, b.west),
      ];

  Widget _mapView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = _bounds;
    final start = widget.area?.bounds;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: const LatLng(AppConstants.defaultMapLatitude, AppConstants.defaultMapLongitude),
        initialZoom: 11,
        initialCameraFit: start == null
            ? null
            : CameraFit.bounds(
                bounds: LatLngBounds(LatLng(start.south, start.west), LatLng(start.north, start.east)),
                padding: const EdgeInsets.all(32)),
        minZoom: AppConstants.mapMinZoom,
        maxZoom: AppConstants.mapMaxZoom,
        interactionOptions: kMapInteraction,
        onTap: (_, p) => _tap(p),
      ),
      children: [
        TileLayer(
          urlTemplate: Theme.of(context).brightness == Brightness.dark
              ? AppConstants.mapTilerDarkUrl
              : AppConstants.mapTilerStreetsUrl,
          userAgentPackageName: 'com.modiin.airquality',
          tileSize: 512,
          zoomOffset: -1,
          maxZoom: 19,
        ),
        PolygonLayer(polygons: [
          for (final o in widget.others)
            Polygon(
              points: _ring(o.bounds),
              color: scheme.outline.withValues(alpha: 0.12),
              borderColor: scheme.outline,
              borderStrokeWidth: 1,
            ),
          if (b != null && b.north > b.south && b.east > b.west)
            Polygon(
              points: _ring(b),
              color: scheme.primary.withValues(alpha: 0.18),
              borderColor: scheme.primary,
              borderStrokeWidth: 2,
            ),
        ]),
        if (_corner != null)
          MarkerLayer(markers: [
            Marker(
              point: _corner!,
              width: 16,
              height: 16,
              child: Container(
                decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2)),
              ),
            ),
          ]),
      ],
    );
  }

  Widget _number(TextEditingController c, String label) => Expanded(
        child: TextField(
          controller: c,
          textDirection: TextDirection.ltr,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.]'))],
          decoration: InputDecoration(labelText: label, isDense: true),
          onChanged: (_) => setState(() => _estimate = null),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final problem = _boundsProblem(t);
    final bounds = _bounds;
    final est = _estimate;
    return AdminPage(
      title: widget.area == null ? t.admAddArea : t.admEditArea,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          TextField(controller: _name, decoration: InputDecoration(labelText: t.admAreaName)),
          const SizedBox(height: 12),
          TextField(
            controller: _place,
            decoration: InputDecoration(
              labelText: t.admGoToPlace,
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
            ),
            onChanged: _searchChanged,
            onSubmitted: (_) {
              final p = _places;
              if (p != null && p.isNotEmpty) _goTo(p.first);
            },
          ),
          if (_places != null)
            Card(
              margin: const EdgeInsets.only(top: 4),
              child: Column(children: [
                if (_places!.isEmpty)
                  ListTile(dense: true, title: Text(t.admNoPlaces)),
                for (final p in _places!)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.place_outlined, size: 20),
                    title: Text(p.name),
                    subtitle: p.context.isEmpty ? null : Text(p.context),
                    onTap: () => _goTo(p),
                  ),
              ]),
            ),
          const SizedBox(height: 12),
          Text(_corner == null ? t.admAreaTapFirst : t.admAreaTapSecond, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            // Out of the semantics tree: with it on (screen readers, some browsers), Flutter web
            // turns a click into a semantic tap at the map's centre. The typed coordinates are
            // the accessible way to set an area.
            child: SizedBox(height: 400, child: ExcludeSemantics(child: _mapView(context))),
          ),
          const SizedBox(height: 8),
          if (bounds != null && _sizeText(t, bounds) != null)
            Text(_sizeText(t, bounds)!, style: theme.textTheme.bodySmall),
          Wrap(spacing: 4, children: [
            if (_picked != null)
              TextButton.icon(
                onPressed: _useOutline,
                icon: const Icon(Icons.crop_free, size: 18),
                label: Text(t.admUseOutline(_picked!.name)),
              ),
            TextButton.icon(
              onPressed: () => setState(() => _typing = !_typing),
              icon: Icon(_typing ? Icons.expand_less : Icons.edit_outlined, size: 18),
              label: Text(_typing ? t.admHideEdges : t.admTypeEdges),
            ),
          ]),
          if (_typing) ...[
            const SizedBox(height: 4),
            Row(children: [_number(_n, t.admNorth), const SizedBox(width: 8), _number(_s, t.admSouth)]),
            const SizedBox(height: 8),
            Row(children: [_number(_w, t.admWest), const SizedBox(width: 8), _number(_e, t.admEast)]),
          ],
          const SizedBox(height: 12),
          if (problem != null && _bounds != null) FormMessage(problem),
          if (est != null) ...[
            Text(t.admEstimateSensors(est.sensors, est.sensorsStored), style: theme.textTheme.bodyMedium),
            Text(t.admEstimatePoints(formatCount(est.pointsPerMonth)), style: theme.textTheme.bodyMedium),
            if (est.remainingPoints != null)
              Text(t.admRemainingPoints(formatCount(est.remainingPoints!)), style: theme.textTheme.bodySmall),
            Text(t.admEstimateNote, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
          ],
          if (_error != null) FormMessage(_error!),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _busy || problem != null ? null : _estimateNow,
              icon: const Icon(Icons.calculate_outlined, size: 18),
              label: Text(t.admEstimate),
            ),
            FilledButton.icon(
              onPressed: _busy || problem != null ? null : _save,
              icon: const Icon(Icons.check, size: 18),
              label: Text(t.admSaveArea),
            ),
          ]),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
          const SizedBox(height: 8),
          Text(t.admAreaSaveNote, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
