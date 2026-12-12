//
//  AlarmAppIntents.swift
//  Calarm
//

import AlarmKit
import AppIntents
import Foundation

// MARK: - Shared helpers

private enum AlarmIntentSupport {
    nonisolated static func uuid(from alarmID: String) -> UUID? {
        UUID(uuidString: alarmID)
    }
}

// MARK: - Snooze Alarm Intent

public struct SnoozeAlarmIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Snooze Alarm"
    public static var description = IntentDescription("Snoozes the alarm for the configured duration")
    public static var openAppWhenRun = false

    @Parameter(title: "Alarm ID")
    public var alarmID: String

    public init(alarmID: String) {
        self.alarmID = alarmID
    }

    public init() {
        alarmID = ""
    }

    public func perform() async throws -> some IntentResult {
        // AlarmKit handles .countdown secondary behavior; intent satisfies configuration contract.
        guard let id = AlarmIntentSupport.uuid(from: alarmID) else { return .result() }
        // The steps and their order live in `AlarmEngine.snooze`, where they are tested.
        await MainActor.run { _ = AlarmScheduler.snooze(id: id) }
        return .result()
    }
}

// MARK: - Stop Alarm Intent

public struct StopAlarmIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Dismiss Alarm"
    public static var description = IntentDescription("Stops the active alarm")
    public static var openAppWhenRun = false

    @Parameter(title: "Alarm ID")
    public var alarmID: String

    public init(alarmID: String) {
        self.alarmID = alarmID
    }

    public init() {
        alarmID = ""
    }

    public func perform() async throws -> some IntentResult {
        guard let id = AlarmIntentSupport.uuid(from: alarmID) else { return .result() }
        // The steps and their order live in `AlarmEngine.stop`, where they are tested.
        await MainActor.run { _ = AlarmScheduler.stop(id: id) }
        return .result()
    }
}
