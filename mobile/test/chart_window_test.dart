import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/chart_window.dart';
import 'package:mobile/screens/graphs_screen.dart';

void main() {
  final range = (
    start: DateTime.utc(2026, 12, 1),
    end: DateTime.utc(2026, 12, 2),
  );

  test('zooming in keeps the anchored moment in place', () {
    final w = zoomWindow(range, range, 0.5, 0.25);
    expect(w.end.difference(w.start), const Duration(hours: 12));
    // 06:00 was a quarter of the way across, and still is.
    expect(w.start, DateTime.utc(2026, 12, 1, 3));
  });

  test('zooming never leaves the range and never goes below 30 minutes', () {
    final out = zoomWindow(range, range, 4, 0.5);
    expect(out, range);
    var w = range;
    for (var i = 0; i < 50; i++) {
      w = zoomWindow(range, w, 0.5, 1);
    }
    expect(w.end.difference(w.start), kMinChartWindow);
    expect(w.end, range.end);
  });

  test('a range shorter than the minimum is shown whole', () {
    final short = (
      start: DateTime.utc(2026, 12, 1),
      end: DateTime.utc(2026, 12, 1, 0, 10),
    );
    expect(zoomWindow(short, short, 0.1, 0.5), short);
  });

  test('panning slides along and stops at the edges', () {
    final w = zoomWindow(range, range, 0.25, 0.5); // 09:00 to 15:00
    final later = panWindow(range, w, 0.5);
    expect(later.start, DateTime.utc(2026, 12, 1, 12));
    final far = panWindow(range, w, 10);
    expect(far.end, range.end);
    expect(far.end.difference(far.start), const Duration(hours: 6));
    expect(panWindow(range, w, -10).start, range.start);
  });

  test('isWholeRange', () {
    expect(isWholeRange(range, range), isTrue);
    expect(isWholeRange(range, zoomWindow(range, range, 0.9, 0)), isFalse);
  });

  test('the value axis is round and covers what is shown', () {
    final a = niceValueAxis(13.2, 47.9);
    expect(a.min, lessThanOrEqualTo(13.2));
    expect(a.max, greaterThanOrEqualTo(47.9));
    expect(a.min % a.step, closeTo(0, 1e-9));
    expect(a.max % a.step, closeTo(0, 1e-9));
    // Non-negative values keep a zero floor.
    expect(niceValueAxis(0.2, 3).min, 0);
    // One flat value still gets a height.
    final flat = niceValueAxis(20, 20);
    expect(flat.max, greaterThan(flat.min));
  });
}
