import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/utils/history_range.dart';
import 'package:mobile/widgets/history_controls.dart';

void main() {
  test('default averaging matches the server rules', () {
    expect(defaultAveragingFor(const Duration(hours: 6)), Averaging.raw);
    expect(defaultAveragingFor(const Duration(days: 3)), Averaging.raw);
    expect(defaultAveragingFor(const Duration(days: 4)), Averaging.m10);
    expect(defaultAveragingFor(const Duration(days: 6)), Averaging.m10);
    expect(defaultAveragingFor(const Duration(days: 7)), Averaging.m30);
    expect(defaultAveragingFor(const Duration(days: 30)), Averaging.h1);
    expect(defaultAveragingFor(const Duration(days: 90)), Averaging.d1);
  });

  test('every default stays within the point cap', () {
    for (var days = 1; days <= 365; days++) {
      final span = Duration(days: days);
      expect(averagingAllowed(Averaging.auto, span), isTrue, reason: '$days d');
    }
  });

  test('choices that would exceed the cap are not offered', () {
    expect(averagingAllowed(Averaging.m5, const Duration(hours: 24)), isTrue);
    expect(averagingAllowed(Averaging.m5, const Duration(days: 7)), isFalse);
    expect(averagingAllowed(Averaging.m10, const Duration(days: 7)), isFalse);
    expect(averagingAllowed(Averaging.m30, const Duration(days: 20)), isTrue);
    expect(averagingAllowed(Averaging.m30, const Duration(days: 30)), isFalse);
    expect(averagingAllowed(Averaging.raw, const Duration(days: 3)), isTrue);
    expect(averagingAllowed(Averaging.raw, const Duration(days: 4)), isFalse);
    expect(averagingAllowed(Averaging.d1, const Duration(days: 365)), isTrue);
  });

  test('a preset ends now; a custom range is used as given', () {
    final now = DateTime.utc(2026, 10, 8, 12);
    final preset = const HistorySelection(preset: RangePreset.d7).resolve(now);
    expect(preset.end, now);
    expect(preset.end.difference(preset.start), const Duration(days: 7));

    final custom = HistorySelection(
      preset: RangePreset.custom,
      customStart: DateTime.utc(2026, 10, 7, 7),
      customEnd: DateTime.utc(2026, 10, 7, 11),
    ).resolve(now);
    expect(custom.start, DateTime.utc(2026, 10, 7, 7));
    expect(custom.end, DateTime.utc(2026, 10, 7, 11));
  });

  test('lines are broken across gaps longer than two buckets', () {
    expect(gapThreshold(Averaging.m10), const Duration(minutes: 21));
    expect(gapThreshold(Averaging.raw), const Duration(minutes: 20));
  });
}
