import XCTest
@testable import Calarm

/// The Next alarm widget's data: what the app writes, and what the widget shows when.
final class NextAlarmSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func ring(_ id: String, in seconds: TimeInterval) -> NextAlarmSnapshot.Ring {
        NextAlarmSnapshot.Ring(eventID: id, title: id.capitalized, fireDate: now.addingTimeInterval(seconds))
    }

    func testKeepsOnlyUpcomingRingsSoonestFirst() {
        let snapshot = NextAlarmSnapshot(
            rings: [ring("later", in: 7_200), ring("gone", in: -60), ring("soon", in: 600)],
            pausedUntil: nil, accent: nil, now: now
        )
        XCTAssertEqual(snapshot.rings.map(\.eventID), ["soon", "later"])
        XCTAssertFalse(snapshot.truncated)
    }

    func testCapsRingsAndRemembersThatMoreExisted() {
        let many = (1...(NextAlarmSnapshot.maxRings + 4)).map { ring("r\($0)", in: TimeInterval($0) * 600) }
        let snapshot = NextAlarmSnapshot(rings: many, pausedUntil: nil, accent: nil, now: now)
        XCTAssertEqual(snapshot.rings.count, NextAlarmSnapshot.maxRings)
        XCTAssertTrue(snapshot.truncated)
    }

    func testAPauseAlreadyOverIsDropped() {
        let snapshot = NextAlarmSnapshot(rings: [], pausedUntil: now.addingTimeInterval(-1), accent: nil, now: now)
        XCTAssertNil(snapshot.pausedUntil)
    }

    func testBoardShowsNextRingAndTheFollowingTwo() {
        let rings = [ring("a", in: 60), ring("b", in: 120), ring("c", in: 180), ring("d", in: 240)]
        let snapshot = NextAlarmSnapshot(rings: rings, pausedUntil: nil, accent: nil, now: now)
        XCTAssertEqual(snapshot.board(at: now), .ring(rings[0], following: [rings[1], rings[2]]))
    }

    func testBoardMovesOnOnceARingTimeIsReached() {
        let rings = [ring("a", in: 60), ring("b", in: 120)]
        let snapshot = NextAlarmSnapshot(rings: rings, pausedUntil: nil, accent: nil, now: now)
        XCTAssertEqual(snapshot.board(at: rings[0].fireDate), .ring(rings[1], following: []))
        XCTAssertEqual(snapshot.board(at: rings[1].fireDate), .idle)
    }

    func testRunningOutOfATruncatedListAsksForTheAppNotNothingArmed() {
        let many = (1...(NextAlarmSnapshot.maxRings + 1)).map { ring("r\($0)", in: TimeInterval($0) * 600) }
        let snapshot = NextAlarmSnapshot(rings: many, pausedUntil: nil, accent: nil, now: now)
        XCTAssertEqual(snapshot.board(at: now.addingTimeInterval(1_000_000)), .stale)
    }

    func testPauseWinsUntilItEnds() {
        let until = now.addingTimeInterval(3_600)
        let after = ring("after", in: 7_200)
        let snapshot = NextAlarmSnapshot(rings: [after], pausedUntil: until, accent: nil, now: now)
        XCTAssertEqual(snapshot.board(at: now), .paused(until: until))
        XCTAssertEqual(snapshot.board(at: until), .ring(after, following: []))
    }

    func testTimelineHasAnEntryAtEachRingTheDayBeforeAndThePauseEnd() {
        let until = now.addingTimeInterval(1_800)
        let near = ring("near", in: 3_600)
        let far = ring("far", in: 2 * 86_400)
        let snapshot = NextAlarmSnapshot(rings: [near, far], pausedUntil: until, accent: nil, now: now)
        XCTAssertEqual(
            NextAlarmSnapshot.timelineDates(for: snapshot, now: now),
            [now, until, near.fireDate, far.fireDate.addingTimeInterval(-86_400), far.fireDate]
        )
    }

    func testTimelineWithoutASnapshotIsJustNow() {
        XCTAssertEqual(NextAlarmSnapshot.timelineDates(for: nil, now: now), [now])
    }

    func testTimerOnlyInsideADay() {
        XCTAssertTrue(NextAlarmSnapshot.showsTimer(until: now.addingTimeInterval(3_600), at: now))
        XCTAssertFalse(NextAlarmSnapshot.showsTimer(until: now.addingTimeInterval(86_400), at: now))
    }

    func testRingLabelNamesTheDayOnlyWhenItIsNotToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let locale = Locale(identifier: "en_US")
        let morning = calendar.date(from: DateComponents(year: 2027, month: 3, day: 2, hour: 8))!
        let fire = morning.addingTimeInterval(50 * 60)
        let today = NextAlarmSnapshot.ringLabel(fire, at: morning, calendar: calendar, locale: locale)
        let tomorrow = NextAlarmSnapshot.ringLabel(fire.addingTimeInterval(86_400), at: morning, calendar: calendar, locale: locale)
        // The space before AM differs between Foundation versions, so only the parts are checked.
        XCTAssertTrue(today.hasPrefix("RINGS 8:50"), today)
        XCTAssertFalse(today.contains("TUE"), today)
        XCTAssertTrue(tomorrow.hasPrefix("RINGS WED 8:50"), tomorrow)
    }

    func testRoundTripsThroughJSONAndSkipsRewritingTheSameBytes() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("next-alarm-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let snapshot = NextAlarmSnapshot(rings: [ring("a", in: 60)], pausedUntil: now.addingTimeInterval(30), accent: "mint", now: now)

        XCTAssertTrue(NextAlarmSnapshotStore.write(snapshot, to: url))
        XCTAssertEqual(NextAlarmSnapshotStore.read(from: url), snapshot)
        XCTAssertFalse(NextAlarmSnapshotStore.write(snapshot, to: url))
    }

    func testANewerSchemaIsNotRead() throws {
        var snapshot = NextAlarmSnapshot(rings: [], pausedUntil: nil, accent: nil, now: now)
        snapshot.version = NextAlarmSnapshot.schemaVersion + 1
        XCTAssertNil(NextAlarmSnapshotStore.decode(try NextAlarmSnapshotStore.encode(snapshot)))
    }

    func testNoContainerMeansNoWrite() {
        XCTAssertFalse(NextAlarmSnapshotStore.write(NextAlarmSnapshot(rings: [], pausedUntil: nil, accent: nil, now: now), to: nil))
        XCTAssertNil(NextAlarmSnapshotStore.read(from: nil))
    }
}
