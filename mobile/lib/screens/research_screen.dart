// Research data (researchers and administrators): choose sensors, days,
// averaging and columns, look at a preview, then download a CSV or JSON file
// of our data, or a script that also fetches from PurpleAir what we don't
// hold.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/research/research_api.dart';
import 'package:mobile/core/utils/download.dart' as download;
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/account/change_password_screen.dart';
import 'package:mobile/screens/admin/admin_home_screen.dart';
import 'package:mobile/widgets/account_form.dart';

/// Averaging choices, as the server names them.
const researchBuckets = ['raw', '10m', '30m', '1h', '6h', '1d'];

const _timeZones = ['Asia/Jerusalem', 'UTC'];

/// Most per-sensor lines a chart shows; the table and the file have them all.
const _chartMaxLines = 8;

const List<Color> _palette = [
  Color(0xFF1F77B4),
  Color(0xFFE08A00),
  Color(0xFF2CA02C),
  Color(0xFFD62728),
  Color(0xFF9467BD),
  Color(0xFF8C564B),
  Color(0xFFD6579B),
  Color(0xFF0F9AAE),
];

final _extraFieldPattern = RegExp(r'^[a-z0-9_.]{1,40}$');

class ResearchScreen extends StatefulWidget {
  const ResearchScreen({super.key, this.api});

  /// For tests.
  final ResearchApi? api;

  @override
  State<ResearchScreen> createState() => _ResearchScreenState();
}

class _ResearchScreenState extends State<ResearchScreen> {
  late final ResearchApi _api = widget.api ?? ResearchApi();

  bool _loading = true;
  Object? _loadError;
  List<ResearchField> _fields = [];
  List<ResearchSensor> _sensors = [];

  final Set<int> _chosen = {};
  final List<int> _notOurs = []; // PurpleAir indexes we don't hold (script only)
  late DateTime _from;
  late DateTime _to;
  String _bucket = '1h';
  String _timeZone = 'Asia/Jerusalem';
  final Set<String> _columns = {};
  final _extraFields = TextEditingController();
  final _indexInput = TextEditingController();
  String? _indexError;

  bool _busy = false;
  String? _message;
  bool _messageIsError = true;
  ResearchPreview? _preview;
  String? _chartField;

