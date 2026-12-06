//
//  OutlookCalendarTests.swift
//  CalarmTests
//

import XCTest
@testable import Calarm

final class OutlookEventMappingTests: XCTestCase {
    private let calendar = OutlookCalendarListEntry(
        id: "AAMkAD/abc+def==",
        name: "Calendar",
        isDefaultCalendar: true,
        canViewPrivateItems: true,
        hexColor: "#40a2e0"
    )

    private func decode(_ json: String) throws -> OutlookCalendarEvent {
        try JSONDecoder().decode(OutlookCalendarEvent.self, from: Data(json.utf8))
    }

    private func utc(_ string: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)!
    }

    func testMapsATimedMeeting() throws {
        let event = try decode("""
        {
          "id": "evt1",
          "subject": "  Design review ",
          "isAllDay": false,
          "isCancelled": false,
          "showAs": "busy",
          "start": {"dateTime": "2026-12-07T17:30:00.0000000", "timeZone": "UTC"},
          "end": {"dateTime": "2026-12-07T18:00:00.0000000", "timeZone": "UTC"},
          "location": {"displayName": "Room 4"},
          "responseStatus": {"response": "accepted"},
          "isOrganizer": false
        }
        """)
        let mapped = try XCTUnwrap(OutlookEventMapping.map(event, calendar: calendar))
        XCTAssertEqual(mapped.title, "Design review")
        XCTAssertEqual(mapped.startDate, utc("2026-12-07T17:30:00Z"))
        XCTAssertEqual(mapped.endDate, utc("2026-12-07T18:00:00Z"))
        XCTAssertEqual(mapped.location, "Room 4")
        XCTAssertEqual(mapped.calendarTitle, "Calendar")
        XCTAssertEqual(mapped.calendarColorHex, "#40A2E0")
        XCTAssertFalse(mapped.isDeclined)
        XCTAssertTrue(mapped.occurrenceID.hasPrefix("outlook.evt1_"), mapped.occurrenceID)
    }

    func testOccurrenceIDDiffersPerOccurrence() {
        let a = OutlookCalendarFetchedEvent.occurrenceID(outlookEventID: "x", startDate: utc("2026-12-07T17:30:00Z"))
        let b = OutlookCalendarFetchedEvent.occurrenceID(outlookEventID: "x", startDate: utc("2026-12-08T17:30:00Z"))
        XCTAssertNotEqual(a, b)
    }

    func testDropsCancelledAndAllDay() throws {
        let cancelled = try decode("""
        {"id": "c", "subject": "Gone", "isCancelled": true,
         "start": {"dateTime": "2026-12-07T17:30:00", "timeZone": "UTC"},
         "end": {"dateTime": "2026-12-07T18:00:00", "timeZone": "UTC"}}
        """)
        let allDay = try decode("""
        {"id": "a", "subject": "Holiday", "isAllDay": true,
         "start": {"dateTime": "2026-12-07T00:00:00", "timeZone": "UTC"},
         "end": {"dateTime": "2026-12-08T00:00:00", "timeZone": "UTC"}}
        """)
        XCTAssertNil(OutlookEventMapping.map(cancelled, calendar: calendar))
        XCTAssertNil(OutlookEventMapping.map(allDay, calendar: calendar))
    }

    /// Fail open: free, out-of-office and tentative meetings still ring.
    func testKeepsEveryShowAsValue() throws {
        for showAs in ["free", "tentative", "oof", "workingElsewhere", "unknown", "somethingNew"] {
            let event = try decode("""
            {"id": "s", "subject": "Thing", "showAs": "\(showAs)",
             "start": {"dateTime": "2026-12-07T17:30:00", "timeZone": "UTC"},
             "end": {"dateTime": "2026-12-07T18:00:00", "timeZone": "UTC"}}
            """)
            XCTAssertNotNil(OutlookEventMapping.map(event, calendar: calendar), showAs)
        }
    }

    func testDeclinedBySelf() throws {
        let declined = try decode("""
        {"id": "d", "subject": "Skip", "responseStatus": {"response": "declined"}, "isOrganizer": false,
         "start": {"dateTime": "2026-12-07T17:30:00", "timeZone": "UTC"},
         "end": {"dateTime": "2026-12-07T18:00:00", "timeZone": "UTC"}}
        """)
        XCTAssertEqual(OutlookEventMapping.map(declined, calendar: calendar)?.isDeclined, true)
    }

    func testOrganizerIsNeverDeclined() throws {
        let organized = try decode("""
        {"id": "o", "subject": "Mine", "responseStatus": {"response": "declined"}, "isOrganizer": true,
         "start": {"dateTime": "2026-12-07T17:30:00", "timeZone": "UTC"},
         "end": {"dateTime": "2026-12-07T18:00:00", "timeZone": "UTC"}}
        """)
        XCTAssertEqual(OutlookEventMapping.map(organized, calendar: calendar)?.isDeclined, false)
    }

    func testEmptySubjectTitles() throws {
        let untitled = try decode("""
        {"id": "u", "subject": " ",
         "start": {"dateTime": "2026-12-07T17:30:00", "timeZone": "UTC"},
         "end": {"dateTime": "2026-12-07T18:00:00", "timeZone": "UTC"}}
        """)
        let privateEvent = try decode("""
        {"id": "p", "sensitivity": "private",
         "start": {"dateTime": "2026-12-07T17:30:00", "timeZone": "UTC"},
         "end": {"dateTime": "2026-12-07T18:00:00", "timeZone": "UTC"}}
        """)
        XCTAssertEqual(OutlookEventMapping.map(untitled, calendar: calendar)?.title, "Untitled")
        XCTAssertEqual(OutlookEventMapping.map(privateEvent, calendar: calendar)?.title, "Busy")
    }

    func testParsesANamedTimeZone() {
        let date = OutlookEventMapping.parseDate(
            OutlookDateTimeTimeZone(dateTime: "2026-12-07T09:30:00.0000000", timeZone: "America/Los_Angeles")
        )
        XCTAssertEqual(date, utc("2026-12-07T17:30:00Z"))
    }

    func testRejectsMissingOrGarbageDates() {
        XCTAssertNil(OutlookEventMapping.parseDate(nil))
        XCTAssertNil(OutlookEventMapping.parseDate(OutlookDateTimeTimeZone(dateTime: "tomorrow", timeZone: "UTC")))
    }

    func testCalendarColorIgnoresUnsetValue() {
        let unset = OutlookCalendarListEntry(id: "1", name: " ", isDefaultCalendar: nil, canViewPrivateItems: nil, hexColor: "")
        XCTAssertNil(unset.colorHex)
        XCTAssertEqual(unset.title, "Calendar")
    }
}

