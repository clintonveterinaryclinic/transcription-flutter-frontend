import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';

/// Like `Dec 25, 2026, 3:30 PM`. [seconds] is a Unix timestamp.
String formatDate(BuildContext context, Int64 seconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000);
  final localizations = MaterialLocalizations.of(context);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(date),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${localizations.formatShortDate(date)}, $time';
}
