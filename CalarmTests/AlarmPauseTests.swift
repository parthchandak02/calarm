import XCTest
@testable import Calarm

/// Settings → Alarms → Pause all alarms. Android's `AlarmPauseTest` checks the same cases.
final class AlarmPauseTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var until: Date { now.addingTimeInterval(3 * 86_400) }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func testNoPauseWithholdsNothing() {
        XCTAssertFalse(AlarmPause.isPaused(nil, now: now))
        XCTAssertFalse(AlarmPause.withholds(fireDate: now.addingTimeInterval(60), pausedUntil: nil, now: now))
    }

    func testRingBeforeTheEndIsWithheld() {
        XCTAssertTrue(AlarmPause.isPaused(until, now: now))
        XCTAssertTrue(AlarmPause.withholds(fireDate: until.addingTimeInterval(-1), pausedUntil: until, now: now))
    }

    func testRingAtOrAfterTheEndIsScheduled() {
        XCTAssertFalse(AlarmPause.withholds(fireDate: until, pausedUntil: until, now: now))
        XCTAssertFalse(AlarmPause.withholds(fireDate: until.addingTimeInterval(60), pausedUntil: until, now: now))
    }

    func testPastPauseIsNoPause() {
        let past = now.addingTimeInterval(-60)
        XCTAssertNil(AlarmPause.activeUntil(past, now: now))
        XCTAssertFalse(AlarmPause.withholds(fireDate: now.addingTimeInterval(-120), pausedUntil: past, now: now))
        XCTAssertNil(AlarmPause.activeUntil(now, now: now), "a pause ends at its end, not a second later")
    }

    func testPauseEndsAtMidnightStartingTheResumeDay() {
        let day = utc.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 14, minute: 30))!
        XCTAssertEqual(AlarmPause.end(resumingOn: day, calendar: utc), utc.date(from: DateComponents(year: 2026, month: 12, day: 15)))
        let evening = utc.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 23))!
        XCTAssertEqual(AlarmPause.earliestResumeDay(now: evening, calendar: utc), utc.date(from: DateComponents(year: 2026, month: 12, day: 13)))
    }

    func testDayTextMatchesAndroid() {
        let day = utc.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let locale = Locale(identifier: "en_US")
        XCTAssertEqual(AlarmPause.dayText(day, calendar: utc, locale: locale), "Mon 14 Dec")
        XCTAssertEqual(AlarmPause.pausedLogText(until: day, calendar: utc, locale: locale), "paused until Mon 14 Dec")
    }

    @MainActor
    func testDesiredInstancesSkipOnlyRingsInsideThePause() {
        let inside = TestEvents.event("inside", start: until.addingTimeInterval(-3600))
        let boundary = TestEvents.event("boundary", start: until, offsets: [.atEventTime])
        let after = TestEvents.event("after", start: until.addingTimeInterval(3600))
        let events = [inside, boundary, after]

        let paused = AlarmEngine.desiredInstances(events: events, vibrates: false, lead: .five, rangFireDates: [:], pausedUntil: until, now: now)
        XCTAssertEqual(paused.map(\.occurrenceID), ["boundary", "after"])

        let expired = AlarmEngine.desiredInstances(
            events: events, vibrates: false, lead: .five, rangFireDates: [:], pausedUntil: now.addingTimeInterval(-1), now: now
        )
        XCTAssertEqual(expired.map(\.occurrenceID), ["inside", "boundary", "after"])
    }
}
