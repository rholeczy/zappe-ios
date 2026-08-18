//
//  Haptics.swift
//  Zappe
//
//  Lightweight wrapper around UIKit haptic feedback generators.
//

import UIKit

enum Haptics {
    /// Light tap, e.g. when a swipe crosses the action threshold.
    static func light() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }

    /// Medium tap, e.g. keep / undo actions.
    static func medium() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }

    /// Rigid tap, e.g. zap (delete) action.
    static func rigid() {
        let generator = UIImpactFeedbackGenerator(style: .rigid)
        generator.impactOccurred()
    }

    /// Notification feedback (success / warning / error).
    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(type)
    }
}
