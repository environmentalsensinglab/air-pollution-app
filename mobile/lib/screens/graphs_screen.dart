// Graphs Screen - time-series charts of sensor data.
//
// Pick sensors (grouped by area), parameters, a time range (presets or a custom
// date and time range) and an averaging (every reading, 5/10/30 min, 1 h, 1 day).
// One line is drawn per (sensor x parameter). The server averages the readings
// into buckets, so long ranges stay complete and fast.
//
// Zoom: scroll (or pinch, or the buttons) to look at part of the range; drag
// with the mouse, or use the arrows, to move along it. Both axes follow what is
// on screen, and with automatic averaging a zoomed window is fetched again at a
// finer averaging, so the points shown are the real ones for that window.

import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/core/utils/chart_window.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/core/utils/history_range.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/aggregate.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/widgets/history_controls.dart';
import 'package:mobile/widgets/skeleton.dart';

/// Unit printed after a value of [p].
String unitOf(SensorParameter p) {
  switch (p) {
    case SensorParameter.aqi:
      return '';
    case SensorParameter.pm25:
    case SensorParameter.pm10:
      return 'µg/m³';
    case SensorParameter.temperature:
      return '°C';
    case SensorParameter.humidity:
      return '%';
  }
}

class GraphsScreen extends StatefulWidget {
  const GraphsScreen({super.key, this.api});

  /// For tests.
  final ApiClient? api;

  @override
  State<GraphsScreen> createState() => _GraphsScreenState();
}

