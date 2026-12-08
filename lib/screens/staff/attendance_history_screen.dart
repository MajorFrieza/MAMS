import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../widgets/attendance_row.dart';
import '../../widgets/ui/ui.dart';

/// Every attendance record, opened from "View all" on Recent attendance.
class AttendanceHistoryScreen extends StatefulWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  State<AttendanceHistoryScreen> createState() => _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  late Future<List<AttendanceRecord>> _records = AttendanceDatabase().getAllAttendance();

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance history')),
      body: RefreshIndicator(
        color: MamsColors.gold,
        onRefresh: () async {
          final next = AttendanceDatabase().getAllAttendance();
          setState(() => _records = next);
          await next;
        },
        child: FutureBuilder<List<AttendanceRecord>>(
          future: _records,
          builder: (context, snap) {
            final records = snap.data;
            return ListView(
              padding: EdgeInsets.all(pad),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: MamsSpace.contentMaxWidth),
                    child: MamsPanel(
                      title: records == null
                          ? 'All records'
                          : '${records.length} record${records.length == 1 ? '' : 's'}',
                      child: records == null
                          ? const Padding(
                              padding: EdgeInsets.all(MamsSpace.lg),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : records.isEmpty
                              ? const EmptyState(
                                  icon: LucideIcons.history,
                                  title: 'No attendance yet',
                                  message: 'Your check-ins will appear here.',
                                )
                              : DividedColumn(children: [for (final r in records) AttendanceRow(r)]),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
