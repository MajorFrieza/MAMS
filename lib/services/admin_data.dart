import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/attendance_record.dart';
import '../utils/formatters.dart';
import 'attendance_month.dart';
import 'language.dart';
import 'month_data.dart';
import 'session.dart';

/// A staff member's profile (users/{uid} with role "staff").
class StaffMember {
  const StaffMember({
    required this.uid,
    required this.name,
    required this.staffId,
    required this.email,
    required this.department,
    required this.annual,
    required this.compassionate,
    this.demo = false,
    this.joined,
  });

  factory StaffMember.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final balances = (d['leaveBalances'] as Map?) ?? const {};
    int bal(String k) => (balances[k] as num?)?.toInt() ?? 0;
    return StaffMember(
      uid: doc.id,
      name: (d['name'] ?? d['displayName'] ?? d['email'] ?? 'Unnamed').toString(),
      staffId: (d['staffId'] ?? '').toString(),
      email: (d['email'] ?? '').toString(),
      department: (d['department'] ?? '').toString(),
      annual: bal('Annual'),
      compassionate: bal('Compassionate'),
      demo: d['demo'] == true,
      joined: joinedFrom(d),
    );
  }

  final String uid;
  final String name;
  final String staffId;
  final String email;
  final String department;
  final int annual;
  final int compassionate;

  /// Part of the public demo (see Session.isDemo).
  final bool demo;

  /// When the account was created, if the profile says.
  final DateTime? joined;

  int balanceFor(String key) => key == 'Compassionate' ? compassionate : annual;
}

/// One day's attendance record for one staff member.
class AttendanceEntry {
  const AttendanceEntry({
    required this.uid,
    required this.day,
    required this.status,
    this.checkIn,
    this.checkOut,
    this.manual = false,
    this.faceSkipped = false,
  });

  final String uid;

  /// Local calendar day (midnight).
  final DateTime day;
  final String status;
  final String? checkIn;
  final String? checkOut;

  /// Entered by an admin rather than by the staff member's face check-in.
  final bool manual;

  /// Checked in or out without a face scan (the phone couldn't run it).
  final bool faceSkipped;

  bool get isLate => status.toLowerCase() == 'late';
}

/// A leave request from any staff member.
class LeaveItem {
  const LeaveItem({
    required this.ref,
    required this.uid,
    required this.staffName,
    required this.type,
    required this.status,
    required this.reason,
    this.start,
    this.end,
    this.applied,
    this.attachmentId,
    this.attachmentUrl,
    this.attachmentName,
  });

  factory LeaveItem.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    DateTime? parse(dynamic v) => v is Timestamp
        ? v.toDate()
        : (v is String && v.isNotEmpty ? DateTime.tryParse(v) : null);
    return LeaveItem(
      ref: doc.reference,
      uid: doc.reference.parent.parent?.id ?? '',
      staffName: (d['staffName'] ?? 'Unknown').toString(),
      type: (d['leaveType'] ?? 'Leave').toString(),
      status: (d['status'] ?? 'Pending').toString(),
      reason: (d['reason'] ?? '').toString(),
      start: parse(d['startDate']),
      end: parse(d['endDate']),
      applied: parse(d['appliedDate']),
      attachmentId: d['attachmentId'] as String?,
      attachmentUrl: d['attachmentUrl'] as String?,
      attachmentName: d['attachmentName'] as String?,
    );
  }

  final DocumentReference<Map<String, dynamic>> ref;
  final String uid;
  final String staffName;
  final String type;
  final String status;
  final String reason;
  final DateTime? start;
  final DateTime? end;
  final DateTime? applied;
  final String? attachmentId;
  final String? attachmentUrl;
  final String? attachmentName;

  bool get isPending => status == 'Pending';
  bool get hasAttachment => attachmentId != null || attachmentUrl != null;

  /// "Annual" or "Compassionate": the balance this request uses.
  String get balanceKey =>
      type.toLowerCase().contains('compassionate') ? 'Compassionate' : 'Annual';

  /// "Annual" from "Annual Leave".
  String get shortType => type.replaceAll(RegExp(r'\s*leave$', caseSensitive: false), '');

  int get days {
    final s = start, e = end;
    if (s == null || e == null) return 0;
    final n = _Dates.dateOnly(e).difference(_Dates.dateOnly(s)).inDays + 1;
    return n < 0 ? 0 : n;
  }

  bool covers(DateTime day) {
    final s = start, e = end;
    if (s == null || e == null) return false;
    final d = _Dates.dateOnly(day);
    return !d.isBefore(_Dates.dateOnly(s)) && !d.isAfter(_Dates.dateOnly(e));
  }

  /// "21 Dec – 23 Dec" or "1 Dec".
  String get dateRange {
    final s = start, e = end;
    if (s == null || e == null) return tr('Dates not set');
    final thisYear = DateTime.now().year;
    String f(DateTime d) =>
        d.year == thisYear ? formatDayShortMonth(d) : '${formatDayShortMonth(d)} ${d.year}';
    return _Dates.isSameDay(s, e) ? f(s) : '${f(s)} – ${f(e)}';
  }
}