  @override
  void initState() {
    super.initState();
    final today = _today();
    _to = today;
    _from = today.subtract(const Duration(days: 6));
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _extraFields.dispose();
    _indexInput.dispose();
    super.dispose();
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        auth.authorized(_api.fields),
        auth.authorized(_api.sensors),
      ]);
      if (!mounted) return;
      setState(() {
        _fields = results[0] as List<ResearchField>;
        _sensors = results[1] as List<ResearchSensor>;
        _columns
          ..clear()
          ..addAll(_fields.where((f) => f.isDefault).map((f) => f.name));
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  // ------------------------------------------------------------ the choice

  List<String> get _orderedColumns =>
      [for (final f in _fields) if (_columns.contains(f.name)) f.name];

  ResearchQuery _query({bool withNotOurs = false}) => ResearchQuery(
        sensors: [..._chosen.toList()..sort(), if (withNotOurs) ..._notOurs],
        from: _from,
        to: _to,
        bucket: _bucket,
        fields: _orderedColumns,
        timeZone: _timeZone,
      );

  List<String> get _extras => _extraFields.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  bool get _extrasValid =>
      _extras.length <= 20 && _extras.every(_extraFieldPattern.hasMatch);

  /// Why the choice can't be sent yet, or null.
  String? _problem(AppLocalizations t, {required bool script}) {
    if (_chosen.isEmpty && !(script && _notOurs.isNotEmpty)) return t.resNeedSensor;
    if (_columns.isEmpty) return t.resNeedField;
    if (_to.isBefore(_from)) return t.resBadDays;
    if (script && !_extrasValid) return t.resExtraFieldsBad;
    return null;
  }

  void _setBucket(String bucket) {
    setState(() {
      _bucket = bucket;
      if (bucket != 'raw') {
        // Per-reading values (flags, status) can't be averaged.
        final perReading = {for (final f in _fields) if (!f.averaged) f.name};
        _columns.removeAll(perReading);
      }
    });
  }

  void _addIndex(AppLocalizations t) {
    final value = int.tryParse(_indexInput.text.trim());
    if (value == null || value <= 0) {
      setState(() => _indexError = t.resBadIndex);
      return;
    }
    setState(() {
      _indexError = null;
      _indexInput.clear();
      if (_sensors.any((s) => s.index == value)) {
        _chosen.add(value);
      } else if (!_notOurs.contains(value)) {
        _notOurs.add(value);
      }
    });
  }

  // --------------------------------------------------------------- actions

  String _errorText(AppLocalizations t, Object e) {
    if (e is AuthError) {
      if (e.code == 'rate_limited') {
        final minutes = ((e.retryAfter ?? 60) / 60).ceil().clamp(1, 999);
        return t.resTooManyExports(minutes);
      }
      if (e.code == 'password_change_required') return t.resMustChangePassword;
      if (e.status == 404) return t.resNotFound;
      if (e.status == 422) return t.resInvalid;
    }
    return authErrorText(t, e);
  }

  Future<void> _run(Future<void> Function(AuthProvider auth) action) async {
    final auth = context.read<AuthProvider>();
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action(auth);
    } catch (e) {
      if (mounted) {
        setState(() {
          _message = _errorText(t, e);
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showPreview() => _run((auth) async {
        final preview = await auth.authorized((token) => _api.preview(token, _query()));
        if (!mounted) return;
        final numeric = _numericColumns(preview);
        setState(() {
          _preview = preview;
          _chartField = numeric.contains(_chartField)
              ? _chartField
              : (numeric.isEmpty ? null : numeric.first);
        });
      });

  Future<void> _download({String format = 'csv', bool script = false}) {
    final t = AppLocalizations.of(context);
    return _run((auth) async {
      final url = await auth.authorized((token) => _api.downloadLink(
            token,
            _query(withNotOurs: script),
            format: format,
            script: script,
            extraFields: script ? _extras : const [],
          ));
      final started = download.startDownload(url);
      if (!mounted) return;
      setState(() {
        _message = started ? t.resDownloadStarted : t.resWebOnly;
        _messageIsError = !started;
      });
    });
  }

  List<String> _numericColumns(ResearchPreview p) => [
        for (final c in p.columns)
          if (_columns.contains(c) && p.rows.any((r) => r[c] is num)) c
      ];

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final auth = context.watch<AuthProvider>();
    final Widget body;
    if (auth.mustChangePassword) {
      body = _centered([
        Text(t.resMustChangePassword, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const ChangePasswordScreen(required: true))),
          child: Text(t.changePassword),
        ),
      ]);
    } else if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_loadError != null) {
      body = _centered([
        Text(_errorText(t, _loadError!), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: _load, child: Text(t.resRetry)),
      ]);
    } else {
      body = _form(context, t);
    }
    final admin = auth.account?.role == 'admin';
    return Scaffold(
      appBar: AppBar(
        title: Text(t.resTitle),
        actions: [
          if (admin)
            IconButton(
              tooltip: t.adminOptions,
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: _openAdmin,
            ),
        ],
      ),
      body: body,
    );
  }

  /// Administrators reach the admin pages from here (no tab of their own,
  /// so the bottom bar never has more than six tabs).
  void _openAdmin() => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AdminHomeScreen()),
      );

  Widget _centered(List<Widget> children) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );

  Widget _form(BuildContext context, AppLocalizations t) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              if (context.read<AuthProvider>().account?.role == 'admin') ...[
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: Text(t.adminOptions),
                    subtitle: Text(t.adminOptionsHint),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _openAdmin,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(t.resIntro, style: theme.textTheme.bodyMedium),
              _section(t.resSensors),
              _sensorPicker(t),
              _section(t.resDates),
              _dates(t),
              _section(t.averaging),
              _choices<String>(
                researchBuckets,
                _bucket,
                (b) => _bucketLabel(t, b),
                _setBucket,
              ),
              _section(t.resTimeZone),
              _choices<String>(
                _timeZones,
                _timeZone,
                (z) => z == 'UTC' ? t.resTzUtc : t.resTzIsrael,
                (z) => setState(() => _timeZone = z),
              ),
              _section(t.resColumns),
              Text(t.resColumnsNote, style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              ..._columnGroups(t),
              const SizedBox(height: 8),
              _scriptOptions(t),
              const SizedBox(height: 16),
              _actions(t),
              if (_preview != null) ...[
                _section(t.resPreview),
                _previewView(context, t, _preview!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _choices<T>(List<T> values, T selected, String Function(T) label, ValueChanged<T> onSelected) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(label(v)),
            selected: v == selected,
            onSelected: _busy ? null : (_) => onSelected(v),
          ),
      ],
    );
  }

  String _bucketLabel(AppLocalizations t, String b) {
    switch (b) {
      case 'raw':
        return t.avgRaw;
      case '10m':
        return t.avg10m;
      case '30m':
        return t.avg30m;
      case '1h':
        return t.avg1h;
      case '6h':
        return t.avg6h;
      case '1d':
        return t.avg1d;
    }
    return b;
  }

  // Sensors ---------------------------------------------------------------

  ResearchSensor? _sensor(int index) {
    for (final s in _sensors) {
      if (s.index == index) return s;
    }
    return null;
  }

  Widget _sensorPicker(AppLocalizations t) {
    final theme = Theme.of(context);
    final chosen = _chosen.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _openSensorDialog(t),
              icon: const Icon(Icons.checklist, size: 18),
              label: Text(t.resChooseSensors),
            ),
            if (chosen.isNotEmpty || _notOurs.isNotEmpty)
              Text(t.sensorsSelected(chosen.length + _notOurs.length),
                  style: theme.textTheme.bodySmall),
          ],
        ),
        if (chosen.isNotEmpty || _notOurs.isNotEmpty) const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final i in chosen)
              InputChip(
                label: Text('${_sensor(i)?.name ?? ''} ${ltr('#$i')}'),
                onDeleted: () => setState(() => _chosen.remove(i)),
              ),
            for (final i in _notOurs)
              InputChip(
                avatar: const Icon(Icons.cloud_download_outlined, size: 16),
                label: Text('${ltr('#$i')} · ${t.resNotOurs}'),
                onDeleted: () => setState(() => _notOurs.remove(i)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _indexInput,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t.resAddIndex,
                  errorText: _indexError,
                  isDense: true,
                ),
                onSubmitted: (_) => _addIndex(t),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton(
                onPressed: _busy ? null : () => _addIndex(t),
                child: Text(t.resAdd),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(t.resAddIndexHint, style: theme.textTheme.bodySmall),
      ],
    );
  }

  Future<void> _openSensorDialog(AppLocalizations t) async {
    final result = await showDialog<Set<int>>(
      context: context,
      builder: (_) => _SensorDialog(sensors: _sensors, initial: _chosen),
    );
    if (result != null && mounted) {
      setState(() {
        _chosen
          ..clear()
          ..addAll(result);
      });
    }
  }

  // Dates -----------------------------------------------------------------

  String _day(DateTime d) => ltr(DateFormat('yyyy-MM-dd').format(d));

  Future<void> _pickDay(bool first) async {
    final current = first ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2015),
      lastDate: _today(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (first) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  void _preset(int days) => setState(() {
        _to = _today();
        _from = _to.subtract(Duration(days: days - 1));
      });

  /// From the first to the last day we hold for the chosen sensors.
  void _allOurData() {
    final chosen = _sensors.where((s) => _chosen.contains(s.index));
    final firsts = chosen.map((s) => s.firstReading).whereType<DateTime>();
    final lasts = chosen.map((s) => s.lastReading).whereType<DateTime>();
    if (firsts.isEmpty) return;
    DateTime day(DateTime t) => DateTime(t.year, t.month, t.day);
    setState(() {
      _from = day(firsts.reduce((a, b) => a.isBefore(b) ? a : b));
      _to = day(lasts.reduce((a, b) => a.isAfter(b) ? a : b));
    });
  }

  Widget _dates(AppLocalizations t) {
    final theme = Theme.of(context);
    Widget dayButton(String label, DateTime value, bool first) => OutlinedButton(
          onPressed: _busy ? null : () => _pickDay(first),
          child: Text('$label: ${_day(value)}'),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            dayButton(t.resFirstDay, _from, true),
            dayButton(t.resLastDay, _to, false),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(label: Text(t.resLast7), onPressed: _busy ? null : () => _preset(7)),
            ActionChip(label: Text(t.resLast30), onPressed: _busy ? null : () => _preset(30)),
            ActionChip(
              label: Text(t.resAllData),
              onPressed: _busy || _chosen.isEmpty ? null : _allOurData,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(t.resDayRule, style: theme.textTheme.bodySmall),
      ],
    );
  }

  // Columns ---------------------------------------------------------------

  List<Widget> _columnGroups(AppLocalizations t) {
    final groups = <String, List<ResearchField>>{};
    for (final f in _fields) {
      groups.putIfAbsent(f.group, () => []).add(f);
    }
    final raw = _bucket == 'raw';
    return [
      for (final entry in groups.entries)
        ExpansionTile(
          key: PageStorageKey('group-${entry.key}'),
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: entry.key == 'pm',
          title: Text(t.resGroup(entry.key)),
          subtitle: Text(
            t.sensorsSelected(entry.value.where((f) => _columns.contains(f.name)).length),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          children: [
            for (final f in entry.value)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _columns.contains(f.name),
                onChanged: (_busy || (!f.averaged && !raw))
                    ? null
                    : (v) => setState(() {
                          if (v == true) {
                            _columns.add(f.name);
                          } else {
                            _columns.remove(f.name);
                          }
                        }),
                title: Text(ltr(f.unit.isEmpty ? f.name : '${f.name} (${f.unit})')),
                subtitle: (!f.averaged && !raw) ? Text(t.resRawOnly) : null,
              ),
          ],
        ),
    ];
  }

  Widget _scriptOptions(AppLocalizations t) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(t.resAdvanced),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      children: [
        TextField(
          controller: _extraFields,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: t.resExtraFields,
            hintText: 'voc, pm1.0_cf_1',
            errorText: _extrasValid ? null : t.resExtraFieldsBad,
            isDense: true,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(t.resExtraFieldsHint, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }

  // Actions ---------------------------------------------------------------

  Widget _actions(AppLocalizations t) {
    final theme = Theme.of(context);
    final fileProblem = _notOurs.isNotEmpty ? t.resNeedsScript : _problem(t, script: false);
    final scriptProblem = _problem(t, script: true);
    final canFile = !_busy && fileProblem == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: canFile ? _showPreview : null,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: Text(t.resPreview),
            ),
            FilledButton.icon(
              onPressed: canFile && kIsWeb ? () => _download(format: 'csv') : null,
              icon: const Icon(Icons.download, size: 18),
              label: Text(t.resDownloadCsv),
            ),
            OutlinedButton.icon(
              onPressed: canFile && kIsWeb ? () => _download(format: 'json') : null,
              icon: const Icon(Icons.data_object, size: 18),
              label: Text(t.resDownloadJson),
            ),
            OutlinedButton.icon(
              onPressed: !_busy && scriptProblem == null && kIsWeb ? () => _download(script: true) : null,
              icon: const Icon(Icons.code, size: 18),
              label: Text(t.resDownloadScript),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_busy) const LinearProgressIndicator(),
        if (!kIsWeb) FormMessage(t.resWebOnly, isError: false),
        if (fileProblem != null && _message == null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(fileProblem, style: theme.textTheme.bodySmall),
          ),
        if (_message != null) FormMessage(_message!, isError: _messageIsError),
        const SizedBox(height: 4),
        Text(t.resFilesNote, style: theme.textTheme.bodySmall),
      ],
    );
  }

  // Preview ---------------------------------------------------------------

  Widget _previewView(BuildContext context, AppLocalizations t, ResearchPreview p) {
    final theme = Theme.of(context);
    if (p.rows.isEmpty) return Text(t.noData);
    final numeric = _numericColumns(p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          p.truncated ? t.resPreviewTruncated(p.rows.length) : t.resPreviewRows(p.rows.length),
          style: theme.textTheme.bodySmall,
        ),
        if (numeric.isNotEmpty && _chartField != null) ...[
          const SizedBox(height: 12),
          DropdownButton<String>(
            value: _chartField,
            isDense: true,
            items: [
              for (final c in numeric) DropdownMenuItem(value: c, child: Text(ltr(c))),
            ],
            onChanged: (v) => setState(() => _chartField = v),
          ),
          const SizedBox(height: 8),
          SizedBox(height: 240, child: _chart(context, p, _chartField!)),
        ],
        const SizedBox(height: 16),
        _table(context, p),
      ],
    );
  }

  Widget _chart(BuildContext context, ResearchPreview p, String field) {
    final scheme = Theme.of(context).colorScheme;
    final bySensor = <int, List<FlSpot>>{};
    final times = <DateTime>[];
    for (final row in p.rows) {
      final v = row[field];
      final t = DateTime.tryParse('${row['timestamp_utc']}');
      final idx = row['sensor_index'];
      if (v is! num || t == null || idx is! int) continue;
      times.add(t);
      bySensor.putIfAbsent(idx, () => []).add(FlSpot(t.millisecondsSinceEpoch.toDouble(), v.toDouble()));
    }
    if (times.isEmpty) return const SizedBox.shrink();
    final minX = times.reduce((a, b) => a.isBefore(b) ? a : b).millisecondsSinceEpoch.toDouble();
    var maxX = times.reduce((a, b) => a.isAfter(b) ? a : b).millisecondsSinceEpoch.toDouble();
    if (maxX <= minX) maxX = minX + 60000;
    final step = (_bucketMinutes(_bucket) * 60000).toDouble();
    final lines = <LineChartBarData>[];
    var i = 0;
    for (final entry in bySensor.entries.take(_chartMaxLines)) {
      final spots = <FlSpot>[];
      for (final s in entry.value) {
        // Break the line across missing data.
        if (spots.isNotEmpty && s.x - spots.last.x > step * 3) spots.add(FlSpot.nullSpot);
        spots.add(s);
      }
      lines.add(LineChartBarData(
        spots: spots,
        color: _palette[i++ % _palette.length],
        barWidth: 2,
        dotData: FlDotData(show: spots.length < 40),
      ));
    }
    final labelStyle = Theme.of(context).textTheme.bodySmall;
    final span = maxX - minX;
    final multiDay = span > const Duration(hours: 36).inMilliseconds;
    return Column(
      children: [
        Expanded(
          child: Directionality(
            // Charts read left to right in Hebrew too.
            textDirection: TextDirection.ltr,
            child: LineChart(LineChartData(
              minX: minX,
              maxX: maxX,
              lineBarsData: lines,
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  tooltipRoundedRadius: 4,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  tooltipBorder: BorderSide(color: scheme.outline),
                  getTooltipColor: (_) => scheme.surfaceContainerHighest,
                  getTooltipItems: (touched) => [
                    for (final s in touched)
                      LineTooltipItem(
                        '${formatDateTime(context, DateTime.fromMillisecondsSinceEpoch(s.x.toInt()))}  '
                        '${s.y.toStringAsFixed(1)}',
                        TextStyle(color: s.bar.color, fontSize: 12),
                      ),
                  ],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    // The chart's own minimum and maximum would crowd the round values.
                    getTitlesWidget: (v, meta) => (v == meta.min || v == meta.max)
                        ? const SizedBox.shrink()
                        : SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(meta.formattedValue, style: labelStyle),
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: span / 4,
                    getTitlesWidget: (v, meta) {
                      if (v == meta.max) return const SizedBox.shrink();
                      final d = DateTime.fromMillisecondsSinceEpoch(v.toInt());
                      return SideTitleWidget(
                        axisSide: meta.axisSide,
                        child: Text(
                          multiDay ? formatDate(context, d) : formatTime(d),
                          maxLines: 1,
                          style: labelStyle,
                        ),
                      );
                    },
                  ),
                ),
              ),
            )),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final (n, idx) in bySensor.keys.take(_chartMaxLines).indexed)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 12, height: 3, color: _palette[n % _palette.length]),
                const SizedBox(width: 4),
                Text('${_sensor(idx)?.name ?? ''} ${ltr('#$idx')}', style: labelStyle),
              ]),
          ],
        ),
      ],
    );
  }

  static int _bucketMinutes(String b) =>
      const {'raw': 10, '10m': 10, '30m': 30, '1h': 60, '6h': 360, '1d': 1440}[b] ?? 60;

  Widget _table(BuildContext context, ResearchPreview p) {
    final theme = Theme.of(context);
    const shown = 50;
    String cell(Object? v) {
      if (v == null) return '';
      // In the browser every number is a double: show whole ones without decimals.
      if (v is num && v == v.truncateToDouble()) return '${v.toInt()}';
      return '$v';
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingTextStyle: theme.textTheme.labelMedium,
          dataTextStyle: theme.textTheme.bodySmall,
          headingRowHeight: 36,
          dataRowMinHeight: 28,
          dataRowMaxHeight: 32,
          columnSpacing: 16,
          columns: [for (final c in p.columns) DataColumn(label: Text(c))],
          rows: [
            for (final row in p.rows.take(shown))
              DataRow(cells: [for (final c in p.columns) DataCell(Text(cell(row[c])))]),
          ],
        ),
      ),
    );
  }
}

