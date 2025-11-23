# CueStick TODO / Progress

_Last updated: 2025-11-22 (post circle center visualization & anchor integration)_

## Completed
- Project skeleton & SwiftUI app scaffolding (`CueStickApp.swift`, `ContentView.swift`)
- Central constants (`Constants.swift`)
- Mock camera & inference services (`CameraService.swift`, `ModelInferenceService.swift`)
- Real camera integration (AVCaptureSession) with pixel buffer preview
- YOLOv8n COCO Core ML model export & integration (`YOLOv8n_COCO.mlpackage`)
- Vision-based sports ball inference with fallback (`YoloSportsBallInferenceService.swift`)
- Preprocess pipeline stub (`PreprocessPipeline.swift`)
- Heuristic filters with real pixel sampling (Lab/HSV/chroma) (`HeuristicFilters.swift`)
- EMA smoothing filter (`EMAFilter.swift`) + UI (raw vs smoothed center)
- Lock state machine (`LockStateMachine.swift`)
- ARKit anchor placement trigger on lock (`ARCameraService.swift` + view model integration)
- Crosshair overlay (smoothed/circle precedence)
- Circle center estimator & visualization (`CircleDetection.swift` upgraded)
- Heuristic relabel logic (sports ball fallback → `heuristicBall` after streak)
- Circle center + radius + coverage debugging structure
- Color issue fix (custom magenta instead of `Color.magenta`)
- General compile & binding fixes

## Remaining / Next Up
1. Performance fallback resolution (dynamic downscale if avg inferenceMs > budget)
2. Lock status UI overlay (stability progress bar / lock ticker)
3. Anchor calibration view (plane confirmation + offset tweak)
4. Session stats summary (frames, avg latency, lock time, fallback & relabel counts)
5. Privacy notice & settings (on-device assurance, debug toggle)
6. Spoof / false positive mitigation (displacement spike & color anomaly rejection)
7. Release readiness checklist & minimal QA script
8. Circle algorithm refinement (Sobel/Canny, sub-pixel center, symmetry score) — optional enhancement
9. Use circle center for anchor placement (currently bbox center) — optional improvement
10. Settings panel for heuristic thresholds (if tuning required)

## Suggested Implementation Order (current stage)
1. Performance fallback logic
2. Lock status UI overlay
3. Session stats summary
4. Spoof mitigation heuristics
5. Anchor calibration view
6. Privacy notice & settings panel
7. Release checklist / QA
8. Circle & anchor refinement tasks (optional polish)

## Key Parameters (from `Constants.swift`)
- inferenceTimeBudgetMs = 10 ms target
- fallbackTriggerConsecutive = 5 frames
- lockStableFramesTarget = 10 frames
- circleCoverageThreshold = 0.70
- emaAlpha = 0.4

## Notes
- Heuristics now real but thresholds static; dynamic tuning may be needed in varied lighting.
- Lock state machine active; anchor placement fires on first lock (consider using refined circle center for anchor).
- Fallback detection frequently relabeled to `heuristicBall` when YOLO misses sports ball class.
- Circle fit is algebraic (fast) but edge gathering primitive; could improve with Sobel + non-max suppression.
- Thresholds and performance budget should be surfaced in a future settings panel.

## Acceptance Goals (remaining features)
- Performance fallback reduces avg inference time below 10 ms within 2 adjustment cycles.
- Lock overlay displays progress toward stability (0..target) with < 1 frame latency.
- Session stats panel renders after > 60 frames with accurate rolling averages.
- Spoof mitigation prevents false lock on > 80% of simulated jump/cut events.
- Calibration flow sets plane anchor offset within ±1 cm of measured table height.
- Release checklist validated on a real device under indoor lighting.

---
End of TODO.