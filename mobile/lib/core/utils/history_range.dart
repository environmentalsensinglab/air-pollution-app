// Time range and averaging choices for the graphs and the table.
//
// The rules mirror the server's (backend/app/services/aggregation.py): which
// averaging is the default for a range, and which averagings would return too
// many points. The server is the authority; this only keeps the app from
// offering choices that the server would reject.

enum RangePreset { h6, h24, d7, d30, custom }

extension RangePresetInfo on RangePreset {
  Duration? get duration {
    switch (this) {
      case RangePreset.h6:
        return const Duration(hours: 6);
      case RangePreset.h24:
        return const Duration(hours: 24);
      case RangePreset.d7:
        return const Duration(days: 7);
      case RangePreset.d30:
        return const Duration(days: 30);
      case RangePreset.custom:
        return null;
    }
  }
}

enum Averaging { auto, raw, m5, m10, m30, h1, d1 }

extension AveragingInfo on Averaging {
  /// The name the server expects (null for auto: the server picks).
  String? get apiName {
    switch (this) {
      case Averaging.auto:
        return null;
      case Averaging.raw:
        return 'raw';
      case Averaging.m5:
        return '5m';
      case Averaging.m10:
        return '10m';
      case Averaging.m30:
        return '30m';
      case Averaging.h1:
        return '1h';
      case Averaging.d1:
        return '1d';
    }
  }

  Duration? get length {
    switch (this) {
      case Averaging.m5:
        return const Duration(minutes: 5);
      case Averaging.m10:
        return const Duration(minutes: 10);
      case Averaging.m30:
        return const Duration(minutes: 30);
      case Averaging.h1:
        return const Duration(hours: 1);
      case Averaging.d1:
        return const Duration(days: 1);
      case Averaging.auto:
      case Averaging.raw:
        return null;
    }
  }
}

/// The server never returns more than this many points for one sensor.
const int kMaxPointsPerSeries = 1000;

/// The averaging the server uses when none is asked for.
Averaging defaultAveragingFor(Duration span) {
  if (span <= const Duration(days: 3)) return Averaging.raw;
  if (span <= const Duration(days: 6)) return Averaging.m10;
  if (span <= const Duration(days: 20)) return Averaging.m30;
  if (span <= const Duration(days: 41)) return Averaging.h1;
  return Averaging.d1;
}

/// [choice] with auto resolved for [span].
Averaging resolveAveraging(Averaging choice, Duration span) =>
    choice == Averaging.auto ? defaultAveragingFor(span) : choice;

/// Whether [choice] over [span] stays within the point cap. Raw cannot be known
/// in advance (about one reading per 5 minutes), so it is allowed up to 3 days.
bool averagingAllowed(Averaging choice, Duration span) {
  final resolved = resolveAveraging(choice, span);
  if (resolved == Averaging.raw) return span <= const Duration(days: 3);
  final length = resolved.length!;
  return (span.inSeconds / length.inSeconds).floor() + 1 <= kMaxPointsPerSeries;
}

/// Gap between points beyond which a line is broken instead of connected.
Duration gapThreshold(Averaging resolved) {
  final length = resolved.length;
  if (length == null) return const Duration(minutes: 20); // raw
  return length * 2 + const Duration(minutes: 1);
}
