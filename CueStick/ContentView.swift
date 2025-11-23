//  ContentView.swift (updated with LockStateMachine)
//  CueStick
//
//  Created by Kuo, Ray on 11/22/25. Updated with lock state logic.

import SwiftUI
import Combine
import ARKit
import AVFoundation
import CoreVideo

struct ContentView: View {
    @StateObject private var viewModel = CameraPreviewViewModel(useRealCamera: false)
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session = viewModel.captureSession {
                CameraPreview(session: session)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            GeometryReader { geo in
                if let d = viewModel.latestDetection {
                    let w = geo.size.width
                    let h = geo.size.height
                    let rect = CGRect(x: d.bbox.minX * w,
                                      y: d.bbox.minY * h,
                                      width: d.bbox.width * w,
                                      height: d.bbox.height * h)
                    Path { p in p.addRect(rect) }
                        .stroke(viewModel.lockColor, lineWidth: viewModel.isLocked ? 3 : 2)
                        .animation(.easeOut(duration: 0.15), value: viewModel.lockState)

                    // Optional circle outline
                    if let cCenter = d.circleCenterNormalized, let rNorm = d.circleRadiusNormalized, d.circleValid {
                        let cx = cCenter.x * w
                        let cy = cCenter.y * h
                        let r = rNorm * w
                        Path { p in p.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r*2, height: r*2)) }
                            .stroke(Color(red: 1.0, green: 0.0, blue: 1.0).opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [6,4]))
                            .animation(.easeOut(duration: 0.15), value: rNorm)
                    }
                    // Crosshair overlay (prefer circle center -> smoothed -> raw)
                    let cxNorm = d.circleCenterNormalized?.x ?? d.smoothedCenterNormalized?.x ?? d.centerNormalized.x
                    let cyNorm = d.circleCenterNormalized?.y ?? d.smoothedCenterNormalized?.y ?? d.centerNormalized.y
                    let cx = cxNorm * w
                    let cy = cyNorm * h
                    let crosshairSize: CGFloat = 24
                    let half = crosshairSize / 2

                    Path { p in
                        // Horizontal line
                        p.move(to: CGPoint(x: cx - half, y: cy))
                        p.addLine(to: CGPoint(x: cx + half, y: cy))
                        // Vertical line
                        p.move(to: CGPoint(x: cx, y: cy - half))
                        p.addLine(to: CGPoint(x: cx, y: cy + half))
                        // Center circle
                        p.addEllipse(in: CGRect(x: cx - 4, y: cy - 4, width: 8, height: 8))
                    }
                    .stroke(viewModel.lockColor.opacity(0.9), lineWidth: 2)
                    .animation(.easeOut(duration: 0.15), value: viewModel.lockState)
                    .blendMode(.screen)
            if d.circleValid, let cCenter = d.circleCenterNormalized {
                        let ccx = cCenter.x * w
                        let ccy = cCenter.y * h
                        Path { p in p.addEllipse(in: CGRect(x: ccx - 3, y: ccy - 3, width: 6, height: 6)) }
                .fill(Color(red: 1.0, green: 0.0, blue: 1.0))
                    }
                }
            }
            VStack(spacing: 12) {
                Text("CueStick Ready")
                    .font(.title)
                    .foregroundColor(.white)
                    .accessibilityIdentifier("statusLabel")
                Text("Frames: \(viewModel.frameCount)")
                    .foregroundColor(.green)
                    .monospacedDigit()
                Toggle(isOn: Binding<Bool>(
                    get: { viewModel.useRealCamera },
                    set: { newValue in viewModel.useRealCamera = newValue }
                )) {
                    Text(viewModel.useRealCamera ? "Real Camera" : "Mock Camera")
                        .foregroundColor(.white)
                }
                .toggleStyle(SwitchToggleStyle(tint: .blue))
                .frame(maxWidth: 180)
                .onChange(of: viewModel.useRealCamera) { _ in
                    viewModel.switchCameraMode()
                }
                Toggle(isOn: Binding<Bool>(
                    get: { viewModel.useYoloInference },
                    set: { newValue in viewModel.useYoloInference = newValue }
                )) {
                    Text(viewModel.useYoloInference ? "YOLO" : "Mock Inference")
                        .foregroundColor(.white)
                }
                .toggleStyle(SwitchToggleStyle(tint: .purple))
                .frame(maxWidth: 180)
                .onChange(of: viewModel.useYoloInference) { _ in
                    viewModel.switchInferenceMode()
                }
                Toggle(isOn: Binding<Bool>(
                    get: { viewModel.debugYolo },
                    set: { newValue in viewModel.debugYolo = newValue }
                )) {
                    Text("Debug YOLO")
                        .foregroundColor(.white)
                }
                .toggleStyle(SwitchToggleStyle(tint: .red))
                .frame(maxWidth: 180)
                .onChange(of: viewModel.debugYolo) { _ in
                    viewModel.switchInferenceMode()
                }
                if let d = viewModel.latestDetection {
                    VStack(spacing: 2) {
                        Text(String(format: "Raw: %.3f, %.3f | conf: %.2f | ms: %.1f | label: %@", d.centerNormalized.x, d.centerNormalized.y, d.confidence, d.inferenceMs, d.label ?? "-"))
                            .font(.caption2)
                            .foregroundColor(.yellow)
                            .multilineTextAlignment(.center)
                        if let sm = d.smoothedCenterNormalized {
                            Text(String(format: "Smoothed: %.3f, %.3f", sm.x, sm.y))
                                .font(.caption2)
                                .foregroundColor(.orange)
                                .multilineTextAlignment(.center)
                        }
                        if let h = d.heuristics {
                            Text("Heuristics N:\(h.passesNeutrality ? "✓" : "✗") S:\(h.passesSaturation ? "✓" : "✗") Sz:\(h.passesSize ? "✓" : "✗") C:\(h.passesCircularity ? "✓" : "✗")")
                                .font(.caption2)
                                .foregroundColor(h.overallPass ? .green : .red)
                                .multilineTextAlignment(.center)
                        }
                        if let streak = d.heuristicPassStreak, let target = d.heuristicLockThreshold, d.label == "heuristicBall" || streak > 0 {
                            Text("Heuristic streak: \(streak)/\(target) label=\(d.label ?? "-")")
                                .font(.caption2)
                                .foregroundColor(.white)
                        }
                        Text(viewModel.lockStateDescription)
                            .font(.caption2)
                            .foregroundColor(.cyan)
                            .multilineTextAlignment(.center)
                        if viewModel.anchorPlaced {
                            Text("Anchor Placed")
                                .font(.caption2)
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.horizontal, 8)
                } else {
                    Text("No detection")
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
            }
        }
    }
}

