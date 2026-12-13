//
//  OutlookCalendarModels.swift
//  Calarm
//

import Foundation

// Every type here is `nonisolated` for the same reason as GoogleCalendarModels.swift: the
// target defaults to MainActor isolation, and a MainActor `Decodable` conformance cannot be
// used to decode a response off the main thread.

nonisolated struct OutlookCalendarListResponse: Decodable {
    let value: [OutlookCalendarListEntry]?
    let nextLink: String?

    enum CodingKeys: String, CodingKey {
        case value
        case nextLink = "@odata.nextLink"
    }
}

nonisolated struct OutlookCalendarListEntry: Decodable, Identifiable, Equatable {
    let id: String
    let name: String?
    let isDefaultCalendar: Bool?
    let canViewPrivateItems: Bool?
    let hexColor: String?

    var title: String {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Calendar" : trimmed
    }

    /// Graph's own color, `#RRGGBB`, or empty when the user never picked one.
    var colorHex: String? {
        guard let hexColor, hexColor.count == 7, hexColor.hasPrefix("#") else { return nil }
        return hexColor.uppercased()
    }
}

nonisolated struct OutlookEventsResponse: Decodable {
    let value: [OutlookCalendarEvent]?
    let nextLink: String?

    enum CodingKeys: String, CodingKey {
        case value
        case nextLink = "@odata.nextLink"
    }
}

nonisolated struct OutlookCalendarEvent: Decodable {
    let id: String?
    let subject: String?
    let isAllDay: Bool?
    let isCancelled: Bool?
    /// `free`, `tentative`, `busy`, `oof`, `workingElsewhere` or `unknown`.
    let showAs: String?
    let sensitivity: String?
    let start: OutlookDateTimeTimeZone?
    let end: OutlookDateTimeTimeZone?
    let location: OutlookLocation?
    let responseStatus: OutlookResponseStatus?
    let isOrganizer: Bool?
    let attendees: [OutlookAttendee]?
    /// `singleInstance`, `occurrence`, `exception` or `seriesMaster`.
    let type: String?
    /// The series an `occurrence` or `exception` belongs to.
    let seriesMasterId: String?

    /// For smart arming.
    var meetingFacts: MeetingFacts {
        MeetingFacts(
            attendeeCount: attendees?.count,
            isOrganizer: isOrganizer,
            response: Self.responseText(responseStatus?.response),
            isRecurring: type.map { $0 == "occurrence" || $0 == "exception" },
            showsAsFree: showAs.map { $0 == "free" }
        )
    }

    static func responseText(_ response: String?) -> String? {
        switch response {
        case "accepted": "accepted"
        case "tentativelyAccepted": "maybe"
        case "notResponded": "not answered"
        default: nil
        }
    }

    /// Graph reports the signed-in user's own RSVP directly, unlike Google's attendee list.
    var isDeclinedBySelf: Bool {
        isOrganizer != true && responseStatus?.response == "declined"
    }
}

nonisolated struct OutlookDateTimeTimeZone: Decodable {
    let dateTime: String?
    let timeZone: String?
}

nonisolated struct OutlookLocation: Decodable {
    let displayName: String?
}

/// Only counted, so no field is decoded.
nonisolated struct OutlookAttendee: Decodable {}

nonisolated struct OutlookResponseStatus: Decodable {
    let response: String?
}

nonisolated struct OutlookCalendarFetchedEvent: Equatable, Sendable {
    let outlookEventID: String
    let title: String
    let startDate: Date
    let endDate: Date
    let location: String?
    let calendarID: String
    let calendarTitle: String
    let calendarColorHex: String?
    let occurrenceID: String
    var isDeclined: Bool = false
    var facts = MeetingFacts()
    var seriesID: String? = nil

    static func occurrenceID(outlookEventID: String, startDate: Date) -> String {
        EventOccurrenceID(eventIdentifier: "outlook.\(outlookEventID)", startDate: startDate).rawValue
    }
}

