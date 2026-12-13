//
//  ReRingPolicy.swift
//  Calarm
//
//  Settings → Alarms → Ring again if unanswered (Android `ReRing`). A missed meeting is this
//  app's worst outcome, so a ring nobody stops or snoozes gets one more.
//
//  AlarmKit has no timeout and no "unanswered" callback: an alerting alarm waits for Stop or
//  Snooze (Apple, forums 852856), and nothing wakes the app. So every upcoming calendar ring
//  gets a backup alarm armed at the same time, and the Stop and Snooze intents, which run in
//  CALarm's process, cancel it. What is left rings: an alarm silenced without either intent
//  (side button while locked, a lock-screen touch, FB24407814) or left ringing.
//

import Foundation

nonisolated enum ReRingOption: Int, CaseIterable, Codable, Sendable {
    case off = 0
    case two = 2
    case five = 5
    case ten = 10

    static let defaultOption: ReRingOption = .five

    var tile: String { self == .off ? "OFF" : "\(rawValue)" }

    var title: String { self == .off ? "Off" : "\(rawValue) minutes" }
}

nonisolated enum ReRingPolicy {
    /// How long a ring counts as answered-or-not before its gap starts. Android stops an
    /// unanswered ring here; iOS cannot stop one, so the backup is simply this much later.
    /// The same on both, so the re-ring lands at the same moment on either phone.
    static let unansweredAfter: TimeInterval = 3 * 60

    /// Only the soonest rings get a backup. AlarmKit's alarm limit is undocumented
    /// (`maximumLimitReached`), and a backup must never take the slot of a ring. Later rings
    /// get theirs as they come up, on the next reschedule.
    static let backupLimit = 8

    /// A backup this close to another ring is left out: that ring wakes the user anyway.
    static let coincidenceTolerance: TimeInterval = 60

    /// Derived from the ring's own ID so the Stop and Snooze intents, which know only that
    /// ID, can cancel it.
    static func backupID(for primaryID: UUID) -> UUID {
        AlarmSchedulingHelpers.stableAlarmID(occurrenceID: primaryID.uuidString, offsetRawValue: "rering")
    }

    static func backupFireDate(ring: Date, option: ReRingOption) -> Date? {
        guard option != .off else { return nil }
        return ring.addingTimeInterval(unansweredAfter + TimeInterval(option.rawValue * 60))
    }

    struct Backup: Equatable, Sendable {
        let primaryID: UUID
        let backupID: UUID
        let primaryFireDate: Date
        let fireDate: Date
    }

    /// The backups to hold for these upcoming rings: the soonest `limit` rings, minus any
    /// whose backup lands on another ring.
    static func plan(
        rings: [(id: UUID, fireDate: Date)],
        option: ReRingOption,
        limit: Int = backupLimit
    ) -> [Backup] {
        guard option != .off else { return [] }
        let sorted = rings.sorted { $0.fireDate < $1.fireDate }
        return sorted.prefix(max(0, limit)).compactMap { ring in
            guard let fire = backupFireDate(ring: ring.fireDate, option: option) else { return nil }
            let coincides = sorted.contains { other in
                other.id != ring.id && abs(other.fireDate.timeIntervalSince(fire)) <= coincidenceTolerance
            }
            guard !coincides else { return nil }
            return Backup(primaryID: ring.id, backupID: backupID(for: ring.id), primaryFireDate: ring.fireDate, fireDate: fire)
        }
    }

    /// A backup no longer planned is kept only once its ring has rung (or come early): that
    /// is when it is needed. Before then its ring was moved, disarmed, removed, paused or put
    /// past the limit, or the setting changed, and the backup would ring for nothing.
    static func keepsUnplanned(primaryFireDate: Date, primaryRang: Bool, now: Date) -> Bool {
        primaryRang || primaryFireDate <= now
    }

    static func logText(title: String) -> String { "rang again: \(title)" }
}

/// What CALarm remembers about each backup it armed, keyed by backup UUID.
nonisolated struct ReRingRecord: Codable, Equatable, Sendable {
    let primaryID: String
    let primaryFire: TimeInterval
    let fire: TimeInterval
}
