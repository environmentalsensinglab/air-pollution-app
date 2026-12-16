// Table tab - sensor data for everyone (no login).
//
// Two modes:
//  - Current: the sensor list, every sensor with its AQI color; tapping one
//    opens its details at the bottom of the screen.
//  - History: one sensor (chosen by city, then sensor), any time range,
//    averaged into buckets (every reading, 5/10/30 min, 1 h, 1 day) by the
//    server. Newest rows first.

import 'dart:async';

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
import 'package:mobile/widgets/sensor_list_view.dart';
import 'package:mobile/widgets/skeleton.dart';

class TableScreen extends StatefulWidget {
  const TableScreen({super.key});

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  final ApiClient _api = ApiClient();
  bool _historyMode = false;

  // History mode
  HistorySelection _selection = const HistorySelection();
  Set<String> _sensorIds = {};
  bool _loading = false;
  String? _error;
  AggregateSeries? _series;
  Averaging _usedAveraging = Averaging.raw;
  int _requestId = 0;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _loadHistory);
  }

  Future<void> _loadHistory() async {
    final request = ++_requestId;
    if (_sensorIds.isEmpty) {
      setState(() {
        _series = null;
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
      if (!mounted || request != _requestId) return;
      setState(() {
        _series = result.series[_sensorIds.first];
        _usedAveraging = Averaging.values.firstWhere(
          (a) => a.apiName == result.bucket,
          orElse: () => Averaging.raw,
        );
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _series = null;
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.tableTitle),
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
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, label: Text(t.current)),
                    ButtonSegment(value: true, label: Text(t.history)),
                  ],
                  selected: {_historyMode},
                  onSelectionChanged: (s) =>
                      setState(() => _historyMode = s.first),
                ),
              ],
            ),
          ),
          Expanded(
            child: _historyMode ? _buildHistory(t) : const SensorListView(),
          ),
        ],
      ),
    );
  }

  Widget _buildHistory(AppLocalizations t) {
    final provider = context.watch<SensorProvider>();
    return Column(
      children: [
        HistoryControls(
          selection: _selection,
          onChanged: (s) {
            setState(() => _selection = s);
            _scheduleReload();
          },
        ),
        CitySensorPicker(
          sensors: provider.sensors,
          boxes: provider.boxes,
          selected: _sensorIds.isEmpty ? null : _sensorIds.first,
          onChanged: (id) {
            setState(() => _sensorIds = {id});
            _scheduleReload();
          },
        ),
        const Divider(height: 1),
        Expanded(child: _buildHistoryBody(t)),
      ],
    );
  }

  Widget _buildHistoryBody(AppLocalizations t) {
    if (_loading) return const SkeletonTable();
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    final series = _series;
    if (_sensorIds.isEmpty) {
      return Center(child: Text(t.pickSensor));
    }
    if (series == null || series.length == 0) {
      return Center(child: Text(t.noData));
    }
    final aqi = series.valuesFor(SensorParameter.aqi);
    final pm25 = series.valuesFor(SensorParameter.pm25);
    final pm10 = series.valuesFor(SensorParameter.pm10);
    final temp = series.valuesFor(SensorParameter.temperature);
    final rh = series.valuesFor(SensorParameter.humidity);
    // Newest first.
    final order = List<int>.generate(series.length, (i) => series.length - 1 - i);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${t.averaging}: ${averagingLabel(t, _usedAveraging)}  ·  ${series.length} ${t.rows}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  DataColumn(label: Text(t.time)),
                  const DataColumn(label: Text('AQI')),
                  const DataColumn(label: Text('PM2.5 (µg/m³)')),
                  const DataColumn(label: Text('PM10 (µg/m³)')),
                  DataColumn(label: Text('${t.estTemperature} (°C)')),
                  DataColumn(label: Text('${t.relHumidity} (%)')),
                ],
                rows: [
                  for (final i in order)
                    DataRow(cells: [
                      DataCell(Text(formatDateTime(context, series.times[i]))),
                      DataCell(Text(aqi[i] == null ? '-' : aqi[i]!.round().toString())),
                      DataCell(Text(_f(pm25[i]))),
                      DataCell(Text(_f(pm10[i]))),
                      DataCell(Text(_f(temp[i]))),
                      DataCell(Text(_f(rh[i], 0))),
                    ]),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _f(double? v, [int digits = 1]) =>
      v == null ? '-' : v.toStringAsFixed(digits);
}
