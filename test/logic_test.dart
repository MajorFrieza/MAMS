import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mams/models/attendance_record.dart';
import 'package:mams/services/attendance_database.dart';
import 'package:mams/services/demo_data.dart';
import 'package:mams/services/working_hours.dart';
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
}
