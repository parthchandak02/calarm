import XCTest
@testable import Calarm

/// "Arm every occurrence": the precedence rule, series identity, pruning, and the editor
/// paths the event detail and the list's square drive. Android's SeriesArmingTest mirrors it.
final class SeriesArmingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Precedence

    func testOwnChoiceBeatsSeriesBeatsDefault() {
        XCTAssertEqual(SeriesArming.offsets(own: ["5"], series: ["10"], fallback: ["30"]), ["5"])
        XCTAssertEqual(SeriesArming.offsets(own: nil, series: ["10"], fallback: ["30"]), ["10"])
        XCTAssertEqual(SeriesArming.offsets(own: nil, series: nil, fallback: ["30"]), ["30"])
    }

    func testExplicitNoAlarmSkipsOnlyThatOccurrence() {
        XCTAssertEqual(SeriesArming.offsets(own: [], series: ["10"], fallback: ["30"]), [])
        XCTAssertTrue(SeriesArming.isSkipped(own: [String](), series: ["10"]))
        XCTAssertFalse(SeriesArming.isSkipped(own: nil, series: ["10"]))
        XCTAssertFalse(SeriesArming.isSkipped(own: [String](), series: nil), "off without a series is plain off")
    }

    func testEmptySeriesIsNotArmed() {
        XCTAssertEqual(SeriesArming.offsets(own: nil, series: [], fallback: ["30"]), ["30"])
        XCTAssertEqual(SeriesArming.source(hasOwnChoice: false, seriesArmed: false), .fallback)
    }

    // MARK: - Identity

    func testSeriesIDsAreNamespacedBySource() {
        XCTAssertEqual(SeriesArming.eventKitSeriesID(eventIdentifier: "abc", repeats: true), "eventkit:abc")
        XCTAssertNil(SeriesArming.eventKitSeriesID(eventIdentifier: "abc", repeats: false))
        XCTAssertEqual(SeriesArming.googleSeriesID(recurringEventID: "abc"), "google:abc")
        XCTAssertNil(SeriesArming.googleSeriesID(recurringEventID: nil))
        XCTAssertEqual(SeriesArming.outlookSeriesID(seriesMasterID: "abc"), "outlook:abc")
        XCTAssertNil(SeriesArming.outlookSeriesID(seriesMasterID: ""))
    }

    // MARK: - Pruning

    func testSeenSeriesIsKeptAndTouched() {
        let old = now.timeIntervalSince1970 - 90 * 24 * 3600
        let stored = ["google:a": SeriesOverride(alarmOffsets: ["10"], lastSeen: old)]
        let result = SeriesArming.refreshed(stored, seen: ["google:a"], now: now)
        XCTAssertEqual(result["google:a"]?.lastSeen, now.timeIntervalSince1970)
    }

    func testUnseenSeriesIsKeptForOverAYearThenDropped() {
        let day: TimeInterval = 24 * 3600
        let stored = [
            "google:recent": SeriesOverride(alarmOffsets: ["10"], lastSeen: now.timeIntervalSince1970 - 366 * day),
            "google:stale": SeriesOverride(alarmOffsets: ["10"], lastSeen: now.timeIntervalSince1970 - 401 * day),
        ]
        let result = SeriesArming.refreshed(stored, seen: [], now: now)
        XCTAssertEqual(Set(result.keys), ["google:recent"])
    }
}

/// The same rules through the stored preferences and the editor.
@MainActor
final class SeriesArmingEditorTests: XCTestCase {
    private var preferences: EventAlarmPreferences!
    private var editor: EventAlarmEditor!
    private let start = Date().addingTimeInterval(3 * 3600)
    private let series = "google:standup"

    override func setUp() async throws {
        TestPersistence.reset()
        preferences = EventAlarmPreferences()
        editor = EventAlarmEditor(preferences: preferences)
    }

    override func tearDown() async throws {
        TestPersistence.reset()
    }

