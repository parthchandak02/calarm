//
//  OutlookCalendarAPIClient.swift
//  Calarm
//

import Foundation

/// Microsoft Graph calendar reads. Only `GET`, only `Calendars.Read`.
nonisolated struct OutlookCalendarAPIClient: Sendable {
    static let host = "graph.microsoft.com"

    /// Graph caps a calendarView page at 1000; following `@odata.nextLink` past this many
    /// pages means something is wrong (a known Graph bug repeats pages forever).
    static let maxPages = 20

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func listCalendars(accessToken: String) async throws -> [OutlookCalendarListEntry] {
        var calendars: [OutlookCalendarListEntry] = []
        var next: URL? = Self.calendarsURL()
        var pages = 0
        while let url = next, pages < Self.maxPages {
            let response: OutlookCalendarListResponse = try await get(url, accessToken: accessToken)
            calendars.append(contentsOf: response.value ?? [])
            next = response.nextLink.flatMap(Self.followableURL)
            pages += 1
        }
        return calendars
    }

    /// `calendarView` expands recurrences inside the window and includes events already in
    /// progress (it matches on overlap, like EventKit), so no separate expansion step is
    /// needed as on the Google path.
    func listEvents(
        calendarID: String,
        accessToken: String,
        start: Date,
        end: Date
    ) async throws -> [OutlookCalendarEvent] {
        var events: [OutlookCalendarEvent] = []
        var next: URL? = Self.calendarViewURL(calendarID: calendarID, start: start, end: end)
        var pages = 0
        while let url = next, pages < Self.maxPages {
            let response: OutlookEventsResponse = try await get(url, accessToken: accessToken)
            events.append(contentsOf: response.value ?? [])
            next = response.nextLink.flatMap(Self.followableURL)
            pages += 1
        }
        return events
    }

    // MARK: - URLs (internal for tests)

    static func calendarsURL() -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.percentEncodedPath = "/v1.0/me/calendars"
        components.queryItems = [
            URLQueryItem(name: "$select", value: "id,name,isDefaultCalendar,canViewPrivateItems,hexColor"),
            URLQueryItem(name: "$top", value: "100"),
        ]
        return components.url
    }

    static let eventFields = [
        "id", "subject", "isAllDay", "isCancelled", "showAs", "sensitivity",
        "start", "end", "location", "responseStatus", "isOrganizer", "attendees", "type",
        "seriesMasterId",
    ]

    static func calendarViewURL(calendarID: String, start: Date, end: Date) -> URL? {
        // Graph calendar IDs are base64 and carry `/`, `+` and `=`. Encode everything but
        // the unreserved set, or `/` splits the path and Graph answers 400.
        var unreserved = CharacterSet.alphanumerics
        unreserved.insert(charactersIn: "-._~")
        let encodedID = calendarID.addingPercentEncoding(withAllowedCharacters: unreserved) ?? calendarID

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(identifier: "UTC")

        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.percentEncodedPath = "/v1.0/me/calendars/\(encodedID)/calendarView"
        components.queryItems = [
            URLQueryItem(name: "startDateTime", value: formatter.string(from: start)),
            URLQueryItem(name: "endDateTime", value: formatter.string(from: end)),
            URLQueryItem(name: "$select", value: eventFields.joined(separator: ",")),
            URLQueryItem(name: "$top", value: "250"),
        ]
        // `+` is legal in a query but Graph reads it as a space, which would corrupt an
        // offset; UTC dates carry `Z`, but encode defensively anyway.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }

    /// Only a Graph URL is followed. The token goes wherever `nextLink` points, so a
    /// response must not be able to send it to another host.
    static func followableURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw), url.scheme == "https", url.host == host else { return nil }
        return url
    }

    // MARK: - Private

    private func get<T: Decodable>(_ url: URL, accessToken: String) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        // Times come back in UTC with no offset in the string; the mapping assumes that.
        request.setValue("outlook.timezone=\"UTC\"", forHTTPHeaderField: "Prefer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OutlookCalendarAPIError.invalidResponse }
        guard (200 ... 299).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw OutlookCalendarAPIError.http(status: http.statusCode, message: message)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
