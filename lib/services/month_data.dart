import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/attendance_record.dart';
import 'attendance_month.dart';

/// Loads one staff member's month: their records, approved leave and join
/// date. Works for staff reading their own month and for admins.
Future<AttendanceMonth> loadStaffMonth(String uid, DateTime month) async {
  final user = FirebaseFirestore.instance.collection('users').doc(uid);
  final first = DateTime(month.year, month.month);
  final next = DateTime(month.year, month.month + 1);
  final results = await Future.wait([
    user
        .collection('attendance')
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(first))
        .where('date', isLessThan: Timestamp.fromDate(next))
        .get(),
    user.collection('leaveRequests').where('status', isEqualTo: 'Approved').get(),
  ]);
  final profile = await user.get();
  return AttendanceMonth.build(
    month: first,
    records: [for (final doc in results[0].docs) dayRecordFrom(doc.data())],
    leave: [for (final doc in results[1].docs) ?leaveSpanFrom(doc.data())],
    today: DateTime.now(),
    joined: joinedFrom(profile.data()),
  );
}

/// A stored attendance record as a [DayRecord], with the times the app shows
/// (the server's, when there is one).
DayRecord dayRecordFrom(Map<String, dynamic> data) {
  final shown = AttendanceRecord.shownTimes(data);
  final date = data['date'];
  return DayRecord(
    day: dateOnly(date is Timestamp ? date.toDate().toLocal() : DateTime.now()),
    status: shown.status,
    checkIn: shown.checkIn,
    checkOut: shown.checkOut,
    manual: data['manual'] == true,
    faceSkipped: data['faceSkipped'] == true,
  );
}

/// A stored leave request as a [LeaveSpan], or null if its dates are missing.
LeaveSpan? leaveSpanFrom(Map<String, dynamic> data) {
  final start = _date(data['startDate']), end = _date(data['endDate']);
  if (start == null || end == null) return null;
  final type = (data['leaveType'] ?? 'Annual').toString();
  return LeaveSpan(
    start: start,
    end: end,
    type: type.replaceAll(RegExp(r'\s*leave$', caseSensitive: false), ''),
  );
}

/// When a staff member joined, from their profile, if it says.
DateTime? joinedFrom(Map<String, dynamic>? profile) {
  if (profile == null) return null;
  return _date(profile['joinDate']) ?? _date(profile['joined']) ?? _date(profile['createdAt']);
}

DateTime? _date(Object? v) =>
    v is Timestamp ? v.toDate() : (v is String && v.isNotEmpty ? DateTime.tryParse(v) : null);
