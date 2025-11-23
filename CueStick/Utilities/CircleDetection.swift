// CircleDetection.swift
// Basic circle center estimation inside a normalized bounding box ROI using edge sampling & algebraic fit.

import Foundation
import CoreGraphics
import CoreVideo

public struct CircleResult {
    public let center: CGPoint // normalized within full frame (0-1)
    public let radius: CGFloat // normalized w.r.t frame width (approx)
    public let coveragePct: Double
    public let valid: Bool
    public init(center: CGPoint, radius: CGFloat, coveragePct: Double, valid: Bool) {
        self.center = center
        self.radius = radius
        self.coveragePct = coveragePct
        self.valid = valid
    }
}

public final class CircleCenterEstimator {
    public init() {}

    // Detect circle inside normalized bbox; returns center normalized in frame coordinates.
    public func detectCircle(pixelBuffer: CVPixelBuffer, frameSize: CGSize, bboxNorm: CGRect) -> CircleResult? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        // ROI in pixel space
        let roiX = max(0, Int(bboxNorm.minX * CGFloat(width)))
        let roiY = max(0, Int(bboxNorm.minY * CGFloat(height)))
        let roiW = min(width - roiX, Int(bboxNorm.width * CGFloat(width)))
        let roiH = min(height - roiY, Int(bboxNorm.height * CGFloat(height)))
        guard roiW > 6, roiH > 6 else { return nil }

        // Downsample sampling grid target (≤ 96 px each dimension)
        let targetDim = 96
        let stepX = max(1, roiW / targetDim)
        let stepY = max(1, roiH / targetDim)

        // First pass: gather luminance & compute gradient threshold baseline
        var edges: [CGPoint] = []
        var luminanceSamples: [Double] = []
        for py in stride(from: 0, to: roiH, by: stepY) {
            let globalY = roiY + py
            guard globalY < height else { continue }
            let rowPtr = base.advanced(by: globalY * bytesPerRow)
            for px in stride(from: 0, to: roiW, by: stepX) {
                let globalX = roiX + px
                guard globalX < width else { continue }
                let pixelPtr = rowPtr.advanced(by: globalX * 4)
                // BGRA
                let b = Double(pixelPtr.load(fromByteOffset: 0, as: UInt8.self))
                let g = Double(pixelPtr.load(fromByteOffset: 1, as: UInt8.self))
                let r = Double(pixelPtr.load(fromByteOffset: 2, as: UInt8.self))
                let y = 0.299*r + 0.587*g + 0.114*b
                luminanceSamples.append(y)
            }
        }
        guard !luminanceSamples.isEmpty else { return nil }
        let avgLum = luminanceSamples.reduce(0,+) / Double(luminanceSamples.count)

        // Second pass: gradient detection (simple neighbor diff) & collect edge points
        let gradThreshold = max(12.0, avgLum * 0.08) // adaptive threshold
        for py in stride(from: 1, to: roiH-1, by: stepY) {
            let globalY = roiY + py
            guard globalY+1 < height else { continue }
            let rowPtr = base.advanced(by: globalY * bytesPerRow)
            let nextRowPtr = base.advanced(by: (globalY+1) * bytesPerRow)
            for px in stride(from: 1, to: roiW-1, by: stepX) {
                let globalX = roiX + px
                guard globalX+1 < width else { continue }
                let pPtr = rowPtr.advanced(by: globalX * 4)
                let rightPtr = rowPtr.advanced(by: (globalX+1) * 4)
                let downPtr = nextRowPtr.advanced(by: globalX * 4)
                let lum = luminance(of: pPtr)
                let lumR = luminance(of: rightPtr)
                let lumD = luminance(of: downPtr)
                let gx = abs(lum - lumR)
                let gy = abs(lum - lumD)
                let gmag = gx + gy
                if gmag > gradThreshold {
                    // Store point relative to ROI origin
                    edges.append(CGPoint(x: CGFloat(px), y: CGFloat(py)))
                }
            }
        }
        guard edges.count >= 12 else { return nil }

        // Fit circle using algebraic least squares
        let fit = fitCircle(points: edges)
        guard fit.valid else { return nil }

