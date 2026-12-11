import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart' show Brightness, Color, ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:mams/services/appearance.dart';
import 'package:mams/models/attendance_record.dart';
import 'package:mams/services/attendance_database.dart';
import 'package:mams/services/attendance_month.dart';
import 'package:mams/services/month_report.dart';
import 'package:mams/services/office_settings.dart';
import 'package:mams/services/demo_data.dart';
import 'package:mams/services/working_hours.dart';
import 'package:mams/theme/mams_theme.dart';
import 'package:mams/utils/formatters.dart';

void main() {
  group('clock text', () {
    test('formats times the way check-ins store them', () {
      expect(formatClockTime(8, 5), '08:05 AM');
      expect(formatClockTime(0, 0), '12:00 AM');
      expect(formatClockTime(12, 30), '12:30 PM');
      expect(formatClockTime(17, 45), '05:45 PM');
    });

    test('reads stored times back', () {
      final t = parseClockTime('05:45 PM')!;
      expect([t.hour, t.minute], [17, 45]);
      expect(parseClockTime('12:10 AM')!.hour, 0);
      expect(parseClockTime('nonsense'), isNull);
      expect(parseClockTime(null), isNull);
    });

    test('trims the leading zero for display', () {
      expect(trimClock('08:24 AM'), '8:24 AM');
      expect(trimClock('11:02 AM'), '11:02 AM');
      expect(trimClock(null), '—');
    });
  });

  group('working hours', () {
    test('late only after the start time', () {
      final monday = DateTime(2026, 12, 7);
      expect(monday.weekday, DateTime.monday);
      String at(int h, int m) => WorkingHours.determineStatus(
            checkInTime: DateTime(2026, 12, 7, h, m),
            weekday: monday.weekday,
          );
      expect(at(8, 30), 'Present');
      expect(at(8, 31), 'Late');
      expect(at(7, 59), 'Present');
    });

    test('Sunday is closed, Saturday is a half day', () {
      expect(WorkingHours.getHoursForDay(DateTime.sunday), isNull);
      expect(WorkingHours.getFormattedHours(DateTime.saturday), '8:30 AM – 12:30 PM');
    });

    test('counts working days so far this month', () {
      // 1–8 December 2026: Tue to Tue, with one Sunday.
      expect(WorkingHours.workingDaysSoFar(DateTime(2026, 12, 8)), 7);
    });
  });

  group('demo data', () {
    test('the same staff member and day always give the same record', () {
      final day = DateTime(2026, 12, 8);
      final a = DemoData.planFor('demo-staff-daniel', day);
      final b = DemoData.planFor('demo-staff-daniel', day);
      expect(a?.inHour, b?.inHour);
      expect(a?.inMinute, b?.inMinute);
      expect(a?.outHour, b?.outHour);
    });

    test('no records on closed days, and sensible times on working days', () {
      expect(DemoData.planFor('demo-staff-daniel', DateTime(2026, 12, 6)), isNull); // Sunday
      var present = 0;
      for (var d = 1; d <= 31; d++) {
        final day = DateTime(2026, 12, d);
        if (day.weekday == DateTime.sunday) continue;
        for (final uid in ['a', 'b', 'c', 'd']) {
          final p = DemoData.planFor(uid, day);
          if (p == null) continue;
          present++;
          final inAt = p.inHour * 60 + p.inMinute;
          final outAt = p.outHour * 60 + p.outMinute;
          expect(inAt, inInclusiveRange(7 * 60 + 55, 9 * 60));
          expect(outAt, greaterThan(inAt));
        }
      }
      expect(present, greaterThan(80)); // Most days are attended.
    });
  });

  group('check-in record', () {
    final day = DateTime.utc(2026, 12, 8, 16);
    AttendanceRecord scan({
      AttendanceRecord? existing,
      required bool isCheckIn,
      bool skipped = false,
      String time = '08:10 AM',
      String status = 'Present',
    }) =>
        AttendanceRecord.afterScan(
          existing: existing,
          isCheckIn: isCheckIn,
          date: day,
          time: time,
          status: status,
          facePath: skipped ? 'not-checked' : 'web',
          faceSkipped: skipped,
          address: 'Main office',
        );

    test('a check-in starts the day with its time and status', () {
      final r = scan(isCheckIn: true, status: 'Late', time: '08:45 AM');
      expect(r.checkInTime, '08:45 AM');
      expect(r.checkOutTime, isNull);
      expect(r.status, 'Late');
      expect(r.faceSkipped, isFalse);
      expect(r.toMap().containsKey('faceSkipped'), isFalse);
    });

    test('a check-out keeps the check-in time and status', () {
      final checkIn = scan(isCheckIn: true, status: 'Late', time: '08:45 AM');
      final r = scan(existing: checkIn, isCheckIn: false, time: '05:31 PM');
      expect(r.checkInTime, '08:45 AM');
      expect(r.checkOutTime, '05:31 PM');
      expect(r.status, 'Late');
    });

    test('a skipped scan tags the record for the admin', () {
      final r = scan(isCheckIn: true, skipped: true);
      expect(r.faceSkipped, isTrue);
      expect(r.toMap()['faceSkipped'], isTrue);
      expect(r.faceImagePath, 'not-checked');
    });

    test('the tag stays when a later scan works', () {
      final checkIn = scan(isCheckIn: true, skipped: true);
      final r = scan(existing: checkIn, isCheckIn: false, time: '05:31 PM');
      expect(r.faceSkipped, isTrue);
    });

    test('the tag is read back from the database', () {
      final r = AttendanceRecord.fromMap({'status': 'Present', 'faceSkipped': true}, 'id');
      expect(r.faceSkipped, isTrue);
      expect(AttendanceRecord.fromMap({'status': 'Present'}, 'id').faceSkipped, isFalse);
    });
  });

  group("finding a day's record", () {
    test('a new check-in looks in its own day, not the day before', () {
      // Midnight 9 Dec in Malaysia is 16:00 UTC on 8 Dec; a new check-in
      // carries that moment as a UTC date.
      final midnight = DateTime.utc(2026, 12, 8, 16);
      final day = dayWindow(midnight);
      final yesterday = DateTime.utc(2026, 12, 7, 16);
      bool contains(DateTime t) => !t.isBefore(day.start) && t.isBefore(day.end);
      expect(contains(midnight), isTrue);
      expect(contains(yesterday), isFalse);
      expect(contains(midnight.add(const Duration(hours: 23, minutes: 59))), isTrue);
      expect(contains(midnight.add(const Duration(days: 1))), isFalse);
    });

    test('the same window whether the date is UTC or local', () {
      final utc = DateTime.utc(2026, 12, 8, 16);
      expect(dayWindow(utc.toLocal()).start.isAtSameMomentAs(dayWindow(utc).start), isTrue);
    });
  });

  group('times shown for a record', () {
    // 9 Dec 2026 (a Wednesday), Malaysian time, as a server timestamp.
    Timestamp my(int hour, int minute) =>
        Timestamp.fromDate(DateTime.utc(2026, 12, 9, hour - 8, minute));

    test("the server's time wins over the phone's", () {
      final shown = AttendanceRecord.shownTimes({
        'checkInTime': '08:00 AM', // the phone said on time
        'status': 'Present',
        'checkInAt': my(9, 14), // the server says 9:14
        'checkOutTime': '06:00 PM',
        'checkOutAt': my(17, 32),
      });
      expect(shown.checkIn, '09:14 AM');
      expect(shown.checkOut, '05:32 PM');
      expect(shown.status, 'Late');
    });

    test("on time by the server's clock is Present", () {
      final shown = AttendanceRecord.shownTimes({'checkInTime': '09:00 AM', 'status': 'Late', 'checkInAt': my(8, 20)});
      expect(shown.status, 'Present');
    });

    test('old and hand-entered records show their text', () {
      final shown = AttendanceRecord.shownTimes({'checkInTime': '08:45 AM', 'checkOutTime': null, 'status': 'Late'});
      expect(shown.checkIn, '08:45 AM');
      expect(shown.checkOut, isNull);
      expect(shown.status, 'Late');
    });

    test('a check-out still waiting for the server shows the phone time', () {
      final shown = AttendanceRecord.shownTimes({'checkInAt': my(8, 10), 'checkOutTime': '05:30 PM', 'checkOutAt': null});
      expect(shown.checkOut, '05:30 PM');
    });
  });

  group('record IDs', () {
    test("one per Malaysian day, from the day's midnight", () {
      // Midnight 9 Dec in Malaysia is 16:00 UTC on 8 Dec.
      expect(AttendanceRecord.idFor(DateTime.utc(2026, 12, 8, 16)), '2026-12-09');
      expect(AttendanceRecord.idFor(DateTime.utc(2026, 12, 8, 16).toLocal()), '2026-12-09');
      expect(AttendanceRecord.idFor(DateTime.utc(2026, 1, 4, 16), demo: true), 'demo-2026-01-05');
    });
  });

  group('a month of attendance', () {
    // December 2026: the 1st is a Tuesday, Sundays are closed.
    final month = DateTime(2026, 12);
    final today = DateTime(2026, 12, 10, 14);
    final m = AttendanceMonth.build(
      month: month,
      records: [
        DayRecord(day: DateTime(2026, 12, 1), status: 'Present', checkIn: '08:20 AM', checkOut: '05:35 PM'),
        DayRecord(day: DateTime(2026, 12, 2), status: 'Late', checkIn: '09:05 AM', checkOut: '05:35 PM'),
        DayRecord(day: DateTime(2026, 12, 9), status: 'Present', checkIn: '08:00 AM', manual: true),
        DayRecord(day: DateTime(2026, 12, 10), status: 'Present', checkIn: '08:10 AM', faceSkipped: true),
      ],
      leave: [LeaveSpan(start: DateTime(2026, 12, 3), end: DateTime(2026, 12, 4), type: 'Annual')],
      today: today,
    );
    DayKind kind(int day) => m.dayOf(DateTime(2026, 12, day))!.kind;

    test('marks each day', () {
      expect(m.days, hasLength(31));
      expect(kind(1), DayKind.onTime);
      expect(kind(2), DayKind.late);
      expect(kind(3), DayKind.leave);
      expect(m.dayOf(DateTime(2026, 12, 3))!.label, 'Annual leave');
      expect(kind(5), DayKind.absent); // Saturday, a working day
      expect(kind(6), DayKind.closed); // Sunday
      expect(kind(10), DayKind.onTime); // today, checked in
      expect(kind(11), DayKind.none); // still to come
    });

    test('today without a check-in is not absent yet', () {
      final early = AttendanceMonth.build(month: month, records: const [], leave: const [], today: today);
      expect(early.dayOf(DateTime(2026, 12, 10))!.kind, DayKind.none);
      expect(early.dayOf(DateTime(2026, 12, 9))!.kind, DayKind.absent);
    });

    test('days before joining count for nothing', () {
      final joined = AttendanceMonth.build(
        month: month,
        records: const [],
        leave: const [],
        today: today,
        joined: DateTime(2026, 12, 8, 9, 30),
      );
      expect(joined.dayOf(DateTime(2026, 12, 7))!.kind, DayKind.none);
      expect(joined.dayOf(DateTime(2026, 12, 8))!.kind, DayKind.absent);
      expect(joined.summary.absent, 2); // the 8th and 9th
    });

    test('adds up the month', () {
      final s = m.summary;
      expect(s.onTime, 3);
      expect(s.late, 1);
      expect(s.leave, 2);
      expect(s.absent, 3); // 5th, 7th and 8th
      expect(s.worked, const Duration(hours: 17, minutes: 45));
      expect(s.faceNotChecked, 1);
      expect(s.byAdmin, 1);
      expect(MonthReport.attendanceRate(s), '57%'); // 4 of 7, leave aside
    });

    test('booked leave shows ahead but counts once it comes', () {
      final booked = AttendanceMonth.build(
        month: month,
        records: const [],
        leave: [LeaveSpan(start: DateTime(2026, 12, 9), end: DateTime(2026, 12, 12), type: 'Annual')],
        today: today,
      );
      expect(booked.dayOf(DateTime(2026, 12, 12))!.kind, DayKind.leave);
      expect(booked.summary.leave, 2); // the 9th and today
      expect(MonthReport.listedDays(booked).where((d) => d.kind == DayKind.leave), hasLength(2));
    });

    test('a past month counts every working day', () {
      final nov = AttendanceMonth.build(month: DateTime(2026, 11), records: const [], leave: const [], today: today);
      expect(nov.summary.absent, 25); // 30 days less 5 Sundays
    });
  });

  group('monthly spreadsheet', () {
    final report = MonthReport(
      month: DateTime(2026, 12),
      generated: DateTime(2026, 12, 10, 15),
      rows: [
        (
          staff: const ReportStaff(name: 'Lim, Daniel', staffId: '=1002', department: 'Design'),
          days: AttendanceMonth.build(
            month: DateTime(2026, 12),
            records: [DayRecord(day: DateTime(2026, 12, 1), status: 'Present', checkIn: '08:20 AM', checkOut: '05:35 PM')],
            leave: const [],
            today: DateTime(2026, 12, 3, 9),
          ),
        ),
      ],
    );

    test('lists recorded days and absences, one row each', () {
      final lines = report.toCsv().split('\r\n');
      expect(lines.first, MonthReport.csvHeader.join(','));
      expect(lines, hasLength(3)); // header, the 1st, absent on the 2nd
      expect(lines[1], '2026-12-01,Tuesday,"Lim, Daniel",\'=1002,Design,On time,8:20 AM,5:35 PM,9.25,');
      expect(lines[2], startsWith('2026-12-02,Wednesday,"Lim, Daniel"'));
      expect(lines[2], contains('Absent'));
    });

    test('names the file after the month', () {
      expect(report.fileName('csv'), 'MAMS attendance 2026-12.csv');
    });

    test('makes a PDF', () async {
      final bytes = await report.toPdf();
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  group('office settings', () {
    test('read back what was saved', () {
      final s = OfficeSettings.defaults.copyWith(
        name: 'Kuching branch',
        radius: 200,
        hours: {...OfficeSettings.defaults.hours, 6: null},
        holidays: [Holiday(DateTime(2026, 12, 25), 'Christmas Day')],
      );
      expect(OfficeSettings.fromMap(s.toMap()), s);
    });

    test('missing or broken values fall back to the defaults', () {
      expect(OfficeSettings.fromMap(null), OfficeSettings.defaults);
      final s = OfficeSettings.fromMap({
        'name': '  ',
        'radius': 'far',
        'holidays': [
          {'date': 'not a date', 'name': 'x'},
          {'date': '2026-12-25', 'name': ''},
        ],
      });
      expect(s.name, OfficeSettings.defaults.name);
      expect(s.radius, OfficeSettings.defaults.radius);
      expect(s.holidays, isEmpty);
      expect(s.hours, OfficeSettings.defaults.hours);
    });
  });

  group('public holidays', () {
    setUp(() {
      OfficeSettings.current.value = OfficeSettings.defaults.copyWith(
        holidays: [Holiday(DateTime(2026, 12, 25), 'Christmas Day')],
      );
    });
    tearDown(() => OfficeSettings.current.value = OfficeSettings.defaults);

    test('close the office for the day', () {
      expect(WorkingHours.isWorkingDay(DateTime(2026, 12, 25)), isFalse);
      expect(WorkingHours.isWorkingDay(DateTime(2026, 12, 24)), isTrue);
      expect(WorkingHours.describeDay(DateTime(2026, 12, 25)), 'Closed for Christmas Day');
      expect(WorkingHours.workingDaysSoFar(DateTime(2026, 12, 31)), 26); // 27 working days less Christmas
    });

    test("aren't absences, and coming in isn't late", () {
      final m = AttendanceMonth.build(month: DateTime(2026, 12), records: const [], leave: const [], today: DateTime(2026, 12, 31));
      final christmas = m.dayOf(DateTime(2026, 12, 25))!;
      expect(christmas.kind, DayKind.holiday);
      expect(christmas.label, 'Christmas Day');
      expect(m.summary.absent, 25); // the 31st is today, not over yet
      expect(m.summary.workingDays, 25);
      expect(WorkingHours.determineStatus(checkInTime: DateTime(2026, 12, 25, 10), weekday: 5), 'Present');
    });

    test('changed hours decide lateness', () {
      OfficeSettings.current.value = OfficeSettings.defaults.copyWith(
        hours: {...OfficeSettings.defaults.hours, 3: const DayHours(540, 1080)}, // Wednesday 9 to 6
      );
      expect(WorkingHours.determineStatus(checkInTime: DateTime(2026, 12, 9, 8, 50), weekday: 3), 'Present');
      expect(WorkingHours.determineStatus(checkInTime: DateTime(2026, 12, 9, 9, 1), weekday: 3), 'Late');
      expect(WorkingHours.getFormattedHours(3), '9:00 AM – 6:00 PM');
    });
  });

  group('appearance', () {
    tearDown(() {
      Appearance.mode.value = ThemeMode.system;
      MamsColors.dark = false;
    });

    test('follows the phone until a mode is picked', () {
      expect(Appearance.isDark(Brightness.dark), isTrue);
      expect(Appearance.isDark(Brightness.light), isFalse);
      Appearance.mode.value = ThemeMode.light;
      expect(Appearance.isDark(Brightness.dark), isFalse);
      Appearance.mode.value = ThemeMode.dark;
      expect(Appearance.isDark(Brightness.light), isTrue);
    });

    test('the palette swaps but brand colours stay', () {
      final lightCard = MamsColors.card;
      MamsColors.dark = true;
      expect(MamsColors.card, isNot(lightCard));
      expect(MamsColors.card.computeLuminance(), lessThan(0.05));
      expect(MamsColors.foreground.computeLuminance(), greaterThan(0.8));
      expect(MamsColors.gold, const Color(0xFFD29922));
    });
  });
}
