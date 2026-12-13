import XCTest
@testable import Calarm

/// Setting, keeping, replacing and cancelling AlarmKit alarms, through `AlarmEngine` with an
/// in-memory AlarmKit. These are the decisions that decide whether a meeting rings.
@MainActor
final class AlarmEngineTests: XCTestCase {
    private var controller: FakeAlarmController!
    private var clock: TestClock!
    private var engine: AlarmEngine!
    private let snooze: TimeInterval = 300

    override func setUp() async throws {
        TestPersistence.reset()
        // These tests count every AlarmKit call; re-ring backups are covered in ReRingTests.
        CalarmPersistence.setInteger(ReRingOption.off.rawValue, forKey: CalarmPersistence.Key.reRingMinutes)
        controller = FakeAlarmController()
        // Real time: the journal stamps entries with the wall clock.
        clock = TestClock(Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)))
        engine = AlarmEngine(controller: controller, now: { [unowned self] in self.clock.now })
    }

    override func tearDown() async throws {
        TestPersistence.reset()
    }

    private func start(inMinutes minutes: Double) -> Date {
        clock.now.addingTimeInterval(minutes * 60)
    }

    // MARK: - Setting alarms

    func testArmsOneAlarmPerOffsetWithTheRightTimes() async {
        let start = start(inMinutes: 60)
        let event = TestEvents.event("standup", start: start, offsets: [.tenMinutes, .atEventTime])

        let result = await engine.reschedule(events: [event], snoozeSeconds: snooze)

        XCTAssertEqual(result.scheduledCount, 2)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(Set(controller.scheduledIDs), [TestEvents.alarmID("standup", .tenMinutes), TestEvents.alarmID("standup", .atEventTime)])

        let first = try! XCTUnwrap(controller.requests.first { $0.id == TestEvents.alarmID("standup", .tenMinutes) })
        // Default lead is five minutes: the card appears five minutes before the ring.
        XCTAssertEqual(first.fixedDate, start.addingTimeInterval(-15 * 60))
        XCTAssertEqual(first.preAlert, 5 * 60)
        XCTAssertEqual(first.postAlert, snooze)
        XCTAssertEqual(first.title, "standup")
        XCTAssertEqual(first.eventID, "standup")
        XCTAssertEqual(first.offsetLabel, AlarmOffsetOption.tenMinutes.title)
        XCTAssertEqual(first.eventStartTimestamp, start.timeIntervalSince1970)
        XCTAssertFalse(first.vibrates)
        XCTAssertTrue(first.showsCountdown)
        XCTAssertEqual(AlarmEngine.countdownTarget(for: first.id), start.addingTimeInterval(-10 * 60))
        XCTAssertEqual(AlarmEngine.displayTitle(for: first.id), "standup")
    }

    func testScheduledAlarmsAreJournaledForMissedAlarmDetection() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        let entry = try! XCTUnwrap(AlarmJournalStore.load().last)
        XCTAssertEqual(entry.event, .scheduled)
        XCTAssertEqual(entry.occurrenceID, "standup")
        XCTAssertEqual(entry.intendedFire, event.startDate.addingTimeInterval(-600))
    }

    func testUnchangedScheduleLeavesExistingAlarmsAlone() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.clearLog()

        let again = await engine.reschedule(events: [event], snoozeSeconds: snooze)

        XCTAssertEqual(again.scheduledCount, 0)
        XCTAssertTrue(controller.calls.isEmpty, "re-arming an unchanged alarm cancels and recreates it: \(controller.calls)")
    }

    func testForcedRescheduleRecreatesAlarms() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.clearLog()

        let forced = await engine.reschedule(events: [event], snoozeSeconds: snooze, force: true)

        XCTAssertEqual(forced.scheduledCount, 1)
        let id = TestEvents.alarmID("standup")
        XCTAssertEqual(controller.calls, ["cancel \(id)", "schedule \(id)"])
    }

    func testOnlyTheSoonestAlarmGetsALiveActivityUnderAlways() async {
        CalarmPersistence.setInteger(LiveActivityLead.always.rawValue, forKey: CalarmPersistence.Key.liveActivityLeadMinutes)
        let events = [
            TestEvents.event("first", start: start(inMinutes: 60)),
            TestEvents.event("second", start: start(inMinutes: 120)),
        ]

        await engine.reschedule(events: events, snoozeSeconds: snooze)

        let first = try! XCTUnwrap(controller.requests.first { $0.eventID == "first" })
        let second = try! XCTUnwrap(controller.requests.first { $0.eventID == "second" })
        XCTAssertNil(first.fixedDate, "the next alarm counts down from now")
        XCTAssertEqual(first.preAlert!, 50 * 60, accuracy: 0.5)
        XCTAssertTrue(first.showsCountdown)
        XCTAssertEqual(second.fixedDate, events[1].startDate.addingTimeInterval(-600))
        XCTAssertEqual(second.preAlert, LiveActivityWindow.alertOnlyPreAlert)
        XCTAssertFalse(second.showsCountdown)
    }

    func testCalendarColorTintOnlyWhenTheSettingIsOn() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60), colorHex: "#FF0000")
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        XCTAssertEqual(controller.requests.last?.tint, .accent)

        CalarmPersistence.setBool(true, forKey: CalarmPersistence.Key.useCalendarColorInLiveActivity)
        await engine.reschedule(events: [event], snoozeSeconds: snooze, force: true)
        XCTAssertEqual(controller.requests.last?.tint, .calendar(hex: "#FF0000"))
    }

    func testDefaultOffsetNoAlarmSchedulesNothing() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60), offsets: [])
        let result = await engine.reschedule(events: [event], snoozeSeconds: snooze)
        XCTAssertEqual(result.scheduledCount, 0)
        XCTAssertTrue(controller.requests.isEmpty)
    }

    // MARK: - Changes

    func testTurningAnAlarmOffCancelsIt() async {
        var event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        event.alarmOffsets = []
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        XCTAssertTrue(controller.stored.isEmpty)
        XCTAssertTrue(controller.cancelledIDs.contains(TestEvents.alarmID("standup")))
        XCTAssertNil(AlarmEngine.countdownTarget(for: TestEvents.alarmID("standup")), "stored state goes with the alarm")
        // A disarm before the ring is not a missed alarm.
        clock.advance(2 * 3600)
        XCTAssertTrue(AlarmJournalStore.missed(now: clock.now).isEmpty)
    }

    func testMovedMeetingMovesItsAlarm() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.clearLog()

        let moved = TestEvents.event("standup", start: start(inMinutes: 90))
        let result = await engine.reschedule(events: [moved], snoozeSeconds: snooze)

        XCTAssertEqual(result.scheduledCount, 1)
        let id = TestEvents.alarmID("standup")
        XCTAssertEqual(controller.calls, ["cancel \(id)", "schedule \(id)"])
        XCTAssertEqual(AlarmEngine.countdownTarget(for: id), moved.startDate.addingTimeInterval(-600))
    }

    func testChangedSnoozeLengthReArms() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: 300)
        controller.clearLog()

        await engine.reschedule(events: [event], snoozeSeconds: 600)

        XCTAssertEqual(controller.requests.map(\.postAlert), [600])
    }

    func testVibrateSettingReArmsWithTheSilentSound() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.clearLog()

        CalarmPersistence.setBool(true, forKey: CalarmPersistence.Key.vibrateInsteadOfRinging)
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        XCTAssertEqual(controller.requests.map(\.vibrates), [true])
        XCTAssertEqual(engine.armedAlarms().first?.vibrates, true)
    }

    func testFingerprintTracksWhatWouldBeScheduled() {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        let same = engine.schedulingFingerprint(for: [event], snoozeSeconds: snooze)
        XCTAssertEqual(same, engine.schedulingFingerprint(for: [event], snoozeSeconds: snooze))

        let moved = TestEvents.event("standup", start: start(inMinutes: 61))
        XCTAssertNotEqual(same, engine.schedulingFingerprint(for: [moved], snoozeSeconds: snooze))
        XCTAssertNotEqual(same, engine.schedulingFingerprint(for: [event], snoozeSeconds: 600))
        CalarmPersistence.setBool(true, forKey: CalarmPersistence.Key.vibrateInsteadOfRinging)
        XCTAssertNotEqual(same, engine.schedulingFingerprint(for: [event], snoozeSeconds: snooze))
    }

    func testClockChangePastAFireDateDropsThatAlarm() async {
        // A time-zone or clock change is a forced reschedule against a new "now".
        let event = TestEvents.event("standup", start: start(inMinutes: 60), offsets: [.thirtyMinutes, .atEventTime])
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        clock.advance(45 * 60)
        let desired = engine.buildDesiredInstances(from: [event])
        XCTAssertEqual(desired.map(\.offset), [.atEventTime], "the 30-minute alarm's time has passed")
    }

    // MARK: - Removed events

    func testRemovedEventsAlarmsAreCancelled() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        await engine.cancelRemoved(eventIDs: ["standup"])

        XCTAssertTrue(controller.stored.isEmpty)
    }

    func testRingingAlarmOfARemovedEventKeepsRinging() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        let id = TestEvents.alarmID("standup")
        clock.advance(60)
        controller.setState(.alerting, for: id)

        await engine.cancelRemoved(eventIDs: ["standup"])

        XCTAssertEqual(controller.stored.map(\.id), [id])
    }

    // MARK: - Ringing and snoozed alarms

    func testRingingAlarmBlocksAnUnforcedReschedule() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        clock.advance(60)
        controller.setState(.alerting, for: TestEvents.alarmID("standup"))
        controller.clearLog()

        let result = await engine.reschedule(events: [event, TestEvents.event("later", start: start(inMinutes: 120))], snoozeSeconds: snooze)

        XCTAssertTrue(result.skippedDuringAlerting)
        XCTAssertFalse(controller.calls.contains { $0.hasPrefix("schedule") })
        XCTAssertTrue(engine.hasAlertingAlarms())
    }

    func testSnoozedAlarmSurvivesCleanupUntilTheSnoozeEnds() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11), minutes: 60)
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        let id = TestEvents.alarmID("standup")
        clock.advance(60) // rings
        controller.setState(.alerting, for: id)

        engine.snooze(id: id)
        XCTAssertEqual(controller.stored.first?.state, .countdown)

        clock.advance(60) // mid-snooze
        let midSnooze = await engine.reconcileAlarmLifecycle(events: [event])
        XCTAssertEqual(midSnooze, 0)
        XCTAssertEqual(controller.stored.map(\.id), [id], "cleanup killed a snooze in progress")

        clock.advance(snooze + 120) // well past the snooze
        let after = await engine.reconcileAlarmLifecycle(events: [event])
        XCTAssertEqual(after, 1)
        XCTAssertTrue(controller.stored.isEmpty)
    }

    func testAlarmThatRangEarlyIsNotArmedAgainForTheSameTime() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 30))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        let id = TestEvents.alarmID("standup")
        controller.setState(.alerting, for: id)

        engine.stop(id: id)
        controller.clearLog()
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        XCTAssertTrue(controller.requests.isEmpty, "an alarm that rang must not ring again for the same meeting")
    }

    // MARK: - Cleanup

    func testSpentAlarmPastItsTimeIsCleanedUp() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11), minutes: 5)
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        clock.advance(2 * 3600)
        let cleaned = await engine.reconcileAlarmLifecycle(events: [event])

        XCTAssertEqual(cleaned, 1)
        XCTAssertTrue(controller.stored.isEmpty)
    }

    func testFutureOrphanIsKeptSoABrieflyMissingMeetingStillRings() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        // The next fetch briefly lost the meeting.
        let cleaned = await engine.reconcileOrphanAlarms(events: [])

        XCTAssertEqual(cleaned, 0)
        XCTAssertEqual(controller.stored.count, 1)
    }

    func testOrphanRingingAtTheSameMomentAsAManagedAlarmIsADuplicate() async {
        let old = TestEvents.event("standup-old-id", start: start(inMinutes: 60))
        await engine.reschedule(events: [old], snoozeSeconds: snooze)
        // The calendar changed the meeting's identifier; same meeting, same time.
        let renamed = TestEvents.event("standup-new-id", start: old.startDate)

        await engine.reschedule(events: [renamed], snoozeSeconds: snooze)

        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("standup-new-id")], "one meeting must ring once")
    }

    func testLegacyRingingFallbackIsCancelled() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        let fallback = AlarmSchedulingHelpers.fallbackAlarmID(for: TestEvents.alarmID("standup"))
        controller.stored.append(AlarmSnapshot(id: fallback, state: .scheduled, fixedDate: start(inMinutes: 51)))

        let cleaned = await engine.reconcileAlarmLifecycle(events: [event])

        XCTAssertGreaterThanOrEqual(cleaned, 1)
        XCTAssertFalse(controller.stored.contains { $0.id == fallback })
        XCTAssertTrue(controller.stored.contains { $0.id == TestEvents.alarmID("standup") })
    }

    // MARK: - Failures

    func testUnreadableAlarmListChangesNothing() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.failReads = true
        controller.clearLog()

        let result = await engine.reschedule(events: [TestEvents.event("other", start: start(inMinutes: 90))], snoozeSeconds: snooze, force: true)

        XCTAssertEqual(result.failures.count, 1)
        XCTAssertTrue(result.failures[0].message.contains("Could not read scheduled alarms"))
        XCTAssertTrue(controller.calls.isEmpty, "scheduling blind would cancel every alarm")
        XCTAssertNotNil(AlarmEngine.countdownTarget(for: TestEvents.alarmID("standup")), "a failed read must not wipe stored ring times")
    }

    func testOneRefusedAlarmDoesNotStopTheOthers() async {
        let events = [
            TestEvents.event("first", start: start(inMinutes: 60)),
            TestEvents.event("second", start: start(inMinutes: 120)),
        ]
        controller.failSchedule = [TestEvents.alarmID("first")]

        let result = await engine.reschedule(events: events, snoozeSeconds: snooze)

        XCTAssertEqual(result.scheduledCount, 1)
        XCTAssertEqual(result.failures.map(\.occurrenceID), ["first"])
        XCTAssertEqual(result.failures.first?.message, "schedule refused")
        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("second")])
    }

    func testFailedCancelKeepsTheOldAlarmAndReportsIt() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.failCancel = [TestEvents.alarmID("standup")]
        controller.clearLog()

        let result = await engine.reschedule(events: [event], snoozeSeconds: snooze, force: true)

        XCTAssertEqual(result.failures.map(\.message), ["Cancel failed before reschedule"])
        XCTAssertFalse(controller.calls.contains { $0.hasPrefix("schedule") }, "never two alarms for one ring")
    }

    func testAlarmUnderASecondAwayIsNotCancelledByAForcedReschedule() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        clock.advance(60 - 0.5)
        controller.clearLog()

        let result = await engine.reschedule(events: [event], snoozeSeconds: snooze, force: true)

        XCTAssertEqual(result.skippedTooSoon.map(\.occurrenceID), ["standup"])
        XCTAssertFalse(controller.calls.contains("cancel \(TestEvents.alarmID("standup"))"))
    }

    // MARK: - Missed alarms

    func testAlarmThatNeverRangIsReportedMissed() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        let fire = event.startDate.addingTimeInterval(-600)
        XCTAssertTrue(AlarmJournalStore.missed(now: fire.addingTimeInterval(60)).isEmpty, "inside the grace period")
        XCTAssertEqual(AlarmJournalStore.missed(now: fire.addingTimeInterval(10 * 60)).map(\.occurrenceID), ["standup"])
        XCTAssertTrue(AlarmJournalStore.missed(now: fire.addingTimeInterval(25 * 3600)).isEmpty, "yesterday's misses expire")
    }

    func testTestAlarmIsNeverReportedMissed() async {
        _ = await engine.scheduleTestAlarm(snoozeSeconds: snooze, lead: .always)
        XCTAssertTrue(AlarmJournalStore.missed(now: clock.now.addingTimeInterval(3600)).isEmpty)
    }

    // MARK: - Pause

    func testPauseCancelsWithheldAlarmsAndKeepsLaterOnes() async {
        let soon = TestEvents.event("soon", start: start(inMinutes: 60))
        let later = TestEvents.event("later", start: start(inMinutes: 3 * 24 * 60))
        await engine.reschedule(events: [soon, later], snoozeSeconds: snooze)
        XCTAssertEqual(controller.stored.count, 2)

        AlarmPause.persistedUntil = start(inMinutes: 24 * 60)
        await engine.reschedule(events: [soon, later], snoozeSeconds: snooze, force: true)
        await engine.cancelUndesiredAlarms(events: [soon, later])
        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("later")])

        AlarmPause.persistedUntil = nil
        await engine.reschedule(events: [soon, later], snoozeSeconds: snooze)
        XCTAssertEqual(Set(controller.stored.map(\.id)), [TestEvents.alarmID("soon"), TestEvents.alarmID("later")])
    }

    func testPauseLeavesASnoozeInProgressAlone() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11), minutes: 60)
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        let id = TestEvents.alarmID("standup")
        clock.advance(60)
        controller.setState(.alerting, for: id)
        engine.snooze(id: id)

        AlarmPause.persistedUntil = start(inMinutes: 24 * 60)
        clock.advance(60)
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        await engine.cancelUndesiredAlarms(events: [event])
        XCTAssertEqual(controller.stored.map(\.id), [id], "a pause killed a snooze in progress")
    }

    func testPauseDoesNotStopTheTestAlarm() async {
        AlarmPause.persistedUntil = start(inMinutes: 24 * 60)
        let error = await engine.scheduleTestAlarm(snoozeSeconds: snooze, lead: .always)
        XCTAssertNil(error)
        XCTAssertEqual(controller.requests.count, 1)
    }

    // MARK: - Test alarm

    func testTestAlarmFollowsTheLiveActivityLead() async {
        let always = await engine.scheduleTestAlarm(snoozeSeconds: snooze, lead: .always)
        XCTAssertNil(always)
        let countdown = try! XCTUnwrap(controller.requests.last)
        XCTAssertNil(countdown.fixedDate)
        XCTAssertEqual(countdown.preAlert, 8)
        XCTAssertEqual(AlarmEngine.countdownTarget(for: countdown.id), clock.now.addingTimeInterval(8))

        clock.advance(100)
        _ = await engine.scheduleTestAlarm(snoozeSeconds: snooze, lead: .five)
        let window = try! XCTUnwrap(controller.requests.last)
        XCTAssertEqual(window.fixedDate, clock.now.addingTimeInterval(8))
        XCTAssertEqual(window.preAlert, 8)
        XCTAssertEqual(AlarmEngine.countdownTarget(for: window.id), clock.now.addingTimeInterval(16))
        XCTAssertEqual(AlarmJournalStore.testProbeExpectedRing(), 16)
    }

    func testTestAlarmReportsAFailure() async {
        controller.failSchedule = Set((0 ..< 30).map { _ in UUID() }) // irrelevant IDs
        let ok = await engine.scheduleTestAlarm(snoozeSeconds: snooze, lead: .always)
        XCTAssertNil(ok)

        let id = try! XCTUnwrap(controller.requests.last?.id)
        clock.advance(0) // same second, same test ID
        controller.failSchedule = [id]
        let failed = await engine.scheduleTestAlarm(snoozeSeconds: snooze, lead: .always)
        XCTAssertEqual(failed, "schedule refused")
    }

    // MARK: - Status page

    func testArmedAlarmsAreSoonestFirstWithTitles() async {
        let events = [
            TestEvents.event("later", start: start(inMinutes: 120)),
            TestEvents.event("sooner", start: start(inMinutes: 60)),
        ]
        await engine.reschedule(events: events, snoozeSeconds: snooze)

        let armed = engine.armedAlarms()
        XCTAssertEqual(armed.map(\.title), ["sooner", "later"])
        XCTAssertEqual(armed.map(\.vibrates), [false, false])
        XCTAssertEqual(armed.first?.fireDate, events[1].startDate.addingTimeInterval(-600))
    }
}
