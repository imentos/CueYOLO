# CueStick MVP Specification: Cue Ball Center Detection & AR Anchor

## 1. Core User Scenario
User places iPhone on a mini tripod ~30 cm behind a stationary cue ball, lens ~20 cm above cloth with ~10° downward tilt. App launches directly into live camera. It detects cue ball and displays only the center (crosshair + ring). User visually aligns and taps **Done** to finish. No virtual ball movement or aiming overlays in MVP.

## 2. Environment & Lighting
- Table: Standard 9 ft pool table (future: other sizes/colors)
- Cloth: Blue primary (future auto-adapt others)
- Lighting: Overhead bar light
- Issues: Glare hotspots & shadows
- Mitigation: Preprocessing includes glare mask, color normalization, gamma correction, CLAHE

## 3. Target Devices & Performance
| Item | MVP Target |
|------|------------|
| Oldest supported | iPhone 12 Pro (LiDAR) |
| Benchmark device | iPhone 15 Pro |
| Minimum iOS | 14 (consider 16 later) |
| End-to-end latency goal | 10 ms (typical 16–20 ms, hard cap 30 ms) |
| FPS goal | 60 (acceptable floor 30) |
| Thermal/overrun fallback | After 5 consecutive >10 ms frames or thermal event: reduce to 960×540 |
| Non-LiDAR fallback | Deferred |

## 4. Dataset & Annotations
- Total: 800 images (Train 560 / Val 120 / Test 120)
- Single environment; still images only
- Annotation: YOLO bbox + circle metadata (center_x, center_y, radius)
- Augmentation (2×): brightness shifts, synthetic glare overlay, gamma changes, slight hue variation

Annotation JSON example:
```json
{
  "file": "img_001.jpg",
  "bbox": [x, y, width, height],
  "circle": {"cx": cx, "cy": cy, "r": r}
}
```

## 5. Model Selection & Training
- Model: YOLOv8n
- Targets: mAP ≥95%, precision ≥98%
- Epochs: 50, batch size 16
- LR Schedule: Cosine
- Early stopping: patience 10 epochs
- Quantization: INT8 Core ML, calibration set of 100 images
- Model size post-quantization: <20 MB

## 6. Real-time Detection Pipeline
1. Capture 1280×720 every frame (fallback 960×540)
2. Preprocess: resize → color normalization → CLAHE → glare mask (specular threshold) → gamma correction
3. YOLOv8n inference (budget ≤10 ms)
4. If 5 consecutive frames exceed 10 ms or thermal event: switch to 960×540 until 30 consecutive frames ≤8 ms
5. Reduced confidence state if glare mask covers majority of detected ball region

## 7. Cue Ball Center Estimation
- Crop bbox → Canny edges → Hough circle (top accumulator)
- Circumference coverage threshold: ≥70%; else discard frame (reuse last valid center)
- Temporal smoothing: EMA over last 5 valid frames (alpha = 0.4)
- Fallback: two consecutive Hough failures → retain previous center, mark unstable
- No subpixel refinement (Hough center used directly)

## 8. ARKit Anchoring
- Automatic plane detection for table
- Trigger anchor creation after: (a) 10 stable frames (lock) AND (b) plane detected
- Mapping strategy: Raycast through 2D center; if miss, intersect plane using camera pose & plane normal
- Static world anchor; no updates post placement
- Silent retry if plane not yet available

## 9. UI / UX
| State | Indicators | Actions |
|-------|------------|---------|
| Detecting | Amber ring, crosshair, "Detecting…" label | Passive |
| Locking | Evaluating stability frames | Passive |
| Locked | Green ring | User may tap Done |
| Error | Prompt: Realign device | Option to recalibrate |

- Reticle: Crosshair + ring (amber→green)
- Button: Done (bottom-center)
- No haptics, minimal palette
- Error prompts for misalignment or lost ball

## 10. Session Persistence
- Stored: Last session only (lock count, average stability %, duration)
- Overwrite on Done
- No export, sync, or analytics
- Frames discarded immediately (RAM only)

