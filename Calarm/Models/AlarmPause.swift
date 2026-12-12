//
//  AlarmPause.swift
//  Calarm
//

import Foundation

/// Settings → Alarms → Pause all alarms. While a pause runs, no calendar alarm that would ring
/// before it ends is handed to AlarmKit; rings at or after the end are scheduled as usual, so
/// the pause ends by itself even if CALarm is never opened again. Per-event arming is not
/// touched, so resuming restores every alarm. The test alarm and snoozes are not calendar
/// alarms and never pass through here.
nonisolated enum AlarmPause {
    /// The end of the pause while it still runs, or nil. A pause already over is no pause.
    static func activeUntil(_ pausedUntil: Date?, now: Date) -> Date? {
        guard let pausedUntil, now < pausedUntil else { return nil }
        return pausedUntil
    }

    static func isPaused(_ pausedUntil: Date?, now: Date) -> Bool {
        activeUntil(pausedUntil, now: now) != nil
    }

    static func withholds(fireDate: Date, pausedUntil: Date?, now: Date) -> Bool {
        guard let until = activeUntil(pausedUntil, now: now) else { return false }
        return fireDate < until
    }

    /// The pause ends at local midnight starting the day alarms resume.
    static func end(resumingOn day: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: day)
    }

    /// The first day a pause can resume on: tomorrow. Today's midnight has already passed.
    static func earliestResumeDay(now: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
    }

    /// "Mon 15 Dec", built from calendar symbols so iOS and Android read the same.
    static func dayText(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        var calendar = calendar
        calendar.locale = locale
        let parts = calendar.dateComponents([.weekday, .day, .month], from: date)
        let weekday = calendar.shortWeekdaySymbols[(parts.weekday ?? 1) - 1]
        let month = calendar.shortMonthSymbols[(parts.month ?? 1) - 1]
        return "\(weekday) \(parts.day ?? 1) \(month)"
    }

    static func pausedLogText(until: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        "paused until \(dayText(until, calendar: calendar, locale: locale))"
    }

    static let resumedLogText = "resumed"
}
