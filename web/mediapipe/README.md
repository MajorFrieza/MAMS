# MediaPipe face detection (browser check-in)

Served with the web app so check-in doesn't depend on a third-party CDN.

- `vision_bundle.mjs`, `wasm/`: MediaPipe Tasks Vision 0.10.14
  (npm `@mediapipe/tasks-vision`), Apache License 2.0, by Google. `wasm/`
  has two builds of the engine: MediaPipe picks `vision_wasm_internal` on
  current browsers and `vision_wasm_nosimd_internal` on older ones (for
  example iOS before 16.4). Each browser downloads only the one it needs.
- `blaze_face_short_range.tflite`: MediaPipe BlazeFace short-range face
  detector model (float16, version 1), Apache License 2.0, by Google.

Source: https://github.com/google-ai-edge/mediapipe. Used by the script in
`web/index.html`.