        // Coverage approximation
        let circumference = 2.0 * Double.pi * Double(fit.radius)
        let coveragePct = min(1.0, Double(edges.count) / max(10.0, circumference * 0.6)) // heuristic scaling

        // Convert center from ROI pixel coords to normalized frame coords
        let centerFrameX = (CGFloat(fit.center.x) + CGFloat(roiX)) / CGFloat(width)
        let centerFrameY = (CGFloat(fit.center.y) + CGFloat(roiY)) / CGFloat(height)
        let radiusNorm = fit.radius / CGFloat(width)
        let valid = coveragePct >= Constants.circleCoverageThreshold
        return CircleResult(center: CGPoint(x: centerFrameX, y: centerFrameY), radius: radiusNorm, coveragePct: coveragePct, valid: valid)
    }

    private func luminance(of ptr: UnsafeRawPointer) -> Double {
        let b = Double(ptr.load(fromByteOffset: 0, as: UInt8.self))
        let g = Double(ptr.load(fromByteOffset: 1, as: UInt8.self))
        let r = Double(ptr.load(fromByteOffset: 2, as: UInt8.self))
        return 0.299*r + 0.587*g + 0.114*b
    }

    private func fitCircle(points: [CGPoint]) -> (center: CGPoint, radius: CGFloat, valid: Bool) {
        // Solve linear system: x^2 + y^2 + A x + B y + C = 0
        // Matrix M * p = b, where p = [A,B,C]^T and b = -(x^2 + y^2)
        var sumX: Double = 0, sumY: Double = 0
        var m11: Double = 0, m12: Double = 0, m13: Double = 0
        var m22: Double = 0, m23: Double = 0
        var m33: Double = 0
        var b1: Double = 0, b2: Double = 0, b3: Double = 0
        for p in points {
            let x = Double(p.x)
            let y = Double(p.y)
            let z = -(x*x + y*y)
            // Accumulate matrix entries for normal equations M^T M and M^T b simplified
            // We'll directly build augmented components for least squares via simple sums
            m11 += x*x; m12 += x*y; m13 += x
            m22 += y*y; m23 += y
            m33 += 1
            b1 += x*z; b2 += y*z; b3 += z
            sumX += x; sumY += y
        }
        // Build normal equation matrix N and rhs R (approximation)
        // N = [[m11, m12, m13],[m12, m22, m23],[m13, m23, m33]] ; R = [b1,b2,b3]
        let N = [[m11, m12, m13],[m12, m22, m23],[m13, m23, m33]]
        var R = [b1, b2, b3]
        // Solve 3x3 via Gaussian elimination
        var A = N
        // Forward elimination
        for i in 0..<3 {
            // Pivot
            var maxRow = i
            var maxVal = abs(A[i][i])
            for r in i+1..<3 {
                let v = abs(A[r][i]); if v > maxVal { maxVal = v; maxRow = r }
            }
            if maxRow != i { A.swapAt(i, maxRow); R.swapAt(i, maxRow) }
            let pivot = A[i][i]
            if abs(pivot) < 1e-8 { return (CGPoint.zero, 0, false) }
            for r in i+1..<3 {
                let factor = A[r][i] / pivot
                for c in i..<3 { A[r][c] -= factor * A[i][c] }
                R[r] -= factor * R[i]
            }
        }
        // Back substitution
        var sol = [Double](repeating: 0, count: 3)
        for i in stride(from: 2, through: 0, by: -1) {
            var s = R[i]
            for c in i+1..<3 { s -= A[i][c] * sol[c] }
            let pivot = A[i][i]
            if abs(pivot) < 1e-8 { return (CGPoint.zero, 0, false) }
            sol[i] = s / pivot
        }
        let Acoef = sol[0], Bcoef = sol[1], Ccoef = sol[2]
        let centerX = -Acoef / 2.0
        let centerY = -Bcoef / 2.0
        let radiusSq = centerX*centerX + centerY*centerY - Ccoef
        if radiusSq <= 0 { return (CGPoint.zero, 0, false) }
        let radius = sqrt(radiusSq)
        return (CGPoint(x: centerX, y: centerY), CGFloat(radius), true)
    }
}
