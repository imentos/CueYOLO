// EMAFilter.swift
// Exponential Moving Average for stabilizing detection center.
// Keeps last smoothed value; first update seeds directly.

import CoreGraphics

public final class EMAFilter {
    private let alpha: CGFloat // weight of new value (0-1)
    private var last: CGPoint?

    public init(alpha: Double) {
        // Clamp alpha to sane bounds
        let a = max(0.01, min(0.99, alpha))
        self.alpha = CGFloat(a)
    }

    public func reset() { last = nil }

    public func update(with newValue: CGPoint) -> CGPoint {
        guard let prev = last else {
            last = newValue
            return newValue
        }
        let smoothed = CGPoint(x: prev.x + alpha * (newValue.x - prev.x),
                                y: prev.y + alpha * (newValue.y - prev.y))
        last = smoothed
        return smoothed
    }
}
