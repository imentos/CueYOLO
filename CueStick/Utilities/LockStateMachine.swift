// LockStateMachine.swift
// Handles Detecting -> Locking -> Locked transitions based on smoothed center stability & heuristics.

import CoreGraphics
import Foundation

public enum LockState: Equatable {
    case detecting
    case locking(progress: Int, target: Int)
    case locked(center: CGPoint)
}

public final class LockStateMachine {
    private(set) public var state: LockState = .detecting
    private var stableFrames: Int = 0
    private var failedFrames: Int = 0
    private var lastCenter: CGPoint?

    private let targetStableFrames: Int
    private let jitterRadius: CGFloat = 0.02 // normalized distance tolerance
    private let allowedFailAfterLocked = 3

    public init(targetStableFrames: Int = Int(Constants.lockStableFramesTarget)) {
        self.targetStableFrames = targetStableFrames
    }

    public func reset() {
        state = .detecting
        stableFrames = 0
        failedFrames = 0
        lastCenter = nil
    }

    public func update(smoothedCenter: CGPoint?, heuristicsPass: Bool) {
        guard let c = smoothedCenter, heuristicsPass else {
            if case .locked = state {
                failedFrames += 1
                if failedFrames >= allowedFailAfterLocked { reset() }
            } else {
                stableFrames = 0
                state = .detecting
            }
            return
        }
        defer { lastCenter = c }

        var isStable = true
        if let prev = lastCenter {
            let dx = c.x - prev.x
            let dy = c.y - prev.y
            let dist = sqrt(dx*dx + dy*dy)
            isStable = dist <= jitterRadius
        }
        if isStable {
            stableFrames += 1
            failedFrames = 0
        } else {
            if case .locked = state {
                failedFrames += 1
                if failedFrames >= allowedFailAfterLocked { reset() }
            } else {
                stableFrames = 0
            }
        }
        switch state {
        case .detecting:
            if stableFrames > 0 { state = .locking(progress: stableFrames, target: targetStableFrames) }
        case .locking:
            if stableFrames >= targetStableFrames { state = .locked(center: c) }
            else { state = .locking(progress: stableFrames, target: targetStableFrames) }
        case .locked:
            break
        }
    }
}
