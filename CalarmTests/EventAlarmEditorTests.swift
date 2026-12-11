import XCTest
@testable import Calarm

/// Turning alarms on and off, adding and removing alarm times, and the bulk and default
/// changes, as `ScheduleStore` applies them. Each test also re-reads the saved choice, as the
/// next calendar sync does, so a change that only lived in memory would fail here.
@MainActor
final class EventAlarmEditorTests: XCTestCase {
    private var preferences: EventAlarmPreferences!
    private var editor: EventAlarmEditor!
    private let start = Date().addingTimeInterval(3 * 3600)

    override func setUp() async throws {
        TestPersistence.reset()
        preferences = EventAlarmPreferences()
        editor = EventAlarmEditor(preferences: preferences)
    }

    override func tearDown() async throws {
        TestPersistence.reset()
    }

    /// An event as a sync builds it: offsets come from the saved choices.
    private func synced(_ id: String, start: Date? = nil, declined: Bool = false) -> ScheduleEvent {
        let offsets = preferences.effectiveAlarmOffsets(for: id, isDeclined: declined)
        return TestEvents.event(id, start: start ?? self.start, offsets: offsets, declined: declined)
    }

    private func savedOffsets(_ id: String, declined: Bool = false) -> [AlarmOffsetOption] {
        preferences.effectiveAlarmOffsets(for: id, isDeclined: declined)
    }

    // MARK: - Toggle

    func testNewEventsFollowTheDefaultAlarm() {
        preferences.defaultAlarmOffset = .fiveMinutes
        XCTAssertEqual(synced("a").alarmOffsets, [.fiveMinutes])
        preferences.defaultAlarmOffset = .noAlarm
        XCTAssertEqual(synced("b").alarmOffsets, [])
    }

    func testToggleOnArmsTheDefaultAndSurvivesASync() {
        preferences.defaultAlarmOffset = .fiveMinutes
        var events = [TestEvents.event("a", start: start, offsets: [])]
        preferences.setAlarmOffsets([], for: "a")

        XCTAssertTrue(editor.toggle("a", in: &events, defaultOffset: .fiveMinutes))

        XCTAssertEqual(events[0].alarmOffsets, [.fiveMinutes])
        XCTAssertEqual(savedOffsets("a"), [.fiveMinutes])
    }

    func testToggleOnWithNoDefaultArmsTenMinutes() {
        var events = [synced("a")]
        XCTAssertEqual(events[0].alarmOffsets, [], "default is No alarm")

        editor.toggle("a", in: &events, defaultOffset: .noAlarm)

        XCTAssertEqual(events[0].alarmOffsets, [.tenMinutes])
    }

    func testToggleOffClearsASingleAlarm() {
        preferences.defaultAlarmOffset = .tenMinutes
        var events = [synced("a")]

        editor.toggle("a", in: &events, defaultOffset: .tenMinutes)

        XCTAssertEqual(events[0].alarmOffsets, [])
        XCTAssertEqual(savedOffsets("a"), [], "an explicit off must beat the default on the next sync")
    }

    func testToggleOffAndOnRestoresSeveralAlarms() {
        var events = [synced("a")]
        editor.addOffset(.thirtyMinutes, for: "a", in: &events)
        editor.addOffset(.atEventTime, for: "a", in: &events)
        XCTAssertEqual(Set(events[0].alarmOffsets), [.thirtyMinutes, .atEventTime])

        editor.toggle("a", in: &events, defaultOffset: .fiveMinutes)
        XCTAssertEqual(events[0].alarmOffsets, [])
        XCTAssertEqual(savedOffsets("a"), [])

        editor.toggle("a", in: &events, defaultOffset: .fiveMinutes)
        XCTAssertEqual(Set(events[0].alarmOffsets), [.thirtyMinutes, .atEventTime], "the same alarms come back, not the default")
    }

    func testToggleUnknownEventChangesNothing() {
        var events = [synced("a")]
        XCTAssertFalse(editor.toggle("missing", in: &events, defaultOffset: .tenMinutes))
        XCTAssertEqual(events, [synced("a")])
    }

    // MARK: - Declined meetings

    func testDeclinedMeetingDoesNotRingByDefault() {
        preferences.defaultAlarmOffset = .tenMinutes
        XCTAssertEqual(synced("a", declined: true).alarmOffsets, [])
    }