    /// One occurrence a day, as a sync builds them; `shift` moves it.
    private func synced(_ day: Int, shift: TimeInterval = 0, declined: Bool = false) -> ScheduleEvent {
        let startDate = start.addingTimeInterval(Double(day) * 24 * 3600 + shift)
        let occurrenceID = EventOccurrenceID(eventIdentifier: "google.standup", startDate: startDate).rawValue
        var event = TestEvents.event(
            occurrenceID,
            start: startDate,
            offsets: [],
            source: .google,
            declined: declined
        )
        event.seriesID = series
        event.alarmOffsets = preferences.effectiveAlarmOffsets(for: occurrenceID, isDeclined: declined, seriesID: series)
        return event
    }

    private func armSeries(_ offsets: [AlarmOffsetOption]) -> [ScheduleEvent] {
        var events = [synced(0), synced(1), synced(2)]
        preferences.setAlarmOffsets(offsets, for: events[0].id)
        events[0] = synced(0)
        XCTAssertTrue(editor.setSeriesArmed(true, for: events[0].id, in: &events))
        return events
    }

    func testArmingTheSeriesArmsEveryOccurrenceWithTheCurrentOffsets() {
        let events = armSeries([.fiveMinutes, .thirtyMinutes])
        for event in events {
            XCTAssertEqual(Set(event.alarmOffsets), [.fiveMinutes, .thirtyMinutes])
        }
        XCTAssertEqual(Set(synced(7).alarmOffsets), [.fiveMinutes, .thirtyMinutes], "a later occurrence rings too")
        XCTAssertFalse(preferences.hasOverride(for: events[0].id), "the arming occurrence follows the series")
    }

    func testArmingFromAnUnarmedOccurrenceUsesTheDefault() {
        var events = [synced(0), synced(1)]
        editor.setSeriesArmed(true, for: events[0].id, in: &events)
        XCTAssertEqual(events[1].alarmOffsets, [.tenMinutes])
    }

    func testSeriesArmedWithOneOccurrenceSkipped() {
        var events = armSeries([.tenMinutes])

        editor.toggle(events[1].id, in: &events, defaultOffset: .noAlarm)

        XCTAssertEqual(synced(1).alarmOffsets, [])
        XCTAssertTrue(preferences.isSkippedInSeries(events[1].id, seriesID: series))
        XCTAssertEqual(synced(0).alarmOffsets, [.tenMinutes])
        XCTAssertEqual(synced(2).alarmOffsets, [.tenMinutes])

        editor.toggle(events[1].id, in: &events, defaultOffset: .noAlarm)

        XCTAssertEqual(synced(1).alarmOffsets, [.tenMinutes], "re-armed with the series")
        XCTAssertFalse(preferences.isSkippedInSeries(events[1].id, seriesID: series))
    }

    func testSkippingAMultiAlarmOccurrenceAndReArmingFollowsTheSeriesAgain() {
        var events = armSeries([.fiveMinutes, .thirtyMinutes])
        editor.toggle(events[1].id, in: &events, defaultOffset: .noAlarm)
        XCTAssertTrue(preferences.isSkippedInSeries(events[1].id, seriesID: series))

        editor.toggle(events[1].id, in: &events, defaultOffset: .noAlarm)

        XCTAssertFalse(preferences.hasOverride(for: events[1].id))
        XCTAssertEqual(Set(synced(1).alarmOffsets), [.fiveMinutes, .thirtyMinutes])
    }

    func testOccurrenceArmedDifferentlyKeepsItsOwnOffsets() {
        var events = armSeries([.tenMinutes])

        editor.addOffset(.sixtyMinutes, for: events[2].id, in: &events)

        XCTAssertEqual(Set(synced(2).alarmOffsets), [.tenMinutes, .sixtyMinutes])
        XCTAssertEqual(synced(1).alarmOffsets, [.tenMinutes], "the rest of the series is untouched")
    }