/// Date helpers (kept private so they never clash with Flutter's DateUtils).
class _Dates {
  _Dates._();
  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Live data for the admin console: staff, this week's attendance and every
/// leave request. One instance is shared by the Overview, Approvals and Staff
/// tabs, so each listener runs once.
class AdminData extends ChangeNotifier {
  AdminData() {
    final db = FirebaseFirestore.instance;
    _subs.add(_demoOnly(db.collection('users').where('role', isEqualTo: 'staff'))
        .snapshots()
        .listen((snap) {
      staff = snap.docs.where(_mine).map(StaffMember.fromDoc).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      staffLoaded = true;
      staffError = null;
      notifyListeners();
    }, onError: (Object e) {
      staffError = '$e';
      staffLoaded = true;
      notifyListeners();
    }));

    _subs.add(_demoOnly(db.collectionGroup('leaveRequests')).snapshots().listen((snap) {
      leaves = snap.docs.where(_mine).map(LeaveItem.fromDoc).toList()
        ..sort((a, b) => (b.applied ?? DateTime(0)).compareTo(a.applied ?? DateTime(0)));
      leavesLoaded = true;
      leavesError = null;
      notifyListeners();
    }, onError: (Object e) {
      leavesError = '$e';
      leavesLoaded = true;
      notifyListeners();
    }));

    _listenToWeek();
  }

  final List<StreamSubscription> _subs = [];

  /// The demo admin may only query demo records (the rules require it).
  static Query<Map<String, dynamic>> _demoOnly(Query<Map<String, dynamic>> q) =>
      Session.isDemo ? q.where('demo', isEqualTo: true) : q;

  /// A real admin's console leaves out the public demo's records.
  static bool _mine(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      Session.isDemo || doc.data()['demo'] != true;

  /// The signed-in admin's name, saved on records they mark by hand.
  String adminName = 'Admin';
  StreamSubscription? _weekSub;
  Timer? _midnight;

  List<StaffMember> staff = [];
  bool staffLoaded = false;
  String? staffError;

  List<LeaveItem> leaves = [];
  bool leavesLoaded = false;
  String? leavesError;

  /// Attendance from Monday of this week until now.
  List<AttendanceEntry> week = [];
  bool weekLoaded = false;
  String? weekError;

  /// Monday 00:00 of the current week (device time).
  DateTime weekStart = _mondayOf(DateTime.now());

  static AttendanceEntry _entryFrom(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final shown = AttendanceRecord.shownTimes(d);
    return AttendanceEntry(
      uid: doc.reference.parent.parent?.id ?? '',
      day: _Dates.dateOnly((d['date'] as Timestamp).toDate().toLocal()),
      status: shown.status,
      checkIn: shown.checkIn,
      checkOut: shown.checkOut,
      manual: d['manual'] == true,
      faceSkipped: d['faceSkipped'] == true,
    );
  }

  static DateTime _mondayOf(DateTime d) =>
      DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));

