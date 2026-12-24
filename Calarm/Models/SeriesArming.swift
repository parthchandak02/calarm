//
//  SeriesArming.swift
//  Calarm
//

import Foundation

/// The user's "every occurrence" choice for a repeating meeting, keyed by its series ID.
/// `lastSeen` is Unix seconds: when a sync last returned any occurrence of the series. The
/// same shape, under the same storage key, on Android.
nonisolated struct SeriesOverride: Codable, Equatable, Sendable {
    var alarmOffsets: [String]
    var lastSeen: TimeInterval
}

/// "Arm every occurrence" of a repeating meeting.
///
/// One rule decides what an occurrence rings: its own choice first (an explicit "no alarm"
/// skips just that one), then the series', then smart arming and the default.
/// `DeclinedEventPolicy` runs after this: arming a series is not arming each declined
/// occurrence by hand, so a declined one stays silent unless armed on its own.
///
/// Series IDs are namespaced by source, so two sources' event IDs can never collide. They
/// survive a moved occurrence (EventKit, Google and Graph keep the series across a move), but
/// not an event re-created by another tool, which gets a new series too.
nonisolated enum SeriesArming {
    /// How long a series keeps its choice after its last occurrence left the sync window, so a
    /// meeting that pauses over a holiday comes back armed. Over a year, because the window is
    /// about a week: with 30 days a quarterly or yearly meeting lost its choice every time.
    static let retention: TimeInterval = 400 * 24 * 60 * 60

    enum Source: Equatable, Sendable {
        case occurrence
        case series
        case fallback
    }

    static func source(hasOwnChoice: Bool, seriesArmed: Bool) -> Source {
        if hasOwnChoice { return .occurrence }
        return seriesArmed ? .series : .fallback
    }

    /// `own`: the occurrence's own choice, nil when it has none. `series`: the armed series'
    /// offsets, nil when the series is not armed. `fallback`: the default for new events.
    static func offsets<Offset>(own: [Offset]?, series: [Offset]?, fallback: [Offset]) -> [Offset] {
        switch source(hasOwnChoice: own != nil, seriesArmed: !(series ?? []).isEmpty) {
        case .occurrence: own ?? []
        case .series: series ?? []
        case .fallback: fallback
        }
    }

    /// Turned off for this one occurrence while the rest of its series rings.
    static func isSkipped<Offset>(own: [Offset]?, series: [Offset]?) -> Bool {
        guard let own, let series, !series.isEmpty else { return false }
        return own.isEmpty
    }

    // MARK: Series identity

    /// EventKit gives every occurrence of a series, detached ones included, the series'
    /// `eventIdentifier`, so it names the series once the event repeats.
    static func eventKitSeriesID(eventIdentifier: String?, repeats: Bool) -> String? {
        guard repeats, let eventIdentifier, !eventIdentifier.isEmpty else { return nil }
        return "eventkit:\(eventIdentifier)"
    }

    /// Google's `recurringEventId`, present on every instance of a recurring event.
    static func googleSeriesID(recurringEventID: String?) -> String? {
        guard let recurringEventID, !recurringEventID.isEmpty else { return nil }
        return "google:\(recurringEventID)"
    }

    /// Graph's `seriesMasterId`, present on occurrences and exceptions of a series.
    static func outlookSeriesID(seriesMasterID: String?) -> String? {
        guard let seriesMasterID, !seriesMasterID.isEmpty else { return nil }
        return "outlook:\(seriesMasterID)"
    }

    // MARK: Pruning

    /// Marks every series in `seen` as seen `now` and drops the ones unseen for longer than
    /// `retention`. A series still in the sync window is never dropped.
    static func refreshed(
        _ stored: [String: SeriesOverride],
        seen: Set<String>,
        now: Date
    ) -> [String: SeriesOverride] {
        let nowSeconds = now.timeIntervalSince1970
        var result: [String: SeriesOverride] = [:]
        for (seriesID, override) in stored {
            if seen.contains(seriesID) {
                result[seriesID] = SeriesOverride(alarmOffsets: override.alarmOffsets, lastSeen: max(override.lastSeen, nowSeconds))
            } else if nowSeconds - override.lastSeen <= retention {
                result[seriesID] = override
            }
        }
        return result
    }
}
