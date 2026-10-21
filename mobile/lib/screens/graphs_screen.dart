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
  const GraphsScreen({super.key});

  @override
  State<GraphsScreen> createState() => _GraphsScreenState();
}

class _GraphsScreenState extends State<GraphsScreen> {
  final ApiClient _api = ApiClient();

  HistorySelection _selection = const HistorySelection();
  Set<String> _sensorIds = {};
  final Set<SensorParameter> _parameters = {SensorParameter.aqi};

  bool _loading = false;
  String? _error;
  AggregateResult? _result;
  ({DateTime start, DateTime end})? _range;
  int _requestId = 0;
  Timer? _debounce;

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
        centerTitle: true,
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
    if (_loading) return const Center(child: CircularProgressIndicator());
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
              child: Semantics(
                label: AppLocalizations.of(context).chartHint,
                child: LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: maxX,
                    lineBarsData: lines,
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        maxContentWidth: 260,
                        tooltipRoundedRadius: 4,
                        tooltipPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        tooltipBorder: BorderSide(color: scheme.outline),
                        // Opaque surface with normal text color: readable in
                        // light and dark themes.
                        getTooltipColor: (_) => scheme.surfaceContainerHighest,
                        getTooltipItems: (touched) {
                          return [
                            for (var i = 0; i < touched.length; i++)
                              _tooltipItem(
                                touched[i],
                                lineInfo,
                                i == 0,
                                range.start,
                                scheme,
                              ),
                          ];
                        },
                      ),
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

  LineTooltipItem _tooltipItem(
    LineBarSpot spot,
    List<({Color color, String name, SensorParameter p})> info,
    bool first,
    DateTime start,
    ColorScheme scheme,
  ) {
    final line = info[spot.barIndex];
    final time = start.add(Duration(minutes: spot.x.round()));
    final unit = unitOf(line.p);
    final value = line.p == SensorParameter.aqi
        ? spot.y.round().toString()
        : spot.y.toStringAsFixed(1);
    final text =
        '${line.name} · ${AppLocalizations.of(context).parameterLabel(line.p)}: $value${unit.isEmpty ? '' : ' $unit'}';
    final base = TextStyle(color: scheme.onSurface, fontSize: 12);
    return LineTooltipItem(
      first ? '${formatDateTime(context, time)}\n' : '',
      base.copyWith(fontWeight: FontWeight.w700),
      textAlign: TextAlign.start,
      children: [
        TextSpan(
          text: '● ',
          style: TextStyle(color: line.color, fontSize: 14),
        ),
        TextSpan(text: text, style: base),
      ],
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
