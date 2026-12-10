/// Date and time helpers shared across screens.
library;

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "Monday, 7 December 2026".
String formatLongDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

/// "7 Dec 2026".
String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}';

/// "Mon, 7 Dec".
String formatShortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1].substring(0, 3)}, ${d.day} ${_months[d.month - 1].substring(0, 3)}';

/// "7 Dec – 9 Dec 2026", or "7 Dec 2026" for a single day.
String formatDateRange(DateTime start, DateTime end) {
  final sameDay = start.year == end.year && start.month == end.month && start.day == end.day;
  if (sameDay) return formatDate(start);
  final startText = '${start.day} ${_months[start.month - 1].substring(0, 3)}'
      '${start.year == end.year ? '' : ' ${start.year}'}';
  return '$startText – ${formatDate(end)}';
}

/// "Monday" for 1 ... "Sunday" for 7.
String weekdayName(int weekday) => _weekdays[weekday - 1];

/// Parses the "08:24 AM" strings stored on attendance records into today's date.
DateTime? parseClockTime(String? text) {
  if (text == null) return null;
  try {
    final parts = text.trim().split(' ');
    if (parts.length != 2) return null;
    final hm = parts[0].split(':');
    if (hm.length != 2) return null;
    var hour = int.parse(hm[0]);
    final minute = int.parse(hm[1]);
    final period = parts[1].toUpperCase();
    if (period == 'PM' && hour != 12) hour += 12;
    if (period == 'AM' && hour == 12) hour = 0;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, hour, minute);
  } catch (_) {
    return null;
  }
}

/// Time between two stored clock times, or null if either is missing.
Duration? workedTime(String? checkIn, String? checkOut) {
  final a = parseClockTime(checkIn);
  final b = parseClockTime(checkOut);
  if (a == null || b == null) return null;
  final diff = b.difference(a);
  return diff.isNegative ? null : diff;
}

/// "8h 12m".
String formatHours(Duration d) => '${d.inHours}h ${d.inMinutes % 60}m';

/// "8h 12m" between two stored clock times, or null if either is missing.
String? workedDuration(String? checkIn, String? checkOut) {
  final diff = workedTime(checkIn, checkOut);
  return diff == null ? null : formatHours(diff);
}

/// "December 2026".
String formatMonthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';

/// "just now", "5 min ago", "3 hours ago", "2 days ago", "1 week ago".
String timeAgo(DateTime then) {
  final diff = DateTime.now().difference(then);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
  if (diff.inDays < 7) return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
  final weeks = (diff.inDays / 7).floor();
  return '$weeks week${weeks > 1 ? 's' : ''} ago';
}

/// Current time in Malaysia (UTC+8; Malaysia has no daylight saving).
///
/// Used instead of the timezone package, whose full database took long
/// enough to load on the UI thread that Android showed "isn't responding".
/// The result's fields (hour, day...) are Malaysian wall-clock values.
DateTime malaysiaNow() => DateTime.now().toUtc().add(const Duration(hours: 8));

/// "Monday, 7 December" (page subtitles).
String formatDayMonth(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

/// "21 Dec" (leave requests in the current year).
String formatDayShortMonth(DateTime d) => '${d.day} ${_months[d.month - 1].substring(0, 3)}';

/// "now", "5m ago", "2h ago", "4d ago", "3w ago" (notification lists).
String shortAgo(DateTime then) {
  final diff = DateTime.now().difference(then);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}

/// "8:24 AM" from a stored "08:24 AM".
String trimClock(String? text) {
  if (text == null || text.trim().isEmpty) return '—';
  final t = text.trim();
  return t.startsWith('0') ? t.substring(1) : t;
}

/// "08:24 AM": the clock text stored on attendance records.
String formatClockTime(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final period = hour < 12 ? 'AM' : 'PM';
  return '${h12.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} $period';
}
