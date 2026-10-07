// Table Screen - tabular view of sensor data for everyone (no login).
//
// Two modes:
//  - Current: latest reading for every sensor (from SensorProvider).
//  - History: pick a sensor + time range (hours/day/week) and list past rows.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/sensor_status.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

enum _Range { hours, day, week }

class TableScreen extends StatefulWidget {
  const TableScreen({super.key});

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  final ApiClient _api = ApiClient();
  bool _historyMode = false;

  String? _selectedSensorId;
  _Range _range = _Range.day;
  bool _loading = false;
  List<Reading> _history = [];
  String? _historyError;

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

  Future<void> _loadHistory() async {
    if (_selectedSensorId == null) return;
    setState(() {
      _loading = true;
      _historyError = null;
    });
    try {
      final now = DateTime.now().toUtc();
      final readings = await _api.fetchSensorReadingsHistory(
        _selectedSensorId!,
        startTime: now.subtract(_rangeDuration),
        endTime: now,
        limit: 1000,
      );
      // Newest first for table readability.
      readings.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      setState(() => _history = readings);
    } catch (e) {
      setState(() {
        _history = [];
        _historyError = e.toString();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.tableTitle),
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
            child: _historyMode ? _buildHistory(t) : _buildCurrent(t),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrent(AppLocalizations t) {
    return Consumer<SensorProvider>(
      builder: (context, provider, _) {
        final sensors =
            provider.sensors.where((s) => s.latestReading != null).toList();
        if (sensors.isEmpty) {
          return Center(child: Text(t.noSensors));
        }
        return SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                DataColumn(label: Text(t.sensor)),
                const DataColumn(label: Text('AQI')),
                const DataColumn(label: Text('PM2.5')),
                const DataColumn(label: Text('PM10')),
                DataColumn(label: Text('${t.estTemperature} (°C)')),
                DataColumn(label: Text('${t.relHumidity} (%)')),
                DataColumn(label: Text(t.status)),
              ],
              rows: sensors.map((s) {
                final r = s.latestReading!;
                return DataRow(cells: [
                  DataCell(Text(s.name)),
                  DataCell(Text('${r.aqiValue}')),
                  DataCell(Text(_f(r.pm25))),
                  DataCell(Text(_f(r.pm10))),
                  DataCell(Text(_f(r.temperatureCelsius))),
                  DataCell(Text(_f(r.humidity))),
                  DataCell(_statusChip(r.healthStatus)),
                ]);
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistory(AppLocalizations t) {
    final sensors = context.watch<SensorProvider>().sensors;
    final fmt = DateFormat('MM-dd HH:mm');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  hint: Text(t.sensor),
                  value: _selectedSensorId,
                  items: sensors
                      .map((Sensor s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(s.name, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _selectedSensorId = v);
                    _loadHistory();
                  },
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<_Range>(
                value: _range,
                items: [
                  DropdownMenuItem(value: _Range.hours, child: Text(t.rangeHours)),
                  DropdownMenuItem(value: _Range.day, child: Text(t.rangeDay)),
                  DropdownMenuItem(value: _Range.week, child: Text(t.rangeWeek)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _range = v);
                  _loadHistory();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _history.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _historyError != null
                              ? 'Error: $_historyError'
                              : t.noData,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.vertical,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: [
                            DataColumn(label: Text(t.time)),
                            const DataColumn(label: Text('AQI')),
                            const DataColumn(label: Text('PM2.5 A/B')),
                            const DataColumn(label: Text('PM2.5')),
                            const DataColumn(label: Text('PM10')),
                            DataColumn(label: Text(t.temperature)),
                            DataColumn(label: Text(t.humidity)),
                          ],
                          rows: _history.map((r) {
                            return DataRow(cells: [
                              DataCell(Text(fmt.format(r.timestamp.toLocal()))),
                              DataCell(Text('${r.aqiValue}')),
                              DataCell(Text('${_f(r.pm25A)}/${_f(r.pm25B)}')),
                              DataCell(Text(_f(r.pm25))),
                              DataCell(Text(_f(r.pm10))),
                              DataCell(Text(_f(r.temperatureCelsius))),
                              DataCell(Text(_f(r.humidity))),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _statusChip(String status) {
    final t = AppLocalizations.of(context);
    return Text(
      statusTitle(t, status),
      style: TextStyle(
        color: statusColor(context, status),
        fontSize: 12,
        fontWeight: status == 'ok' ? FontWeight.w400 : FontWeight.w700,
      ),
    );
  }

  static String _f(double? v) => v == null ? '—' : v.toStringAsFixed(1);
}
