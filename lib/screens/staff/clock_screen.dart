import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../services/leave_notifications.dart';
import '../../services/location_service.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart';
import '../../widgets/ui/ui.dart';
import 'face_recognition_screen.dart';
import 'notifications_screen.dart';

class ClockScreen extends StatefulWidget {
  const ClockScreen({super.key});

  @override
  State<ClockScreen> createState() => _ClockScreenState();
}

class _ClockScreenState extends State<ClockScreen> {
  String _clockMain = '--:--:--';
  String _clockPeriod = '';
  Timer? _timer;
  bool checkedIn = false;
  bool _geoAllowed = false;
  bool _checkingGeo = true;

  /// True when the phone couldn't give a location at all (GPS off, permission
  /// denied or an error), as opposed to being too far from the office.
  bool _geoNoFix = false;
  String _geoMessage = 'Checking location...';
  AttendanceRecord? _todayAttendance;
  final AttendanceDatabase _attendanceDb = AttendanceDatabase();
  String _currentLocation = "Loading location...";
  bool _loadingLocation = true;

  /// True while a check-in/out is being prepared (geofence + address lookup),
  /// so a second tap can't start another one.
  bool _starting = false;

  AttendanceStats? _monthStats;
  List<AttendanceRecord> _recent = [];
  bool _loadingSummary = true;
  final _notifications = LeaveNotifications.unread();

  // Tok location ofis Mtech
  //static const double _officeLat = 1.606466;
  //static const double _officeLng = 110.342264;

  //Tok location Fakulti
  //static const double _officeLat = 1.468160;
  //static const double _officeLng = 110.429021;

  //tok location rumah apiz
  //static const double _officeLat = 1.5902946383440368;
  //static const double _officeLng = 110.41580373862368;
  static const double _officeLat = 1.5902946383440368;
  static const double _officeLng = 110.41580373862368;
  static const double _allowedRadiusMeters = 150;
  static const String _officeName = 'KSoft HQ';
  bool _dayComplete = false;
  int _currentDay = DateTime.now().day;

