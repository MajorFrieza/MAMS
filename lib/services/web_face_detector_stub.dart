/// Phone builds use ML Kit instead; these are only called on the web.
Future<void> preloadWebFaceDetector() async {}

Future<int> countFacesInWebImage(String url) async => throw UnsupportedError(
  'Browser face detection is only available on the web.',
);
