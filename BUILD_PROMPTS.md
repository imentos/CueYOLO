# CueStick Build Prompts Library

The following prompts are self-contained. Each includes context, goals, requirements, acceptance criteria, and tests. They do not reference each other. Use them sequentially for incremental, test-first development.

---
## Prompt 1: Project Skeleton
```text
Context: Build an iOS SwiftUI project named CueStick. Goal: Create minimal app scaffold with App entry, ContentView, and a placeholder detection status label.
Requirements:
- SwiftUI App entry point
- ContentView with Text("CueStick Ready") centered
- Organize folders: Services/, Domain/, UI/, Utilities/
- Include a README section stub in code comments listing upcoming modules
Acceptance:
- Project compiles
- Runs showing the placeholder text
Tests:
- Basic UI snapshot or XCTAssertNotNil(ContentView())
Produce full Swift source; do NOT reference other prompts.
```

## Prompt 2: Constants & Config
```text
Context: Add a central configuration file.
Goal: Create Constants.swift containing numeric and string keys used later.
Include:
- inferenceTimeBudgetMs = 10
- fallbackTriggerConsecutive = 5
- lockStableFramesTarget = 10
- circleCoverageThreshold = 0.70
- emaAlpha = 0.4
Acceptance:
- Constants accessible globally
Tests:
- Unit test reading constants values
```

## Prompt 3: Camera Service Interface (Mock First)
```text
Context: Introduce camera abstraction before real capture.
Goal: Define CameraService protocol with start(), stop(), delegate for frames, and a MockCameraService generating dummy frames (struct FrameContext with timestamp).
Acceptance:
- Mock can emit at ~30 FPS using Timer
Tests:
- Verify delegate receives ≥5 frames in 200 ms
```

## Prompt 4: Real Camera Integration
```text
Context: Replace mock with real AVCaptureSession (720p).
Goal: Implement RealCameraService using AVFoundation; configure 1280x720; convert CMSampleBuffer to FrameContext.
Acceptance:
- Start/stop works without crash
Tests:
- Integration test ensures frames arrive; frame dimensions match 1280x720
```

## Prompt 5: Preprocessing Pipeline Structure
```text
Context: Set up modular preprocessing.
Goal: Create PreprocessPipeline with steps: colorNormalize(), applyCLAHE(), generateGlareMask(), gammaCorrect().
Acceptance:
- Pipeline processes a mock pixel buffer without errors
Tests:
- Each step returns non-nil buffer; glare mask metadata flag exists
```

## Prompt 6: Color Normalization Utility
```text
Context: Implement color normalization.
Goal: Add ColorNormalizer utility adjusting RGB channels to average luminance baseline.
Acceptance:
- Output average luminance within 5% of target
Tests:
- Feed synthetic dark image; assert luminance increased; bright image decreased minimally
```

## Prompt 7: CLAHE Utility
```text
Context: Contrast enhancement for uneven lighting.
Goal: Implement CLAHE using vImage or simple tile-based approach.
Acceptance:
- Contrast improved (std dev of luminance increases)
Tests:
- Synthetic low-contrast image std-dev before < after
```

## Prompt 8: Glare Mask Processor
```text
Context: Detect specular glare areas.
Goal: Implement GlareMaskProcessor building binary mask from high luminance & low saturation pixels; output coverage ratio.
Acceptance:
- For test image with bright patch, mask coverage > threshold
Tests:
- Synthetic image with white square on blue background yields mask coverage within expected range
```

## Prompt 9: Gamma Correction Utility
```text
Context: Adjust shadow regions.
Goal: Implement GammaCorrection applying gamma=0.9 if average luminance below threshold.
Acceptance:
- Dark image average luminance increases; bright remains similar
Tests:
- Compare pre/post gamma mean values
```

## Prompt 10: Model Inference Service Protocol + Mock
```text
Context: Prepare inference layer.
Goal: Define ModelInferenceService protocol: infer(buffer) -> DetectionResult?; implement Mock returning fixed bbox & timing.
Acceptance:
- Mock returns consistent bbox in center
Tests:
- Call infer 10 times; all non-nil; timing recorded
```

## Prompt 11: Core ML YOLO Integration
```text
Context: Real inference.
Goal: Integrate YOLOv8n Core ML model (assume model file YOLOv8n.mlmodel present) producing single bbox for cue ball.
Acceptance:
- Inference returns bbox with confidence >0
Tests:
- Mock pixel buffer triggers inference; assert result fields non-nil
```

