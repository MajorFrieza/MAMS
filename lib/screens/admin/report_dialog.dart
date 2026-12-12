import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/admin_data.dart';
import '../../services/attendance_month.dart';
import '../../services/language.dart';
import '../../services/month_report.dart';
import '../../utils/formatters.dart';
import '../../widgets/ui/ui.dart';

/// Opens the "Monthly report" dialog: pick a month, then save it as a PDF or
/// a spreadsheet.
Future<void> showReportDialog(BuildContext context, AdminData data) => showDialog<void>(
  context: context,
  builder: (_) => _ReportDialog(data: data),
);

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.data});

  final AdminData data;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  late DateTime _month = _thisMonth;

  /// "pdf" or "csv" while that file is being made.
  String? _busy;
  String? _error;

  static DateTime get _thisMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  Future<MonthReport> _build() async {
    final data = widget.data;
    final records = await data.monthRecords(_month);
    final leave = data.approvedLeave;
    final now = DateTime.now();
    return MonthReport(
      month: _month,
      generated: now,
      rows: [
        for (final s in data.staff)
          (
            staff: ReportStaff(name: s.name, staffId: s.staffId, department: s.department),
            days: AttendanceMonth.build(
              month: _month,
              records: records[s.uid] ?? const [],
              leave: leave[s.uid] ?? const [],
              today: now,
              joined: s.joined,
            ),
          ),
      ],
    );
  }

  Future<void> _save(String kind) async {
    setState(() {
      _busy = kind;
      _error = null;
    });
    try {
      final report = await _build();
      final Uint8List bytes = kind == 'pdf' ? await report.toPdf() : report.toCsvBytes();
      final path = await FilePicker.platform.saveFile(
        dialogTitle: tr('Save report'),
        fileName: report.fileName(kind),
        type: FileType.custom,
        allowedExtensions: [kind],
        bytes: bytes,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      // The browser downloads straight away and returns no path; on a phone
      // a null path means the save was cancelled.
      final cancelled = path == null && !kIsWeb;
      Navigator.of(context).pop();
      if (!cancelled) {
        messenger.showSnackBar(SnackBar(content: Text(tr('Saved {file}', {'file': report.fileName(kind)}))));
      }
    } catch (e) {
      debugPrint('Report: $e');
      if (!mounted) return;
      setState(() {
        _busy = null;
        _error = tr('The report could not be made. Check your internet connection, then try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy != null;
    final muted = MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText);
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: MamsSpace.lg, vertical: MamsSpace.xxl),
      title: Text(tr('Monthly report'), style: MamsText.display(size: 20)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                'Everyone\'s attendance for the month: days on time, late, on leave and absent, '
                'hours worked and every check-in.',
              ),
              style: muted,
            ),
            const SizedBox(height: MamsSpace.lg),
            Row(
              children: [
                MamsIconButton(
                  icon: LucideIcons.chevronLeft,
                  tooltip: tr('Previous month'),
                  onPressed: busy
                      ? null
                      : () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                ),
                Expanded(
                  child: Text(
                    formatMonthYear(_month),
                    textAlign: TextAlign.center,
                    style: MamsText.display(size: 18, weight: FontWeight.w600),
                  ),
                ),
                Opacity(
                  opacity: _month == _thisMonth ? 0.35 : 1,
                  child: MamsIconButton(
                    icon: LucideIcons.chevronRight,
                    tooltip: tr('Next month'),
                    onPressed: busy || _month == _thisMonth
                        ? null
                        : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: MamsSpace.xl),
            GoldButton(
              label: tr('Download PDF'),
              icon: LucideIcons.fileText,
              loading: _busy == 'pdf',
              onPressed: busy ? null : () => _save('pdf'),
            ),
            const SizedBox(height: MamsSpace.sm),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _save('csv'),
              icon: _busy == 'csv'
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.sheet, size: 18),
              label: Text(tr('Download spreadsheet (CSV)')),
            ),
            const SizedBox(height: MamsSpace.sm),
            Text(
              tr('The spreadsheet opens in Excel or Google Sheets.'),
              style: muted,
              textAlign: TextAlign.center,
            ),
            if (_error != null) ...[
              const SizedBox(height: MamsSpace.md),
              Text(
                _error!,
                style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.of(context).pop(), child: Text(tr('Close'))),
      ],
    );
  }
}
