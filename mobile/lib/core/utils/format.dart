// Date and time formatting that follows the app language.
//
// Hebrew writes the day before the month, so 7 October is "07-10" there and
// "10-07" in English.

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

bool _isHebrew(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'he';

/// "10-07 14:30" (English) or "07-10 14:30" (Hebrew), in local time.
String formatDateTime(BuildContext context, DateTime t) {
  final pattern = _isHebrew(context) ? 'dd-MM HH:mm' : 'MM-dd HH:mm';
  return DateFormat(pattern).format(t.toLocal());
}

/// "10-07" or "07-10".
String formatDate(BuildContext context, DateTime t) {
  final pattern = _isHebrew(context) ? 'dd-MM' : 'MM-dd';
  return DateFormat(pattern).format(t.toLocal());
}

/// "14:30" in local time.
String formatTime(DateTime t) => DateFormat('HH:mm').format(t.toLocal());

/// Keeps a run of numbers, units or coordinates in left-to-right order inside
/// right-to-left (Hebrew) text, e.g. "5.6 µg/m³" or "31.8969° N, 35.0088° E".
String ltr(String text) => '\u2066$text\u2069';