## Prompt 12: Timing Profiler
```text
Context: Measure inference durations.
Goal: Implement TimingProfiler wrapping inference calls; store last N durations (N=50).
Acceptance:
- Durations list updates each call
Tests:
- After 5 calls, list count=5; each duration >0
```

## Prompt 13: Canny Edge Wrapper
```text
Context: Edge extraction for circle detection.
Goal: Implement CannyEdgeDetector producing edge bitmap from cropped buffer.
Acceptance:
- Edge map non-empty for high-contrast circle
Tests:
- Synthetic circle image produces >X edge pixels
```

## Prompt 14: Hough Circle Finder
```text
Context: Detect circle from edge map.
Goal: Implement HoughCircleFinder returning CircleResult with coveragePct.
Acceptance:
- Synthetic circle yields valid=true; coveragePct≥0.9
Tests:
- Provide partial circle; coveragePct < 0.7 triggers valid=false
```

## Prompt 15: Circle Validation & Fallback
```text
Context: Validate circle result.
Goal: Implement CircleValidator applying coverage threshold (0.70); fallback to last valid center if invalid.
Acceptance:
- Invalid results produce fallback center
Tests:
- Sequence: valid, invalid, valid -> fallback used only during invalid
```

## Prompt 16: EMA Filter
```text
Context: Smooth center jitter.
Goal: EMAFilter class with update(point) -> smoothedPoint using alpha=0.4.
Acceptance:
- Jittery points converge
Tests:
- Feed points oscillating; final deviation less than raw
```

## Prompt 17: Lock State Machine
```text
Context: Manage stability states.
Goal: Implement LockStateMachine with transitions: Detecting->Locking->Locked; track consecutive stable frames; error handling placeholder.
Acceptance:
- Provide sequence of stable updates; enters Locked after 10
Tests:
- Sequence with intermittent unstable frames resets counter properly
```

## Prompt 18: Edge Case Evaluators
```text
Context: Confidence adjustments.
Goal: Implement GlareEvaluator, OcclusionEvaluator (using coverage), MotionEvaluator (delta radius rule).
Acceptance:
- Each evaluator returns boolean flag
Tests:
- Synthetic inputs hit expected flags
```

## Prompt 19: Confidence Aggregator
```text
Context: Combine edge case flags.
Goal: Build ConfidenceAggregator producing status {normal|reduced|unstable}.
Acceptance:
- Mixed flags yield correct status logic
Tests:
- Provide glare+occlusion -> reduced
```

## Prompt 20: Performance Manager & Fallback
```text
Context: Track inference timings.
Goal: Implement PerformanceManager triggering resolution fallback after 5 consecutive overruns; recovery after 30 consecutive under budget.
Acceptance:
- Simulated durations trigger fallback flag
Tests:
- Feed durations list: 5 over budget -> fallback true
```

## Prompt 21: Resolution Scaler
```text
Context: Apply fallback.
Goal: Implement ResolutionScaler to request camera reconfiguration.
Acceptance:
- Calling scaleDown updates internal resolution state
Tests:
- After scaleDown, reported resolution=960x540
```

## Prompt 22: Session Stats Manager
```text
Context: Track session metrics.
Goal: Implement SessionStatsManager capturing lockCount, stabilityPct, maxErrorCm.
Acceptance:
- Lock increments; stability computed
Tests:
- Feed stable/unsteady frames; stabilityPct matches expected ratio
```

## Prompt 23: Calibration Manager
```text
Context: Plane detection workflow.
Goal: Implement CalibrationManager with start() triggering plane requests until found; success callback.
Acceptance:
- Mock ARKitService returns plane; manager sets calibrated=true
Tests:
- Simulate failure then success; ensure retry loop
```

## Prompt 24: ARKit Service & Anchor Placement
```text
Context: Anchor creation after lock.
Goal: Implement ARKitService plane detection & raycast; place static world anchor once locked & calibrated.
Acceptance:
- Anchor placed once; not updated
Tests:
- Multiple lock events produce only one anchor
```

## Prompt 25: Error Handling Logic
```text
Context: Transition to Error state.
Goal: Implement error triggers (>3 lock losses/min, >1 cm error >2s, off-frame) updating state machine.
Acceptance:
- Simulated scenarios produce Error state
Tests:
- Inject off-frame condition -> state=Error
```

## Prompt 26: UI Components (Detection Overlay)
```text
Context: Visual feedback layer.
Goal: Build DetectionOverlayView showing crosshair, amber/green ring, optional error prompt.
Acceptance:
- Ring color changes with state prop
Tests:
- Provide Locked state -> ring green
```

