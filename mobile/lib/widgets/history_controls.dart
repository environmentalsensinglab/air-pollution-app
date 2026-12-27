// Time range + averaging controls shared by the graphs and the table, and the
// sensor picker that groups sensors by polling box.

import 'package:flutter/material.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/core/utils/history_range.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/sensor.dart';

/// What the user picked: a range (preset or custom) and an averaging.
class HistorySelection {
  final RangePreset preset;
  final DateTime? customStart;
  final DateTime? customEnd;
  final Averaging averaging;

  const HistorySelection({
    this.preset = RangePreset.h24,
    this.customStart,
    this.customEnd,
    this.averaging = Averaging.auto,
  });

  HistorySelection copyWith({
    RangePreset? preset,
    DateTime? customStart,
    DateTime? customEnd,
    Averaging? averaging,
  }) => HistorySelection(
    preset: preset ?? this.preset,
    customStart: customStart ?? this.customStart,
    customEnd: customEnd ?? this.customEnd,
    averaging: averaging ?? this.averaging,
  );

  /// Start and end in UTC. Presets end "now".
  ({DateTime start, DateTime end}) resolve(DateTime now) {
    if (preset == RangePreset.custom &&
        customStart != null &&
        customEnd != null) {
      return (start: customStart!.toUtc(), end: customEnd!.toUtc());
    }
    final end = now.toUtc();
    return (
      start: end.subtract(preset.duration ?? const Duration(hours: 24)),
      end: end,
    );
  }

  Duration span(DateTime now) {
    final r = resolve(now);
    return r.end.difference(r.start);
  }
}

String _averagingLabel(AppLocalizations t, Averaging a) {
  switch (a) {
    case Averaging.auto:
      return t.avgAuto;
    case Averaging.raw:
      return t.avgRaw;
    case Averaging.m5:
      return t.avg5m;
    case Averaging.m10:
      return t.avg10m;
    case Averaging.m30:
      return t.avg30m;
    case Averaging.h1:
      return t.avg1h;
    case Averaging.d1:
      return t.avg1d;
  }
}

/// Human label for an averaging, e.g. for legends and table headers.
String averagingLabel(AppLocalizations t, Averaging a) => _averagingLabel(t, a);

class HistoryControls extends StatelessWidget {
  const HistoryControls({
    super.key,
    required this.selection,
    required this.onChanged,
  });

  final HistorySelection selection;
  final ValueChanged<HistorySelection> onChanged;

  String _presetLabel(AppLocalizations t, RangePreset p) {
    switch (p) {
      case RangePreset.h6:
        return t.range6h;
      case RangePreset.h24:
        return t.range24h;
      case RangePreset.d7:
        return t.range7d;
      case RangePreset.d30:
        return t.range30d;
      case RangePreset.custom:
        return t.rangeCustom;
    }
  }

  /// Switching range keeps the averaging only if it still fits.
  HistorySelection _withFittingAveraging(HistorySelection next) {
    final span = next.span(DateTime.now());
    return averagingAllowed(next.averaging, span)
        ? next
        : next.copyWith(averaging: Averaging.auto);
  }

