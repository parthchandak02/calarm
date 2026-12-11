//
//  AlarmScheduler.swift
//  Calarm
//
//  The AlarmKit side of scheduling. Every decision lives in `AlarmEngine`, which is tested
//  without AlarmKit; this file only turns its requests into AlarmKit calls.
//

import ActivityKit
import AlarmKit
import Foundation
import SwiftUI

@MainActor
final class AlarmScheduler {
    typealias RescheduleResult = AlarmEngine.RescheduleResult
    typealias DesiredInstance = AlarmEngine.DesiredInstance
    typealias ArmedAlarm = AlarmEngine.ArmedAlarm

    private let engine = AlarmEngine(controller: Controller.shared)

    func reschedule(events: [ScheduleEvent], snoozeSeconds: TimeInterval, force: Bool = false) async -> RescheduleResult {
        await engine.reschedule(events: events, snoozeSeconds: snoozeSeconds, force: force)
    }

    func cancelRemoved(eventIDs: Set<String>) async {
        await engine.cancelRemoved(eventIDs: eventIDs)
    }

    func cancelAll(for occurrenceID: String) async {
        await engine.cancelAll(for: occurrenceID)
    }

    @discardableResult
    func cancel(occurrenceID: String, offset: AlarmOffsetOption) async -> Bool {
        await engine.cancel(occurrenceID: occurrenceID, offset: offset)
    }

    nonisolated static func testAlarmExpectedRing(lead: LiveActivityLead) -> TimeInterval {
        AlarmEngine.testAlarmExpectedRing(lead: lead)
    }

    func scheduleTestAlarm(snoozeSeconds: TimeInterval, lead: LiveActivityLead) async -> String? {
        await engine.scheduleTestAlarm(snoozeSeconds: snoozeSeconds, lead: lead)
    }

    func hasAlertingAlarms() -> Bool { engine.hasAlertingAlarms() }

    func hasActiveCountdown() -> Bool { engine.hasActiveCountdown() }

    func hasActiveUpcomingCountdown() -> Bool { engine.hasActiveUpcomingCountdown() }

    @discardableResult
    func reconcileAlarmLifecycle(events: [ScheduleEvent]) async -> Int {
        await engine.reconcileAlarmLifecycle(events: events)
    }

    func schedulingFingerprint(for events: [ScheduleEvent], snoozeSeconds: TimeInterval) -> String {
        engine.schedulingFingerprint(for: events, snoozeSeconds: snoozeSeconds)
    }

    static func desiredInstances(
        events: [ScheduleEvent],
        vibrates: Bool,
        lead: LiveActivityLead,
        rangFireDates: [UUID: Date],
        now: Date
    ) -> [DesiredInstance] {
        AlarmEngine.desiredInstances(events: events, vibrates: vibrates, lead: lead, rangFireDates: rangFireDates, now: now)
    }

    static func intendedFireDate(for alarm: Alarm) -> Date? {
        AlarmEngine.intendedFireDate(for: Controller.snapshot(alarm))
    }

    static func recordRang(_ alarm: Alarm, now: Date = Date()) {
        AlarmEngine.recordRang(Controller.snapshot(alarm), now: now)
    }

    static func clearSnooze(id: UUID) {
        AlarmEngine.clearSnooze(id: id)
    }

    static func armedAlarms() -> [ArmedAlarm] {
        AlarmEngine(controller: Controller.shared).armedAlarms()
    }

    static func displayTitle(for id: UUID) -> String {
        AlarmEngine.displayTitle(for: id)
    }

    /// What the alarm's Snooze button runs.
    @discardableResult
    static func snooze(id: UUID) -> String {
        AlarmEngine(controller: Controller.shared).snooze(id: id)
    }

    /// What the alarm's Dismiss button runs.
    @discardableResult
    static func stop(id: UUID) -> String {
        AlarmEngine(controller: Controller.shared).stop(id: id)
    }
}

// MARK: - AlarmKit controller

