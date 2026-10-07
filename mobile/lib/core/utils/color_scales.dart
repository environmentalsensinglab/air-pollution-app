// Color scales for the map, markers and legend.
//
// Every parameter has ONE continuous gradient, so a value reads the same
// everywhere (markers, list, the interpolated map surface). Stops sit on the
// category boundaries:
//   AQI:          0 green, 50 yellow, 100 orange, 150 red, 200 purple, 300 burgundy
//   PM2.5 / PM10: converted to their AQI sub-index first, then the AQI gradient
//   Temperature:  -10 dark blue, 0 blue, 10 light blue, 20 green, 30 yellow, 40 red
//   Humidity:     0 yellow, 40 green, 80 blue (relative humidity, %)
// Values past the first/last stop keep the end color.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile/models/reading.dart';

// --- Palette ----------------------------------------------------------------
const Color _green = Color(0xFF00E400);
const Color _yellow = Color(0xFFFFFF00);
const Color _orange = Color(0xFFFF7E00);
const Color _red = Color(0xFFFF0000);
const Color _purple = Color(0xFF8F3F97);
const Color _burgundy = Color(0xFF7E0023);

/// Gray used for sensors whose value should not be read as current air quality
/// (stale, unreliable, offline). Dark text on it is 7:1+.
const Color kInactiveGray = Color(0xFFA7ADB5);

class ColorStop {
  final double v;
  final Color c;
  const ColorStop(this.v, this.c);
}

const List<ColorStop> aqiStops = [
  ColorStop(0, _green),
  ColorStop(50, _yellow),
  ColorStop(100, _orange),
  ColorStop(150, _red),
  ColorStop(200, _purple),
  ColorStop(300, _burgundy),
];

const List<ColorStop> temperatureStops = [
  ColorStop(-10, Color(0xFF1B3A8A)),
  ColorStop(0, Color(0xFF2F6FDB)),
  ColorStop(10, Color(0xFF7FC4F2)),
  ColorStop(20, Color(0xFF3FB950)),
  ColorStop(30, Color(0xFFFFE600)),
  ColorStop(40, Color(0xFFD62020)),
];

const List<ColorStop> humidityStops = [
  ColorStop(0, Color(0xFFFFE600)),
  ColorStop(40, Color(0xFF3FB950)),
  ColorStop(80, Color(0xFF2F6FDB)),
];

/// Continuous gradient lookup across [stops].
Color gradientColor(List<ColorStop> stops, double value) {
  if (value <= stops.first.v) return stops.first.c;
  for (int i = 1; i < stops.length; i++) {
    if (value <= stops[i].v) {
      final span = stops[i].v - stops[i - 1].v;
      final t = span <= 0 ? 0.0 : (value - stops[i - 1].v) / span;
      return Color.lerp(stops[i - 1].c, stops[i].c, t)!;
    }
  }
  return stops.last.c;
}

// --- PM -> AQI sub-index (US EPA, 2024 PM2.5 table) --------------------------
// (concentration low, high, AQI low, high)
const List<List<double>> _pm25Breakpoints = [
  [0.0, 9.0, 0, 50],
  [9.1, 35.4, 51, 100],
  [35.5, 55.4, 101, 150],
  [55.5, 125.4, 151, 200],
  [125.5, 225.4, 201, 300],
  [225.5, 325.4, 301, 500],
];

const List<List<double>> _pm10Breakpoints = [
  [0, 54, 0, 50],
  [55, 154, 51, 100],
  [155, 254, 101, 150],
  [255, 354, 151, 200],
  [355, 424, 201, 300],
  [425, 604, 301, 500],
];

double _subIndex(List<List<double>> table, double conc) {
  if (conc <= 0) return 0;
  for (final bp in table) {
    if (conc <= bp[1]) {
      // Values in the gap between two bands (9.0 to 9.1) clamp to the band start.
      final span = bp[1] - bp[0];
      final t = span <= 0 ? 0.0 : ((conc - bp[0]) / span).clamp(0.0, 1.0);
      return bp[2] + (bp[3] - bp[2]) * t;
    }
  }
  return 500;
}

/// AQI sub-index for a PM2.5 concentration (µg/m³), continuous (not rounded).
double aqiFromPm25(double pm25) => _subIndex(_pm25Breakpoints, pm25);

/// AQI sub-index for a PM10 concentration (µg/m³), continuous (not rounded).
double aqiFromPm10(double pm10) => _subIndex(_pm10Breakpoints, pm10);

/// The color a [value] of parameter [p] is shown in.
Color colorForParameter(SensorParameter p, double value) {
  switch (p) {
    case SensorParameter.aqi:
      return gradientColor(aqiStops, value);
    case SensorParameter.pm25:
      return gradientColor(aqiStops, aqiFromPm25(value));
    case SensorParameter.pm10:
      return gradientColor(aqiStops, aqiFromPm10(value));
    case SensorParameter.temperature:
      return gradientColor(temperatureStops, value);
    case SensorParameter.humidity:
      return gradientColor(humidityStops, value);
  }
}

/// Gradient stops for drawing a legend of parameter [p], in display units.
/// PM2.5 and PM10 are expressed in their own concentrations.
List<ColorStop> legendStopsFor(SensorParameter p) {
  switch (p) {
    case SensorParameter.aqi:
      return aqiStops;
    case SensorParameter.pm25:
      return [
        for (final a in aqiStops) ColorStop(_pmAt(_pm25Breakpoints, a.v), a.c)
      ];
    case SensorParameter.pm10:
      return [
        for (final a in aqiStops) ColorStop(_pmAt(_pm10Breakpoints, a.v), a.c)
      ];
    case SensorParameter.temperature:
      return temperatureStops;
    case SensorParameter.humidity:
      return humidityStops;
  }
}

double _pmAt(List<List<double>> table, double aqi) {
  for (final bp in table) {
    if (aqi <= bp[3]) {
      final t = (aqi - bp[2]) / (bp[3] - bp[2]);
      return bp[0] + (bp[1] - bp[0]) * t.clamp(0.0, 1.0);
    }
  }
  return table.last[1];
}

// --- Contrast ---------------------------------------------------------------

/// WCAG contrast ratio between two colors (1 to 21).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Black or white, whichever reads better on [background].
Color textColorOn(Color background) {
  const dark = Color(0xFF111111);
  const light = Color(0xFFFFFFFF);
  return contrastRatio(background, dark) >= contrastRatio(background, light)
      ? dark
      : light;
}

// --- Legend -----------------------------------------------------------------

/// Everything a legend bar needs: gradient colors at positions 0..1 and the
/// numbers printed under it (in the parameter's own units).
class LegendSpec {
  final List<Color> colors;
  final List<double> positions;
  final List<double> labels;
  const LegendSpec(this.colors, this.positions, this.labels);
}

LegendSpec legendSpecFor(SensorParameter p) {
  final stops = legendStopsFor(p);
  // AQI and PM colors are positioned by AQI, the others by their own value.
  final bool byAqi = p == SensorParameter.aqi ||
      p == SensorParameter.pm25 ||
      p == SensorParameter.pm10;
  final keys = byAqi ? aqiStops.map((s) => s.v).toList() : stops.map((s) => s.v).toList();
  final lo = keys.first;
  final hi = keys.last;
  return LegendSpec(
    stops.map((s) => s.c).toList(),
    keys.map((k) => (k - lo) / (hi - lo)).toList(),
    stops.map((s) => s.v).toList(),
  );
}
