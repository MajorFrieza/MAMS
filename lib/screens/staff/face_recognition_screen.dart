import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/face_recognition_service.dart';
import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../services/language.dart';
import '../../services/location_service.dart';
import '../../services/session.dart';
import '../../services/working_hours.dart';
import '../../utils/formatters.dart';
import '../../widgets/ui/ui.dart';

class FaceRecognitionScreen extends StatefulWidget {
  final String attendanceType; // 'checkIn' or 'checkOut'
  final String location;

  const FaceRecognitionScreen({
    super.key,
    required this.attendanceType,
    required this.location,
  });

  @override
  State<FaceRecognitionScreen> createState() => _FaceRecognitionScreenState();
}

class _FaceRecognitionScreenState extends State<FaceRecognitionScreen> {
  // Null until the camera is set up (stays null if it can't open).
  CameraController? _cameraController;
  Future<void> _initializeControllerFuture = Future.value();
  final FaceRecognitionService _faceRecognitionService =
      FaceRecognitionService();
  final AttendanceDatabase _database = AttendanceDatabase();

  bool _isProcessing = false;
  bool _faceDetected = false;
  bool _processingComplete = false;
  bool _isSuccess = false;
  bool _saveFailed = false;
  bool _isDisposed = false;
  bool _isCapturing = false; // Prevent concurrent camera captures

  /// The browser downloads its face detector the first time (cached after),
  /// so the camera shows first and scanning starts once this is true.
  bool _detectorReady = !kIsWeb;

  /// Why the scan can't run on this phone right now, shown instead of the
  /// camera. Null while everything works.
  String? _problem;

  /// The problem is a camera permission the phone's Settings can fix.
  bool _permissionProblem = false;

  /// How many times the scan has failed to start. After a failed retry, staff
  /// can check in without a face scan so they are never stuck.
  int _failures = 0;

  /// Detector errors in a row; a few mean it doesn't work on this phone.
  int _scanErrors = 0;
  static const _maxScanErrors = 4;

  /// When scanning started without finding a face, for the lighting tip.
  DateTime? _lookingSince;
  bool _showTip = false;

  /// Saving without a face scan, after the staff member chose to.
  bool _skipping = false;

  /// The picture the face was found in, saved with the record.
  String? _facePicture;

  @override
  void initState() {
    super.initState();
    _initializeControllerFuture = _initializeCamera();
  }

  void _fail(String message, {bool permission = false}) {
    if (!mounted) return;
    setState(() {
      _problem = message;
      _permissionProblem = permission;
      _failures++;
    });
  }

  Future<void> _initializeCamera() async {
    // Load the browser's face detector while the camera starts.
    final detectorReady = _faceRecognitionService.prepare();
    try {
      // The browser asks for the camera itself when it opens.
      final status = kIsWeb
          ? PermissionStatus.granted
          : await Permission.camera.request();
      if (!status.isGranted) {
        _fail(
          tr(
            'MAMS needs your camera to check you in. Allow camera access in Settings, then try again.',
          ),
          permission: true,
        );
        return;
      }
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      _cameraController = controller;

      _initializeControllerFuture = controller.initialize();
      if (mounted) setState(() {}); // Show the camera while the detector loads.
      await _initializeControllerFuture;
    } catch (e) {
      _fail(
        kIsWeb
            ? tr(
                'Could not open the camera. Allow camera access for this site in your browser, then try again.',
              )
            : tr(
                'Could not open the camera. Close other apps using it, then try again.',
              ),
      );
      return;
    }

    try {
      await detectorReady;
    } catch (_) {
      _fail(
        tr(
          'Could not load the face scan. Check your internet connection, then try again.',
        ),
      );
      return;
    }

    if (mounted) {
      setState(() => _detectorReady = true);
      _lookingSince = DateTime.now();
      _monitorFaceDetection();
    }
  }

