/// Settings for one organisation's deployment of MAMS.
///
/// Change these when setting MAMS up for a new workplace. Office hours live in
/// lib/services/working_hours.dart.
class AppConfig {
  AppConfig._();

  /// Shown in the app and the browser tab.
  static const appName = 'MAMS';
  static const appFullName = 'Mutiara Attendance Management System';

  /// The office staff check in at, shown under the clock.
  static const officeName = 'Main office';

  /// Office location. The most reliable way to get it: stand in the office
  /// with the app in debug mode and copy the `device:` values from the
  /// "Geofence check" line in the debug console.
  // TEST location (Chancellery, UNIMAS). Before release, use the real office:
  // static const officeLat = 1.606466;
  // static const officeLng = 110.342264;
  static const officeLat = 1.4651840;
  static const officeLng = 110.4279995;

  /// How close to the office (in metres) staff must be to check in or out.
  static const checkInRadiusMeters = 150.0;

  /// The most GPS error (in metres) forgiven when checking the radius.
  static const maxGpsLeewayMeters = 50.0;
}
