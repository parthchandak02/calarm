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

        let open = inWindow.filter { !$0.hasUserChoice && !$0.isDeclined && !$0.keepsDefault }
            .sorted { $0.input.startDate < $1.input.startDate }
        var items: [Item] = []
        var latest: TimeInterval?
        for input in open.map(\.input) {
            guard let decision = decisions[input.occurrenceID],
                  !SmartArming.needsClassification(decision, inputKey: SmartArming.inputKey(input)) else { continue }
            items.append(Item(id: input.occurrenceID, title: input.title, armed: decision.arm, reason: decision.reason))
            if let decidedAt = decision.decidedAt { latest = max(latest ?? decidedAt, decidedAt) }
        }
        let decided = Set(items.map(\.id))
        let waiting = SmartArming.eligible(open, now: now).filter { !decided.contains($0.occurrenceID) }.count
        guard !items.isEmpty || waiting > 0 else {
            return SmartArmingReport(status: nothingToDecide(inWindow, window: window), items: [])
        }

        let armed = items.count(where: \.armed)
        var sentences: [String] = []
        if !items.isEmpty {
            sentences.append("Armed \(armed) and left \(items.count - armed) off, of the events \(window) you haven’t set yourself.")
        }
        if waiting > 0 {
            sentences.append("Still to check: \(events(waiting)) \(window), the next time CALarm syncs while open.")
            if let defaultAlarm {
                sentences.append("Until then your default alarm (\(defaultAlarm)) rings.")
            }
        }
        if let latest {
            sentences.append("Last decision \(timeText(latest, timeZone: timeZone, locale: locale)).")
        }
        return SmartArmingReport(status: sentences.joined(separator: " "), items: items)
    }

    /// Says who already decided, so an idle feature does not look broken.
    private static func nothingToDecide(_ inWindow: [SmartArmingCandidate], window: String) -> String {
        let byUser = inWindow.count(where: \.hasUserChoice)
        let rest = inWindow.filter { !$0.hasUserChoice }
        let declined = rest.count(where: \.isDeclined)
        let busy = rest.filter { !$0.isDeclined && $0.keepsDefault }.count

        var parts: [String] = []
        if byUser > 0 { parts.append("\(byUser) you set yourself") }
        if declined > 0 { parts.append("\(declined) you declined") }
        if busy > 0 { parts.append("\(busy) shared only as busy, so your default alarm rings") }
        guard !parts.isEmpty else { return "Nothing to decide right now." }
        return "Nothing to decide. Of the \(events(inWindow.count)) \(window), \(parts.joined(separator: ", "))."
    }

    /// Event detail's line for an event the model decided.
    static func eventNote(_ mark: SmartArmingMark, timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        let when = mark.decidedAt.map { " \(timeText($0, timeZone: timeZone, locale: locale))" } ?? ""
        return mark.armed
            ? "Armed by smart arming\(when): \(mark.reason). Turn it off and it stays off."
            : "Left off by smart arming\(when): \(mark.reason). It will not ring unless you add an alarm."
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
