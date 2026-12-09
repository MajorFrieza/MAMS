import 'dart:js_interop';

@JS('mamsFace.preload')
external JSPromise<JSBoolean> _preload();

@JS('mamsFace.count')
external JSPromise<JSNumber> _count(JSString url);

/// Starts loading the browser face detector (defined in web/index.html), so
/// the first scan doesn't wait for the download.
Future<void> preloadWebFaceDetector() async {
  await _preload().toDart;
}

/// Number of faces in the picture at [url] (the blob URL the camera returns).
Future<int> countFacesInWebImage(String url) async {
  final n = await _count(url.toJS).toDart;
  return n.toDartInt;
}
