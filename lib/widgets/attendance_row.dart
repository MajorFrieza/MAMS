import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/attendance_record.dart';
import '../utils/formatters.dart';
import 'ui/ui.dart';

/// One attendance record: date, in/out times, hours worked and a status pill.
class AttendanceRow extends StatelessWidget {
  const AttendanceRow(this.record, {super.key});

  final AttendanceRecord record;

  @override
  Widget build(BuildContext context) {
    final inTime = record.checkInTime ?? '--:--';
    final outTime = record.checkOutTime ?? '--:--';
    final worked = workedDuration(record.checkInTime, record.checkOutTime);
    final muted = MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MamsSpace.md),
      child: Row(
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: MamsColors.muted,
              borderRadius: BorderRadius.circular(MamsRadius.chip),
            ),
            child: Column(
              children: [
                Text(
                  weekdayName(record.date.toLocal().weekday).substring(0, 3).toUpperCase(),
                  style: MamsText.body(size: 10, weight: FontWeight.w600, color: MamsColors.mutedText),
                ),
                Text('${record.date.toLocal().day}', style: MamsText.display(size: 16)),
              ],
            ),
          ),
          const SizedBox(width: MamsSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatDate(record.date.toLocal()), style: MamsText.body(weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(LucideIcons.clock, size: 12, color: MamsColors.mutedText),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '$inTime – $outTime${worked == null ? '' : '  ·  $worked'}',
                        style: muted,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: MamsSpace.sm),
          StatusPill.fromText(record.status),
        ],
      ),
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
          if (i > 0) const Divider(height: 1, color: MamsColors.border),
          children[i],
        ],
      ],
    );
  }
}
