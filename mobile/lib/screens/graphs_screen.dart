// Graphs Screen - time-series charts of sensor data.
//
// Lets the user pick one or more sensors and one or more parameters and plots
// them together on a single grid over a chosen window (hours / day / week).
// One line is drawn per (sensor × parameter) combination.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';

enum _Range { hours, day, week }

class GraphsScreen extends StatefulWidget {
  const GraphsScreen({super.key});

  @override
  State<GraphsScreen> createState() => _GraphsScreenState();
}

class _GraphsScreenState extends State<GraphsScreen> {
  final ApiClient _api = ApiClient();

  final Set<String> _sensorIds = {};
  final Set<SensorParameter> _parameters = {SensorParameter.aqi};
  _Range _range = _Range.day;

  bool _loading = false;
  // sensorId -> readings (oldest first)
  final Map<String, List<Reading>> _data = {};

  static const List<Color> _palette = [
    Color(0xFF1F77B4),
    Color(0xFFFF7F0E),
    Color(0xFF2CA02C),
    Color(0xFFD62728),
    Color(0xFF9467BD),
    Color(0xFF8C564B),
    Color(0xFFE377C2),
    Color(0xFF17BECF),
  ];

  Duration get _rangeDuration {
    switch (_range) {
      case _Range.hours:
        return const Duration(hours: 6);
      case _Range.day:
        return const Duration(days: 1);
      case _Range.week:
        return const Duration(days: 7);
    }
  }

  Future<void> _reload() async {
    if (_sensorIds.isEmpty || _parameters.isEmpty) {
      setState(() => _data.clear());
      return;
    }
    setState(() => _loading = true);
    final now = DateTime.now().toUtc();
    final start = now.subtract(_rangeDuration);
    try {
      // Fetch all selected sensors' history in parallel instead of one at a
      // time — with several sensors selected this was the dominant latency
      // cost on this screen. A failure for one sensor shouldn't drop the
      // others, so each fetch is caught individually.
      final ids = _sensorIds.toList();
      final results = await Future.wait(ids.map((id) async {
        try {
          final readings = await _api.fetchSensorReadingsHistory(
            id,
            startTime: start,
            endTime: now,
            limit: 1000,
          );
          readings.sort((a, b) => a.timestamp.compareTo(b.timestamp));
          return readings;
        } catch (_) {
          return const <Reading>[];
        }
      }));
      for (var i = 0; i < ids.length; i++) {
        _data[ids[i]] = results[i];
      }
      // Drop any de-selected sensors from the cache.
      _data.removeWhere((k, _) => !_sensorIds.contains(k));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final sensors = context.watch<SensorProvider>().sensors;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.graphsTitle),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Range selector
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SegmentedButton<_Range>(
                  segments: [
                    ButtonSegment(value: _Range.hours, label: Text(t.rangeHours)),
                    ButtonSegment(value: _Range.day, label: Text(t.rangeDay)),
                    ButtonSegment(value: _Range.week, label: Text(t.rangeWeek)),
                  ],
                  selected: {_range},
                  onSelectionChanged: (s) {
                    setState(() => _range = s.first);
                    _reload();
                  },
                ),
              ],
            ),
          ),
          // Parameter chips
          _chipsRow(
            label: t.selectParameters,
            child: Wrap(
              spacing: 6,
              children: SensorParameter.values.map((p) {
                return FilterChip(
                  label: Text(p.key),
                  selected: _parameters.contains(p),
                  onSelected: (sel) {
                    setState(() {
                      sel ? _parameters.add(p) : _parameters.remove(p);
                    });
                  },
                );
              }).toList(),
            ),
          ),
          // Sensor chips
          _chipsRow(
            label: t.selectSensors,
            child: Wrap(
              spacing: 6,
              children: sensors.map((s) {
                return FilterChip(
                  label: Text(s.name, overflow: TextOverflow.ellipsis),
                  selected: _sensorIds.contains(s.id),
                  onSelected: (sel) {
                    setState(() {
                      sel ? _sensorIds.add(s.id) : _sensorIds.remove(s.id);
                    });
                    _reload();
                  },
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildChart(t, sensors)),
        ],
      ),
    );
  }

  Widget _chipsRow({required String label, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _buildChart(AppLocalizations t, List sensors) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_sensorIds.isEmpty || _parameters.isEmpty || _data.isEmpty) {
      return Center(child: Text(t.noData));
    }

    // Build a line per (sensor × parameter). X is minutes since window start.
    final lines = <LineChartBarData>[];
    final legend = <Widget>[];
    DateTime? minTime;
    for (final readings in _data.values) {
      if (readings.isNotEmpty) {
        final first = readings.first.timestamp;
        if (minTime == null || first.isBefore(minTime)) minTime = first;
      }
    }
    if (minTime == null) return Center(child: Text(t.noData));

    int colorIdx = 0;
    final nameById = {
      for (final s in sensors) s.id as String: s.name as String,
    };

    for (final entry in _data.entries) {
      final sensorName = nameById[entry.key] ?? entry.key;
      for (final p in _parameters) {
        final spots = <FlSpot>[];
        for (final r in entry.value) {
          final v = r.valueFor(p);
          if (v == null) continue;
          final x =
              r.timestamp.difference(minTime).inMinutes.toDouble();
          spots.add(FlSpot(x, v));
        }
        if (spots.isEmpty) continue;
        final color = _palette[colorIdx % _palette.length];
        colorIdx++;
        lines.add(LineChartBarData(
          spots: spots,
          isCurved: false,
          color: color,
          barWidth: 2,
          dotData: const FlDotData(show: false),
        ));
        legend.add(_legendItem(color, '$sensorName · ${p.key}'));
      }
    }

    if (lines.isEmpty) return Center(child: Text(t.noData));

    final fmt = DateFormat('MM-dd HH:mm');
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: LineChart(
              LineChartData(
                lineBarsData: lines,
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      interval: _bottomInterval(),
                      getTitlesWidget: (value, meta) {
                        final ts = minTime!
                            .add(Duration(minutes: value.toInt()))
                            .toLocal();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(fmt.format(ts),
                              style: const TextStyle(fontSize: 10)),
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
        Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(spacing: 12, runSpacing: 4, children: legend),
        ),
      ],
    );
  }

  double _bottomInterval() {
    switch (_range) {
      case _Range.hours:
        return 90; // ~1.5h
      case _Range.day:
        return 360; // 6h
      case _Range.week:
        return 1440; // 1 day
    }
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