    func testMovedOccurrenceCarriesItsOwnSettingAndTheSeriesStillApplies() {
        var events = armSeries([.tenMinutes])
        editor.addOffset(.sixtyMinutes, for: events[1].id, in: &events)
        let movedFrom = events[1]
        let movedTo = synced(1, shift: 3600)
        let otherMove = synced(2, shift: 1800)
        let occurrence = { (event: ScheduleEvent) in
            EventContinuity.Occurrence(id: event.id, title: event.title, startDate: event.startDate, endDate: event.endDate)
        }

        let moves = EventContinuity.carriedSettings(
            removed: [occurrence(movedFrom)],
            added: [occurrence(movedTo), occurrence(otherMove)],
            unconfigured: [occurrence(movedTo), occurrence(otherMove)],
            now: Date()
        )
        XCTAssertEqual(moves, [movedFrom.id: movedTo.id])
        preferences.moveOverrides(moves)

        XCTAssertEqual(
            Set(preferences.effectiveAlarmOffsets(for: movedTo.id, isDeclined: false, seriesID: series)),
            [.tenMinutes, .sixtyMinutes]
        )
        XCTAssertEqual(
            preferences.effectiveAlarmOffsets(for: otherMove.id, isDeclined: false, seriesID: series),
            [.tenMinutes],
            "a moved occurrence with no setting of its own rings with the series"
        )
    }

    func testDeclinedOccurrenceInAnArmedSeriesStaysSilentUntilArmedByHand() {
        var events = armSeries([.tenMinutes])
        events.append(synced(3, declined: true))
        XCTAssertEqual(events[3].alarmOffsets, [])
        XCTAssertFalse(preferences.isSkippedInSeries(events[3].id, seriesID: series), "declined, not skipped")

        editor.toggle(events[3].id, in: &events, defaultOffset: .noAlarm)

        XCTAssertEqual(events[3].alarmOffsets, [.tenMinutes], "armed by hand, it rings with the series")
        XCTAssertEqual(synced(3, declined: true).alarmOffsets, [.tenMinutes])
    }

    func testDeclinedOccurrenceRingsWithTheSeriesWhenDeclinedMeetingsRing() {
        _ = armSeries([.tenMinutes])
        preferences.ringDeclinedEvents = true
        XCTAssertEqual(synced(3, declined: true).alarmOffsets, [.tenMinutes])
    }

    func testOnlyThisOneDisarmsTheSeriesButKeepsThisOccurrence() {
        var events = armSeries([.fiveMinutes])
        editor.toggle(events[2].id, in: &events, defaultOffset: .noAlarm)

        editor.setSeriesArmed(false, for: events[0].id, in: &events)

        XCTAssertEqual(events[0].alarmOffsets, [.fiveMinutes])
        XCTAssertEqual(events[1].alarmOffsets, [], "back to the default, No alarm")
        XCTAssertEqual(events[2].alarmOffsets, [])
        XCTAssertNil(preferences.seriesOffsets(for: series))
    }

    func testSeriesArmIsAUserChoiceForSmartArming() {
        _ = armSeries([.tenMinutes])
        XCTAssertTrue(preferences.hasUserChoice(for: "google.standup_1900000000.0", seriesID: series))
        XCTAssertFalse(preferences.hasUserChoice(for: "google.other_1900000000.0", seriesID: nil))
    }

    func testSyncKeepsASeriesWhileItAppearsAndDropsItAfterOverAYearAway() {
        _ = armSeries([.tenMinutes])
        let later = Date().addingTimeInterval(60 * 24 * 3600)

        preferences.recordSeenSeries([series], now: later)
        XCTAssertNotNil(preferences.seriesOffsets(for: series))

        preferences.recordSeenSeries([], now: later.addingTimeInterval(399 * 24 * 3600))
        XCTAssertNotNil(preferences.seriesOffsets(for: series))

        preferences.recordSeenSeries([], now: later.addingTimeInterval(401 * 24 * 3600))
        XCTAssertNil(preferences.seriesOffsets(for: series))
    }
}
