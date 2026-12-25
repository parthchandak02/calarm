//
//  SmartArmingReport.swift
//  Calarm
//
//  What smart arming did, in words: the status line and decision list in Settings → Alarms,
//  and the line on an event it armed. Word for word the same as Android `SmartArmingReport`.
//  Everything here is pure.
//

import Foundation

nonisolated struct SmartArmingReport: Equatable, Sendable {
    struct Item: Equatable, Identifiable, Sendable {
        let id: String
        let title: String
        let armed: Bool
        let reason: String

        /// The square beside it says whether it rings.
        var detail: String { SmartArming.shortReason(reason) }
        var spoken: String { "\(title), \(armed ? "armed" : "left off"): \(reason)" }
    }

    let status: String
    /// The model's standing answers for upcoming events, soonest first. An event the user has
    /// since set by hand is their decision now, so it is not here.
    let items: [Item]

    static func make(
        candidates: [SmartArmingCandidate],
        decisions: [String: SmartArmingDecision],
        hasDefaultAlarm: Bool,
        rulesKey: String? = nil,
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
                  !SmartArming.needsClassification(decision, inputKey: SmartArming.inputKey(input), rulesKey: rulesKey) else { continue }
            items.append(Item(id: input.occurrenceID, title: input.title, armed: decision.arm, reason: decision.reason))
            if let decidedAt = decision.decidedAt { latest = max(latest ?? decidedAt, decidedAt) }
        }
        let decided = Set(items.map(\.id))
        let waiting = SmartArming.eligible(open, now: now).filter { !decided.contains($0.occurrenceID) }.count
        guard !items.isEmpty || waiting > 0 else {
            return SmartArmingReport(status: nothingToDecide(inWindow), items: [])
        }

        let armed = items.count(where: \.armed)
        var parts: [String] = []
        if !items.isEmpty { parts += ["\(armed) armed", "\(items.count - armed) left off"] }
        if waiting > 0 { parts.append("\(waiting) not checked yet\(hasDefaultAlarm ? " (default alarm rings)" : "")") }
        if let latest { parts.append("checked \(timeText(latest, timeZone: timeZone, locale: locale))") }
        return SmartArmingReport(status: parts.joined(separator: " · "), items: items)
    }

    /// Says who already decided, so an idle feature does not look broken.
    private static func nothingToDecide(_ inWindow: [SmartArmingCandidate]) -> String {
        let byUser = inWindow.count(where: \.hasUserChoice)
        let rest = inWindow.filter { !$0.hasUserChoice }
        let declined = rest.count(where: \.isDeclined)
        let busy = rest.filter { !$0.isDeclined && $0.keepsDefault }.count

        var parts: [String] = []
        if byUser > 0 { parts.append("\(byUser) set by you") }
        if declined > 0 { parts.append("\(declined) declined") }
        if busy > 0 { parts.append("\(busy) only “busy” (default alarm rings)") }
        guard !parts.isEmpty else { return "Nothing to decide right now." }
        return "Nothing to decide: \(parts.joined(separator: " · "))"
    }

    /// Event detail's line for an event the model decided, with the whole reason.
    static func eventNote(_ mark: SmartArmingMark) -> String {
        "\(mark.armed ? "Armed" : "Left off") by smart arming: \(mark.reason)"
    }

    private static func timeText(_ time: TimeInterval, timeZone: TimeZone, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEjmm")
        return formatter.string(from: Date(timeIntervalSince1970: time))
    }
}