/// Pick sensors from the ones we hold: search by name or number.
class _SensorDialog extends StatefulWidget {
  const _SensorDialog({required this.sensors, required this.initial});

  final List<ResearchSensor> sensors;
  final Set<int> initial;

  @override
  State<_SensorDialog> createState() => _SensorDialogState();
}

class _SensorDialogState extends State<_SensorDialog> {
  late final Set<int> _chosen = {...widget.initial};
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final f = _filter.trim().toLowerCase();
    final visible = widget.sensors
        .where((s) => f.isEmpty || s.name.toLowerCase().contains(f) || '${s.index}'.contains(f))
        .toList();
    return AlertDialog(
      title: Text(t.resChooseSensors),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 480,
        height: 480,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: t.resSearchSensors,
                isDense: true,
              ),
              onChanged: (v) => setState(() => _filter = v),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(() => _chosen.addAll(visible.map((s) => s.index))),
                  child: Text(t.resSelectAll),
                ),
                TextButton(
                  onPressed: () => setState(() => _chosen.removeAll(visible.map((s) => s.index))),
                  child: Text(t.clearAll),
                ),
                const Spacer(),
                Text(t.sensorsSelected(_chosen.length), style: theme.textTheme.bodySmall),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final s = visible[i];
                  final coverage = s.firstReading == null
                      ? t.resNoReadings
                      : t.resCoverage(
                          ltr(DateFormat('yyyy-MM-dd').format(s.firstReading!)),
                          ltr(DateFormat('yyyy-MM-dd').format(s.lastReading!)),
                        );
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _chosen.contains(s.index),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _chosen.add(s.index);
                      } else {
                        _chosen.remove(s.index);
                      }
                    }),
                    title: Text('${s.name} ${ltr('#${s.index}')}'),
                    subtitle: Text(s.hidden ? '$coverage · ${t.resHiddenTag}' : coverage),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, _chosen), child: Text(t.apply)),
      ],
    );
  }
}
