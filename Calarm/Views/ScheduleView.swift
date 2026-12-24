//
//  ScheduleView.swift
//  Calarm
//

import AlarmKit
import EventKit
import SwiftUI
import TipKit
import UIKit

private struct EventRoute: Hashable {
    let id: String
}

private struct WhatsNewSheetItem: Identifiable {
    let releases: [WhatsNewRelease]
    var id: String { releases.map(\.version).joined(separator: ",") }
}

struct ScheduleView: View {
    @EnvironmentObject private var store: ScheduleStore
    @EnvironmentObject private var themeStore: ThemeStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.calarmTheme) private var theme

    @State private var showingSettings = false
    @State private var navigationPath = NavigationPath()
    @AppStorage(CalarmTips.generationKey) private var tipGeneration = 0
    @State private var scheduleTips = CalarmTips.scheduleGroup(generation: CalarmTips.generation)
    @AppStorage(WhatsNew.lastSeenVersionKey) private var whatsNewLastSeen = ""
    @State private var whatsNewSheetReleases: [WhatsNewRelease]?
    @AppStorage(AppUpdate.latestVersionKey) private var storeVersion = ""
    @AppStorage(AppUpdate.hiddenUntilKey) private var updateHiddenUntil = 0.0
    @Environment(\.openURL) private var openURL

    private var updateToOffer: String? {
        guard !ScreenshotMode.isEnabled,
              !AppUpdate.isHidden(until: Date(timeIntervalSince1970: updateHiddenUntil), now: Date()) else { return nil }
        return AppUpdate.available(latest: storeVersion, current: AppBuildInfo.marketingVersion)
    }

    private var whatsNewReleases: [WhatsNewRelease] {
        WhatsNew.releasesToAnnounce(
            WhatsNewLaunch.releases,
            lastSeen: whatsNewLastSeen,
            current: WhatsNewLaunch.currentVersion
        )
    }

    private var canManageAlarms: Bool {
        store.hasEventSource && !store.schedulableEvents.isEmpty
    }

    private var showsCalendarAccessPrompt: Bool {
        !store.hasEventSource
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                ScheduleHeaderBar(
                    theme: theme,
                    canManageAlarms: canManageAlarms,
                    allAlarmsEnabled: store.allAlarmsEnabled,
                    hasEnabledAlarms: store.schedulableEvents.contains(where: \.alarmEnabled),
                    canRefresh: store.hasEventSource,
                    isRefreshing: store.isLoading,
                    onTurnAllOn: {
                        BulkAlarmsTip(generation: tipGeneration).invalidate(reason: .actionPerformed)
                        store.setAllAlarmsEnabled(true)
                    },
                    onTurnAllOff: {
                        BulkAlarmsTip(generation: tipGeneration).invalidate(reason: .actionPerformed)
                        store.setAllAlarmsEnabled(false)
                    },
                    onRefresh: { Task { await store.reload() } },
                    onSettings: {
                        SettingsTip(generation: tipGeneration).invalidate(reason: .actionPerformed)
                        showingSettings = true
                    },
                    bulkTip: scheduleTips.currentTip as? BulkAlarmsTip,
                    settingsTip: scheduleTips.currentTip as? SettingsTip
                )

                statusBanners

                if let updateToOffer {
                    NoticeBanner(
                        symbolName: "arrow.down.circle",
                        title: "CALarm \(updateToOffer) is out",
                        detail: "You have \(AppBuildInfo.marketingVersion). Please update for the latest fixes.",
                        actionTitle: "Update in the App Store",
                        actionIdentifier: "update.open",
                        onAction: { openURL(AppUpdate.storeURL) },
                        onDismiss: {
                            withAnimation { AppUpdateChecker.hideForADay() }
                        }
                    )
                    .accessibilityIdentifier("update.banner")
                    .transition(.opacity)
                } else if !whatsNewReleases.isEmpty {
                    WhatsNewBanner(
                        releases: whatsNewReleases,
                        onOpen: {
                            whatsNewSheetReleases = whatsNewReleases
                            WhatsNewLaunch.markSeen()
                        },
                        onDismiss: {
                            withAnimation { WhatsNewLaunch.markSeen() }
                        }
                    )
                    .transition(.opacity)
                }

                if !showsCalendarAccessPrompt {
                    NextAlarmBoard(rings: store.upcomingRings, pausedUntil: store.pausedUntil) { eventID in
                        navigationPath.append(EventRoute(id: eventID))
                    }
                }

                ZStack {
                    theme.background.ignoresSafeArea()

                    Group {
                        if showsCalendarAccessPrompt {
                            accessPrompt
                        } else if store.events.isEmpty && !store.isLoading {
                            emptyState
                        } else {
                            scheduleList
                        }
                    }
                }
            }
            .background(theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSettings) {
                SettingsSheet()
                .environmentObject(store)
                .environmentObject(themeStore)
            }
            .sheet(item: Binding(
                get: { whatsNewSheetReleases.map(WhatsNewSheetItem.init) },
                set: { whatsNewSheetReleases = $0?.releases }
            )) { item in
                WhatsNewSheet(releases: item.releases)
                    .environment(\.calarmTheme, theme)
            }
            .navigationDestination(for: EventRoute.self) { route in
                EventDetailView(eventID: route.id)
                    .environmentObject(store)
                    .environmentObject(themeStore)
            }
            .overlay {
                if store.isLoading && store.events.isEmpty {
                    ProgressView()
                        .tint(theme.accent)
                }
            }
            .confirmationDialog(
                "Turn on all alarms?",
                isPresented: $store.showBulkEnableConfirmation,
                titleVisibility: .visible
            ) {
                Button("Use 10 minutes before") {
                    store.confirmBulkEnableWithFallback()
                }
                Button("Cancel", role: .cancel) {
                    store.cancelBulkEnableConfirmation()
                }
            } message: {
                Text("Your default is “No alarm.” Turn on all upcoming events with a 10-minute reminder?")
            }
            .alert(
                "Event unavailable",
                isPresented: Binding(
                    get: { store.deepLinkFailureMessage != nil },
                    set: { if !$0 { store.acknowledgeEventDeepLink() } }
                )
            ) {
                Button("OK", role: .cancel) {
                    store.acknowledgeEventDeepLink()
                }
            } message: {
                Text(store.deepLinkFailureMessage ?? "")
            }
        }
        .font(CalarmFont.body)
        .calarmTipStyle(theme)
        .accessibilityIdentifier("schedule.screen")
        .onAppear {
            applyScreenshotSceneIfNeeded()
            presentPendingEventDeepLinkIfNeeded()
        }
        .onChange(of: tipGeneration) { _, generation in
            scheduleTips = CalarmTips.scheduleGroup(generation: generation)
        }
        .onChange(of: store.schedulableEvents.contains(where: \.alarmEnabled)) { _, hasArmed in
            if hasArmed {
                ArmAlarmTip(generation: tipGeneration).invalidate(reason: .actionPerformed)
            }
        }
        .onChange(of: navigationPath.isEmpty) { _, isEmpty in
            if !isEmpty {
                OpenEventTip(generation: tipGeneration).invalidate(reason: .actionPerformed)
            }
        }
        .onChange(of: store.pendingEventDeepLinkID) { _, _ in
            presentPendingEventDeepLinkIfNeeded()
        }
        .onChange(of: store.eventsIdentityToken) { _, _ in
            presentPendingEventDeepLinkIfNeeded()
            store.resolveDeepLinkIfNeeded()
        }
        .onChange(of: store.isLoading) { _, isLoading in
            if !isLoading {
                store.resolveDeepLinkIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var statusBanners: some View {
        VStack(spacing: 0) {
            if store.alarmAuthorization == .denied {
                permissionBanner(
                    title: "Alarm permission is off",
                    message: "Enable Alarms for CALarm in Settings to schedule countdown alarms.",
                    actionTitle: "Open Settings"
                ) {
                    openSettings()
                }
            }

            if let syncError = store.googleSyncErrorMessage {
                permissionBanner(
                    title: "Google Calendar sync failed",
                    message: syncError,
                    actionTitle: "Dismiss"
                ) {
                    store.clearGoogleSyncError()
                }
            }

            if let syncError = store.outlookSyncErrorMessage {
                permissionBanner(
                    title: "Outlook sync failed",
                    message: syncError,
                    actionTitle: "Dismiss"
                ) {
                    store.clearOutlookSyncError()
                }
            }

            if !store.scheduleFailures.isEmpty {
                let failure = store.scheduleFailures.first!
                let title = store.scheduleFailures.count > 1
                    ? "Couldn’t schedule \(store.scheduleFailures.count) alarms"
                    : "Couldn’t schedule an alarm"
                permissionBanner(
                    title: title,
                    message: "\(failure.eventTitle): \(failure.message)",
                    actionTitle: "Dismiss"
                ) {
                    store.clearScheduleFailures()
                }
            }
        }
    }

    private func permissionBanner(
        title: String,
        message: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(CalarmFont.captionSemibold)
                .foregroundStyle(theme.textPrimary)
            Text(message)
                .font(CalarmFont.caption)
                .foregroundStyle(theme.textSecondary)
            Button(actionTitle, action: action)
                .font(CalarmFont.captionSemibold)
                .foregroundStyle(theme.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalarmTheme.rowPaddingH)
        .padding(.vertical, 10)
        .background(theme.surfaceStroke.opacity(0.35))
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func presentPendingEventDeepLinkIfNeeded() {
        guard let pendingID = store.pendingEventDeepLinkID else { return }
        let resolved: ScheduleEvent? = {
            if let route = store.pendingDeepLinkRoute {
                return store.event(matching: route)
            }
            return store.event(with: pendingID)
        }()
        guard let event = resolved else { return }
        navigationPath.append(EventRoute(id: event.id))
        store.acknowledgeEventDeepLink()
    }

    private func applyScreenshotSceneIfNeeded() {
        guard ScreenshotMode.isEnabled else { return }
        switch ScreenshotMode.scene {
        case .schedule:
            break
        case .settings:
            showingSettings = true
        case .eventDetail, .addAlarm:
            navigationPath.append(EventRoute(id: ScreenshotDemoData.featuredEventID))
        }
    }

    private var tipAnchorEventID: String? {
        store.groupedDays.lazy
            .flatMap(\.events)
            .first(where: \.isEventUpcoming)?
            .id
    }

    private var scheduleList: some View {
        let anchorID = tipAnchorEventID
        let missedIDs = store.missedOccurrenceIDs
        return ScrollViewReader { proxy in
            List {
                ForEach(store.groupedDays) { day in
                    Section {
                        ForEach(day.events) { event in
                            EventRow(
                                event: event,
                                isNextAlarm: store.nextUpcomingAlarm?.id == event.id,
                                hasTooSoonWarning: store.tooSoonWarnings.contains(event.id),
                                hasMissedAlarm: missedIDs.contains(event.id),
                                smartMark: store.smartArmingMark(for: event.id),
                                isSkippedInSeries: !event.alarmEnabled && store.isSkippedInSeries(event.id),
                                armTip: event.id == anchorID ? scheduleTips.currentTip as? ArmAlarmTip : nil,
                                openTip: event.id == anchorID ? scheduleTips.currentTip as? OpenEventTip : nil,
                                onOpen: { navigationPath.append(EventRoute(id: event.id)) },
                                onToggle: { store.toggleAlarm(for: event.id) }
                            )
                            .listRowInsets(rowInsets)
                            .listRowSeparatorTint(theme.surfaceStroke.opacity(0.6))
                        }
                    } header: {
                        BoardDayLabel(
                            parts: DepartureBoard.dayParts(for: day.date, now: .now),
                            accessibilityTitle: DepartureBoard.dayTitle(for: day.date, now: .now)
                        )
                        .listRowInsets(EdgeInsets())
                    }
                }
            }
            .listStyle(.plain)
            .listSectionSpacing(0)
            .scrollContentBackground(.hidden)
            .refreshable {
                await store.reload()
            }
            .accessibilityIdentifier("schedule.list")
            .id(themeStore.themeToken)
            .onChange(of: tipGeneration) { _, _ in
                if let anchorID {
                    withAnimation { proxy.scrollTo(anchorID, anchor: .center) }
                }
            }
        }
    }

    private var rowInsets: EdgeInsets {
        EdgeInsets(top: 0, leading: CalarmTheme.rowPaddingH, bottom: 0, trailing: CalarmTheme.rowPaddingH - 12)
    }

    private var accessPrompt: some View {
        VStack(spacing: 0) {
            TipView(ConnectCalendarTip(generation: tipGeneration))
                .tipBackground(theme.surfaceStroke.opacity(0.35))
                .padding(.horizontal, CalarmTheme.rowPaddingH)
                .padding(.top, 12)
            accessPromptContent
        }
    }

    private var accessPromptContent: some View {
        ContentUnavailableView {
            Label(accessPromptTitle, systemImage: accessPromptSymbol)
        } description: {
            Text(accessPromptMessage)
        } actions: {
            if store.authorizationStatus == .denied {
                Button("Open Settings", action: openSettings)
                    .font(CalarmFont.bodyMedium)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accent)
            } else {
                Button("Allow Calendar Access") {
                    Task { await store.requestCalendarAccess() }
                }
                .font(CalarmFont.bodyMedium)
                .buttonStyle(.borderedProminent)
                .tint(theme.accent)

                Button("Connect Google or Outlook in Settings") {
                    showingSettings = true
                }
                .font(CalarmFont.subheadline)
                .foregroundStyle(theme.accent)
            }
        }
        .padding()
    }

    private var accessPromptSymbol: String {
        store.authorizationStatus == .denied ? "calendar.badge.exclamationmark" : "calendar"
    }

    private var accessPromptTitle: String {
        if store.authorizationStatus == .denied {
            return "Calendar access is off"
        }
        return "See your week at a glance"
    }

    private var accessPromptMessage: String {
        if store.authorizationStatus == .denied {
            return "Enable calendar access in Settings to see your schedule and set event alarms."
        }
        return "CALarm shows upcoming calendar events. Turn on an alarm per event when you want a reminder."
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No upcoming events", systemImage: "calendar.badge.clock")
        } description: {
            Text("Nothing scheduled in the selected calendar window.")
        } actions: {
            Button("Refresh") {
                Task { await store.reload() }
            }
            .font(CalarmFont.bodyMedium)
            .buttonStyle(.borderedProminent)
            .tint(theme.accent)

            Button("Choose calendars in Settings") {
                showingSettings = true
            }
            .font(CalarmFont.subheadline)
            .foregroundStyle(theme.accent)
        }
    }
}

