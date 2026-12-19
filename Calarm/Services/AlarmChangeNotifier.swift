//
//  AlarmChangeNotifier.swift
//  Calarm
//

import Foundation
import UserNotifications

/// Tells the user when a sync moved or dropped an alarm they had armed
/// (`AlarmChangeSummary`). Every change goes to the activity log; the notification is
/// Settings → Alarms → Tell me when an alarm moves.
enum AlarmChangeNotifier {
    static var isEnabled: Bool {
        !CalarmPersistence.objectExists(forKey: CalarmPersistence.Key.notifyAlarmChanges)
            || CalarmPersistence.bool(forKey: CalarmPersistence.Key.notifyAlarmChanges)
    }

    static func setEnabled(_ enabled: Bool) {
        CalarmPersistence.setBool(enabled, forKey: CalarmPersistence.Key.notifyAlarmChanges)
    }

    /// The rings the app last scheduled, kept across launches: a background sync starts with
    /// no events in memory, and it is the one most likely to find a change. Nil until the
    /// first sync, which has nothing to compare against.
    static var baseline: [AlarmChangeSummary.Ring]? {
        get { CalarmPersistence.decode([AlarmChangeSummary.Ring].self, forKey: CalarmPersistence.Key.alarmChangeBaseline) }
        set {
            if let newValue {
                CalarmPersistence.encode(newValue, forKey: CalarmPersistence.Key.alarmChangeBaseline)
            } else {
                CalarmPersistence.remove(forKey: CalarmPersistence.Key.alarmChangeBaseline)
            }
        }
    }

    static func rings(for events: [ScheduleEvent]) -> [AlarmChangeSummary.Ring] {
        events.flatMap { event in
            event.alarmOffsets.map {
                AlarmChangeSummary.Ring(
                    occurrenceID: event.id,
                    title: event.title,
                    ringDate: $0.fireDate(for: event.startDate),
                    startDate: event.startDate,
                    endDate: event.endDate
                )
            }
        }
    }

    static func report(_ changes: [AlarmChangeSummary.Change], now: Date = Date()) {
        guard !changes.isEmpty else { return }
        let time = { (date: Date) in timeString(date, now: now) }
        for change in changes {
            ActivityLog.record(.sync, AlarmChangeSummary.line(change, time: time), at: now)
        }
        guard isEnabled, let notice = AlarmChangeSummary.notice(for: changes, time: time) else { return }
        Task { await post(notice) }
    }

    nonisolated static func timeString(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    /// The app asks for no notification permission at launch, and this must not add a prompt:
    /// provisional authorisation delivers quietly to Notification Center without asking.
    private static func post(_ notice: AlarmChangeSummary.Notice) async {
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .provisional])
            status = await center.notificationSettings().authorizationStatus
        }
        guard status == .authorized || status == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.lines.joined(separator: "\n")
        content.sound = nil
        content.threadIdentifier = "calarm.alarmChanges"
        let request = UNNotificationRequest(identifier: "calarm.alarmChanges.\(UUID().uuidString)", content: content, trigger: nil)
        try? await center.add(request)
    }
}
