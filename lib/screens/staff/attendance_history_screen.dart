import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/language.dart';
import '../../services/month_data.dart';
import '../../widgets/month_calendar.dart';
import '../../widgets/ui/ui.dart';

/// The staff member's attendance as a month calendar, opened from "View all"
/// on Recent attendance.
class AttendanceHistoryScreen extends StatelessWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final pad = MamsSpace.pagePadding(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Attendance history'))),
      body: ListView(
        padding: EdgeInsets.all(pad),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: MamsSpace.contentMaxWidth),
              child: MonthAttendanceView(load: (month) => loadStaffMonth(uid, month)),
            ),
          ),
        ],
      ),
    );
  }
}
