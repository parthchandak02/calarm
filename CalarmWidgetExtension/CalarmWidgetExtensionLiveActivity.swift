//
//  CalarmWidgetExtensionLiveActivity.swift
//  CalarmWidgetExtension
//

import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

// MARK: - Live Activity Widget
// Flight-board style (owner's pick, 2026-09-24): pixel labels, and the countdown as flap
// tiles behind the system timer text (`FlapTimer`). The ringing screen stays AlarmKit's.
struct CalarmWidgetExtensionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<AlarmAppMetadata>.self) { context in
            LockScreenOrSmall {
                lockScreenView(context: context)
            } small: {
                smallView(context: context)
            }
                .activityBackgroundTint(Color.black.opacity(0.88))
                .activitySystemActionForegroundColor(tintColor(for: context))
                .widgetURL(deepLinkURL(for: context))
        } dynamicIsland: { context in
            DynamicIsland {
                // Keep expanded content in one region so iOS does not stretch a sparse
                // leading/trailing layout into a full-width empty pill.
                DynamicIslandExpandedRegion(.center) {
                    expandedIslandContent(for: context)
                }
            } compactLeading: {
                // Not the title: it cost ~64pt of pill width and truncated anyway (owner's
                // call, 2026-09-24). Long-press shows it.
                LitSquare(tint: tintColor(for: context))
            } compactTrailing: {
                CompactCountdown(context: context, tint: tintColor(for: context))
            } minimal: {
                MinimalRing(context: context, tint: tintColor(for: context))
            }
            .contentMargins(.trailing, 8, for: .compactTrailing)
            // HIG: compact views sit snug against the camera. Every point of trailing width
            // costs ~1.75pt of pill, because iOS balances the leading side to match.
            .contentMargins(.leading, 2, for: .compactTrailing)
            .contentMargins(.horizontal, 12, for: .expanded)
            .keylineTint(tintColor(for: context))
            .widgetURL(deepLinkURL(for: context))
        }
        // Without this, Apple Watch and CarPlay show the compact Island, which carries no title.
        .supplementalActivityFamilies([.small])
    }

    @ViewBuilder
    private func expandedIslandContent(
        for context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(stateLabel(for: context))
                    .font(.custom(FlapTimer.fontName, fixedSize: 10))
                    .tracking(1.5)
                    .foregroundStyle(tintColor(for: context))
                Text(title(for: context))
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let start = startLabel(for: context) {
                    Text("STARTS \(start)")
                        .font(.custom(FlapTimer.fontName, fixedSize: 9))
                        .tracking(1.5)
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            BoardCountdown(context: context, style: .expanded, tint: tintColor(for: context))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func lockScreenView(context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text([title(for: context).uppercased(), startLabel(for: context)].compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(tintColor(for: context))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(stateLabel(for: context))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .fixedSize()
            }
            .font(.custom(FlapTimer.fontName, fixedSize: 11))
            .tracking(1.5)

            BoardCountdown(context: context, style: .lockScreen, tint: tintColor(for: context))
                .frame(maxWidth: .infinity)
        }
        .padding(14)
    }

    @ViewBuilder
    private func smallView(context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(stateLabel(for: context))
                .font(.custom(FlapTimer.fontName, fixedSize: 9))
                .tracking(1.5)
                .foregroundStyle(tintColor(for: context))
                .lineLimit(1)
            Text(title(for: context))
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
            BoardCountdown(context: context, style: .expanded, tint: tintColor(for: context))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }

    private func title(for context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> String {
        LiveActivityPresentation.title(context.attributes.metadata?.title)
    }

    private func startLabel(for context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> String? {
        LiveActivityPresentation.startLabel(eventStartTimestamp: context.attributes.metadata?.eventStartTimestamp)
    }

    private func stateLabel(for context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> String {
        guard let mode = presentationMode(context.state.mode) else { return "" }
        return LiveActivityPresentation.stateLabel(mode, eventStartTimestamp: context.attributes.metadata?.eventStartTimestamp)
    }

    /// AlarmKit exposes the app-chosen accent on `AlarmAttributes.tintColor` (ActivityKit).
    private func tintColor(for context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> Color {
        context.attributes.tintColor
    }

    private func deepLinkURL(for context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>) -> URL? {
        LiveActivityPresentation.deepLinkURL(eventID: context.attributes.metadata?.eventID)
    }
}

/// AlarmKit's mode as plain values for `LiveActivityPresentation`; nil for a mode this build
/// does not know.
private func presentationMode(_ mode: AlarmPresentationState.Mode) -> LiveActivityPresentation.Mode? {
    switch mode {
    case .countdown(let countdown): .countdown(fireDate: countdown.fireDate)
    case .paused(let paused): .paused(total: paused.totalCountdownDuration, elapsed: paused.previouslyElapsedDuration)
    case .alert: .alert
    @unknown default: nil
    }
}

private enum CountdownStyle {
    case lockScreen
    case expanded
    case compact

    var fontSize: CGFloat {
        switch self {
        case .lockScreen: 30
        case .expanded: 20
        case .compact: 13
        }
    }
}

private struct LitSquare: View {
    let tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(tint)
            .frame(width: 11, height: 11)
            .shadow(color: tint.opacity(0.7), radius: 3)
    }
}

private struct LockScreenOrSmall<LockScreen: View, Small: View>: View {
    @ViewBuilder let lockScreen: () -> LockScreen
    @ViewBuilder let small: () -> Small
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small: small()
        default: lockScreen()
        }
    }
}

/// HIG: the minimal view should carry live data, not a logo. A ring drains to the ring time;
/// progress views animate on their own, which matters because AlarmKit re-renders only on
/// state changes. Anchored to the total duration so a resumed countdown does not refill.
private struct MinimalRing: View {
    let context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>
    let tint: Color

    var body: some View {
        Group {
            switch context.state.mode {
            case .countdown(let countdown) where countdown.fireDate.timeIntervalSinceNow > 0:
                ProgressView(
                    timerInterval: countdown.fireDate.addingTimeInterval(-countdown.totalCountdownDuration)...countdown.fireDate,
                    countsDown: true,
                    label: { EmptyView() },
                    currentValueLabel: { EmptyView() }
                )
                .progressViewStyle(.circular)
            case .paused(let paused) where paused.totalCountdownDuration > 0:
                ProgressView(value: LiveActivityPresentation.pausedProgress(
                    total: paused.totalCountdownDuration,
                    elapsed: paused.previouslyElapsedDuration
                ) ?? 0)
                    .progressViewStyle(.circular)
                    .opacity(0.6)
            default:
                LitSquare(tint: tint)
            }
        }
        .tint(tint)
        .frame(width: 20, height: 20)
    }
}

/// Compact trailing region. When iOS 27 reports a width-limited Island (landscape), there
/// is no room for digits, so it shows the lit square alone, as Apple's WWDC26 sample shows
/// an icon.
private struct CompactCountdown: View {
    let context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>
    let tint: Color

    var body: some View {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            LimitedWidthAware(context: context, tint: tint)
        } else {
            BoardCountdown(context: context, style: .compact, tint: tint)
        }
        #else
        BoardCountdown(context: context, style: .compact, tint: tint)
        #endif
    }
}