  @override
  void initState() {
    super.initState();
    tzdata.initializeTimeZones();
    _updateDateTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateDateTime());
    _loadTodayAttendance();
    _loadSummary();
    _loadCurrentLocation();
    _refreshGeofence();
  }

  Future<void> _loadTodayAttendance() async {
    try {
      final record = await _attendanceDb.getTodayAttendance();
      if (record != null) {
        final now = DateTime.now();
        final created = record.createdAt;
        final isCreatedToday =
            created.year == now.year &&
            created.month == now.month &&
            created.day == now.day;
        if (!mounted) return;
        setState(() {
          _todayAttendance = record;
          _dayComplete =
              isCreatedToday &&
              record.checkInTime != null &&
              record.checkOutTime != null;
          checkedIn =
              isCreatedToday &&
              !_dayComplete &&
              record.checkInTime != null &&
              record.checkOutTime == null &&
              (record.faceImagePath != null &&
                  record.faceImagePath!.isNotEmpty);
        });
      }
    } catch (e) {
      // ignore
    }
  }

  /// This month's present/late counts and the five most recent records.
  Future<void> _loadSummary() async {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1).toUtc();
    final monthEnd = DateTime(now.year, now.month + 1, 1).subtract(const Duration(seconds: 1));
    final results = await Future.wait([
      _attendanceDb.getAttendanceStats(monthStart, monthEnd),
      _attendanceDb.getLastNAttendance(5),
    ]);
    if (!mounted) return;
    setState(() {
      _monthStats = results[0] as AttendanceStats;
      _recent = results[1] as List<AttendanceRecord>;
      _loadingSummary = false;
    });
  }

  void _updateDateTime() {
    final myt = tz.getLocation('Asia/Kuala_Lumpur');
    final now = tz.TZDateTime.now(myt);
    if (!mounted) return;

    final dayChanged = now.day != _currentDay;

    setState(() {
      _currentDay = now.day;
      final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
      _clockMain =
          "${hour12.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}";
      _clockPeriod = now.hour >= 12 ? 'PM' : 'AM';

      // If the calendar day rolled over while the screen is open, reset the state
      // so the user can check in/out for the new day.
      if (dayChanged) {
        _todayAttendance = null;
        _dayComplete = false;
        checkedIn = false;
      }
    });

    if (dayChanged) {
      _loadTodayAttendance();
      _loadSummary();
    }
  }

  Future<void> _loadCurrentLocation() async {
    try {
      // Try to get a human-readable address first, fallback to coords
      final location =
          await LocationService.instance.getCurrentAddressString() ??
          await LocationService.instance.getCurrentLocationString();
      if (!mounted) return;
      setState(() {
        _currentLocation = location ?? "Location unavailable";
        _loadingLocation = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _currentLocation = "Tap Check In to enable location";
        _loadingLocation = false;
      });
    }
  }

  bool get _locationBlocked {
    final l = _currentLocation.toLowerCase();
    return l.contains('disabled') || l.contains('not granted');
  }

  Future<void> _openLocationSettings() async {
    final opened = await LocationService.instance.openLocationSettings();
    if (opened) {
      // give system a moment and then try to reload
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() {
        _loadingLocation = true;
      });
      await _loadCurrentLocation();
      await _refreshGeofence();
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open location settings')),
      );
    }
  }

  /// Shared first half of check-in and check-out: confirm the geofence, look
  /// up the address, then open the face scan. Returns the scan result.
  Future<bool> _runFaceScan(String attendanceType) async {
    if (_dayComplete || _starting) return false;
    setState(() => _starting = true);
    try {
      await _refreshGeofence();
      if (!_geoAllowed) return false;

      // Request location permission before checking in/out
      await LocationService.instance.requestLocationPermission();

      // Get current location
      final location =
          await LocationService.instance.getCurrentAddressString() ??
          await LocationService.instance.getCurrentLocationString();

      if (!mounted) return false;
      setState(() {
        _currentLocation = location ?? "Location unavailable";
      });

      final result = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => FaceRecognitionScreen(
            attendanceType: attendanceType,
            location: _currentLocation,
          ),
        ),
      );
      return result == true;
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _checkIn() async {
    final ok = await _runFaceScan('checkIn');
    if (!ok || !mounted) return;
    await _loadTodayAttendance();
    if (!mounted) return;
    setState(() => checkedIn = true);
    _loadSummary();
  }

  Future<void> _checkOut() async {
    final ok = await _runFaceScan('checkOut');
    if (!ok || !mounted) return;
    await _loadTodayAttendance();
    if (!mounted) return;
    setState(() {
      checkedIn = false;
      _dayComplete = true;
    });
    _loadSummary();
  }

  Future<void> _refreshGeofence() async {
    setState(() {
      _checkingGeo = true;
      _geoMessage = 'Checking location...';
    });
    try {
      final pos = await LocationService.instance.getCurrentPosition();
      if (pos == null) {
        if (!mounted) return;
        setState(() {
          _geoAllowed = false;
          _geoNoFix = true;
          _geoMessage =
              'Location unavailable or permission denied. Enable location and try again.';
          _checkingGeo = false;
        });
        return;
      }
      final distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        _officeLat,
        _officeLng,
      );
      final allowed = distance <= _allowedRadiusMeters;
      debugPrint(
        'Geofence check -> device: (${pos.latitude}, ${pos.longitude}), office: ($_officeLat, $_officeLng), distance: ${distance.toStringAsFixed(2)}m, allowed <= $_allowedRadiusMeters',
      );
      if (!mounted) return;
      setState(() {
        _geoAllowed = allowed;
        _geoNoFix = false;
        _geoMessage = allowed
            ? 'Within office geofence'
            : 'You are ${distance.round()} m from the office. Move within $_allowedRadiusMeters m to clock in or out.';
        _checkingGeo = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _geoAllowed = false;
        _geoNoFix = true;
        _geoMessage = 'Error checking location. Please retry.';
        _checkingGeo = false;
      });
    }
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final pad = MamsSpace.pagePadding(context);
    return RefreshIndicator(
      color: MamsColors.gold,
      onRefresh: () async {
        await Future.wait([_loadTodayAttendance(), _loadSummary(), _refreshGeofence()]);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          final hero = _HeroCard(state: this);
          final stats = _statTiles();
          final notifications = _notificationsPanel();
          final recent = _recentPanel();

          return ListView(
            padding: EdgeInsets.all(pad),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        children: [hero, const SizedBox(height: MamsSpace.xxl), recent],
                      ),
                    ),
                    const SizedBox(width: MamsSpace.xxl),
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [stats, const SizedBox(height: MamsSpace.xxl), notifications],
                      ),
                    ),
                  ],
                )
              else ...[
                hero,
                const SizedBox(height: MamsSpace.xl),
                stats,
                const SizedBox(height: MamsSpace.lg),
                notifications,
                const SizedBox(height: MamsSpace.lg),
                recent,
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _statTiles() {
    final s = _monthStats;
    final present = s == null ? '–' : '${s.presentCount + s.lateCount}';
    final late = s == null ? '–' : '${s.lateCount}';
    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Days present',
            value: present,
            icon: LucideIcons.calendarCheck,
            hint: 'This month',
          ),
        ),
        const SizedBox(width: MamsSpace.lg),
        Expanded(
          child: StatTile(
            label: 'Late',
            value: late,
            icon: LucideIcons.clockAlert,
            hint: 'After 8:30 AM',
          ),
        ),
      ],
    );
  }

  Widget _notificationsPanel() {
    return MamsPanel(
      title: 'Notifications',
      trailing: TextButton(onPressed: _openNotifications, child: const Text('View all')),
      child: StreamBuilder<List<LeaveNotification>>(
        stream: _notifications,
        builder: (context, snap) {
          if (snap.hasError) {
            return Text(
              'Notifications could not load.',
              style: MamsText.body(size: 13, weight: FontWeight.w400, color: MamsColors.mutedText),
            );
          }
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.all(MamsSpace.lg),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final items = snap.data!;
          if (items.isEmpty) {
            return const EmptyState(
              icon: LucideIcons.bellOff,
              title: "You're all caught up",
              message: 'Leave decisions will show up here.',
            );
          }
          return DividedColumn(
            children: [
              for (final n in items.take(3)) LeaveNotificationCard(n, compact: true),
            ],
          );
        },
      ),
    );
  }

  Widget _recentPanel() {
    return MamsPanel(
      title: 'Recent attendance',
      child: _loadingSummary
          ? const Padding(
              padding: EdgeInsets.all(MamsSpace.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          : _recent.isEmpty
              ? const EmptyState(
                  icon: LucideIcons.history,
                  title: 'No attendance yet',
                  message: 'Your check-ins will appear here.',
                )
              : DividedColumn(children: [for (final r in _recent) AttendanceRow(r)]),
    );
  }
}

/// The dark hero card: live clock, today's hours, location status and the
/// check-in / check-out action.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.state});

  final _ClockScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final desktop = MamsSpace.isDesktop(context);
    final weekday = DateTime.now().weekday;
    final hoursToday = WorkingHours.getFormattedHours(weekday);
    final faint = MamsColors.sidebarText.withValues(alpha: 0.7);

    return InkSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const LiveDot(),
              const SizedBox(width: 4),
              Text('LIVE', style: MamsText.overline()),
            ],
          ),
          const SizedBox(height: MamsSpace.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(s._clockMain, style: MamsText.clock(size: desktop ? 60 : 48)),
                const SizedBox(width: MamsSpace.sm),
                Text(
                  s._clockPeriod,
                  style: MamsText.display(size: 18, weight: FontWeight.w600, color: MamsColors.sidebarGold),
                ),
              ],
            ),
          ),
          const SizedBox(height: MamsSpace.md),
          Wrap(
            spacing: MamsSpace.sm,
            runSpacing: MamsSpace.sm,
            children: [
              _InfoChip(
                icon: LucideIcons.briefcase,
                text: hoursToday == 'Closed'
                    ? 'Closed today'
                    : 'Today ${hoursToday.replaceAll(' - ', ' – ')}',
              ),
              _geoChip(),
            ],
          ),
          if (!s._loadingLocation && s._currentLocation.isNotEmpty) ...[
            const SizedBox(height: MamsSpace.sm),
            Row(
              children: [
                Icon(LucideIcons.navigation, size: 12, color: faint),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s._currentLocation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MamsText.body(size: 12, weight: FontWeight.w400, color: faint),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: MamsSpace.xl),
          _action(context),
          if (!s._checkingGeo && !s._geoAllowed && !s._dayComplete) ...[
            const SizedBox(height: MamsSpace.md),
            _geoProblem(),
          ],
        ],
      ),
    );
  }

  Widget _geoChip() {
    final s = state;
    if (s._checkingGeo) {
      return const _InfoChip(icon: LucideIcons.mapPin, text: 'Checking location…', loading: true);
    }
    if (s._geoAllowed) {
      return const _InfoChip(
        icon: LucideIcons.mapPin,
        text: '${_ClockScreenState._officeName} · in range',
        dotColor: MamsColors.success,
      );
    }
    return _InfoChip(
      icon: LucideIcons.locateOff,
      text: s._geoNoFix ? 'Location off' : 'Out of range',
      dotColor: MamsColors.danger,
    );
  }

  Widget _action(BuildContext context) {
    final s = state;
    final record = s._todayAttendance;
    final canUseGeo = s._geoAllowed && !s._checkingGeo;

    if (s._dayComplete && record != null) {
      final worked = workedDuration(record.checkInTime, record.checkOutTime);
      return _RaisedRow(
        icon: LucideIcons.circleCheck,
        title: 'Done for today',
        subtitle: 'In ${record.checkInTime ?? '--'}  ·  Out ${record.checkOutTime ?? '--'}'
            '${worked == null ? '' : '  ·  $worked'}',
        trailing: StatusPill.fromText(record.status, onDark: true),
      );
    }

    if (s.checkedIn && record != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RaisedRow(
            icon: LucideIcons.fingerprint,
            title: 'Checked in at ${record.checkInTime ?? '--'}',
            subtitle: 'Remember to check out before you leave.',
            trailing: StatusPill.fromText(record.status, onDark: true),
          ),
          const SizedBox(height: MamsSpace.md),
          GoldButton(
            label: s._starting ? 'Preparing…' : 'Check out with face',
            icon: LucideIcons.scanFace,
            loading: s._starting,
            expand: true,
            onPressed: canUseGeo ? s._checkOut : null,
          ),
        ],
      );
    }

    return GoldButton(
      label: s._checkingGeo
          ? 'Checking location…'
          : (s._starting ? 'Preparing…' : 'Check in with face'),
      icon: LucideIcons.scanFace,
      large: true,
      expand: true,
      loading: s._starting || s._checkingGeo,
      onPressed: canUseGeo ? s._checkIn : null,
    );
  }

  Widget _geoProblem() {
    final s = state;
    return Container(
      padding: const EdgeInsets.all(MamsSpace.md),
      decoration: BoxDecoration(
        color: MamsColors.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(MamsRadius.control),
        border: Border.all(color: MamsColors.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.locateOff, size: 18, color: Color(0xFFF2A09D)),
          const SizedBox(width: MamsSpace.md),
          Expanded(
            child: Text(
              s._geoMessage,
              style: MamsText.body(size: 13, color: MamsColors.sidebarStrong),
            ),
          ),
          const SizedBox(width: MamsSpace.sm),
          if (s._locationBlocked)
            TextButton(
              onPressed: s._openLocationSettings,
              style: TextButton.styleFrom(foregroundColor: MamsColors.sidebarGold),
              child: const Text('Settings'),
            )
          else
            IconButton(
              tooltip: 'Check again',
              onPressed: s._refreshGeofence,
              icon: const Icon(LucideIcons.refreshCw, size: 18),
              color: MamsColors.sidebarGold,
            ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.text, this.dotColor, this.loading = false});

  final IconData icon;
  final String text;
  final Color? dotColor;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: MamsColors.sidebarRaised.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: MamsColors.sidebarBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: MamsColors.sidebarGold),
            )
          else
            Icon(icon, size: 13, color: MamsColors.sidebarGold),
          const SizedBox(width: 6),
          Text(text, style: MamsText.body(size: 12, weight: FontWeight.w600, color: MamsColors.sidebarText)),
          if (dotColor != null) ...[
            const SizedBox(width: 6),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
          ],
        ],
      ),
    );
  }
}

/// Raised dark row inside the hero card, e.g. "Checked in at 8:24 AM".
class _RaisedRow extends StatelessWidget {
  const _RaisedRow({required this.icon, required this.title, required this.subtitle, this.trailing});

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.sidebarRaised,
        borderRadius: BorderRadius.circular(MamsRadius.card),
        border: Border.all(color: MamsColors.sidebarBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: MamsColors.goldGradient,
              borderRadius: BorderRadius.circular(MamsRadius.control),
            ),
            child: Icon(icon, size: 20, color: MamsColors.onGold),
          ),
          const SizedBox(width: MamsSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: MamsText.display(size: 16, weight: FontWeight.w600, color: MamsColors.sidebarStrong)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: MamsText.body(size: 12, weight: FontWeight.w400, color: MamsColors.sidebarText.withValues(alpha: 0.7)),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: MamsSpace.sm), trailing!],
        ],
      ),
    );
  }
}
