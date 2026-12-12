//
//  NextAlarmBoard.swift
//  Calarm
//

import SwiftUI

/// The schedule's one next-alarm signal: a split-flap countdown to the next ring. The event
/// itself is not repeated here (owner feedback 2026-09-26): it is in the list below, and
/// tapping the board opens it.
struct NextAlarmBoard: View {
    @Environment(\.calarmTheme) private var theme

    let rings: [DepartureBoard.Ring]
    var pausedUntil: Date?
    let onOpen: (String) -> Void

    var body: some View {
        // Measured against the clock, not `context.date`: SwiftUI re-renders the content with
        // its last entry's date when the store publishes, and after a stretch in the
        // background that date can be hours old.
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = Date()
            board(DepartureBoard.board(rings, pausedUntil: pausedUntil, now: now), now: now)
        }
    }

    private func board(_ state: DepartureBoard.Board, now: Date) -> some View {
        let next = ring(of: state)
        return Button { if let next { onOpen(next.eventID) } } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text(title(for: state))
                    .font(CalarmFont.boardLabel)
                    .tracking(2)
                    .foregroundStyle(next == nil ? theme.textSecondary : theme.accent)

                switch state {
                case .ring(let ring):
                    FlapCountdown(
                        groups: DepartureBoard.countdownGroups(until: ring.fireDate, now: now),
                        isLit: true
                    )
                case .paused(let until):
                    FlapCountdown(groups: ["--", "--", "--", "--"], isLit: false)
                    Text(DepartureBoard.pausedDetail(until: until))
                        .font(CalarmFont.boardDetail)
                        .foregroundStyle(theme.textSecondary)
                case .idle:
                    FlapCountdown(groups: ["--", "--", "--", "--"], isLit: false)
                    Text("Tap a square to arm an event.")
                        .font(CalarmFont.boardDetail)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, CalarmTheme.rowPaddingH)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(next == nil)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: state))
        .accessibilityHint(next == nil ? "" : "Opens the event")
    }

    private func ring(of state: DepartureBoard.Board) -> DepartureBoard.Ring? {
        if case .ring(let ring) = state { return ring }
        return nil
    }

    private func title(for state: DepartureBoard.Board) -> String {
        switch state {
        case .ring: "NEXT ALARM"
        case .paused: DepartureBoard.pausedTitle
        case .idle: "NO ALARM SET"
        }
    }

    private func accessibilityLabel(for state: DepartureBoard.Board) -> String {
        switch state {
        case .ring(let ring): "Next alarm: \(ring.title), rings at \(CalarmTheme.eventTimeString(ring.fireDate))"
        case .paused(let until): "Alarms paused. \(DepartureBoard.pausedDetail(until: until))"
        case .idle: "No alarm set"
        }
    }
}

/// `DD : HH : MM : SS` as split-flap tiles, with the unit under each pair.
private struct FlapCountdown: View {
    @Environment(\.calarmTheme) private var theme
    @ScaledMetric(relativeTo: .largeTitle) private var tileWidth: CGFloat = 34
    @ScaledMetric(relativeTo: .largeTitle) private var tileHeight: CGFloat = 52

    let groups: [String]
    let isLit: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                if index > 0 {
                    Text(":")
                        .font(CalarmFont.countdownSeparator)
                        .foregroundStyle(theme.textSecondary)
                        .frame(height: tileHeight)
                }
                VStack(spacing: 6) {
                    HStack(spacing: 3) {
                        ForEach(Array(group.enumerated()), id: \.offset) { _, character in
                            tile(String(character))
                        }
                    }
                    Text(DepartureBoard.countdownUnits[index])
                        .font(CalarmFont.boardLabel)
                        .tracking(1.5)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
    }

    private func tile(_ character: String) -> some View {
        FlipTile(
            character: character,
            font: CalarmFont.countdown,
            color: isLit ? theme.accent : theme.textSecondary,
            width: tileWidth,
            height: tileHeight
        )
    }
}
