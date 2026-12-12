import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../config/app_config.dart';
import '../utils/formatters.dart';
import 'attendance_month.dart';
import 'language.dart';

/// A staff member in the report.
class ReportStaff {
  const ReportStaff({required this.name, required this.staffId, required this.department});

  final String name;
  final String staffId;
  final String department;
}

/// Everyone's attendance for one month, ready to save as a spreadsheet (CSV)
/// or a PDF.
class MonthReport {
  MonthReport({required this.month, required this.generated, required this.rows});

  /// The first of the month.
  final DateTime month;
  final DateTime generated;
  final List<({ReportStaff staff, AttendanceMonth days})> rows;

  /// "MAMS attendance 2026-12.pdf".
  String fileName(String extension) =>
      '${AppConfig.appName} attendance ${month.year}-${month.month.toString().padLeft(2, '0')}.$extension';

  /// The share of working days attended, leave aside: "95%", or "-" with
  /// nothing to count.
  static String attendanceRate(MonthSummary s) {
    final counted = s.present + s.absent;
    return counted == 0 ? '-' : '${(s.present * 100 / counted).round()}%';
  }

  /// The days worth listing: anything recorded, plus leave and absences.
  static Iterable<DayMark> listedDays(AttendanceMonth m) =>
      m.daysSoFar.where((d) => d.record != null || d.kind == DayKind.leave || d.kind == DayKind.absent);

  static String _note(DayMark d) {
    final r = d.record;
    if (r == null) return '';
    return [
      if (r.manual) tr('Entered by admin'),
      if (r.faceSkipped && !r.manual) tr('Face not checked'),
    ].join('; ');
  }

  static String _clock(String? text) => text == null ? '' : trimClock(text);

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // --- Spreadsheet --------------------------------------------------------

  static List<String> get csvHeader => [
    tr('Date'),
    tr('Day'),
    tr('Staff'),
    tr('Staff ID'),
    tr('Department'),
    tr('Status'),
    tr('Check in'),
    tr('Check out'),
    tr('Hours'),
    tr('Note'),
  ];

  /// One row per staff member per day, sorted by date then name. Opens in
  /// Excel or Google Sheets.
  String toCsv() {
    final lines = <List<String>>[csvHeader];
    final entries =
        [
          for (final row in rows)
            for (final d in listedDays(row.days)) (staff: row.staff, day: d),
        ]..sort((a, b) {
          final byDay = a.day.day.compareTo(b.day.day);
          return byDay != 0 ? byDay : a.staff.name.toLowerCase().compareTo(b.staff.name.toLowerCase());
        });
    for (final e in entries) {
      final d = e.day;
      final worked = d.worked;
      lines.add([
        _date(d.day),
        weekdayName(d.day.weekday),
        e.staff.name,
        e.staff.staffId,
        e.staff.department,
        d.label,
        _clock(d.record?.checkIn),
        _clock(d.record?.checkOut),
        worked == null ? '' : (worked.inMinutes / 60).toStringAsFixed(2),
        _note(d),
      ]);
    }
    return lines.map((cells) => cells.map(_csvCell).join(',')).join('\r\n');
  }

