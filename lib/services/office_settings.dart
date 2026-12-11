import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';

/// Opening hours for one day, in minutes after midnight (Malaysian time).
class DayHours {
  const DayHours(this.start, this.end);

  final int start;
  final int end;

  static DayHours? fromMap(Object? v) {
    if (v is! Map) return null;
    final s = v['start'], e = v['end'];
    if (s is! num || e is! num) return null;
    return DayHours(s.toInt(), e.toInt());
  }

  Map<String, int> toMap() => {'start': start, 'end': end};

  @override
  bool operator ==(Object other) => other is DayHours && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// A day the office is closed for a public holiday.
class Holiday {
  const Holiday(this.date, this.name);

  /// The calendar day (midnight).
  final DateTime date;
  final String name;

  /// "2026-12-25", as stored.
  String get key =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static Holiday? fromMap(Object? v) {
    if (v is! Map) return null;
    final d = DateTime.tryParse('${v['date']}');
    final name = '${v['name'] ?? ''}'.trim();
    if (d == null || name.isEmpty) return null;
    return Holiday(DateTime(d.year, d.month, d.day), name);
  }

  Map<String, String> toMap() => {'date': key, 'name': name};

  @override
  bool operator ==(Object other) => other is Holiday && other.key == key && other.name == name;

  @override
  int get hashCode => Object.hash(key, name);
}

/// The office's own settings: name, where it is, how close staff must be to
/// check in, opening hours and public holidays. An admin changes them in the
/// console; they are stored in `settings/office` (the public demo has its own
/// copy in `settings/demo`, so trying the demo never changes the real office).
class OfficeSettings {
  const OfficeSettings({
    required this.name,
    required this.lat,
    required this.lng,
    required this.radius,
    required this.hours,
    required this.holidays,
  });

  final String name;
  final double lat;
  final double lng;

  /// How close to the office, in metres, staff must be to check in.
  final double radius;

  /// Opening hours by weekday, 1 (Monday) to 7 (Sunday); null when closed.
  final Map<int, DayHours?> hours;

  /// Sorted by date.
  final List<Holiday> holidays;

  /// The most GPS error, in metres, forgiven when checking the radius.
  double get gpsLeeway => AppConfig.maxGpsLeewayMeters;

  /// What the app uses until the saved settings load, and when none were
  /// saved yet: the values in lib/config/app_config.dart, Monday to Friday
  /// 8:30 AM to 5:30 PM and Saturday until 12:30 PM.
  static const defaults = OfficeSettings(
    name: AppConfig.officeName,
    lat: AppConfig.officeLat,
    lng: AppConfig.officeLng,
    radius: AppConfig.checkInRadiusMeters,
    hours: {
      1: DayHours(510, 1050),
      2: DayHours(510, 1050),
      3: DayHours(510, 1050),
      4: DayHours(510, 1050),
      5: DayHours(510, 1050),
      6: DayHours(510, 750),
      7: null,
    },
    holidays: [],
  );

  /// The settings in use. Read by WorkingHours, the check-in range check and
  /// the calendars.
  static final current = ValueNotifier<OfficeSettings>(defaults);

  /// Loads the saved settings for the signed-in account: the demo's for a
  /// demo account, the real office's otherwise. Keeps the defaults if there
  /// are none or they can't be read.
  static Future<void> load({required bool demo}) async {
    try {
      final snap = await doc(demo: demo).get();
      current.value = fromMap(snap.data());
    } catch (e) {
      debugPrint('Office settings: $e');
    }
  }

  static DocumentReference<Map<String, dynamic>> doc({required bool demo}) =>
      FirebaseFirestore.instance.collection('settings').doc(demo ? 'demo' : 'office');

  /// Saves [settings] and starts using them.
  static Future<void> save(OfficeSettings settings, {required bool demo, required String by}) async {
    await doc(
      demo: demo,
    ).set({...settings.toMap(), 'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': by});
    current.value = settings;
  }

  /// Settings read from Firestore; anything missing or invalid falls back to
  /// [defaults].
  static OfficeSettings fromMap(Map<String, dynamic>? m) {
    if (m == null) return defaults;
    double num0(Object? v, double fallback) => v is num ? v.toDouble() : fallback;
    final rawHours = m['hours'];
    final hours = <int, DayHours?>{};
    for (var d = 1; d <= 7; d++) {
      hours[d] = rawHours is Map ? DayHours.fromMap(rawHours['$d']) : defaults.hours[d];
    }
    final rawHolidays = m['holidays'];
    final holidays = <Holiday>[
      if (rawHolidays is List)
        for (final h in rawHolidays) ?Holiday.fromMap(h),
    ]..sort((a, b) => a.date.compareTo(b.date));
    final name = '${m['name'] ?? ''}'.trim();
    return OfficeSettings(
      name: name.isEmpty ? defaults.name : name,
      lat: num0(m['lat'], defaults.lat),
      lng: num0(m['lng'], defaults.lng),
      radius: num0(m['radius'], defaults.radius),
      hours: hours,
      holidays: holidays,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'lat': lat,
    'lng': lng,
    'radius': radius,
    'hours': {for (var d = 1; d <= 7; d++) '$d': hours[d]?.toMap()},
    'holidays': [for (final h in holidays) h.toMap()],
  };

  OfficeSettings copyWith({
    String? name,
    double? lat,
    double? lng,
    double? radius,
    Map<int, DayHours?>? hours,
    List<Holiday>? holidays,
  }) => OfficeSettings(
    name: name ?? this.name,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    radius: radius ?? this.radius,
    hours: hours ?? this.hours,
    holidays: holidays ?? this.holidays,
  );

  /// The holiday on [day]'s calendar date, if any.
  Holiday? holidayOn(DateTime day) {
    for (final h in holidays) {
      if (h.date.year == day.year && h.date.month == day.month && h.date.day == day.day) return h;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is OfficeSettings &&
      other.name == name &&
      other.lat == lat &&
      other.lng == lng &&
      other.radius == radius &&
      mapEquals(other.hours, hours) &&
      listEquals(other.holidays, holidays);

  @override
  int get hashCode => Object.hash(
    name,
    lat,
    lng,
    radius,
    Object.hashAll([for (var d = 1; d <= 7; d++) hours[d]]),
    Object.hashAll(holidays),
  );
}