// The iOS 27 SDK (Xcode 27, Swift 6.4) is the first with this environment value. The
// release Mac builds with Xcode 26, so the check has to compile away there.
#if compiler(>=6.4)
@available(iOS 27.0, *)
private struct LimitedWidthAware: View {
    let context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>
    let tint: Color
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimitedInWidth

    var body: some View {
        if isLimitedInWidth {
            LitSquare(tint: tint)
        } else {
            BoardCountdown(context: context, style: .compact, tint: tint)
        }
    }
}
#endif

private struct BoardCountdown: View {
    let context: ActivityViewContext<AlarmAttributes<AlarmAppMetadata>>
    let style: CountdownStyle
    let tint: Color

    var body: some View {
        switch context.state.mode {
        case .countdown(let countdown):
            if let word = LiveActivityPresentation.countdownWord(.countdown(fireDate: countdown.fireDate), now: Date(), compact: style == .compact) {
                label(word)
            } else {
                // Sized from the time left at render; AlarmKit re-renders only on a state
                // change, so this can only be too wide, never clipped. No `.numericText()`
                // transition: on system timer text it can leave digits mid-animation.
                FlapTimer(
                    fireDate: countdown.fireDate,
                    fontSize: style.fontSize,
                    tint: tint,
                    showsUnits: style == .lockScreen,
                    showsTiles: style != .compact
                )
            }
        case .paused(let paused):
            let left = LiveActivityPresentation.pausedRemaining(
                total: paused.totalCountdownDuration,
                elapsed: paused.previouslyElapsedDuration
            )
            FlapTimer(
                text: Duration.seconds(left).formatted(.time(pattern: left >= 3_600 ? .hourMinuteSecond : .minuteSecond)),
                remaining: left,
                fontSize: style.fontSize,
                tint: tint.opacity(0.6),
                showsUnits: style == .lockScreen,
                showsTiles: style != .compact
            )
        case .alert:
            label(LiveActivityPresentation.countdownWord(.alert, now: Date(), compact: style == .compact) ?? "RINGING")
        @unknown default:
            label("-")
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.custom(FlapTimer.fontName, fixedSize: style.fontSize))
            .foregroundStyle(tint)
            .lineLimit(1)
    }
}
