// Home tab: the air at the visitor's own place.
//
// First visit: choose a place (ChoosePlacePanel). Then: the air there now
// (blended from the nearest sensors like the map, or one followed sensor),
// today so far, "this hour on other days" (measured history only, no
// forecast) and the nearest sensors. Everything is computed on the device from
// the sensor list and one request for hourly averages of the nearest sensors;
// the place itself never leaves the device.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/providers/home_place.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/core/utils/dashboard.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/screens/choose_place_screen.dart';
import 'package:mobile/widgets/install_guide.dart';
import 'package:mobile/widgets/sensor_detail_sheet.dart';
import 'package:mobile/widgets/sensor_status.dart';

/// How far back "this hour on other days" can look.
const int kHistoryDays = 30;
const List<int> kDayChoices = [7, 14, 30];

/// What the Home tab shows: a point, one sensor, or the whole area.
class HomeTarget {
  final String label;
  final IconData icon;

  /// The point to blend at; null for one sensor or the whole area (the mean).
  final double? lat, lon;
  final PlaceNow? now;
  final List<Sensor> historySensors;
  final List<NearbySensor> nearby;
  final bool isSensor;

  const HomeTarget({
    required this.label,
    required this.icon,
    this.lat,
    this.lon,
    required this.now,
    required this.historySensors,
    required this.nearby,
    this.isSensor = false,
  });
}

