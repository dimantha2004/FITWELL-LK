import 'package:intl/intl.dart';

final _day = DateFormat('EEE, d MMM');
final _dayYear = DateFormat('d MMM yyyy');
final _time = DateFormat('h:mm a');
final _short = DateFormat('d MMM');

String formatDay(DateTime d) {
  final local = d.toLocal();
  final today = dateOnly(DateTime.now());
  final diff = today.difference(dateOnly(local)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return local.year == today.year ? _day.format(local) : _dayYear.format(local);
}

String formatDate(DateTime d) => _dayYear.format(d.toLocal());
String formatShortDate(DateTime d) => _short.format(d.toLocal());
String formatTime(DateTime d) => _time.format(d.toLocal());

String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String formatMl(int ml) => ml >= 1000 ? '${(ml / 1000).toStringAsFixed(ml % 1000 == 0 ? 0 : 1)} L' : '$ml ml';

/// Trims trailing ".0" so 70.0 shows as 70 but 70.5 stays.
String formatNumber(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

String plural(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Monday of the week containing [d].
DateTime startOfWeek(DateTime d) => dateOnly(d).subtract(Duration(days: d.weekday - 1));
