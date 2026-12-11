import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'office_settings.dart';
import '../utils/formatters.dart';
import 'session.dart';
import 'working_hours.dart';

/// Keeps the public demo looking lived-in, with no server.
///
/// The project is on Firebase's free plan (no Cloud Functions), so the app
/// does it: when a demo account signs in, it fills in attendance for working
/// days that have none yet, keeps a couple of leave requests waiting for the
/// demo admin, and tops up leave balances that visitors have used up. Records
/// are generated from the staff member and the date, so every visitor sees
/// the same history. The first visitor of the day writes; later ones only
/// read. The rules only let demo accounts write to demo profiles.
class DemoData {
  DemoData._();

  static final _db = FirebaseFirestore.instance;

  /// Runs once per sign-in for demo accounts; does nothing for real ones.
  /// The sign-in screen and the page guard can both ask at once; they share
  /// the run in progress.
  static Future<void> prepare() => _running ??= _prepare().whenComplete(() => _running = null);

  static Future<void>? _running;

  static Future<void> _prepare() async {
    if (!Session.isDemo) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      if (Session.role == 'admin') {
        await _prepareForAdmin();
      } else {
        await _fillAttendance(uid);
      }
    } catch (e) {
      // The demo still works with whatever data is there.
      debugPrint('Demo data: $e');
    }
  }

  static Future<void> _prepareForAdmin() async {
    final staff = await _db
        .collection('users')
        .where('role', isEqualTo: 'staff')
        .where('demo', isEqualTo: true)
        .get();

    var pending = 0;
    final withoutPending = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    for (final s in staff.docs) {
      await _fillAttendance(s.id);
      await _topUpBalances(s);
      final requests = await s.reference
          .collection('leaveRequests')
          .where('status', isEqualTo: 'Pending')
          .get();
      pending += requests.size;
      if (requests.size == 0) withoutPending.add(s);
    }

    // Keep at least two requests waiting so visitors can try approving.
    for (var i = 0; pending + i < 2 && i < withoutPending.length; i++) {
      await _addSampleRequest(withoutPending[i], i);
    }
  }

  /// Creates the missing records for [uid] from the start of the month (or
  /// of the week, if that is earlier) until now.
  static Future<void> _fillAttendance(String uid) async {
    // Malaysian days, whatever the visitor's time zone: visitors abroad share
    // the same records, and the office keeps Malaysian time.
    final now = malaysiaNow();
    final today = _myDay(now);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final monthStart = DateTime.utc(now.year, now.month, 1);
    final from = monday.isBefore(monthStart) ? monday : monthStart;

    final userRef = _db.collection('users').doc(uid);
    final existing = await userRef
        .collection('attendance')
        .where('date', isGreaterThanOrEqualTo: _midnight(from))
        .get();
    final have = <DateTime, QueryDocumentSnapshot<Map<String, dynamic>>>{
      for (final d in existing.docs)
        if (d.data()['date'] is Timestamp) _myDay(_toMalaysia((d.data()['date'] as Timestamp).toDate())): d,
    };

    final leave = await userRef.collection('leaveRequests').where('status', isEqualTo: 'Approved').get();
    bool onLeave(DateTime day) => leave.docs.any((d) {
      final s = DateTime.tryParse('${d.data()['startDate']}');
      final e = DateTime.tryParse('${d.data()['endDate']}');
      return s != null && e != null && !day.isBefore(_myDay(s)) && !day.isAfter(_myDay(e));
    });

    final batch = _db.batch();
    var writes = 0;
    for (var day = from; !day.isAfter(today); day = DateTime.utc(day.year, day.month, day.day + 1)) {
      final plan = planFor(uid, day);
      final checkOut = plan == null
          ? null
          : DateTime.utc(day.year, day.month, day.day, plan.outHour, plan.outMinute);
      final had = have[day];
      if (had != null) {
        // A made-up day filled in during the morning gets its check-out once
        // the time has passed. Days a visitor checked in themselves are left.
        final d = had.data();
        if (plan != null &&
            checkOut != null &&
            !checkOut.isAfter(now) &&
            d['checkOutTime'] == null &&
            d['faceImagePath'] == 'demo') {
          batch.update(had.reference, {
            'checkOutTime': formatClockTime(plan.outHour, plan.outMinute),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          writes++;
        }
        continue;
      }
      if (plan == null || checkOut == null || onLeave(day)) continue;
      final checkIn = DateTime.utc(day.year, day.month, day.day, plan.inHour, plan.inMinute);
      if (checkIn.isAfter(now)) continue; // Not there yet today.
      // One fixed ID per day, so two visitors filling in at once write the
      // same record instead of two.
      final id = 'demo-${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
      batch.set(userRef.collection('attendance').doc(id), {
        'date': _midnight(day),
        'checkInTime': formatClockTime(plan.inHour, plan.inMinute),
        'checkOutTime': checkOut.isAfter(now) ? null : formatClockTime(plan.outHour, plan.outMinute),
        'status': WorkingHours.determineStatus(checkInTime: checkIn, weekday: day.weekday),
        'faceImagePath': 'demo',
        'locationCoords': null,
        'locationAddress': '${OfficeSettings.current.value.name} (demo)',
        'demo': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      writes++;
    }
    if (writes > 0) await batch.commit();
  }

  /// The made-up attendance for one staff member on one day: the same every
  /// time for the same inputs. Null on closed days and the odd absence.
  @visibleForTesting
  static DemoDayPlan? planFor(String uid, DateTime day) {
    final hours = WorkingHours.getHoursForDay(day.weekday);
    if (hours == null || !WorkingHours.isWorkingDay(day)) return null;
    final rnd = Random(_seed('$uid-${day.year}-${day.month}-${day.day}'));
    final roll = rnd.nextDouble();
    if (roll < 0.05) return null; // Absent.

    final start = hours['startHour']! * 60 + hours['startMinute']!;
    final end = hours['endHour']! * 60 + hours['endMinute']!;
    // About one day in six is late, by up to half an hour.
    final inAt = roll < 0.22 ? start + 1 + rnd.nextInt(28) : start - 35 + rnd.nextInt(34);
    final outAt = end + rnd.nextInt(40);
    return DemoDayPlan(inAt ~/ 60, inAt % 60, outAt ~/ 60, outAt % 60);
  }

  static Future<void> _topUpBalances(QueryDocumentSnapshot<Map<String, dynamic>> staff) async {
    final balances = (staff.data()['leaveBalances'] as Map?) ?? const {};
    final annual = (balances['Annual'] as num?)?.toInt() ?? 0;
    final compassionate = (balances['Compassionate'] as num?)?.toInt() ?? 0;
    if (annual >= 3 && compassionate >= 1) return;
    await staff.reference.update({
      'leaveBalances.Annual': annual < 3 ? 8 : annual,
      'leaveBalances.Compassionate': compassionate < 1 ? 3 : compassionate,
    });
  }

  static const _reasons = [
    ('Annual Leave', 'Family trip to Miri over the long weekend.'),
    ('Annual Leave', 'Attending my cousin\'s wedding in Sibu.'),
    ('Compassionate Leave', 'Looking after my mother after her surgery.'),
    ('Annual Leave', 'Moving to a new house.'),
  ];

  static Future<void> _addSampleRequest(QueryDocumentSnapshot<Map<String, dynamic>> staff, int index) async {
    final now = DateTime.now();
    final pick = _reasons[(_seed(staff.id) + index + now.day) % _reasons.length];
    var start = DateTime(now.year, now.month, now.day + 7 + index * 3);
    while (!WorkingHours.isWorkingDay(start)) {
      start = start.add(const Duration(days: 1));
    }
    final days = pick.$1 == 'Compassionate Leave' ? 1 : 2;
    await staff.reference.collection('leaveRequests').add({
      'staffId': staff.id,
      'staffName': (staff.data()['name'] ?? 'Demo staff').toString(),
      'leaveType': pick.$1,
      'startDate': start.toIso8601String(),
      'endDate': start.add(Duration(days: days - 1)).toIso8601String(),
      'reason': pick.$2,
      'status': 'Pending',
      'appliedDate': now.subtract(Duration(hours: 2 + index * 5)).toIso8601String(),
      'createdAt': now.toIso8601String(),
      'updatedAt': null,
      'demo': true,
    });
  }

  /// The calendar day of [d], as a UTC date holding Malaysian wall-clock
  /// fields (the form [malaysiaNow] returns).
  static DateTime _myDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static DateTime _toMalaysia(DateTime instant) => instant.toUtc().add(const Duration(hours: 8));

  /// Midnight in Malaysia on [myDay], as stored in `date`.
  static Timestamp _midnight(DateTime myDay) => Timestamp.fromDate(myDay.subtract(const Duration(hours: 8)));

  /// A stable hash (String.hashCode can differ between runs). Kept small so
  /// it gives the same result in the browser, where numbers are doubles.
  static int _seed(String text) {
    var h = 7;
    for (final c in text.codeUnits) {
      h = (h * 31 + c) % 1000000007;
    }
    return h;
  }
}

/// Check-in and check-out time for one made-up day.
class DemoDayPlan {
  const DemoDayPlan(this.inHour, this.inMinute, this.outHour, this.outMinute);
  final int inHour;
  final int inMinute;
  final int outHour;
  final int outMinute;
}
