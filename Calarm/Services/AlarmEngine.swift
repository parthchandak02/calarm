//
//  AlarmEngine.swift
//  Calarm
//
//  Every scheduling decision CALarm makes about AlarmKit alarms, with AlarmKit itself behind
//  `AlarmControlling`. `AlarmScheduler` is the thin AlarmKit adapter the app uses; tests drive
//  this type with a fake controller, on macOS, without a Simulator or a device.
//

import Foundation

/// What CALarm reads from an AlarmKit `Alarm`, as plain values.
nonisolated struct AlarmSnapshot: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case scheduled
        case countdown
        case paused
        case alerting
        /// A state this build does not know (`@unknown default`).
        case other
    }

    let id: UUID
    var state: State
    /// The `.fixed` schedule date, if the alarm has one.
    var fixedDate: Date?
    var preAlert: TimeInterval?
    var postAlert: TimeInterval?

    init(id: UUID, state: State, fixedDate: Date? = nil, preAlert: TimeInterval? = nil, postAlert: TimeInterval? = nil) {
        self.id = id
        self.state = state
        self.fixedDate = fixedDate
        self.preAlert = preAlert
        self.postAlert = postAlert
    }

    var isAlerting: Bool { state == .alerting }
    var isCountingDown: Bool { state == .countdown || state == .paused }
}

/// Everything needed to build one AlarmKit alarm. `AlarmScheduler` turns it into an
/// `AlarmManager.AlarmConfiguration`.
nonisolated struct AlarmRequest: Equatable, Sendable {
    enum Tint: Equatable, Sendable {
        /// The theme accent, from `CalarmPersistence.Key.themeAccent`.
        case accent
        /// The event's calendar color, as `#RRGGBB`.
        case calendar(hex: String)
    }

    let id: UUID
    let title: String
    let offsetLabel: String?
    let eventID: String
    let accentRawValue: String?
    let eventStartTimestamp: TimeInterval?
    let eventEndTimestamp: TimeInterval?
    /// Countdown and paused presentations (a Live Activity), or the alert alone.
    let showsCountdown: Bool
    /// `.fixed(date)`, or nil for a countdown that starts now.
    let fixedDate: Date?
    let preAlert: TimeInterval?
    let postAlert: TimeInterval
    let vibrates: Bool
    /// Played unless `vibrates`, which always uses the silent file.
    var sound: AlarmSound = .system
    let tint: Tint
}

/// The AlarmKit calls CALarm makes. `AlarmScheduler.Controller` is the real one.
@MainActor
protocol AlarmControlling: AnyObject {
    func alarms() throws -> [AlarmSnapshot]
    func schedule(_ request: AlarmRequest) async throws
    func cancel(id: UUID) throws
    func stop(id: UUID) throws
    func countdown(id: UUID) throws
}

@MainActor
final class AlarmEngine {
    struct RescheduleResult {
        let scheduledCount: Int
        let failures: [ScheduleFailure]
        let skippedDuringAlerting: Bool
        let skippedTooSoon: [(occurrenceID: String, title: String, offset: AlarmOffsetOption)]
    }

    struct DesiredInstance {
        let event: ScheduleEvent
        let alarm: ScheduledAlarm
        let fireDate: Date
        let title: String
        let plan: LiveActivityPlan
        let alarmID: UUID
        let vibrates: Bool
        var sound: AlarmSound = .system

        /// Title plus sound: what AlarmKit will not report back, so `needsReschedule` compares
        /// the stored copy.
        var signature: String { "\(title)|\(AlarmSoundPolicy.signatureSuffix(vibrates: vibrates, sound: sound))" }

        var withLiveActivity: Bool { plan.showsLiveActivity }
        var occurrenceID: String { event.id }
        var offset: AlarmOffsetOption { alarm.offset }
    }

    nonisolated struct ArmedAlarm: Equatable {
        let fireDate: Date?
        let title: String
        let vibrates: Bool?
    }

    let controller: AlarmControlling
    private let clock: () -> Date

    init(controller: AlarmControlling, now: @escaping () -> Date = Date.init) {
        self.controller = controller
        self.clock = now
    }

    private var now: Date { clock() }

    // MARK: - Reschedule

    func reschedule(events: [ScheduleEvent], snoozeSeconds: TimeInterval, force: Bool = false) async -> RescheduleResult {
        let cleaned = await reconcileAlarmLifecycle(events: events)

        if !force, hasAlertingAlarms() {
            SchedulerLog.warning("reschedule skipped - alarm alerting (cleaned=\(cleaned))")
            return RescheduleResult(scheduledCount: 0, failures: [], skippedDuringAlerting: true, skippedTooSoon: [])
        }

        var failures: [ScheduleFailure] = []
        var skippedTooSoon: [(occurrenceID: String, title: String, offset: AlarmOffsetOption)] = []
        var scheduledCount = 0

        let desired = buildDesiredInstances(from: events)
        let currentAlarms: [AlarmSnapshot]
        do {
            currentAlarms = try controller.alarms()
            // AlarmKit deletes spent alarms silently, so their stored state goes with them here.
            // Only on a successful read: `alarms` throwing looks like "nothing scheduled", and
            // pruning then wiped every stored ring time.
            Self.pruneStoredState(keeping: Set(currentAlarms.map(\.id)))
        } catch {
            // Scheduling blind would cancel and recreate every alarm, ringing ones included.
            // Existing alarms stay armed; the failure keeps the fingerprint unsaved so the
            // next trigger retries.
            SchedulerLog.warning("alarms read failed: \(error.localizedDescription)")
            return RescheduleResult(
                scheduledCount: 0,
                failures: [ScheduleFailure(
                    occurrenceID: "",
                    eventTitle: "Alarms",
                    offsetTitle: "",
                    message: "Could not read scheduled alarms: \(error.localizedDescription)"
                )],
                skippedDuringAlerting: false,
                skippedTooSoon: []
            )
        }

        for instance in desired {
            guard !Task.isCancelled else { break }
            let existing = currentAlarms.first { $0.id == instance.alarmID }
            if !force, let existing, !needsReschedule(existing: existing, instance: instance, snoozeSeconds: snoozeSeconds) {
                continue
            }
            if let existing, existing.isAlerting { continue }
            // Before the cancel: a forced reschedule under a second out otherwise cancelled an
            // alarm it could not replace.
            guard instance.fireDate.timeIntervalSince(now) > 1 else {
                skippedTooSoon.append((instance.occurrenceID, instance.event.title, instance.offset))
                continue
            }

            let cancelled = cancel(alarmID: instance.alarmID, occurrenceID: instance.occurrenceID)
            if !cancelled, existing != nil {
                failures.append(ScheduleFailure(
                    occurrenceID: instance.occurrenceID,
                    eventTitle: instance.event.title,
                    offsetTitle: instance.offset.title,
                    message: "Cancel failed before reschedule"
                ))
                continue
            }

            let outcome = await schedule(instance, snoozeSeconds: snoozeSeconds)
            switch outcome {
            case .scheduled:
                scheduledCount += 1
            case .tooSoon:
                skippedTooSoon.append((instance.occurrenceID, instance.event.title, instance.offset))
            case .failed(let message):
                failures.append(ScheduleFailure(
                    occurrenceID: instance.occurrenceID,
                    eventTitle: instance.event.title,
                    offsetTitle: instance.offset.title,
                    message: message
                ))
            }
        }

        if !Task.isCancelled {
            await reconcileReRings(desired: desired, snoozeSeconds: snoozeSeconds, ringsFailed: !failures.isEmpty)
        }

        let duplicates = await reconcileOrphanAlarms(events: events)
        SchedulerLog.info("reschedule complete scheduled=\(scheduledCount) cleaned=\(cleaned + duplicates) failures=\(failures.count)")
        return RescheduleResult(
            scheduledCount: scheduledCount,
            failures: failures,
            skippedDuringAlerting: false,
            skippedTooSoon: skippedTooSoon
        )
    }

