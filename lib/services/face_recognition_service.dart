import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'web_face_detector_stub.dart'
    if (dart.library.js_interop) 'web_face_detector_web.dart';

/// Face detection for check-in: ML Kit in the Android app, Google MediaPipe in
/// the browser (see web/index.html).
///
/// This checks that a face is in the picture. It does not recognise whose
/// face it is.
class FaceRecognitionService {
  FaceRecognitionService() {
    if (!kIsWeb) {
      _faceDetector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.fast,
          enableClassification: true,
        ),
      );
    }
  }

  FaceDetector? _faceDetector;

  /// Starts loading the browser's detector in the background. Safe to call
  /// any time; failures are ignored here and reported when the scan opens.
  static void warmUp() {
    if (kIsWeb) preloadWebFaceDetector().catchError((_) {});
  }

  /// Loads the detector. In the browser this downloads it the first time
  /// (cached afterwards) and throws if that fails, e.g. with no internet.
  Future<void> prepare() async {
    if (kIsWeb) await preloadWebFaceDetector();
  }

  /// [imagePath] is a file path on the phone, or the camera's blob URL in the
  /// browser. Throws if the detector itself fails, so the scan can tell a
  /// broken detector from a picture without a face.
  Future<bool> isFaceDetected(String imagePath) async {
    if (kIsWeb) return await countFacesInWebImage(imagePath) > 0;
    if (!File(imagePath).existsSync()) return false;
    final faces = await _faceDetector!.processImage(
      InputImage.fromFilePath(imagePath),
    );
    return faces.isNotEmpty;
  }

  Future<void> dispose() async {
    await _faceDetector?.close();
  }
}
