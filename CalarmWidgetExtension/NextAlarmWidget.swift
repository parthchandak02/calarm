//
//  NextAlarmWidget.swift
//  CalarmWidgetExtension
//
//  Home and Lock Screen widget: the next armed ring, read from the snapshot the app writes to
//  the App Group container (`NextAlarmSnapshot`). Same board look as the Live Activity.
//

import SwiftUI
import WidgetKit

struct NextAlarmEntry: TimelineEntry {
    let date: Date
    let board: NextAlarmSnapshot.Board
    let accent: CalarmAccent
}

struct NextAlarmProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextAlarmEntry {
        Self.sample(at: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (NextAlarmEntry) -> Void) {
        let now = Date()
        let snapshot = NextAlarmSnapshotStore.read()
        if context.isPreview, (snapshot?.board(at: now) ?? .stale) == .stale {
            completion(Self.sample(at: now))
            return
        }
        completion(Self.entry(snapshot, at: now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextAlarmEntry>) -> Void) {
        let now = Date()
        let snapshot = NextAlarmSnapshotStore.read()
        let entries = NextAlarmSnapshot.timelineDates(for: snapshot, now: now).map { Self.entry(snapshot, at: $0) }
        // The app reloads this timeline after every reschedule; `.atEnd` only re-reads the file
        // once the last ring has passed.
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func entry(_ snapshot: NextAlarmSnapshot?, at date: Date) -> NextAlarmEntry {
        NextAlarmEntry(
            date: date,
            board: snapshot?.board(at: date) ?? .stale,
            accent: CalarmAccent.resolved(from: snapshot?.accent)
        )
    }

    private static func sample(at date: Date) -> NextAlarmEntry {
        let ring = NextAlarmSnapshot.Ring(eventID: "", title: "Standup", fireDate: date.addingTimeInterval(25 * 60))
        let then = NextAlarmSnapshot.Ring(eventID: "", title: "Design review", fireDate: date.addingTimeInterval(3 * 3_600))
        return NextAlarmEntry(date: date, board: .ring(ring, following: [then]), accent: .amber)
    }
}

struct NextAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: NextAlarmSnapshot.widgetKind, provider: NextAlarmProvider()) { entry in
            NextAlarmWidgetView(entry: entry)
        }
        .configurationDisplayName("Next alarm")
        .description("Counts down to the next alarm CALarm will ring.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct NextAlarmWidgetView: View {
    let entry: NextAlarmEntry
    @Environment(\.widgetFamily) private var family

    private var tint: Color { entry.accent.color }

    private var next: NextAlarmSnapshot.Ring? {
        if case .ring(let ring, _) = entry.board { return ring }
        return nil
    }

    var body: some View {
        content
            .widgetURL(next.flatMap { LiveActivityPresentation.deepLinkURL(eventID: $0.eventID) })
            .containerBackground(for: .widget) {
                switch family {
                case .systemSmall, .systemMedium: Color.black
                default: Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemMedium: medium
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        default: small
        }
    }

    // MARK: Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            pixel(headline, size: 10, color: next == nil ? .white.opacity(0.55) : tint)
            if let next {
                Text(next.title)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                pixel(NextAlarmSnapshot.ringLabel(next.fireDate, at: entry.date), size: 9, color: .white.opacity(0.55))
                countdown(to: next.fireDate, fontSize: 20)
            } else {
                Spacer(minLength: 0)
                pixel(detail, size: 9, color: .white.opacity(0.55))
                FlapTimer(text: "-:--", remaining: 0, fontSize: 20, tint: .white.opacity(0.35))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            small
            VStack(alignment: .leading, spacing: 8) {
                pixel("THEN", size: 10, color: .white.opacity(0.55))
                if following.isEmpty {
                    pixel("-", size: 10, color: .white.opacity(0.35))
                }
                ForEach(Array(following.enumerated()), id: \.offset) { _, ring in
                    Link(destination: LiveActivityPresentation.deepLinkURL(eventID: ring.eventID) ?? URL(string: "calarm://")!) {
                        VStack(alignment: .leading, spacing: 2) {
                            pixel(NextAlarmSnapshot.ringLabel(ring.fireDate, at: entry.date).replacingOccurrences(of: "RINGS ", with: ""), size: 9, color: tint)
                            Text(ring.title)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var following: [NextAlarmSnapshot.Ring] {
        if case .ring(_, let following) = entry.board { return following }
        return []
    }

    /// More than a day out, a timer would read like a clock; the day reads better.
    @ViewBuilder
    private func countdown(to fireDate: Date, fontSize: CGFloat) -> some View {
        if NextAlarmSnapshot.showsTimer(until: fireDate, at: entry.date) {
            FlapTimer(fireDate: fireDate, now: entry.date, fontSize: fontSize, tint: tint)
        } else {
            pixel(fireDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased(), size: fontSize * 0.8, color: tint)
        }
    }

    // MARK: Lock Screen

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            pixel(next.map { NextAlarmSnapshot.ringLabel($0.fireDate, at: entry.date) } ?? headline, size: 10, color: .primary)
                .widgetAccentable()
            if let next {
                Text(next.title)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if NextAlarmSnapshot.showsTimer(until: next.fireDate, at: entry.date) {
                    Text(timerInterval: min(entry.date, next.fireDate)...next.fireDate, countsDown: true)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                }
            } else {
                pixel(detail, size: 10, color: .secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inline: some View {
        Label {
            if let next {
                Text("\(LiveActivityPresentation.time(next.fireDate)) \(next.title)")
            } else {
                Text(inlineText)
            }
        } icon: {
            Image(systemName: "alarm")
        }
    }

    // MARK: Words

    private var headline: String {
        switch entry.board {
        case .ring: "NEXT ALARM"
        case .paused: "ALARMS PAUSED"
        case .idle: NextAlarmSnapshot.idleLabel
        case .stale: NextAlarmSnapshot.staleLabel
        }
    }

    private var detail: String {
        switch entry.board {
        case .paused(let until): NextAlarmSnapshot.pausedLabel(until: until)
        case .idle: "TAP A SQUARE TO ARM"
        case .stale: "TO REFRESH ALARMS"
        case .ring: ""
        }
    }

    private var inlineText: String {
        switch entry.board {
        case .paused(let until): "Paused until \(until.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))"
        case .idle: "No alarms armed"
        case .stale: "Open CALarm"
        case .ring: ""
        }
    }

    private func pixel(_ text: String, size: CGFloat, color: Color) -> some View {
        Text(text)
            .font(.custom(FlapTimer.fontName, fixedSize: size))
            .tracking(1.5)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}