final class MicrosoftOAuthConfigTests: XCTestCase {
    /// Expected value from `printf %s <verifier> | openssl dgst -sha256 -binary | base64`,
    /// made URL-safe and unpadded, as RFC 7636 S256 requires.
    func testCodeChallengeMatchesOpenSSL() {
        XCTAssertEqual(
            MicrosoftOAuthConfig.codeChallenge(for: "dBjftJeZ4CVP-mJ0dhzjHBgJKWbzSRw7xmQnKhqIB1Y"),
            "uVhZ7vvYf8_XoiTJyigNpvyHQgIKr9Y1EPf0qfKvF0Q"
        )
    }

    func testCodeVerifierIsURLSafeAndLongEnough() {
        let verifier = MicrosoftOAuthConfig.makeCodeVerifier()
        XCTAssertGreaterThanOrEqual(verifier.count, 43)
        XCTAssertNil(verifier.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=")))
        XCTAssertNotEqual(verifier, MicrosoftOAuthConfig.makeCodeVerifier())
    }

    func testClientIDMustBeAGUID() {
        XCTAssertNil(MicrosoftOAuthConfig.clientID(from: nil))
        XCTAssertNil(MicrosoftOAuthConfig.clientID(from: ""))
        XCTAssertNil(MicrosoftOAuthConfig.clientID(from: "$(MICROSOFT_CLIENT_ID)"))
        XCTAssertEqual(
            MicrosoftOAuthConfig.clientID(from: " 11111111-2222-3333-4444-555555555555 "),
            "11111111-2222-3333-4444-555555555555"
        )
    }

    func testAuthorizeURLCarriesPKCEAndScopes() throws {
        let url = try XCTUnwrap(MicrosoftOAuthConfig.authorizeURL(clientID: "cid", codeChallenge: "chal", state: "st"))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        XCTAssertEqual(url.host, "login.microsoftonline.com")
        XCTAssertTrue(url.path.hasPrefix("/common/"))
        XCTAssertEqual(value("code_challenge_method"), "S256")
        XCTAssertEqual(value("code_challenge"), "chal")
        XCTAssertEqual(value("redirect_uri"), "msauth.com.calarmapp.calarm://auth")
        XCTAssertTrue(value("scope")?.contains("offline_access") ?? false)
        XCTAssertTrue(value("scope")?.contains("Calendars.Read") ?? false)
        XCTAssertFalse(value("scope")?.contains("ReadWrite") ?? true, "read-only scope only")
    }

    func testAuthorizationCodeFromCallback() throws {
        let ok = URL(string: "msauth.com.calarmapp.calarm://auth?code=abc&state=s1")!
        XCTAssertEqual(try MicrosoftOAuthConfig.authorizationCode(from: ok, expectedState: "s1"), "abc")

        XCTAssertThrowsError(try MicrosoftOAuthConfig.authorizationCode(from: ok, expectedState: "other"))

        let denied = URL(string: "msauth.com.calarmapp.calarm://auth?error=access_denied&state=s1")!
        XCTAssertThrowsError(try MicrosoftOAuthConfig.authorizationCode(from: denied, expectedState: "s1")) { error in
            XCTAssertEqual(error as? OutlookCalendarAPIError, .cancelled)
        }
    }

    func testAccountNameFromIDToken() {
        func jwt(_ claims: String) -> String {
            let payload = MicrosoftOAuthConfig.base64URL(Data(claims.utf8))
            return "eyJhbGciOiJub25lIn0.\(payload).sig"
        }
        XCTAssertEqual(MicrosoftOAuthConfig.accountName(fromIDToken: jwt(#"{"preferred_username":"me@outlook.com"}"#)), "me@outlook.com")
        XCTAssertEqual(MicrosoftOAuthConfig.accountName(fromIDToken: jwt(#"{"email":"a@b.c","preferred_username":"x"}"#)), "a@b.c")
        XCTAssertNil(MicrosoftOAuthConfig.accountName(fromIDToken: "not-a-jwt"))
        XCTAssertNil(MicrosoftOAuthConfig.accountName(fromIDToken: nil))
    }

    func testTokenErrorThatEndsTheSession() throws {
        let dead = try JSONDecoder().decode(MicrosoftTokenErrorResponse.self, from: Data(#"{"error":"invalid_grant"}"#.utf8))
        let transient = try JSONDecoder().decode(MicrosoftTokenErrorResponse.self, from: Data(#"{"error":"temporarily_unavailable"}"#.utf8))
        XCTAssertTrue(dead.requiresSignIn)
        XCTAssertFalse(transient.requiresSignIn)
    }

    func testFormEncodingEscapesReservedCharacters() {
        XCTAssertEqual(
            MicrosoftAuthManager.formEncoded(["scope": "a b/c", "code": "x+y="]),
            "code=x%2By%3D&scope=a%20b%2Fc"
        )
    }
}

final class OutlookCalendarAPIClientTests: XCTestCase {
    func testCalendarViewURLEncodesTheCalendarID() throws {
        let start = Date(timeIntervalSince1970: 1_796_000_000)
        let url = try XCTUnwrap(OutlookCalendarAPIClient.calendarViewURL(
            calendarID: "AAMkAD/abc+def==",
            start: start,
            end: start.addingTimeInterval(86400)
        ))
        XCTAssertTrue(url.absoluteString.contains("/v1.0/me/calendars/AAMkAD%2Fabc%2Bdef%3D%3D/calendarView"), url.absoluteString)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(items.first { $0.name == "startDateTime" }?.value?.hasSuffix("Z") ?? false)
        XCTAssertTrue(items.first { $0.name == "$select" }?.value?.contains("responseStatus") ?? false)
    }

    func testNextLinkIsFollowedOnlyOnGraph() {
        XCTAssertNotNil(OutlookCalendarAPIClient.followableURL("https://graph.microsoft.com/v1.0/me/calendars?$skip=10"))
        XCTAssertNil(OutlookCalendarAPIClient.followableURL("https://evil.example.com/v1.0/me"))
        XCTAssertNil(OutlookCalendarAPIClient.followableURL("http://graph.microsoft.com/v1.0/me"))
    }

    func testHTTPErrorsReadForAPerson() {
        XCTAssertTrue(OutlookCalendarAPIError.http(status: 401, message: "").errorDescription?.contains("Sign in again") ?? false)
        XCTAssertTrue(OutlookCalendarAPIError.http(status: 403, message: "").errorDescription?.contains("organization") ?? false)
    }
}

final class OutlookSourcePolicyTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_796_000_000)

    private func event(_ id: String, _ title: String, source: CalendarSource, offset: TimeInterval = 0) -> ScheduleEvent {
        ScheduleEvent(
            id: id,
            title: title,
            startDate: start.addingTimeInterval(offset),
            endDate: start.addingTimeInterval(offset + 1800),
            location: nil,
            calendarTitle: "Cal",
            source: source,
            calendarColorHex: nil,
            alarmOffsets: [.tenMinutes]
        )
    }

    func testOutlookAloneIsAnEventSource() {
        XCTAssertTrue(ScheduleEventSourcePolicy.hasEventSource(eventKitFullAccess: false, googleConnected: false, outlookConnected: true))
    }

    /// The same Exchange meeting through the iOS account and through Graph rings once.
    func testOutlookBeatsItsEventKitMirror() {
        let merged = ScheduleEventSourcePolicy.merge(
            eventKit: [event("ek_1", "Standup", source: .eventKit)],
            google: [],
            outlook: [event("outlook.a_1", "standup", source: .outlook)]
        )
        XCTAssertEqual(merged.map(\.source), [.outlook])
    }

    func testGoogleBeatsOutlookForTheSameMeeting() {
        let merged = ScheduleEventSourcePolicy.merge(
            eventKit: [],
            google: [event("google.a_1", "Standup", source: .google)],
            outlook: [event("outlook.a_1", "Standup", source: .outlook)]
        )
        XCTAssertEqual(merged.map(\.source), [.google])
    }

    func testDistinctOutlookEventsAllSurvive() {
        let merged = ScheduleEventSourcePolicy.merge(
            eventKit: [event("ek_1", "Dentist", source: .eventKit)],
            google: [event("google.a_1", "Standup", source: .google)],
            outlook: [event("outlook.b_1", "1:1", source: .outlook, offset: 3600)]
        )
        XCTAssertEqual(merged.count, 3)
        XCTAssertEqual(merged.last?.source, .outlook)
    }

    func testLapsedOutlookKeepsItsEvents() {
        let current = [event("outlook.a_1", "A", source: .outlook), event("ek_1", "B", source: .eventKit)]
        XCTAssertEqual(
            ScheduleEventSourcePolicy.retainedEvents(current: current, source: .outlook, wanted: true, fetched: false).map(\.id),
            ["outlook.a_1"]
        )
        XCTAssertTrue(ScheduleEventSourcePolicy.retainedEvents(current: current, source: .outlook, wanted: false, fetched: false).isEmpty)
        XCTAssertTrue(ScheduleEventSourcePolicy.retainedEvents(current: current, source: .outlook, wanted: true, fetched: true).isEmpty)
    }

    func testSettingsLineNamesBothServices() {
        XCTAssertEqual(SettingsSummary.calendarsLine(enabled: 3, total: 5, googleConnected: true, outlookConnected: true), "3 of 5 · Google · Outlook")
        XCTAssertEqual(SettingsSummary.calendarsLine(enabled: 1, total: 1, googleConnected: false, outlookConnected: true), "1 of 1 · Outlook")
    }

    func testOutlookSyncErrorIsAStatusProblem() {
        let problems = StatusVerdict.problems(for: StatusVerdict.Input(
            alarmsDenied: false,
            hasEventSource: true,
            googleSyncError: nil,
            outlookSyncError: "boom",
            scheduleFailureCount: 0,
            firstScheduleFailure: nil,
            timingLateSeconds: nil
        ))
        XCTAssertEqual(problems.map(\.title), ["Outlook sync failed"])
    }
}
