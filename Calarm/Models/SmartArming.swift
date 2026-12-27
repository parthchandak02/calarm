//
//  SmartArming.swift
//  Calarm
//
//  Settings → Alarms → Smart arming: while it is on, the on-device language model decides
//  which upcoming events ring, whatever the default alarm is (owner's call, 2026-12-24; until
//  1.0.5 it could only add alarms). A yes rings at the default alarm's time, a no is silent.
//
//  A silent meeting is this app's worst outcome, so a no counts only when the model really
//  gave one about this exact event. No answer yet, a refusal, a failure, a timeout, a model
//  that went away, an event that changed since, or one shared only as "busy" all leave the
//  default alarm ringing. An event the user set by hand keeps their choice.
//
//  Everything here is pure; the model sits behind `SmartArmingClassifier`.
//

import Foundation

/// What the calendar says about the user's part in an event, beyond its title and time.
/// Every field is optional: a source that cannot say leaves it out of the prompt.
nonisolated struct MeetingFacts: Equatable, Sendable {
    var attendeeCount: Int?
    var isOrganizer: Bool?
    /// The user's own answer, in words: `accepted`, `maybe` or `not answered`.
    var response: String?
    var isRecurring: Bool?
    var showsAsFree: Bool?
}

/// The only event data the model sees.
nonisolated struct SmartArmingInput: Equatable, Sendable {
    let occurrenceID: String
    let title: String
    let calendarTitle: String
    let startDate: Date
    let durationMinutes: Int
    let facts: MeetingFacts
    let isBusyOnly: Bool
}

/// One event the store could hand to the model, with what decides whether it may.
nonisolated struct SmartArmingCandidate: Equatable, Sendable {
    let input: SmartArmingInput
    /// The user armed, disarmed, paused or re-timed it by hand.
    let hasUserChoice: Bool
    let isDeclined: Bool
    /// How long before the start it rings without the model (the default alarm, say), or nil
    /// when nothing else rings it.
    let leadWithoutModel: TimeInterval?
    /// How long before the start it rings as things stand, a stored yes included.
    var currentLead: TimeInterval?

    /// Its title is hidden, so the model has nothing to judge: it may add an alarm here, but
    /// never take the default one away.
    var keepsDefault: Bool { input.isBusyOnly && leadWithoutModel != nil }
}

/// What the model's answer does to one event right now.
nonisolated enum SmartArmingEffect: Equatable, Sendable {
    case none
    case armed
    case silenced
}

/// The model's answer as the schedule and the event page show it, only while it decides.
nonisolated struct SmartArmingMark: Equatable, Sendable {
    let armed: Bool
    let reason: String

    /// The row's square and "off" label already say whether it rings.
    var rowText: String { SmartArming.shortReason(reason) }
    var spoken: String { armed ? "armed by smart arming: \(reason)" : "left off by smart arming: \(reason)" }
}

nonisolated struct SmartArmingDecision: Codable, Equatable, Sendable {
    let arm: Bool
    let reason: String
    /// `SmartArming.inputKey` of the event the model saw. A skip is asked again once it changes.
    let inputKey: String
    /// Unix time of the answer. Nil for answers saved before 1.0.5.
    var decidedAt: TimeInterval?
    /// Whether a skip may silence the default alarm. Nil for answers saved before 1.0.5, when
    /// a skip promised to change nothing; those are asked again.
    var maySilence: Bool?
    /// `SmartArming.rulesKey` of the user's rules at the time; nil when there were none.
    var rulesKey: String?
}

/// A choice the user made by hand, shown to the model so it follows their habits.
nonisolated struct SmartArmingExample: Codable, Equatable, Sendable {
    let title: String
    let armed: Bool
}

nonisolated struct SmartArmingVerdict: Equatable, Sendable {
    let arm: Bool
    let reason: String
}

/// The on-device model. Tests use a stub.
nonisolated protocol SmartArmingClassifier: Sendable {
    func classify(prompt: String) async throws -> SmartArmingVerdict
}

/// Whether the device's model can be used, in the words Settings shows.
nonisolated enum SmartArmingAvailability: Equatable, Sendable {
    case available
    case deviceNotEligible
    case intelligenceOff
    case modelNotReady
    case unavailable

    var isAvailable: Bool { self == .available }

    var note: String {
        switch self {
        case .available: "On-device AI picks which events ring. It can be wrong. What you set yourself always wins."
        case .deviceNotEligible: "Needs an iPhone that supports Apple Intelligence."
        case .intelligenceOff: "Turn on Apple Intelligence in iOS Settings to use this."
        case .modelNotReady: "Apple Intelligence is still getting ready. Try again later."
        case .unavailable: "Apple Intelligence isn’t available right now."
        }
    }
}

