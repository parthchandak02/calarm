//
//  LiveActivityPresentation.swift
//  CalarmShared
//
//  The words and links the Live Activity shows (Lock Screen, Dynamic Island, Watch), kept
//  apart from the SwiftUI views so they are tested.
//

import Foundation

nonisolated enum LiveActivityPresentation {
    /// AlarmKit's presentation mode, without AlarmKit.
    enum Mode: Equatable {
        case countdown(fireDate: Date)
        case paused(total: TimeInterval, elapsed: TimeInterval)
        case alert
    }

    static func title(_ metadataTitle: String?) -> String {
        metadataTitle ?? "Alarm"
    }

    /// The meeting's start. Without it a countdown that outlived its meeting reads as a
    /// phantom event; with it, it explains itself.
    static func startLabel(eventStartTimestamp: TimeInterval?) -> String? {
        guard let eventStartTimestamp else { return nil }
        return time(Date(timeIntervalSince1970: eventStartTimestamp)).uppercased()
    }

    /// "RINGS 8:50 AM", "SNOOZED", "PAUSED", or "RINGING".
    static func stateLabel(_ mode: Mode, eventStartTimestamp: TimeInterval?) -> String {
        switch mode {
        case .countdown(let fireDate):
            if let eventStartTimestamp,
               AlarmSchedulingHelpers.isSnoozeCountdown(
                   countdownFireDate: fireDate,
                   eventStart: Date(timeIntervalSince1970: eventStartTimestamp)
               ) {
                return "SNOOZED"
            }
            return "RINGS \(time(fireDate))".uppercased()
        case .paused:
            return "PAUSED"
        case .alert:
            return "RINGING"
        }
    }

    /// Tapping the Live Activity opens the event in CALarm.
    static func deepLinkURL(eventID: String?) -> URL? {
        guard let eventID else { return nil }
        return CalarmDeepLink.eventURL(occurrenceID: eventID)
    }

    /// Time left on a paused countdown, never negative.
    static func pausedRemaining(total: TimeInterval, elapsed: TimeInterval) -> TimeInterval {
        max(0, total - elapsed)
    }

    /// How full the minimal Island ring is while paused (1 is full).
    static func pausedProgress(total: TimeInterval, elapsed: TimeInterval) -> Double? {
        guard total > 0 else { return nil }
        return max(0, 1 - elapsed / total)
    }

    /// The countdown's text when it is not ticking digits: "NOW" once the ring time is
    /// reached, "RINGING" (or "NOW" in the compact pill) while it rings. Nil means show the
    /// ticking timer.
    static func countdownWord(_ mode: Mode, now: Date, compact: Bool) -> String? {
        switch mode {
        case .countdown(let fireDate):
            return fireDate.timeIntervalSince(now) <= 0 ? "NOW" : nil
        case .paused:
            return nil
        case .alert:
            return compact ? "NOW" : "RINGING"
        }
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}