class _GraphsScreenState extends State<GraphsScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();

  HistorySelection _selection = const HistorySelection();
  Set<String> _sensorIds = {};
  final Set<SensorParameter> _parameters = {SensorParameter.aqi};

  bool _loading = false;
  String? _error;
  AggregateResult? _result;
  ({DateTime start, DateTime end})? _range;
  int _requestId = 0;
  Timer? _debounce;

  /// The zoomed part of [_range] on screen (null: all of it).
  TimeWindow? _window;

  /// The zoomed window fetched again at a finer averaging, and what it covers.
  AggregateResult? _fine;
  TimeWindow? _fineCovers;
  bool _refining = false;
  int _fineRequestId = 0;
  Timer? _fineDebounce;

  /// Fingers on the chart, for a two-finger pinch.
  final Map<int, Offset> _touches = {};
  double _plotWidth = 1;

  /// What the pointer is over: shown in a box at the chart's top corner
  /// instead of a tooltip that covers the lines next to the pointer.
  final ValueNotifier<_Hover?> _hover = ValueNotifier(null);
  final GlobalKey _hoverBoxKey = GlobalKey();
  double _hoverBoxWidth = _hoverMaxWidth;

  // Distinct, colorblind-friendly line colors.
  static const List<Color> _palette = [
    Color(0xFF1F77B4),
    Color(0xFFE08A00),
    Color(0xFF2CA02C),
    Color(0xFFD62728),
    Color(0xFF9467BD),
    Color(0xFF8C564B),
    Color(0xFFD6579B),
    Color(0xFF0F9AAE),
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _fineDebounce?.cancel();
    _hover.dispose();
    super.dispose();
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _reload);
  }

  Future<void> _reload() async {
    final request = ++_requestId;
    if (_sensorIds.isEmpty) {
      setState(() {
        _result = null;
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final range = _selection.resolve(DateTime.now());
    try {
      final result = await _api.fetchAggregate(
        sensorIds: _sensorIds.toList(),
        start: range.start,
        end: range.end,
        bucket: _selection.averaging.apiName,
      );
      if (!mounted || request != _requestId) return; // a newer request won
      setState(() {
        _result = result;
        _range = range;
        _loading = false;
        _clearZoom();
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _result = null;
        _error = e.message;
        _loading = false;
        _clearZoom();
      });
    }
  }

  void _clearZoom() {
    _window = null;
    _fine = null;
    _fineCovers = null;
    _refining = false;
    _fineDebounce?.cancel();
    _fineRequestId++;
  }

  /// Shows [window] (part of the range); the finer data follows shortly.
  void _setWindow(TimeWindow window) {
    final range = _range;
    if (range == null) return;
    setState(() {
      _window = isWholeRange(range, window) ? null : window;
      _hover.value = null;
    });
    _fineDebounce?.cancel();
    _fineDebounce = Timer(const Duration(milliseconds: 350), _refine);
  }

  TimeWindow? get _shown => _window ?? _range;

  void _zoomBy(double factor, double anchor) {
    final range = _range, shown = _shown;
    if (range == null || shown == null) return;
    _setWindow(zoomWindow(range, shown, factor, anchor));
  }

  void _panBy(double fraction) {
    final range = _range, shown = _shown;
    if (range == null || shown == null || _window == null) return;
    _setWindow(panWindow(range, shown, fraction));
  }

  /// With automatic averaging, fetches the zoomed window at the averaging the
  /// server would pick for its length, when that is finer than what is shown.
  Future<void> _refine() async {
    final range = _range, window = _window, base = _result;
    if (range == null || base == null) return;
    if (window == null || _selection.averaging != Averaging.auto) {
      if (_fine != null) setState(() => _fine = _fineCovers = null);
      return;
    }
    final fine = _fineCovers;
    if (fine != null &&
        !window.start.isBefore(fine.start) &&
        !window.end.isAfter(fine.end) &&
        _bucketOf(_fine!) == defaultAveragingFor(_spanOf(window))) {
      return; // already fetched
    }
    final want = defaultAveragingFor(_spanOf(window));
    if (want.index >= _bucketOf(base).index) {
      if (_fine != null) setState(() => _fine = _fineCovers = null);
      return; // the whole range's points are already as fine
    }
    // Half a window more on each side, so moving a little needs no new fetch.
    var covers = panWindow(range, window, 0); // a copy inside the range
    final half = _spanOf(window) ~/ 2;
    final wide = (
      start: window.start.subtract(half).isBefore(range.start)
          ? range.start
          : window.start.subtract(half),
      end: window.end.add(half).isAfter(range.end)
          ? range.end
          : window.end.add(half),
    );
    if (averagingAllowed(want, _spanOf(wide))) covers = wide;

    final request = ++_fineRequestId;
    final baseRequest = _requestId;
    setState(() => _refining = true);
    try {
      final result = await _api.fetchAggregate(
        sensorIds: _sensorIds.toList(),
        start: covers.start,
        end: covers.end,
        bucket: want.apiName,
      );
      if (!mounted || request != _fineRequestId || baseRequest != _requestId) {
        return;
      }
      setState(() {
        _fine = result;
        _fineCovers = covers;
        _refining = false;
      });
    } on ApiException {
      // Keep the coarser points: they are still correct, only less detailed.
      if (!mounted || request != _fineRequestId) return;
      setState(() => _refining = false);
    }
  }

  static Duration _spanOf(TimeWindow w) => w.end.difference(w.start);

  static Averaging _bucketOf(AggregateResult r) => Averaging.values.firstWhere(
    (a) => a.apiName == r.bucket,
    orElse: () => Averaging.raw,
  );

  /// Where [dx] (from the chart's left edge) falls across the plot, 0 to 1.
  double _anchorAt(double dx) =>
      ((dx - _plotLeft) / _plotWidth).clamp(0.0, 1.0);

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(event, (e) {
        final scroll = e as PointerScrollEvent;
        final dx = scroll.scrollDelta.dx, dy = scroll.scrollDelta.dy;
        final shift = HardwareKeyboard.instance.isShiftPressed;
        if (dx.abs() > dy.abs() || shift) {
          // Sideways (or shift + wheel) moves along the range.
          final d = dx.abs() > dy.abs() ? dx : dy;
          _panBy(d / _plotWidth);
        } else if (dy != 0) {
          _zoomBy(dy > 0 ? 1.25 : 0.8, _anchorAt(scroll.localPosition.dx));
        }
      });
    } else if (event is PointerScaleEvent) {
      // A trackpad pinch in a browser.
      GestureBinding.instance.pointerSignalResolver.register(event, (e) {
        final scale = (e as PointerScaleEvent).scale;
        if (scale > 0) _zoomBy(1 / scale, _anchorAt(e.localPosition.dx));
      });
    }
  }

  double _lastPanZoomScale = 1;

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent e) {
    // A trackpad pinch or two-finger swipe in the desktop app.
    final ratio = e.scale / _lastPanZoomScale;
    _lastPanZoomScale = e.scale;
    if (ratio != 1 && ratio > 0) {
      _zoomBy(1 / ratio, _anchorAt(e.localPosition.dx));
    } else if (e.panDelta.dx != 0) {
      _panBy(-e.panDelta.dx / _plotWidth);
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.kind == PointerDeviceKind.mouse &&
        e.buttons & kPrimaryMouseButton != 0) {
      _panBy(-e.delta.dx / _plotWidth); // dragging grabs the chart
      return;
    }
    if (e.kind != PointerDeviceKind.touch || !_touches.containsKey(e.pointer)) {
      return;
    }
    if (_touches.length != 2) {
      _touches[e.pointer] = e.localPosition;
      return;
    }
    final other = _touches.entries.firstWhere((t) => t.key != e.pointer).value;
    final before = (_touches[e.pointer]! - other).dx.abs();
    final after = (e.localPosition - other).dx.abs();
    final midBefore = (_touches[e.pointer]!.dx + other.dx) / 2;
    final midAfter = (e.localPosition.dx + other.dx) / 2;
    _touches[e.pointer] = e.localPosition;
    if (before > 8 && after > 8) {
      _zoomBy(before / after, _anchorAt(midAfter));
    }
    _panBy(-(midAfter - midBefore) / _plotWidth);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final provider = context.watch<SensorProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.graphsTitle),
        actions: [
          IconButton(
            tooltip: t.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, page) {
          final controls = <Widget>[
            HistoryControls(
              selection: _selection,
              onChanged: (s) {
                setState(() => _selection = s);
                _scheduleReload();
              },
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final p in SensorParameter.values)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        label: Text(
                          AppLocalizations.of(context).parameterLabel(p),
                        ),
                        selected: _parameters.contains(p),
                        onSelected: (sel) => setState(() {
                          sel ? _parameters.add(p) : _parameters.remove(p);
                        }),
                      ),
                    ),
                ],
              ),
            ),
            GroupedSensorPicker(
              sensors: provider.sensors,
              boxes: provider.boxes,
              selected: _sensorIds,
              onChanged: (ids) {
                setState(() => _sensorIds = ids);
                _scheduleReload();
              },
            ),
            const Divider(height: 1),
          ];
          // On a phone the controls leave too little room for the chart, so
          // the page scrolls and the chart gets most of a screen of its own.
          if (page.maxWidth < 600 || page.maxHeight < 700) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  ...controls,
                  SizedBox(
                    // Just the hint until there is something to draw.
                    height: _sensorIds.isEmpty || _parameters.isEmpty
                        ? 120
                        : math.max(420, page.maxHeight * 0.8),
                    child: _buildChart(t, provider),
                  ),
                ],
              ),
            );
          }
          return Column(
            children: [
              ...controls,
              Expanded(child: _buildChart(t, provider)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildChart(AppLocalizations t, SensorProvider provider) {
    if (_loading) return const SkeletonChart();
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    final result = _result;
    final range = _range;
    if (_sensorIds.isEmpty || _parameters.isEmpty) {
      return Center(child: Text(t.tooltipSensorsHint));
    }
    if (result == null || range == null || result.series.isEmpty) {
      return Center(child: Text(t.noData));
    }

    final nameById = {for (final s in provider.sensors) s.id: s.name};
    final shown = _window ?? range;
    // The finer points when they cover what is on screen.
    final fineCovers = _fineCovers;
    final data =
        (_window != null &&
            _fine != null &&
            fineCovers != null &&
            !shown.start.isBefore(fineCovers.start) &&
            !shown.end.isAfter(fineCovers.end))
        ? _fine!
        : result;
    final bucket = _bucketOf(data);
    final gap = gapThreshold(bucket);
    // x is minutes from local midnight of the range's first day, so the time
    // labels land on round clock times.
    final firstDay = range.start.toLocal();
    final origin = DateTime(firstDay.year, firstDay.month, firstDay.day);
    final originMs = origin.millisecondsSinceEpoch;
    double toX(DateTime d) => (d.millisecondsSinceEpoch - originMs) / 60000.0;
    final minX = toX(shown.start);
    final maxX = toX(shown.end);
    var visibleMin = double.infinity, visibleMax = double.negativeInfinity;
    var visibleCount = 0;

    final lines = <LineChartBarData>[];
    final legend = <Widget>[];
    // Per line: label parts for the tooltip.
    final lineInfo = <({Color color, String name, SensorParameter p})>[];
    var colorIdx = 0;

    for (final entry in data.series.entries) {
      final name = nameById[entry.key] ?? entry.key;
      for (final p in _parameters) {
        final values = entry.value.valuesFor(p);
        final spots = <FlSpot>[];
        DateTime? previous;
        for (var i = 0; i < entry.value.length; i++) {
          final v = values[i];
          if (v == null) continue;
          final time = entry.value.times[i];
          // Break the line across missing data instead of drawing through it.
          if (previous != null && time.difference(previous) > gap) {
            spots.add(FlSpot.nullSpot);
          }
          final x = toX(time);
          spots.add(FlSpot(x, v));
          previous = time;
          if (x >= minX && x <= maxX) {
            visibleMin = math.min(visibleMin, v);
            visibleMax = math.max(visibleMax, v);
            visibleCount++;
          }
        }
        if (spots.isEmpty) continue;
        final color = _palette[colorIdx % _palette.length];
        colorIdx++;
        lines.add(
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: color,
            barWidth: 2,
            // Dots once the window is narrow enough to tell them apart.
            dotData: const FlDotData(show: false),
          ),
        );
        lineInfo.add((color: color, name: name, p: p));
        final unit = unitOf(p);
        legend.add(
          _legendItem(
            color,
            '$name · ${t.parameterLabel(p)}${unit.isEmpty ? '' : ' ($unit)'}',
          ),
        );
      }
    }
    if (lines.isEmpty) return Center(child: Text(t.noData));
    if (visibleCount > 0 && visibleCount < 40 * lines.length) {
      for (var i = 0; i < lines.length; i++) {
        lines[i] = lines[i].copyWith(dotData: const FlDotData(show: true));
      }
    }

    final scheme = Theme.of(context).colorScheme;
    final spanMinutes = maxX - minX;
    final step = _niceStepMinutes(spanMinutes);
    final multiDay = spanMinutes > 36 * 60;
    final avgLabel = averagingLabel(t, bucket);
    // The value axis fits what is on screen.
    final yAxis = visibleCount == 0
        ? null
        : niceValueAxis(visibleMin, visibleMax);
    final zoomed = _window != null;
    final atStart = !shown.start.isAfter(range.start);
    final atEnd = !shown.end.isBefore(range.end);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 2,
            children: [
              Text(
                zoomed
                    ? '${t.averaging}: $avgLabel · '
                          '${ltr('${formatDateTime(context, shown.start.toLocal())} – ${formatDateTime(context, shown.end.toLocal())}')}'
                    : '${t.averaging}: $avgLabel · ${t.zoomHint}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              // Earlier is on the left, like the chart, in Hebrew too.
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: t.panEarlier,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_left),
                      onPressed: zoomed && !atStart ? () => _panBy(-0.5) : null,
                    ),
                    IconButton(
                      tooltip: t.zoomOut,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.zoom_out),
                      onPressed: zoomed ? () => _zoomBy(2, 0.5) : null,
                    ),
                    IconButton(
                      tooltip: t.zoomIn,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.zoom_in),
                      onPressed:
                          shown.end.difference(shown.start) > kMinChartWindow
                          ? () => _zoomBy(0.5, 0.5)
                          : null,
                    ),
                    IconButton(
                      tooltip: t.panLater,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_right),
                      onPressed: zoomed && !atEnd ? () => _panBy(0.5) : null,
                    ),
                    IconButton(
                      tooltip: t.zoomReset,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.zoom_out_map),
                      onPressed: zoomed
                          ? () {
                              setState(_clearZoom);
                              _hover.value = null;
                            }
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 2,
          child: _refining ? const LinearProgressIndicator() : null,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
            // Charts always read left to right, even in Hebrew.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: LayoutBuilder(
                builder: (context, box) {
                  // Plot width: the y labels on the left, a little on the right.
                  _plotWidth = math.max(1, box.maxWidth - _plotLeft - 4);
                  return Listener(
                    onPointerSignal: _onPointerSignal,
                    onPointerPanZoomStart: (_) => _lastPanZoomScale = 1,
                    onPointerPanZoomUpdate: _onPanZoomUpdate,
                    onPointerDown: (e) {
                      if (e.kind == PointerDeviceKind.touch) {
                        _touches[e.pointer] = e.localPosition;
                        if (_touches.length == 2) _hover.value = null;
                      }
                    },
                    onPointerMove: _onPointerMove,
                    onPointerUp: (e) => _touches.remove(e.pointer),
                    onPointerCancel: (e) => _touches.remove(e.pointer),
                    child: Stack(
                      // Fill the space: the chart is the only content that sizes it.
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: Semantics(
                            label: AppLocalizations.of(context).chartHint,
                            child: LineChart(
                              LineChartData(
                                minX: minX,
                                maxX: maxX,
                                minY: yAxis?.min,
                                maxY: yAxis?.max,
                                // Lines run past the window's edges; draw only inside.
                                clipData: const FlClipData.all(),
                                lineBarsData: lines,
                                lineTouchData: LineTouchData(
                                  // The values go in the corner box (below); the chart
                                  // itself only marks the touched points.
                                  touchTooltipData: LineTouchTooltipData(
                                    getTooltipItems: (touched) => [
                                      for (final _ in touched) null,
                                    ],
                                  ),
                                  touchCallback: (event, response) {
                                    final spots = response?.lineBarSpots;
                                    final at = event.localPosition;
                                    if (!event.isInterestedForInteractions ||
                                        spots == null ||
                                        spots.isEmpty ||
                                        at == null) {
                                      _hover.value = null;
                                      return;
                                    }
                                    _hover.value = _Hover(spots, at.dx);
                                  },
                                ),
                                titlesData: FlTitlesData(
                                  topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  leftTitles: AxisTitles(
                                    axisNameWidget: Text(
                                      _axisName(),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    axisNameSize: 18,
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: 40,
                                      interval: yAxis?.step,
                                    ),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      reservedSize: multiDay ? 30 : 34,
                                      interval: step,
                                      // Only round times; the window's own edges
                                      // would crowd the next label.
                                      minIncluded: false,
                                      maxIncluded: false,
                                      getTitlesWidget: (value, meta) {
                                        final ts = origin.add(
                                          Duration(minutes: value.round()),
                                        );
                                        final label = step >= 1440
                                            ? formatDate(context, ts)
                                            : (spanMinutes > 24 * 60
                                                  ? '${formatDate(context, ts)}\n${formatTime(ts)}'
                                                  : formatTime(ts));
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            top: 6,
                                          ),
                                          child: Text(
                                            label,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 10,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                gridData: FlGridData(
                                  show: true,
                                  verticalInterval: step,
                                  horizontalInterval: yAxis?.step,
                                ),
                                borderData: FlBorderData(show: true),
                              ),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<_Hover?>(
                          valueListenable: _hover,
                          builder: (context, hover, _) {
                            if (hover == null) return const SizedBox.shrink();
                            // The box's width from the last frame: a size can't be
                            // read while building (debug builds throw, and the box
                            // flickered as a red error panel).
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              final box =
                                  _hoverBoxKey.currentContext
                                          ?.findRenderObject()
                                      as RenderBox?;
                              if (box != null && box.hasSize) {
                                _hoverBoxWidth = box.size.width;
                              }
                            });
                            final right = hoverBoxOnRight(
                              pointerX: hover.x,
                              boxLeft: _plotLeft,
                              boxWidth: _hoverBoxWidth,
                            );
                            return Positioned(
                              top: 4,
                              left: right ? null : _plotLeft,
                              right: right ? 4 : null,
                              // Left to right like the chart (and the old tooltip): a date,
                              // a sensor name and a number keep their order in Hebrew.
                              child: IgnorePointer(
                                child: _hoverBox(
                                  hover.spots,
                                  lineInfo,
                                  origin,
                                  scheme,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          // Many lines scroll in the legend instead of squeezing the chart.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 80),
            child: SingleChildScrollView(
              child: SizedBox(
                width: double.infinity,
                child: Wrap(spacing: 12, runSpacing: 4, children: legend),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Y axis caption: the single unit when all chosen parameters share one.
  String _axisName() {
    final units = _parameters.map(unitOf).toSet();
    if (units.length == 1) {
      final u = units.first;
      return u.isEmpty ? 'AQI' : u;
    }
    return '';
  }

  /// A readable gap between time labels for a range of [spanMinutes].
  double _niceStepMinutes(double spanMinutes) {
    const steps = [
      10.0, 15, 30, 60, 120, 180, 360, 720, 1440, 2880, 10080, 20160, //
    ];
    for (final s in steps) {
      if (spanMinutes / s <= 6) return s.toDouble();
    }
    return 43200;
  }

  /// Where the plot starts: the y-axis labels and name take this much.
  static const double _plotLeft = 62;
  static const double _hoverMaxWidth = 260;

  /// The time and each touched line's value, in a box at the chart's top
  /// corner.
  Widget _hoverBox(
    List<LineBarSpot> spots,
    List<({Color color, String name, SensorParameter p})> info,
    DateTime start,
    ColorScheme scheme,
  ) {
    final t = AppLocalizations.of(context);
    final time = start.add(Duration(minutes: spots.first.x.round()));
    final base = TextStyle(color: scheme.onSurface, fontSize: 12);
    return Container(
      key: _hoverBoxKey,
      constraints: const BoxConstraints(maxWidth: _hoverMaxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatDateTime(context, time),
            style: base.copyWith(fontWeight: FontWeight.w700),
          ),
          for (final spot in spots)
            if (spot.barIndex < info.length)
              Builder(
                builder: (context) {
                  final line = info[spot.barIndex];
                  final unit = unitOf(line.p);
                  final value = line.p == SensorParameter.aqi
                      ? spot.y.round().toString()
                      : spot.y.toStringAsFixed(1);
                  return Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '● ',
                          style: TextStyle(color: line.color, fontSize: 14),
                        ),
                        TextSpan(
                          text:
                              '${line.name} · ${t.parameterLabel(line.p)}: '
                              '${ltr('$value${unit.isEmpty ? '' : ' $unit'}')}',
                          style: base,
                        ),
                      ],
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

/// The touched points and where the pointer is (from the chart's left edge).
class _Hover {
  final List<LineBarSpot> spots;
  final double x;
  const _Hover(this.spots, this.x);
}

/// The corner box sits at the top left of the plot, and moves to the top
/// right while the pointer is under it, so it never hides what is pointed at.
/// A value axis from [lo] to [hi] (what is on screen), widened a little and
/// to round numbers, with the gap between its labels.
({double min, double max, double step}) niceValueAxis(double lo, double hi) {
  var span = hi - lo;
  if (span <= 0) span = math.max(hi.abs() * 0.1, 1);
  final raw = span / 5;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  final step = [
    1.0,
    2,
    2.5,
    5,
    10,
  ].map((m) => m * magnitude).firstWhere((s) => s >= raw);
  var min = ((lo - span * 0.05) / step).floor() * step;
  final max = ((hi + span * 0.05) / step).ceil() * step;
  // Values that can't go below zero keep a zero floor.
  if (lo >= 0 && min < 0) min = 0;
  return (min: min, max: max == min ? min + step : max, step: step);
}

bool hoverBoxOnRight({
  required double pointerX,
  required double boxLeft,
  required double boxWidth,
}) => pointerX <= boxLeft + boxWidth + 8;
