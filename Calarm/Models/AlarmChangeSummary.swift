//
//  AlarmChangeSummary.swift
//  Calarm
//

import Foundation

/// What a calendar sync did to alarms the user had armed. A meeting moved or deleted in the
/// calendar moves or drops its alarm without a word, and a silent change is how a meeting
/// gets missed. Same rule as Android `AlarmChangeSummary`.
nonisolated enum AlarmChangeSummary {
    struct Ring: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable {
            case event
            case test
            case snooze
        }

        let occurrenceID: String
        let title: String
        let ringDate: Date
        var kind: Kind = .event
        /// Kept so a cold launch can match a moved meeting (`RemovedAlarmPolicy`). Nil in
        /// baselines stored before 1.0.3.
        var startDate: Date? = nil
        var endDate: Date? = nil
    }

    enum Change: Equatable, Sendable {
        case moved(title: String, from: Date, to: Date)
        case removed(title: String, was: Date)
    }

    struct Notice: Equatable, Sendable {
        let title: String
        let lines: [String]
    }

    /// Calendar clocks differ by fractions of a second between sources, and an EventKit copy
    /// replaced by its Google twin lands in the same minute.
    static let minimumShift: TimeInterval = 60

    /// `previous`: the rings the app last scheduled; `current`: the rings after this sync;
    /// `moved`: `EventContinuity.carriedSettings`, old occurrence ID → new.
    ///
    /// Each meeting is compared by its next ring only: one with two alarms that moved is one
    /// change, not two. A meeting whose ID changed without an armed setting to carry (armed by
    /// the default) is matched like `EventContinuity` does, by title within a day, among
    /// occurrences that were not there before; otherwise it would read "removed" while it
    /// still rings.
    static func changes(previous: [Ring], current: [Ring], moved: [String: String], now: Date) -> [Change] {
        let previousNext = nextRings(previous, now: now)
        let currentNext = nextRings(current, now: now)
        let previousIDs = Set(previous.map(\.occurrenceID))
        let currentIDs = Set(current.filter { $0.kind == .event }.map(\.occurrenceID))
        var taken = Set<String>()
        var result: [Change] = []

        for old in previousNext.values.sorted(by: { $0.ringDate < $1.ringDate }) {
            let target: String?
            if currentIDs.contains(old.occurrenceID) {
                target = old.occurrenceID
            } else if let carried = moved[old.occurrenceID], currentIDs.contains(carried), !taken.contains(carried) {
                target = carried
            } else {
                target = currentNext.values
                    .filter {
                        !previousIDs.contains($0.occurrenceID)
                            && !taken.contains($0.occurrenceID)
                            && $0.title == old.title
                            && abs($0.ringDate.timeIntervalSince(old.ringDate)) <= EventContinuity.maximumMove
                    }
                    .min { abs($0.ringDate.timeIntervalSince(old.ringDate)) < abs($1.ringDate.timeIntervalSince(old.ringDate)) }?
                    .occurrenceID
            }
            if let target { taken.insert(target) }

            guard let target, let new = currentNext[target] else {
                result.append(.removed(title: old.title, was: old.ringDate))
                continue
            }
            if abs(new.ringDate.timeIntervalSince(old.ringDate)) >= minimumShift {
                result.append(.moved(title: old.title, from: old.ringDate, to: new.ringDate))
            }
        }
        return result
    }

    /// "Standup moved: now rings 10:25 (was 9:55)" / "Standup removed: it will not ring".
    static func line(_ change: Change, time: (Date) -> String) -> String {
        switch change {
        case .moved(let title, let from, let to):
            "\(title) moved: now rings \(time(to)) (was \(time(from)))"
        case .removed(let title, _):
            "\(title) removed: it will not ring"
        }
    }

    /// One change is the whole notification; several are counted, one line each.
    static func notice(for changes: [Change], time: (Date) -> String) -> Notice? {
        switch changes.count {
        case 0: nil
        case 1: Notice(title: line(changes[0], time: time), lines: [])
        default: Notice(title: "\(changes.count) alarms changed", lines: changes.map { line($0, time: time) })
        }
    }

    /// Snoozes and test alarms are the user's own doing, and a ring already past is history.
    private static func nextRings(_ rings: [Ring], now: Date) -> [String: Ring] {
        var next: [String: Ring] = [:]
        for ring in rings where ring.kind == .event && ring.ringDate > now {
            if let existing = next[ring.occurrenceID], existing.ringDate <= ring.ringDate { continue }
            next[ring.occurrenceID] = ring
        }
        return next
    }
}
