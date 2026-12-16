// Zooming a time chart: the part of the chosen range that is on screen.
//
// The chosen range (6 h, 24 h, ..., or custom) is the outer limit; zooming in
// shows a smaller window of it, around the point under the pointer, and
// panning moves that window without leaving the range.

typedef TimeWindow = ({DateTime start, DateTime end});

/// Narrowest window: below this the averaged points are too few to read.
const Duration kMinChartWindow = Duration(minutes: 30);

Duration _span(TimeWindow w) => w.end.difference(w.start);

/// [window] scaled by [factor] (below 1 zooms in, above 1 zooms out), keeping
/// the moment at [anchor] (0 = left edge, 1 = right edge) where it is. The
/// result stays inside [range] and is never narrower than [kMinChartWindow].
TimeWindow zoomWindow(
  TimeWindow range,
  TimeWindow window,
  double factor,
  double anchor,
) {
  final rangeMs = _span(range).inMilliseconds;
  final minMs = kMinChartWindow.inMilliseconds < rangeMs
      ? kMinChartWindow.inMilliseconds
      : rangeMs;
  final a = anchor.clamp(0.0, 1.0);
  final spanMs = _span(window).inMilliseconds;
  final newMs = (spanMs * factor).round().clamp(minMs, rangeMs);
  final pivot = window.start.millisecondsSinceEpoch + spanMs * a;
  final start = (pivot - newMs * a).round();
  return _fit(range, start, newMs);
}

/// [window] moved by [fraction] of its width (negative = earlier).
TimeWindow panWindow(TimeWindow range, TimeWindow window, double fraction) {
  final spanMs = _span(window).inMilliseconds;
  final start =
      window.start.millisecondsSinceEpoch + (spanMs * fraction).round();
  return _fit(range, start, spanMs);
}

/// True when [window] is the whole [range] (nothing zoomed).
bool isWholeRange(TimeWindow range, TimeWindow window) =>
    !window.start.isAfter(range.start) && !window.end.isBefore(range.end);

/// A window [spanMs] wide starting at [startMs], slid back inside [range].
TimeWindow _fit(TimeWindow range, int startMs, int spanMs) {
  final lo = range.start.millisecondsSinceEpoch;
  final hi = range.end.millisecondsSinceEpoch;
  var s = startMs;
  if (s < lo) s = lo;
  if (s + spanMs > hi) s = hi - spanMs;
  return (
    start: DateTime.fromMillisecondsSinceEpoch(s, isUtc: true),
    end: DateTime.fromMillisecondsSinceEpoch(s + spanMs, isUtc: true),
  );
}
