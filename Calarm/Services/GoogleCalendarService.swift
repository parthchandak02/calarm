//
//  GoogleCalendarService.swift
//  Calarm
//

import Combine
import Foundation

/// The Google sign-in `GoogleCalendarService` needs. `GoogleAuthManager` (GoogleSignIn) is
/// the real one; tests pass a fake that hands out a token or throws.
@MainActor
protocol GoogleAuthProviding: AnyObject {
    var isSignedIn: Bool { get }
    var userEmail: String? { get }
    var isSignedInPublisher: AnyPublisher<Bool, Never> { get }
    func configure()
    /// Tries the saved sign-in again; launching offline leaves it unrestored.
    func restorePreviousSignIn()
    func signOut()
    func accessToken() async throws -> String
}

@MainActor
final class GoogleCalendarService: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var availableCalendars: [GoogleCalendarListEntry] = []
    @Published private(set) var lastSyncError: String?

    let authManager: GoogleAuthProviding
    private let api: GoogleCalendarAPIClient
    private var preferences: GoogleCalendarPreferences
    private let clock: () -> Date
    /// Cached events carry no calendar ID and a newly enabled calendar may hold a sync token
    /// with no pending delta, so the cheap path would keep a disabled calendar's events and
    /// never fetch an enabled one's. Any selection change forces the window fetch.
    private var selectionChangedSinceWindowFetch = false
    private var selectionGeneration = 0
    private var lastWindowFetch: Date?
    private var inFlightFetch: Task<[GoogleCalendarFetchedEvent], Never>?

    var isConnected: Bool { preferences.isConnected && authManager.isSignedIn }
    var isWanted: Bool { preferences.isConnected }
    /// Every calendar was turned off by hand, so an empty fetch is expected.
    var allCalendarsOff: Bool { !availableCalendars.isEmpty && enabledCalendars.isEmpty }
    var connectedEmail: String? { preferences.connectedEmail ?? authManager.userEmail }

    /// The app uses `init()` (in `GoogleAuthManager.swift`); tests inject a stubbed network.
    init(
        authManager: GoogleAuthProviding,
        api: GoogleCalendarAPIClient = GoogleCalendarAPIClient(),
        preferences: GoogleCalendarPreferences = GoogleCalendarPreferences(),
        now: @escaping () -> Date = Date.init
    ) {
        self.authManager = authManager
        self.api = api
        self.preferences = preferences
        self.clock = now
        authManager.configure()
        if authManager.isSignedIn, preferences.connectedEmail == nil {
            preferences.connectedEmail = authManager.userEmail
        }
    }

    /// The second half of connecting, after the Google sign-in sheet succeeded. The first
    /// half is `connect(presenting:)`, next to the UIKit sheet in `GoogleAuthManager.swift`.
    func completeConnect() async throws {
        preferences.connectedEmail = authManager.userEmail
        preferences.clearSyncTokens()
        try await refreshCalendarList()
    }

    func disconnect() {
        authManager.signOut()
        preferences.disconnect()
        availableCalendars = []
        lastSyncError = nil
    }

    /// Signed-in publishes on success, and the store reloads then.
    func retrySignInIfNeeded() {
        if isWanted, !authManager.isSignedIn { authManager.restorePreviousSignIn() }
    }

    func clearLastSyncError() {
        lastSyncError = nil
    }

    func refreshCalendarList() async throws {
        guard authManager.isSignedIn else { throw GoogleCalendarAPIError.notSignedIn }
        isLoading = true
        defer { isLoading = false }

        let token = try await authManager.accessToken()
        availableCalendars = try await api.listCalendars(accessToken: token)
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        preferences.migrateAllowListIfNeeded(allCalendarIDs: availableCalendars.map(\.id))
    }

    func setCalendarEnabled(_ calendarID: String, enabled: Bool) {
        preferences.setCalendarEnabled(calendarID, enabled: enabled)
        selectionChangedSinceWindowFetch = true
        selectionGeneration += 1
    }

    func setAllCalendarsEnabled(_ enabled: Bool) {
        preferences.setAllCalendarsEnabled(enabled, allCalendarIDs: availableCalendars.map(\.id))
        selectionChangedSinceWindowFetch = true
        selectionGeneration += 1
    }

    func isCalendarEnabled(_ calendarID: String) -> Bool {
        preferences.isCalendarEnabled(calendarID)
    }

    /// Fetch upcoming and in-progress events across enabled Google calendars for the alarm
    /// horizon. On failure, returns `cachedEvents` so callers can keep last-known-good data.
    /// Single-flight: a caller arriving mid-fetch shares it, since two passes spending the
    /// same sync tokens could each see only half the delta.
    func fetchUpcomingEvents(
        days: Int,
        cachedEvents: [GoogleCalendarFetchedEvent] = []
    ) async -> [GoogleCalendarFetchedEvent] {
        guard isConnected else { return [] }
        // A calendar toggled mid-fetch is not in the fetch already running; wait it out,
        // then fetch again.
        while let inFlightFetch {
            let result = await inFlightFetch.value
            if !selectionChangedSinceWindowFetch { return result }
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
        cachedEvents: [GoogleCalendarFetchedEvent]
    ) async -> [GoogleCalendarFetchedEvent] {
        isLoading = true
        defer { isLoading = false }
        let selectionAtStart = selectionGeneration

        do {
            if availableCalendars.isEmpty {
                try await refreshCalendarList()
            }
            let token = try await authManager.accessToken()
            let now = clock()
            let end = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now

            // Step 1: ask each calendar whether anything changed, as cheaply as possible.
            //
            // This used to do a full window fetch AND an incremental fetch on every
            // sync, which is strictly more work than either alone: the incremental
            // could only ever return what the full fetch had already returned. Now the
            // incremental is what it should be, a change detector, and the expensive
            // expanded fetch in step 2 runs only when it reports something.
            var needsWindowFetch = cachedEvents.isEmpty
                || selectionChangedSinceWindowFetch
                || GoogleSyncPolicy.isWindowStale(lastWindowFetch: lastWindowFetch, now: now)
            // New tokens are committed only once the window fetch they stand for has
            // succeeded. Saved first, a failed fetch spent the delta and the next pass
            // read "nothing changed" over stale data.
            var pendingTokens: [String: String] = [:]

            for calendar in enabledCalendars {
                guard let syncToken = preferences.syncToken(for: calendar.id) else {
                    // No token yet. Mint one from an unbounded, unordered request, which
                    // is the only shape whose parameters an incremental call can match.
                    let full = try await api.listFullSyncEvents(
                        calendarID: calendar.id,
                        accessToken: token,
                        timeMin: Self.syncFloor(from: now)
                    )
                    if let next = full.nextSyncToken {
                        pendingTokens[calendar.id] = next
                    }
                    needsWindowFetch = true
                    continue
                }

                do {
                    let delta = try await api.listIncrementalEvents(
                        calendarID: calendar.id,
                        accessToken: token,
                        syncToken: syncToken
                    )
                    if let next = delta.nextSyncToken {
                        pendingTokens[calendar.id] = next
                    }
                    if !delta.events.isEmpty {
                        needsWindowFetch = true
                    }
                } catch GoogleCalendarAPIError.syncTokenExpired {
                    // 410. Google's instruction is to clear and full sync; dropping the
                    // token makes the next pass take the branch above.
                    preferences.setSyncToken(nil, for: calendar.id)
                    needsWindowFetch = true
                } catch {
                    // Fail open. An unknown delta state must not be read as "nothing
                    // changed", because the cost of that is an alarm for a meeting that
                    // moved.
                    SchedulerLog.warning("google incremental sync failed for \(calendar.id)")
                    needsWindowFetch = true
                }
            }

            guard needsWindowFetch else {
                // Steady state: one cheap request per calendar and no expansion work.
                commit(pendingTokens)
                lastSyncError = nil
                return Self.windowed(cachedEvents, now: now, end: end)
            }

            // Step 2: the expanded, bounded query that actually feeds the UI and the
            // alarms. `singleEvents=true` and `orderBy=startTime` live here, where the
            // window is bounded and no sync token is involved.
            var merged: [String: GoogleCalendarFetchedEvent] = [:]
            for calendar in enabledCalendars {
                let page = try await api.listEvents(
                    calendarID: calendar.id,
                    accessToken: token,
                    timeMin: now,
                    timeMax: end
                )
                for event in page.events {
                    guard let mapped = mapEvent(event, calendar: calendar) else { continue }
                    merged[mapped.occurrenceID] = mapped
                }
            }

            commit(pendingTokens)
            if selectionGeneration == selectionAtStart {
                selectionChangedSinceWindowFetch = false
            }
            lastWindowFetch = now
            lastSyncError = nil
            return Self.windowed(Array(merged.values), now: now, end: end)
        } catch {
            lastSyncError = error.localizedDescription
            ActivityLog.record(.fail, "google \(error.localizedDescription)")
            SchedulerLog.error("google calendar sync failed")
            let now = clock()
            let end = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
            return Self.windowed(cachedEvents, now: now, end: end)
        }
    }

    private func commit(_ tokens: [String: String]) {
        for (calendarID, token) in tokens {
            preferences.setSyncToken(token, for: calendarID)
        }
    }

    private static func windowed(
        _ events: [GoogleCalendarFetchedEvent],
        now: Date,
        end: Date
    ) -> [GoogleCalendarFetchedEvent] {
        events
            .filter { GoogleSyncPolicy.isInWindow(startDate: $0.startDate, endDate: $0.endDate, now: now, horizonEnd: end) }
            .sorted { $0.startDate < $1.startDate }
    }

    private var enabledCalendars: [GoogleCalendarListEntry] {
        availableCalendars.filter { preferences.isCalendarEnabled($0.id) }
    }

    /// How far back the token-minting full sync reaches.
    ///
    /// `timeMin` is an absolute date baked into the token, so this is a floor that never
    /// moves until the token is replaced. A week of history is enough to catch an event
    /// that was edited today but started yesterday, without asking Google for years.
    private static func syncFloor(from now: Date) -> Date {
        now.addingTimeInterval(-7 * 24 * 60 * 60)
    }

    private func mapEvent(
        _ event: GoogleCalendarEvent,
        calendar: GoogleCalendarListEntry
    ) -> GoogleCalendarFetchedEvent? {
        guard !event.isCancelled else { return nil }
        guard !event.isAllDay else { return nil }
        // Focus blocks, out-of-office and working-location entries are not meetings.
        // The predecessor macOS app always filtered these; the Google path here never did.
        guard event.isAlertableEventType else { return nil }
        guard let googleEventID = event.id else { return nil }
        guard let dates = api.parseEventDates(event) else { return nil }

        let trimmed = event.summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title: String
        if calendar.isBusyOnly && trimmed.isEmpty {
            title = "Busy"
        } else {
            title = trimmed.isEmpty ? "Untitled" : trimmed
        }

        return GoogleCalendarFetchedEvent(
            googleEventID: googleEventID,
            title: title,
            startDate: dates.start,
            endDate: dates.end,
            location: event.location,
            calendarID: calendar.id,
            calendarTitle: calendar.title,
            isBusyOnly: calendar.isBusyOnly,
            occurrenceID: GoogleCalendarFetchedEvent.occurrenceID(
                googleEventID: googleEventID,
                startDate: dates.start
            ),
            isDeclined: event.isDeclinedBySelf,
            facts: event.meetingFacts,
            seriesID: SeriesArming.googleSeriesID(recurringEventID: event.recurringEventId)
        )
    }
}
