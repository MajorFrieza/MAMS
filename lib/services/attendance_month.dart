import '../utils/formatters.dart';
import 'language.dart';
import 'working_hours.dart';

/// What a day in a staff member's month was.
enum DayKind {
  onTime,
  late,
  leave,
  absent,

  /// The office is closed (Sunday).
  closed,

  /// A public holiday.
  holiday,

  /// Nothing to show: still to come, today before a check-in, or before the
  /// staff member joined.
  none,
}

/// One day's attendance record, from either the staff member's own records
/// or the admin console.
class DayRecord {
  const DayRecord({
    required this.day,
    required this.status,
    this.checkIn,
    this.checkOut,
    this.manual = false,
    this.faceSkipped = false,
  });

  /// Calendar day (midnight, local time).
  final DateTime day;
  final String status;
  final String? checkIn;
  final String? checkOut;
  final bool manual;
  final bool faceSkipped;

  bool get isLate => status.toLowerCase() == 'late';
}

/// Approved leave from [start] to [end], both days included.
class LeaveSpan {
  const LeaveSpan({required this.start, required this.end, required this.type});

  final DateTime start;
  final DateTime end;

  /// "Annual" or "Compassionate".
  final String type;

  bool covers(DateTime day) {
    final d = dateOnly(day);
    return !d.isBefore(dateOnly(start)) && !d.isAfter(dateOnly(end));
  }
}

/// One day in the month, worked out from the records and leave.
class DayMark {
  const DayMark({required this.day, required this.kind, this.record, this.leaveType, this.holidayName});

  final DateTime day;
  final DayKind kind;
  final DayRecord? record;

  /// Set when [kind] is [DayKind.leave].
  final String? leaveType;

  /// Set when [kind] is [DayKind.holiday].
  final String? holidayName;

  Duration? get worked => workedTime(record?.checkIn, record?.checkOut);

  /// "On time", "Late", "Annual leave", "Absent", "Closed" or "".
  String get label => switch (kind) {
    DayKind.onTime => tr('On time'),
    DayKind.late => tr('Late'),
    DayKind.leave => leaveType == null ? tr('On leave') : leaveName(leaveType!),
    DayKind.absent => tr('Absent'),
    DayKind.closed => tr('Closed'),
    DayKind.holiday => holidayName ?? tr('Public holiday'),
    DayKind.none => '',
  };
}

/// Totals for a month.
class MonthSummary {
  const MonthSummary({
    required this.workingDays,
    required this.onTime,
    required this.late,
    required this.leave,
    required this.absent,
    required this.worked,
    required this.faceNotChecked,
    required this.byAdmin,
  });

  /// Working days counted so far (excludes days still to come).
  final int workingDays;
  final int onTime;
  final int late;
  final int leave;
  final int absent;
  final Duration worked;
  final int faceNotChecked;
  final int byAdmin;

  int get present => onTime + late;
}

/// A staff member's month, day by day.
class AttendanceMonth {
  AttendanceMonth._(this.month, this.days, this.today);

  /// The first of the month.
  final DateTime month;
  final List<DayMark> days;

  /// The day it was worked out on. Days after it show on the calendar (such
  /// as booked leave) but don't count in the totals yet.
  final DateTime today;

  /// The days that have happened, up to and including today.
  Iterable<DayMark> get daysSoFar => days.where((d) => !d.day.isAfter(today));

  /// Works out each day of [month] from [records] and approved [leave].
  ///
  /// A working day with no record and no leave is absent once it has passed
  /// (today isn't absent yet). Days before [joined] count for nothing.
  factory AttendanceMonth.build({
    required DateTime month,
    required Iterable<DayRecord> records,
    required Iterable<LeaveSpan> leave,
    required DateTime today,
    DateTime? joined,
  }) {
    final first = DateTime(month.year, month.month);
    final todayDate = dateOnly(today);
    final joinedDate = joined == null ? null : dateOnly(joined);
    final byDay = {for (final r in records) dateOnly(r.day): r};
    final leaveList = leave.toList();
    final days = <DayMark>[];
    for (var d = first; d.month == first.month; d = DateTime(d.year, d.month, d.day + 1)) {
      final record = byDay[d];
      final onLeave = leaveList.where((l) => l.covers(d)).firstOrNull;
      final holiday = WorkingHours.holidayOn(d);
      final DayKind kind;
      if (record != null) {
        kind = record.isLate ? DayKind.late : DayKind.onTime;
      } else if (holiday != null) {
        kind = DayKind.holiday;
      } else if (WorkingHours.getHoursForDay(d.weekday) == null) {
        kind = DayKind.closed;
      } else if (onLeave != null) {
        kind = DayKind.leave;
      } else if (!d.isBefore(todayDate) || (joinedDate != null && d.isBefore(joinedDate))) {
        kind = DayKind.none;
      } else {
        kind = DayKind.absent;
      }
      days.add(
        DayMark(
          day: d,
          kind: kind,
          record: record,
          leaveType: kind == DayKind.leave ? onLeave!.type : null,
          holidayName: holiday?.name,
        ),
      );
    }
    return AttendanceMonth._(first, days, todayDate);
  }

  MonthSummary get summary {
    int count(DayKind k) => daysSoFar.where((d) => d.kind == k).length;
    final recorded = daysSoFar.where((d) => d.record != null).map((d) => d.record!);
    return MonthSummary(
      workingDays: daysSoFar
          .where((d) => d.kind != DayKind.closed && d.kind != DayKind.holiday && d.kind != DayKind.none)
          .length,
      onTime: count(DayKind.onTime),
      late: count(DayKind.late),
      leave: count(DayKind.leave),
      absent: count(DayKind.absent),
      worked: daysSoFar.fold(Duration.zero, (sum, d) => sum + (d.worked ?? Duration.zero)),
      faceNotChecked: recorded.where((r) => r.faceSkipped && !r.manual).length,
      byAdmin: recorded.where((r) => r.manual).length,
    );
  }

  DayMark? dayOf(DateTime day) {
    final d = dateOnly(day);
    return days.where((m) => m.day == d).firstOrNull;
  }
}

/// Midnight of [d]'s calendar day.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
