import XCTest
@testable import Calarm

final class RemovedAlarmPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func id(_ base: String, _ hoursAhead: Double) -> String {
        EventOccurrenceID(eventIdentifier: base, startDate: now.addingTimeInterval(hoursAhead * 3600)).rawValue
    }

    private func ring(_ occurrenceID: String, title: String = "Standup", hoursAhead: Double, start: Bool = true) -> AlarmChangeSummary.Ring {
        let startDate = now.addingTimeInterval(hoursAhead * 3600)
        return AlarmChangeSummary.Ring(
            occurrenceID: occurrenceID,
            title: title,
            ringDate: startDate.addingTimeInterval(-300),
            startDate: start ? startDate : nil,
            endDate: start ? startDate.addingTimeInterval(1800) : nil
        )
    }

    func testSourceComesFromThePrefix() {
        XCTAssertEqual(RemovedAlarmPolicy.source(ofOccurrenceID: id("google.abc", 1)), .google)
        XCTAssertEqual(RemovedAlarmPolicy.source(ofOccurrenceID: id("outlook.abc", 1)), .outlook)
        XCTAssertEqual(RemovedAlarmPolicy.source(ofOccurrenceID: id("ABC-123", 1)), .eventKit)
    }

    func testColdLaunchCancelsAMeetingMovedOnTheWeb() {
        let old = id("google.standup", 2)
        let moved = id("google.standup", 4)
        let removed = RemovedAlarmPolicy.removedIDs(
            previous: [old, id("google.review", 6)],
            current: [moved, id("google.review", 6)],
            fetched: [.google]
        )
        XCTAssertEqual(removed, [old])
    }

    func testColdLaunchCancelsACancelledMeeting() {
        let cancelled = id("google.lunch", 3)
        let removed = RemovedAlarmPolicy.removedIDs(
            previous: [cancelled, id("google.review", 6)],
            current: [id("google.review", 6)],
            fetched: [.google]
        )
        XCTAssertEqual(removed, [cancelled])
    }

    func testAFailedFetchCancelsNothing() {
        let removed = RemovedAlarmPolicy.removedIDs(
            previous: [id("google.lunch", 3), id("ABC", 5)],
            current: [id("ABC", 5)],
            fetched: [.eventKit]
        )
        XCTAssertEqual(removed, [])
    }

    func testOnlyTheSourceThatFetchedIsTrusted() {
        let ek = id("ABC", 2)
        let removed = RemovedAlarmPolicy.removedIDs(
            previous: [ek, id("outlook.x", 3), id("DEF", 4)],
            current: [id("DEF", 4)],
            fetched: [.eventKit]
        )
        XCTAssertEqual(removed, [ek])
    }

    func testASourceThatCameBackEmptyIsDistrusted() {
        let removed = RemovedAlarmPolicy.removedIDs(
            previous: [id("google.a", 1), id("google.b", 2)],
            current: [],
            fetched: [.google]
        )
        XCTAssertEqual(removed, [])
    }

    func testASourceTheUserSwitchedOffLosesItsAlarms() {
        let ids: Set<String> = [id("google.a", 1), id("google.b", 2)]
        XCTAssertEqual(RemovedAlarmPolicy.removedIDs(previous: ids, current: [], fetched: [], switchedOff: [.google]), ids)
    }

    func testRingsASyncCouldNotCheckStayInTheBaseline() {
        let unread = ring(id("google.a", 2), hoursAhead: 2)
        let past = ring(id("google.old", -2), hoursAhead: -2)
        let gone = ring(id("ABC", 3), hoursAhead: 3)
        let listed = ring(id("outlook.x", 4), hoursAhead: 4)
        let kept = RemovedAlarmPolicy.unverified(
            [unread, past, gone, listed],
            current: [listed.occurrenceID],
            trusted: [.eventKit],
            now: now
        )
        XCTAssertEqual(kept, [unread])
    }

    func testTheOnlyMeetingCanStillBeDeleted() {
        let only = id("google.a", 1)
        XCTAssertEqual(RemovedAlarmPolicy.removedIDs(previous: [only], current: [], fetched: [.google]), [only])
    }

    func testOccurrencesFromBaselineAreOnePerMeetingWithinTheWindow() {
        let a = id("google.a", 1)
        let far = id("google.far", 24 * 40)
        var test = ring("test", hoursAhead: 0.1)
        test.kind = .test
        let baseline = [ring(a, hoursAhead: 1), ring(a, hoursAhead: 1), ring(far, hoursAhead: 24 * 40), test]
        let occurrences = RemovedAlarmPolicy.occurrences(from: baseline, horizonEnd: now.addingTimeInterval(8 * 86_400))
        XCTAssertEqual(occurrences.map(\.id), [a])
        XCTAssertEqual(occurrences.first?.startDate, now.addingTimeInterval(3600))
        XCTAssertEqual(occurrences.first?.title, "Standup")
    }

    func testAnOldBaselineWithoutStartUsesTheRingTime() {
        let a = id("google.a", 1)
        let occurrences = RemovedAlarmPolicy.occurrences(
            from: [ring(a, hoursAhead: 1, start: false)],
            horizonEnd: now.addingTimeInterval(86_400)
        )
        XCTAssertEqual(occurrences.first?.startDate, now.addingTimeInterval(3300))
    }

    func testABaselineStoredBeforeStartWasRecordedStillDecodes() throws {
        let json = #"[{"occurrenceID":"google.a_1","title":"A","ringDate":0,"kind":"event"}]"#
        let rings = try JSONDecoder().decode([AlarmChangeSummary.Ring].self, from: Data(json.utf8))
        XCTAssertNil(rings.first?.startDate)
    }

    func testAMovedArmedMeetingCarriesItsSettingFromTheBaseline() {
        let old = id("google.standup", 2)
        let moved = EventContinuity.Occurrence(
            id: id("google.standup", 3),
            title: "Standup",
            startDate: now.addingTimeInterval(3 * 3600),
            endDate: now.addingTimeInterval(3.5 * 3600)
        )
        let previous = RemovedAlarmPolicy.occurrences(from: [ring(old, hoursAhead: 2)], horizonEnd: now.addingTimeInterval(86_400))
        let carried = EventContinuity.carriedSettings(removed: previous, added: [moved], unconfigured: [moved], now: now)
        XCTAssertEqual(carried, [old: moved.id])
    }
}
