import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/admin_data.dart';
import '../../services/language.dart';
import '../../services/month_data.dart';
import '../../widgets/month_calendar.dart';
import '../../widgets/ui/ui.dart';
import 'mark_attendance_dialog.dart';

/// One staff member's attendance month by month, for an admin. Any past day
/// can be corrected from here.
class StaffMonthScreen extends StatelessWidget {
  const StaffMonthScreen({super.key, required this.data, required this.staff});

  final AdminData data;
  final StaffMember staff;

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    final subtitle = [
      if (staff.staffId.isNotEmpty) 'ID ${staff.staffId}',
      if (staff.department.isNotEmpty) staff.department,
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(staff.name),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.mutedText),
              ),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.all(pad),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: MamsSpace.contentMaxWidth),
              child: MonthAttendanceView(
                load: (month) => loadStaffMonth(staff.uid, month),
                dayAction: (
                  label: tr('Edit this day'),
                  icon: LucideIcons.pencil,
                  onPressed: (day) async {
                    final message = await showMarkAttendanceDialog(
                      context,
                      data: data,
                      staff: staff,
                      day: day,
                    );
                    if (message != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
                    }
                    return message != null;
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
