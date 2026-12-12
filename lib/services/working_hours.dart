import 'language.dart';
import 'office_settings.dart';

/// Office hours and holidays, from the office's settings (see
/// [OfficeSettings]; an admin changes them in the console).
class WorkingHours {
  WorkingHours._();

  static OfficeSettings get _settings => OfficeSettings.current.value;

  /// Hours for a weekday (1 = Monday ... 7 = Sunday) as
  /// {startHour, startMinute, endHour, endMinute}, or null if closed.
  static Map<String, int>? getHoursForDay(int weekday) {
    final h = _settings.hours[weekday];
    if (h == null) return null;
    return {
      'startHour': h.start ~/ 60,
      'startMinute': h.start % 60,
      'endHour': h.end ~/ 60,
      'endMinute': h.end % 60,
    };
  }

  /// Start time in minutes since midnight, or null if closed.
  static int? getStartTimeMinutes(int weekday) => _settings.hours[weekday]?.start;

  /// End time in minutes since midnight, or null if closed.
  static int? getEndTimeMinutes(int weekday) => _settings.hours[weekday]?.end;

  /// The public holiday on [day]'s calendar date, if there is one.
  static Holiday? holidayOn(DateTime day) => _settings.holidayOn(day);

  /// True when the office is open on [day]: not a closed weekday and not a
  /// public holiday.
  static bool isWorkingDay(DateTime day) => getHoursForDay(day.weekday) != null && holidayOn(day) == null;

  /// 'Late' or 'Present' for a check-in at [checkInTime] (Malaysian wall
  /// clock). Anyone who comes in on a closed day or a holiday is Present.
  static String determineStatus({required DateTime checkInTime, required int weekday}) {
    final startMinutes = getStartTimeMinutes(weekday);
    if (startMinutes == null || holidayOn(checkInTime) != null) return 'Present';
    final checkInMinutes = checkInTime.hour * 60 + checkInTime.minute;
    return checkInMinutes > startMinutes ? 'Late' : 'Present';
  }

  /// "8:30 AM – 5:30 PM", or "Closed".
  static String getFormattedHours(int weekday) {
    final h = _settings.hours[weekday];
    if (h == null) return tr('Closed');
    return '${formatMinutes(h.start)} – ${formatMinutes(h.end)}';
  }

  /// Hours for the calendar day [day]: the holiday's name on a holiday.
  static String describeDay(DateTime day) {
    final holiday = holidayOn(day);
    return holiday != null ? tr('Closed for {name}', {'name': holiday.name}) : getFormattedHours(day.weekday);
  }

  /// "8:30 AM" for 510.
  static String formatMinutes(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }

  /// Working days from the 1st of [day]'s month up to [day], holidays left
  /// out.
  static int workingDaysSoFar(DateTime day) {
    var count = 0;
    for (var d = 1; d <= day.day; d++) {
      if (isWorkingDay(DateTime(day.year, day.month, d))) count++;
    }
    return count;
  }
}
