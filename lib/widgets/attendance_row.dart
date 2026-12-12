import 'package:flutter/material.dart';

import '../models/attendance_record.dart';
import '../services/language.dart';
import '../utils/formatters.dart';
import 'ui/ui.dart';

/// One attendance record, as in the design's "Recent attendance" table:
/// date · In · Out · status. Narrow screens show only the date and status.
class AttendanceRow extends StatelessWidget {
  const AttendanceRow(this.record, {super.key});

  final AttendanceRecord record;

  @override
  Widget build(BuildContext context) {
    final muted = MamsText.body(weight: FontWeight.w400, color: MamsColors.mutedText);
    final date = Text(
      formatShortDate(record.date.toLocal()),
      style: MamsText.body(weight: FontWeight.w500),
      overflow: TextOverflow.ellipsis,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 480;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: MamsSpace.md),
          child: Row(
            children: [
              Expanded(flex: 12, child: date),
              if (wide) ...[
                Expanded(
                  flex: 10,
                  child: Text(tr('In · {time}', {'time': trimClock(record.checkInTime)}), style: muted),
                ),
                Expanded(
                  flex: 10,
                  child: Text(tr('Out · {time}', {'time': trimClock(record.checkOutTime)}), style: muted),
                ),
              ],
              const SizedBox(width: MamsSpace.md),
              StatusPill.fromText(record.status),
            ],
          ),
        );
      },
    );
  }
}

/// Centered icon + message for empty lists.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message});

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MamsSpace.xxl),
      child: Column(
        children: [
          IconTile(icon, size: 44),
          const SizedBox(height: MamsSpace.md),
          Text(title, style: MamsText.body(weight: FontWeight.w600), textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText),
            ),
          ],
        ],
      ),
    );
  }
}

/// A divided list of rows inside a panel.
class DividedColumn extends StatelessWidget {
  const DividedColumn({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: MamsColors.border),
          children[i],
        ],
      ],
    );
  }
}
