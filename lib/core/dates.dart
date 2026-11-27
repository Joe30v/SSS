/// Dates in SSS are stored as plain calendar days ('2026-11-15') so a Sunday
/// is the same Sunday in every time zone.
library;

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Parses 'YYYY-MM-DD' into a UTC date with no time part.
DateTime parseDay(String day) {
  final p = day.split('-');
  return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// Turns any DateTime into the 'YYYY-MM-DD' key used in Firestore.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Today in the device's local calendar, as a day key.
String todayKey() => dayKey(DateTime.now());

/// "Sun, 15 Nov 2026"
String formatLong(String day) {
  final d = parseDay(day);
  return '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// "15 Nov"
String formatShort(String day) {
  final d = parseDay(day);
  return '${d.day} ${_months[d.month - 1]}';
}

/// "Nov"
String monthShort(String day) => _months[parseDay(day).month - 1];

/// Next Sunday on or after [from].
String nextSundayOnOrAfter(DateTime from) {
  final d = DateTime.utc(from.year, from.month, from.day);
  final add = (DateTime.sunday - d.weekday) % 7;
  return dayKey(d.add(Duration(days: add)));
}