  void _listenToWeek() {
    _weekSub?.cancel();
    weekStart = _mondayOf(DateTime.now());
    // Records store the day as local midnight converted to UTC, so this
    // range lines up with what the staff app writes.
    _weekSub = _demoOnly(FirebaseFirestore.instance.collectionGroup('attendance'))
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(weekStart.toUtc()))
        .snapshots()
        .listen((snap) {
      week = [
        for (final doc in snap.docs)
          if (doc.data()['date'] is Timestamp && _mine(doc)) _entryFrom(doc),
      ];
      weekLoaded = true;
      weekError = null;
      notifyListeners();
    }, onError: (Object e) {
      weekError = '$e';
      weekLoaded = true;
      notifyListeners();
    });

    // Roll over to the new day (and new week) at midnight.
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now) + const Duration(seconds: 5), () {
      _listenToWeek();
      notifyListeners();
    });
  }

  StaffMember? staffByUid(String uid) {
    for (final s in staff) {
      if (s.uid == uid) return s;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Today
  // ---------------------------------------------------------------------------

  DateTime get today => _Dates.dateOnly(DateTime.now());

  Map<String, AttendanceEntry> get todayByUid => {
        for (final e in week)
          if (_Dates.isSameDay(e.day, today) && e.checkIn != null) e.uid: e,
      };

  Set<String> get onLeaveToday => {
        for (final l in leaves)
          if (l.status == 'Approved' && l.covers(today)) l.uid,
      };

  List<LeaveItem> get pending => leaves.where((l) => l.isPending).toList();

  // ---------------------------------------------------------------------------
  // Leave decisions
  // ---------------------------------------------------------------------------

  final Set<String> _deciding = {};

  bool isDeciding(LeaveItem l) => _deciding.contains(l.ref.path);

  /// Approves or rejects a request. Approving takes the days from the staff
  /// member's balance in the same transaction, and only if the request is
  /// still pending and the balance covers it. Returns a message to show.
  Future<String> decide(LeaveItem item, String newStatus) async {
    final key = item.ref.path;
    if (!_deciding.add(key)) return tr('Already working on this request.');
    notifyListeners();
    try {
      final db = FirebaseFirestore.instance;
      final userRef = db.collection('users').doc(item.uid);
      return await db.runTransaction<String>((txn) async {
        final leaveSnap = await txn.get(item.ref);
        final userSnap = await txn.get(userRef);
        final data = leaveSnap.data();
        if (data == null) return tr('This request no longer exists.');
        if ((data['status'] ?? 'Pending') != 'Pending') {
          return tr('This request was already {status}.', {'status': tr('${data['status']}').toLowerCase()});
        }
        final now = DateTime.now().toIso8601String();
        final update = <String, dynamic>{'status': newStatus, 'updatedAt': now, 'isRead': false};
        if (newStatus == 'Approved') {
          final days = item.days;
          final balances = Map<String, dynamic>.from(
            (userSnap.data()?['leaveBalances'] as Map?) ?? const {},
          );
          final current = (balances[item.balanceKey] as num?)?.toInt() ?? 0;
          if (days > current) {
            return tr(
              '{name} has only {left} of {type} leave left but asked for {asked}. '
              'Raise their balance in the Staff tab, or reject.',
              {
                'name': item.staffName,
                'left': daysText(current),
                'type': leaveTypeName(item.balanceKey).toLowerCase(),
                'asked': daysText(days),
              },
            );
          }
          balances[item.balanceKey] = current - days;
          update['approvedDate'] = now;
          txn.update(userRef, {'leaveBalances': balances});
        }
        txn.update(item.ref, update);
        return tr(
          newStatus == 'Approved' ? "Approved {name}'s {type} leave." : tr("Rejected {name}'s {type} leave."),
          {'name': item.staffName, 'type': leaveTypeName(item.type).toLowerCase()},
        );
      });
    } catch (e) {
      return tr('Could not update the request: {error}', {'error': e});
    } finally {
      _deciding.remove(key);
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Manual attendance
  // ---------------------------------------------------------------------------

  CollectionReference<Map<String, dynamic>> _attendanceOf(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection('attendance');

  /// Every staff member's records in [month], by uid.
  Future<Map<String, List<DayRecord>>> monthRecords(DateTime month) async {
    final first = DateTime(month.year, month.month);
    final next = DateTime(month.year, month.month + 1);
    final snap = await _demoOnly(FirebaseFirestore.instance.collectionGroup('attendance'))
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(first))
        .where('date', isLessThan: Timestamp.fromDate(next))
        .get();
    final byUid = <String, List<DayRecord>>{};
    for (final doc in snap.docs) {
      if (!_mine(doc) || doc.data()['date'] is! Timestamp) continue;
      final uid = doc.reference.parent.parent?.id ?? '';
      (byUid[uid] ??= []).add(dayRecordFrom(doc.data()));
    }
    return byUid;
  }

  /// Approved leave, by uid.
  Map<String, List<LeaveSpan>> get approvedLeave {
    final byUid = <String, List<LeaveSpan>>{};
    for (final l in leaves) {
      if (l.status != 'Approved' || l.start == null || l.end == null) continue;
      (byUid[l.uid] ??= []).add(LeaveSpan(start: l.start!, end: l.end!, type: l.shortType));
    }
    return byUid;
  }

  /// The record for [uid] on [day], if there is one.
  Future<DocumentSnapshot<Map<String, dynamic>>?> attendanceOn(String uid, DateTime day) async {
    final start = _Dates.dateOnly(day);
    final snap = await _attendanceOf(uid)
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('date', isLessThan: Timestamp.fromDate(start.add(const Duration(days: 1))))
        .limit(1)
        .get();
    return snap.docs.isEmpty ? null : snap.docs.first;
  }

  /// Creates or corrects [staff]'s record for [day] by hand. Times use the
  /// same "08:24 AM" text as face check-ins. Returns null when saved, or a
  /// message to show.
  Future<String?> markAttendance({
    required StaffMember staff,
    required DateTime day,
    required String checkIn,
    String? checkOut,
    required String status,
    String note = '',
    required String adminUid,
    required String adminName,
  }) async {
    try {
      final existing = await attendanceOn(staff.uid, day);
      final fields = <String, dynamic>{
        'checkInTime': checkIn,
        'checkOutTime': checkOut,
        'status': status,
        'manual': true,
        'markedBy': adminUid,
        'markedByName': adminName,
        'manualNote': note.trim(),
        // The admin's times replace the ones the server stamped at the scan.
        'checkInAt': FieldValue.delete(),
        'checkOutAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (existing == null) {
        await _attendanceOf(staff.uid).add({
          ...fields,
          if (staff.demo) 'demo': true,
          'date': Timestamp.fromDate(_Dates.dateOnly(day)),
          'locationAddress': 'Marked by admin',
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await existing.reference.update(fields);
      }
      return null;
    } catch (e) {
      return tr('Could not save attendance: {error}', {'error': e});
    }
  }

  /// Deletes [staff]'s record for [day]. Returns null when done.
  Future<String?> clearAttendance(StaffMember staff, DateTime day) async {
    try {
      final existing = await attendanceOn(staff.uid, day);
      await existing?.reference.delete();
      return null;
    } catch (e) {
      return tr('Could not remove attendance: {error}', {'error': e});
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _weekSub?.cancel();
    _midnight?.cancel();
    super.dispose();
  }
}
