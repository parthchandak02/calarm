import XCTest
@testable import Calarm

/// What the Lock Screen and Dynamic Island say for each alarm state.
final class LiveActivityPresentationTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var startStamp: TimeInterval { start.timeIntervalSince1970 }

    func testTitleFallsBackToAlarm() {
        XCTAssertEqual(LiveActivityPresentation.title("Standup"), "Standup")
        XCTAssertEqual(LiveActivityPresentation.title(nil), "Alarm")
    }

    func testCountdownBeforeTheMeetingSaysWhenItRings() {
        let fire = start.addingTimeInterval(-600)
        let label = LiveActivityPresentation.stateLabel(.countdown(fireDate: fire), eventStartTimestamp: startStamp)
        XCTAssertEqual(label, "RINGS \(LiveActivityPresentation.time(fire))".uppercased())
    }

    func testCountdownPastTheMeetingStartIsASnooze() {
        let label = LiveActivityPresentation.stateLabel(.countdown(fireDate: start.addingTimeInterval(300)), eventStartTimestamp: startStamp)
        XCTAssertEqual(label, "SNOOZED")
    }

    func testCountdownWithoutAMeetingIsNeverCalledASnooze() {
        let fire = start.addingTimeInterval(300)
        XCTAssertTrue(LiveActivityPresentation.stateLabel(.countdown(fireDate: fire), eventStartTimestamp: nil).hasPrefix("RINGS "))
    }

    func testPausedAndRingingLabels() {
        XCTAssertEqual(LiveActivityPresentation.stateLabel(.paused(total: 300, elapsed: 60), eventStartTimestamp: startStamp), "PAUSED")
        XCTAssertEqual(LiveActivityPresentation.stateLabel(.alert, eventStartTimestamp: startStamp), "RINGING")
    }

    func testStartLabelShowsTheMeetingTime() {
        XCTAssertEqual(LiveActivityPresentation.startLabel(eventStartTimestamp: startStamp), LiveActivityPresentation.time(start).uppercased())
        XCTAssertNil(LiveActivityPresentation.startLabel(eventStartTimestamp: nil))
    }

    func testTappingOpensTheEvent() throws {
        let id = GoogleCalendarFetchedEvent.occurrenceID(googleEventID: "abc", startDate: start)
        let url = try XCTUnwrap(LiveActivityPresentation.deepLinkURL(eventID: id))
        XCTAssertEqual(CalarmDeepLink.eventRoute(from: url)?.occurrenceID, id)
        XCTAssertNil(LiveActivityPresentation.deepLinkURL(eventID: nil))
    }

    func testPausedTimeLeftAndRing() {
        XCTAssertEqual(LiveActivityPresentation.pausedRemaining(total: 300, elapsed: 120), 180)
        XCTAssertEqual(LiveActivityPresentation.pausedRemaining(total: 300, elapsed: 400), 0)
        XCTAssertEqual(LiveActivityPresentation.pausedProgress(total: 300, elapsed: 75), 0.75)
        XCTAssertEqual(LiveActivityPresentation.pausedProgress(total: 300, elapsed: 400), 0)
        XCTAssertNil(LiveActivityPresentation.pausedProgress(total: 0, elapsed: 0))
    }

    func testCountdownWord() {
        let fire = start
        XCTAssertNil(LiveActivityPresentation.countdownWord(.countdown(fireDate: fire), now: fire.addingTimeInterval(-1), compact: false), "ticking")
        XCTAssertEqual(LiveActivityPresentation.countdownWord(.countdown(fireDate: fire), now: fire, compact: false), "NOW")
        XCTAssertEqual(LiveActivityPresentation.countdownWord(.alert, now: fire, compact: false), "RINGING")
        XCTAssertEqual(LiveActivityPresentation.countdownWord(.alert, now: fire, compact: true), "NOW", "the compact pill has no room")
        XCTAssertNil(LiveActivityPresentation.countdownWord(.paused(total: 1, elapsed: 0), now: fire, compact: false))
    }
}
