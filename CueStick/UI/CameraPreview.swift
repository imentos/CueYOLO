// CameraPreview.swift
// SwiftUI wrapper for AVCaptureVideoPreviewLayer.

import SwiftUI
import AVFoundation

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewLayerView {
        let v = PreviewLayerView()
        v.configure(session: session)
        return v
    }

    func updateUIView(_ uiView: PreviewLayerView, context: Context) {}
}

final class PreviewLayerView: UIView {
    private var previewLayer: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }

    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    func configure(session: AVCaptureSession) {
        guard let pl = previewLayer else { return }
        pl.session = session
        pl.videoGravity = .resizeAspectFill
    }
}
