import 'package:flutter_test/flutter_test.dart';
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
}
