// HeuristicFilters.swift
// Placeholder heuristic filters for cue ball validation.
// Real implementation will sample pixelBuffer region.

import Foundation
import CoreGraphics
import CoreVideo

public struct HeuristicEvaluation {
    public let passesNeutrality: Bool
    public let passesSaturation: Bool
    public let passesSize: Bool
    public let passesCircularity: Bool
    public let overallPass: Bool
    public init(passesNeutrality: Bool, passesSaturation: Bool, passesSize: Bool, passesCircularity: Bool) {
        self.passesNeutrality = passesNeutrality
        self.passesSaturation = passesSaturation
        self.passesSize = passesSize
        self.passesCircularity = passesCircularity
        self.overallPass = passesNeutrality && passesSaturation && passesSize && passesCircularity
    }
}

public final class HeuristicFilters {
    // Tunable thresholds (initial guesses; may refine after field testing)
    private let minDiameterPx: CGFloat = 36
    private let maxDiameterPx: CGFloat = 220
    private let maxSaturation: Double = 0.35 // HSV S
    private let minLightness: Double = 55.0  // Lab L*
    private let maxChroma: Double = 18.0     // sqrt(a*^2 + b*^2)
    private let sampleGrid: Int = 8          // NxN sampling points inside ROI
    private let interiorMarginPct: CGFloat = 0.12 // skip outer ring (edges/glare)

    public init() {}

    public func evaluate(frame: FrameContext, detection: DetectionResult, circle: CircleResult?) -> HeuristicEvaluation {
        let diameterPx = detection.bbox.width * frame.size.width
        let sizePass = (diameterPx >= minDiameterPx && diameterPx <= maxDiameterPx)

        var neutralityPass = false
        var saturationPass = false

        if let pb = frame.pixelBuffer {
            if let stats = sampleStats(pixelBuffer: pb, frameSize: frame.size, bboxNorm: detection.bbox) {
                // Evaluate thresholds
                neutralityPass = stats.lightness >= minLightness && stats.chroma <= maxChroma
                saturationPass = stats.hsvS <= maxSaturation
            } else {
                // Fallback: allow until sampling implemented
                neutralityPass = true
                saturationPass = true
            }
        } else {
            neutralityPass = true
            saturationPass = true
        }

        // Circularity heuristic
        let circularityPass: Bool
        if let c = circle {
            circularityPass = c.valid && c.coveragePct >= Constants.circleCoverageThreshold
        } else {
            let aspect = detection.bbox.width / detection.bbox.height
            circularityPass = aspect > 0.75 && aspect < 1.3
        }

        return HeuristicEvaluation(passesNeutrality: neutralityPass,
                                   passesSaturation: saturationPass,
                                   passesSize: sizePass,
                                   passesCircularity: circularityPass)
    }

    // MARK: - Sampling & Color Conversions
    private struct SampleStats {
        let avgR: Double
        let avgG: Double
        let avgB: Double
        let hsvH: Double
        let hsvS: Double
        let hsvV: Double
        let lightness: Double // Lab L*
        let chroma: Double    // sqrt(a*^2 + b*^2)
    }

    private func sampleStats(pixelBuffer: CVPixelBuffer, frameSize: CGSize, bboxNorm: CGRect) -> SampleStats? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        // Compute ROI in pixel space (normalized bbox origin top-left)
        let roiX = max(0, Int(bboxNorm.minX * CGFloat(width)))
        let roiY = max(0, Int(bboxNorm.minY * CGFloat(height)))
        let roiW = min(width - roiX, Int(bboxNorm.width * CGFloat(width)))
        let roiH = min(height - roiY, Int(bboxNorm.height * CGFloat(height)))
        guard roiW > 4, roiH > 4 else { return nil }

        // Skip outer margin to reduce background/edge glare
        let innerX = roiX + Int(CGFloat(roiW) * interiorMarginPct)
        let innerY = roiY + Int(CGFloat(roiH) * interiorMarginPct)
        let innerW = roiW - Int(CGFloat(roiW) * interiorMarginPct * 2)
        let innerH = roiH - Int(CGFloat(roiH) * interiorMarginPct * 2)
        guard innerW > 2, innerH > 2 else { return nil }

        var sumR: Double = 0, sumG: Double = 0, sumB: Double = 0
        var count: Int = 0
        let stepX = max(1, innerW / sampleGrid)
        let stepY = max(1, innerH / sampleGrid)

        for sy in stride(from: 0, to: innerH, by: stepY) {
            let py = innerY + sy
            guard py < height else { continue }
            let rowPtr = base.advanced(by: py * bytesPerRow)
            for sx in stride(from: 0, to: innerW, by: stepX) {
                let px = innerX + sx
                guard px < width else { continue }
                let pixelPtr = rowPtr.advanced(by: px * 4)
                // BGRA layout
                let b = Double(pixelPtr.load(fromByteOffset: 0, as: UInt8.self))
                let g = Double(pixelPtr.load(fromByteOffset: 1, as: UInt8.self))
                let r = Double(pixelPtr.load(fromByteOffset: 2, as: UInt8.self))
                sumR += r; sumG += g; sumB += b; count += 1
            }
        }
        guard count > 0 else { return nil }
        let avgR = sumR / Double(count)
        let avgG = sumG / Double(count)
        let avgB = sumB / Double(count)

        // Normalize to 0-1 for conversions
        let rN = avgR / 255.0
        let gN = avgG / 255.0
        let bN = avgB / 255.0
        let (h, s, v) = rgbToHSV(r: rN, g: gN, b: bN)
        let (lStar, aStar, bStar) = rgbToLab(r: rN, g: gN, b: bN)
        let chroma = sqrt(aStar * aStar + bStar * bStar)
        return SampleStats(avgR: avgR, avgG: avgG, avgB: avgB, hsvH: h, hsvS: s, hsvV: v, lightness: lStar, chroma: chroma)
    }

    // HSV conversion
    private func rgbToHSV(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        var h: Double = 0
        if delta > 1e-6 {
            if maxC == r { h = 60 * (((g - b) / delta).truncatingRemainder(dividingBy: 6)) }
            else if maxC == g { h = 60 * (((b - r) / delta) + 2) }
            else { h = 60 * (((r - g) / delta) + 4) }
            if h < 0 { h += 360 }
        }
        let s = maxC == 0 ? 0 : delta / maxC
        let v = maxC
        return (h, s, v)
    }

    // Approximate Lab conversion (D65)
    private func rgbToLab(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        // sRGB to linear
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055)/1.055, 2.4) }
        let R = lin(r), G = lin(g), B = lin(b)
        // linear RGB to XYZ (D65)
        let X = (0.4124 * R + 0.3576 * G + 0.1805 * B) / 0.95047
        let Y = (0.2126 * R + 0.7152 * G + 0.0722 * B) / 1.00000
        let Z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? pow(t, 1.0/3.0) : (7.787 * t + 16.0/116.0) }
        let fx = f(X), fy = f(Y), fz = f(Z)
        let L = (Y > 0.008856 ? (116 * fy - 16) : (903.3 * Y))
        let a = 500 * (fx - fy)
        let b = 200 * (fy - fz)
        return (L, a, b)
    }
}
