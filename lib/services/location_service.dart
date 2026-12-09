import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:geocoding/geocoding.dart';

class LocationService {
  static final LocationService _instance = LocationService._internal();

  factory LocationService() {
    return _instance;
  }

  LocationService._internal();

  /// Get singleton instance
  static LocationService get instance => _instance;

  /// Get current location as a formatted string (without requesting permission)
  Future<String?> getCurrentLocationString() async {
    try {
      // Check permission status without requesting
      final status = await Geolocator.checkPermission();

      if (status == LocationPermission.denied ||
          status == LocationPermission.deniedForever) {
        return 'Location permission not granted';
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return 'Location service disabled';
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        );
      } catch (e) {
        position = await Geolocator.getLastKnownPosition();
      }

      if (position == null) {
        return 'Unable to get location';
      }

      // Format: "Latitude, Longitude"
      return '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}';
    } catch (e) {
      return 'Error: Unable to access location';
    }
  }

  /// Reverse-geocode a Position into a readable address
  Future<String?> getAddressFromPosition(Position position) async {
    if (kIsWeb) return null; // The geocoding plugin has no browser version.
    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isEmpty) return null;
      final p = placemarks.first;
      // Build a human readable address (locality, subLocality, thoroughfare, country)
      final parts = <String>[];
      if (p.name != null && p.name!.isNotEmpty) parts.add(p.name!);
      if (p.subLocality != null && p.subLocality!.isNotEmpty) {
        parts.add(p.subLocality!);
      }
      if (p.locality != null && p.locality!.isNotEmpty) parts.add(p.locality!);
      if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty) {
        parts.add(p.administrativeArea!);
      }
      if (p.country != null && p.country!.isNotEmpty) parts.add(p.country!);
      return parts.join(', ');
    } catch (e) {
      return null;
    }
  }

  /// Get a human-readable address for the current location (requests permission if needed)
  Future<String?> getCurrentAddressString() async {
    final pos = await getCurrentPosition(maxAge: reuseFor);
    if (pos == null) return null;
    final addr = await getAddressFromPosition(pos);
    if (addr != null && addr.isNotEmpty) return addr;
    return '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
  }

  /// Request location permission explicitly (using permission_handler to avoid geolocator manifest check)
  ///
  /// The clock screen asks from several places at once; Android allows only
  /// one permission request at a time, so callers share the one in progress.
  Future<bool> requestLocationPermission() {
    return _permissionRequest ??= () async {
      try {
        if (kIsWeb) {
          // The browser asks the user itself when the location is first read.
          var permission = await Geolocator.checkPermission();
          if (permission == LocationPermission.denied) {
            permission = await Geolocator.requestPermission();
          }
          return permission == LocationPermission.always ||
              permission == LocationPermission.whileInUse;
        }
        if (await ph.Permission.location.isGranted) return true;
        final status = await ph.Permission.location.request();
        return status.isGranted;
      } catch (_) {
        return false;
      } finally {
        _permissionRequest = null;
      }
    }();
  }

  Future<bool>? _permissionRequest;

  /// The latest reading and when this app received it (see [getCurrentPosition]).
  Position? _last;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// How long a reading is reused during one check-in.
  static const reuseFor = Duration(minutes: 1);

  /// Get current position with detailed information
  ///
  /// With [maxAge], a reading taken by this app within that time is reused
  /// instead of asking GPS again. Each precise reading can take 5-20 seconds
  /// indoors (especially on iPhone), and one check-in needs the location
  /// several times: the office range check, then saving the record.
  Future<Position?> getCurrentPosition({
    Duration maxAge = Duration.zero,
  }) async {
    final last = _last;
    if (last != null &&
        maxAge > Duration.zero &&
        DateTime.now().difference(_lastAt) <= maxAge) {
      return last;
    }
    try {
      final hasPermission = await requestLocationPermission();
      if (!hasPermission) {
        return null;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          // Browsers are slower to get a first fix.
          timeLimit: Duration(seconds: kIsWeb ? 20 : 10),
        );
      } catch (e) {
        if (kIsWeb) return null; // Browsers have no last known position.
        // No fresh fix in time (common indoors). Use the last known position
        // only if it is recent; an old one could be from somewhere else.
        final known = await Geolocator.getLastKnownPosition();
        if (known != null &&
            DateTime.now().difference(known.timestamp) <
                const Duration(minutes: 2)) {
          position = known;
        }
      }

      if (position != null) {
        _last = position;
        _lastAt = DateTime.now();
      }
      return position;
    } catch (e) {
      return null;
    }
  }

  /// Check if location service is enabled
  Future<bool> isLocationServiceEnabled() async {
    return await Geolocator.isLocationServiceEnabled();
  }

  /// Open device location settings
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (e) {
      return false;
    }
  }
}
