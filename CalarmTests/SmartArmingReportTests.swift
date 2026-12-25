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

    private func make(_ candidates: [SmartArmingCandidate], _ decisions: [String: SmartArmingDecision] = [:], hasDefaultAlarm: Bool = false) -> SmartArmingReport {
        SmartArmingReport.make(candidates: candidates, decisions: decisions, hasDefaultAlarm: hasDefaultAlarm, now: now, timeZone: utc, locale: english)
    }

    func testADefaultAlarmLeavesTheModelDeciding() {
        let report = make([candidate("a", lead: 60), candidate("b", lead: 60)], hasDefaultAlarm: true)
        XCTAssertEqual(report.status, "2 not checked yet (default alarm rings)")
    }

    func testNothingToDecideSaysWhoDecided() {
        let report = make([candidate("a", mine: true, lead: 600), candidate("b", mine: true), candidate("c", declined: true), candidate("d", lead: 60, busy: true)])
        XCTAssertEqual(report.status, "Nothing to decide: 2 set by you · 1 declined · 1 only “busy” (default alarm rings)")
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
        ], hasDefaultAlarm: true)
        XCTAssertEqual(report.items.map(\.id), ["b", "a"])
        XCTAssertEqual(report.items.map(\.spoken), ["b, left off: errand", "a, armed: client call"])
        XCTAssertTrue(report.status.hasPrefix("1 armed · 1 left off · 1 not checked yet (default alarm rings) · checked Fri"), report.status)
    }

    func testEventNoteHasTheWholeReason() {
        let armed = SmartArmingMark(armed: true, reason: "Travel departure with hard deadline")
        XCTAssertEqual(SmartArmingReport.eventNote(armed), "Armed by smart arming: Travel departure with hard deadline")
        XCTAssertEqual(SmartArmingReport.eventNote(SmartArmingMark(armed: false, reason: "errand")), "Left off by smart arming: errand")
    }

    func testAnswersSavedBeforeTheTimeWasKeptStillLoad() throws {
        let old = Data(#"{"arm":true,"reason":"1:1","inputKey":"k"}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(SmartArmingDecision.self, from: old), SmartArmingDecision(arm: true, reason: "1:1", inputKey: "k"))
    }
}