  void _monitorFaceDetection() {
    if (_isDisposed) return;
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (_isDisposed || _problem != null) return;

      final controller = _cameraController;
      if (controller == null) return;
      if (!controller.value.isInitialized) {
        _monitorFaceDetection();
        return;
      }

      // Skip if a capture is already in progress
      if (_isCapturing) {
        if (!_processingComplete) _monitorFaceDetection();
        return;
      }

      try {
        _isCapturing = true;
        final image = await controller.takePicture();
        _isCapturing = false;

        final faceDetected = await _faceRecognitionService.isFaceDetected(
          image.path,
        );
        _scanErrors = 0;
        if (faceDetected) _facePicture = image.path;

        if (mounted) {
          final looking = _lookingSince;
          setState(() {
            _faceDetected = faceDetected;
            _showTip =
                !faceDetected &&
                looking != null &&
                DateTime.now().difference(looking) >
                    const Duration(seconds: 15);
          });
          // Like the design: no confirm button, the scan finishes by itself
          // as soon as a face is in the frame.
          if (faceDetected && !_isProcessing && !_processingComplete) {
            _save(skipped: false);
            return;
          }
        }
      } catch (e) {
        _isCapturing = false;
        if (++_scanErrors >= _maxScanErrors) {
          _fail(tr('The face scan isn\'t working on this phone right now.'));
          return;
        }
      }
      if (!_processingComplete && !_isDisposed) _monitorFaceDetection();
    });
  }

  /// Saves today's check-in or check-out: after a face is found, or without a
  /// scan when [skipped] (tagged for the admin).
  Future<void> _save({required bool skipped}) async {
    if (_isProcessing) return;
    setState(() {
      _isProcessing = true;
      _processingComplete = true; // stop monitoring further captures
      _saveFailed = false;
      _skipping = skipped;
      if (skipped) _problem = null;
    });

    try {
      // In the browser the picture is a temporary blob URL; record where the
      // check-in came from instead.
      final facePath = skipped
          ? 'not-checked'
          : (kIsWeb ? 'web' : (_facePicture ?? 'scanned'));

      final nowTz = malaysiaNow(); // office hours are Malaysian time
      final hour12 = nowTz.hour % 12 == 0 ? 12 : nowTz.hour % 12;
      final timeString =
          "${hour12.toString().padLeft(2, '0')}:${nowTz.minute.toString().padLeft(2, '0')} ${nowTz.hour >= 12 ? 'PM' : 'AM'}";

      // Midnight in device-local time (matches queries in AttendanceDatabase)
      final nowLocal = DateTime.now().toLocal();
      final dateAtMidnight = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day,
      ).toUtc();

      // Store both coordinates and a readable address when possible.
      // The office range check just read the location; reuse it. The demo
      // has no range check, so it doesn't ask for the location at all.
      final pos = Session.isDemo
          ? null
          : await LocationService.instance.getCurrentPosition(
              maxAge: LocationService.reuseFor,
            );
      String? coords;
      String? addr;
      if (pos != null) {
        coords =
            '${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}';
        addr = await LocationService.instance.getAddressFromPosition(pos);
      }

      final record = AttendanceRecord.afterScan(
        existing: await _database.getTodayAttendance(),
        isCheckIn: _isCheckIn,
        date: dateAtMidnight,
        time: timeString,
        status: _isCheckIn
            ? WorkingHours.determineStatus(
                checkInTime: nowTz,
                weekday: nowTz.weekday,
              )
            : 'Present',
        facePath: facePath,
        faceSkipped: skipped,
        coords: coords,
        address: addr ?? widget.location,
      );
      await _database.insertAttendance(record, isCheckIn: _isCheckIn);

      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _isSuccess = true;
      });

      // Close by itself after 2 seconds
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) Navigator.pop(context, true);
      });
    } catch (e) {
      _isCapturing = false;
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _processingComplete = false;
        _faceDetected = false;
        _saveFailed = true;
      });
      // The server refuses a check-in for another day than today, which
      // happens when the phone's date or time is wrong. Trying again won't
      // help, so say what to fix.
      final refused =
          (e is FirebaseException && e.code == 'permission-denied') ||
          e is StateError;
      if (refused) {
        _fail(
          _isCheckIn
              ? tr(
                  'This check-in could not be saved. '
                  "Make sure your phone's date and time are set automatically, then "
                  'try again. If it keeps happening, ask your admin to record it.',
                )
              : tr(
                  'This check-out could not be saved. '
                  "Make sure your phone's date and time are set automatically, then "
                  'try again. If it keeps happening, ask your admin to record it.',
                ),
        );
      } else if (skipped) {
        _fail(
          tr('Could not save. Check your internet connection, then try again.'),
        );
      } else {
        _monitorFaceDetection(); // try again with the next face found
      }
    }
  }

  void _retryCamera() {
    _cameraController?.dispose();
    _cameraController = null;
    setState(() {
      _problem = null;
      _scanErrors = 0;
      _showTip = false;
      _initializeControllerFuture = _initializeCamera();
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _cameraController?.dispose();
    _faceRecognitionService.dispose();
    super.dispose();
  }

  bool get _isCheckIn => widget.attendanceType == 'checkIn';

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isProcessing,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // Dimmed, blurred page behind the scan card.
            Positioned.fill(
              child: GestureDetector(
                onTap: _isProcessing ? null : () => Navigator.pop(context),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: ColoredBox(
                    color: MamsColors.sidebar.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(MamsSpace.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 384),
                    child: InkSurface(
                      radius: MamsRadius.hero,
                      padding: const EdgeInsets.all(MamsSpace.xxl),
                      child: _problem != null ? _problemView() : _scanView(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _closeButton() {
    return Align(
      alignment: Alignment.centerRight,
      child: IconButton(
        tooltip: tr('Cancel scan'),
        onPressed: _isProcessing ? null : () => Navigator.pop(context),
        icon: const Icon(LucideIcons.x, size: 16),
        color: MamsColors.sidebarText,
        style: IconButton.styleFrom(
          minimumSize: const Size(32, 32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(MamsRadius.chip),
          ),
        ),
      ),
    );
  }

  /// Shown when the scan can't run: one obvious "Try again", and after a
  /// failed retry, a way to check in anyway.
  Widget _problemView() {
    final muted = MamsColors.sidebarText.withValues(alpha: 0.7);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _closeButton(),
        const Icon(
          LucideIcons.cameraOff,
          size: 40,
          color: MamsColors.sidebarGold,
        ),
        const SizedBox(height: MamsSpace.lg),
        Text(
          _problem!,
          textAlign: TextAlign.center,
          style: MamsText.body(
            size: 14,
            weight: FontWeight.w400,
            color: MamsColors.sidebarText,
          ),
        ),
        const SizedBox(height: MamsSpace.xxl),
        GoldButton(
          label: tr('Try again'),
          icon: LucideIcons.rotateCw,
          expand: true,
          onPressed: _retryCamera,
        ),
        if (_permissionProblem && !kIsWeb)
          TextButton(
            onPressed: () => openAppSettings(),
            style: TextButton.styleFrom(
              foregroundColor: MamsColors.sidebarGold,
            ),
            child: Text(tr('Open settings')),
          ),
        if (_failures >= 2) ...[
          const SizedBox(height: MamsSpace.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => _save(skipped: true),
              style: OutlinedButton.styleFrom(
                foregroundColor: MamsColors.sidebarStrong,
                side: const BorderSide(color: MamsColors.sidebarBorder),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                _isCheckIn
                    ? tr('Check in without face scan')
                    : tr('Check out without face scan'),
              ),
            ),
          ),
          const SizedBox(height: MamsSpace.sm),
          Text(
            _isCheckIn
                ? tr('Your admin will see that this check-in had no face scan.')
                : tr(
                    'Your admin will see that this check-out had no face scan.',
                  ),
            textAlign: TextAlign.center,
            style: MamsText.body(
              size: 12,
              weight: FontWeight.w400,
              color: muted,
            ),
          ),
        ],
      ],
    );
  }

  Widget _scanView() {
    final String title;
    final String subtitle;
    if (_isSuccess) {
      title = _isCheckIn ? tr('Checked in') : tr('Checked out');
      subtitle = _isCheckIn
          ? tr('Have a good day at work.')
          : tr('See you tomorrow!');
    } else if (_isProcessing) {
      title = _skipping ? tr('Saving…') : tr('Face found');
      subtitle = _isCheckIn
          ? tr('Saving your check-in…')
          : tr('Saving your check-out…');
    } else if (_saveFailed) {
      title = tr('Could not save');
      subtitle = tr(
        'Hold still, we\'ll try again. Check your internet connection.',
      );
    } else if (!_detectorReady) {
      title = tr('Getting ready…');
      subtitle = tr(
        'Loading the face scan. The first time can take a few seconds.',
      );
    } else if (_showTip) {
      title = tr('Looking for your face…');
      subtitle = tr(
        'Face a light, hold the phone at eye level and fill the frame with your face.',
      );
    } else {
      title = _faceDetected ? tr('Face found') : tr('Looking for your face…');
      subtitle = tr('Hold still and look at the camera.');
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _closeButton(),
        const SizedBox(height: MamsSpace.sm),
        _cameraFrame(),
        const SizedBox(height: MamsSpace.xxl),
        Text(
          title,
          textAlign: TextAlign.center,
          style: MamsText.display(
            size: 18,
            weight: FontWeight.w600,
            color: MamsColors.sidebarStrong,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: MamsText.body(
            weight: FontWeight.w400,
            color: MamsColors.sidebarText.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  /// 224px square with rounded corners, gold border, corner brackets and the
  /// sweeping scan line over the live camera.
  Widget _cameraFrame() {
    final borderColor = _isSuccess
        ? MamsColors.success
        : MamsColors.sidebarGold.withValues(alpha: _faceDetected ? 1 : 0.6);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: 224,
      height: 224,
      decoration: BoxDecoration(
        color: MamsColors.sidebar,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: borderColor, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          final controller = _cameraController;
          final ready =
              snapshot.connectionState == ConnectionState.done &&
              controller != null &&
              controller.value.isInitialized;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (ready && kIsWeb)
                // The browser's video already fills and mirrors itself.
                SizedBox.expand(child: controller.buildPreview())
              else if (ready)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.previewSize?.height ?? 300,
                    height: controller.value.previewSize?.width ?? 400,
                    child: CameraPreview(controller),
                  ),
                )
              else
                Icon(
                  LucideIcons.scanFace,
                  size: 112,
                  color: MamsColors.sidebarGold.withValues(alpha: 0.4),
                ),
              if (!_isSuccess) const _ScanLine(),
              for (final corner in const [
                Alignment.topLeft,
                Alignment.topRight,
                Alignment.bottomLeft,
                Alignment.bottomRight,
              ])
                Align(
                  alignment: corner,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _Bracket(corner: corner),
                  ),
                ),
              if (_isSuccess)
                ColoredBox(
                  color: MamsColors.sidebar.withValues(alpha: 0.7),
                  child: Center(
                    child: Icon(
                      LucideIcons.circleCheck,
                      size: 72,
                      color: MamsColors.success,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One gold corner bracket of the scan frame.
class _Bracket extends StatelessWidget {
  const _Bracket({required this.corner});

  final Alignment corner;

  @override
  Widget build(BuildContext context) {
    const side = BorderSide(color: MamsColors.sidebarGold, width: 2);
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        border: Border(
          top: corner.y < 0 ? side : BorderSide.none,
          bottom: corner.y > 0 ? side : BorderSide.none,
          left: corner.x < 0 ? side : BorderSide.none,
          right: corner.x > 0 ? side : BorderSide.none,
        ),
      ),
    );
  }
}

/// Gold line sweeping from 8% to 88% of the frame height and back (2.4s loop).
class _ScanLine extends StatefulWidget {
  const _ScanLine();

  @override
  State<_ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<_ScanLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeInOut,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) => Align(
          alignment: Alignment(0, -1 + 2 * (0.08 + 0.80 * _t.value)),
          child: Container(
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: MamsSpace.lg),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  MamsColors.sidebarGold.withValues(alpha: 0),
                  MamsColors.sidebarGold,
                  MamsColors.sidebarGold.withValues(alpha: 0),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: MamsColors.sidebarGold.withValues(alpha: 0.6),
                  blurRadius: 12,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
