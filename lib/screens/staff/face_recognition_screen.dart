import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/face_recognition_service.dart';
import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../services/location_service.dart';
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
  // Null until the camera is set up (stays null if permission is denied).
  CameraController? _cameraController;
  String? _cameraError;
  Future<void> _initializeControllerFuture = Future.value();
  final FaceRecognitionService _faceRecognitionService =
      FaceRecognitionService();
  final AttendanceDatabase _database = AttendanceDatabase();

  bool _isProcessing = false;
  String _statusMessage = 'Position your face in the frame';
  bool _faceDetected = false;
  bool _processingComplete = false;
  bool _isSuccess = false;
  bool _isDisposed = false;
  bool _isCapturing = false; // Prevent concurrent camera captures

  @override
  void initState() {
    super.initState();
    _initializeControllerFuture = _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      // Request camera permission at runtime
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) {
          setState(() => _cameraError =
              'Camera permission is required to check in. Allow camera access in Settings and try again.');
        }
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

      if (mounted) {
        setState(() {});
        // Start monitoring for faces
        _monitorFaceDetection();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = 'Could not access the camera.');
      }
    }
  }

  void _monitorFaceDetection() {
    if (_isDisposed) return;
    Future.delayed(Duration(milliseconds: 500), () async {
      if (_isDisposed) return;

      final controller = _cameraController;
      if (controller == null) return;
      if (!controller.value.isInitialized) {
        _monitorFaceDetection();
        return;
      }

      // Skip if a capture is already in progress
      if (_isCapturing) {
        if (!_processingComplete) {
          _monitorFaceDetection();
        }
        return;
      }

      try {
        _isCapturing = true;
        final image = await controller.takePicture();
        _isCapturing = false;

        final faceDetected = await _faceRecognitionService.isFaceDetected(
          image.path,
        );

        if (mounted) {
          setState(() {
            _faceDetected = faceDetected;
            _statusMessage = faceDetected
                ? 'Face detected.'
                : 'Position your face in the frame';
          });
          // Like the design: no confirm button, the scan finishes by itself
          // as soon as a face is in the frame.
          if (faceDetected && !_isProcessing && !_processingComplete) {
            _processFaceRecognition();
            return;
          }
        }

        // Continue monitoring
        if (!_processingComplete) {
          _monitorFaceDetection();
        }
      } catch (e) {
        _isCapturing = false;
        if (!_processingComplete && !_isDisposed) {
          _monitorFaceDetection();
        }
      }
    });
  }

  Future<void> _processFaceRecognition() async {
    if (_isProcessing || !_faceDetected) return;

    setState(() {
      _isProcessing = true;
      _processingComplete = true; // stop monitoring further captures
      _statusMessage = 'Saving your attendance...';
    });

    try {
      // Wait for any in-flight capture to finish
      while (_isCapturing) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      _isCapturing = true;

      final image = await _cameraController!.takePicture();
      _isCapturing = false;

      // Get current time
      final nowTz = malaysiaNow();
      final hour12 = nowTz.hour % 12 == 0 ? 12 : nowTz.hour % 12;
      final suffix = nowTz.hour >= 12 ? 'PM' : 'AM';
      final timeString =
          "${hour12.toString().padLeft(2, '0')}:${nowTz.minute.toString().padLeft(2, '0')} $suffix";

      // Normalize date to midnight using device-local time (matches queries in AttendanceDatabase)
      final nowLocal = DateTime.now().toLocal();
      final dateAtMidnight = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day,
      ).toUtc();

      // Create or update attendance record
      // Fetch position and address when possible to store both coords and readable address
      final pos = await LocationService.instance.getCurrentPosition();
      String? coords;
      String? addr;
      if (pos != null) {
        coords =
            '${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}';
        addr = await LocationService.instance.getAddressFromPosition(pos);
      }

      var todayAttendance = await _database.getTodayAttendance();

      // Determine status based on check-in time and working hours
      String status = 'Present';
      if (widget.attendanceType == 'checkIn') {
        final now = malaysiaNow(); // office hours are Malaysian time
        status = WorkingHours.determineStatus(
          checkInTime: now,
          weekday: now.weekday,
        );
      }

      if (todayAttendance == null) {
        // New record
        todayAttendance = AttendanceRecord(
          date: dateAtMidnight,
          checkInTime: widget.attendanceType == 'checkIn' ? timeString : null,
          checkOutTime: widget.attendanceType == 'checkOut' ? timeString : null,
          status: status,
          faceImagePath: image.path,
          locationCoords: coords,
          locationAddress: addr ?? widget.location,
        );
      } else {
        // Update existing record
        if (widget.attendanceType == 'checkIn') {
          todayAttendance = AttendanceRecord(
            id: todayAttendance.id,
            date: todayAttendance.date,
            checkInTime: timeString,
            checkOutTime: null,
            status: todayAttendance.status,
            faceImagePath: image.path,
            locationCoords: coords ?? todayAttendance.locationCoords,
            locationAddress: addr ?? widget.location,
          );
        } else {
          todayAttendance = AttendanceRecord(
            id: todayAttendance.id,
            date: todayAttendance.date,
            checkInTime: todayAttendance.checkInTime,
            checkOutTime: timeString,
            status: todayAttendance.status,
            faceImagePath: image.path,
            locationCoords: coords ?? todayAttendance.locationCoords,
            locationAddress: addr ?? widget.location,
          );
        }
      }

      // Save to database
      await _database.insertAttendance(todayAttendance);

      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _processingComplete = true;
        _isSuccess = true;
        _statusMessage =
            '${widget.attendanceType == 'checkIn' ? 'Check In' : 'Check Out'} Successful!';
      });

      // Auto close after 2 seconds
      Future.delayed(Duration(seconds: 2), () {
        if (mounted) {
          Navigator.pop(context, true);
        }
      });
    } catch (e) {
      _isCapturing = false;
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _processingComplete = false; // show the buttons again so they can retry
        _faceDetected = false;
        _statusMessage = 'Could not save. Please try again. ($e)';
      });
      _monitorFaceDetection();
    }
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
                  child: ColoredBox(color: MamsColors.sidebar.withValues(alpha: 0.8)),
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
                      child: _cameraError != null ? _errorView() : _scanView(),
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
        tooltip: 'Cancel scan',
        onPressed: _isProcessing ? null : () => Navigator.pop(context),
        icon: const Icon(LucideIcons.x, size: 16),
        color: MamsColors.sidebarText,
        style: IconButton.styleFrom(
          minimumSize: const Size(32, 32),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MamsRadius.chip)),
        ),
      ),
    );
  }

  Widget _errorView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _closeButton(),
        const Icon(LucideIcons.cameraOff, size: 40, color: MamsColors.sidebarGold),
        const SizedBox(height: MamsSpace.lg),
        Text(
          _cameraError!,
          textAlign: TextAlign.center,
          style: MamsText.body(size: 14, weight: FontWeight.w400, color: MamsColors.sidebarText),
        ),
        const SizedBox(height: MamsSpace.xxl),
        GoldButton(
          label: 'Open settings',
          icon: LucideIcons.settings,
          expand: true,
          onPressed: () => openAppSettings(),
        ),
      ],
    );
  }

  Widget _scanView() {
    final String title;
    final String subtitle;
    if (_isSuccess) {
      title = _isCheckIn ? 'Checked in' : 'Checked out';
      subtitle = _isCheckIn ? 'Have a good day at work.' : 'See you tomorrow!';
    } else if (_isProcessing) {
      title = 'Scanning your face…';
      subtitle = 'Saving your ${_isCheckIn ? 'check-in' : 'check-out'}…';
    } else if (_statusMessage.startsWith('Could not save')) {
      title = 'Could not save';
      subtitle = 'Hold still, we\'ll try again. Check your internet connection.';
    } else {
      title = _faceDetected ? 'Scanning your face…' : 'Looking for your face…';
      subtitle = 'Hold still and look at the camera.';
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
          style: MamsText.display(size: 18, weight: FontWeight.w600, color: MamsColors.sidebarStrong),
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
          final ready = snapshot.connectionState == ConnectionState.done &&
              controller != null &&
              controller.value.isInitialized;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (ready)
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
                  child: const Center(
                    child: Icon(LucideIcons.circleCheck, size: 72, color: MamsColors.success),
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

class _ScanLineState extends State<_ScanLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeInOut);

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
                BoxShadow(color: MamsColors.sidebarGold.withValues(alpha: 0.6), blurRadius: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
