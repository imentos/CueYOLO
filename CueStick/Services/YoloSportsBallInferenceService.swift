// YoloSportsBallInferenceService.swift
// Integrates YOLOv8n COCO sports ball class via Vision.
// Requires YOLOv8n_COCO.mlmodel added to project.

import Foundation
import Vision
import CoreML
import CoreGraphics

public final class YoloSportsBallInferenceService: ModelInferenceService {
    private let vnModel: VNCoreMLModel
    private let confidenceThreshold: Float
    private let targetIdentifier = "sports ball" // Adjust if label differs
    private let debug: Bool

    public init?(confidenceThreshold: Float = 0.25, debug: Bool = false) {
        // Attempt to load compiled model; if not present return nil
        guard let compiledUrl = Bundle.main.url(forResource: "YOLOv8n_COCO", withExtension: "mlmodelc") else {
            return nil
        }
        do {
            let coreMLModel = try MLModel(contentsOf: compiledUrl)
            vnModel = try VNCoreMLModel(for: coreMLModel)
            self.confidenceThreshold = confidenceThreshold
            self.debug = debug
        } catch {
            return nil
        }
    }

    public func infer(frame: FrameContext) -> DetectionResult? {
        guard let pb = frame.pixelBuffer else { return nil }
        let start = Date()
        let request = VNCoreMLRequest(model: vnModel)
        request.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up)
        do {
            try handler.perform([request])
            let observations = (request.results as? [VNRecognizedObjectObservation]) ?? []
            if debug {
                print("[YOLO] total observations: \(observations.count)")
                for (idx, obs) in observations.enumerated() {
                    let labels = obs.labels.map { "\($0.identifier):\(String(format: "%.2f", $0.confidence))" }.joined(separator: ", ")
                    print("[YOLO] obs \(idx) bbox=\(String(format: "%.3f,%.3f,%.3f,%.3f", obs.boundingBox.minX, obs.boundingBox.minY, obs.boundingBox.width, obs.boundingBox.height)) labels=[\(labels)]")
                }
            }
            // Filter to sports ball
            let candidates = observations.compactMap { obs -> (VNRecognizedObjectObservation, VNClassificationObservation)? in
                guard let label = obs.labels.first(where: { $0.identifier == targetIdentifier }) else { return nil }
                return (obs, label)
            }.filter { $0.1.confidence >= confidenceThreshold }
            if debug { print("[YOLO] sports ball candidates: \(candidates.count)") }
            let chosenObs: VNRecognizedObjectObservation
            let chosenLabel: String
            let chosenConfidence: Float
            if let best = candidates.max(by: { $0.1.confidence < $1.1.confidence }) {
                chosenObs = best.0
                chosenLabel = targetIdentifier
                chosenConfidence = best.1.confidence
            } else if let fallback = observations.max(by: { $0.confidence < $1.confidence }) { // fallback path
                chosenObs = fallback
                // Take top label of fallback for transparency
                if let top = fallback.labels.first { chosenLabel = top.identifier; chosenConfidence = top.confidence } else { chosenLabel = "unknown"; chosenConfidence = fallback.confidence }
                if debug { print("[YOLO] Fallback using top label \(chosenLabel) conf=\(String(format: "%.2f", chosenConfidence))") }
            } else {
                return nil
            }
            let bbox = chosenObs.boundingBox
            let converted = CGRect(x: bbox.minX, y: 1.0 - bbox.maxY, width: bbox.width, height: bbox.height)
            let elapsedMs = Date().timeIntervalSince(start) * 1000.0
            return DetectionResult(bbox: converted, confidence: Double(chosenConfidence), inferenceMs: elapsedMs, label: chosenLabel)
        } catch {
            return nil
        }
    }
}
