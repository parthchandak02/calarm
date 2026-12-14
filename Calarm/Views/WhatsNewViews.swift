//
//  WhatsNewViews.swift
//  Calarm
//

import SwiftUI

/// Loads the changelog once and seeds the stored version on the first launch that has this
/// feature. Rules in `WhatsNew`.
@MainActor
enum WhatsNewLaunch {
    static let releases = WhatsNew.load()

    static var currentVersion: String { AppBuildInfo.marketingVersion }

    /// Runs in `CalarmApp.init`, before any permission prompt, so a fresh install is told
    /// nothing and someone updating from a version without this feature still is.
    static func seedIfNeeded(defaults: UserDefaults = .standard) {
        guard defaults.string(forKey: WhatsNew.lastSeenVersionKey) == nil else { return }
        let lastSeen = ScreenshotMode.isEnabled
            ? currentVersion
            : WhatsNew.initialLastSeen(
                isReturningUser: CalarmTips.isReturningUser(),
                current: currentVersion,
                releases: releases
            )
        defaults.set(lastSeen, forKey: WhatsNew.lastSeenVersionKey)
    }

    static func markSeen(defaults: UserDefaults = .standard) {
        defaults.set(currentVersion, forKey: WhatsNew.lastSeenVersionKey)
    }
}

/// A small card under the schedule header after an update: thanks, the first few headlines,
/// and a link to the rest. Closing it or opening the notes marks this version seen.
struct WhatsNewBanner: View {
    @Environment(\.calarmTheme) private var theme

    let releases: [WhatsNewRelease]
    let onOpen: () -> Void
    let onDismiss: () -> Void

    private var headlines: String {
        let titles = releases.flatMap(\.notes).map(\.title)
        let shown = titles.prefix(2).joined(separator: " · ")
        return titles.count > 2 ? "\(shown) · +\(titles.count - 2) more" : shown
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .font(.subheadline)
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Thanks for updating to \(WhatsNewLaunch.currentVersion)")
                    .font(CalarmFont.captionSemibold)
                    .foregroundStyle(theme.textPrimary)
                Text(headlines)
                    .font(CalarmFont.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
                Button("See what’s new", action: onOpen)
                    .font(CalarmFont.captionSemibold)
                    .foregroundStyle(theme.accent)
                    .accessibilityIdentifier("whatsNew.open")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, CalarmTheme.rowPaddingH)
        .padding(.vertical, 10)
        .background(theme.surfaceStroke.opacity(0.35))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("whatsNew.banner")
    }
}

/// Every version's notes, newest first: Settings → What's new, and the banner's sheet.
struct WhatsNewList: View {
    @Environment(\.calarmTheme) private var theme

    let releases: [WhatsNewRelease]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if releases.isEmpty {
                Text("Nothing here yet.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 18)
            }
            ForEach(releases) { release in
                BoardSectionLabel(title: "\(release.version) · \(WhatsNew.displayDate(release.date))")
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(release.notes) { note in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle()
                                .fill(theme.accent)
                                .frame(width: 6, height: 6)
                                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.title)
                                    .font(CalarmFont.boardTitle)
                                    .foregroundStyle(theme.textPrimary)
                                Text(note.detail)
                                    .font(CalarmFont.boardDetail)
                                    .foregroundStyle(theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }
}

/// Settings → What's new.
struct WhatsNewPage: View {
    var body: some View {
        ScrollView {
            WhatsNewList(releases: WhatsNewLaunch.releases)
                .padding(.horizontal, CalarmTheme.rowPaddingH)
                .padding(.bottom, 24)
        }
        .boardNavigationTitle("What’s new")
        .accessibilityIdentifier("settings.whatsNew")
    }
}

/// Opened from the banner: only the versions this update brought.
struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calarmTheme) private var theme

    let releases: [WhatsNewRelease]

    var body: some View {
        NavigationStack {
            ScrollView {
                WhatsNewList(releases: releases)
                    .padding(.horizontal, CalarmTheme.rowPaddingH)
                    .padding(.bottom, 24)
            }
            .background(SettingsBackdrop())
            .boardNavigationTitle("What’s new")
            .calarmTransparentToolbarChrome(theme: theme)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .tint(theme.accent)
        .calarmNavigationStyle(theme: theme, isTransparent: true)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground { SettingsBackdrop() }
    }
}
