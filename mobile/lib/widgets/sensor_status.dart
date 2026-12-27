// Shared status widgets: the AQI badge, the category pill and the status block
// shown in the sensor detail sheet and the sensor list. Colors come from the
// shared gradient, text is picked for contrast, and sensors that should not be
// read as current (stale, unreliable, offline) are gray.

import 'package:flutter/material.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';

/// Fill color for a reading's AQI: the gradient color, or gray when inactive.
Color aqiFillColor(Reading r) =>
    r.isUnhealthy || r.differs.contains(SensorParameter.aqi)
    ? kInactiveGray
    : colorForParameter(SensorParameter.aqi, r.aqiValue.toDouble());

/// Title for a health status in the current language.
String statusTitle(AppLocalizations t, String status) {
  switch (status) {
    case 'degraded':
      return t.statusDegraded;
    case 'stale':
      return t.statusStale;
    case 'unreliable':
      return t.statusUnreliable;
    case 'offline':
      return t.statusOffline;
    default:
      return t.statusOk;
  }
}

/// Color for status text that is readable on the current surface.
Color statusColor(BuildContext context, String status) {
  final scheme = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  switch (status) {
    case 'degraded':
      return dark ? const Color(0xFFFBBF24) : const Color(0xFF9A4A00);
    case 'unreliable':
    case 'offline':
      return scheme.error;
    case 'stale':
      return scheme.onSurface;
    default:
      return scheme.onSurfaceVariant;
  }
}

/// One line explaining a non-ok status. Stale age is composed here so it can be
/// translated; other reasons still come from the server (English).
String? statusReason(AppLocalizations t, Reading r) {
  if (r.healthStatus == 'stale') return t.noUpdateFor(r.ageMinutes);
  final texts = r.healthReasons
      .map(t.healthReasonText)
      .where((text) => text.isNotEmpty)
      .toList();
  if (texts.isNotEmpty) return texts.join('; ');
  return r.healthReason; // older server: English text
}

/// "Very different from nearby sensors: ...", or null when nothing is.
String? differsNote(AppLocalizations t, Reading r) {
  if (r.differs.isEmpty) return null;
  final measures = [
    for (final p in SensorParameter.values)
      if (r.differs.contains(p)) t.parameterLabel(p),
  ].join(', ');
  return t.differsFromNearby(measures);
}

/// Square AQI value badge with contrast-picked text.
class AqiBadge extends StatelessWidget {
  const AqiBadge({super.key, required this.reading, this.size = 48});
  final Reading reading;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fill = aqiFillColor(reading);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '${reading.aqiValue}',
        style: TextStyle(
          color: textColorOn(fill),
          fontWeight: FontWeight.bold,
          fontSize: size * 0.38,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// AQI category name on a filled pill.
class CategoryPill extends StatelessWidget {
  const CategoryPill({super.key, required this.reading});
  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final fill = aqiFillColor(reading);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        AppLocalizations.of(context).categoryName(reading.aqiCategory),
        style: TextStyle(
          color: textColorOn(fill),
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// Bold status title with the reason underneath. Renders nothing when ok.
class StatusBlock extends StatelessWidget {
  const StatusBlock({super.key, required this.reading});
  final Reading reading;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final note = differsNote(t, reading);
    if (reading.healthStatus == 'ok') {
      if (note == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(note, style: Theme.of(context).textTheme.bodyMedium),
      );
    }
    final color = statusColor(context, reading.healthStatus);
    final reason = statusReason(t, reading);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            statusTitle(t, reading.healthStatus),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          if (reason != null)
            Text(reason, style: Theme.of(context).textTheme.bodyMedium),
          if (note != null)
            Text(note, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// What a screen reader says for a sensor: name, the value being shown, the AQI
/// category and, when something is wrong, the status and its reason.
/// Example: "Elul 7, AQI 28, Good" or "Har Hazon 556, AQI 55, Moderate, Stale: No update for 31 min".
String sensorSemanticLabel(
  AppLocalizations t,
  Sensor sensor,
  Reading reading,
  SensorParameter p,
) {
  final value = reading.valueFor(p);
  final shown = value == null
      ? '-'
      : (p == SensorParameter.aqi
            ? value.round().toString()
            : value.toStringAsFixed(1));
  final unit = switch (p) {
    SensorParameter.pm25 || SensorParameter.pm10 => ' \u00B5g/m\u00B3',
    SensorParameter.temperature => ' \u00B0C',
    SensorParameter.humidity => ' %',
    SensorParameter.aqi => '',
  };
  final parts = <String>[
    sensor.name,
    '${t.parameterLabel(p)} $shown$unit',
    if (p == SensorParameter.aqi) t.categoryName(reading.aqiCategory),
  ];
  if (reading.healthStatus != 'ok') {
    final reason = statusReason(t, reading);
    parts.add(
      statusTitle(t, reading.healthStatus) +
          (reason != null ? ': $reason' : ''),
    );
  }
  final note = differsNote(t, reading);
  if (note != null) parts.add(note);
  return parts.join(', ');
}
