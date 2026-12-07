import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../services/face_recognition_service.dart';
import '../../models/attendance_record.dart';
import '../../services/attendance_database.dart';
import '../../services/location_service.dart';
import '../../services/working_hours.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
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
  static bool _tzInitialized = false;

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
    if (!_tzInitialized) {
      tzdata.initializeTimeZones();
      _tzInitialized = true;
    }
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
                ? 'Face detected. Tap confirm.'
                : 'Position your face in the frame';
          });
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
      final myt = tz.getLocation('Asia/Kuala_Lumpur');
      final nowTz = tz.TZDateTime.now(myt);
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
        final now = DateTime.now();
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
    return Scaffold(
      backgroundColor: MamsColors.sidebar,
      appBar: AppBar(
        backgroundColor: MamsColors.sidebar,
        foregroundColor: MamsColors.sidebarStrong,
        shape: const Border(bottom: BorderSide(color: MamsColors.sidebarBorder)),
        titleTextStyle: MamsText.display(size: 18, weight: FontWeight.w600, color: MamsColors.sidebarStrong),
        title: Text(_isCheckIn ? 'Check in' : 'Check out'),
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: CircuitGrid(opacity: 0.25)),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: _cameraError != null ? _errorView() : _scanView(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorView() {
    return Padding(
      padding: const EdgeInsets.all(MamsSpace.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.cameraOff, size: 40, color: MamsColors.sidebarGold),
          const SizedBox(height: MamsSpace.lg),
          Text(
            _cameraError!,
            textAlign: TextAlign.center,
            style: MamsText.body(size: 15, color: MamsColors.sidebarStrong),
          ),
          const SizedBox(height: MamsSpace.xxl),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkOutlineButton(label: 'Back', onPressed: () => Navigator.pop(context)),
              const SizedBox(width: MamsSpace.md),
              GoldButton(
                label: 'Open settings',
                icon: LucideIcons.settings,
                onPressed: () => openAppSettings(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scanView() {
    return ListView(
      padding: const EdgeInsets.all(MamsSpace.xl),
      children: [
        Text(
          'LOOK AT THE CAMERA',
          textAlign: TextAlign.center,
          style: MamsText.overline(),
        ),
        const SizedBox(height: MamsSpace.lg),
        _cameraFrame(),
        const SizedBox(height: MamsSpace.xl),
        _statusLine(),
        const SizedBox(height: MamsSpace.xxl),
        if (!_processingComplete || _isProcessing)
          Row(
            children: [
              Expanded(
                child: InkOutlineButton(
                  label: 'Cancel',
                  onPressed: _isProcessing ? null : () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: MamsSpace.md),
              Expanded(
                flex: 2,
                child: GoldButton(
                  label: _isCheckIn ? 'Confirm check in' : 'Confirm check out',
                  icon: LucideIcons.scanFace,
                  loading: _isProcessing,
                  expand: true,
                  onPressed: _faceDetected && !_isProcessing ? _processFaceRecognition : null,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _cameraFrame() {
    final borderColor = _isSuccess
        ? MamsColors.success
        : (_faceDetected ? MamsColors.sidebarGold : MamsColors.sidebarBorder);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MamsRadius.hero + 4),
        border: Border.all(color: borderColor, width: 2),
        boxShadow: _faceDetected ? MamsShadows.gold : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(MamsRadius.hero),
        child: AspectRatio(
          aspectRatio: 3 / 4,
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
                  const ColoredBox(color: MamsColors.ink),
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
                    const Center(child: CircularProgressIndicator()),
                  if (ready && !_processingComplete) const _ScanLine(),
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
        ),
      ),
    );
  }

  Widget _statusLine() {
    final IconData icon;
    final Color color;
    if (_isSuccess) {
      icon = LucideIcons.circleCheck;
      color = MamsColors.success;
    } else if (_faceDetected) {
      icon = LucideIcons.scanFace;
      color = MamsColors.sidebarGold;
    } else {
      icon = LucideIcons.user;
      color = MamsColors.sidebarText;
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: MamsSpace.sm),
        Flexible(
          child: Text(
            _statusMessage,
            textAlign: TextAlign.center,
            style: MamsText.body(size: 15, weight: FontWeight.w600, color: MamsColors.sidebarStrong),
          ),
        ),
      ],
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
