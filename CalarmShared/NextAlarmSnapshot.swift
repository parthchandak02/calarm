//
//  NextAlarmSnapshot.swift
//  CalarmShared
//
//  What the Next alarm widget shows. The widget extension cannot see the schedule, so the app
//  writes this to the App Group container after every reschedule and the widget reads it.
//  The widget builds a timeline from it with an entry at each ring, so it moves on to the
//  following alarm without the app running.
//

import Foundation

nonisolated struct NextAlarmSnapshot: Codable, Equatable {
    static let appGroup = "group.com.calarmapp.calarm"
    static let widgetKind = "CalarmNextAlarm"
    static let fileName = "next-alarm.json"
    static let schemaVersion = 1
    /// The widget shows three rings, but keeps more so its timeline can advance through a day
    /// of meetings while the app is closed.
    static let maxRings = 16
    /// Further out than this the widget shows the ring's day, not a running timer.
    static let countdownHorizon: TimeInterval = 86_400

    nonisolated struct Ring: Codable, Equatable {
        let eventID: String
        let title: String
        let fireDate: Date
    }

    var version = NextAlarmSnapshot.schemaVersion
    /// Upcoming rings, soonest first, at most `maxRings`.
    var rings: [Ring]
    /// More rings existed than were kept: running out of rings means "open the app", not
    /// "nothing armed".
    var truncated: Bool
    var pausedUntil: Date?
    /// `CalarmAccent` raw value.
    var accent: String?

    init(rings: [Ring], pausedUntil: Date?, accent: String?, now: Date) {
        let upcoming = rings.filter { $0.fireDate > now }.sorted { $0.fireDate < $1.fireDate }
        self.rings = Array(upcoming.prefix(Self.maxRings))
        truncated = upcoming.count > Self.maxRings
        self.pausedUntil = pausedUntil.flatMap { $0 > now ? $0 : nil }
        self.accent = accent
    }

    nonisolated enum Board: Equatable {
        case ring(Ring, following: [Ring])
        case paused(until: Date)
        case idle
        /// No snapshot, or every kept ring has passed and more existed: the app has to run.
        case stale
    }

    /// The same rule as the app's `DepartureBoard.board`: a running pause wins over a ring.
    func board(at date: Date) -> Board {
        if let pausedUntil, date < pausedUntil { return .paused(until: pausedUntil) }
        let upcoming = rings.filter { $0.fireDate > date }
        guard let next = upcoming.first else { return truncated ? .stale : .idle }
        return .ring(next, following: Array(upcoming.dropFirst().prefix(2)))
    }

    /// When the widget has to redraw: now, the end of a pause, each ring (the board moves on),
    /// and a day before each ring (the day label becomes a running timer).
    static func timelineDates(for snapshot: NextAlarmSnapshot?, now: Date) -> [Date] {
        guard let snapshot else { return [now] }
        var dates = [now]
        if let until = snapshot.pausedUntil { dates.append(until) }
        for ring in snapshot.rings {
            dates.append(ring.fireDate)
            dates.append(ring.fireDate.addingTimeInterval(-countdownHorizon))
        }
        return Array(Set(dates.filter { $0 >= now })).sorted()
    }

    static func showsTimer(until fireDate: Date, at date: Date) -> Bool {
        fireDate.timeIntervalSince(date) < countdownHorizon
    }

    /// "RINGS 8:50 AM" today, "RINGS TUE 8:50 AM" on another day.
    static func ringLabel(_ fireDate: Date, at date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        var time = Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
        time.timeZone = calendar.timeZone
        guard !calendar.isDate(fireDate, inSameDayAs: date) else {
            return "RINGS \(fireDate.formatted(time))".uppercased(with: locale)
        }
        var weekday = Date.FormatStyle().weekday(.abbreviated).locale(locale)
        weekday.timeZone = calendar.timeZone
        return "RINGS \(fireDate.formatted(weekday)) \(fireDate.formatted(time))".uppercased(with: locale)
    }

    /// "PAUSED UNTIL MON 15 DEC".
    static func pausedLabel(until: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        var style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated).locale(locale)
        style.timeZone = calendar.timeZone
        return "PAUSED UNTIL \(until.formatted(style))".uppercased(with: locale)
    }

    static let idleLabel = "NO ALARMS ARMED"
    static let staleLabel = "OPEN CALARM"
}

/// Reads and writes the snapshot file in the App Group container.
nonisolated enum NextAlarmSnapshotStore {
    static var defaultURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: NextAlarmSnapshot.appGroup)?
            .appendingPathComponent(NextAlarmSnapshot.fileName)
    }

    static func encode(_ snapshot: NextAlarmSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        // Sorted, so an unchanged snapshot encodes to the same bytes and is not rewritten.
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    /// Nil for data from a newer schema, so an old widget never misreads it.
    static func decode(_ data: Data) -> NextAlarmSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let snapshot = try? decoder.decode(NextAlarmSnapshot.self, from: data),
              snapshot.version <= NextAlarmSnapshot.schemaVersion else { return nil }
        return snapshot
    }

    static func read(from url: URL? = defaultURL) -> NextAlarmSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    /// True when the file changed, so the caller reloads the widget only then.
    @discardableResult
    static func write(_ snapshot: NextAlarmSnapshot, to url: URL? = defaultURL) -> Bool {
        guard let url, let data = try? encode(snapshot) else { return false }
        if let existing = try? Data(contentsOf: url), existing == data { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