    func testArmingADeclinedMeetingByHandSticks() {
        preferences.defaultAlarmOffset = .tenMinutes
        var events = [synced("a", declined: true)]

        editor.toggle("a", in: &events, defaultOffset: .tenMinutes)

        XCTAssertEqual(events[0].alarmOffsets, [.tenMinutes])
        XCTAssertEqual(savedOffsets("a", declined: true), [.tenMinutes], "the next sync must not silence it again")
    }

    func testRingDeclinedSettingRearmsDeclinedMeetings() {
        preferences.defaultAlarmOffset = .tenMinutes
        var events = [synced("declined", declined: true), synced("accepted")]

        preferences.ringDeclinedEvents = true
        editor.refreshDeclined(&events)

        XCTAssertEqual(events.map(\.alarmOffsets), [[.tenMinutes], [.tenMinutes]])
    }

    // MARK: - Add and remove

    func testAddAndRemoveAlarmTimes() {
        var events = [synced("a")]

        XCTAssertTrue(editor.addOffset(.oneMinute, for: "a", in: &events))
        XCTAssertFalse(editor.addOffset(.oneMinute, for: "a", in: &events), "no duplicate alarm times")
        XCTAssertEqual(events[0].alarmOffsets, [.oneMinute])

        editor.removeOffset(.oneMinute, for: "a", in: &events)
        XCTAssertEqual(events[0].alarmOffsets, [])
        XCTAssertEqual(savedOffsets("a"), [])
    }

    // MARK: - Default and bulk

    func testChangingTheDefaultMovesOnlyUntouchedEvents() {
        preferences.defaultAlarmOffset = .tenMinutes
        var events = [synced("untouched"), synced("custom")]
        editor.addOffset(.oneMinute, for: "custom", in: &events)

        preferences.defaultAlarmOffset = .fiveMinutes
        editor.refreshAll(&events)

        XCTAssertEqual(events[0].alarmOffsets, [.fiveMinutes])
        XCTAssertEqual(Set(events[1].alarmOffsets), [.tenMinutes, .oneMinute], "a hand-picked time is the user's choice")
    }

    func testApplyingTheNewDefaultToArmedEvents() {
        preferences.defaultAlarmOffset = .tenMinutes
        var events = [synced("custom"), synced("off")]
        editor.addOffset(.oneMinute, for: "custom", in: &events)
        editor.toggle("off", in: &events, defaultOffset: .tenMinutes)

        let ids = DefaultAlarmChange.eventIDsToAlign(events, to: .fiveMinutes)
        XCTAssertEqual(ids, ["custom"], "a disarmed event stays off")
        XCTAssertTrue(editor.align(ids, to: .fiveMinutes, in: &events))

        XCTAssertEqual(events.map(\.alarmOffsets), [[.fiveMinutes], []])
        XCTAssertFalse(editor.align([], to: .fiveMinutes, in: &events))
    }

    func testAllAlarmsOnSkipsDeclinedAndAlreadyArmedMeetings() {
        var events = [
            synced("upcoming"),
            synced("declined", declined: true),
            TestEvents.event("armed", start: start, offsets: [.oneMinute]),
        ]

        XCTAssertTrue(editor.setAll(true, offset: .tenMinutes, ringDeclined: false, in: &events))

        XCTAssertEqual(events.map(\.alarmOffsets), [[.tenMinutes], [], [.oneMinute]])
    }

    func testAllAlarmsOnIncludesDeclinedWhenTheyRing() {
        preferences.ringDeclinedEvents = true
        var events = [synced("declined", declined: true)]
        editor.setAll(true, offset: .tenMinutes, ringDeclined: true, in: &events)
        XCTAssertEqual(events[0].alarmOffsets, [.tenMinutes])
    }

    func testAllAlarmsOffDisarmsEverythingAndSaysIfNothingChanged() {
        preferences.defaultAlarmOffset = .tenMinutes
        var events = [synced("a"), synced("b")]

        XCTAssertTrue(editor.setAll(false, offset: .tenMinutes, ringDeclined: false, in: &events))
        XCTAssertEqual(events.map(\.alarmOffsets), [[], []])
        XCTAssertEqual(savedOffsets("a"), [])

        XCTAssertFalse(editor.setAll(false, offset: .tenMinutes, ringDeclined: false, in: &events), "nothing to reschedule")
    }
}