  Future<void> _pickCustom(BuildContext context) async {
    final picked = await showDialog<({DateTime start, DateTime end})>(
      context: context,
      builder: (_) => _CustomRangeDialog(
        initialStart:
            selection.customStart?.toLocal() ??
            DateTime.now().subtract(const Duration(hours: 24)),
        initialEnd: selection.customEnd?.toLocal() ?? DateTime.now(),
      ),
    );
    if (picked == null) return;
    onChanged(
      _withFittingAveraging(
        selection.copyWith(
          preset: RangePreset.custom,
          customStart: picked.start,
          customEnd: picked.end,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final span = selection.span(DateTime.now());
    final r = selection.resolve(DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in RangePreset.values)
            ChoiceChip(
              label: Text(
                p == RangePreset.custom &&
                        selection.preset == RangePreset.custom
                    ? '${formatDateTime(context, r.start)} - ${formatDateTime(context, r.end)}'
                    : _presetLabel(t, p),
              ),
              selected: selection.preset == p,
              onSelected: (_) {
                if (p == RangePreset.custom) {
                  _pickCustom(context);
                } else {
                  onChanged(
                    _withFittingAveraging(selection.copyWith(preset: p)),
                  );
                }
              },
            ),
          // The averaging choice: label above the menu so that it can use the
          // full width at large text sizes instead of overflowing a row.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t.averaging,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                DropdownButton<Averaging>(
                  value: selection.averaging,
                  isExpanded: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final a in Averaging.values)
                      DropdownMenuItem(
                        value: a,
                        enabled: averagingAllowed(a, span),
                        child: Text(
                          a == Averaging.auto
                              ? '${t.avgAuto} (${_averagingLabel(t, defaultAveragingFor(span))})'
                              : _averagingLabel(t, a),
                          overflow: TextOverflow.ellipsis,
                          style: averagingAllowed(a, span)
                              ? null
                              : TextStyle(
                                  color: Theme.of(context).disabledColor,
                                ),
                        ),
                      ),
                  ],
                  onChanged: (a) {
                    if (a != null) onChanged(selection.copyWith(averaging: a));
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomRangeDialog extends StatefulWidget {
  const _CustomRangeDialog({
    required this.initialStart,
    required this.initialEnd,
  });
  final DateTime initialStart;
  final DateTime initialEnd;

  @override
  State<_CustomRangeDialog> createState() => _CustomRangeDialogState();
}

class _CustomRangeDialogState extends State<_CustomRangeDialog> {
  late DateTime _start = widget.initialStart;
  late DateTime _end = widget.initialEnd;

  Future<DateTime?> _pick(DateTime current) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current.isAfter(now) ? now : current,
      firstDate: now.subtract(const Duration(days: 400)),
      lastDate: now,
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final valid = _end.isAfter(_start);
    return AlertDialog(
      title: Text(t.customRangeTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row(t.rangeFrom, _start, () async {
            final v = await _pick(_start);
            if (v != null) setState(() => _start = v);
          }),
          const SizedBox(height: 8),
          _row(t.rangeTo, _end, () async {
            final v = await _pick(_end);
            if (v != null) setState(() => _end = v);
          }),
          if (!valid)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                t.invalidRange,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, (start: _start, end: _end))
              : null,
          child: Text(t.apply),
        ),
      ],
    );
  }

  Widget _row(String label, DateTime value, VoidCallback onTap) {
    return Row(
      children: [
        SizedBox(width: 56, child: Text(label)),
        Expanded(
          child: OutlinedButton(
            onPressed: onTap,
            child: Text(formatDateTime(context, value)),
          ),
        ),
      ],
    );
  }
}

/// Sensors grouped by polling box. [multi] allows several selections (graphs);
/// otherwise picking one replaces the previous (table).
class GroupedSensorPicker extends StatelessWidget {
  const GroupedSensorPicker({
    super.key,
    required this.sensors,
    required this.boxes,
    required this.selected,
    required this.onChanged,
    this.multi = true,
  });

  final List<Sensor> sensors;
  final List<PollingBox> boxes;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final bool multi;

  /// (box name, sensors) in box order. Sensors that belong to no known box go
  /// into one catch-all group so they are never unreachable.
  List<(String, List<Sensor>)> _groups(AppLocalizations t) {
    final known = boxes.map((b) => b.id).toSet();
    final groups = <(String, List<Sensor>)>[];
    for (final b in boxes) {
      final inBox = sensors.where((s) => s.boxIds.contains(b.id)).toList();
      if (inBox.isNotEmpty) {
        groups.add((b.name, inBox..sort((a, b) => a.name.compareTo(b.name))));
      }
    }
    final rest = sensors.where((s) => !s.boxIds.any(known.contains)).toList();
    if (rest.isNotEmpty) groups.add((t.allBoxes, rest));
    return groups;
  }