#Preview { ContentView() }

// MARK: - ViewModel
final class CameraPreviewViewModel: ObservableObject, CameraServiceDelegate {
    @Published var frameCount: Int = 0
    @Published var latestDetection: DetectionOverlay?
    @Published var useRealCamera: Bool
    @Published var useYoloInference: Bool
    @Published var debugYolo: Bool = false
    @Published var anchorPlaced: Bool = false
    @Published var stabilizedCenter: CGPoint? // normalized center locked to world anchor
    private var cameraService: CameraService
    private var inferenceService: ModelInferenceService = MockModelInferenceService()
    private let emaFilter = EMAFilter(alpha: Constants.emaAlpha)
    private let lockMachine = LockStateMachine()
    private let heuristics = HeuristicFilters()
    private var heuristicPassStreak: Int = 0
    private let heuristicLockThreshold: Int = 8 // frames needed to accept fallback as ball
    private let arAnchorService = ARCameraService()
    private var lastFrameSize: CGSize = .zero
    private let circleEstimator = CircleCenterEstimator()

    var lockStateDescription: String {
        switch lockMachine.state {
        case .detecting: return "State: Detecting"
        case .locking(let progress, let target): return "State: Locking (\(progress)/\(target))"
        case .locked: return "State: Locked"
        }
    }

    // Publicly expose current lock state without exposing underlying machine.
    var lockState: LockState { lockMachine.state }

    var lockColor: Color {
        switch lockMachine.state {
        case .detecting: return .yellow
        case .locking: return .orange
        case .locked: return .green
        }
    }

    // Convenience flag for locked state used in UI comparisons.
    var isLocked: Bool {
        if case .locked = lockMachine.state { return true } else { return false }
    }

    init(useRealCamera: Bool, useYoloInference: Bool = false) {
        self.useRealCamera = useRealCamera
        self.useYoloInference = useYoloInference
        self.cameraService = useRealCamera ? RealCameraService() : MockCameraService()
        if useYoloInference, let yolo = YoloSportsBallInferenceService(confidenceThreshold: 0.15, debug: false) { // debug flag can be toggled later
            self.inferenceService = yolo
        }
        self.cameraService.delegate = self
        self.cameraService.start()
        arAnchorService.start() // begin plane detection
    }

