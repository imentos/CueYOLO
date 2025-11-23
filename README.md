# CueStick

Real-time cue ball detection & AR anchoring prototype using:

- YOLOv8n COCO (sports ball class) + fallback logic
- Heuristic relabel (Lab neutrality, HSV saturation, size, circularity)
- Circle center estimation (algebraic fit) for refined ball center
- EMA smoothing + lock state machine (Detecting → Locking → Locked)
- ARKit horizontal plane raycast (2D pixel → 3D world) and world anchor placement
- Stabilized overlay decoupled from subsequent jitter once locked

## Features
- Live camera preview with detection bounding box, crosshair, and optional circle outline
- Virtual cue ball rendering (shaded sphere) at estimated center (if circle valid)
- Anchor placement when lock achieved; center position stabilized
- Heuristic streak logic: converts fallback detection to `heuristicBall`

## Architecture Overview
```
Frame Capture (AVCaptureSession / ARSession) → Inference (Vision+CoreML YOLO) →
 Heuristic Evaluation (pixel sampling Lab/HSV) → Circle Fit (edge sampling) →
 EMA Smoothing → Lock State Machine → AR Anchor Placement → Stabilized Overlay
```

## Key Files
- `ContentView.swift` – UI, overlays, world-anchor stabilization logic
- `ARCameraService.swift` – ARSession management, plane raycast & anchor utilities (includes 2D→3D raycast conversion)
- `YoloSportsBallInferenceService.swift` – Vision/CoreML wrapper with fallback selection
- `HeuristicFilters.swift` – Neutrality, saturation, size, circularity heuristics (pixel sampling)
- `CircleDetection.swift` – CircleCenterEstimator (algebraic least squares fit)
- `LockStateMachine.swift` – Stability tracking and transitions
- `EMAFilter.swift` – Exponential moving average smoothing
- `Constants.swift` – Tunable thresholds & performance targets

## 2D → 3D Conversion
Implemented in `ARCameraService.worldPointOnHorizontalPlane(frame:normalized:)`:
1. Builds `ARRaycastQuery` from normalized screen point.
2. Raycasts against horizontal planes (detected or estimated).
3. Returns world transform (anchor uses this). Fallback: forward ray intersection with y=0 plane.

## Running
Open the Xcode project (ensure camera & ARKit permissions in Info.plist):
- `NSCameraUsageDescription`
- `Privacy - Motion Usage` if needed (optional)
Deploy to a physical iOS device (ARKit not supported in Simulator for full tracking).

## Next Steps
- Performance fallback resolution (dynamic input scaling)
- Lock progress UI overlay
- Table plane calibration & offset tuning
- Session stats & thresholds settings panel
- Spoof/false-positive mitigation (displacement spikes)
- Circle refinement (Sobel/Canny, sub-pixel center)
- Release checklist & QA script

## License
TBD

---
Prototype for iterative development – not production hardened.
