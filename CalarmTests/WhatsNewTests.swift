import XCTest
@testable import Calarm

final class WhatsNewTests: XCTestCase {
    private func release(_ version: String) -> WhatsNewRelease {
        WhatsNewRelease(version: version, date: "2026-12-14", notes: [WhatsNewNote(title: "t\(version)", detail: "d")])
    }

    private lazy var releases = [release("1.0.3"), release("1.0.2"), release("1.0.1"), release("1.0")]

    func testCompareIsNumericAndPadsMissingParts() {
        XCTAssertEqual(WhatsNew.compare("1.0", "1.0.0"), .orderedSame)
        XCTAssertEqual(WhatsNew.compare("1.0.2", "1.0.10"), .orderedAscending)
        XCTAssertEqual(WhatsNew.compare("2.0", "1.9.9"), .orderedDescending)
        XCTAssertEqual(WhatsNew.compare("1.0.0-staging", "1.0.0"), .orderedSame)
    }

    func testFreshInstallStartsOnCurrentAndSeesNothing() {
        let lastSeen = WhatsNew.initialLastSeen(isReturningUser: false, current: "1.0.2", releases: releases)
        XCTAssertEqual(lastSeen, "1.0.2")
        XCTAssertTrue(WhatsNew.releasesToAnnounce(releases, lastSeen: lastSeen, current: "1.0.2").isEmpty)
    }

    func testReturningUserWithoutStoredVersionSeesOnlyCurrent() {
        let lastSeen = WhatsNew.initialLastSeen(isReturningUser: true, current: "1.0.2", releases: releases)
        XCTAssertEqual(lastSeen, "1.0.1")
        XCTAssertEqual(WhatsNew.releasesToAnnounce(releases, lastSeen: lastSeen, current: "1.0.2").map(\.version), ["1.0.2"])
    }

    func testReturningUserOnOldestListedVersionStillSeesIt() {
        XCTAssertEqual(WhatsNew.initialLastSeen(isReturningUser: true, current: "1.0", releases: releases), "0")
    }

    func testSkippedVersionsAreAnnouncedTogetherNewestFirst() {
        let shown = WhatsNew.releasesToAnnounce(releases, lastSeen: "1.0", current: "1.0.3")
        XCTAssertEqual(shown.map(\.version), ["1.0.3", "1.0.2", "1.0.1"])
    }

    func testNothingWhenUpToDateDowngradedOrUnset() {
        XCTAssertTrue(WhatsNew.releasesToAnnounce(releases, lastSeen: "1.0.2", current: "1.0.2").isEmpty)
        XCTAssertTrue(WhatsNew.releasesToAnnounce(releases, lastSeen: "1.0.3", current: "1.0.2").isEmpty)
        XCTAssertTrue(WhatsNew.releasesToAnnounce(releases, lastSeen: nil, current: "1.0.2").isEmpty)
    }

    func testVersionWithoutNotesAnnouncesNothing() {
        XCTAssertTrue(WhatsNew.releasesToAnnounce(releases, lastSeen: "1.0.3", current: "1.0.4").isEmpty)
    }

    func testPlatformFilterDropsOtherPlatformsReleasesAndNotes() throws {
        let json = """
        {"versions":[
          {"version":"1.0.2","date":"2026-12-14","notes":[
            {"title":"Both","detail":"x"},
            {"title":"Droid","detail":"x","platforms":["android"]}]},
          {"version":"1.0.1","date":"2026-12-07","platforms":["android"],"notes":[{"title":"A","detail":"x"}]},
          {"version":"1.0.3","date":"2026-12-20","notes":[{"title":"Only droid","detail":"x","platforms":["android"]}]}
        ]}
        """
        let parsed = WhatsNew.parse(Data(json.utf8), platform: "ios")
        XCTAssertEqual(parsed.map(\.version), ["1.0.2"])
        XCTAssertEqual(parsed.first?.notes.map(\.title), ["Both"])
    }

    func testBadJSONIsEmpty() {
        XCTAssertTrue(WhatsNew.parse(Data("nope".utf8)).isEmpty)
    }

    func testDisplayDate() {
        XCTAssertEqual(WhatsNew.displayDate("2026-12-14", locale: Locale(identifier: "en_GB")), "14 Dec 2026")
        XCTAssertEqual(WhatsNew.displayDate("soon"), "soon")
    }

    /// The shipped file parses on both platforms, has no notes for a version newer than the
    /// app (they would never show), and keeps each note short. A version with no notes is
    /// allowed: it ships quietly, so a bug-fix release is never blocked here.
    func testShippedFileParsesAndFitsTheAppVersion() throws {
        // Resolved: scripts/test-logic.sh runs this file through a symlink.
        let root = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Calarm/WhatsNew/whats-new.json"))
        let pbxproj = try String(contentsOf: root.appendingPathComponent("Calarm.xcodeproj/project.pbxproj"), encoding: .utf8)
        let marketing = try XCTUnwrap(
            pbxproj.range(of: #"MARKETING_VERSION = ([0-9.]+);"#, options: .regularExpression)
                .map { String(pbxproj[$0]).replacingOccurrences(of: "MARKETING_VERSION = ", with: "").replacingOccurrences(of: ";", with: "") }
        )
        for platform in ["ios", "android"] {
            let parsed = WhatsNew.parse(data, platform: platform)
            XCTAssertFalse(parsed.isEmpty, platform)
            let newest = try XCTUnwrap(parsed.first?.version)
            XCTAssertNotEqual(WhatsNew.compare(newest, marketing), .orderedDescending, "\(platform): notes for \(newest), app is \(marketing)")
            for release in parsed {
                for note in release.notes {
                    XCTAssertLessThanOrEqual(note.title.count, 40, note.title)
                    XCTAssertLessThanOrEqual(note.detail.count, 160, note.detail)
                }
            }
        }
    }
}