    func cameraService(_ service: CameraService, didOutput frame: FrameContext) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.frameCount += 1
            self.lastFrameSize = frame.size
            if let result = self.inferenceService.infer(frame: frame) {
                let center = CGPoint(x: result.bbox.midX, y: result.bbox.midY)
                let smoothed = self.emaFilter.update(with: center)
                var circleCenter: CGPoint? = nil
                if let pb = frame.pixelBuffer {
                    if let circle = circleEstimator.detectCircle(pixelBuffer: pb, frameSize: frame.size, bboxNorm: result.bbox), circle.valid {
                        circleCenter = circle.center
                    }
                }
                let heuristicsEval = self.heuristics.evaluate(frame: frame, detection: result, circle: nil)
                let isSportsBall = (result.label == "sports ball")
                if heuristicsEval.overallPass && !isSportsBall {
                    heuristicPassStreak += 1
                } else if !heuristicsEval.overallPass {
                    heuristicPassStreak = 0
                } else if isSportsBall {
                    heuristicPassStreak = 0
                }
                var effectiveLabel = result.label
                if !isSportsBall && heuristicPassStreak >= heuristicLockThreshold {
                    effectiveLabel = "heuristicBall"
                }
                self.lockMachine.update(smoothedCenter: smoothed, heuristicsPass: heuristicsEval.overallPass)
                var circleRadiusNorm: CGFloat? = nil
                var circleCoverage: Double? = nil
                var circleValidFlag: Bool = false
                if let pb = frame.pixelBuffer, let circle = circleEstimator.detectCircle(pixelBuffer: pb, frameSize: frame.size, bboxNorm: result.bbox) {
                    circleCenter = circle.center
                    circleRadiusNorm = circle.radius
                    circleCoverage = circle.coveragePct
                    circleValidFlag = circle.valid
                }
                let displayCenter: CGPoint = {
                    if let sc = self.stabilizedCenter { return sc }
                    return circleCenter ?? smoothed
                }()
                self.latestDetection = DetectionOverlay(centerNormalized: displayCenter,
                                                        smoothedCenterNormalized: smoothed,
                                                        circleCenterNormalized: circleCenter,
                                                        circleRadiusNormalized: circleRadiusNorm,
                                                        circleCoveragePct: circleCoverage,
                                                        circleValid: circleValidFlag,
                                                        confidence: result.confidence,
                                                        inferenceMs: result.inferenceMs,
                                                        bbox: result.bbox,
                                                        lockState: self.lockMachine.state,
                                                        label: effectiveLabel,
                                                        heuristics: heuristicsEval,
                                                        heuristicPassStreak: heuristicPassStreak,
                                                        heuristicLockThreshold: heuristicLockThreshold)
                if case .locked = self.lockMachine.state, !self.anchorPlaced, (effectiveLabel == "sports ball" || effectiveLabel == "heuristicBall") {
                    let anchorPoint = circleCenter ?? center
                    self.placeAnchor(using: anchorPoint)
                    self.stabilizedCenter = anchorPoint // freeze center after anchor placement
                }
            }
        }
    }

    func switchCameraMode() {
        cameraService.stop()
        frameCount = 0
        latestDetection = nil
        emaFilter.reset()
        lockMachine.reset()
        cameraService = useRealCamera ? RealCameraService() : MockCameraService()
        cameraService.delegate = self
        cameraService.start()
    }

    func switchInferenceMode() {
        latestDetection = nil
        emaFilter.reset()
        lockMachine.reset()
        if useYoloInference, let yolo = YoloSportsBallInferenceService(confidenceThreshold: 0.15, debug: debugYolo) {
            inferenceService = yolo
        } else {
            inferenceService = MockModelInferenceService()
        }
    }

    // Expose session for preview when using real camera
    var captureSession: AVCaptureSession? {
        (cameraService as? RealCameraService)?.session
    }

    private func placeAnchor(using pixelCenter: CGPoint) {
        guard lastFrameSize.width > 0, lastFrameSize.height > 0 else { return }
        let normalized = CGPoint(x: pixelCenter.x / lastFrameSize.width, y: pixelCenter.y / lastFrameSize.height)
        arAnchorService.requestAnchor(atNormalized: normalized, viewSize: lastFrameSize)
        anchorPlaced = true
        stabilizedCenter = normalized
    }
}

struct DetectionOverlay {
    let centerNormalized: CGPoint
    let smoothedCenterNormalized: CGPoint?
    let circleCenterNormalized: CGPoint?
    let circleRadiusNormalized: CGFloat?
    let circleCoveragePct: Double?
    let circleValid: Bool
    let confidence: Double
    let inferenceMs: Double
    let bbox: CGRect
    let lockState: LockState
    let label: String?
    let heuristics: HeuristicEvaluation?
    let heuristicPassStreak: Int?
    let heuristicLockThreshold: Int?
}