/// Pure translation from Graph's event shape to CALarm's, kept out of the service so every
/// rule that can hide an event is unit testable.
nonisolated enum OutlookEventMapping {
    /// Graph returns `dateTime` without an offset, as `2026-12-06T15:30:00.0000000`, in the
    /// zone named by `timeZone`. Requests ask for UTC through `Prefer: outlook.timezone`, so
    /// that is the expected case, but a named IANA zone is honoured if one comes back.
    static func parseDate(_ value: OutlookDateTimeTimeZone?) -> Date? {
        guard let raw = value?.dateTime, !raw.isEmpty else { return nil }
        let zoneName = value?.timeZone ?? "UTC"
        let zone = TimeZone(identifier: zoneName) ?? TimeZone(identifier: "UTC")!

        var trimmed = raw
        if let dot = trimmed.firstIndex(of: ".") {
            trimmed = String(trimmed[..<dot])
        }
        if trimmed.hasSuffix("Z") {
            trimmed.removeLast()
        }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: trimmed)
    }

    /// Only cancelled and all-day events are dropped, the same as the Google path.
    ///
    /// `showAs` is deliberately not a filter. Outlook has no equivalent of Google's
    /// `focusTime` type, and a meeting marked free or out-of-office is still a meeting the
    /// user may need to make: a missed meeting is this app's worst outcome.
    static func map(
        _ event: OutlookCalendarEvent,
        calendar: OutlookCalendarListEntry
    ) -> OutlookCalendarFetchedEvent? {
        guard event.isCancelled != true else { return nil }
        guard event.isAllDay != true else { return nil }
        guard let eventID = event.id, !eventID.isEmpty else { return nil }
        guard let start = parseDate(event.start), let end = parseDate(event.end) else { return nil }

        let trimmed = event.subject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title: String
        if trimmed.isEmpty {
            title = event.sensitivity == "private" ? "Busy" : "Untitled"
        } else {
            title = trimmed
        }
        let location = event.location?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)

        return OutlookCalendarFetchedEvent(
            outlookEventID: eventID,
            title: title,
            startDate: start,
            endDate: end,
            location: (location?.isEmpty ?? true) ? nil : location,
            calendarID: calendar.id,
            calendarTitle: calendar.title,
            calendarColorHex: calendar.colorHex,
            occurrenceID: OutlookCalendarFetchedEvent.occurrenceID(outlookEventID: eventID, startDate: start),
            isDeclined: event.isDeclinedBySelf,
            facts: event.meetingFacts,
            seriesID: SeriesArming.outlookSeriesID(seriesMasterID: event.seriesMasterId)
        )
    }
}

enum OutlookCalendarAPIError: LocalizedError, Equatable {
    case notConfigured
    case notSignedIn
    case cancelled
    case invalidResponse
    case authFailed(String)
    case http(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "Outlook is not configured in this build."
        case .notSignedIn:
            "Sign in to Outlook first."
        case .cancelled:
            "Outlook sign-in was cancelled."
        case .invalidResponse:
            "Unexpected response from Outlook."
        case .authFailed(let reason):
            "Outlook sign-in failed: \(reason)"
        case .http(let status, _):
            Self.userFacingMessage(forHTTPStatus: status)
        }
    }

    nonisolated static func userFacingMessage(forHTTPStatus status: Int) -> String {
        switch status {
        case 401:
            "Your Outlook sign-in expired. Sign in again."
        case 403:
            "Outlook calendar access was denied. Your organization may need to approve CALarm."
        case 404:
            "Outlook calendar could not be found."
        case 408, 504:
            "Outlook took too long to respond. Try again."
        case 429:
            "Too many requests to Outlook. Try again later."
        case 500 ... 599:
            "Outlook is temporarily unavailable. Try again later."
        default:
            "Could not reach Outlook. Try again."
        }
    }
}
