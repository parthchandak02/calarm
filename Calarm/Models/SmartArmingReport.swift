//
//  SmartArmingReport.swift
//  Calarm
//
//  What smart arming did, in words: the status line and decision list in Settings → Alarms,
//  and the line on an event it armed. Word for word the same as Android `SmartArmingReport`.
// Everything here is pure.
//

import Foundation

nonisolated struct SmartArmingReport: Equatable, Sendable {
    struct Item: Equatable, Identifiable, Sendable {
        let id: String
        let title: String
        let armed: Bool
        let reason: String

        var detail: String { "\(armed ? "Armed" : "Left off"): \(reason)" }
    }

    let status: String
    /// The model's standing answers for upcoming events, soonest first. An event the user has
    /// since set by hand is their decision now, so it is not here.
    let items: [Item]

    static let collapsedItemCount = 5

    /// `defaultAlarm` is the default's title ("1 minute before"), nil when it is No alarm.
    static func make(
        candidates: [SmartArmingCandidate],
        decisions: [String: SmartArmingDecision],
        defaultAlarm: String?,
        now: Date,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> SmartArmingReport {
        let days = Int(SmartArming.horizon / 86_400)
        let window = "in the next \(days) days"
        let inWindow = candidates.filter {
            $0.input.startDate > now.addingTimeInterval(60) && $0.input.startDate <= now.addingTimeInterval(SmartArming.horizon)
        }
        guard !inWindow.isEmpty else {
            return SmartArmingReport(status: "Nothing to decide: no events \(window).", items: [])
        }

        let open = SmartArming.eligible(inWindow, now: now)
        guard !open.isEmpty else {
            return SmartArmingReport(status: nothingToDecide(inWindow, window: window, defaultAlarm: defaultAlarm), items: [])
        }

        var items: [Item] = []
        var latest: TimeInterval?
        for input in open {
            guard let decision = decisions[input.occurrenceID],
                  !SmartArming.needsClassification(decision, inputKey: SmartArming.inputKey(input)) else { continue }
            items.append(Item(id: input.occurrenceID, title: input.title, armed: decision.arm, reason: decision.reason))
            if let decidedAt = decision.decidedAt { latest = max(latest ?? decidedAt, decidedAt) }
        }
        let armed = items.count(where: \.armed)
        let waiting = open.count - items.count

        var sentences: [String] = []
        if !items.isEmpty {
            sentences.append("Armed \(armed) and left \(items.count - armed) off, of the events \(window) that had no alarm.")
        }
        if waiting > 0 {
            sentences.append("Still to check: \(events(waiting)) \(window), the next time CALarm syncs while open.")
        }
        if let latest {
            sentences.append("Last decision \(timeText(latest, timeZone: timeZone, locale: locale)).")
        }
        return SmartArmingReport(status: sentences.joined(separator: " "), items: items)
    }

    /// Says who already decided, so an idle feature does not look broken.
    private static func nothingToDecide(_ inWindow: [SmartArmingCandidate], window: String, defaultAlarm: String?) -> String {
        let byUser = inWindow.count(where: \.hasUserChoice)
        let rest = inWindow.filter { !$0.hasUserChoice }
        let byDefault = rest.count(where: \.isArmedWithoutModel)
        let declined = rest.count - byDefault

        let alarm = defaultAlarm.map { "your default alarm (\($0))" } ?? "your default alarm"
        var parts: [String] = []
        if byDefault > 0 {
            parts.append("\(byDefault) already \(byDefault == 1 ? "rings" : "ring") from \(alarm)")
        }
        if byUser > 0 { parts.append("\(byUser) you set yourself") }
        if declined > 0 { parts.append("\(declined) you declined") }

        var text = byDefault == inWindow.count && byDefault > 1
            ? "Nothing to decide. All \(byDefault) events \(window) already ring from \(alarm)."
            : "Nothing to decide. Of the \(events(inWindow.count)) \(window), \(parts.joined(separator: ", "))."
        if byDefault > 0 {
            text += " Smart arming only looks at events with no alarm. With the default alarm OFF it would choose, and events it leaves off would not ring."
        }
        return text
    }

    /// Event detail's line for an event the model armed.
    static func eventNote(reason: String, decidedAt: TimeInterval?, timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        let when = decidedAt.map { " \(timeText($0, timeZone: timeZone, locale: locale))" } ?? ""
        return "Armed by smart arming\(when): \(reason). Turn it off and it stays off."
    }

    private static func events(_ count: Int) -> String {
        "\(count) event\(count == 1 ? "" : "s")"
    }

    private static func timeText(_ time: TimeInterval, timeZone: TimeZone, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEjmm")
        return formatter.string(from: Date(timeIntervalSince1970: time))
    }
}
