//
//  ScheduleStore.swift
//  Calarm
//

import AlarmKit
import Combine
import EventKit
import Foundation
import UIKit

@MainActor
final class ScheduleStore: ObservableObject {
    @Published private(set) var events: [ScheduleEvent] = []
    @Published var defaultAlarmOffset: AlarmOffsetOption
    @Published var defaultSnooze: SnoozeDurationOption
    @Published private(set) var ringDeclinedEvents: Bool
    @Published var authorizationStatus: EKAuthorizationStatus = .notDetermined
    @Published var isLoading = false
    @Published private(set) var alarmAuthorization: AlarmManager.AuthorizationState = .notDetermined
    @Published private(set) var pendingEventDeepLinkID: String?
    @Published private(set) var pendingDeepLinkRoute: CalarmDeepLink.EventRoute?
    @Published private(set) var scheduleFailures: [ScheduleFailure] = []
    @Published private(set) var tooSoonWarnings: Set<String> = []
    @Published private(set) var lastRescheduleSummary: RescheduleSummary?
    @Published private(set) var missedAlarms: [AlarmFireOutcome] = []
    @Published private(set) var deepLinkFailureMessage: String?
    @Published var showBulkEnableConfirmation = false
    @Published private(set) var pendingDefaultAlignment: DefaultAlarmChange.Offer?
    @Published private(set) var eventsIdentityToken: String = ""
    @Published private(set) var vibrateInsteadOfRinging = CalarmPersistence.bool(forKey: CalarmPersistence.Key.vibrateInsteadOfRinging)
    @Published private(set) var alarmSound = AlarmSoundPolicy.soundNow
    @Published private(set) var focusVibrate = CalarmPersistence.bool(forKey: CalarmPersistence.Key.focusVibrate)
    @Published private(set) var liveActivityLead = LiveActivityLead.persisted
    @Published private(set) var reRingOption = ReRingOption.persisted
    @Published private(set) var pausedUntil = AlarmPause.persistedUntil
    @Published private(set) var notifyAlarmChanges = AlarmChangeNotifier.isEnabled
    @Published private(set) var smartArmingEnabled = CalarmPersistence.bool(forKey: CalarmPersistence.Key.smartArmingEnabled)
    @Published private(set) var smartArmingRules = CalarmPersistence.decode([String].self, forKey: CalarmPersistence.Key.smartArmingRules) ?? []
    @Published private(set) var smartArmingAvailability = SmartArmingModel.availability()

    /// Set by the first load that finished; until then empty `events` says nothing.
    private var hasLoadedEvents = false
    /// Armed rings of events the last sync could not check (`RemovedAlarmPolicy.unverified`).
    private var unverifiedRings: [AlarmChangeSummary.Ring] = []

    /// The live store, for intents that run in this process without a view to reach it.
    private(set) static weak var active: ScheduleStore?

    let calendarService = CalendarService()
    let googleCalendarService = GoogleCalendarService()
    let outlookCalendarService = OutlookCalendarService()
    private let preferences = EventAlarmPreferences()
    private var editor: EventAlarmEditor { EventAlarmEditor(preferences: preferences) }
    private let alarmScheduler = AlarmScheduler()
    private let rescheduleCoordinator = RescheduleCoordinator()
    private let alarmUpdatesObserver = AlarmUpdatesObserver()
    private var cancellables = Set<AnyCancellable>()
    private var reloadTask: Task<Void, Never>?
    private var authorizationObservationTask: Task<Void, Never>?
    private var pendingBulkEnableAfterConfirm = false
    private var lastScheduledFingerprint: String?
    private var smartArmingTask: Task<Void, Never>?

    var hasEventSource: Bool {
        ScheduleEventSourcePolicy.hasEventSource(
            eventKitFullAccess: authorizationStatus == .fullAccess,
            googleConnected: googleCalendarService.isConnected,
            outlookConnected: outlookCalendarService.isConnected
        )
    }

    var googleSyncErrorMessage: String? {
        googleCalendarService.lastSyncError
    }

    var outlookSyncErrorMessage: String? {
        outlookCalendarService.lastSyncError
    }

    /// What the schedule shows. `events` stays complete, so a hidden busy block still rings.
    var listedEvents: [ScheduleEvent] {
        ScheduleEventSourcePolicy.hidingBusyTwins(events)
    }

    var nextUpcomingAlarm: ScheduleEvent? {
        nextRing.flatMap { ring in listedEvents.first { $0.id == ring.eventID } }
    }

    var nextRing: DepartureBoard.Ring? {
        DepartureBoard.nextRing(upcomingRings, now: Date())
    }

    /// Every alarm still to ring in the listed schedule. A ring withheld by a pause is left
    /// out; once the pause ends those are in the past anyway, so this never goes stale.
    var upcomingRings: [DepartureBoard.Ring] {
        let now = Date()
        return listedEvents.flatMap { event in
            event.scheduledAlarms
                .filter { !AlarmPause.withholds(fireDate: $0.fireDate, pausedUntil: pausedUntil, now: now) }
                .map { DepartureBoard.Ring(eventID: event.id, title: event.title, fireDate: $0.fireDate) }
        }
    }

    var groupedDays: [DaySection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: listedEvents) { event in
            calendar.startOfDay(for: event.startDate)
        }

