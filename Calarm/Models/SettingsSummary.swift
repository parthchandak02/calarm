//
//  SettingsSummary.swift
//  Calarm
//

import Foundation

/// Text for the departure-board Settings: the root's one-line summaries, the Alarms
/// sentence, and the Status verdict.
nonisolated enum SettingsSummary {
    static func offsetTile(_ offset: AlarmOffsetOption) -> String {
        switch offset {
        case .noAlarm: "OFF"
        case .atEventTime: "0"
        case .oneMinute: "1"
        case .fiveMinutes: "5"
        case .tenMinutes: "10"
        case .thirtyMinutes: "30"
        case .sixtyMinutes: "1H"
        case .oneDayBefore: "1D"
        }
    }

    static func snoozeTile(_ snooze: SnoozeDurationOption) -> String {
        "\(snooze.rawValue)"
    }

    static func leadTile(_ lead: LiveActivityLead) -> String {
        switch lead {
        case .off: "OFF"
        case .always: "ALL"
        default: "\(lead.rawValue)"
        }
    }

    /// Settings → Alarms → Ring again if unanswered. Android says the same about its own ring.
    static func reRingFootnote(_ option: ReRingOption) -> String {
        guard option != .off else { return "An alarm rings once, until you stop or snooze it." }
        let after = Int(ReRingPolicy.unansweredAfter / 60) + option.rawValue
        return "If you don’t stop or snooze an alarm, a second one rings \(after) minutes after it, for the next few alarms."
    }

    static func alarmsLine(offset: AlarmOffsetOption, snooze: SnoozeDurationOption, vibrates: Bool) -> String {
        let ring = offset == .noAlarm ? "off" : DepartureBoard.shortOffset(offset)
        return "\(ring) · \(snooze.rawValue)m · \(vibrates ? "vibrate" : "ring")"
    }

    static func alarmsSentence(offset: AlarmOffsetOption, snooze: SnoozeDurationOption, vibrates: Bool) -> String {
        var parts: [String] = []
        switch offset {
        case .noAlarm: parts.append("New events start with no alarm.")
        case .atEventTime: parts.append("New events ring when they start.")
        default: parts.append("New events ring \(offset.title).")
        }
        parts.append("Snooze waits \(snooze.title).")
        if vibrates {
            parts.append("Alarms vibrate instead of ringing.")
        }
        return parts.joined(separator: " ")
    }

    static func calendarsLine(enabled: Int, total: Int, googleConnected: Bool, outlookConnected: Bool = false) -> String {
        let count = total == 0 ? "none" : "\(enabled) of \(total)"
        let services = [googleConnected ? "Google" : nil, outlookConnected ? "Outlook" : nil].compactMap { $0 }
        return ([count] + services).joined(separator: " · ")
    }
}

/// Answers "will my alarms ring?" for Settings → Status. Only states the owner can act on
/// count as problems; everything else is a passing check.
nonisolated enum StatusVerdict {
    enum Fix: Equatable {
        case openSystemSettings
        case retrySync
        case runTestAlarm
    }

    struct Problem: Equatable {
        let title: String
        let detail: String
        let fix: Fix
        /// True when this problem alone means no alarm can ring.
        let blocksAlarms: Bool
    }

    struct Input {
        var alarmsDenied: Bool
        var hasEventSource: Bool
        var googleSyncError: String?
        var outlookSyncError: String? = nil
        var scheduleFailureCount: Int
        var firstScheduleFailure: String?
        var timingLateSeconds: Int?
        var timingEarlySeconds: Int? = nil
        var timingExpectedSeconds: Int = 8
    }

    static func problems(for input: Input) -> [Problem] {
        var problems: [Problem] = []
        if input.alarmsDenied {
            problems.append(Problem(
                title: "Alarms are off for CALarm",
                detail: "iOS Settings → CALarm → Alarms",
                fix: .openSystemSettings,
                blocksAlarms: true
            ))
        }
        if !input.hasEventSource {
            problems.append(Problem(
                title: "No calendar connected",
                detail: "Allow calendar access or connect Google or Outlook",
                fix: .openSystemSettings,
                blocksAlarms: true
            ))
        }
        if let error = input.googleSyncError {
            problems.append(Problem(title: "Google sync failed", detail: error, fix: .retrySync, blocksAlarms: false))
        }
        if let error = input.outlookSyncError {
            problems.append(Problem(title: "Outlook sync failed", detail: error, fix: .retrySync, blocksAlarms: false))
        }
        if input.scheduleFailureCount > 0 {
            let title = input.scheduleFailureCount == 1
                ? "An alarm couldn’t be scheduled"
                : "\(input.scheduleFailureCount) alarms couldn’t be scheduled"
            problems.append(Problem(title: title, detail: input.firstScheduleFailure ?? "", fix: .retrySync, blocksAlarms: false))
        }
        if let late = input.timingLateSeconds {
            problems.append(Problem(
                title: "Test alarm rang late",
                detail: "Rang at \(late)s instead of \(input.timingExpectedSeconds)s",
                fix: .runTestAlarm,
                blocksAlarms: false
            ))
        }
        if let early = input.timingEarlySeconds {
            problems.append(Problem(
                title: "Test alarm rang early",
                detail: "Rang at \(early)s instead of \(input.timingExpectedSeconds)s · set Island to ALL",
                fix: .runTestAlarm,
                blocksAlarms: false
            ))
        }
        return problems
    }

    static func headline(for problems: [Problem]) -> String {
        switch problems.count {
        case 0: "ALL GOOD"
        case 1: "1 PROBLEM"
        default: "\(problems.count) PROBLEMS"
        }
    }

    static func subline(for problems: [Problem], hasUpcomingAlarm: Bool) -> String {
        if problems.contains(where: \.blocksAlarms) { return "Alarms will not ring until this is fixed." }
        if !problems.isEmpty { return "Alarms will still ring." }
        return hasUpcomingAlarm ? "Alarms will ring." : "Nothing is set to ring yet."
    }
}
