// Constants.swift
// Central configuration values for CueStick MVP.
// Future: move to a configuration service if dynamic tuning is needed.

import Foundation

public enum Constants {
    // Performance budgets
    public static let inferenceTimeBudgetMs: Double = 10.0
    public static let fallbackTriggerConsecutive: Int = 5
    public static let lockStableFramesTarget: Int = 10

    // Circle validation
    public static let circleCoverageThreshold: Double = 0.70

    // Smoothing
    public static let emaAlpha: Double = 0.4
}
