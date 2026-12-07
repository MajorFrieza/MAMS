import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// An approved or rejected leave request the staff member hasn't read yet.
class LeaveNotification {
  const LeaveNotification({
    required this.id,
    required this.status,
    required this.leaveType,
    this.startDate,
    this.endDate,
    this.updatedAt,
  });

  final String id;

  /// "Approved" or "Rejected".
  final String status;
  final String leaveType;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? updatedAt;

  bool get isApproved => status.toLowerCase() == 'approved';
}

/// Leave decisions are stored on the staff member's own leave requests
/// (users/{uid}/leaveRequests). A request counts as a notification once an
/// admin approves or rejects it, until the staff member marks it read.
///
/// This query needs a composite index on leaveRequests (status, updatedAt).
/// If it's missing, the stream errors and the Firestore error message links
/// to the console page that creates it.
class LeaveNotifications {
  LeaveNotifications._();

  static Query<Map<String, dynamic>>? _query() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('leaveRequests')
        .where('status', whereIn: ['Approved', 'Rejected'])
        .orderBy('updatedAt', descending: true);
  }

  static DateTime? _parse(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
    return null;
  }

  /// Live list of unread decisions, newest first.
  static Stream<List<LeaveNotification>> unread() {
    final q = _query();
    if (q == null) return Stream.value(const []);
    return q.limit(200).snapshots().map((snap) => [
          for (final doc in snap.docs)
            if (doc.data()['isRead'] != true)
              LeaveNotification(
                id: doc.id,
                status: (doc.data()['status'] ?? '').toString(),
                leaveType: (doc.data()['leaveType'] ?? 'Leave').toString(),
                startDate: _parse(doc.data()['startDate']),
                endDate: _parse(doc.data()['endDate']),
                updatedAt: _parse(doc.data()['updatedAt']),
              ),
        ]);
  }

  /// Marks every approved/rejected request as read, in batches of 500.
  static Future<void> markAllRead() async {
    final base = _query();
    if (base == null) return;
    const chunk = 500;
    DocumentSnapshot? last;
    while (true) {
      var q = base.limit(chunk);
      if (last != null) q = q.startAfterDocument(last);
      final snap = await q.get();
      if (snap.docs.isEmpty) break;
      final batch = FirebaseFirestore.instance.batch();
      var updates = 0;
      for (final d in snap.docs) {
        if (d.data()['isRead'] == true) continue;
        batch.update(d.reference, {'isRead': true});
        updates++;
      }
      if (updates > 0) await batch.commit();
      if (snap.docs.length < chunk) break;
      last = snap.docs.last;
    }
  }
}