    // MARK: - Cancel

    func cancelRemoved(eventIDs: Set<String>) async {
        guard !eventIDs.isEmpty else { return }
        let live = (try? controller.alarms()) ?? []
        // Not cancellable: by now `events` no longer lists these IDs, so a skipped cancel
        // leaves an orphan that rings next to its replacement.
        for eventID in eventIDs {
            for offset in AlarmOffsetOption.schedulableOffsets {
                let id = stableAlarmID(for: eventID, offset: offset)
                if let alarm = live.first(where: { $0.id == id }),
                   AlarmSchedulingHelpers.survivesEventRemoval(isAlerting: alarm.isAlerting, holdUntil: holdUntil(for: alarm), now: now) {
                    SchedulerLog.info("kept ringing or snoozed alarm of removed event \(eventID)")
                    continue
                }
                await cancel(occurrenceID: eventID, offset: offset)
            }
        }
    }

    @discardableResult
    func cancel(occurrenceID: String, offset: AlarmOffsetOption) async -> Bool {
        let id = stableAlarmID(for: occurrenceID, offset: offset)
        // Earlier builds armed a ringing fallback behind each vibrating alarm.
        try? controller.cancel(id: AlarmSchedulingHelpers.fallbackAlarmID(for: id))
        cancelReRing(behind: id, onlyIfRingUpcoming: true)
        return cancel(alarmID: id, occurrenceID: occurrenceID)
    }

