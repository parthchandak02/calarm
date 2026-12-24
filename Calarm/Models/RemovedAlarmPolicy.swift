//
//  RemovedAlarmPolicy.swift
//  Calarm
//

import Foundation

/// Which occurrences left the calendar this sync, so their alarms can be cancelled.
///
/// The old rule compared against the events in memory, which are empty after a cold launch
/// or a background refresh, the very syncs that find a meeting moved or cancelled on the
/// web. Its alarm was then an orphan, and `AlarmEngine.reconcileOrphanAlarms` keeps future
/// orphans, so the meeting rang at its old time. The stored baseline of the last scheduled
/// rings stands in for memory now.
///
/// Absence is believed only from a source that fetched this sync: a failed Google or Outlook
/// fetch, or EventKit without access, cancels nothing (fail open). A source that came back
/// empty while it had several armed events before is treated as a bad fetch too. A source the
/// user disconnected or switched off is the exception: its absence is what they asked for.
nonisolated enum RemovedAlarmPolicy {
    /// A source that drops from this many armed events to none is distrusted. One is allowed
    /// to go: a user who deletes their only meeting expects its alarm gone.
    static let suspiciousEmptyCount = 2

    static func source(ofOccurrenceID id: String) -> CalendarSource {
        if id.hasPrefix("google.") { return .google }
        if id.hasPrefix("outlook.") { return .outlook }
        return .eventKit
    }

    /// The occurrences behind the stored rings, one per meeting, within the fetch window. A
    /// ring stored before start and end were recorded stands in with its ring time, which is
    /// never later than the start.
    static func occurrences(
        from baseline: [AlarmChangeSummary.Ring],
        horizonEnd: Date
    ) -> [EventContinuity.Occurrence] {
        var seen = Set<String>()
        var result: [EventContinuity.Occurrence] = []
        for ring in baseline.sorted(by: { $0.ringDate < $1.ringDate }) where ring.kind == .event {
            guard !seen.contains(ring.occurrenceID) else { continue }
            let start = ring.startDate ?? ring.ringDate
            guard start <= horizonEnd else { continue }
            seen.insert(ring.occurrenceID)
            result.append(EventContinuity.Occurrence(
                id: ring.occurrenceID,
                title: ring.title,
                startDate: start,
                endDate: ring.endDate ?? start
            ))
        }
        return result
    }

    /// Sources whose missing events are really gone.
    static func trustedSources(
        previous: Set<String>,
        current: Set<String>,
        fetched: Set<CalendarSource>,
        switchedOff: Set<CalendarSource> = []
    ) -> Set<CalendarSource> {
        fetched.filter { source in
            let before = previous.filter { Self.source(ofOccurrenceID: $0) == source }.count
            let after = current.filter { Self.source(ofOccurrenceID: $0) == source }.count
            return !(after == 0 && before >= suspiciousEmptyCount)
        }.union(switchedOff)
    }

    /// Upcoming rings of events a sync could not check. They stay in the baseline: dropping
    /// them, as a launch before Google signs in did, made the next good sync blind to a meeting
    /// that had moved, and its old alarm rang.
    static func unverified(
        _ rings: [AlarmChangeSummary.Ring],
        current: Set<String>,
        trusted: Set<CalendarSource>,
        now: Date
    ) -> [AlarmChangeSummary.Ring] {
        rings.filter {
            $0.kind == .event
                && $0.ringDate > now
                && !current.contains($0.occurrenceID)
                && !trusted.contains(source(ofOccurrenceID: $0.occurrenceID))
        }
    }

    /// IDs in `previous` and not in `current`, from sources whose absence can be trusted.
    static func removedIDs(
        previous: Set<String>,
        current: Set<String>,
        fetched: Set<CalendarSource>,
        switchedOff: Set<CalendarSource> = []
    ) -> Set<String> {
        let trusted = trustedSources(previous: previous, current: current, fetched: fetched, switchedOff: switchedOff)
        return previous.subtracting(current).filter { trusted.contains(source(ofOccurrenceID: $0)) }
    }
}