## Prompt 27: Calibration UI
```text
Context: User manual calibration.
Goal: Add CalibrationView with button, status text, success banner.
Acceptance:
- Press button triggers start(); success updates banner
Tests:
- Mock manager sets calibrated -> UI updates
```

## Prompt 28: Summary View
```text
Context: End-of-session stats.
Goal: Build SummaryView showing lockCount, stabilityPct, maxErrorCm with simple formatting.
Acceptance:
- Provided sample stats render correctly
Tests:
- Snapshot test of sample stats
```

## Prompt 29: Privacy Notice View
```text
Context: Display privacy disclaimer.
Goal: Add PrivacyNoticeView with static text “All processing on-device; no images retained.”
Acceptance:
- View compiles and displays text
Tests:
- Assert text present
```

## Prompt 30: Detection Controller Orchestrator
```text
Context: Glue all components.
Goal: Implement DetectionController coordinating CameraService, PreprocessPipeline, ModelInferenceService, CircleFinder, LockStateMachine, PerformanceManager, SessionStatsManager, Anchor flow.
Acceptance:
- Public start() and stop(); publishes DetectionState & SmoothedCenter
Tests:
- Feed mock services pipeline; transitions reach Locked
```

## Prompt 31: App Integration Wiring
```text
Context: Hook controller into SwiftUI.
Goal: Integrate DetectionController into App root, show DetectionOverlayView & Done button; on Done display SummaryView.
Acceptance:
- Run app: detection overlay appears; test triggers -> summary visible
Tests:
- Simulate locked state then Done -> summary screen shown
```

## Prompt 32: Edge Case Visual Indicators
```text
Context: Reduced confidence UI.
Goal: Add subtle “Reduced Confidence” badge when ConfidenceAggregator != normal.
Acceptance:
- Badge appears only in reduced/unstable
Tests:
- Mock reduced state -> badge visible
```

## Prompt 33: Fallback Resolution Indicator
```text
Context: User transparency in performance mode.
Goal: Show small “Low Res Mode” label when fallback active.
Acceptance:
- Label toggles with fallback flag
Tests:
- Simulated fallback -> label visible
```

## Prompt 34: Error Recovery Flow
```text
Context: Returning from Error state.
Goal: Implement retry logic to revert Error→Detecting after first valid circle reappears.
Acceptance:
- Simulated recovery transitions state correctly
Tests:
- Inject error then valid circle -> state=Detecting
```

## Prompt 35: Final QA Helper & Simple Logging
```text
Context: Lightweight debug overlay.
Goal: Add optional developer overlay showing FPS, median latency, 95th percentile.
Acceptance:
- Toggle debug flag; overlay appears with computed metrics
Tests:
- Mock metrics service returns values; overlay updates
```

## Prompt 36: Cleanup & Resource Guarantees
```text
Context: Ensure no leaks and privacy compliance.
Goal: Audit services for proper stop(); ensure no file writes; add unit test asserting no disk artifacts.
Acceptance:
- Teardown releases camera session
Tests:
- Scan temporary directory for saved images -> none
```

## Prompt 37: Model Version Tagging
```text
Context: Track model version.
Goal: Add ModelVersion struct (modelVersion: "M.v1") exposed in summary & debug overlay.
Acceptance:
- Version displayed in summary
Tests:
- Assert version string presence
```

## Prompt 38: Basic Spoof Detection Check
```text
Context: Prevent printed ball spoof.
Goal: Add SpoofDetector comparing edge curvature consistency & highlight pattern; invalid sets reduced confidence.
Acceptance:
- Flat printed circle test triggers spoof flag
Tests:
- Synthetic flat pattern -> spoof flag true
```

## Prompt 39: Final Integration Smoke Script
```text
Context: Provide internal validation script.
Goal: Add Swift file with function runSmokeTest() simulating frames and printing pass/fail for each major subsystem.
Acceptance:
- runSmokeTest outputs statuses
Tests:
- Execute in unit test harness; assert all pass
```

## Prompt 40: Release Readiness Checklist
```text
Context: Confirm readiness quickly.
Goal: Implement ChecklistGenerator producing array of completion booleans for core modules (camera, inference, anchor, privacy).
Acceptance:
- Function returns all true with mocks configured
Tests:
- Mock each dependency -> checklist all true
```

---
End of BUILD_PROMPTS.md