    @discardableResult
    private func cancel(alarmID id: UUID, occurrenceID: String) -> Bool {
        do {
            try controller.cancel(id: id)
            Self.clearStoredState(for: id)
            AlarmJournalStore.record(.cancelled, alarmID: id.uuidString, occurrenceID: occurrenceID)
            return true
        } catch {
            SchedulerLog.warning("cancel failed \(occurrenceID) \(id): \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Test alarm

    /// Seconds from tap to ring for the test alarm under `lead`: a window alarm is `.fixed`
    /// eight seconds out with an eight second pre-alert, so on device it rings at 16s.
    nonisolated static func testAlarmExpectedRing(lead: LiveActivityLead) -> TimeInterval {
        lead == .always ? testPreAlert : 2 * testPreAlert
    }

    nonisolated static let testPreAlert: TimeInterval = 8

    func scheduleTestAlarm(snoozeSeconds: TimeInterval, lead: LiveActivityLead) async -> String? {
        let testPreAlert = Self.testPreAlert
        let scheduledAt = now
        let usesWindow = lead != .always
        let fireDate = scheduledAt.addingTimeInterval(Self.testAlarmExpectedRing(lead: lead))
        let testID = "\(AlarmJournalReconciler.testOccurrencePrefix)\(Int(fireDate.timeIntervalSince1970))"
        let alarmID = AlarmSchedulingHelpers.stableAlarmID(occurrenceID: testID, offsetRawValue: "test")
        let idString = alarmID.uuidString

        // Scheduled the way real alarms are under `lead`, so it exercises the shipping path:
        // countdown mode for Always, else a window `.fixed` at +8s with an 8s pre-alert.
        // On 2026-09-24 the device showed that pair counting down from the fixed date
        // ("Late · 16s"), which the window scheduling now relies on.
        let request = AlarmRequest(
            id: alarmID,
            title: "CALarm Test",
            offsetLabel: "Test",
            eventID: testID,
            accentRawValue: nil,
            eventStartTimestamp: nil,
            eventEndTimestamp: nil,
            showsCountdown: true,
            fixedDate: usesWindow ? scheduledAt.addingTimeInterval(testPreAlert) : nil,
            preAlert: testPreAlert,
            postAlert: snoozeSeconds,
            vibrates: AlarmSoundPolicy.vibratesNow,
            sound: AlarmSoundPolicy.soundNow,
            tint: .accent
        )
        do {
            try await controller.schedule(request)
            // Without a stored target the orphan reconciler sees a dateless countdown and
            // cancels it before it rings.
            Self.setCountdownTarget(fireDate, for: alarmID)
            AlarmJournalStore.record(.scheduled, alarmID: idString, occurrenceID: testID, intendedFire: fireDate)
            AlarmJournalStore.recordTestProbe(
                alarmID: idString,
                scheduledAt: scheduledAt,
                preAlert: testPreAlert,
                expectedRing: Self.testAlarmExpectedRing(lead: lead)
            )
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: - State queries

    func hasAlertingAlarms() -> Bool {
        guard let alarms = try? controller.alarms() else { return false }
        return alarms.contains(where: \.isAlerting)
    }

    // MARK: - Reconcile

    /// Always-safe cleanup: stale countdowns, expired events, orphans, and undesired alarms.
    @discardableResult
    func reconcileAlarmLifecycle(events: [ScheduleEvent]) async -> Int {
        let orphans = await reconcileOrphanAlarms(events: events)
        let stale = await reconcileStaleAlarms(events: events)
        let undesired = await cancelUndesiredAlarms(events: events)
        let fallbacks = cancelLegacyFallbacks()
        let reRings = reconcileSpentReRings()
        return orphans + stale + undesired + fallbacks + reRings
    }

    /// Cancels every ringing fallback an earlier build armed behind a vibrating alarm, including
    /// those of events no longer listed, which `alarmEventLookup` cannot reach. Candidates are
    /// every alarm ID this app still knows of: in AlarmKit, in stored state, in the journal.
    @discardableResult
    func cancelLegacyFallbacks() -> Int {
        guard let alarms = try? controller.alarms(), !alarms.isEmpty else { return 0 }
        let current = Set(alarms.map(\.id))
        var candidates = current
        for key in [CalarmPersistence.Key.countdownTargets, CalarmPersistence.Key.snoozedUntil] {
            candidates.formUnion(Self.storedDates(key).keys.compactMap(UUID.init(uuidString:)))
        }
        candidates.formUnion(Self.titles().keys.compactMap(UUID.init(uuidString:)))
        candidates.formUnion(AlarmJournalStore.load().compactMap { UUID(uuidString: $0.alarmID) })

        var cancelled = 0
        for id in candidates {
            let fallbackID = AlarmSchedulingHelpers.fallbackAlarmID(for: id)
            guard current.contains(fallbackID), let alarm = alarms.first(where: { $0.id == fallbackID }) else { continue }
            if terminate(alarm) {
                cancelled += 1
                SchedulerLog.info("cancelled legacy fallback \(fallbackID)")
            }
        }
        return cancelled
    }

    /// Cancel orphaned AlarmKit alarms (dropped events, ID migrations) once stale, or earlier
    /// when a managed alarm already rings at the same moment. Other future orphans are kept.
    @discardableResult
    func reconcileOrphanAlarms(events: [ScheduleEvent]) async -> Int {
        let lookup = alarmEventLookup(for: events)
        let currentAlarms = (try? controller.alarms()) ?? []
        // Only alarms that will actually ring stand in for an orphan, not ones about to be
        // cancelled as undesired.
        let primaryIDs = Set(buildDesiredInstances(from: events).map(\.alarmID))
        let managedFireDates = currentAlarms.filter { primaryIDs.contains($0.id) }.compactMap(Self.intendedFireDate(for:))
        // Re-ring backups have no event of their own; `reconcileReRings` and
        // `reconcileSpentReRings` own them.
        let backups = Self.reRingRecords()
        var terminated = 0

        for alarm in currentAlarms {
            guard !Task.isCancelled else { break }
            guard lookup[alarm.id] == nil, backups[alarm.id.uuidString] == nil else { continue }

            if let fireDate = Self.intendedFireDate(for: alarm) {
                // A future orphan is kept so a meeting briefly missing from a fetch still
                // rings, unless a managed alarm already rings at the same moment. A snooze in
                // progress is never a duplicate: nothing else will ring for it.
                let duplicate = !isSnoozeHold(alarm, fireDate: fireDate)
                    && AlarmSchedulingHelpers.isDuplicateFire(fireDate, of: managedFireDates)
                guard duplicate || isPastHold(alarm: alarm, fireDate: fireDate, holdUntil: holdUntil(for: alarm)) else { continue }
            } else if !alarm.isAlerting, alarm.state == .scheduled {
                continue
            }

            if terminate(alarm) {
                terminated += 1
                SchedulerLog.info("terminated orphan alarm \(alarm.id)")
            }
        }

        return terminated
    }

    /// Cancel AlarmKit alarms whose fixed fire time has passed. Ends stale Live Activities.
    @discardableResult
    func reconcileStaleAlarms(events: [ScheduleEvent]) async -> Int {
        let lookup = alarmEventLookup(for: events)
        let currentAlarms = (try? controller.alarms()) ?? []
        var terminated = 0

        for alarm in currentAlarms where lookup[alarm.id] != nil {
            guard !Task.isCancelled else { break }
            guard let fireDate = Self.intendedFireDate(for: alarm) else { continue }
            let event = lookup[alarm.id]
            guard shouldTerminateStale(alarm: alarm, event: event, fireDate: fireDate) else { continue }

            if terminate(alarm) {
                terminated += 1
                SchedulerLog.info("terminated stale alarm \(alarm.id) fire=\(fireDate)")
            }
        }

        return terminated
    }

    /// Cancel alarms no longer in the desired schedule (including ended events).
    @discardableResult
    func cancelUndesiredAlarms(events: [ScheduleEvent]) async -> Int {
        let desiredIDs = Set(buildDesiredInstances(from: events).map(\.alarmID))
        let lookup = alarmEventLookup(for: events)
        let fallbackIDs = legacyFallbackIDs(for: events)
        let currentAlarms = (try? controller.alarms()) ?? []
        var terminated = 0

        for alarm in currentAlarms {
            guard !Task.isCancelled else { break }
            guard let event = lookup[alarm.id] else { continue }
            guard !desiredIDs.contains(alarm.id) else { continue }
            // Upcoming alarms only are desired, so a snoozed or ringing one is never in the
            // set. Terminating it here killed every snooze, in ring mode too. A legacy
            // fallback is a second ring and always goes.
            if !fallbackIDs.contains(alarm.id),
               let holdUntil = holdUntil(for: alarm),
               !AlarmSchedulingHelpers.shouldEndWithEvent(endDate: event.endDate, holdUntil: holdUntil, now: now),
               now < holdUntil {
                continue
            }

            if terminate(alarm) {
                terminated += 1
                SchedulerLog.info("terminated undesired alarm \(alarm.id)")
            }
        }

        return terminated
    }

    // MARK: - Fingerprint and desired schedule

    func schedulingFingerprint(for events: [ScheduleEvent], snoozeSeconds: TimeInterval) -> String {
        let desired = buildDesiredInstances(from: events)
        let nextKey = desired.first(where: \.withLiveActivity).map {
            AlarmSchedulingHelpers.liveActivityKey(occurrenceID: $0.occurrenceID, offsetRawValue: $0.offset.rawValue)
        }
        let rows = desired.map {
            ("\($0.occurrenceID)|\($0.title)", $0.offset.rawValue, $0.fireDate)
        }
        let accentRaw = CalarmPersistence.string(forKey: CalarmPersistence.Key.themeAccent) ?? CalarmAccent.amber.rawValue
        let liveActivityEvent = desired.first(where: \.withLiveActivity)?.event
        return AlarmSchedulingHelpers.schedulingFingerprint(
            instances: rows,
            nextLiveActivityKey: nextKey,
            snoozeRawValue: "\(Int(snoozeSeconds))|\(AlarmSoundPolicy.signatureSuffixNow)|rering:\(ReRingOption.persisted.rawValue)",
            accentRawValue: accentRaw,
            liveActivityTintKey: liveActivityTintKey(for: liveActivityEvent, accentRaw: accentRaw),
            liveActivityLeadMinutes: LiveActivityLead.persisted.rawValue
        )
    }

    private func liveActivityTintKey(for event: ScheduleEvent?, accentRaw: String) -> String {
        guard CalarmPersistence.bool(forKey: CalarmPersistence.Key.useCalendarColorInLiveActivity),
              let hex = event?.calendarColorHex else {
            return "accent:\(accentRaw)"
        }
        return "cal:\(hex)"
    }

    private enum ScheduleOutcome {
        case scheduled
        case tooSoon
        case failed(String)
    }

    func buildDesiredInstances(from events: [ScheduleEvent]) -> [DesiredInstance] {
        Self.desiredInstances(
            events: events,
            vibrates: AlarmSoundPolicy.vibratesNow,
            sound: AlarmSoundPolicy.soundNow,
            lead: LiveActivityLead.persisted,
            rangFireDates: Self.storedDateMap(CalarmPersistence.Key.rangFireDates),
            pausedUntil: AlarmPause.persistedUntil,
            now: now
        )
    }

    /// One instance per upcoming alarm minute: exactly one ring per chosen offset, vibrating
    /// or not. An alarm ID that already rang for its fire date is left out, and so is a ring
    /// that falls inside a pause.
    static func desiredInstances(
        events: [ScheduleEvent],
        vibrates: Bool,
        sound: AlarmSound = .system,
        lead: LiveActivityLead,
        rangFireDates: [UUID: Date],
        pausedUntil: Date? = nil,
        now: Date
    ) -> [DesiredInstance] {
        let sources = events.flatMap { event in
            event.alarmOffsets
                .map { ScheduledAlarm(offset: $0, fireDate: $0.fireDate(for: event.startDate)) }
                .filter { $0.fireDate > now }
                .filter { !AlarmPause.withholds(fireDate: $0.fireDate, pausedUntil: pausedUntil, now: now) }
                .map { (event: event, alarm: $0) }
        }
        let sourceByKey = Dictionary(
            sources.map {
                (AlarmSchedulingHelpers.liveActivityKey(occurrenceID: $0.event.id, offsetRawValue: $0.alarm.offset.rawValue), $0)
            },
            uniquingKeysWith: { first, _ in first }
        )

        let groups = AlarmGrouping.groups(sources.map {
            AlarmGrouping.Member(
                occurrenceID: $0.event.id,
                offsetRawValue: $0.alarm.offset.rawValue,
                fireDate: $0.alarm.fireDate,
                title: $0.event.title,
                startDate: $0.event.startDate,
                isBusyOnly: $0.event.isBusyOnly
            )
        })

        let upcoming: [(group: AlarmGrouping.Group, source: (event: ScheduleEvent, alarm: ScheduledAlarm), alarmID: UUID)] = groups.compactMap { group in
            let key = AlarmSchedulingHelpers.liveActivityKey(
                occurrenceID: group.primary.occurrenceID,
                offsetRawValue: group.primary.offsetRawValue
            )
            guard let source = sourceByKey[key] else { return nil }
            let alarmID = AlarmSchedulingHelpers.stableAlarmID(
                occurrenceID: source.event.id,
                offsetRawValue: source.alarm.offset.rawValue
            )
            guard !AlarmSchedulingHelpers.alreadyRang(fireDate: group.fireDate, rangFireDate: rangFireDates[alarmID]) else { return nil }
            return (group, source, alarmID)
        }

        let plans = LiveActivityWindow.plans(fireDates: upcoming.map(\.group.fireDate), lead: lead, now: now)
        return zip(upcoming, plans).map { anchor, plan in
            DesiredInstance(
                event: anchor.source.event,
                alarm: anchor.source.alarm,
                fireDate: anchor.group.fireDate,
                title: anchor.group.title,
                plan: plan,
                alarmID: anchor.alarmID,
                vibrates: vibrates,
                sound: sound
            )
        }
    }

    // MARK: - Decisions

    /// Ringing fallbacks earlier builds could have armed for these events.
    private func legacyFallbackIDs(for events: [ScheduleEvent]) -> Set<UUID> {
        Set(managedAlarmIDs(for: events).map(AlarmSchedulingHelpers.fallbackAlarmID(for:)))
    }

    /// Until when a snoozed or ringing alarm is still live, or nil for any other state.
    func holdUntil(for alarm: AlarmSnapshot) -> Date? {
        guard let fireDate = Self.intendedFireDate(for: alarm) else { return nil }
        let snoozedUntil = Self.storedDate(CalarmPersistence.Key.snoozedUntil, for: alarm.id)
        switch alarm.state {
        case .countdown, .paused:
            guard snoozedUntil != nil || fireDate <= now else { return nil }
            return AlarmSchedulingHelpers.snoozeHoldDeadline(fireDate: fireDate, snoozedUntil: snoozedUntil, snoozeSeconds: Self.storedSnoozeSeconds)
        case .alerting:
            return AlarmSchedulingHelpers.alertingDeadline(fireDate: fireDate, snoozedUntil: snoozedUntil, snoozeSeconds: Self.storedSnoozeSeconds)
        case .scheduled, .other:
            return nil
        }
    }

    private func managedAlarmIDs(for events: [ScheduleEvent]) -> Set<UUID> {
        var ids = Set<UUID>()
        for event in events {
            for offset in AlarmOffsetOption.schedulableOffsets {
                ids.insert(stableAlarmID(for: event.id, offset: offset))
            }
        }
        return ids
    }

    func needsReschedule(existing: AlarmSnapshot, instance: DesiredInstance, snoozeSeconds: TimeInterval) -> Bool {
        if existing.isAlerting { return false }

        guard LiveActivityWindow.existingSatisfies(
            plan: instance.plan,
            fireDate: instance.fireDate,
            existingFixedDate: existing.fixedDate,
            existingPreAlert: existing.preAlert,
            storedTarget: Self.countdownTarget(for: existing.id),
            now: now
        ) else { return true }

        if Self.title(for: existing.id) != instance.signature { return true }

        let postAlert = existing.postAlert ?? 0
        if abs(postAlert - snoozeSeconds) > 0.5 { return true }

        return false
    }

    private func shouldTerminateStale(alarm: AlarmSnapshot, event: ScheduleEvent?, fireDate: Date) -> Bool {
        let holdUntil = holdUntil(for: alarm)
        if let event, AlarmSchedulingHelpers.shouldEndWithEvent(endDate: event.endDate, holdUntil: holdUntil, now: now) {
            return true
        }
        return isPastHold(alarm: alarm, fireDate: fireDate, holdUntil: holdUntil)
    }

    /// Stuck countdowns go once their snooze hold ends — not at `event.endDate`, which kept a
    /// missed alarm alive for hours on a long meeting block (PR #10 regression).
    private func isPastHold(alarm: AlarmSnapshot, fireDate: Date, holdUntil: Date?) -> Bool {
        switch alarm.state {
        case .countdown, .paused, .alerting:
            guard let holdUntil else { return false }
            return now >= holdUntil
        case .scheduled, .other:
            return AlarmSchedulingHelpers.isStaleAlarm(fireDate: fireDate, now: now)
        }
    }

    @discardableResult
    private func terminate(_ alarm: AlarmSnapshot) -> Bool {
        if alarm.isAlerting {
            do {
                try controller.stop(id: alarm.id)
            } catch {
                SchedulerLog.warning("stop failed \(alarm.id): \(error.localizedDescription)")
            }
        }
        do {
            try controller.cancel(id: alarm.id)
            Self.clearStoredState(for: alarm.id)
            // A disarm lands here via `cancelUndesiredAlarms`; unrecorded, it read as missed.
            AlarmJournalStore.record(.cancelled, alarmID: alarm.id.uuidString)
            return true
        } catch {
            SchedulerLog.warning("cancel failed \(alarm.id): \(error.localizedDescription)")
            return false
        }
    }

    private func alarmEventLookup(for events: [ScheduleEvent]) -> [UUID: ScheduleEvent] {
        var lookup: [UUID: ScheduleEvent] = [:]
        for event in events {
            for offset in AlarmOffsetOption.schedulableOffsets {
                let id = stableAlarmID(for: event.id, offset: offset)
                lookup[id] = event
                lookup[AlarmSchedulingHelpers.fallbackAlarmID(for: id)] = event
            }
        }
        return lookup
    }

    /// When the alarm rings. The stored target wins over the fixed date: a window alarm's
    /// fixed date is when its card appears, minutes before it rings, and a countdown-mode
    /// alarm has no date at all.
    static func intendedFireDate(for alarm: AlarmSnapshot) -> Date? {
        LiveActivityWindow.resolvedFireDate(
            fixedDate: alarm.fixedDate,
            preAlert: alarm.preAlert,
            storedTarget: countdownTarget(for: alarm.id)
        )
    }

    private func isSnoozeHold(_ alarm: AlarmSnapshot, fireDate: Date?) -> Bool {
        AlarmSchedulingHelpers.isSnoozeHold(
            isCountingDown: alarm.isCountingDown,
            fireDate: fireDate,
            snoozedUntil: Self.storedDate(CalarmPersistence.Key.snoozedUntil, for: alarm.id),
            snoozeSeconds: Self.storedSnoozeSeconds
        )
    }

    // MARK: - Stop and snooze

    /// What the Snooze button does, in order. The snooze length is stored before AlarmKit's
    /// countdown starts: that state change wakes the app's reconciler, which must already
    /// see how long this snooze runs. Returns the title for the activity log.
    @discardableResult
    func snooze(id: UUID) -> String {
        AlarmJournalStore.record(.snoozed, alarmID: id.uuidString)
        cancelLegacyFallback(for: id)
        cancelReRing(behind: id)
        recordRang(id: id)
        recordSnooze(id: id)
        let title = Self.displayTitle(for: id)
        try? controller.countdown(id: id)
        ActivityLog.record(.snoozed, title)
        return title
    }

    /// What the Dismiss button does. Returns the title for the activity log.
    @discardableResult
    func stop(id: UUID) -> String {
        AlarmJournalStore.record(.stopped, alarmID: id.uuidString)
        cancelLegacyFallback(for: id)
        cancelReRing(behind: id)
        recordRang(id: id)
        Self.clearSnooze(id: id)
        let title = Self.displayTitle(for: id)
        try? controller.stop(id: id)
        ActivityLog.record(.dismissed, title)
        return title
    }

    /// Earlier builds armed a ringing fallback behind each vibrating alarm. Cancelled so a
    /// fallback armed before the update cannot ring after a dismiss or snooze.
    private func cancelLegacyFallback(for id: UUID) {
        try? controller.cancel(id: AlarmSchedulingHelpers.fallbackAlarmID(for: id))
    }

    /// Called before a snooze, so cleanup holds the snooze until it actually ends rather than
    /// a fixed time after the first ring. Uses the alarm's own snooze length: the setting may
    /// have changed since it was scheduled (a ringing alarm is never rescheduled), and a short
    /// hold cancelled the snooze.
    func recordSnooze(id: UUID) {
        let alarm = (try? controller.alarms())?.first { $0.id == id }
        let seconds = alarm?.postAlert ?? Self.storedSnoozeSeconds
        Self.setStoredDate(now.addingTimeInterval(seconds), for: id, key: CalarmPersistence.Key.snoozedUntil)
    }

    static func clearSnooze(id: UUID) {
        setStoredDate(nil, for: id, key: CalarmPersistence.Key.snoozedUntil)
    }

    /// Remembers the fire date an alarm rang for. Kept after AlarmKit deletes the alarm; that
    /// is the point. Entries expire a day after their fire date.
    static func recordRang(_ alarm: AlarmSnapshot, now: Date = Date()) {
        guard let fireDate = intendedFireDate(for: alarm) else { return }
        let all = storedDates(CalarmPersistence.Key.rangFireDates)
        guard all[alarm.id.uuidString] != fireDate.timeIntervalSince1970 else { return }
        var dates = all.filter { $0.value > now.timeIntervalSince1970 - 86_400 }
        dates[alarm.id.uuidString] = fireDate.timeIntervalSince1970
        saveStoredDates(dates, key: CalarmPersistence.Key.rangFireDates)
    }

    func recordRang(id: UUID) {
        guard let alarm = (try? controller.alarms())?.first(where: { $0.id == id }) else { return }
        Self.recordRang(alarm, now: now)
    }

    // MARK: - Armed alarms (Status page)

    /// Every alarm AlarmKit holds, soonest first, with the sound it was scheduled with. The
    /// sound is fixed when an alarm is scheduled, so this is what will actually play.
    func armedAlarms() -> [ArmedAlarm] {
        let alarms = (try? controller.alarms()) ?? []
        return alarms.map { alarm in
            ArmedAlarm(
                fireDate: Self.intendedFireDate(for: alarm),
                title: Self.isReRingBackup(alarm.id) ? "\(Self.displayTitle(for: alarm.id)) · again" : Self.displayTitle(for: alarm.id),
                vibrates: AlarmSoundPolicy.vibrates(signature: Self.title(for: alarm.id))
            )
        }
        .sorted { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
    }

    /// The event title an alarm was scheduled with, for the activity log. The stored value
    /// is a signature, `title|ring`, `title|ring:<id>` or `title|vibrate`.
    static func displayTitle(for id: UUID) -> String {
        guard let signature = title(for: id), let bar = signature.lastIndex(of: "|") else { return "Alarm" }
        return String(signature[..<bar])
    }

    // MARK: - Stored state

    static func storedDates(_ key: String) -> [String: TimeInterval] {
        CalarmPersistence.decode([String: TimeInterval].self, forKey: key) ?? [:]
    }

    private static func storedDateMap(_ key: String) -> [UUID: Date] {
        var map: [UUID: Date] = [:]
        for (key, value) in storedDates(key) {
            if let id = UUID(uuidString: key) { map[id] = Date(timeIntervalSince1970: value) }
        }
        return map
    }

    static func storedDate(_ key: String, for id: UUID) -> Date? {
        storedDates(key)[id.uuidString].map(Date.init(timeIntervalSince1970:))
    }

    private static func setStoredDate(_ date: Date?, for id: UUID, key: String) {
        var dates = storedDates(key)
        guard dates[id.uuidString] != date?.timeIntervalSince1970 else { return }
        dates[id.uuidString] = date?.timeIntervalSince1970
        saveStoredDates(dates, key: key)
    }

    private static func saveStoredDates(_ dates: [String: TimeInterval], key: String) {
        if dates.isEmpty {
            CalarmPersistence.remove(forKey: key)
        } else {
            CalarmPersistence.encode(dates, forKey: key)
        }
    }

    static func countdownTarget(for id: UUID) -> Date? {
        storedDate(CalarmPersistence.Key.countdownTargets, for: id)
    }

    private static func setCountdownTarget(_ date: Date?, for id: UUID) {
        setStoredDate(date, for: id, key: CalarmPersistence.Key.countdownTargets)
    }

    private static func clearStoredState(for id: UUID) {
        setCountdownTarget(nil, for: id)
        setTitle(nil, for: id)
        clearSnooze(id: id)
        setReRingRecord(nil, for: id)
    }

    private static func titles() -> [String: String] {
        CalarmPersistence.decode([String: String].self, forKey: CalarmPersistence.Key.alarmTitles) ?? [:]
    }

    static func title(for id: UUID) -> String? {
        titles()[id.uuidString]
    }

    private static func setTitle(_ title: String?, for id: UUID) {
        var all = titles()
        guard all[id.uuidString] != title else { return }
        all[id.uuidString] = title
        saveTitles(all)
    }

    private static func pruneTitles(keeping ids: Set<UUID>) {
        let all = titles()
        let kept = all.filter { key, _ in UUID(uuidString: key).map(ids.contains) ?? false }
        guard kept.count != all.count else { return }
        saveTitles(kept)
    }

    private static func saveTitles(_ titles: [String: String]) {
        if titles.isEmpty {
            CalarmPersistence.remove(forKey: CalarmPersistence.Key.alarmTitles)
        } else {
            CalarmPersistence.encode(titles, forKey: CalarmPersistence.Key.alarmTitles)
        }
    }

    private static func pruneStoredState(keeping ids: Set<UUID>) {
        pruneTitles(keeping: ids)
        let records = reRingRecords()
        let keptRecords = records.filter { key, _ in UUID(uuidString: key).map(ids.contains) ?? false }
        if keptRecords.count != records.count { saveReRingRecords(keptRecords) }
        for key in [CalarmPersistence.Key.countdownTargets, CalarmPersistence.Key.snoozedUntil] {
            let dates = storedDates(key)
            let kept = dates.filter { key, _ in UUID(uuidString: key).map(ids.contains) ?? false }
            if kept.count != dates.count { saveStoredDates(kept, key: key) }
        }
    }

    static var storedSnoozeSeconds: TimeInterval {
        let minutes = CalarmPersistence.objectExists(forKey: CalarmPersistence.Key.defaultSnoozeMinutes)
            ? CalarmPersistence.integer(forKey: CalarmPersistence.Key.defaultSnoozeMinutes)
            : SnoozeDurationOption.fiveMinutes.rawValue
        return TimeInterval(minutes * 60)
    }

    // MARK: - Re-ring backups

    /// Settings → Alarms → Ring again if unanswered. AlarmKit never tells the app that a ring
    /// went unanswered, so each of the soonest rings gets a backup alarm armed now, which the
    /// Stop and Snooze intents cancel (`cancelReRing(behind:)`). Runs after every ring is armed,
    /// so a backup can be refused for want of a slot but never takes one from a ring.
    private func reconcileReRings(desired: [DesiredInstance], snoozeSeconds: TimeInterval, ringsFailed: Bool) async {
        guard let alarms = try? controller.alarms() else { return }
        var records = Self.reRingRecords()
        // A refused ring may be AlarmKit's undocumented alarm limit: give back every slot a
        // backup holds for a ring still to come, so the next pass arms the rings first.
        let option = ringsFailed ? ReRingOption.off : ReRingOption.persisted
        let plan = ReRingPolicy.plan(rings: desired.map { (id: $0.alarmID, fireDate: $0.fireDate) }, option: option)
        let planned = Set(plan.map(\.backupID))
        let instances = Dictionary(desired.map { ($0.alarmID, $0) }, uniquingKeysWith: { first, _ in first })
        let rang = Self.storedDateMap(CalarmPersistence.Key.rangFireDates)

        for (key, record) in records {
            guard let id = UUID(uuidString: key), !planned.contains(id) else { continue }
            let primaryFire = Date(timeIntervalSince1970: record.primaryFire)
            let primaryRang = UUID(uuidString: record.primaryID).map {
                AlarmSchedulingHelpers.alreadyRang(fireDate: primaryFire, rangFireDate: rang[$0])
            } ?? false
            guard !ReRingPolicy.keepsUnplanned(primaryFireDate: primaryFire, primaryRang: primaryRang, now: now) else { continue }
            if let alarm = alarms.first(where: { $0.id == id }) {
                guard !alarm.isAlerting else { continue }
                do {
                    try controller.cancel(id: id)
                } catch {
                    SchedulerLog.warning("re-ring cancel failed \(id): \(error.localizedDescription)")
                    continue
                }
            }
            records[key] = nil
            Self.setTitle(nil, for: id)
            AlarmJournalStore.record(.cancelled, alarmID: key)
        }

        for backup in plan {
            guard !Task.isCancelled else { break }
            guard let instance = instances[backup.primaryID] else { continue }
            let key = backup.backupID.uuidString
            let existing = alarms.first { $0.id == backup.backupID }
            if let existing, let record = records[key],
               abs(record.fire - backup.fireDate.timeIntervalSince1970) <= 0.5,
               Self.title(for: backup.backupID) == instance.signature,
               abs((existing.postAlert ?? 0) - snoozeSeconds) <= 0.5 {
                continue
            }
            if existing?.isAlerting == true { continue }
            guard backup.fireDate.timeIntervalSince(now) > 1 else { continue }
            if existing != nil {
                do {
                    try controller.cancel(id: backup.backupID)
                } catch {
                    SchedulerLog.warning("re-ring cancel failed \(key): \(error.localizedDescription)")
                    continue
                }
                records[key] = nil
                Self.setTitle(nil, for: backup.backupID)
            }

            let event = instance.event
            let useCalendarTint = CalarmPersistence.bool(forKey: CalarmPersistence.Key.useCalendarColorInLiveActivity)
            // Alert only, with the one second pre-alert every alert-only alarm carries for the
            // landscape bug (see `schedule(_:snoozeSeconds:)`).
            let request = AlarmRequest(
                id: backup.backupID,
                title: instance.title,
                offsetLabel: instance.offset.title,
                eventID: event.id,
                accentRawValue: CalarmPersistence.string(forKey: CalarmPersistence.Key.themeAccent),
                eventStartTimestamp: event.startDate.timeIntervalSince1970,
                eventEndTimestamp: event.endDate.timeIntervalSince1970,
                showsCountdown: false,
                fixedDate: backup.fireDate,
                preAlert: LiveActivityWindow.alertOnlyPreAlert,
                postAlert: snoozeSeconds,
                vibrates: instance.vibrates,
                tint: useCalendarTint ? event.calendarColorHex.map { .calendar(hex: $0) } ?? .accent : .accent,
                sound: instance.sound
            )
            do {
                try await controller.schedule(request)
                records[key] = ReRingRecord(
                    primaryID: backup.primaryID.uuidString,
                    primaryFire: backup.primaryFireDate.timeIntervalSince1970,
                    fire: backup.fireDate.timeIntervalSince1970
                )
                Self.setTitle(instance.signature, for: backup.backupID)
                AlarmJournalStore.record(.scheduled, alarmID: key, occurrenceID: event.id, intendedFire: backup.fireDate)
                SchedulerLog.info("re-ring armed \(event.id) fire=\(backup.fireDate)")
            } catch {
                // Not a schedule failure: the ring itself is armed. Most likely the alarm limit.
                SchedulerLog.warning("re-ring not armed \(event.id): \(error.localizedDescription)")
            }
        }
        Self.saveReRingRecords(records)
    }

    /// The ring behind `id` was answered, or is going away: its backup must not ring.
    /// `onlyIfRingUpcoming` keeps a backup whose ring already rang, for an event leaving the
    /// schedule after its ring: that ring may have gone unanswered.
    private func cancelReRing(behind id: UUID, onlyIfRingUpcoming: Bool = false) {
        let backupID = ReRingPolicy.backupID(for: id)
        guard let record = Self.reRingRecords()[backupID.uuidString] else { return }
        if onlyIfRingUpcoming, Date(timeIntervalSince1970: record.primaryFire) <= now { return }
        do {
            try controller.cancel(id: backupID)
        } catch {
            // Usually already gone from AlarmKit. If not, it is left an orphan, which still
            // rings once: failing open.
            SchedulerLog.warning("re-ring cancel failed \(backupID): \(error.localizedDescription)")
        }
        Self.clearStoredState(for: backupID)
        AlarmJournalStore.record(.cancelled, alarmID: backupID.uuidString)
    }

    /// Ends a backup once its own ring is spent, the same way a ring is ended.
    @discardableResult
    func reconcileSpentReRings() -> Int {
        let records = Self.reRingRecords()
        guard !records.isEmpty, let alarms = try? controller.alarms() else { return 0 }
        var terminated = 0
        for alarm in alarms where records[alarm.id.uuidString] != nil {
            guard let fireDate = Self.intendedFireDate(for: alarm),
                  isPastHold(alarm: alarm, fireDate: fireDate, holdUntil: holdUntil(for: alarm)) else { continue }
            if terminate(alarm) {
                terminated += 1
                SchedulerLog.info("terminated spent re-ring \(alarm.id)")
            }
        }
        return terminated
    }

    static func isReRingBackup(_ id: UUID) -> Bool {
        reRingRecords()[id.uuidString] != nil
    }

    static func reRingRecords() -> [String: ReRingRecord] {
        CalarmPersistence.decode([String: ReRingRecord].self, forKey: CalarmPersistence.Key.reRingBackups) ?? [:]
    }

    private static func setReRingRecord(_ record: ReRingRecord?, for id: UUID) {
        var all = reRingRecords()
        guard all[id.uuidString] != record else { return }
        all[id.uuidString] = record
        saveReRingRecords(all)
    }

    private static func saveReRingRecords(_ records: [String: ReRingRecord]) {
        if records.isEmpty {
            CalarmPersistence.remove(forKey: CalarmPersistence.Key.reRingBackups)
        } else {
            CalarmPersistence.encode(records, forKey: CalarmPersistence.Key.reRingBackups)
        }
    }

    // MARK: - Scheduling one alarm

    private func schedule(_ instance: DesiredInstance, snoozeSeconds: TimeInterval) async -> ScheduleOutcome {
        let event = instance.event
        let offset = instance.offset
        let fireDate = instance.fireDate
        let withLiveActivity = instance.withLiveActivity
        guard offset.isSchedulable else { return .failed("Offset not schedulable") }
        let alarmID = instance.alarmID
        let secondsUntilAlarm = fireDate.timeIntervalSince(now)
        guard secondsUntilAlarm > 1 else { return .tooSoon }

        var plan = instance.plan
        if case .fixedWindow(let start, _) = plan, start.timeIntervalSince(now) <= 1 {
            plan = .countdownNow(preAlert: secondsUntilAlarm)
        }
        let preAlert: TimeInterval
        let fixedDate: Date?
        switch plan {
        case .countdownNow:
            // No schedule: a countdown that starts now and rings after `preAlert`, the
            // one combination Apple documents unambiguously.
            preAlert = secondsUntilAlarm
            fixedDate = nil
        case .fixedWindow(let start, let windowPreAlert):
            // `.fixed` plus a pre-alert is documented to count down *to* the fixed date,
            // but on device it counts down *from* it: a 9:00 event's countdown ran at 9:50
            // toward 10:14:54, the fixed date plus the pre-alert, and the 8-second test
            // alarm rang at 16s. So the fixed date is when the card appears, `preAlert`
            // before the ring. If a device ever follows the docs this rings `preAlert`
            // early, never late. See RESEARCH.md § Countdown timing.
            preAlert = windowPreAlert
            fixedDate = start
        case .alertOnly:
            // A one second pre-alert, and it is not cosmetic. AlarmKit alarms fail to
            // present when the foregrounded app is in landscape; Apple's own Reminders
            // works around it with exactly this, and the WWDC demo had the bug.
            // `LiveActivityWindow.existingSatisfies` treats a pre-alert this short as no
            // Live Activity, so it causes no reschedule churn. Under the start-at-fixed-date
            // behaviour this rings one second late, which is harmless.
            preAlert = LiveActivityWindow.alertOnlyPreAlert
            fixedDate = fireDate
        }

        let useCalendarTint = CalarmPersistence.bool(forKey: CalarmPersistence.Key.useCalendarColorInLiveActivity)
        let request = AlarmRequest(
            id: alarmID,
            title: instance.title,
            offsetLabel: offset.title,
            eventID: event.id,
            accentRawValue: CalarmPersistence.string(forKey: CalarmPersistence.Key.themeAccent),
            eventStartTimestamp: event.startDate.timeIntervalSince1970,
            eventEndTimestamp: event.endDate.timeIntervalSince1970,
            showsCountdown: withLiveActivity,
            fixedDate: fixedDate,
            preAlert: preAlert,
            postAlert: snoozeSeconds,
            vibrates: instance.vibrates,
            sound: instance.sound,
            tint: useCalendarTint ? event.calendarColorHex.map { .calendar(hex: $0) } ?? .accent : .accent
        )

        do {
            try await controller.schedule(request)
            Self.setCountdownTarget(withLiveActivity ? fireDate : nil, for: alarmID)
            Self.setTitle(instance.signature, for: alarmID)
            AlarmJournalStore.record(
                .scheduled,
                alarmID: alarmID.uuidString,
                occurrenceID: event.id,
                intendedFire: fireDate
            )
            SchedulerLog.info("scheduled \(event.id) \(offset.rawValue) fire=\(fireDate) plan=\(plan) vibrates=\(instance.vibrates) sound=\(instance.sound.rawValue)")
            return .scheduled
        } catch {
            let message = error.localizedDescription
            SchedulerLog.error("schedule failed \(event.id) \(offset.rawValue): \(message)")
            return .failed(message)
        }
    }

    private func stableAlarmID(for occurrenceID: String, offset: AlarmOffsetOption) -> UUID {
        AlarmSchedulingHelpers.stableAlarmID(occurrenceID: occurrenceID, offsetRawValue: offset.rawValue)
    }
}