extension AlarmScheduler {
    final class Controller: AlarmControlling {
        static let shared = Controller()

        private typealias AlarmConfiguration = AlarmManager.AlarmConfiguration<AlarmAppMetadata>

        func alarms() throws -> [AlarmSnapshot] {
            try AlarmManager.shared.alarms.map(Self.snapshot)
        }

        func cancel(id: UUID) throws {
            try AlarmManager.shared.cancel(id: id)
        }

        func stop(id: UUID) throws {
            try AlarmManager.shared.stop(id: id)
        }

        func countdown(id: UUID) throws {
            try AlarmManager.shared.countdown(id: id)
        }

        func schedule(_ request: AlarmRequest) async throws {
            let tint = Self.color(for: request.tint)
            let stopButton = AlarmButton(text: "Dismiss", textColor: .white, systemImageName: "stop.circle")
            let snoozeButton = AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz")
            let alertPresentation = AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: request.title),
                stopButton: stopButton,
                secondaryButton: snoozeButton,
                secondaryButtonBehavior: .countdown
            )

            let presentation: AlarmPresentation
            if request.showsCountdown {
                let pauseButton = AlarmButton(text: "Pause", textColor: tint, systemImageName: "pause")
                let resumeButton = AlarmButton(text: "Resume", textColor: tint, systemImageName: "play")
                presentation = AlarmPresentation(
                    alert: alertPresentation,
                    countdown: AlarmPresentation.Countdown(
                        title: LocalizedStringResource(stringLiteral: request.title),
                        pauseButton: pauseButton
                    ),
                    paused: AlarmPresentation.Paused(
                        title: LocalizedStringResource(stringLiteral: "Paused"),
                        resumeButton: resumeButton
                    )
                )
            } else {
                presentation = AlarmPresentation(alert: alertPresentation)
            }

            let attributes = AlarmAttributes<AlarmAppMetadata>(
                presentation: presentation,
                metadata: AlarmAppMetadata(
                    title: request.title,
                    offsetLabel: request.offsetLabel,
                    eventID: request.eventID,
                    accentRawValue: request.accentRawValue,
                    eventEndTimestamp: request.eventEndTimestamp,
                    eventStartTimestamp: request.eventStartTimestamp
                ),
                tintColor: tint
            )

            let configuration = AlarmConfiguration(
                countdownDuration: request.preAlert.map {
                    Alarm.CountdownDuration(preAlert: $0, postAlert: request.postAlert)
                },
                schedule: request.fixedDate.map { .fixed($0) },
                attributes: attributes,
                stopIntent: StopAlarmIntent(alarmID: request.id.uuidString),
                secondaryIntent: SnoozeAlarmIntent(alarmID: request.id.uuidString),
                sound: request.vibrates ? .named(AlarmSoundPolicy.silentSoundName) : .default
            )
            _ = try await AlarmManager.shared.schedule(id: request.id, configuration: configuration)
        }

        static func snapshot(_ alarm: Alarm) -> AlarmSnapshot {
            let state: AlarmSnapshot.State
            switch alarm.state {
            case .scheduled: state = .scheduled
            case .countdown: state = .countdown
            case .paused: state = .paused
            case .alerting: state = .alerting
            @unknown default: state = .other
            }
            var fixedDate: Date?
            if case .fixed(let date) = alarm.schedule { fixedDate = date }
            return AlarmSnapshot(
                id: alarm.id,
                state: state,
                fixedDate: fixedDate,
                preAlert: alarm.countdownDuration?.preAlert,
                postAlert: alarm.countdownDuration?.postAlert
            )
        }

        private static func color(for tint: AlarmRequest.Tint) -> Color {
            let accent = CalarmAccent.resolved(from: CalarmPersistence.string(forKey: CalarmPersistence.Key.themeAccent)).color
            switch tint {
            case .accent:
                return accent
            case .calendar(let hex):
                return CalendarColor.color(fromHex: hex) ?? accent
            }
        }
    }
}
