// Graphs Screen - time-series charts of sensor data.
//
// Pick sensors (grouped by area), parameters, a time range (presets or a custom
// date and time range) and an averaging (every reading, 5/10/30 min, 1 h, 1 day).
// One line is drawn per (sensor x parameter). The server averages the readings
// into buckets, so long ranges stay complete and fast.

import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/api_client.dart';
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
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _result = null;
        _error = e.message;
        _loading = false;
      });
    }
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
      body: Column(
        children: [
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
          Expanded(child: _buildChart(t, provider)),
        ],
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
    final bucket = Averaging.values.firstWhere(
      (a) => a.apiName == result.bucket,
      orElse: () => Averaging.raw,
    );
    final gap = gapThreshold(bucket);
    final startMs = range.start.millisecondsSinceEpoch;
    double toX(DateTime d) => (d.millisecondsSinceEpoch - startMs) / 60000.0;
    final maxX = toX(range.end);

    final lines = <LineChartBarData>[];
    final legend = <Widget>[];
    // Per line: label parts for the tooltip.
    final lineInfo = <({Color color, String name, SensorParameter p})>[];
    var colorIdx = 0;

    for (final entry in result.series.entries) {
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
          spots.add(FlSpot(toX(time), v));
          previous = time;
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
            dotData: FlDotData(show: spots.length < 40),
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

    final scheme = Theme.of(context).colorScheme;
    final spanMinutes = maxX;
    final step = _niceStepMinutes(spanMinutes);
    final multiDay = spanMinutes > 36 * 60;
    final avgLabel = averagingLabel(t, bucket);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${t.averaging}: $avgLabel',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
            // Charts always read left to right, even in Hebrew.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Stack(
                // Fill the space: the chart is the only content that sizes it.
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: Semantics(
                      label: AppLocalizations.of(context).chartHint,
                      child: LineChart(
                        LineChartData(
                          minX: 0,
                          maxX: maxX,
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
                              sideTitles: const SideTitles(
                                showTitles: true,
                                reservedSize: 40,
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: multiDay ? 30 : 34,
                                interval: step,
                                getTitlesWidget: (value, meta) {
                                  final ts = range.start
                                      .add(Duration(minutes: value.round()))
                                      .toLocal();
                                  final label = step >= 1440
                                      ? formatDate(context, ts)
                                      : (spanMinutes > 24 * 60
                                            ? '${formatDate(context, ts)}\n${formatTime(ts)}'
                                            : formatTime(ts));
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      label,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          gridData: const FlGridData(show: true),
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
                            _hoverBoxKey.currentContext?.findRenderObject()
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
                            range.start,
                            scheme,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(spacing: 12, runSpacing: 4, children: legend),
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
bool hoverBoxOnRight({
  required double pointerX,
  required double boxLeft,
  required double boxWidth,
}) => pointerX <= boxLeft + boxWidth + 8;
