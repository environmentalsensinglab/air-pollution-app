// Color scales for map coloring by different parameters.
//
// Two mappings are provided:
//  - colorForParameter:        stepped (categorical) color, used for markers.
//  - colorForParameterSmooth:  a continuous spectrum, used for the interpolated
//    heatmap so that e.g. an AQI of 25 reads as green->yellow halfway, not a
//    flat "good" block. Values blend smoothly across the whole range.

import 'package:flutter/material.dart';
import 'package:mobile/models/reading.dart';

// --- Category colors (US EPA palette) -------------------------------------
const Color _green = Color(0xFF00E400);
const Color _yellow = Color(0xFFFFFF00);
const Color _orange = Color(0xFFFF7E00);
const Color _red = Color(0xFFFF0000);
const Color _purple = Color(0xFF8F3F97);
const Color _maroon = Color(0xFF7E0023);

class _Stop {
  final double v;
  final Color c;
  const _Stop(this.v, this.c);
}

// Gradient stops anchored at each category's MIDPOINT, so a value sits mostly
// in its own category color and only blends near a boundary. This keeps e.g.
// AQI 39 green (Good), 55 yellow (Moderate), and orange only past ~100 — while
// still giving a smooth spectrum within and across bands.
// AQI categories: Good 0-50, Moderate 51-100, USG 101-150, Unhealthy 151-200,
// VeryUnhealthy 201-300, Hazardous 301+.
const List<_Stop> _aqiStops = [
  _Stop(25, _green),
  _Stop(75, _yellow),
  _Stop(125, _orange),
  _Stop(175, _red),
  _Stop(250, _purple),
  _Stop(400, _maroon),
];

// PM2.5 (µg/m³), anchored at the midpoints of the 2024 EPA bands.
const List<_Stop> _pm25Stops = [
  _Stop(4.5, _green),
  _Stop(22, _yellow),
  _Stop(45, _orange),
  _Stop(90, _red),
  _Stop(175, _purple),
  _Stop(375, _maroon),
];

// PM10 (µg/m³), anchored at the midpoints of the US EPA bands.
const List<_Stop> _pm10Stops = [
  _Stop(27, _green),
  _Stop(104, _yellow),
  _Stop(204, _orange),
  _Stop(304, _red),
  _Stop(389, _purple),
  _Stop(514, _maroon),
];

Color _lerp(Color a, Color b, double t) =>
    Color.lerp(a, b, t.clamp(0.0, 1.0))!;

/// Continuous gradient lookup across [stops].
Color _gradient(List<_Stop> stops, double value) {
  if (value <= stops.first.v) return stops.first.c;
  for (int i = 1; i < stops.length; i++) {
    if (value <= stops[i].v) {
      final span = stops[i].v - stops[i - 1].v;
      final t = span <= 0 ? 0.0 : (value - stops[i - 1].v) / span;
      return _lerp(stops[i - 1].c, stops[i].c, t);
    }
  }
  return stops.last.c;
}

// Category UPPER boundaries (not midpoints) for crisp marker colors.
const List<_Stop> _aqiBands = [
  _Stop(50, _green),
  _Stop(100, _yellow),
  _Stop(150, _orange),
  _Stop(200, _red),
  _Stop(300, _purple),
  _Stop(500, _maroon),
];
const List<_Stop> _pm25Bands = [
  _Stop(9, _green),
  _Stop(35.4, _yellow),
  _Stop(55.4, _orange),
  _Stop(125.4, _red),
  _Stop(225.4, _purple),
  _Stop(500.4, _maroon),
];
const List<_Stop> _pm10Bands = [
  _Stop(54, _green),
  _Stop(154, _yellow),
  _Stop(254, _orange),
  _Stop(354, _red),
  _Stop(424, _purple),
  _Stop(604, _maroon),
];

/// Nearest category color (stepped) — finds the first band whose ceiling >= value.
Color _stepped(List<_Stop> bands, double value) {
  for (final s in bands) {
    if (value <= s.v) return s.c;
  }
  return bands.last.c;
}

List<_Stop>? _bandsFor(SensorParameter p) {
  switch (p) {
    case SensorParameter.aqi:
      return _aqiBands;
    case SensorParameter.pm25:
      return _pm25Bands;
    case SensorParameter.pm10:
      return _pm10Bands;
    case SensorParameter.temperature:
    case SensorParameter.humidity:
      return null;
  }
}

// Temperature gradient: cold (blue) -> comfortable (green) -> hot (red).
Color _temperatureColor(double c) {
  if (c <= 20) {
    return _lerp(const Color(0xFF2166AC), const Color(0xFF66BD63), c / 20.0);
  }
  return _lerp(const Color(0xFF66BD63), const Color(0xFFD73027), (c - 20) / 20.0);
}

// Humidity gradient: dry (tan) -> humid (blue), 0%..100%.
Color _humidityColor(double h) =>
    _lerp(const Color(0xFFD9B38C), const Color(0xFF2166AC), h / 100.0);

List<_Stop>? _stopsFor(SensorParameter p) {
  switch (p) {
    case SensorParameter.aqi:
      return _aqiStops;
    case SensorParameter.pm25:
      return _pm25Stops;
    case SensorParameter.pm10:
      return _pm10Stops;
    case SensorParameter.temperature:
    case SensorParameter.humidity:
      return null; // handled by their own gradients
  }
}

/// Stepped (categorical) color — used for markers.
Color colorForParameter(SensorParameter p, double value) {
  final bands = _bandsFor(p);
  if (bands != null) return _stepped(bands, value);
  return p == SensorParameter.temperature
      ? _temperatureColor(value)
      : _humidityColor(value);
}

/// Continuous spectrum color — used for the interpolated heatmap.
Color colorForParameterSmooth(SensorParameter p, double value) {
  final stops = _stopsFor(p);
  if (stops != null) return _gradient(stops, value);
  return p == SensorParameter.temperature
      ? _temperatureColor(value)
      : _humidityColor(value);
}
