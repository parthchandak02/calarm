import XCTest
@testable import Calarm

/// The words behind Smart arming's status; mirrored by Android `SmartArmingReportTest`.
@MainActor
final class SmartArmingReportTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let utc = TimeZone(identifier: "UTC")!
    private let english = Locale(identifier: "en_US")

    override func setUp() async throws { TestPersistence.reset() }
    override func tearDown() async throws { TestPersistence.reset() }

    private func candidate(_ id: String, inHours hours: Double = 3, mine: Bool = false, declined: Bool = false, lead: TimeInterval? = nil, busy: Bool = false) -> SmartArmingCandidate {
        SmartArmingCandidate(
            input: SmartArmingInput(
                occurrenceID: id, title: id, calendarTitle: "Personal",
                startDate: now.addingTimeInterval(hours * 3600), durationMinutes: 30,
                facts: MeetingFacts(), isBusyOnly: busy
            ),
            hasUserChoice: mine, isDeclined: declined, leadWithoutModel: lead
        )
    }

    private func decision(_ candidate: SmartArmingCandidate, arm: Bool, _ reason: String, key: String? = nil, at: TimeInterval? = nil) -> SmartArmingDecision {
        SmartArmingDecision(arm: arm, reason: reason, inputKey: key ?? SmartArming.inputKey(candidate.input), decidedAt: at, maySilence: true)
    }

    private func make(_ candidates: [SmartArmingCandidate], _ decisions: [String: SmartArmingDecision] = [:], defaultAlarm: String? = nil) -> SmartArmingReport {
        SmartArmingReport.make(candidates: candidates, decisions: decisions, defaultAlarm: defaultAlarm, now: now, timeZone: utc, locale: english)
    }

    func testADefaultAlarmLeavesTheModelDeciding() {
        let report = make([candidate("a", lead: 60), candidate("b", lead: 60)], defaultAlarm: "1 minute before")
        XCTAssertEqual(
            report.status,
            "Still to check: 2 events in the next 7 days, the next time CALarm syncs while open. Until then your default alarm (1 minute before) rings."
        )
    }

    func testNothingToDecideSaysWhoDecided() {
        let report = make([candidate("a", mine: true, lead: 600), candidate("b", mine: true), candidate("c", declined: true), candidate("d", lead: 60, busy: true)])
        XCTAssertEqual(report.status, "Nothing to decide. Of the 4 events in the next 7 days, 2 you set yourself, 1 you declined, 1 shared only as busy, so your default alarm rings.")
    }

    func testNoEventsInTheWindow() {
        XCTAssertEqual(make([candidate("late", inHours: 24 * 8), candidate("past", inHours: -1)]).status, "Nothing to decide: no events in the next 7 days.")
    }

    func testDecisionsAreCountedAndListedSoonestFirst() {
        let a = candidate("a", inHours: 5)
        let b = candidate("b", inHours: 2)
        let changed = candidate("changed", inHours: 1)
        let mine = candidate("mine", mine: true)
        let report = make([a, b, changed, mine], [
            "a": decision(a, arm: true, "client call", at: 1_800_000_000),
            "b": decision(b, arm: false, "errand", at: 1_799_990_000),
            "changed": decision(changed, arm: false, "stale", key: "old"),
            "mine": decision(mine, arm: true, "yours now"),
        ], defaultAlarm: "1 minute before")
        XCTAssertEqual(report.items.map(\.id), ["b", "a"])
        XCTAssertEqual(report.items.map(\.detail), ["Left off: errand", "Armed: client call"])
        XCTAssertTrue(report.status.hasPrefix("Armed 1 and left 1 off, of the events in the next 7 days you haven’t set yourself. Still to check: 1 event in the next 7 days, the next time CALarm syncs while open. Until then your default alarm (1 minute before) rings. Last decision Fri"), report.status)
    }

    func testEventNoteSaysWhenAndWhy() {
        let armed = SmartArmingMark(armed: true, reason: "client call", decidedAt: nil)
        XCTAssertEqual(SmartArmingReport.eventNote(armed), "Armed by smart arming: client call. Turn it off and it stays off.")
        let left = SmartArmingMark(armed: false, reason: "errand", decidedAt: 1_800_000_000)
        let note = SmartArmingReport.eventNote(left, timeZone: utc, locale: english)
        XCTAssertTrue(note.hasPrefix("Left off by smart arming Fri"), note)
        XCTAssertTrue(note.hasSuffix(": errand. It will not ring unless you add an alarm."), note)
    }

    func testAnswersSavedBeforeTheTimeWasKeptStillLoad() throws {
        let old = Data(#"{"arm":true,"reason":"1:1","inputKey":"k"}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(SmartArmingDecision.self, from: old), SmartArmingDecision(arm: true, reason: "1:1", inputKey: "k"))
    }
}
