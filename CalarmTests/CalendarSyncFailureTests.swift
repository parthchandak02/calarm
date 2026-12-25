import Combine
import XCTest
@testable import Calarm

/// Google and Outlook sync when things go wrong. The rule: a failed sync keeps the last
/// events it had, so a network blip or an expired token never silently cancels alarms.
/// The services run their real request and parsing code against canned responses.
@MainActor
final class CalendarSyncFailureTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))

    override func setUp() async throws {
        TestPersistence.reset()
        RoutedURLProtocol.reset()
    }

    override func tearDown() async throws {
        RoutedURLProtocol.reset()
        TestPersistence.reset()
    }

    private func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    // MARK: - Google

    private final class FakeGoogleAuth: GoogleAuthProviding {
        var isSignedIn = true
        var userEmail: String? = "me@example.com"
        var tokenError: Error?
        var isSignedInPublisher: AnyPublisher<Bool, Never> { Just(isSignedIn).eraseToAnyPublisher() }
        func configure() {}
        func restorePreviousSignIn() {}
        func signOut() { isSignedIn = false }
        func accessToken() async throws -> String {
            if let tokenError { throw tokenError }
            return "google-token"
        }
    }

    private func googleService(auth: FakeGoogleAuth? = nil) -> GoogleCalendarService {
        let preferences = GoogleCalendarPreferences()
        preferences.connectedEmail = "me@example.com"
        return GoogleCalendarService(
            authManager: auth ?? FakeGoogleAuth(),
            api: GoogleCalendarAPIClient(session: RoutedURLProtocol.session()),
            preferences: preferences,
            now: { [now] in now }
        )
    }

    private func googleEventJSON(id: String, start: Date) -> String {
        """
        {"id": "\(id)", "status": "confirmed", "summary": "\(id)",
         "start": {"dateTime": "\(iso(start))"}, "end": {"dateTime": "\(iso(start.addingTimeInterval(1800)))"}}
        """
    }

    /// A healthy Google: one calendar, the given events, a sync token.
    private func googleServer(events: [String], failEventsWith failure: Int? = nil) -> (URLRequest) throws -> RoutedURLProtocol.Response {
        { request in
            let path = request.url!.path
            if path.hasSuffix("/calendarList") {
                return .json(#"{"items": [{"id": "primary", "summary": "Me", "accessRole": "owner"}]}"#)
            }
            if path.hasSuffix("/events") {
                if let failure { return .failure(failure) }
                return .json(#"{"items": [\#(events.joined(separator: ","))], "nextSyncToken": "tok-\#(events.count)"}"#)
            }
            throw URLError(.badURL)
        }
    }

    private func cached(_ id: String, start: Date) -> GoogleCalendarFetchedEvent {
        GoogleCalendarFetchedEvent(
            googleEventID: id,
            title: id,
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            location: nil,
            calendarID: "",
            calendarTitle: "Me",
            isBusyOnly: false,
            occurrenceID: GoogleCalendarFetchedEvent.occurrenceID(googleEventID: id, startDate: start),
            isDeclined: false
        )
    }

    func testGoogleSyncReturnsFetchedEvents() async {
        RoutedURLProtocol.handler = googleServer(events: [googleEventJSON(id: "standup", start: now.addingTimeInterval(3600))])
        let service = googleService()

        let events = await service.fetchUpcomingEvents(days: 2)

        XCTAssertEqual(events.map(\.title), ["standup"])
        XCTAssertNil(service.lastSyncError)
    }

    func testGoogleNetworkFailureKeepsTheLastEvents() async {
        let service = googleService()
        let last = [cached("standup", start: now.addingTimeInterval(3600))]
        RoutedURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.occurrenceID), last.map(\.occurrenceID))
        XCTAssertNotNil(service.lastSyncError, "the failure is shown in Settings")
    }

    func testGoogleServerErrorKeepsTheLastEvents() async {
        let service = googleService()
        RoutedURLProtocol.handler = googleServer(events: [], failEventsWith: 500)
        let last = [cached("standup", start: now.addingTimeInterval(3600))]

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.title), ["standup"])
        XCTAssertNotNil(service.lastSyncError)
    }

    func testGoogleExpiredSignInKeepsTheLastEvents() async {
        let auth = FakeGoogleAuth()
        let service = googleService(auth: auth)
        RoutedURLProtocol.handler = googleServer(events: [])
        auth.tokenError = GoogleCalendarAPIError.notSignedIn
        let last = [cached("standup", start: now.addingTimeInterval(3600))]

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.title), ["standup"])
    }

    func testGoogleKeptEventsStillDropOnesThatAlreadyEnded() async {
        let service = googleService()
        RoutedURLProtocol.handler = { _ in throw URLError(.timedOut) }
        let last = [
            cached("over", start: now.addingTimeInterval(-7200)),
            cached("upcoming", start: now.addingTimeInterval(3600)),
        ]

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.title), ["upcoming"])
    }

    func testGoogleFailedSyncDoesNotSpendTheSyncToken() async {
        let preferences = GoogleCalendarPreferences()
        let service = googleService()
        RoutedURLProtocol.handler = googleServer(events: [googleEventJSON(id: "a", start: now.addingTimeInterval(3600))])
        _ = await service.fetchUpcomingEvents(days: 2)
        XCTAssertEqual(preferences.syncToken(for: "primary"), "tok-1")

        // The delta says something changed, then the window fetch fails.
        var calls = 0
        RoutedURLProtocol.handler = { request in
            calls += 1
            if request.url!.query?.contains("syncToken") == true {
                return .json(#"{"items": [{"id": "a", "status": "confirmed"}], "nextSyncToken": "tok-new"}"#)
            }
            return .failure(503)
        }
        _ = await service.fetchUpcomingEvents(days: 2, cachedEvents: [cached("a", start: now.addingTimeInterval(3600))])

        XCTAssertGreaterThan(calls, 1)
        XCTAssertEqual(preferences.syncToken(for: "primary"), "tok-1", "a token saved before the window fetch hides the change forever")
    }

    func testGoogleExpiredSyncTokenFallsBackToAFullFetch() async {
        let preferences = GoogleCalendarPreferences()
        let service = googleService()
        RoutedURLProtocol.handler = googleServer(events: [googleEventJSON(id: "a", start: now.addingTimeInterval(3600))])
        _ = await service.fetchUpcomingEvents(days: 2)

        RoutedURLProtocol.handler = { request in
            if request.url!.query?.contains("syncToken") == true { return .failure(410) }
            return try self.googleServer(events: [self.googleEventJSON(id: "moved", start: self.now.addingTimeInterval(7200))])(request)
        }
        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: [cached("a", start: now.addingTimeInterval(3600))])

        XCTAssertEqual(events.map(\.title), ["moved"])
        XCTAssertNil(preferences.syncToken(for: "primary"), "Google says: clear the token and full sync")
    }

    func testGoogleNotConnectedReturnsNothingAndSendsNothing() async {
        let auth = FakeGoogleAuth()
        auth.isSignedIn = false
        let service = googleService(auth: auth)

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: [cached("a", start: now.addingTimeInterval(3600))])

        XCTAssertTrue(events.isEmpty)
        XCTAssertTrue(RoutedURLProtocol.recordedRequests.isEmpty)
    }

    func testGoogleDisabledCalendarIsNotFetched() async {
        RoutedURLProtocol.handler = googleServer(events: [googleEventJSON(id: "a", start: now.addingTimeInterval(3600))])
        let service = googleService()
        try? await service.refreshCalendarList()
        service.setCalendarEnabled("primary", enabled: false)
        RoutedURLProtocol.reset()
        RoutedURLProtocol.handler = googleServer(events: [googleEventJSON(id: "a", start: now.addingTimeInterval(3600))])

        let events = await service.fetchUpcomingEvents(days: 2)

        XCTAssertTrue(events.isEmpty)
        XCTAssertFalse(RoutedURLProtocol.recordedRequests.contains { $0.url!.path.hasSuffix("/events") })
    }

    // MARK: - Outlook

    private final class NoSignInSheet: OutlookSignInPresenting {
        func authorize(url: URL, callbackScheme: String) async throws -> URL {
            throw OutlookCalendarAPIError.cancelled
        }
    }

    private final class MemoryTokenStore: RefreshTokenStoring {
        var values: [String: String] = [:]
        func string(forKey key: String) -> String? { values[key] }
        func setString(_ value: String?, forKey key: String) { values[key] = value }
    }

    private func outlookService(refreshResponse: RoutedURLProtocol.Response? = nil) -> (OutlookCalendarService, MemoryTokenStore) {
        let store = MemoryTokenStore()
        store.values[MicrosoftAuthManager.Key.refreshToken] = "refresh-1"
        let auth = MicrosoftAuthManager(
            presenter: NoSignInSheet(),
            session: RoutedURLProtocol.session(),
            tokenStore: store,
            now: { [now] in now },
            clientID: { "client-id" }
        )
        let preferences = OutlookCalendarPreferences()
        preferences.connectedAccount = "me@example.com"
        let service = OutlookCalendarService(
            authManager: auth,
            api: OutlookCalendarAPIClient(session: RoutedURLProtocol.session()),
            preferences: preferences,
            now: { [now] in now }
        )
        return (service, store)
    }

    private func outlookEventJSON(id: String, start: Date) -> String {
        let format = { (date: Date) in String(self.iso(date).dropLast()) } // UTC, no "Z", as Graph sends it
        return """
        {"id": "\(id)", "subject": "\(id)", "isAllDay": false, "isCancelled": false,
         "start": {"dateTime": "\(format(start))", "timeZone": "UTC"},
         "end": {"dateTime": "\(format(start.addingTimeInterval(1800)))", "timeZone": "UTC"}}
        """
    }

    private func graph(events: [String], eventsStatus: Int = 200, tokenStatus: Int = 200, tokenBody: String? = nil) -> (URLRequest) throws -> RoutedURLProtocol.Response {
        { request in
            let url = request.url!
            if url.host == "login.microsoftonline.com" {
                return .json(tokenBody ?? #"{"access_token": "graph-token", "expires_in": 3600, "refresh_token": "refresh-2"}"#, status: tokenStatus)
            }
            if url.path.hasSuffix("/calendarView") {
                guard eventsStatus == 200 else { return .failure(eventsStatus) }
                return .json(#"{"value": [\#(events.joined(separator: ","))]}"#)
            }
            if url.path.hasSuffix("/calendars") {
                return .json(#"{"value": [{"id": "cal1", "name": "Calendar", "isDefaultCalendar": true}]}"#)
            }
            throw URLError(.badURL)
        }
    }

    private func cachedOutlook(_ id: String, start: Date) -> OutlookCalendarFetchedEvent {
        OutlookCalendarFetchedEvent(
            outlookEventID: id,
            title: id,
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            location: nil,
            calendarID: "",
            calendarTitle: "Calendar",
            calendarColorHex: nil,
            occurrenceID: OutlookCalendarFetchedEvent.occurrenceID(outlookEventID: id, startDate: start),
            isDeclined: false
        )
    }

    func testOutlookSyncReturnsFetchedEvents() async {
        RoutedURLProtocol.handler = graph(events: [outlookEventJSON(id: "review", start: now.addingTimeInterval(3600))])
        let (service, _) = outlookService()

        let events = await service.fetchUpcomingEvents(days: 2)

        XCTAssertEqual(events.map(\.title), ["review"])
        XCTAssertNil(service.lastSyncError)
    }

    func testOutlookNetworkFailureKeepsTheLastEvents() async {
        let (service, _) = outlookService()
        RoutedURLProtocol.handler = { _ in throw URLError(.networkConnectionLost) }
        let last = [cachedOutlook("review", start: now.addingTimeInterval(3600))]

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.title), ["review"])
        XCTAssertNotNil(service.lastSyncError)
    }

    func testOutlookServerErrorKeepsTheLastEvents() async {
        let (service, _) = outlookService()
        RoutedURLProtocol.handler = graph(events: [], eventsStatus: 503)
        let last = [cachedOutlook("review", start: now.addingTimeInterval(3600))]

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.title), ["review"])
    }

    func testOutlookRevokedAccessTokenIsRefreshedOnceAndRetried() async {
        let (service, _) = outlookService()
        var calendarViewCalls = 0
        let healthy = graph(events: [outlookEventJSON(id: "review", start: now.addingTimeInterval(3600))])
        RoutedURLProtocol.handler = { request in
            if request.url!.path.hasSuffix("/calendarView") {
                calendarViewCalls += 1
                if calendarViewCalls == 1 { return .failure(401) }
            }
            return try healthy(request)
        }

        let events = await service.fetchUpcomingEvents(days: 2)

        XCTAssertEqual(events.map(\.title), ["review"])
        XCTAssertEqual(calendarViewCalls, 2)
        let tokenRequests = RoutedURLProtocol.recordedRequests.filter { $0.url!.host == "login.microsoftonline.com" }
        XCTAssertEqual(tokenRequests.count, 2, "one refresh for the first token, one forced after the 401")
    }

    func testOutlookDeadSignInKeepsTheLastEventsAndSignsOut() async {
        let (service, store) = outlookService()
        RoutedURLProtocol.handler = graph(events: [], tokenStatus: 400, tokenBody: #"{"error": "invalid_grant", "error_description": "expired"}"#)
        let last = [cachedOutlook("review", start: now.addingTimeInterval(3600))]

        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: last)

        XCTAssertEqual(events.map(\.title), ["review"], "the schedule keeps Outlook's last events")
        XCTAssertFalse(service.authManager.isSignedIn)
        XCTAssertTrue(service.isWanted, "the user still wants Outlook; Settings asks them to sign in again")
        XCTAssertNil(store.values[MicrosoftAuthManager.Key.refreshToken])
    }

    func testOutlookDisconnectClearsEverything() async {
        let (service, store) = outlookService()
        service.disconnect()

        XCTAssertFalse(service.isConnected)
        XCTAssertFalse(service.isWanted)
        XCTAssertNil(store.values[MicrosoftAuthManager.Key.refreshToken])
        let events = await service.fetchUpcomingEvents(days: 2, cachedEvents: [cachedOutlook("review", start: now.addingTimeInterval(3600))])
        XCTAssertTrue(events.isEmpty)
    }
}