  void _toggle(String id, bool on) {
    if (!multi) {
      onChanged({id});
      return;
    }
    final next = {...selected};
    on ? next.add(id) : next.remove(id);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final groups = _groups(t);
    // Closed to begin with, and never taller than part of the screen: the list
    // scrolls inside, so the chart below keeps its room. On a phone it is one
    // sensor per line; wider screens have room for chips.
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 600;
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
      title: Text('${t.selectSensors} · ${t.sensorsSelected(selected.length)}'),
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size.height * 0.35),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (name, list) in groups)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _groupHeader(context, t, name, list),
                        if (narrow)
                          for (final s in list)
                            CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                s.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                              value: selected.contains(s.id),
                              onChanged: (on) => _toggle(s.id, on ?? false),
                            )
                        else
                          Wrap(
                            spacing: 6,
                            runSpacing: 0,
                            children: [
                              for (final s in list)
                                FilterChip(
                                  label: Text(
                                    s.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  selected: selected.contains(s.id),
                                  onSelected: (on) => _toggle(s.id, on),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _groupHeader(
    BuildContext context,
    AppLocalizations t,
    String name,
    List<Sensor> list,
  ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (multi) ...[
          TextButton(
            onPressed: () => onChanged({...selected, ...list.map((s) => s.id)}),
            child: Text(t.selectAll),
          ),
          TextButton(
            onPressed: () =>
                onChanged(selected.difference(list.map((s) => s.id).toSet())),
            child: Text(t.clearAll),
          ),
        ],
      ],
    );
  }
}

/// Two menus: first the city (monitored area), then one sensor in it. The
/// first city is chosen to begin with; with one city only, its menu still
/// shows so the layout doesn't change when a second city is added.
class CitySensorPicker extends StatefulWidget {
  const CitySensorPicker({
    super.key,
    required this.sensors,
    required this.boxes,
    required this.selected,
    required this.onChanged,
  });

  final List<Sensor> sensors;
  final List<PollingBox> boxes;
  final String? selected;
  final ValueChanged<String> onChanged;

  @override
  State<CitySensorPicker> createState() => _CitySensorPickerState();
}

class _CitySensorPickerState extends State<CitySensorPicker> {
  String? _city;

  /// Cities that have at least one sensor, in the server's order.
  List<PollingBox> get _cities => [
    for (final b in widget.boxes)
      if (widget.sensors.any((s) => s.boxIds.contains(b.id))) b,
  ];

  List<Sensor> _sensorsIn(String? city) =>
      widget.sensors.where((s) => s.boxIds.contains(city)).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  String? _effectiveCity() {
    final cities = _cities;
    if (cities.isEmpty) return null;
    if (cities.any((c) => c.id == _city)) return _city;
    // Start from the city of the sensor already chosen, else the first one.
    final chosen = widget.sensors.where((s) => s.id == widget.selected);
    if (chosen.isNotEmpty) {
      for (final c in cities) {
        if (chosen.first.boxIds.contains(c.id)) return c.id;
      }
    }
    return cities.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cities = _cities;
    final city = _effectiveCity();
    final inCity = _sensorsIn(city);
    final selected = inCity.any((s) => s.id == widget.selected)
        ? widget.selected
        : null;
    final cityMenu = DropdownButtonFormField<String>(
      initialValue: city,
      isExpanded: true,
      decoration: InputDecoration(labelText: t.cityLabel),
      items: [
        for (final c in cities)
          DropdownMenuItem(
            value: c.id,
            child: Text(c.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => _city = v),
    );
    final sensorMenu = DropdownButtonFormField<String>(
      // A new city empties the sensor menu: rebuild it rather than keep a
      // value that is no longer in its list.
      key: ValueKey('sensor-menu-$city'),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: t.sensor),
      hint: Text(t.pickSensor),
      items: [
        for (final s in inCity)
          DropdownMenuItem(
            value: s.id,
            child: Text(s.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) widget.onChanged(v);
      },
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: LayoutBuilder(
        builder: (context, c) {
          // Side by side when there is room, one above the other on phones.
          if (c.maxWidth >= 520) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: cityMenu),
                const SizedBox(width: 12),
                Expanded(flex: 3, child: sensorMenu),
              ],
            );
          }
          return Column(
            children: [cityMenu, const SizedBox(height: 8), sensorMenu],
          );
        },
      ),
    );
  }
}