  /// UTF-8 with a byte-order mark, so Excel shows names with accents right.
  Uint8List toCsvBytes() => Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(toCsv())]);

  static String _csvCell(String value) {
    // A leading =, +, - or @ would run as a formula in a spreadsheet.
    final safe = RegExp(r'^[=+\-@]').hasMatch(value) ? "'$value" : value;
    return RegExp(r'[",\r\n]').hasMatch(safe) ? '"${safe.replaceAll('"', '""')}"' : safe;
  }

  // --- PDF ----------------------------------------------------------------

  static const _ink = PdfColor.fromInt(0xFF15110D);
  static const _muted = PdfColor.fromInt(0xFF69625A);
  static const _gold = PdfColor.fromInt(0xFFD29922);
  static const _goldTint = PdfColor.fromInt(0xFFF8EACA);
  static const _border = PdfColor.fromInt(0xFFE5E1D9);

  /// A summary per staff member, then every listed day.
  Future<Uint8List> toPdf() async {
    final doc = pw.Document(
      title: tr('Attendance {month}', {'month': formatMonthYear(month)}),
      author: AppConfig.appName,
    );
    final sorted = [...rows]
      ..sort((a, b) => a.staff.name.toLowerCase().compareTo(b.staff.name.toLowerCase()));
    final totals = [for (final r in sorted) r.days.summary];
    int sum(int Function(MonthSummary) f) => totals.fold(0, (n, s) => n + f(s));
    final isThisMonth = generated.year == month.year && generated.month == month.month;

    pw.Widget figure(String label, String value) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        margin: const pw.EdgeInsets.only(right: 6),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _border),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _ink),
            ),
            pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
          ],
        ),
      ),
    );

    pw.Widget table(List<String> header, List<List<String>> data, Map<int, pw.Alignment> align) =>
        pw.TableHelper.fromTextArray(
          headers: header,
          data: data,
          border: null,
          headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _ink),
          headerDecoration: const pw.BoxDecoration(color: _goldTint),
          cellStyle: const pw.TextStyle(fontSize: 8, color: _ink),
          cellHeight: 18,
          cellAlignment: pw.Alignment.centerLeft,
          headerAlignment: pw.Alignment.centerLeft,
          cellAlignments: align,
          headerAlignments: align,
          rowDecoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.5)),
          ),
        );

    pw.Widget heading(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink),
      ),
    );

    final right = {for (var i = 3; i < 10; i++) i: pw.Alignment.centerRight};
    final summaryRows = [
      for (var i = 0; i < sorted.length; i++)
        [
          sorted[i].staff.name,
          sorted[i].staff.staffId,
          sorted[i].staff.department,
          '${totals[i].onTime}',
          '${totals[i].late}',
          '${totals[i].leave}',
          '${totals[i].absent}',
          attendanceRate(totals[i]),
          formatHours(totals[i].worked),
          '${totals[i].faceNotChecked}',
        ],
    ];

    final daily = [
      for (final r in sorted)
        for (final d in listedDays(r.days)) (staff: r.staff, day: d),
    ]..sort((a, b) => a.day.day.compareTo(b.day.day));
    final dailyRows = [
      for (final e in daily)
        [
          '${shortWeekday(e.day.day.weekday)} ${e.day.day.day}',
          e.staff.name,
          e.day.label,
          _clock(e.day.record?.checkIn),
          _clock(e.day.record?.checkOut),
          e.day.worked == null ? '' : formatHours(e.day.worked!),
          _note(e.day),
        ],
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          margin: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _gold, width: 1.5)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '${AppConfig.appName}  ${tr('Attendance report')}',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink),
              ),
              pw.Text(formatMonthYear(month), style: const pw.TextStyle(fontSize: 10, color: _muted)),
            ],
          ),
        ),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(AppConfig.appFullName, style: const pw.TextStyle(fontSize: 7, color: _muted)),
            pw.Text(
              tr('Page {n} of {total}', {'n': context.pageNumber, 'total': context.pagesCount}),
              style: const pw.TextStyle(fontSize: 7, color: _muted),
            ),
          ],
        ),
        build: (context) => [
          pw.Text(
            tr('Attendance for {month}', {'month': formatMonthYear(month)}),
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            [
              tr('{n} staff. Generated {date}, {time}.', {
                'n': sorted.length,
                'date': formatDate(generated),
                'time': trimClock(formatClockTime(generated.hour, generated.minute)),
              }),
              if (isThisMonth) tr('Absences are counted up to yesterday.'),
            ].join(' '),
            style: const pw.TextStyle(fontSize: 9, color: _muted),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              figure(tr('Days on time'), '${sum((s) => s.onTime)}'),
              figure(tr('Days late'), '${sum((s) => s.late)}'),
              figure(tr('Days on leave'), '${sum((s) => s.leave)}'),
              figure(tr('Days absent'), '${sum((s) => s.absent)}'),
              figure(tr('Face not checked'), '${sum((s) => s.faceNotChecked)}'),
            ],
          ),
          heading(tr('By staff member')),
          if (summaryRows.isEmpty)
            pw.Text(tr('No staff.'), style: const pw.TextStyle(fontSize: 9, color: _muted))
          else
            table(
              [
                tr('Staff'),
                'ID',
                tr('Department'),
                tr('On time'),
                tr('Late'),
                tr('Leave'),
                tr('Absent'),
                tr('Attended'),
                tr('Hours'),
                tr('No face'),
              ],
              summaryRows,
              right,
            ),
          pw.SizedBox(height: 4),
          pw.Text(
            tr(
              'Attended: days present out of working days, leave not counted. '
              'No face: check-ins made without a face scan.',
            ),
            style: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
          heading(tr('Day by day')),
          if (dailyRows.isEmpty)
            pw.Text(tr('Nothing recorded this month.'), style: const pw.TextStyle(fontSize: 9, color: _muted))
          else
            table(
              [tr('Day'), tr('Staff'), tr('Status'), tr('In'), tr('Out'), tr('Hours'), tr('Note')],
              dailyRows,
              {3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight, 5: pw.Alignment.centerRight},
            ),
        ],
      ),
    );
    return doc.save();
  }
}