        return grouped.keys.sorted().map { day in
            DaySection(
                id: String(day.timeIntervalSince1970),
                title: dayHeader(for: day),
                date: day,
                events: (grouped[day] ?? []).sorted { $0.startDate < $1.startDate }
            )
        }
    }

    init() {
        defer { Self.active = self }
        defaultAlarmOffset = preferences.defaultAlarmOffset
        defaultSnooze = preferences.defaultSnooze
        ringDeclinedEvents = preferences.ringDeclinedEvents
        authorizationStatus = calendarService.authorizationStatus

        // Screenshot mode fakes full access in bootstrap; the real status arriving a beat
        // later would put the demo schedule behind the access prompt.
        calendarService.$authorizationStatus
            .filter { _ in !ScreenshotMode.isEnabled }
            .receive(on: DispatchQueue.main)
            .assign(to: &$authorizationStatus)

        calendarService.$isLoading
            .combineLatest(googleCalendarService.$isLoading, outlookCalendarService.$isLoading)
            .map { $0 || $1 || $2 }
            .receive(on: DispatchQueue.main)
            .assign(to: &$isLoading)

        calendarService.onCalendarChanged { [weak self] in
            await self?.reload()
        }
        .store(in: &cancellables)

        // The restored Google session lands after launch's first sync, and nothing else
        // re-syncs then, so Google events stayed missing until the next calendar change.
        googleCalendarService.authManager.isSignedInPublisher
            .removeDuplicates()
            .filter { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard !ScreenshotMode.isEnabled else { return }
                Task { @MainActor in await self?.reload() }
            }
            .store(in: &cancellables)

        alarmUpdatesObserver.onAlarmsChanged = { [weak self] alarms in
            for alarm in alarms where alarm.state == .alerting {
                AlarmScheduler.recordRang(alarm)
                if AlarmJournalStore.recordAlertingOnce(alarmID: alarm.id.uuidString) {
                    let title = AlarmScheduler.displayTitle(for: alarm.id)
                    ActivityLog.record(.rang, AlarmScheduler.isReRingBackup(alarm.id) ? ReRingPolicy.logText(title: title) : title)
                }
            }
            Task { @MainActor in
                await self?.handleAlarmKitUpdate()
            }
        }
    }

    func bootstrap() async {
        if ScreenshotMode.isEnabled {
            authorizationStatus = .fullAccess
            alarmAuthorization = .authorized
            events = ScreenshotDemoData.events()
            refreshEventsIdentityToken()
            return
        }

        alarmUpdatesObserver.start()
        startAuthorizationUpdatesObservation()
        // Registration itself happens in AppDelegate.didFinishLaunchingWithOptions,
        // because BGTaskScheduler requires it before launch returns and this runs from a
        // SwiftUI `.task`. Here we only hand over the work to do.
        MorningSyncScheduler.setReloadHandler { [weak self] in
            await self?.reload()
        }
        MorningSyncScheduler.scheduleNext()
        // The permission prompt waits for the first armed alarm, where the arm tip has
        // already said why it is coming. `rescheduleIfNeeded` asks then.
        alarmAuthorization = AlarmManager.shared.authorizationState
        await runMetadataMigrationIfNeeded()

        if googleCalendarService.isConnected {
            try? await googleCalendarService.refreshCalendarList()
        }

        if outlookCalendarService.isConnected {
            try? await outlookCalendarService.refreshCalendarList()
        }

        if hasEventSource {
            await reload()
        }
    }

    func requestCalendarAccess() async {
        let granted = await calendarService.requestCalendarAccess()
        if granted {
            await reload(reportingAlarmChanges: false)
        }
    }

    func refreshOnForeground() async {
        guard !ScreenshotMode.isEnabled else { return }
        calendarService.checkAuthorizationStatus()
        calendarService.refreshRemoteSourcesIfNeeded()
        googleCalendarService.retrySignInIfNeeded()
        alarmAuthorization = AlarmManager.shared.authorizationState
        // Reconcile before reload so missed/stuck AlarmKit alarms are cancelled even if
        // EventKit fetch hasn't run yet (AlarmKit does not wake the app — Apple docs).
        _ = await alarmScheduler.reconcileAlarmLifecycle(events: events)
        refreshMissedAlarms()
        if hasEventSource {
            await reload()
        }
    }

    func handleSignificantTimeChange() {
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    func connectGoogleCalendar(from viewController: UIViewController) async throws {
        try await googleCalendarService.connect(presenting: viewController)
        await reload(reportingAlarmChanges: false)
    }

    func disconnectGoogleCalendar() {
        googleCalendarService.disconnect()
        Task { await reload(reportingAlarmChanges: false) }
    }

    func connectOutlookCalendar() async throws {
        try await outlookCalendarService.connect()
        await reload(reportingAlarmChanges: false)
    }

    func disconnectOutlookCalendar() {
        outlookCalendarService.disconnect()
        Task { await reload(reportingAlarmChanges: false) }
    }

    /// `reportingAlarmChanges`: false when the user caused the change (a calendar turned off,
    /// a source connected or disconnected), so only what the calendar did is reported.
    func reload(reportingAlarmChanges: Bool = true) async {
        let canLoadEventKit = authorizationStatus == .fullAccess
        let canLoadGoogle = googleCalendarService.isConnected
        let canLoadOutlook = outlookCalendarService.isConnected
        // A lapsed Outlook sign-in still reloads, so its retained events survive and every
        // other source keeps syncing.
        // The last source was just disconnected: one more pass clears its events and alarms.
        let hasDisconnectedEvents = events.contains {
            ($0.source == .google && !googleCalendarService.isWanted)
                || ($0.source == .outlook && !outlookCalendarService.isWanted)
        }
        guard canLoadEventKit || canLoadGoogle || canLoadOutlook || outlookCalendarService.isWanted
            || hasDisconnectedEvents else { return }

        reloadTask?.cancel()
        let task = Task {
            if canLoadEventKit {
                calendarService.refreshCalendarList()
            }

            let fetchDays = AlarmOffsetOption.recommendedCalendarFetchDays
            // Memory is empty after a cold launch or a background refresh: the stored
            // baseline says what was armed, or a meeting moved or cancelled on the web keeps
            // ringing at its old time.
            updateSmartArmingAvailability()
            let horizonEnd = Calendar.current.date(byAdding: .day, value: fetchDays, to: Date()) ?? Date()
            let storedPrevious: [EventContinuity.Occurrence]? = events.isEmpty
                ? AlarmChangeNotifier.baseline.map { RemovedAlarmPolicy.occurrences(from: $0, horizonEnd: horizonEnd) }
                : nil
            let unverifiedOccurrences = RemovedAlarmPolicy.occurrences(from: unverifiedRings, horizonEnd: horizonEnd)
            let previousIDs = storedPrevious.map { Set($0.map(\.id)) }
                ?? Set(events.map(\.id)).union(unverifiedOccurrences.map(\.id))
            var fetchedSources: Set<CalendarSource> = []

            var eventKitEvents: [ScheduleEvent] = []
            var googleEvents = ScheduleEventSourcePolicy.retainedGoogleEvents(
                current: events,
                googleWanted: googleCalendarService.isWanted,
                googleFetched: canLoadGoogle
            )
            let googleRetained = !googleEvents.isEmpty
            var outlookEvents = ScheduleEventSourcePolicy.retainedEvents(
                current: events,
                source: .outlook,
                wanted: outlookCalendarService.isWanted,
                fetched: canLoadOutlook
            )
            let outlookRetained = !outlookEvents.isEmpty

            if canLoadOutlook {
                let cachedOutlook = events.filter { $0.source == .outlook }.map { event in
                    OutlookCalendarFetchedEvent(
                        outlookEventID: event.id,
                        title: event.title,
                        startDate: event.startDate,
                        endDate: event.endDate,
                        location: event.location,
                        calendarID: "",
                        calendarTitle: event.calendarTitle,
                        calendarColorHex: event.calendarColorHex,
                        occurrenceID: event.id,
                        isDeclined: event.isDeclined,
                        facts: event.facts,
                        seriesID: event.seriesID
                    )
                }
                let fetched = await outlookCalendarService.fetchUpcomingEvents(
                    days: fetchDays,
                    cachedEvents: cachedOutlook
                )
                guard !Task.isCancelled else { return }
                if outlookCalendarService.lastSyncError == nil { fetchedSources.insert(.outlook) }
                outlookEvents.append(contentsOf: fetched.map { outlookEvent in
                    ScheduleEvent(
                        id: outlookEvent.occurrenceID,
                        title: outlookEvent.title,
                        startDate: outlookEvent.startDate,
                        endDate: outlookEvent.endDate,
                        location: outlookEvent.location,
                        calendarTitle: outlookEvent.calendarTitle,
                        source: .outlook,
                        calendarColorHex: outlookEvent.calendarColorHex,
                        alarmOffsets: preferences.effectiveAlarmOffsets(
                            for: outlookEvent.occurrenceID,
                            isDeclined: outlookEvent.isDeclined,
                            seriesID: outlookEvent.seriesID
                        ),
                        isDeclined: outlookEvent.isDeclined,
                        facts: outlookEvent.facts,
                        seriesID: outlookEvent.seriesID
                    )
                })
            }

            if canLoadGoogle {
                let cachedGoogle = events.filter { $0.source == .google }.map { event in
                    GoogleCalendarFetchedEvent(
                        googleEventID: googleEventID(from: event.id) ?? event.id,
                        title: event.title,
                        startDate: event.startDate,
                        endDate: event.endDate,
                        location: event.location,
                        calendarID: "",
                        calendarTitle: event.calendarTitle,
                        isBusyOnly: event.isBusyOnly,
                        occurrenceID: event.id,
                        isDeclined: event.isDeclined,
                        facts: event.facts,
                        seriesID: event.seriesID
                    )
                }
                let fetched = await googleCalendarService.fetchUpcomingEvents(
                    days: fetchDays,
                    cachedEvents: cachedGoogle
                )
                guard !Task.isCancelled else { return }
                if googleCalendarService.lastSyncError == nil { fetchedSources.insert(.google) }
                googleEvents.append(contentsOf: fetched.map { googleEvent in
                    ScheduleEvent(
                        id: googleEvent.occurrenceID,
                        title: googleEvent.title,
                        startDate: googleEvent.startDate,
                        endDate: googleEvent.endDate,
                        location: googleEvent.location,
                        calendarTitle: googleEvent.calendarTitle,
                        source: .google,
                        calendarColorHex: nil,
                        alarmOffsets: preferences.effectiveAlarmOffsets(
                            for: googleEvent.occurrenceID,
                            isDeclined: googleEvent.isDeclined,
                            seriesID: googleEvent.seriesID
                        ),
                        isBusyOnly: googleEvent.isBusyOnly,
                        isDeclined: googleEvent.isDeclined,
                        facts: googleEvent.facts,
                        seriesID: googleEvent.seriesID
                    )
                })
            }

            if canLoadEventKit {
                let ekEvents = await calendarService.fetchUpcomingEvents(days: fetchDays)
                guard !Task.isCancelled else { return }
                fetchedSources.insert(.eventKit)
                preferences.migrateLegacyKeys(for: ekEvents)
                // Only suppress mirrored EventKit events once Google has actually returned
                // something. Suppressing on "connected" alone fails closed: a Google fetch
                // that silently returns nothing then hides every mirrored event too, and the
                // schedule goes empty. A missed meeting is this app's worst outcome.
                let googleDidReturnEvents = !googleEvents.isEmpty
                eventKitEvents.append(contentsOf: ekEvents.compactMap { ekEvent in
                    guard let eventIdentifier = ekEvent.eventIdentifier else { return nil }
                    if googleDidReturnEvents, calendarService.isGoogleMirroredCalendar(ekEvent.calendar) {
                        return nil
                    }
                    let occurrence = EventOccurrenceID(eventIdentifier: eventIdentifier, startDate: ekEvent.startDate)
                    let trimmed = ekEvent.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let title = trimmed.isEmpty ? "Untitled" : trimmed
                    let me = ekEvent.attendees?.first { $0.isCurrentUser }
                    let declined = me?.participantStatus == .declined
                    let seriesID = SeriesArming.eventKitSeriesID(
                        eventIdentifier: eventIdentifier,
                        repeats: ekEvent.hasRecurrenceRules || ekEvent.isDetached
                    )
                    return ScheduleEvent(
                        id: occurrence.rawValue,
                        title: title,
                        startDate: ekEvent.startDate,
                        endDate: ekEvent.endDate,
                        location: ekEvent.location,
                        calendarTitle: ekEvent.calendar.title,
                        source: .eventKit,
                        calendarColorHex: CalendarColor.hexString(from: ekEvent.calendar.cgColor),
                        alarmOffsets: preferences.effectiveAlarmOffsets(
                            for: occurrence.rawValue,
                            isDeclined: declined,
                            seriesID: seriesID
                        ),
                        isDeclined: declined,
                        facts: MeetingFacts(
                            attendeeCount: ekEvent.attendees?.count,
                            isOrganizer: ekEvent.organizer.map(\.isCurrentUser),
                            response: me.flatMap { Self.responseText($0.participantStatus) },
                            isRecurring: ekEvent.hasRecurrenceRules,
                            showsAsFree: ekEvent.availability == .free
                        ),
                        seriesID: seriesID
                    )
                })
            }

            // Sorted and deduplicated by the pure policy, so the rule that decides
            // whether one meeting becomes one alarm or two is unit testable.
            var mergedEvents = ScheduleEventSourcePolicy.merge(
                eventKit: eventKitEvents,
                google: googleEvents,
                outlook: outlookEvents
            )
            guard !Task.isCancelled else { return }
            let moves = carrySettingsAcrossIDChanges(
                armed: storedPrevious ?? events.filter(\.alarmEnabled).map(continuityOccurrence) + unverifiedOccurrences,
                previousIDs: previousIDs,
                to: &mergedEvents
            )
            preferences.smartArmingDecisions = SmartArming.droppingStaleSkips(
                preferences.smartArmingDecisions,
                for: mergedEvents.map(smartArmingInput),
                rulesKey: SmartArming.rulesKey(smartArmingRules)
            )
            // Also picks up an answer that arrived while the calendars were loading.
            editor.refreshAll(&mergedEvents)
            // In-memory events already hold any arm or disarm made while this sync ran; the
            // stored baseline stands in at launch, before the first sync fills them.
            let previousRings: [AlarmChangeSummary.Ring]? = events.isEmpty
                ? AlarmChangeNotifier.baseline
                : AlarmChangeNotifier.rings(for: events) + unverifiedRings
            let currentRings = AlarmChangeNotifier.rings(for: mergedEvents)
            let currentIDs = Set(mergedEvents.map(\.id))
            var switchedOff: Set<CalendarSource> = []
            if !googleCalendarService.isWanted || googleCalendarService.allCalendarsOff { switchedOff.insert(.google) }
            if !outlookCalendarService.isWanted || outlookCalendarService.allCalendarsOff { switchedOff.insert(.outlook) }
            if canLoadEventKit, calendarService.allCalendarsOff { switchedOff.insert(.eventKit) }
            let trusted = RemovedAlarmPolicy.trustedSources(
                previous: previousIDs,
                current: currentIDs,
                fetched: fetchedSources,
                switchedOff: switchedOff
            )
            events = mergedEvents
            hasLoadedEvents = true
            unverifiedRings = RemovedAlarmPolicy.unverified(previousRings ?? [], current: currentIDs, trusted: trusted, now: Date())
            refreshEventsIdentityToken()
            preferences.recordSeenSeries(Set(mergedEvents.compactMap(\.seriesID)))
            ActivityLog.record(.sync, [
                canLoadGoogle ? "google \(googleEvents.count)" : nil,
                googleRetained ? "google kept \(googleEvents.count) (signing in)" : nil,
                canLoadOutlook ? "outlook \(outlookEvents.count)" : nil,
                outlookRetained ? "outlook kept \(outlookEvents.count) (sign in again)" : nil,
                canLoadEventKit ? "ios \(eventKitEvents.count)" : nil,
            ].compactMap { $0 }.joined(separator: " · "))
            if reportingAlarmChanges, !ScreenshotMode.isEnabled, let previousRings {
                // Smart arming leaving one off is not the calendar removing it.
                let unverifiedIDs = Set(unverifiedRings.map(\.occurrenceID))
                let leftOff = Set(mergedEvents.map(\.id).filter { smartArmingMark(for: $0)?.armed == false })
                AlarmChangeNotifier.report(AlarmChangeSummary.changes(
                    previous: previousRings.filter { !leftOff.contains($0.occurrenceID) && !unverifiedIDs.contains($0.occurrenceID) },
                    current: currentRings,
                    moved: moves,
                    now: Date()
                ))
            }
            if !ScreenshotMode.isEnabled {
                AlarmChangeNotifier.baseline = currentRings + unverifiedRings
            }

            let removedIDs = RemovedAlarmPolicy.removedIDs(
                previous: previousIDs,
                current: currentIDs,
                fetched: fetchedSources,
                switchedOff: switchedOff
            )
            await alarmScheduler.cancelRemoved(eventIDs: removedIDs)
            guard !Task.isCancelled else { return }
            await rescheduleCoordinator.requestRescheduleImmediate { [weak self] in
                await self?.rescheduleIfNeeded(force: false) ?? RescheduleSummary(
                    finishedAt: Date(),
                    scheduledCount: 0,
                    failureCount: 0,
                    skippedDuringAlerting: false
                )
            }
            guard !Task.isCancelled else { return }
            runSmartArmingIfNeeded()
        }
        reloadTask = task
        await task.value
    }

    func toggleAlarm(for eventID: String) {
        if alarmAuthorization == .notDetermined {
            Task {
                await requestAlarmAuthorizationIfNeeded()
                if alarmAuthorization != .notDetermined {
                    toggleAlarm(for: eventID)
                }
            }
            return
        }
        guard alarmAuthorization == .authorized else {
            scheduleFailures = [ScheduleFailure(
                occurrenceID: eventID,
                eventTitle: event(with: eventID)?.title ?? "Event",
                offsetTitle: "",
                message: "Alarm permission is required. Enable alarms for CALarm in Settings."
            )]
            return
        }

        guard editor.toggle(eventID, in: &events, defaultOffset: defaultAlarmOffset) else { return }
        recordSmartArmingChoice(eventID)
        requestReschedule()
    }

    func addAlarmOffset(_ offset: AlarmOffsetOption, for eventID: String) {
        guard editor.addOffset(offset, for: eventID, in: &events) else { return }
        recordSmartArmingChoice(eventID)
        requestReschedule()
    }

    func removeAlarmOffset(_ offset: AlarmOffsetOption, for eventID: String) {
        guard editor.removeOffset(offset, for: eventID, in: &events) else { return }
        recordSmartArmingChoice(eventID)
        requestReschedule()
    }

    // MARK: Smart arming

    /// The model's answer for an event, while it is what decides.
    func smartArmingMark(for eventID: String) -> SmartArmingMark? {
        guard smartArmingEnabled, let event = event(with: eventID) else { return nil }
        return preferences.smartArmingMark(for: eventID, isDeclined: event.isDeclined, seriesID: event.seriesID)
    }

    /// Settings → Alarms, under Smart arming.
    var smartArmingReport: SmartArmingReport {
        SmartArmingReport.make(
            candidates: smartArmingCandidates,
            decisions: preferences.smartArmingDecisions,
            hasDefaultAlarm: defaultAlarmOffset != .noAlarm,
            rulesKey: SmartArming.rulesKey(smartArmingRules),
            now: Date()
        )
    }

    // MARK: Every occurrence

    func isSeriesArmed(for eventID: String) -> Bool {
        preferences.seriesOffsets(for: event(with: eventID)?.seriesID) != nil
    }

    /// Turned off for this one occurrence while the rest of its series rings.
    func isSkippedInSeries(_ eventID: String) -> Bool {
        guard let event = event(with: eventID) else { return false }
        return preferences.isSkippedInSeries(eventID, seriesID: event.seriesID)
    }

    /// Event detail's "Every occurrence" / "Only this one".
    func setEveryOccurrence(_ armed: Bool, for eventID: String) {
        guard editor.setSeriesArmed(armed, for: eventID, in: &events) else { return }
        recordSmartArmingChoice(eventID)
        requestReschedule()
    }

    func refreshSmartArmingAvailability() {
        guard updateSmartArmingAvailability(), smartArmingEnabled, !events.isEmpty else { return }
        editor.refreshAll(&events)
        requestReschedule()
    }

    /// Returns whether the model came or went, which decides if its noes still silence.
    @discardableResult
    private func updateSmartArmingAvailability() -> Bool {
        smartArmingAvailability = SmartArmingModel.availability()
        let changed = preferences.smartArmingModelAvailable != smartArmingAvailability.isAvailable
        preferences.smartArmingModelAvailable = smartArmingAvailability.isAvailable
        return changed
    }

    /// Off undoes everything the model decided and the default alarm applies again; the user's own choices stay as they were.
    func setSmartArmingEnabled(_ enabled: Bool) {
        preferences.smartArmingEnabled = enabled
        smartArmingEnabled = enabled
        ActivityLog.record(.smart, enabled ? "on" : "off")
        if !enabled {
            smartArmingTask?.cancel()
            smartArmingTask = nil
        }
        editor.refreshAll(&events)
        requestReschedule()
        if enabled { runSmartArmingIfNeeded() }
    }

    func addSmartArmingRule(_ text: String) {
        setSmartArmingRules(SmartArming.addingRule(text, to: smartArmingRules))
    }

    func removeSmartArmingRule(_ rule: String) {
        setSmartArmingRules(smartArmingRules.filter { $0 != rule })
    }

    /// Every event is asked about again under the new rules; what was left off rings by default
    /// until then.
    private func setSmartArmingRules(_ rules: [String]) {
        guard rules != smartArmingRules else { return }
        preferences.smartArmingRules = rules
        smartArmingRules = rules
        ActivityLog.record(.smart, "rules: \(rules.count)")
        smartArmingTask?.cancel()
        smartArmingTask = nil
        preferences.smartArmingDecisions = SmartArming.droppingStaleSkips(
            preferences.smartArmingDecisions,
            for: [],
            rulesKey: SmartArming.rulesKey(rules)
        )
        editor.refreshAll(&events)
        requestReschedule()
        runSmartArmingIfNeeded()
    }

    private func recordSmartArmingChoice(_ eventID: String) {
        guard let event = event(with: eventID), !smartArmingInput(for: event).isBusyOnly else { return }
        preferences.recordSmartArmingChoice(title: event.title, armed: event.alarmEnabled)
    }

    private func smartArmingInput(for event: ScheduleEvent) -> SmartArmingInput {
        SmartArmingInput(
            occurrenceID: event.id,
            title: event.title,
            calendarTitle: event.calendarTitle,
            startDate: event.startDate,
            durationMinutes: max(0, Int(event.endDate.timeIntervalSince(event.startDate) / 60)),
            facts: event.facts,
            isBusyOnly: event.isBusyOnly || SmartArming.hidesTitle(event.title)
        )
    }

    private var smartArmingCandidates: [SmartArmingCandidate] {
        events.map { event in
            SmartArmingCandidate(
                input: smartArmingInput(for: event),
                hasUserChoice: preferences.hasUserChoice(for: event.id, seriesID: event.seriesID),
                isDeclined: event.isDeclined,
                leadWithoutModel: preferences.leadWithoutModel(event.id, isDeclined: event.isDeclined, seriesID: event.seriesID),
                currentLead: event.alarmOffsets.map(\.leadTime).max()
            )
        }
    }

    /// Foreground only: the model is rate-limited in the background, and a sync from the
    /// morning refresh task must not spend that budget. One run at a time; whatever it does
    /// not reach, a later sync does.
    private func runSmartArmingIfNeeded() {
        guard smartArmingEnabled, !ScreenshotMode.isEnabled, smartArmingTask == nil,
              UIApplication.shared.applicationState == .active else { return }
        refreshSmartArmingAvailability()
        let rules = smartArmingRules
        guard let classifier = SmartArmingModel.classifier(rules: rules) else { return }

        let stored = preferences.smartArmingDecisions
        let rulesKey = SmartArming.rulesKey(rules)
        let pending = SmartArming.eligible(smartArmingCandidates, now: Date()).filter {
            SmartArming.needsClassification(stored[$0.occurrenceID], inputKey: SmartArming.inputKey($0), rulesKey: rulesKey)
        }
        guard !pending.isEmpty else { return }
        let examples = Array(preferences.smartArmingExamples.suffix(SmartArming.exampleCount(contextSize: SmartArmingModel.contextSize())))

        smartArmingTask = Task { [weak self] in
            let fresh = await SmartArming.run(pending, examples: examples, rulesKey: rulesKey, classifier: classifier)
            // Cancelled by a rule change or by turning it off; a newer run may own the slot.
            guard !Task.isCancelled else { return }
            self?.applySmartArming(fresh, asked: pending.count)
        }
    }

    private func applySmartArming(_ fresh: [String: SmartArmingDecision], asked: Int) {
        smartArmingTask = nil
        guard smartArmingEnabled else { return }
        // Asked again of the clock and the calendar: while the model was thinking an alarm may
        // have rung or a sync may have brought an edited event.
        let stillOpen = SmartArming.eligible(smartArmingCandidates, now: Date())
        let decisions = SmartArming.merged(
            preferences.smartArmingDecisions,
            with: SmartArming.current(fresh, for: stillOpen, rulesKey: SmartArming.rulesKey(smartArmingRules)),
            keeping: Set(events.map(\.id))
        )
        preferences.smartArmingDecisions = decisions
        let before = Set(events.filter(\.alarmEnabled).map(\.id))
        editor.refreshAll(&events)
        let added = events.filter { $0.alarmEnabled && !before.contains($0.id) }
        for event in added {
            ActivityLog.record(.smart, "armed \(event.title) · \(decisions[event.id]?.reason ?? "")")
        }
        let silenced = events.filter { !$0.alarmEnabled && before.contains($0.id) }
        for event in silenced {
            ActivityLog.record(.smart, "left off \(event.title) · \(decisions[event.id]?.reason ?? "")")
        }
        ActivityLog.record(.smart, "asked \(min(asked, SmartArming.perRunLimit)) · answered \(fresh.count) · armed \(added.count) · left off \(silenced.count)")
        if !added.isEmpty || !silenced.isEmpty { requestReschedule() }
        // A new rule reopens the whole week, more than one run asks about.
        if asked > SmartArming.perRunLimit, !fresh.isEmpty { runSmartArmingIfNeeded() }
    }

    private static func responseText(_ status: EKParticipantStatus) -> String? {
        switch status {
        case .accepted: "accepted"
        case .tentative: "maybe"
        case .pending: "not answered"
        default: nil
        }
    }

    func availableAlarmOffsets(for eventID: String) -> [AlarmOffsetOption] {
        guard let event = event(with: eventID) else { return AlarmOffsetOption.schedulableOffsets }
        let configured = Set(event.alarmOffsets)
        return AlarmOffsetOption.schedulableOffsets.filter { !configured.contains($0) }
    }

    func updateDefaultAlarmOffset(_ offset: AlarmOffsetOption) {
        defaultAlarmOffset = offset
        preferences.defaultAlarmOffset = offset
        editor.refreshAll(&events)
        requestReschedule()
        let count = DefaultAlarmChange.eventIDsToAlign(events, to: offset).count
        pendingDefaultAlignment = count > 0 ? DefaultAlarmChange.Offer(offset: offset, eventCount: count) : nil
    }

    /// Gives every upcoming armed event the new default as its only alarm.
    func applyDefaultToArmedEvents() {
        guard let offer = pendingDefaultAlignment else { return }
        pendingDefaultAlignment = nil
        let ids = DefaultAlarmChange.eventIDsToAlign(events, to: offer.offset)
        guard editor.align(ids, to: offer.offset, in: &events) else { return }
        requestReschedule()
    }

    func dismissDefaultAlignment() {
        pendingDefaultAlignment = nil
    }

    func updateDefaultSnooze(_ snooze: SnoozeDurationOption) {
        defaultSnooze = snooze
        preferences.defaultSnooze = snooze
        requestReschedule()
    }

    func setNotifyAlarmChanges(_ enabled: Bool) {
        notifyAlarmChanges = enabled
        AlarmChangeNotifier.setEnabled(enabled)
    }

    func updateRingDeclinedEvents(_ enabled: Bool) {
        ringDeclinedEvents = enabled
        preferences.ringDeclinedEvents = enabled
        editor.refreshDeclined(&events)
        requestReschedule()
    }

    func event(with id: String) -> ScheduleEvent? {
        events.first { $0.id == id }
    }

    func event(matching route: CalarmDeepLink.EventRoute) -> ScheduleEvent? {
        if let exact = events.first(where: { $0.id == route.occurrenceID }) {
            return exact
        }
        if let startTimestamp = route.startTimestamp, let legacy = route.legacyEventIdentifier {
            let target = EventOccurrenceID(
                eventIdentifier: legacy,
                startDate: Date(timeIntervalSince1970: startTimestamp)
            ).rawValue
            return events.first { $0.id == target }
        }
        if let legacy = route.legacyEventIdentifier {
            return events.first { $0.id.hasPrefix("\(legacy)_") }
        }
        return nil
    }

    func handleIncomingURL(_ url: URL) {
        guard let route = CalarmDeepLink.eventRoute(from: url) else { return }
        pendingDeepLinkRoute = route
        pendingEventDeepLinkID = route.occurrenceID
        deepLinkFailureMessage = nil
    }

    func acknowledgeEventDeepLink() {
        pendingEventDeepLinkID = nil
        pendingDeepLinkRoute = nil
        deepLinkFailureMessage = nil
    }

    func resolveDeepLinkIfNeeded() {
        guard let route = pendingDeepLinkRoute else {
            // fallback if only ID set
            guard let pendingID = pendingEventDeepLinkID else { return }
            if event(with: pendingID) != nil { return }
            if !isLoading, hasEventSource {
                deepLinkFailureMessage = "This event isn’t on your calendar anymore."
                acknowledgeEventDeepLink()
            }
            return
        }
        if event(matching: route) != nil { return }
        if !isLoading, hasEventSource {
            deepLinkFailureMessage = "This event isn’t on your calendar anymore."
            acknowledgeEventDeepLink()
        }
    }

    var schedulableEvents: [ScheduleEvent] {
        events.filter { !$0.isAlarmInPast }
    }

    var allAlarmsEnabled: Bool {
        let candidates = schedulableEvents
        return !candidates.isEmpty && candidates.allSatisfy(\.alarmEnabled)
    }

    func setAllAlarmsEnabled(_ enabled: Bool) {
        if enabled, defaultAlarmOffset == .noAlarm {
            showBulkEnableConfirmation = true
            pendingBulkEnableAfterConfirm = true
            return
        }
        applySetAllAlarmsEnabled(enabled, offset: defaultAlarmOffset.enablingFallback)
    }

    func confirmBulkEnableWithFallback() {
        showBulkEnableConfirmation = false
        guard pendingBulkEnableAfterConfirm else { return }
        pendingBulkEnableAfterConfirm = false
        applySetAllAlarmsEnabled(true, offset: AlarmOffsetOption.tenMinutes.enablingFallback)
    }

    func cancelBulkEnableConfirmation() {
        showBulkEnableConfirmation = false
        pendingBulkEnableAfterConfirm = false
    }

    func scheduleTestAlarm() async -> String? {
        await requestAlarmAuthorizationIfNeeded()
        guard alarmAuthorization == .authorized else {
            return "Enable alarm permission for CALarm in Settings first."
        }
        let error = await alarmScheduler.scheduleTestAlarm(snoozeSeconds: defaultSnooze.seconds, lead: liveActivityLead)
        let ringsIn = Int(AlarmScheduler.testAlarmExpectedRing(lead: liveActivityLead))
        ActivityLog.record(error == nil ? .test : .fail, error ?? "scheduled · rings in \(ringsIn)s")
        return error
    }

    func clearScheduleFailures() {
        scheduleFailures = []
    }

    // The services are nested observable objects the schedule does not observe.
    func clearGoogleSyncError() {
        objectWillChange.send()
        googleCalendarService.clearLastSyncError()
    }

    func clearOutlookSyncError() {
        objectWillChange.send()
        outlookCalendarService.clearLastSyncError()
    }

    func setVibrateInsteadOfRinging(_ enabled: Bool) {
        CalarmPersistence.setBool(enabled, forKey: CalarmPersistence.Key.vibrateInsteadOfRinging)
        vibrateInsteadOfRinging = enabled
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    /// AlarmKit fixes an alarm's sound when it is scheduled, so every armed alarm is
    /// rescheduled; the signature carries the sound, so `needsReschedule` sees the change.
    func setAlarmSound(_ sound: AlarmSound) {
        CalarmPersistence.setString(sound == .system ? nil : sound.rawValue, forKey: CalarmPersistence.Key.alarmSound)
        alarmSound = sound
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    /// Settings → Alarms → Pause all alarms, until local midnight starting `day`.
    func pauseAlarms(resumingOn day: Date) {
        let until = AlarmPause.end(resumingOn: day)
        guard AlarmPause.isPaused(until, now: Date()) else {
            resumeAllAlarms()
            return
        }
        preferences.pausedUntil = until
        pausedUntil = until
        ActivityLog.record(.pause, AlarmPause.pausedLogText(until: until))
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    func resumeAllAlarms() {
        let wasPaused = AlarmPause.isPaused(pausedUntil, now: Date())
        preferences.pausedUntil = nil
        pausedUntil = nil
        if wasPaused { ActivityLog.record(.pause, AlarmPause.resumedLogText) }
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    func setReRingOption(_ option: ReRingOption) {
        CalarmPersistence.setInteger(option.rawValue, forKey: CalarmPersistence.Key.reRingMinutes)
        reRingOption = option
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    func setLiveActivityLead(_ lead: LiveActivityLead) {
        CalarmPersistence.setInteger(lead.rawValue, forKey: CalarmPersistence.Key.liveActivityLeadMinutes)
        liveActivityLead = lead
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    /// If iOS had terminated CALarm there is no store, and the change applies on next launch:
    /// every reschedule reads the persisted flag.
    /// Awaits the reschedule: iOS may suspend the process as soon as the intent returns.
    static func applyFocusVibrate(_ enabled: Bool) async {
        CalarmPersistence.setBool(enabled, forKey: CalarmPersistence.Key.focusVibrate)
        guard let store = active else {
            ActivityLog.record(.focus, (enabled ? "on · vibrate" : "off · ring") + " · not applied until CALarm opens")
            return
        }
        ActivityLog.record(.focus, enabled ? "on · vibrate" : "off · ring")
        store.focusVibrate = enabled
        store.lastScheduledFingerprint = nil
        await store.rescheduleCoordinator.requestRescheduleImmediate { [weak store] in
            await store?.rescheduleIfNeeded(force: true) ?? RescheduleSummary(
                finishedAt: Date(),
                scheduledCount: 0,
                failureCount: 0,
                skippedDuringAlerting: false
            )
        }
    }

    func refreshAfterThemeChange() {
        lastScheduledFingerprint = nil
        requestReschedule(force: true)
    }

    var missedOccurrenceIDs: Set<String> {
        Set(missedAlarms.compactMap(\.occurrenceID))
    }

    func refreshMissedAlarms() {
        let missed = AlarmJournalStore.missed()
        if missed != missedAlarms { missedAlarms = missed }
    }

    private func handleAlarmKitUpdate() async {
        objectWillChange.send()
        refreshMissedAlarms()
        let cleaned = await alarmScheduler.reconcileAlarmLifecycle(events: events)
        let fingerprint = alarmScheduler.schedulingFingerprint(
            for: events,
            snoozeSeconds: defaultSnooze.seconds
        )
        if cleaned > 0 || fingerprint != lastScheduledFingerprint {
            if cleaned > 0 {
                lastScheduledFingerprint = nil
            }
            requestReschedule(force: true)
        }
    }

    private func applySetAllAlarmsEnabled(_ enabled: Bool, offset: AlarmOffsetOption) {
        guard editor.setAll(enabled, offset: offset, ringDeclined: ringDeclinedEvents, in: &events) else { return }
        requestReschedule()
    }

    private func requestReschedule(force: Bool = true) {
        rescheduleCoordinator.requestReschedule { [weak self] in
            await self?.rescheduleIfNeeded(force: force) ?? RescheduleSummary(
                finishedAt: Date(),
                scheduledCount: 0,
                failureCount: 0,
                skippedDuringAlerting: false
            )
        }
    }

    @discardableResult
    private func rescheduleIfNeeded(force: Bool) async -> RescheduleSummary {
        // Before the first load `events` is empty because nothing was read, not because nothing
        // is armed: a pass then would erase the baseline and the ring-again backups.
        guard hasLoadedEvents else {
            return RescheduleSummary(finishedAt: Date(), scheduledCount: 0, failureCount: 0, skippedDuringAlerting: false)
        }
        if events.contains(where: \.alarmEnabled) {
            await requestAlarmAuthorizationIfNeeded()
        }
        var shouldForce = force
        let cleaned = await alarmScheduler.reconcileAlarmLifecycle(events: events)
        if cleaned > 0 {
            lastScheduledFingerprint = nil
            shouldForce = true
        }

        let fingerprint = alarmScheduler.schedulingFingerprint(
            for: events,
            snoozeSeconds: defaultSnooze.seconds
        )

        if !shouldForce, fingerprint == lastScheduledFingerprint {
            SchedulerLog.info("reschedule skipped - schedule unchanged")
            publishWidgetSnapshot()
            return lastRescheduleSummary ?? RescheduleSummary(
                finishedAt: Date(),
                scheduledCount: 0,
                failureCount: 0,
                skippedDuringAlerting: false
            )
        }

        return await performReschedule(force: shouldForce, fingerprint: fingerprint)
    }

    @discardableResult
    private func performReschedule(force: Bool, fingerprint: String? = nil) async -> RescheduleSummary {
        let result = await alarmScheduler.reschedule(
            events: events,
            snoozeSeconds: defaultSnooze.seconds,
            force: force
        )
        scheduleFailures = result.failures
        tooSoonWarnings = Set(result.skippedTooSoon.map(\.occurrenceID))
        let summary = RescheduleSummary(
            finishedAt: Date(),
            scheduledCount: result.scheduledCount,
            failureCount: result.failures.count,
            skippedDuringAlerting: result.skippedDuringAlerting
        )
        lastRescheduleSummary = summary
        if !ScreenshotMode.isEnabled {
            AlarmChangeNotifier.baseline = AlarmChangeNotifier.rings(for: events) + unverifiedRings
        }
        if !result.skippedDuringAlerting {
            let next = nextRing.map { " · next \(CalarmTheme.eventTimeString($0.fireDate))" } ?? ""
            ActivityLog.record(.resched, "\(result.scheduledCount) alarms · \(AlarmSoundPolicy.labelNow)\(next)")
        }
        for failure in result.failures {
            ActivityLog.record(.fail, "\(failure.eventTitle): \(failure.message)")
        }
        // A cancelled pass stopped partway: saving its fingerprint made the next one skip the
        // alarms it never reached.
        if !Task.isCancelled, !result.skippedDuringAlerting, result.failures.isEmpty {
            lastScheduledFingerprint = fingerprint ?? alarmScheduler.schedulingFingerprint(
                for: events,
                snoozeSeconds: defaultSnooze.seconds
            )
        }
        publishWidgetSnapshot()
        return summary
    }

    /// The Next alarm widget shows what the schedule's board shows: the same rings, with a
    /// pause's withheld rings already left out.
    private func publishWidgetSnapshot() {
        WidgetSnapshotPublisher.publish(rings: upcomingRings, pausedUntil: pausedUntil)
    }

    @discardableResult
    /// `armed`: the armed occurrences before this sync, from memory or, after a cold launch,
    /// from the stored baseline; `previousIDs`: every occurrence listed before it.
    private func carrySettingsAcrossIDChanges(
        armed: [EventContinuity.Occurrence],
        previousIDs: Set<String>,
        to current: inout [ScheduleEvent]
    ) -> [String: String] {
        let currentIDs = Set(current.map(\.id))
        let removed = armed
            .filter { !currentIDs.contains($0.id) && preferences.hasOverride(for: $0.id) }
        guard !removed.isEmpty else { return [:] }
        let unconfigured = current.filter { !preferences.hasOverride(for: $0.id) }
        let moves = EventContinuity.carriedSettings(
            removed: removed,
            added: unconfigured.filter { !previousIDs.contains($0.id) }.map(continuityOccurrence),
            unconfigured: unconfigured.map(continuityOccurrence),
            now: Date()
        )
        guard !moves.isEmpty else { return [:] }
        preferences.moveOverrides(moves)
        let targets = Set(moves.values)
        for index in current.indices where targets.contains(current[index].id) {
            current[index].alarmOffsets = preferences.effectiveAlarmOffsets(
                for: current[index].id,
                isDeclined: current[index].isDeclined,
                seriesID: current[index].seriesID
            )
        }
        ActivityLog.record(.sync, "kept settings of \(moves.count) moved event\(moves.count == 1 ? "" : "s")")
        return moves
    }

    private func continuityOccurrence(_ event: ScheduleEvent) -> EventContinuity.Occurrence {
        EventContinuity.Occurrence(id: event.id, title: event.title, startDate: event.startDate, endDate: event.endDate, seriesID: event.seriesID)
    }

    private func refreshEventsIdentityToken() {
        eventsIdentityToken = events.map(\.id).joined(separator: "|")
    }

    private func dayHeader(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }

        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: date)
    }

    private func requestAlarmAuthorizationIfNeeded() async {
        alarmAuthorization = AlarmManager.shared.authorizationState
        switch alarmAuthorization {
        case .notDetermined:
            if let state = try? await AlarmManager.shared.requestAuthorization() {
                alarmAuthorization = state
            }
        default:
            break
        }
    }

    private func startAuthorizationUpdatesObservation() {
        authorizationObservationTask?.cancel()
        authorizationObservationTask = Task {
            for await state in AlarmManager.shared.authorizationUpdates {
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    self.alarmAuthorization = state
                }
            }
        }
    }

    private func runMetadataMigrationIfNeeded() async {
        guard !CalarmPersistence.bool(forKey: CalarmPersistence.Key.occurrenceMetadataMigrationDone) else { return }
        if authorizationStatus == .fullAccess {
            lastScheduledFingerprint = nil
            await performReschedule(force: true)
        }
        CalarmPersistence.setBool(true, forKey: CalarmPersistence.Key.occurrenceMetadataMigrationDone)
    }

    private func googleEventID(from occurrenceID: String) -> String? {
        guard occurrenceID.hasPrefix("google.") else { return nil }
        let withoutPrefix = String(occurrenceID.dropFirst("google.".count))
        guard let separator = withoutPrefix.lastIndex(of: "_") else { return nil }
        return String(withoutPrefix[..<separator])
    }
}
