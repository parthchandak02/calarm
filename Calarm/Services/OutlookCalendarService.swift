//
//  OutlookCalendarService.swift
//  Calarm
//

import Combine
import Foundation

/// Outlook calendars through Microsoft Graph, shaped like `GoogleCalendarService` so
/// `ScheduleStore` treats the two direct sources alike.
///
/// Every sync is one bounded `calendarView` read per enabled calendar. Graph's delta
/// query could make the steady state cheaper, but a public Graph bug repeats delta pages
/// forever without a deltaLink, and a sync that never finishes is a missed meeting. The
/// window read is a handful of small requests and always converges.
@MainActor
final class OutlookCalendarService: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var availableCalendars: [OutlookCalendarListEntry] = []
    @Published private(set) var lastSyncError: String?

    let authManager: MicrosoftAuthManager
    private let api: OutlookCalendarAPIClient
    private let preferences: OutlookCalendarPreferences
    private let clock: () -> Date
    private var inFlightFetch: Task<[OutlookCalendarFetchedEvent], Never>?
    private var selectionGeneration = 0

    var isConnected: Bool { preferences.isConnected && authManager.isSignedIn }
    /// The user connected Outlook and has not disconnected, even if the sign-in lapsed.
    var isWanted: Bool { preferences.isConnected }
    /// Every calendar was turned off by hand, so an empty fetch is expected.
    var allCalendarsOff: Bool {
        !availableCalendars.isEmpty && !availableCalendars.contains { preferences.isCalendarEnabled($0.id) }
    }
    var connectedAccount: String? { authManager.accountName ?? preferences.connectedAccount }

    /// The app uses `init()` (in `OutlookWebSignIn.swift`); tests inject a stubbed network.
    init(
        authManager: MicrosoftAuthManager,
        api: OutlookCalendarAPIClient = OutlookCalendarAPIClient(),
        preferences: OutlookCalendarPreferences = OutlookCalendarPreferences(),
        now: @escaping () -> Date = Date.init
    ) {
        self.authManager = authManager
        self.api = api
        self.preferences = preferences
        self.clock = now
        authManager.configure()
        if authManager.isSignedIn, !preferences.isConnected {
            // A token survived a disconnect that failed half way; the preference is the
            // user's intent, so it wins.
            authManager.signOut()
        }
        authManager.setAccountName(preferences.connectedAccount)
    }

    func connect() async throws {
        let account = try await authManager.signIn()
        preferences.connectedAccount = account ?? "Outlook"
        lastSyncError = nil
        try await refreshCalendarList()
    }

    func disconnect() {
        authManager.signOut()
        preferences.disconnect()
        availableCalendars = []
        lastSyncError = nil
    }

    func clearLastSyncError() {
        lastSyncError = nil
    }

    func refreshCalendarList() async throws {
        guard authManager.isSignedIn else { throw OutlookCalendarAPIError.notSignedIn }
        isLoading = true
        defer { isLoading = false }
        let token = try await authManager.validAccessToken()
        availableCalendars = try await api.listCalendars(accessToken: token)
            .sorted { lhs, rhs in
                if (lhs.isDefaultCalendar ?? false) != (rhs.isDefaultCalendar ?? false) {
                    return lhs.isDefaultCalendar ?? false
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    func setCalendarEnabled(_ calendarID: String, enabled: Bool) {
        preferences.setCalendarEnabled(calendarID, enabled: enabled)
        selectionGeneration += 1
    }

    func setAllCalendarsEnabled(_ enabled: Bool) {
        preferences.setAllCalendarsEnabled(enabled, allCalendarIDs: availableCalendars.map(\.id))
        selectionGeneration += 1
    }

    func isCalendarEnabled(_ calendarID: String) -> Bool {
        preferences.isCalendarEnabled(calendarID)
    }

    /// Upcoming and in-progress events across enabled Outlook calendars. On failure, returns
    /// `cachedEvents`, so one bad network moment does not cancel every Outlook alarm.
    func fetchUpcomingEvents(
        days: Int,
        cachedEvents: [OutlookCalendarFetchedEvent] = []
    ) async -> [OutlookCalendarFetchedEvent] {
        guard isConnected else { return [] }
        while let inFlightFetch {
            let generation = selectionGeneration
            let result = await inFlightFetch.value
            if generation == selectionGeneration { return result }
        }
        let task = Task {
            let result = await performFetch(days: days, cachedEvents: cachedEvents)
            inFlightFetch = nil
            return result
        }
        inFlightFetch = task
        return await task.value
    }

    private func performFetch(
        days: Int,
        cachedEvents: [OutlookCalendarFetchedEvent]
    ) async -> [OutlookCalendarFetchedEvent] {
        isLoading = true
        defer { isLoading = false }
        let now = clock()
        let end = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now

        do {
            if availableCalendars.isEmpty {
                try await refreshCalendarList()
            }
            var token = try await authManager.validAccessToken()
            var merged: [String: OutlookCalendarFetchedEvent] = [:]
            for calendar in availableCalendars where preferences.isCalendarEnabled(calendar.id) {
                let events: [OutlookCalendarEvent]
                do {
                    events = try await api.listEvents(calendarID: calendar.id, accessToken: token, start: now, end: end)
                } catch OutlookCalendarAPIError.http(let status, _) where status == 401 {
                    // An access token can be revoked before its stated expiry. One forced
                    // refresh, then give up and keep the cache.
                    token = try await authManager.validAccessToken(forceRefresh: true)
                    events = try await api.listEvents(calendarID: calendar.id, accessToken: token, start: now, end: end)
                }
                for event in events {
                    guard let mapped = OutlookEventMapping.map(event, calendar: calendar) else { continue }
                    merged[mapped.occurrenceID] = mapped
                }
            }
            lastSyncError = nil
            return Self.windowed(Array(merged.values), now: now, end: end)
        } catch {
            lastSyncError = error.localizedDescription
            ActivityLog.record(.fail, "outlook \(error.localizedDescription)")
            SchedulerLog.error("outlook calendar sync failed")
            return Self.windowed(cachedEvents, now: now, end: end)
        }
    }

    private static func windowed(
        _ events: [OutlookCalendarFetchedEvent],
        now: Date,
        end: Date
    ) -> [OutlookCalendarFetchedEvent] {
        events
            .filter { GoogleSyncPolicy.isInWindow(startDate: $0.startDate, endDate: $0.endDate, now: now, horizonEnd: end) }
            .sorted { $0.startDate < $1.startDate }
    }
}
