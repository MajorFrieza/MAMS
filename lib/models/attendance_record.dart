import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/working_hours.dart';
import '../utils/formatters.dart';

class AttendanceRecord {
  final String? id;
  final DateTime date;
  final String? checkInTime;
  final String? checkOutTime;
  final String status; // 'Present', 'Absent', 'Late'
  final String? faceImagePath;
  final String? locationCoords; // "lat,lon"
  final String? locationAddress; // human readable address
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Entered by an admin (no face scan or location).
  final bool manual;

  /// The staff member checked in or out without a face scan, because their
  /// phone couldn't run it. Shown to admins as "face not checked".
  final bool faceSkipped;

  AttendanceRecord({
    this.id,
    required this.date,
    this.checkInTime,
    this.checkOutTime,
    required this.status,
    this.faceImagePath,
    this.locationCoords,
    this.locationAddress,
    DateTime? createdAt,
    this.updatedAt,
    this.manual = false,
    this.faceSkipped = false,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Convert AttendanceRecord to JSON for Firestore
  Map<String, dynamic> toMap() {
    return {
      'date': Timestamp.fromDate(date),
      'checkInTime': checkInTime,
      'checkOutTime': checkOutTime,
      'status': status,
      'faceImagePath': faceImagePath,
      'locationCoords': locationCoords,
      'locationAddress': locationAddress,
      if (faceSkipped) 'faceSkipped': true,
      // createdAt/updatedAt will be managed by server timestamps in the DB
    };
  }

  /// Today's record after a check-in or check-out by the staff member.
  ///
  /// [existing] is today's record, if any. A check-out keeps the check-in
  /// time and status. Once a scan is skipped, the day stays marked
  /// [faceSkipped], even if a later scan works.
  static AttendanceRecord afterScan({
    required AttendanceRecord? existing,
    required bool isCheckIn,
    required DateTime date,
    required String time,
    required String status,
    required String facePath,
    required bool faceSkipped,
    String? coords,
    String? address,
  }) {
    return AttendanceRecord(
      id: existing?.id,
      date: existing?.date ?? date,
      checkInTime: isCheckIn ? time : existing?.checkInTime,
      checkOutTime: isCheckIn ? null : time,
      status: existing?.status ?? status,
      faceImagePath: facePath,
      locationCoords: coords ?? existing?.locationCoords,
      locationAddress: address ?? existing?.locationAddress,
      faceSkipped: faceSkipped || (existing?.faceSkipped ?? false),
    );
  }

  /// The check-in time, check-out time and status to show for a stored
  /// record.
  ///
  /// Staff check-ins carry the server's time (`checkInAt`, `checkOutAt`), so a
  /// phone with a wrong or changed clock can't make someone look on time. That
  /// time wins over the text the phone wrote, and decides late or on time. Old
  /// records and ones an admin entered by hand have only the text.
  static ({String? checkIn, String? checkOut, String status}) shownTimes(
    Map<String, dynamic> map,
  ) {
    final inAt = map['checkInAt'], outAt = map['checkOutAt'];
    final checkIn = inAt is Timestamp ? _malaysia(inAt) : null;
    return (
      checkIn: checkIn != null
          ? formatClockTime(checkIn.hour, checkIn.minute)
          : map['checkInTime'] as String?,
      checkOut: outAt is Timestamp
          ? formatClockTime(_malaysia(outAt).hour, _malaysia(outAt).minute)
          : map['checkOutTime'] as String?,
      status: checkIn != null
          ? WorkingHours.determineStatus(
              checkInTime: checkIn,
              weekday: checkIn.weekday,
            )
          : (map['status'] as String? ?? 'Present'),
    );
  }

  /// Office hours are Malaysian time, wherever the phone is set.
  static DateTime _malaysia(Timestamp t) =>
      t.toDate().toUtc().add(const Duration(hours: 8));

  /// The ID of a staff member's record for the day starting at [date], one
  /// per Malaysian day, so the same day can't be recorded twice. The rules
  /// check it.
  static String idFor(DateTime date, {bool demo = false}) {
    final d = date.toUtc().add(const Duration(hours: 8));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${demo ? 'demo-' : ''}${d.year}-${two(d.month)}-${two(d.day)}';
  }

  /// Create AttendanceRecord from Firestore document
  factory AttendanceRecord.fromMap(Map<String, dynamic> map, String docId) {
    // date and timestamps may be stored as Firestore `Timestamp` or ISO strings
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is Timestamp) return value.toDate();
      if (value is String) return DateTime.parse(value);
      return DateTime.now();
    }

    final shown = shownTimes(map);
    return AttendanceRecord(
      id: docId,
      date: parseDate(map['date']),
      checkInTime: shown.checkIn,
      checkOutTime: shown.checkOut,
      status: shown.status,
      faceImagePath: map['faceImagePath'] as String?,
      // Support both new fields and legacy 'location' field
      locationCoords: map['locationCoords'] as String?,
      locationAddress:
          map['locationAddress'] as String? ?? map['location'] as String?,
      createdAt: map['createdAt'] != null
          ? parseDate(map['createdAt'])
          : DateTime.now(),
      updatedAt: map['updatedAt'] != null ? parseDate(map['updatedAt']) : null,
      manual: map['manual'] == true,
      faceSkipped: map['faceSkipped'] == true,
    );
  }

  /// Create from Firestore DocumentSnapshot
  factory AttendanceRecord.fromSnapshot(DocumentSnapshot snapshot) {
    final data = snapshot.data() as Map<String, dynamic>;
    return AttendanceRecord.fromMap(data, snapshot.id);
  }

  /// Copy with - create a modified copy
  AttendanceRecord copyWith({
    String? id,
    DateTime? date,
    String? checkInTime,
    String? checkOutTime,
    String? status,
    String? faceImagePath,
    String? locationCoords,
    String? locationAddress,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AttendanceRecord(
      id: id ?? this.id,
      date: date ?? this.date,
      checkInTime: checkInTime ?? this.checkInTime,
      checkOutTime: checkOutTime ?? this.checkOutTime,
      status: status ?? this.status,
      faceImagePath: faceImagePath ?? this.faceImagePath,
      locationCoords: locationCoords ?? this.locationCoords,
      locationAddress: locationAddress ?? this.locationAddress,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      manual: manual,
      faceSkipped: faceSkipped,
    );
  }

  @override
  String toString() {
    return 'AttendanceRecord(id: $id, date: $date, checkInTime: $checkInTime, '
        'checkOutTime: $checkOutTime, status: $status, locationCoords: $locationCoords, locationAddress: $locationAddress)';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AttendanceRecord &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          date == other.date &&
          status == other.status;

  @override
  int get hashCode => id.hashCode ^ date.hashCode ^ status.hashCode;
}
