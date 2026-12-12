//
//  AlarmChangeSummaryTests.swift
//  CalarmTests
//

import XCTest
@testable import Calarm

final class AlarmChangeSummaryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ring(
        _ id: String,
        _ title: String = "Standup",
        in seconds: TimeInterval,
        kind: AlarmChangeSummary.Ring.Kind = .event
    ) -> AlarmChangeSummary.Ring {
        AlarmChangeSummary.Ring(occurrenceID: id, title: title, ringDate: now.addingTimeInterval(seconds), kind: kind)
    }

    private func changes(
        _ previous: [AlarmChangeSummary.Ring],
        _ current: [AlarmChangeSummary.Ring],
        moved: [String: String] = [:]
    ) -> [AlarmChangeSummary.Change] {
        AlarmChangeSummary.changes(previous: previous, current: current, moved: moved, now: now)
    }

    private func at(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(seconds) }

    private func time(_ date: Date) -> String {
        let minutes = Int(date.timeIntervalSince(now) / 60)
        return "+\(minutes)m"
    }

    func testUnchangedRingIsNoChange() {
        XCTAssertEqual(changes([ring("a", in: 3600)], [ring("a", in: 3600)]), [])
    }

    func testRingMovedUnderSameIDIsReported() {
        XCTAssertEqual(
            changes([ring("a", in: 3600)], [ring("a", in: 5400)]),
            [.moved(title: "Standup", from: at(3600), to: at(5400))]
        )
    }

    func testRingMovedUnderNewIDFollowsContinuityMapping() {
        XCTAssertEqual(
            changes([ring("a", in: 3600)], [ring("b", "Renamed", in: 5400)], moved: ["a": "b"]),
            [.moved(title: "Standup", from: at(3600), to: at(5400))]
        )
    }

    func testDefaultArmedMeetingUnderNewIDMatchesBySameTitleWithinADay() {
        XCTAssertEqual(
            changes([ring("a", in: 3600)], [ring("b", in: 7200)]),
            [.moved(title: "Standup", from: at(3600), to: at(7200))]
        )
    }

    func testTitleMatchIgnoresOccurrencesThatWereAlreadyThere() {
        let tomorrow = ring("tomorrow", in: 3600 + 86_000)
        XCTAssertEqual(
            changes([ring("a", in: 3600), tomorrow], [tomorrow]),
            [.removed(title: "Standup", was: at(3600))]
        )
    }

    func testRemovedMeetingIsReported() {
        XCTAssertEqual(
            changes([ring("a", in: 3600), ring("b", "Review", in: 7200)], [ring("b", "Review", in: 7200)]),
            [.removed(title: "Standup", was: at(3600))]
        )
    }

    func testMeetingStillThereButNoLongerRingingIsRemoved() {
        XCTAssertEqual(
            changes([ring("a", in: 3600)], []),
            [.removed(title: "Standup", was: at(3600))]
        )
    }

    func testMeetingMovedSoItsRingIsPastIsRemoved() {
        XCTAssertEqual(
            changes([ring("a", in: 3600)], [ring("a", in: -60)]),
            [.removed(title: "Standup", was: at(3600))]
        )
    }

    func testRingAlreadyPastIsIgnored() {
        XCTAssertEqual(changes([ring("a", in: -60)], []), [])
        XCTAssertEqual(changes([ring("a", in: -60)], [ring("a", in: 3600)]), [])
    }

    func testShiftUnderAMinuteIsIgnored() {
        XCTAssertEqual(changes([ring("a", in: 3600)], [ring("b", in: 3630)], moved: ["a": "b"]), [])
    }

    func testShiftOfExactlyAMinuteIsReported() {
        XCTAssertEqual(
            changes([ring("a", in: 3600)], [ring("a", in: 3660)]),
            [.moved(title: "Standup", from: at(3600), to: at(3660))]
        )
    }

    func testTestAlarmsAndSnoozesAreIgnored() {
        let previous = [ring("test", "Test alarm", in: 10, kind: .test), ring("a", in: 120, kind: .snooze)]
        XCTAssertEqual(changes(previous, []), [])
    }

    func testMeetingWithTwoAlarmsIsOneChange() {
        XCTAssertEqual(
            changes([ring("a", in: 3000), ring("a", in: 3600)], [ring("a", in: 4800), ring("a", in: 5400)]),
            [.moved(title: "Standup", from: at(3000), to: at(4800))]
        )
    }

    func testChangesAreInOldRingOrder() {
        let previous = [ring("b", "Review", in: 7200), ring("a", in: 3600)]
        XCTAssertEqual(
            changes(previous, []),
            [.removed(title: "Standup", was: at(3600)), .removed(title: "Review", was: at(7200))]
        )
    }

    func testOneMovedChangeIsTheWholeNotice() {
        let notice = AlarmChangeSummary.notice(for: [.moved(title: "Standup", from: at(600), to: at(2400))], time: time)
        XCTAssertEqual(notice, AlarmChangeSummary.Notice(title: "Standup moved: now rings +40m (was +10m)", lines: []))
    }

    func testOneRemovedChangeIsTheWholeNotice() {
        let notice = AlarmChangeSummary.notice(for: [.removed(title: "Standup", was: at(600))], time: time)
        XCTAssertEqual(notice, AlarmChangeSummary.Notice(title: "Standup removed: it will not ring", lines: []))
    }

    func testSeveralChangesAreCountedWithALineEach() {
        let notice = AlarmChangeSummary.notice(for: [
            .moved(title: "Standup", from: at(600), to: at(2400)),
            .removed(title: "Review", was: at(1200)),
            .removed(title: "1:1", was: at(1800)),
        ], time: time)
        XCTAssertEqual(notice, AlarmChangeSummary.Notice(title: "3 alarms changed", lines: [
            "Standup moved: now rings +40m (was +10m)",
            "Review removed: it will not ring",
            "1:1 removed: it will not ring",
        ]))
    }

    func testNoChangesIsNoNotice() {
        XCTAssertNil(AlarmChangeSummary.notice(for: [], time: time))
    }
}
