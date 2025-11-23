// ARCameraService.swift
// Provides ARKit-based camera frames and anchor placement.

import Foundation
import ARKit
import CoreGraphics

public final class ARCameraService: NSObject, CameraService, ARSessionDelegate {
    public weak var delegate: CameraServiceDelegate?
    public let session = ARSession()
    private var nextId: UInt64 = 0
    private var isRunning = false
    private var anchorPlaced = false
    private var pendingNormalizedPoint: CGPoint?
    private var arViewSize: CGSize = .zero

    public override init() {
        super.init()
        session.delegate = self
    }

    public func configureIfNeeded() {
        guard ARWorldTrackingConfiguration.isSupported else { return }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .none
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        configureIfNeeded()
    }

    public func stop() {
        guard isRunning else { return }
        session.pause()
        isRunning = false
    }

    // Request an anchor placement at given normalized 2D point (0-1 in view space)
    public func requestAnchor(atNormalized point: CGPoint, viewSize: CGSize) {
        pendingNormalizedPoint = point
        arViewSize = viewSize
        tryPlaceAnchorIfPossible()
    }

    private func tryPlaceAnchorIfPossible() {
        guard let pending = pendingNormalizedPoint, !anchorPlaced else { return }
        guard let currentFrame = session.currentFrame else { return }
        if let world = worldPointOnHorizontalPlane(frame: currentFrame, normalized: pending) {
            let anchor = ARAnchor(name: "CueBallAnchor", transform: world)
            session.add(anchor: anchor)
            anchorPlaced = true
            pendingNormalizedPoint = nil
        }
    }

    // MARK: - ARSessionDelegate
    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let pb = frame.capturedImage
        let width = CVPixelBufferGetWidth(pb)
        let height = CVPixelBufferGetHeight(pb)
        let frameCtx = FrameContext(id: nextId, timestamp: frame.timestamp, size: CGSize(width: width, height: height), pixelBuffer: pb)
        nextId &+= 1
        delegate?.cameraService(self, didOutput: frameCtx)
        // Attempt anchor placement once we have a frame
        tryPlaceAnchorIfPossible()
    }
}

// MARK: - 2D → 3D Conversion
public extension ARCameraService {
    /// Converts a normalized 2D pixel coordinate (0-1 in view coordinates) to a world-space transform on a detected or estimated horizontal plane.
    /// Returns a transform whose translation is the hit position; orientation aligned to plane normal.
    func worldPointOnHorizontalPlane(frame: ARFrame, normalized: CGPoint) -> simd_float4x4? {
        // We need a screen-space point; assume portrait and use current viewport size previously stored (arViewSize)
        guard arViewSize.width > 0, arViewSize.height > 0 else { return nil }
        let screenPoint = CGPoint(x: normalized.x * arViewSize.width, y: normalized.y * arViewSize.height)
        // Use raycast query API available from ARFrame (iOS 13+). If not available, fallback to camera forward.
        if let query = frame.raycastQuery(from: screenPoint, allowing: .estimatedPlane, alignment: .horizontal) {
            if let result = session.raycast(query).first {
                return result.worldTransform
            }
        }
        // Fallback: project forward and intersect with y=0 plane (assuming table roughly at origin); simplistic.
        let camTransform = frame.camera.transform
        let origin = camTransform.translation
        let forward = camTransform.forward
        // Solve for t where origin.y + forward.y * t = 0 (horizontal plane at y=0)
        let denom = forward.y
        if abs(denom) > 1e-5 {
            let t = -origin.y / denom
            if t > 0 {
                let hit = origin + forward * t
                var fallback = matrix_identity_float4x4
                fallback.columns.3 = SIMD4<Float>(hit.x, hit.y, hit.z, 1)
                return fallback
            }
        }
        return nil
    }
}

private extension simd_float4x4 {
    var translation: SIMD3<Float> { let t = columns.3; return SIMD3<Float>(t.x, t.y, t.z) }
    var forward: SIMD3<Float> {
        // Negative z axis in camera space is forward; transform basis vectors
        let z = columns.2
        return SIMD3<Float>(-z.x, -z.y, -z.z)
    }
}
