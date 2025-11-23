# Model Integration (COCO YOLOv8n Reuse Strategy)

MVP Approach: Reuse pre-trained YOLOv8n (COCO) `sports ball` class for cue ball detection. Apply heuristic filters to refine to billiard cue ball.

## 1. Why Reuse COCO
- Zero training time.
- Immediate availability of Core ML export.
- "sports ball" class generalizes to spherical, smooth objects.

Limitations:
- COCO may have sparse billiard examples; more soccer/tennis/basketball.
- False negatives in unusual lighting or with strong specular glare.

Mitigation: Hybrid heuristic filtering + circle validation.

## 2. Pipeline Overview
Frame -> Preprocess (optional) -> YOLOv8n (sports ball bbox) -> Heuristic filters (whiteness, size, circle coverage, saturation) -> Circle refinement (Canny + Hough) -> Smoothed center (EMA) -> AR raycast -> Anchor placement.

## 3. Heuristic Filters
Apply in order; if any fails, fallback to global circle-only detection.

### 3.1 Whiteness / Neutrality Filter
Convert cropped bbox region to Lab.
Conditions:
- Mean L* > 65 (adequate brightness)
- |mean a*| < 4, |mean b*| < 4 (near-neutral color)

### 3.2 Saturation Filter (HSV)
Compute mean saturation S.
Condition: S < 0.25 (avoid colored balls).

### 3.3 Size Constraints
Expected apparent diameter (pixels) given distance & resolution: define min/max.
Example (1280x720 at ~1.2m distance): 40px ≤ diameter ≤ 160px. (Adjust empirically.)

### 3.4 Circularity (Edge Coverage)
Run Canny on cropped region.
Hough circle fit -> coveragePct = detected circumference edge pixels / ideal circumference.
Condition: coveragePct ≥ 0.70.

### 3.5 Stability (Temporal)
Maintain last N (e.g. 5) radii and centers. Compute std dev.
Conditions:
- centerStdDev ≤ radius * 0.05
- radiusStdDev ≤ radius * 0.05

## 4. Fallback Logic
If YOLO detection fails OR any heuristic filter fails -> perform full-frame circle detection.
If circle-only valid → accept; mark confidence reduced.
If both fail → state=Detecting (no update to anchor/lock progression).

## 5. Confidence States
- normal: YOLO + heuristics + valid circle
- reduced: circle-only fallback success OR minor heuristic failure but circle strong
- unstable: inconsistent circle (coveragePct < threshold) or rapid movement

## 6. Core ML Export (COCO Reuse)
Python snippet:
```python
from ultralytics import YOLO
model = YOLO("yolov8n.pt")  # already COCO-trained
model.export(format="coreml", nms=True, imgsz=640)
```
Produces `yolov8n.mlmodel`.
Rename to `YOLOv8n_COCO.mlmodel` in project for clarity.

## 7. Swift Integration Skeleton (Vision)
```swift
import Vision
import CoreML

final class YoloSportsBallDetector {
    private let vnModel: VNCoreMLModel
    init() {
        let coreML = try! YOLOv8n_COCO(configuration: MLModelConfiguration())
        vnModel = try! VNCoreMLModel(for: coreML.model)
    }

    func detect(pixelBuffer: CVPixelBuffer, completion: @escaping (VNRecognizedObjectObservation?) -> Void) {
        let request = VNCoreMLRequest(model: vnModel) { req, _ in
            let observations = (req.results as? [VNRecognizedObjectObservation]) ?? []
            // Filter to sports ball class if multi-class output (id depends on export mapping)
            let ball = observations
                .filter { $0.labels.first?.identifier == "sports ball" }
                .max(by: { $0.confidence < $1.confidence })
            completion(ball)
        }
        request.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        try? handler.perform([request])
    }
}
```

## 8. BBox to Heuristic Evaluation
```swift
struct CueBallCandidate {
    let bbox: CGRect // normalized
    let confidence: Float
    let centerPx: CGPoint // pixel coordinates
}
```
Steps:
1. Convert normalized bbox to pixel space.
2. Crop buffer region.
3. Run Lab & HSV stats.
4. If passes, run circle refinement.
5. Evaluate coverage; compute stability vs history.

## 9. Circle Refinement (Simplified Placeholder)
```swift
func refineCenterWithCircle(in roiBuffer: CVPixelBuffer) -> (center: CGPoint, coverage: Double)? {
    // Placeholder: integrate real Canny + Hough later.
    // For MVP: return bbox center until utility implemented.
    return nil
}
```
Fallback until circle utilities land (Prompts 13–15).

## 10. Temporal Smoothing (EMA)
Maintain `smoothedCenter`:
```swift
class EMAFilter {
    private let alpha: CGFloat = 0.4
    private var current: CGPoint?
    func update(_ p: CGPoint) -> CGPoint {
        guard let c = current else { current = p; return p }
        let nx = alpha * p.x + (1 - alpha) * c.x
        let ny = alpha * p.y + (1 - alpha) * c.y
        let np = CGPoint(x: nx, y: ny)
        current = np
        return np
    }
}
```

## 11. Resolution Considerations
Keep capture at 1280×720 for initial heuristics; circle detection quality improves vs 640.
Later fallback can downscale to 960×540 if inference time budget exceeded.

## 12. Acceptance Criteria for Reuse Strategy
- ≥85% frames yield a valid center under normal lighting.
- False positives (non cue objects) <2%.
- Latency per frame (detection + heuristics) < 15 ms median.

## 13. Evaluation Script (Python, Optional)
Run on sample images to gauge baseline sports ball detection:
```python
from ultralytics import YOLO
import glob, cv2
model = YOLO("yolov8n.pt")
imgs = glob.glob("/path/to/sample/*.jpg")
count = 0
for im in imgs:
    r = model.predict(source=im, imgsz=640, conf=0.25)
    # Check if any sports ball class detected
    if any(box.cls[0] == 32 for box in r[0].boxes):
        count += 1
print("Detected in", count, "of", len(imgs))
```
(Verify class index 32 for sports ball in your version; print `model.names`).

## 14. Future Upgrade Path
- Collect 100–200 real cue ball images → few-shot fine-tune.
- Replace heuristics with model confidence + integrated circle segmentation.
- Add specular highlight suppression prior to detection.

## 15. Checklist Before Coding Integration
- [ ] Export `yolov8n.mlmodel` with `nms=True`.
- [ ] Rename and add to Xcode project.
- [ ] Build `YoloSportsBallDetector` wrapper.
- [ ] Implement heuristic filters stub (neutral color only to start).
- [ ] Add EMA smoothing.
- [ ] Log detection rate over 300 frames.
- [ ] Decide if fine-tune planned (create DATA_CAPTURE.md if yes).

---
End of MODEL_INTEGRATION.md
