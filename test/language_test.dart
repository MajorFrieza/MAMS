import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mams/services/attendance_month.dart';
import 'package:mams/services/language.dart';
import 'package:mams/services/month_report.dart';
import 'package:mams/services/strings_ms.dart';
import 'package:mams/services/working_hours.dart';
import 'package:mams/utils/formatters.dart';
import 'package:mams/widgets/ui/ui.dart';

/// Words passed to `tr` from a variable, so the scan below can't see them.
const _fromData = {
  'Present', 'Late', 'Leave', 'Absent', 'Pending', 'Approved', 'Rejected', // statuses
  'Annual', 'Compassionate', // leave types
};

final _literal = RegExp(r''''(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*"''');

/// Every text in the first argument of a `tr(...)` call.
Set<String> _textsIn(String source) {
  final found = <String>{};
  for (final call in RegExp(r'\btr\(').allMatches(source)) {
    // The first argument ends at a comma or bracket that isn't nested or quoted.
    var i = call.end, depth = 0;
    while (i < source.length) {
      final quoted = _literal.matchAsPrefix(source, i);
      if (quoted != null) {
        i = quoted.end;
        continue;
      }
      final c = source[i];
      if ('([{'.contains(c)) depth++;
      if (')]}'.contains(c) && depth-- == 0) break;
      if (c == ',' && depth == 0) break;
      i++;
    }
    final arg = source.substring(call.end, i).trim();
    final plain = arg.startsWith("'") || arg.startsWith('"') || arg.contains(RegExp(r'\s\?\s'));
    if (!plain || arg.contains(r'$')) continue;
    // Neighbouring literals are one text.
    final text = StringBuffer();
    var end = -1;
    void flush() {
      if (text.isNotEmpty) found.add(text.toString());
      text.clear();
    }

    for (final m in _literal.allMatches(arg)) {
      if (end >= 0 && arg.substring(end, m.start).trim().isNotEmpty) flush();
      final raw = m[0]!;
      text.write(raw.substring(1, raw.length - 1).replaceAllMapped(RegExp(r'\\(.)'), (e) => e[1]!));
      end = m.end;
    }
    flush();
  }
  return found;
}

Set<String> _values(String text) => {for (final m in RegExp(r'\{\w+\}').allMatches(text)) m[0]!};

void main() {
  tearDown(() => Language.current.value = AppLanguage.english);

  final used = <String>{
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart') && !f.path.endsWith('language.dart'))
        ..._textsIn(f.readAsStringSync()),
  };

  test('every text has a Malay translation', () {
    expect(used.length, greaterThan(300));
    expect({...used, ..._fromData}.difference(malayStrings.keys.toSet()), isEmpty);
  });

  test('no translation is left over', () {
    expect(malayStrings.keys.toSet().difference({...used, ..._fromData}), isEmpty);
  });

  test('translations keep the same {values}', () {
    for (final e in malayStrings.entries) {
      expect(_values(e.value), _values(e.key), reason: e.key);
    }
  });

  test('fills in values, and falls back to English', () {
    expect(tr('Hi, {name}', {'name': 'Aina'}), 'Hi, Aina');
    Language.current.value = AppLanguage.malay;
    expect(tr('Hi, {name}', {'name': 'Aina'}), 'Hai, Aina');
    expect(tr('Not translated'), 'Not translated');
    // A value that looks like a placeholder is left alone.
    expect(tr('Hi, {name}', {'name': '{n}'}), 'Hai, {n}');
  });

  test('dates and leave types in Malay', () {
    Language.current.value = AppLanguage.malay;
    final sunday = DateTime(2026, 12, 13);
    expect(formatLongDate(sunday), 'Ahad, 13 Disember 2026');
    expect(formatShortDate(sunday), 'Ahd, 13 Dis');
    expect(daysText(1), '1 hari');
    expect(leaveName('Annual Leave'), 'Cuti tahunan');
    expect(leaveTypeName('Compassionate Leave'), 'Ihsan');
  });

  test('stored values stay in English', () {
    Language.current.value = AppLanguage.malay;
    expect(WorkingHours.determineStatus(checkInTime: DateTime(2026, 12, 9, 9, 30), weekday: 3), 'Late');
    expect(StatusPill.parse('Late'), MamsStatus.late);
  });

  test('the report follows the language', () {
    Language.current.value = AppLanguage.malay;
    final days = AttendanceMonth.build(
      month: DateTime(2026, 12),
      records: [DayRecord(day: DateTime(2026, 12, 1), checkIn: '09:10 AM', status: 'Late')],
      leave: const [],
      today: DateTime(2026, 12, 2),
    );
    final csv = MonthReport(
      month: DateTime(2026, 12),
      generated: DateTime(2026, 12, 2),
      rows: [(staff: const ReportStaff(name: 'Aina', staffId: '1', department: 'IT'), days: days)],
    ).toCsv();
    expect(csv, startsWith('Tarikh,Hari,Staf'));
    expect(csv, contains('Selasa,Aina,1,IT,Lewat'));
  });
}
