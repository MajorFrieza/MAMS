import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../services/leave_notifications.dart';
import '../../services/location_service.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/attendance_row.dart';
import '../../widgets/ui/ui.dart';
import 'attendance_history_screen.dart';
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

  /// True while a check-in/out is being prepared (geofence + address lookup),
  /// so a second tap can't start another one.
  bool _starting = false;

  AttendanceStats? _monthStats;
  List<AttendanceRecord> _recent = [];
  bool _loadingSummary = true;
  final _notifications = LeaveNotifications.unread();

  // Active location: Mtech office.
  //static const double _officeLat = 1.606466;
  //static const double _officeLng = 110.342264;

  // TEST location: Chancellery UNIMAS. Switch back to Mtech before committing.
  static const double _officeLat = 1.4651840; // from the phone's GPS reading
  static const double _officeLng = 110.4279995;
  static const double _allowedRadiusMeters = 150;

  /// Most GPS error we forgive when checking the radius.
  static const double _maxAccuracyLeewayMeters = 50;
  static const String _officeName = 'KSoft HQ';
  bool _dayComplete = false;
  int _currentDay = DateTime.now().day;

  @override
  void initState() {
    super.initState();
    _updateDateTime();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateDateTime(),
    );
    _loadTodayAttendance();
    _loadSummary();
    // Check-in needs the phone's camera and GPS, so the web skips both.
    if (kIsWeb) {
      _checkingGeo = false;
    } else {
      _loadCurrentLocation();
      _refreshGeofence();
    }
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
              (record.manual ||
                  (record.faceImagePath != null &&
                      record.faceImagePath!.isNotEmpty));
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
    final monthEnd = DateTime(
      now.year,
      now.month + 1,
      1,
    ).subtract(const Duration(seconds: 1));
    final results = await Future.wait([
      _attendanceDb.getAttendanceStats(monthStart, monthEnd),
      _attendanceDb.getLastNAttendance(6),
    ]);
    if (!mounted) return;
    setState(() {
      _monthStats = results[0] as AttendanceStats;
      _recent = results[1] as List<AttendanceRecord>;
      _loadingSummary = false;
    });
  }

  void _updateDateTime() {
    final now = malaysiaNow();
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
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _currentLocation = "Tap Check In to enable location";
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

      // Opens as a popup card over this screen, as in the design.
      final result = await Navigator.push<bool>(
        context,
        PageRouteBuilder<bool>(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 200),
          reverseTransitionDuration: const Duration(milliseconds: 150),
          pageBuilder: (_, _, _) => FaceRecognitionScreen(
            attendanceType: attendanceType,
            location: _currentLocation,
          ),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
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
      // GPS is rarely exact, especially indoors. Give credit for the phone's
      // reported accuracy, capped so nobody can check in from far away.
      final accuracy = pos.accuracy.isFinite ? pos.accuracy : 0.0;
      final leeway = accuracy.clamp(0.0, _maxAccuracyLeewayMeters);
      final allowed = distance - leeway <= _allowedRadiusMeters;
      debugPrint(
        'Geofence check -> device: (${pos.latitude}, ${pos.longitude}), '
        'office: ($_officeLat, $_officeLng), distance: ${distance.toStringAsFixed(1)}m, '
        'accuracy: ±${accuracy.toStringAsFixed(1)}m, allowed: $allowed',
      );
      if (!mounted) return;
      setState(() {
        _geoAllowed = allowed;
        _geoNoFix = false;
        _geoMessage = allowed
            ? 'Within office geofence'
            : 'You are about ${distance.round()} m from the office '
                  '(GPS accuracy ±${accuracy.round()} m). Move within '
                  '${_allowedRadiusMeters.round()} m, or step outside or near a '
                  'window for a better signal, then tap Retry.';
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
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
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
    final desktop = MamsSpace.isDesktop(context);
    final hero = _HeroCard(state: this);
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statTiles(),
        const SizedBox(height: MamsSpace.lg),
        _notificationsPanel(),
      ],
    );

    return RefreshIndicator(
      color: MamsColors.gold,
      onRefresh: () async {
        await Future.wait([
          _loadTodayAttendance(),
          _loadSummary(),
          if (!kIsWeb) _refreshGeofence(),
        ]);
      },
      child: ListView(
        padding: EdgeInsets.all(pad),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (desktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 13, child: hero),
                const SizedBox(width: MamsSpace.xxl),
                Expanded(flex: 10, child: side),
              ],
            )
          else ...[
            hero,
            const SizedBox(height: MamsSpace.xxl),
            side,
          ],
          const SizedBox(height: MamsSpace.xxl),
          _recentPanel(),
        ],
      ),
    );
  }

  Widget _statTiles() {
    final s = _monthStats;
    final today = malaysiaNow();
    final present = s == null
        ? '–'
        : '${s.presentCount + s.lateCount} / ${WorkingHours.workingDaysSoFar(today)}';
    final late = s == null ? '–' : '${s.lateCount}';
    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'This month',
            value: present,
            icon: LucideIcons.calendarCheck,
            hint: 'days present',
          ),
        ),
        const SizedBox(width: MamsSpace.lg),
        Expanded(
          child: StatTile(
            label: 'Late',
            value: late,
            icon: LucideIcons.timerReset,
            hint: 'this month',
          ),
        ),
      ],
    );
  }

  /// Leave decisions plus late check-ins from the past week, newest first.
  List<_Note> _notesFrom(List<LeaveNotification> leave) {
    final notes = <_Note>[
      for (final n in leave)
        _Note(
          title: n.isApproved ? 'Leave approved' : 'Leave rejected',
          body:
              'Your ${_leaveWord(n.leaveType)} leave'
              '${n.startDate == null ? '' : ' on ${_leaveDates(n.startDate!, n.endDate)}'} '
              'was ${n.isApproved ? 'approved' : 'rejected'}.',
          when: n.updatedAt,
        ),
    ];
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
    for (final r in _recent) {
      final day = r.date.toLocal();
      if (r.status.toLowerCase() != 'late' || day.isBefore(weekAgo)) continue;
      final t = parseClockTime(r.checkInTime);
      notes.add(
        _Note(
          title: 'Late check-in recorded',
          body:
              'You checked in at ${trimClock(r.checkInTime)} on ${weekdayName(day.weekday)}.',
          when: t == null
              ? day
              : DateTime(day.year, day.month, day.day, t.hour, t.minute),
        ),
      );
    }
    notes.sort(
      (a, b) => (b.when ?? DateTime(0)).compareTo(a.when ?? DateTime(0)),
    );
    return notes;
  }

  static String _leaveWord(String type) =>
      type.toLowerCase().replaceAll(' leave', '').trim();

  static String _leaveDates(DateTime start, DateTime? end) {
    if (end == null || DateUtils.isSameDay(start, end)) {
      return formatDayShortMonth(start);
    }
    return '${formatDayShortMonth(start)} – ${formatDayShortMonth(end)}';
  }

  Widget _notificationsPanel() {
    return MamsPanel(
      title: 'Notifications',
      child: StreamBuilder<List<LeaveNotification>>(
        stream: _notifications,
        builder: (context, snap) {
          final notes = _notesFrom(snap.data ?? const []).take(3).toList();
          if (notes.isEmpty) {
            return Text(
              snap.hasError
                  ? 'Notifications could not load.'
                  : "You're all caught up. Leave decisions and late check-ins show up here.",
              style: MamsText.body(
                size: 13,
                weight: FontWeight.w400,
                color: MamsColors.mutedText,
              ),
            );
          }
          return GestureDetector(
            onTap: _openNotifications,
            behavior: HitTestBehavior.opaque,
            child: Column(
              children: [
                for (var i = 0; i < notes.length; i++) ...[
                  if (i > 0) const SizedBox(height: MamsSpace.md),
                  _NoteRow(notes[i]),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _recentPanel() {
    return MamsPanel(
      title: 'Recent attendance',
      trailing: _recent.isEmpty
          ? null
          : TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AttendanceHistoryScreen(),
                ),
              ),
              child: const Text('View all'),
            ),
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
          : DividedColumn(
              children: [for (final r in _recent) AttendanceRow(r)],
            ),
    );
  }
}

class _Note {
  const _Note({required this.title, required this.body, this.when});

  final String title;
  final String body;
  final DateTime? when;
}

/// Gold dot · title and body · time, as in the design's notifications panel.
class _NoteRow extends StatelessWidget {
  const _NoteRow(this.note);

  final _Note note;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 6),
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: MamsColors.gold,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: MamsSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(note.title, style: MamsText.body(weight: FontWeight.w600)),
              Text(
                note.body,
                style: MamsText.body(
                  size: 12,
                  weight: FontWeight.w400,
                  color: MamsColors.mutedText,
                ),
              ),
            ],
          ),
        ),
        if (note.when != null) ...[
          const SizedBox(width: MamsSpace.md),
          Text(
            shortAgo(note.when!),
            style: MamsText.body(
              size: 12,
              weight: FontWeight.w400,
              color: MamsColors.mutedText,
            ),
          ),
        ],
      ],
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
    return LayoutBuilder(
      builder: (context, constraints) {
        // Tailwind's "sm" breakpoint, applied to the card's own width.
        final sm = constraints.maxWidth >= 560;
        final hoursToday = WorkingHours.getFormattedHours(
          malaysiaNow().weekday,
        );
        return InkSurface(
          radius: MamsRadius.hero,
          padding: EdgeInsets.all(sm ? MamsSpace.xxxl : MamsSpace.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const LiveDot(),
                  const SizedBox(width: 2),
                  Text(
                    'LIVE',
                    style: MamsText.overline().copyWith(letterSpacing: 3),
                  ),
                ],
              ),
              const SizedBox(height: MamsSpace.lg),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${s._clockMain} ${s._clockPeriod}',
                  style: MamsText.clock(size: sm ? 60 : 48),
                ),
              ),
              const SizedBox(height: MamsSpace.sm),
              Wrap(
                spacing: MamsSpace.lg,
                runSpacing: 4,
                children: [
                  _InfoText(
                    icon: LucideIcons.clock,
                    text: 'Today: $hoursToday',
                  ),
                  _geoText(),
                ],
              ),
              const SizedBox(height: MamsSpace.xxxl),
              _action(sm),
              if (!kIsWeb &&
                  !s._checkingGeo &&
                  !s._geoAllowed &&
                  !s._dayComplete) ...[
                const SizedBox(height: MamsSpace.md),
                _geoProblem(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _geoText() {
    final s = state;
    if (kIsWeb) {
      return const _InfoText(
        icon: LucideIcons.mapPin,
        text: _ClockScreenState._officeName,
      );
    }
    if (s._checkingGeo) {
      return const _InfoText(
        icon: LucideIcons.mapPin,
        text: 'Checking location…',
      );
    }
    if (s._geoAllowed) {
      return const _InfoText(
        icon: LucideIcons.mapPin,
        text: '${_ClockScreenState._officeName} · in range',
      );
    }
    return _InfoText(
      icon: LucideIcons.mapPinOff,
      text: s._geoNoFix
          ? 'Location off'
          : '${_ClockScreenState._officeName} · out of range',
      warn: true,
    );
  }

  Widget _action(bool sm) {
    final s = state;
    final record = s._todayAttendance;
    final canUseGeo = s._geoAllowed && !s._checkingGeo;

    if (s._dayComplete && record != null) {
      return _CheckedBox(
        label: 'Done for today',
        value:
            '${trimClock(record.checkInTime)} – ${trimClock(record.checkOutTime)}',
        status: record.status,
      );
    }

    if (s.checkedIn && record != null) {
      return _CheckedBox(
        label: 'Checked in at',
        value: trimClock(record.checkInTime),
        status: record.status,
        action: kIsWeb
            ? null
            : _OutlineInkButton(
                label: s._starting ? 'Preparing…' : 'Check out',
                loading: s._starting,
                onPressed: canUseGeo && !s._starting ? s._checkOut : null,
              ),
      );
    }

    if (kIsWeb) return const _PhoneOnlyNote();

    return GoldButton(
      label: s._checkingGeo
          ? 'Checking location…'
          : (s._starting ? 'Preparing…' : 'Check in with face'),
      icon: LucideIcons.scanFace,
      large: true,
      expand: !sm,
      loading: s._starting || s._checkingGeo,
      onPressed: canUseGeo ? s._checkIn : null,
    );
  }

  Widget _geoProblem() {
    final s = state;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        MamsSpace.lg,
        MamsSpace.sm,
        MamsSpace.sm,
        MamsSpace.sm,
      ),
      decoration: BoxDecoration(
        color: MamsColors.sidebarRaised.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(MamsRadius.control),
        border: Border.all(color: MamsColors.sidebarBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              s._geoMessage,
              style: MamsText.body(
                size: 13,
                weight: FontWeight.w400,
                color: MamsColors.sidebarText.withValues(alpha: 0.85),
              ),
            ),
          ),
          const SizedBox(width: MamsSpace.sm),
          if (s._locationBlocked)
            TextButton(
              onPressed: s._openLocationSettings,
              style: TextButton.styleFrom(
                foregroundColor: MamsColors.sidebarGold,
              ),
              child: const Text('Settings'),
            )
          else
            TextButton(
              onPressed: s._refreshGeofence,
              style: TextButton.styleFrom(
                foregroundColor: MamsColors.sidebarGold,
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}

/// Shown on the web in place of the check-in button: check-in needs the
/// phone's camera and GPS.
class _PhoneOnlyNote extends StatelessWidget {
  const _PhoneOnlyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.sidebarRaised.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(MamsRadius.control),
        border: Border.all(color: MamsColors.sidebarBorder),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.smartphone,
            size: 20,
            color: MamsColors.sidebarGold,
          ),
          const SizedBox(width: MamsSpace.md),
          Expanded(
            child: Text(
              'Check in and out from the MAMS app on your phone. It uses your camera and location.',
              style: MamsText.body(
                size: 13,
                weight: FontWeight.w400,
                color: MamsColors.sidebarText.withValues(alpha: 0.85),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon + text at 75% opacity under the clock ("Today: 8:30 AM – 5:30 PM").
class _InfoText extends StatelessWidget {
  const _InfoText({required this.icon, required this.text, this.warn = false});

  final IconData icon;
  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final color = warn
        ? const Color(0xFFF2A09D)
        : MamsColors.sidebarText.withValues(alpha: 0.75);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          text,
          style: MamsText.body(weight: FontWeight.w400, color: color),
        ),
      ],
    );
  }
}

/// "Checked in at 8:24 AM [Late]  [Check out]" box inside the hero card.
class _CheckedBox extends StatelessWidget {
  const _CheckedBox({
    required this.label,
    required this.value,
    required this.status,
    this.action,
  });

  final String label;
  final String value;
  final String status;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MamsSpace.lg),
      decoration: BoxDecoration(
        color: MamsColors.sidebarRaised.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(MamsRadius.card),
        border: Border.all(color: MamsColors.sidebarBorder),
      ),
      child: Wrap(
        spacing: MamsSpace.lg,
        runSpacing: MamsSpace.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: MamsSpace.lg,
            runSpacing: MamsSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: MamsText.body(
                      size: 12,
                      weight: FontWeight.w400,
                      color: MamsColors.sidebarText.withValues(alpha: 0.7),
                    ),
                  ),
                  Text(
                    value,
                    style: MamsText.display(
                      size: 24,
                      color: MamsColors.sidebarStrong,
                    ),
                  ),
                ],
              ),
              StatusPill.fromText(status, onDark: true),
            ],
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Outlined button on the dark hero card ("Check out").
class _OutlineInkButton extends StatelessWidget {
  const _OutlineInkButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style:
          OutlinedButton.styleFrom(
            foregroundColor: MamsColors.sidebarText,
            disabledForegroundColor: MamsColors.sidebarText.withValues(
              alpha: 0.4,
            ),
            side: const BorderSide(color: MamsColors.sidebarBorder),
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: MamsSpace.lg),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MamsRadius.control),
            ),
            textStyle: MamsText.body(weight: FontWeight.w600),
          ).copyWith(
            overlayColor: WidgetStatePropertyAll(
              MamsColors.sidebar.withValues(alpha: 0.6),
            ),
          ),
      child: loading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: MamsColors.sidebarGold,
              ),
            )
          : Text(label),
    );
  }
}
