//
//  ScheduleEvent.swift
//  Calarm
//

import Foundation

struct ScheduleEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let location: String?
    let calendarTitle: String
    let source: CalendarSource
    /// EventKit calendar color (`#RRGGBB`), when available.
    let calendarColorHex: String?

    var alarmOffsets: [AlarmOffsetOption]
    /// From a calendar shared as free/busy only, so the title is a placeholder.
    var isBusyOnly: Bool = false
    /// The user declined this meeting in their calendar.
    var isDeclined: Bool = false
    /// Attendees, organiser, RSVP and repetition, for smart arming only.
    var facts = MeetingFacts()
    /// Names the series when the event repeats (`SeriesArming`), nil for a one-off.
    var seriesID: String? = nil

    var alarmEnabled: Bool {
        !alarmOffsets.isEmpty
    }

    var scheduledAlarms: [ScheduledAlarm] {
        alarmOffsets
            .map { offset in
                ScheduledAlarm(offset: offset, fireDate: offset.fireDate(for: startDate))
            }
            .filter { $0.fireDate > Date() }
            .sorted { $0.fireDate < $1.fireDate }
    }

    var isEventUpcoming: Bool {
        startDate > Date()
    }

    /// Next upcoming fire time across all configured alarms. Nil once they have all rung,
    /// even before the event starts: the start is not a ring, and the next-alarm board
    /// counted down to it after the real alarm had gone off.
    var nextAlarmDate: Date? {
        scheduledAlarms.first?.fireDate
    }

    /// True when the calendar event has started and no alarms remain.
    var isAlarmInPast: Bool {
        alarmEnabled && !isEventUpcoming && scheduledAlarms.isEmpty
    }

    /// Reminder fire time passed but the event has not started yet.
    var isReminderPassed: Bool {
        alarmEnabled && isEventUpcoming && scheduledAlarms.isEmpty
    }

    var canScheduleAlarm: Bool {
        alarmEnabled && isEventUpcoming && !scheduledAlarms.isEmpty
    }

    var alarmSummary: String {
        guard alarmEnabled else { return "Alarm off" }
        let upcoming = scheduledAlarms
        if upcoming.isEmpty {
            return isEventUpcoming ? "Reminder passed" : "All alarms passed"
        }
        if upcoming.count == 1 {
            return upcoming[0].offset.title
        }
        return "\(upcoming.count) alarms"
    }
}

struct DaySection: Identifiable {
    let id: String
    let title: String
    let date: Date
    let events: [ScheduleEvent]
}
