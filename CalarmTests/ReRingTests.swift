import XCTest
@testable import Calarm

/// Settings → Alarms → Ring again if unanswered: the pure rules, and the backup alarms
/// `AlarmEngine` arms, keeps and cancels behind each ring.
@MainActor
final class ReRingTests: XCTestCase {
    private var controller: FakeAlarmController!
    private var clock: TestClock!
    private var engine: AlarmEngine!
    private let snooze: TimeInterval = 300

    override func setUp() async throws {
        TestPersistence.reset()
        controller = FakeAlarmController()
        clock = TestClock(Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)))
        engine = AlarmEngine(controller: controller, now: { [unowned self] in self.clock.now })
    }

    override func tearDown() async throws {
        TestPersistence.reset()
    }

    private func start(inMinutes minutes: Double) -> Date {
        clock.now.addingTimeInterval(minutes * 60)
    }

    private func backupID(_ occurrenceID: String, _ offset: AlarmOffsetOption = .tenMinutes) -> UUID {
        ReRingPolicy.backupID(for: TestEvents.alarmID(occurrenceID, offset))
    }

    private func setOption(_ option: ReRingOption) {
        CalarmPersistence.setInteger(option.rawValue, forKey: CalarmPersistence.Key.reRingMinutes)
    }

    // MARK: - Rules

    func testDefaultIsFiveMinutesUnderTheKeyAndroidUses() {
        XCTAssertEqual(ReRingOption.persisted, .five)
        XCTAssertEqual(CalarmPersistence.Key.reRingMinutes, "calarm.alarm.reRingMinutes")
        setOption(.off)
        XCTAssertEqual(ReRingOption.persisted, .off)
        CalarmPersistence.setInteger(7, forKey: CalarmPersistence.Key.reRingMinutes)
        XCTAssertEqual(ReRingOption.persisted, .five)
        XCTAssertEqual(ReRingOption.allCases.map(\.tile), ["OFF", "2", "5", "10"])
    }

    func testBackupRingsTheUnansweredWindowPlusTheGapAfterTheRing() {
        let ring = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(ReRingPolicy.backupFireDate(ring: ring, option: .off))
        XCTAssertEqual(ReRingPolicy.backupFireDate(ring: ring, option: .two), ring.addingTimeInterval(5 * 60))
        XCTAssertEqual(ReRingPolicy.backupFireDate(ring: ring, option: .ten), ring.addingTimeInterval(13 * 60))
    }

    func testBackupIDIsStableAndNeverTheRingsOwn() {
        let id = TestEvents.alarmID("standup")
        XCTAssertEqual(ReRingPolicy.backupID(for: id), ReRingPolicy.backupID(for: id))
        XCTAssertNotEqual(ReRingPolicy.backupID(for: id), id)
        XCTAssertNotEqual(ReRingPolicy.backupID(for: id), AlarmSchedulingHelpers.fallbackAlarmID(for: id))
    }

    func testPlanCoversOnlyTheSoonestRings() {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let rings = (0..<12).reversed().map { (id: TestEvents.alarmID("e\($0)"), fireDate: base.addingTimeInterval(Double($0) * 3_600)) }
        let plan = ReRingPolicy.plan(rings: rings, option: .five)
        XCTAssertEqual(plan.count, ReRingPolicy.backupLimit)
        XCTAssertEqual(plan.map(\.primaryID), (0..<ReRingPolicy.backupLimit).map { TestEvents.alarmID("e\($0)") })
        XCTAssertTrue(ReRingPolicy.plan(rings: rings, option: .off).isEmpty)
    }

    func testPlanSkipsABackupThatLandsOnAnotherRing() {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let first = (id: TestEvents.alarmID("a"), fireDate: base)
        let second = (id: TestEvents.alarmID("b"), fireDate: base.addingTimeInterval(8 * 60 + 30))
        let plan = ReRingPolicy.plan(rings: [first, second], option: .five)
        XCTAssertEqual(plan.map(\.primaryID), [second.id], "the second ring wakes the user for the first")
    }

    func testUnplannedBackupIsKeptOnlyOnceItsRingRang() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(ReRingPolicy.keepsUnplanned(primaryFireDate: now.addingTimeInterval(-60), primaryRang: false, now: now))
        XCTAssertTrue(ReRingPolicy.keepsUnplanned(primaryFireDate: now.addingTimeInterval(60), primaryRang: true, now: now))
        XCTAssertFalse(ReRingPolicy.keepsUnplanned(primaryFireDate: now.addingTimeInterval(60), primaryRang: false, now: now))
    }

    func testLogLineMatchesAndroid() {
        XCTAssertEqual(ReRingPolicy.logText(title: "Standup"), "rang again: Standup")
    }

    // MARK: - Engine

    func testEachRingGetsAnAlertOnlyBackup() async {
        let start = start(inMinutes: 60)
        let event = TestEvents.event("standup", start: start)

        let result = await engine.reschedule(events: [event], snoozeSeconds: snooze)

        XCTAssertEqual(result.scheduledCount, 1, "a backup is not counted as a ring")
        let backup = try! XCTUnwrap(controller.requests.first { $0.id == backupID("standup") })
        XCTAssertEqual(backup.fixedDate, start.addingTimeInterval(-10 * 60 + 8 * 60))
        XCTAssertEqual(backup.preAlert, LiveActivityWindow.alertOnlyPreAlert)
        XCTAssertFalse(backup.showsCountdown)
        XCTAssertEqual(backup.postAlert, snooze)
        XCTAssertEqual(backup.title, "standup")
        XCTAssertTrue(AlarmEngine.isReRingBackup(backupID("standup")))
        XCTAssertEqual(controller.calls.last, "schedule \(backupID("standup"))", "backups go after every ring")
    }

    func testTheBackupPlaysTheChosenSound() async {
        CalarmPersistence.setString(AlarmSound.allCases.first { $0 != .system }?.rawValue, forKey: CalarmPersistence.Key.alarmSound)
        _ = await engine.reschedule(events: [TestEvents.event("standup", start: start(inMinutes: 60))], snoozeSeconds: snooze)

        let backup = try! XCTUnwrap(controller.requests.first { $0.id == backupID("standup") })
        XCTAssertNotEqual(backup.sound, .system)
        XCTAssertEqual(backup.sound, controller.requests.first { $0.id == TestEvents.alarmID("standup") }?.sound)
    }

    func testUnchangedScheduleLeavesBackupsAlone() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.clearLog()

        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        await engine.reconcileAlarmLifecycle(events: [event])

        XCTAssertTrue(controller.calls.isEmpty, "\(controller.calls)")
    }

    func testStopCancelsTheBackup() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        clock.advance(60)
        controller.setState(.alerting, for: TestEvents.alarmID("standup"))

        engine.stop(id: TestEvents.alarmID("standup"))

        XCTAssertTrue(controller.cancelledIDs.contains(backupID("standup")))
        XCTAssertTrue(controller.stored.isEmpty)
        XCTAssertFalse(AlarmEngine.isReRingBackup(backupID("standup")))
    }

    func testSnoozeCancelsTheBackup() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        clock.advance(60)
        controller.setState(.alerting, for: TestEvents.alarmID("standup"))

        engine.snooze(id: TestEvents.alarmID("standup"))

        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("standup")])
    }

    func testUnansweredRingKeepsItsBackup() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        clock.advance(120)
        controller.setState(.alerting, for: TestEvents.alarmID("standup"))
        controller.clearLog()

        await engine.reconcileAlarmLifecycle(events: [event])
        await engine.reschedule(events: [event], snoozeSeconds: snooze, force: true)

        XCTAssertFalse(controller.cancelledIDs.contains(backupID("standup")))
        XCTAssertTrue(controller.stored.contains { $0.id == backupID("standup") })
    }

    func testBackupOfARingThatRangIsKeptWhenItsEventLeaves() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        clock.advance(120)
        controller.stored.removeAll { $0.id == TestEvents.alarmID("standup") }

        await engine.cancelRemoved(eventIDs: ["standup"])
        await engine.reschedule(events: [], snoozeSeconds: snooze, force: true)

        XCTAssertTrue(controller.stored.contains { $0.id == backupID("standup") })
    }

    func testSpentBackupIsEndedLikeARing() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 11))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        controller.stored.removeAll { $0.id == TestEvents.alarmID("standup") }
        clock.advance(9 * 60)
        controller.setState(.alerting, for: backupID("standup"))
        let held = await engine.reconcileAlarmLifecycle(events: [event])
        XCTAssertEqual(held, 0, "a ringing backup is held like a ring")

        clock.advance(20 * 60)
        await engine.reconcileAlarmLifecycle(events: [event])

        XCTAssertTrue(controller.stored.isEmpty)
    }

    func testDisarmingCancelsTheBackup() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        await engine.reschedule(events: [TestEvents.event("standup", start: event.startDate, offsets: [])], snoozeSeconds: snooze)

        XCTAssertTrue(controller.stored.isEmpty)
        XCTAssertTrue(AlarmEngine.reRingRecords().isEmpty)
    }

    func testRemovedEventCancelsTheBackupOfAnUpcomingRing() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        await engine.cancelRemoved(eventIDs: ["standup"])

        XCTAssertTrue(controller.stored.isEmpty)
    }

    func testMovedMeetingMovesItsBackup() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        await engine.reschedule(events: [event], snoozeSeconds: snooze)
        let moved = TestEvents.event("standup", start: start(inMinutes: 90))

        await engine.reschedule(events: [moved], snoozeSeconds: snooze)

        let backup = try! XCTUnwrap(controller.stored.first { $0.id == backupID("standup") })
        XCTAssertEqual(backup.fixedDate, moved.startDate.addingTimeInterval(-2 * 60))
    }

    func testTurningItOffCancelsBackupsAndChangesTheFingerprint() async {
        let event = TestEvents.event("standup", start: start(inMinutes: 60))
        let on = engine.schedulingFingerprint(for: [event], snoozeSeconds: snooze)
        await engine.reschedule(events: [event], snoozeSeconds: snooze)

        setOption(.off)
        XCTAssertNotEqual(on, engine.schedulingFingerprint(for: [event], snoozeSeconds: snooze))
        await engine.reschedule(events: [event], snoozeSeconds: snooze, force: true)

        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("standup")])
    }

    func testRefusedRingGivesBackTheBackupSlots() async {
        let first = TestEvents.event("first", start: start(inMinutes: 60))
        let second = TestEvents.event("second", start: start(inMinutes: 120))
        await engine.reschedule(events: [first], snoozeSeconds: snooze)
        XCTAssertTrue(controller.stored.contains { $0.id == backupID("first") })
        controller.failSchedule = [TestEvents.alarmID("second")]

        let result = await engine.reschedule(events: [first, second], snoozeSeconds: snooze)

        XCTAssertEqual(result.failures.count, 1)
        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("first")])
    }

    func testRefusedBackupIsNotAScheduleFailure() async {
        controller.failSchedule = [backupID("standup")]
        let result = await engine.reschedule(events: [TestEvents.event("standup", start: start(inMinutes: 60))], snoozeSeconds: snooze)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(controller.stored.map(\.id), [TestEvents.alarmID("standup")])
    }

    func testStatusListsTheBackupAsAgain() async {
        await engine.reschedule(events: [TestEvents.event("standup", start: start(inMinutes: 60))], snoozeSeconds: snooze)
        XCTAssertEqual(engine.armedAlarms().map(\.title), ["standup", "standup · again"])
    }
}
