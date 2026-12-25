//
//  ScheduleEventSourcePolicy.swift
//  Calarm
//

import Foundation

/// Pure rules about where schedule data comes from and how the sources combine.
///
/// Everything here is `nonisolated` on purpose. This target sets
/// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, so an unannotated `static func` is
/// MainActor-isolated and cannot be called from a `map` closure or a background context
/// without a warning that becomes an error under the Swift 6 language mode. These are
/// functions over value types with no state, so isolating them buys nothing.
enum ScheduleEventSourcePolicy {
    nonisolated static func hasEventSource(
        eventKitFullAccess: Bool,
        googleConnected: Bool,
        outlookConnected: Bool = false
    ) -> Bool {
        eventKitFullAccess || googleConnected || outlookConnected
    }

    /// Google events to carry into a sync that could not fetch Google.
    ///
    /// At cold launch the first sync runs before GoogleSignIn has restored the session, so
    /// Google reads as signed out. Dropping its events then cancelled every Google alarm
    /// as "removed" until something happened to trigger another sync. While the user still
    /// wants Google, keep what was last fetched: a stale alarm beats a missed meeting.
    nonisolated static func retainedGoogleEvents(
        current: [ScheduleEvent],
        googleWanted: Bool,
        googleFetched: Bool
    ) -> [ScheduleEvent] {
        retainedEvents(current: current, source: .google, wanted: googleWanted, fetched: googleFetched)
    }

    /// The same rule for any direct source. Outlook restores its sign-in synchronously, so
    /// for it this mostly covers a lapsed sign-in: the user still wants Outlook, the app
    /// cannot read it, and keeping the last-known events beats silently cancelling them.
    nonisolated static func retainedEvents(
        current: [ScheduleEvent],
        source: CalendarSource,
        wanted: Bool,
        fetched: Bool
    ) -> [ScheduleEvent] {
        guard wanted, !fetched else { return [] }
        return current.filter { $0.source == source }
    }

    /// Combines the two calendar sources into one schedule, dropping duplicates.
    ///
    /// Pure and sorted, so the merge rules are testable without EventKit, AlarmKit or a
    /// network. That matters more than it sounds: this function decides how many alarms
    /// a meeting gets, and it used to live inline in `ScheduleStore.reload()` where
    /// nothing could reach it.
    ///
    /// **Google wins every collision.** It is the fresher source when connected, and it
    /// carries fields EventKit does not. Except when that copy was declined and another was
    /// not: invited on two accounts, declined on one, the meeting is still on.
    ///
    /// Two independent dedup passes, because one is not enough:
    ///
    /// 1. **By source identity**, upstream of here — `CalendarService.isGoogleMirroredCalendar`
    ///    drops EventKit calendars whose account looks Google-shaped.
    /// 2. **By title and start time**, here. Pass 1 string-matches
    ///    `calendar.source.title`, which the user can rename. A Google account added to
    ///    iOS as a generic CalDAV entry titled "Work" does not match it, so the same
    ///    meeting arrives through both paths with two different identifiers, becomes two
    ///    `ScheduleEvent`s with two different `stableAlarmID`s, and rings twice with two
    ///    independent bell toggles. This pass is what stops that.
    ///
    /// Start times are compared at minute resolution. The two sources disagree by
    /// sub-second amounts for the same meeting, so exact `Date` equality would let every
    /// duplicate through.
    ///
    /// **Outlook ranks between them.** It is a direct source like Google, so it beats the
    /// EventKit mirror of the same Exchange account; but a meeting someone was invited to on
    /// both Google and Outlook is one meeting, and Google keeps it so its alarm setting stays
    /// where it was.
    nonisolated static func merge(
        eventKit: [ScheduleEvent],
        google: [ScheduleEvent],
        outlook: [ScheduleEvent] = []
    ) -> [ScheduleEvent] {
        var merged = google
        var positions = Dictionary(
            google.enumerated().map { (collisionKey(for: $0.element), $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        for event in outlook + eventKit {
            let key = collisionKey(for: event)
            if let position = positions[key] {
                if merged[position].isDeclined, !event.isDeclined { merged[position] = event }
                continue
            }
            positions[key] = merged.count
            merged.append(event)
        }

        return merged.sorted { $0.startDate < $1.startDate }
    }

    /// Drops busy-only placeholders that start in the same minute as a titled event: the
    /// same meeting seen through a free/busy share. Only busy-only events are ever dropped,
    /// and a busy block that would ring stays unless its titled twin rings too, so the list
    /// never hides the one event responsible for an alarm.
    nonisolated static func hidingBusyTwins(_ events: [ScheduleEvent]) -> [ScheduleEvent] {
        let titled = events.filter { !$0.isBusyOnly }
        let titledMinutes = Set(titled.map(startMinute))
        let ringingTitledMinutes = Set(titled.filter(\.alarmEnabled).map(startMinute))
        return events.filter { event in
            guard event.isBusyOnly else { return true }
            let minute = startMinute(of: event)
            let twinRings = ringingTitledMinutes.contains(minute)
            let hideable = event.alarmEnabled ? twinRings : titledMinutes.contains(minute)
            return !hideable
        }
    }

    nonisolated private static func startMinute(of event: ScheduleEvent) -> Int {
        Int(event.startDate.timeIntervalSince1970 / 60)
    }

    /// Identity of a *meeting*, as opposed to identity of a calendar row.
    ///
    /// Case and interior whitespace are normalised because the same event reaches the
    /// two sources with cosmetically different titles.
    nonisolated static func collisionKey(for event: ScheduleEvent) -> String {
        let title = event.title
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let minute = startMinute(of: event)
        return "\(minute)|\(title)"
    }
}