private struct EventRow: View {
    @Environment(\.calarmTheme) private var theme

    let event: ScheduleEvent
    let isNextAlarm: Bool
    let hasTooSoonWarning: Bool
    let hasMissedAlarm: Bool
    var smartMark: SmartArmingMark?
    var isSkippedInSeries = false
    var armTip: ArmAlarmTip?
    var openTip: OpenEventTip?
    let onOpen: () -> Void
    let onToggle: () -> Void

    private var label: String {
        DepartureBoard.rowLabel(for: event, tooSoon: hasTooSoonWarning, missed: hasMissedAlarm, skipped: isSkippedInSeries)
    }

    private var labelColor: Color {
        if hasMissedAlarm { return theme.destructive }
        if hasTooSoonWarning || event.isReminderPassed { return theme.warning }
        if event.canScheduleAlarm { return theme.accent }
        return theme.textSecondary
    }

    private var rowColor: Color {
        isNextAlarm ? theme.accent : theme.textPrimary
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    Text(CalarmTheme.eventTimeString(event.startDate))
                        .font(CalarmFont.time)
                        .foregroundStyle(rowColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: CalarmTheme.timeColumnWidth, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(CalarmFont.boardTitle)
                            .foregroundStyle(rowColor)
                            .lineLimit(1)
                        if let smartMark {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(smartMark.armed ? theme.accent : theme.textSecondary)
                                Text(smartMark.rowText)
                                    .foregroundStyle(theme.textSecondary)
                                    .lineLimit(2)
                            }
                            .font(CalarmFont.boardDetail)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text(label)
                        .font(CalarmFont.boardDetail)
                        .foregroundStyle(labelColor)
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(event.title), \(CalarmTheme.eventTimeString(event.startDate)), \(hasMissedAlarm ? "alarm missed" : isSkippedInSeries ? "skipped this time" : event.alarmSummary)\(smartMark.map { ", \($0.spoken)" } ?? "")")
            }
            .buttonStyle(.plain)
            .popoverTip(openTip, arrowEdge: .top)

            ArmSquareToggle(isOn: event.alarmEnabled, label: "Alarm for \(event.title)", onToggle: onToggle)
                .popoverTip(armTip, arrowEdge: .top)
        }
        .opacity(event.isEventUpcoming ? 1 : 0.4)
        .listRowBackground(Color.clear)
    }
}