/// The target for the saved [place], or the whole first area when the
/// visitor skipped choosing one.
HomeTarget resolveTarget(
  AppLocalizations t,
  HomePlace? place,
  List<Sensor> sensors,
  List<PollingBox> boxes,
) {
  if (place == null) {
    final box = boxes.first;
    final inBox = sensors.where((s) => s.boxIds.contains(box.id)).toList();
    final lat = (box.north + box.south) / 2, lon = (box.east + box.west) / 2;
    return HomeTarget(
      label: t.wholeArea(box.name),
      icon: Icons.crop_free,
      now: estimateForArea(inBox),
      historySensors: inBox.take(40).toList(),
      nearby: nearestSensors(inBox, lat, lon),
    );
  }
  if (place.isSensor) {
    final match = sensors.where((s) => s.id == place.sensorId);
    final sensor = match.isEmpty ? null : match.first;
    return HomeTarget(
      label: sensor?.name ?? place.label,
      icon: Icons.sensors,
      now: sensor == null ? null : estimateAtSensor(sensor),
      historySensors: sensor == null ? const [] : [sensor],
      nearby: nearestSensors(
        sensors.where((s) => s.id != place.sensorId).toList(),
        place.lat,
        place.lon,
      ),
      isSensor: true,
    );
  }
  return HomeTarget(
    label: place.label,
    icon: place.source == PlaceSource.location
        ? Icons.my_location
        : Icons.place_outlined,
    lat: place.lat,
    lon: place.lon,
    now: estimateAtPoint(sensors, place.lat, place.lon),
    historySensors: sensorsForHistory(sensors, place.lat, place.lon),
    nearby: nearestSensors(sensors, place.lat, place.lon),
  );
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.api});

  /// For tests.
  final ApiClient? api;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  Timer? _tick;

  // History of the place: hour (UTC) -> PM2.5.
  Map<DateTime, double> _hourly = const {};
  String? _loadedKey;
  String? _loadingKey;
  bool _historyFailed = false;

  // "This hour on other days" choices.
  int? _hour;
  int _days = 7;
  DateTime? _pickedDay;
  final Set<DateTime> _excluded = {};

  @override
  void initState() {
    super.initState();
    // A new hour changes "today so far" and the default hour: look again
    // each minute (cheap; the request repeats only when the hour changed).
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _keyFor(HomeTarget target, DateTime now) {
    final ids = target.historySensors.map((s) => s.id).toList()..sort();
    return '${ids.join(',')}|${target.lat}|${target.lon}|${now.year}-${now.month}-${now.day}-${now.hour}';
  }

  Future<void> _loadHistory(HomeTarget target, String key) async {
    _loadingKey = key;
    final ids = target.historySensors.map((s) => s.id).toList();
    if (ids.isEmpty) {
      setState(() {
        _hourly = const {};
        _loadedKey = key;
        _loadingKey = null;
      });
      return;
    }
    final now = DateTime.now();
    try {
      // Whole hours, so visitors near the same place send the same request
      // and the server can answer it from its short cache.
      final result = await _api.fetchAggregate(
        sensorIds: ids,
        start: DateTime(now.year, now.month, now.day - kHistoryDays),
        end: DateTime(now.year, now.month, now.day, now.hour + 1),
        bucket: '1h',
        fields: const ['pm2_5'],
      );
      if (!mounted || _loadingKey != key) return;
      setState(() {
        _hourly = hourlyAtPlace(
          result,
          {for (final s in target.historySensors) s.id: s},
          lat: target.lat,
          lon: target.lon,
        );
        _historyFailed = false;
        _loadedKey = key;
        _loadingKey = null;
      });
    } catch (_) {
      if (!mounted || _loadingKey != key) return;
      setState(() {
        _historyFailed = true;
        _loadedKey = key;
        _loadingKey = null;
      });
    }
  }

  Future<void> _refresh() async {
    _loadedKey = null;
    await context.read<SensorProvider>().fetchLatestReadings();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final sensors = context.watch<SensorProvider>();
    final home = context.watch<HomePlaceProvider>();
    final install = context.watch<InstallHint>();

    final choosing = home.place == null && !home.skipped;
    HomeTarget? target;
    if (!choosing) {
      target = resolveTarget(t, home.place, sensors.sensors, sensors.boxes);
      final key = _keyFor(target, DateTime.now());
      if (sensors.sensors.isNotEmpty &&
          key != _loadedKey &&
          key != _loadingKey) {
        final tg = target;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadHistory(tg, key);
        });
      }
    }

    final banner = install.showBanner
        ? const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: InstallBanner(),
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.homeTitle),
        actions: [
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final List<Widget> children;
            if (choosing) {
              children = [?banner, const ChoosePlacePanel(showSkip: true)];
            } else {
              final left = [
                _placeRow(t, target!),
                const SizedBox(height: 12),
                _NowCard(
                  target: target,
                  hourly: _hourly,
                  loaded: sensors.sensors.isNotEmpty,
                ),
                const SizedBox(height: 16),
                if (!wide) ...[_hourCard(t), const SizedBox(height: 16)],
                _NearbyList(nearby: target.nearby),
              ];
              children = [
                ?banner,
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: left,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: _hourCard(t)),
                    ],
                  )
                else
                  ...left,
              ];
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide && !choosing ? 1100 : 640,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _placeRow(AppLocalizations t, HomeTarget target) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(target.icon, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            target.label,
            style: theme.textTheme.titleMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const ChoosePlaceScreen())),
          child: Text(t.homeChange),
        ),
      ],
    );
  }

  String _hourRange(int hour) =>
      '${hour.toString().padLeft(2, '0')}:00–${((hour + 1) % 24).toString().padLeft(2, '0')}:00';

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _pickedDay ?? today.subtract(const Duration(days: 1)),
      firstDate: today.subtract(const Duration(days: kHistoryDays)),
      lastDate: today.subtract(const Duration(days: 1)),
    );
    if (picked != null && mounted) setState(() => _pickedDay = picked);
  }

  Widget _hourCard(AppLocalizations t) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lang = Localizations.localeOf(context).languageCode;
    final now = DateTime.now();
    final hour = _hour ?? now.hour;
    final from = ltr('${hour.toString().padLeft(2, '0')}:00');
    final to = ltr('${((hour + 1) % 24).toString().padLeft(2, '0')}:00');
    final loading =
        _loadedKey == null || _loadingKey != null && _hourly.isEmpty;

    final controls = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Menu<int>(
          label: t.hourCardHour,
          value: hour,
          items: {for (var h = 0; h < 24; h++) h: ltr(_hourRange(h))},
          onChanged: (h) => setState(() => _hour = h),
        ),
        if (_pickedDay == null) ...[
          _Menu<int>(
            label: t.pastDays(_days),
            value: _days,
            items: {for (final d in kDayChoices) d: t.pastDays(d)},
            onChanged: (d) => setState(() => _days = d),
          ),
          ActionChip(
            avatar: const Icon(Icons.calendar_today, size: 18),
            label: Text(t.pickDay),
            onPressed: _pickDay,
          ),
        ] else
          InputChip(
            avatar: const Icon(Icons.calendar_today, size: 18),
            label: Text(DateFormat.MMMEd(lang).format(_pickedDay!)),
            onPressed: _pickDay,
            deleteButtonTooltipMessage: t.backToDays,
            onDeleted: () => setState(() => _pickedDay = null),
          ),
      ],
    );

    final body = <Widget>[];
    if (loading) {
      body.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (_historyFailed) {
      body.add(Text(t.homeHistoryFailed));
    } else if (_hourly.isEmpty) {
      body.add(Text(t.hourCardEmpty));
    } else if (_pickedDay != null) {
      final day = _pickedDay!;
      final values = hourOnPastDays(
        _hourly,
        hour,
        1,
        DateTime(day.year, day.month, day.day + 1),
      );
      final dayName = DateFormat.MMMMEEEEd(lang).format(day);
      final v = values.single.aqi;
      body.add(
        Text(
          v == null
              ? t.hourCardNoDay(dayName, from, to)
              : t.hourCardDaySentence(dayName, from, to, v),
        ),
      );
      body.add(const SizedBox(height: 12));
      // That day's 24 hours, the chosen one marked.
      body.add(
        _Bars(
          bars: [
            for (var h = 0; h < 24; h++)
              () {
                final at = hourOnPastDays(
                  _hourly,
                  h,
                  1,
                  DateTime(day.year, day.month, day.day + 1),
                ).single;
                return _Bar(
                  aqi: at.aqi,
                  label: h % 6 == 0 ? '$h' : '',
                  semantic:
                      '${_hourRange(h)}: ${at.aqi == null ? t.dayNoData : 'AQI ${at.aqi}'}',
                  highlighted: h == hour,
                );
              }(),
          ],
        ),
      );
    } else {
      final days = hourOnPastDays(_hourly, hour, _days, now);
      final included = [
        for (final d in days)
          if (!_excluded.contains(d.day) && d.pm25 != null) d.pm25!,
      ];
      final avg = aqiOfMean(included);
      final unusualIdx = unusualDay([
        for (final d in days) _excluded.contains(d.day) ? null : d.pm25,
      ]);
      body.add(
        Text(
          avg == null
              ? t.hourCardNoAverage(from, to)
              : t.hourCardSentence(from, to, _days, avg),
        ),
      );
      body.add(const SizedBox(height: 12));
      final shortDay = _days == 7 ? DateFormat.E(lang) : DateFormat.d(lang);
      body.add(
        _Bars(
          showValues: _days == 7,
          bars: [
            for (var i = 0; i < days.length; i++)
              () {
                final d = days[i];
                final out = _excluded.contains(d.day);
                final name = DateFormat.MMMMEEEEd(lang).format(d.day);
                final showLabel =
                    _days == 7 ||
                    i % (_days == 14 ? 2 : 5) == 0 ||
                    i == days.length - 1;
                return _Bar(
                  aqi: d.aqi,
                  label: showLabel ? shortDay.format(d.day) : '',
                  semantic:
                      '$name: ${d.aqi == null ? t.dayNoData : 'AQI ${d.aqi}'}'
                      '${out ? ', ${t.dayLeftOut}' : ''}',
                  faded: out,
                  flagged: i == unusualIdx,
                  onTap: d.pm25 == null
                      ? null
                      : () => setState(
                          () => out
                              ? _excluded.remove(d.day)
                              : _excluded.add(d.day),
                        ),
                );
              }(),
          ],
        ),
      );
      if (unusualIdx != null) {
        final day = days[unusualIdx].day;
        body.add(
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: kBorderRadius,
              ),
              // The button wraps under the sentence when they don't fit
              // side by side (narrow phones, large text).
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            t.unusualHint(DateFormat.EEEE(lang).format(day)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _excluded.add(day)),
                    child: Text(t.leaveOut),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      final leftOut = days.where((d) => _excluded.contains(d.day)).length;
      body.add(
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            leftOut > 0
                ? '${t.hourCardTapHint} ${t.hourCardLeftOut(leftOut)}'
                : t.hourCardTapHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return _Card(
      children: [
        Text(t.hourCardTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        controls,
        const SizedBox(height: 12),
        ...body,
        const SizedBox(height: 8),
        Text(
          t.hourCardMeasured,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: theme.dividerColor),
        borderRadius: kBorderRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// A labelled drop-down that wraps with its neighbours.
class _Menu<T> extends StatelessWidget {
  const _Menu({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });
  final String label;
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: kBorderRadius,
        ),
        // As wide as its longest choice, but never wider than the card: at
        // large text sizes the choice is cut short instead of overflowing.
        child: IntrinsicWidth(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            items: [
              for (final e in items.entries)
                DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    e.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      ),
    );
  }
}

/// The air now: AQI, category, PM2.5, temperature, humidity, the health
/// sentence, and today so far.
class _NowCard extends StatelessWidget {
  const _NowCard({
    required this.target,
    required this.hourly,
    required this.loaded,
  });
  final HomeTarget target;
  final Map<DateTime, double> hourly;
  final bool loaded;

  String _description(AppLocalizations t, String category) =>
      switch (category) {
        'Good' => t.aqiGoodDesc,
        'Moderate' => t.aqiModerateDesc,
        'Unhealthy for Sensitive Groups' => t.aqiSensitiveDesc,
        'Unhealthy' => t.aqiUnhealthyDesc,
        'Very Unhealthy' => t.aqiVeryUnhealthyDesc,
        _ => t.aqiHazardousDesc,
      };

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = target.now;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    if (now == null) {
      return _Card(children: [Text(loaded ? t.homeNoCurrent : t.homeLoading)]);
    }
    final aqi = now.aqi;
    final fill = gradientColor(aqiStops, aqi.toDouble());
    final category = aqiCategoryOf(aqi);
    final source = target.isSensor
        ? t.homeOneSensor
        : t.homeEstimated(now.sensorCount);

    final today = todaySoFar(hourly, DateTime.now());
    final todayAqi = aqiOfMean(today.values);
    final nowHour = DateTime.now().hour;

    Widget tile(String label, String value) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: kBorderRadius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: muted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            // One line: a narrow tile shrinks the number and its unit
            // together instead of breaking "µg/m³" in two.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                ltr(value),
                maxLines: 1,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
      ),
    );

    return _Card(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: 'AQI $aqi',
              excludeSemantics: true,
              child: Container(
                width: 76,
                height: 76,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: kBorderRadius,
                ),
                padding: const EdgeInsets.all(6),
                // Scaled down rather than cut off at large text sizes.
                child: FittedBox(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$aqi',
                        style: TextStyle(
                          color: textColorOn(fill),
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'AQI',
                        style: TextStyle(
                          color: textColorOn(fill),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.categoryName(category),
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text('$source · ${t.updatedAgo(now.updated)}', style: muted),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            tile('PM2.5', '${now.pm25.toStringAsFixed(1)} µg/m³'),
            const SizedBox(width: 8),
            tile(
              t.temperature,
              now.temperature == null ? '-' : '${now.temperature!.round()} °C',
            ),
            const SizedBox(width: 8),
            tile(
              t.humidity,
              now.humidity == null ? '-' : '${now.humidity!.round()} %',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(_description(t, category)),
        const SizedBox(height: 14),
        Divider(height: 1, color: theme.dividerColor),
        const SizedBox(height: 12),
        Text(
          todayAqi == null ? t.homeTodayEmpty : t.homeTodayAqi(todayAqi),
          style: theme.textTheme.titleSmall,
        ),
        if (today.isNotEmpty) ...[
          const SizedBox(height: 8),
          _Bars(
            height: 48,
            bars: [
              for (var h = 0; h <= nowHour; h++)
                _Bar(
                  aqi: today[h] == null ? null : aqiFromPm25(today[h]!).round(),
                  label: h % 6 == 0 ? '$h' : '',
                  semantic:
                      '${h.toString().padLeft(2, '0')}:00: ${today[h] == null ? t.dayNoData : 'AQI ${aqiFromPm25(today[h]!).round()}'}',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Bar {
  final int? aqi;
  final String label;
  final String semantic;
  final bool faded;
  final bool flagged;
  final bool highlighted;
  final VoidCallback? onTap;
  const _Bar({
    required this.aqi,
    required this.label,
    required this.semantic,
    this.faded = false,
    this.flagged = false,
    this.highlighted = false,
    this.onTap,
  });
}

/// A small bar chart, one bar per day or hour, colored by AQI. It follows the
/// reading direction: oldest first, so on the right in Hebrew.
class _Bars extends StatelessWidget {
  const _Bars({required this.bars, this.height = 96, this.showValues = false});
  final List<_Bar> bars;
  final double height;
  final bool showValues;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final top = bars.fold<int>(
      100,
      (m, b) => b.aqi != null && b.aqi! > m ? b.aqi! : m,
    );
    final label = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontSize: 10,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final b in bars)
          Expanded(
            child: Semantics(
              button: b.onTap != null,
              label: b.semantic,
              excludeSemantics: true,
              child: InkWell(
                onTap: b.onTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: bars.length > 20 ? 1 : 3,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showValues)
                        SizedBox(
                          height: 16,
                          child: FittedBox(
                            child: Text(b.aqi?.toString() ?? '–', style: label),
                          ),
                        ),
                      SizedBox(
                        height: height,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: _barBody(b, top, scheme),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 14,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(b.label, style: label),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _barBody(_Bar b, int top, ColorScheme scheme) {
    if (b.aqi == null) {
      return Container(height: 2, color: scheme.outlineVariant);
    }
    final color = gradientColor(aqiStops, b.aqi!.toDouble());
    final h = (height * b.aqi! / top).clamp(4.0, height);
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: b.faded ? color.withValues(alpha: 0.25) : color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
        border: b.flagged || b.highlighted
            ? Border.all(color: scheme.onSurface, width: 2)
            : b.faded
            ? Border.all(color: scheme.outline)
            : null,
      ),
    );
  }
}

class _NearbyList extends StatelessWidget {
  const _NearbyList({required this.nearby});
  final List<NearbySensor> nearby;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (nearby.isEmpty) return const SizedBox.shrink();
    String distance(double m) => m < 1000
        ? ltr('${(m / 10).round() * 10} ${t.unitM}')
        : ltr('${(m / 1000).toStringAsFixed(1)} ${t.unitKm}');
    return _Card(
      children: [
        Text(t.nearestSensors, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        for (final n in nearby)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AqiBadge(reading: n.sensor.latestReading!, size: 40),
            title: Text(
              n.sensor.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(distance(n.meters)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showSensorDetailSheet(context, n.sensor),
          ),
      ],
    );
  }
}
