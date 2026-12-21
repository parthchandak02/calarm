import XCTest
@testable import Calarm

@MainActor
final class AppUpdateTests: XCTestCase {
    private let suite = "AppUpdateTests"
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var defaults: UserDefaults!

    override func setUp() async throws {
        RoutedURLProtocol.reset()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws {
        RoutedURLProtocol.reset()
        defaults.removePersistentDomain(forName: suite)
    }

    private func answer(version: String, minimumOS: String = "26.0") {
        RoutedURLProtocol.handler = { _ in
            .json("\n\n{\"resultCount\":1,\"results\":[{\"version\":\"\(version)\",\"minimumOsVersion\":\"\(minimumOS)\",\"trackId\":1}]}")
        }
    }

    private func check(at date: Date, systemVersion: String = "26.2.0") async {
        await AppUpdateChecker.checkIfDue(session: RoutedURLProtocol.session(), defaults: defaults, now: date, systemVersion: systemVersion)
    }

    private var latest: String? { defaults.string(forKey: AppUpdate.latestVersionKey) }

    func testAsksTheStoreOnceADay() async {
        answer(version: "1.0.4")
        await check(at: now)
        await check(at: now.addingTimeInterval(23 * 3600))
        XCTAssertEqual(RoutedURLProtocol.recordedRequests.count, 1)
        XCTAssertEqual(latest, "1.0.4")

        answer(version: "1.0.5")
        await check(at: now.addingTimeInterval(24 * 3600))
        XCTAssertEqual(RoutedURLProtocol.recordedRequests.count, 2)
        XCTAssertEqual(latest, "1.0.5")
    }

    func testRequestCarriesOnlyTheStoreID() async {
        answer(version: "1.0.4")
        await check(at: now)
        XCTAssertEqual(RoutedURLProtocol.recordedRequests.first?.url?.absoluteString, "https://itunes.apple.com/lookup?id=6787163619")
    }

    func testFailuresKeepTheLastAnswerAndRetryAtTheNextOpen() async {
        answer(version: "1.0.4")
        await check(at: now)
        let nextDay = now.addingTimeInterval(25 * 3600)

        RoutedURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        await check(at: nextDay)
        RoutedURLProtocol.handler = { _ in .failure(503) }
        await check(at: nextDay)
        RoutedURLProtocol.handler = { _ in .json("{\"resultCount\":0,\"results\":[]}") }
        await check(at: nextDay)
        XCTAssertEqual(latest, "1.0.4")

        answer(version: "1.0.5")
        await check(at: nextDay)
        XCTAssertEqual(latest, "1.0.5")
    }

    func testAnUpdateThisIOSCannotInstallIsNotOffered() async {
        answer(version: "2.0", minimumOS: "27.0")
        await check(at: now, systemVersion: "26.4.1")
        XCTAssertEqual(latest, "")
        XCTAssertNil(AppUpdate.available(latest: latest ?? "", current: "1.0.3"))
    }

    func testOnlyANewerVersionIsAvailable() {
        XCTAssertEqual(AppUpdate.available(latest: "1.0.10", current: "1.0.9"), "1.0.10")
        XCTAssertNil(AppUpdate.available(latest: "1.0.3", current: "1.0.3"))
        XCTAssertNil(AppUpdate.available(latest: "1.0.3", current: "1.0.4"))
        XCTAssertNil(AppUpdate.available(latest: "", current: "1.0.3"))
    }

    func testClosingTheBannerHidesItForADay() {
        AppUpdateChecker.hideForADay(defaults: defaults, now: now)
        let until = Date(timeIntervalSince1970: defaults.double(forKey: AppUpdate.hiddenUntilKey))
        XCTAssertTrue(AppUpdate.isHidden(until: until, now: now.addingTimeInterval(60)))
        XCTAssertFalse(AppUpdate.isHidden(until: until, now: now.addingTimeInterval(24 * 3600)))
        XCTAssertFalse(AppUpdate.isHidden(until: Date(timeIntervalSince1970: 0), now: now))
    }

    func testAClockMovedBackNeitherStopsChecksNorHidesTheBanner() {
        let earlier = now.addingTimeInterval(-7 * 24 * 3600)
        XCTAssertTrue(AppUpdate.isCheckDue(lastCheck: now, now: earlier))
        XCTAssertFalse(AppUpdate.isHidden(until: now, now: earlier))
    }
}