Session stats example:
```json
{
  "startTime": 1732252800,
  "durationSec": 95,
  "lockCount": 1,
  "stabilityPct": 97.2,
  "maxErrorCm": 0.42
}
```

## 11. Calibration Procedure
- Manual "Calibrate Table" button
- Automatic plane detection runs for a few seconds (silent retries)
- On success: banner shown, detection resumes
- No pixel→cm scale via ball diameter (future)

## 12. Edge Cases & Failure Modes (MVP)
| Case | Handling |
|------|----------|
| Glare hotspot | Continue with reduced confidence; fallback to last center if circle fails |
| Deep shadow | Attempt; if fail use last center & mark unstable |
| Brief occlusion (<0.5 s) | Freeze center; resume after 5 valid frames |
| Ball moves | Reset to Detecting state; require new lock |
| Ball leaves frame | Error state; prompt realign |
| Excess lock losses | >3 per minute triggers recalibration suggestion |

## 13. Metrics & Evaluation
- Stability: ≥95% time within ≤0.5 cm error; stretch ≤0.3 cm for ≥80%
- Latency: Report median & 95th percentile over 1-minute run (goal ≤20 ms typical)
- FPS: Target 60, floor 30
- Lock: 10 consecutive stable frames
- Fail: >3 lock losses/minute OR >1 cm error >2 s → Error state

## 14. Privacy & On-Device
- All processing on-device
- No analytics or third-party SDKs
- No frames stored permanently
- Disclosure line: "All processing on-device; no images retained."

## 15. Deployment & Updates (MVP)
- Distribution: TestFlight only
- Model updates: Bundled with app releases
- Versioning: App MAJOR.MINOR.PATCH (start 0.1.0); Model M.vX (increment X)
- Crash monitoring: Manual via Xcode Organizer

## 16. Testing (Non–Test-Driven MVP)
Manual scenarios:
1. Standard lighting lock within 2 s
2. Glare simulation (reflective card) still locks ≤3 s
3. Shadow introduced (hand over light)
4. Occlusion with cue tip passes; center resumes
5. Latency and FPS spot check (internal log vs external stopwatch)

Future (optional): Basic unit tests for EMA smoothing and Hough fallback.

## 17. Security & Fairness
- Spoof prevention: Reject flat printed ball via lack of curved edge + specular highlight pattern
- Tamper detection: Large center jump (> ball radius) triggers recalibration suggestion
- Fairness roadmap: Add cloth color normalization & multi-table dataset later

## 18. Data Structures Summary
See sections 4 & 10 for JSON examples.

## 19. Thresholds Quick Reference
| Parameter | Value |
|-----------|-------|
| Inference time limit | 10 ms/frame |
| Fallback trigger | 5 consecutive overruns / thermal event |
| Fallback resolution | 960×540 |
| Hough circumference min | 70% |
| EMA frames | 5 (alpha 0.4) |
| Lock frames | 10 consecutive |

## 20. Implementation Order
1. Camera capture & YOLO scaffold
2. Circle refinement (Hough + Canny) & stability logic
3. Lock state UI and reticle transitions
4. Plane detection & anchor placement
5. Edge case handling states
6. Performance fallback mechanism
7. Session stats persistence
8. Privacy display line
9. Optimization & manual performance validation

## 21. Future Enhancements (Deferred)
- Non-LiDAR device support
- Pixel-to-cm calibration using ball diameter
- Remote model download & feature flags
- Analytics opt-in
- Multi-cloth color adaptation & dataset expansion

## 22. Acceptance Criteria (MVP)
- Lock within 2 s under normal conditions
- Stability ≥95% in ≤0.5 cm band across test set
- Median latency ≤20 ms, 95th percentile ≤30 ms
- Sustained FPS ≥30 (target 60 on iPhone 15 Pro)
- No permanent image storage; privacy line visible

---
**End of Specification**
