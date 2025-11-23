// ModelInferenceService.swift
// Abstraction for cue ball detection inference.
// Currently provides a mock implementation; real YOLO Core ML integration will replace it.

import Foundation
import CoreGraphics

public struct DetectionResult {
    public let bbox: CGRect // normalized (0-1 space)
    public let confidence: Double
    public let inferenceMs: Double
    public let label: String?
    public init(bbox: CGRect, confidence: Double, inferenceMs: Double, label: String? = nil) {
        self.bbox = bbox
        self.confidence = confidence
        self.inferenceMs = inferenceMs
        self.label = label
    }
}

public protocol ModelInferenceService: AnyObject {
    func infer(frame: FrameContext) -> DetectionResult?
}

public final class MockModelInferenceService: ModelInferenceService {
    private var jitter: Double = 0.0
    private let baseCenter = CGPoint(x: 0.5, y: 0.5)
    private let baseSize: CGFloat = 0.12 // normalized width/height

    public init() {}

    public func infer(frame: FrameContext) -> DetectionResult? {
        // Simulate minor center jitter
        jitter += 0.03
        let dx = sin(jitter) * 0.01
        let dy = cos(jitter * 0.8) * 0.01
        let center = CGPoint(x: baseCenter.x + dx, y: baseCenter.y + dy)
        let bbox = CGRect(x: center.x - baseSize/2, y: center.y - baseSize/2, width: baseSize, height: baseSize)
        let start = Date()
        // Simulated processing delay
        usleep(1000) // 1 ms
        let elapsed = Date().timeIntervalSince(start) * 1000.0
    return DetectionResult(bbox: bbox, confidence: 0.92, inferenceMs: elapsed, label: "mockBall")
    }
}
