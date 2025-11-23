// CameraService.swift
// Protocol + mock implementation for early pipeline.
// Real camera integration will replace MockCameraService later.

import Foundation
import CoreGraphics
import AVFoundation

public protocol CameraServiceDelegate: AnyObject {
    func cameraService(_ service: CameraService, didOutput frame: FrameContext)
}

public protocol CameraService: AnyObject {
    var delegate: CameraServiceDelegate? { get set }
    func start()
    func stop()
}

public struct FrameContext {
    public let id: UInt64
    public let timestamp: TimeInterval
    public let size: CGSize
    public let pixelBuffer: CVPixelBuffer?
    public init(id: UInt64, timestamp: TimeInterval, size: CGSize, pixelBuffer: CVPixelBuffer? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.size = size
        self.pixelBuffer = pixelBuffer
    }
}

public final class MockCameraService: CameraService {
    public weak var delegate: CameraServiceDelegate?
    private var timer: Timer?
    private var nextId: UInt64 = 0
    private let targetFPS: Double = 30.0
    private let frameSize = CGSize(width: 1280, height: 720)
    private var isRunning = false

    public init() {}

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let interval = 1.0 / targetFPS
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let frame = FrameContext(id: self.nextId, timestamp: Date().timeIntervalSince1970, size: self.frameSize, pixelBuffer: nil)
            self.nextId &+= 1
            self.delegate?.cameraService(self, didOutput: frame)
        }
        RunLoop.current.add(timer!, forMode: .common)
    }

    public func stop() {
        guard isRunning else { return }
        timer?.invalidate()
        timer = nil
        isRunning = false
    }
}

// MARK: - RealCameraService
// Requires: NSCameraUsageDescription key in Info.plist for device testing.
public final class RealCameraService: NSObject, CameraService {
    public weak var delegate: CameraServiceDelegate?
    public let session = AVCaptureSession() // made public for preview layer access
    private let queue = DispatchQueue(label: "camera.session.queue")
    private var nextId: UInt64 = 0
    private var isConfigured = false

    public override init() {
        super.init()
        configureSession()
    }

    private func configureSession() {
        guard !isConfigured else { return }
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        // Input
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration(); return
        }
        session.addInput(input)
        // Output
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { session.commitConfiguration(); return }
        session.addOutput(output)
        if let connection = output.connection(with: .video) {
            connection.videoOrientation = .portrait
        }
        session.commitConfiguration()
        isConfigured = true
    }

    public func start() {
        guard isConfigured, !session.isRunning else { return }
        queue.async { self.session.startRunning() }
    }

    public func stop() {
        guard session.isRunning else { return }
        queue.async { self.session.stopRunning() }
    }
}

extension RealCameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let width = CVPixelBufferGetWidth(pb)
        let height = CVPixelBufferGetHeight(pb)
        let frame = FrameContext(id: nextId, timestamp: ts, size: CGSize(width: width, height: height), pixelBuffer: pb)
        nextId &+= 1
        delegate?.cameraService(self, didOutput: frame)
    }
}