nonisolated enum SmartArming {
    /// Only events this close are classified; a later one is picked up by a later sync.
    static let horizon: TimeInterval = 7 * 86_400
    /// Requests per sync, nearest event first, so a long calendar never keeps the model busy.
    static let perRunLimit = 12
    static let exampleLimit = 10
    static let requestTimeout: Duration = .seconds(20)
    static let reasonLimit = 48
    /// What fits on one line beside the sparkle in a schedule row.
    static let shortReasonLimit = 18
    static let titleLimit = 80
    static let ruleLimit = 10
    static let ruleLengthLimit = 80

    /// Part of `inputKey`: raise it when `criteria` changes, so a "no" given under the old wording
    /// stops silencing and is asked again. The same number as Android.
    static let criteriaVersion = "2"

    /// The rules, word for word the same as Android `SmartArming.CRITERIA`.
    static let criteria = """
        You decide whether a calendar event deserves a loud alarm so the person does not miss it.
        Arm:
        - live meetings with other people: 1:1s, reviews, interviews, client calls, standups, team meetings
        - appointments with a person or business: doctor, dentist, therapy, vet, haircut, school pickup, car service
        - travel departures
        - ceremonies and events the person attends: weddings, recitals, booked classes
        - hard deadlines
        - taking medicine: pills, medication, insulin, injections
        Skip:
        - all-day or very long blocks: vacation, out of office, holidays
        - personal reminders and to-dos: water plants, birthdays, errands
        - commute or travel-time blocks
        - focus or heads-down time
        - holds and tentative placeholders
        - events shown as free
        - optional or recorded broadcasts, and webinars with hundreds of invitees
        Personal appointments get an alarm too. An event that repeats is not a reason to skip. When the person's past choices include a similar event, follow them.
        """

    static let instructions = criteria + " Give the reason in under 8 words."

    /// The user's rules go last in the instructions: in the prompt itself the model followed
    /// far fewer of them (scripts/smart-arming-eval, rules_eval.py).
    static func instructions(rules: [String]) -> String {
        guard !rules.isEmpty else { return instructions }
        return instructions + "\nThe person's own rules come before everything above:\n" + rules.map { "- \($0)" }.joined(separator: "\n")
    }

    // MARK: Applying decisions

    /// `modelAvailable` is false when the model can no longer be asked: its yeses stand, its
    /// noes stop silencing.
    static func effect(
        hasUserChoice: Bool,
        isDeclined: Bool,
        enabled: Bool,
        modelAvailable: Bool,
        decision: SmartArmingDecision?
    ) -> SmartArmingEffect {
        guard enabled, !hasUserChoice, !isDeclined, let decision else { return .none }
        if decision.arm { return .armed }
        return modelAvailable && decision.maySilence == true ? .silenced : .none
    }

    static func offsets<Offset>(_ base: [Offset], effect: SmartArmingEffect, autoOffset: Offset) -> [Offset] {
        switch effect {
        case .none: base
        case .armed: base.isEmpty ? [autoOffset] : base
        case .silenced: []
        }
    }

    // MARK: Choosing what to ask

    /// Upcoming, in the horizon, untouched by the user and not declined. Nearest first. One
    /// whose alarm is about to ring or has rung is left alone: a late "no" would cancel a
    /// ringing or snoozed alarm.
    static func eligible(_ candidates: [SmartArmingCandidate], now: Date, horizon: TimeInterval = SmartArming.horizon) -> [SmartArmingInput] {
        candidates
            .filter { candidate in
                let start = candidate.input.startDate
                let ring = start.addingTimeInterval(-max(candidate.leadWithoutModel ?? 0, candidate.currentLead ?? 0))
                return ring > now.addingTimeInterval(60)
                    && start <= now.addingTimeInterval(horizon)
                    && !candidate.hasUserChoice
                    && !candidate.isDeclined
                    && !candidate.keepsDefault
            }
            .map(\.input)
            .sorted { $0.startDate < $1.startDate }
    }

    /// An arm is final until the user overrides it or changes their rules, so the model can
    /// never take one back by itself. A skip is also asked again once the event changes.
    static func needsClassification(_ decision: SmartArmingDecision?, inputKey: String, rulesKey: String?) -> Bool {
        guard let decision, decision.rulesKey == rulesKey else { return true }
        if decision.arm { return false }
        return decision.maySilence == nil || decision.inputKey != inputKey
    }

    /// New answers over stored ones, except that a stored arm is only replaced by an answer
    /// given under other rules.
    static func merged(
        _ stored: [String: SmartArmingDecision],
        with fresh: [String: SmartArmingDecision],
        keeping ids: Set<String>
    ) -> [String: SmartArmingDecision] {
        var result = stored.filter { ids.contains($0.key) }
        for (id, decision) in fresh where ids.contains(id) {
            if let old = result[id], old.arm, old.rulesKey == decision.rulesKey { continue }
            result[id] = decision
        }
        return result
    }

    /// FNV-1a over every field the prompt uses and the version of the criteria, stable across launches (`Hasher` is not).
    static func inputKey(_ input: SmartArmingInput) -> String {
        let facts = input.facts
        let canonical = [
            input.title,
            input.calendarTitle,
            String(Int(input.startDate.timeIntervalSince1970)),
            String(input.durationMinutes),
            facts.attendeeCount.map(String.init) ?? "-",
            facts.isOrganizer.map { $0 ? "1" : "0" } ?? "-",
            facts.response ?? "-",
            facts.isRecurring.map { $0 ? "1" : "0" } ?? "-",
            facts.showsAsFree.map { $0 ? "1" : "0" } ?? "-",
            input.isBusyOnly ? "1" : "0",
            criteriaVersion,
        ].joined(separator: "\u{1F}")
        return fnv1a(canonical)
    }

    private static func fnv1a(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }

    // MARK: The user's rules

    /// Nil without rules, so answers from before rules existed still count.
    static func rulesKey(_ rules: [String]) -> String? {
        rules.isEmpty ? nil : fnv1a(rules.joined(separator: "\u{1F}"))
    }

    /// The rules with one more, or unchanged when it is empty, already there or one too many.
    static func addingRule(_ raw: String, to rules: [String]) -> [String] {
        let rule = clipped(
            raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " "),
            to: ruleLengthLimit
        )
        guard !rule.isEmpty, rules.count < ruleLimit,
              !rules.contains(where: { $0.caseInsensitiveCompare(rule) == .orderedSame }) else { return rules }
        return rules + [rule]
    }

    /// Stored answers without the skips whose event or the user's rules have changed since, so
    /// it rings by default until the model has seen it as it is now.
    static func droppingStaleSkips(
        _ stored: [String: SmartArmingDecision],
        for inputs: [SmartArmingInput],
        rulesKey: String?
    ) -> [String: SmartArmingDecision] {
        var result = stored.filter { $0.value.arm || $0.value.rulesKey == rulesKey }
        for input in inputs {
            if let decision = stored[input.occurrenceID], !decision.arm, decision.inputKey != inputKey(input) {
                result[input.occurrenceID] = nil
            }
        }
        return result
    }

    /// Fresh answers that still describe an open event. The event may have been edited while the
    /// model was thinking, and a "no" to what it used to be must not silence what it is now. A
    /// "yes" stands: at worst it rings. An answer given under rules the user has changed since
    /// says nothing about the new ones.
    static func current(
        _ fresh: [String: SmartArmingDecision],
        for open: [SmartArmingInput],
        rulesKey: String?
    ) -> [String: SmartArmingDecision] {
        let keys = Dictionary(open.map { ($0.occurrenceID, inputKey($0)) }, uniquingKeysWith: { first, _ in first })
        return fresh.filter { id, decision in
            guard let key = keys[id], decision.rulesKey == rulesKey else { return false }
            return decision.arm || decision.inputKey == key
        }
    }

    /// Titles calendars put in place of one they hide or that was never given. The model has
    /// nothing to judge by, so its no must not silence these; the same list as Android.
    static func hidesTitle(_ title: String) -> Bool {
        placeholderTitles.contains(title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static let placeholderTitles: Set<String> = [
        "", "busy", "untitled", "(no title)", "no title", "private", "private event", "private appointment", "private meeting",
    ]

    // MARK: Prompt

    /// Fewer examples on a small context window. The 3B model's is 4096 tokens on iOS 26.0–26.3.
    static func exampleCount(contextSize: Int) -> Int {
        max(0, min(exampleLimit, (contextSize - 1_500) / 150))
    }

    static func prompt(
        for input: SmartArmingInput,
        examples: [SmartArmingExample],
        timeZone: TimeZone = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEEE HH:mm"

        var lines = [
            "Event: \"\(clipped(input.title, to: titleLimit))\"",
            "Calendar: \(clipped(input.calendarTitle, to: titleLimit))",
            "When: \(formatter.string(from: input.startDate)), \(input.durationMinutes) min",
        ]
        let facts = input.facts
        if input.isBusyOnly {
            lines.append("Only shared as busy; the real title is hidden.")
        }
        if let count = facts.attendeeCount {
            lines.append("People invited: \(count)")
        }
        if let organizer = facts.isOrganizer {
            lines.append(organizer ? "The person organised it." : "Someone else organised it.")
        }
        if let response = facts.response {
            lines.append("Their answer: \(response)")
        }
        if facts.isRecurring == true {
            lines.append("It repeats.")
        }
        if facts.showsAsFree == true {
            lines.append("Shown as free time.")
        }
        if !examples.isEmpty {
            lines.append("Their past choices:")
            lines.append(contentsOf: examples.map {
                "- \($0.armed ? "armed" : "no alarm"): \"\(clipped($0.title, to: titleLimit))\""
            })
        }
        lines.append("Should this event get an alarm?")
        return lines.joined(separator: "\n")
    }

    /// One short line, or a plain label when the model gave nothing usable.
    static func cleanReason(_ raw: String) -> String {
        let oneLine = raw
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".\"")))
        guard !oneLine.isEmpty else { return "picked by the on-device model" }
        return clipped(oneLine, to: reasonLimit)
    }

    /// The first part of a long reason, for lists; the event page has all of it. Done when
    /// showing, not in the prompt: an arm is never asked again, so its stored reason stays long.
    static func shortReason(_ reason: String) -> String {
        var short = reason
        for separator in [", ", "; ", " (", " with "] where short.count > shortReasonLimit {
            if let range = short.range(of: separator), short[..<range.lowerBound].count >= 3 {
                short = String(short[..<range.lowerBound])
            }
        }
        return short
    }

    // MARK: Learning from the user's choices

    /// The newest choice per title, oldest first, at most `limit`.
    static func recording(_ example: SmartArmingExample, into examples: [SmartArmingExample], limit: Int = exampleLimit) -> [SmartArmingExample] {
        let title = example.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return examples }
        var result = examples.filter { $0.title.caseInsensitiveCompare(title) != .orderedSame }
        result.append(SmartArmingExample(title: title, armed: example.armed))
        if result.count > limit {
            result.removeFirst(result.count - limit)
        }
        return result
    }

    // MARK: Running

    /// Asks the model about each input in turn, nearest first, up to `limit`. Any error,
    /// refusal or timeout leaves that event without a decision, so nothing changes for it.
    static func run(
        _ inputs: [SmartArmingInput],
        examples: [SmartArmingExample],
        rulesKey: String? = nil,
        classifier: some SmartArmingClassifier,
        limit: Int = perRunLimit,
        timeout: Duration = requestTimeout
    ) async -> [String: SmartArmingDecision] {
        var decisions: [String: SmartArmingDecision] = [:]
        for input in inputs.prefix(limit) {
            if Task.isCancelled { break }
            let text = Self.prompt(for: input, examples: examples)
            guard let answer = await Self.answer(to: text, classifier: classifier, timeout: timeout) else { continue }
            decisions[input.occurrenceID] = SmartArmingDecision(
                arm: answer.arm,
                reason: cleanReason(answer.reason),
                inputKey: inputKey(input),
                decidedAt: Date().timeIntervalSince1970,
                maySilence: !input.isBusyOnly,
                rulesKey: rulesKey
            )
        }
        return decisions
    }

    private static func answer(
        to prompt: String,
        classifier: some SmartArmingClassifier,
        timeout: Duration
    ) async -> SmartArmingVerdict? {
        let request = Task { try await classifier.classify(prompt: prompt) }
        let timer = Task {
            try? await Task.sleep(for: timeout)
            request.cancel()
        }
        defer { timer.cancel() }
        return try? await request.value
    }

    private static func clipped(_ text: String, to limit: Int) -> String {
        text.count <= limit ? text : String(text.prefix(limit - 1)) + "…"
    }
}
