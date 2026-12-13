//
//  SettingsCalendarsPage.swift
//  Calarm
//

import EventKit
import SwiftUI
import UIKit

struct SettingsCalendarsPage: View {
    @EnvironmentObject private var store: ScheduleStore
    @Environment(\.calarmTheme) private var theme

    @State private var isConnectingGoogle = false
    @State private var googleConnectError: String?
    @State private var isConnectingOutlook = false
    @State private var outlookConnectError: String?

    private var google: GoogleCalendarService { store.googleCalendarService }
    private var outlook: OutlookCalendarService { store.outlookCalendarService }
    private var outlookBulkAction: CalendarBulkAction? {
        CalendarSelectionPolicy.bulkAction(enabledStates: outlook.availableCalendars.map { outlook.isCalendarEnabled($0.id) })
    }
    private var eventKitCalendars: [CalendarSummary] { store.calendarService.availableCalendars }
    private var googleBulkAction: CalendarBulkAction? {
        CalendarSelectionPolicy.bulkAction(enabledStates: google.availableCalendars.map { google.isCalendarEnabled($0.id) })
    }
    private var eventKitBulkAction: CalendarBulkAction? {
        CalendarSelectionPolicy.bulkAction(enabledStates: eventKitCalendars.map(\.isEnabled))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                googleSection
                outlookSection
                eventKitSection

                Text(CalendarSelectionPolicy.countsFootnote(fetchDays: AlarmOffsetOption.recommendedCalendarFetchDays))
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, CalarmTheme.rowPaddingH)
            .padding(.bottom, 24)
        }
        .boardNavigationTitle("Calendars")
        .alert("Google Calendar", isPresented: Binding(
            get: { googleConnectError != nil },
            set: { if !$0 { googleConnectError = nil } }
        )) {
            Button("OK", role: .cancel) { googleConnectError = nil }
        } message: {
            Text(googleConnectError ?? "")
        }
        .alert("Outlook", isPresented: Binding(
            get: { outlookConnectError != nil },
            set: { if !$0 { outlookConnectError = nil } }
        )) {
            Button("OK", role: .cancel) { outlookConnectError = nil }
        } message: {
            Text(outlookConnectError ?? "")
        }
    }

    @ViewBuilder
    private var googleSection: some View {
        if google.isConnected {
            BoardSectionLabel(title: "Google · \(google.connectedEmail ?? "connected")")
            if google.availableCalendars.isEmpty {
                BoardLine(title: "Loading Google calendars…", value: "")
            } else {
                ForEach(google.availableCalendars) { calendar in
                    let isOn = google.isCalendarEnabled(calendar.id)
                    calendarLine(
                        title: calendar.title,
                        color: nil,
                        isBusyOnly: calendar.isBusyOnly,
                        count: eventCount(source: .google, calendarTitle: calendar.title),
                        isOn: isOn
                    ) {
                        google.setCalendarEnabled(calendar.id, enabled: !isOn)
                        Task { await store.reload(reportingAlarmChanges: false) }
                    }
                }
            }
            HStack(spacing: 16) {
                Button("Sync now") { Task { await store.reload() } }
                    .foregroundStyle(theme.accent)
                if let action = googleBulkAction {
                    bulkButton(action, identifier: "settings.calendars.google.bulk") {
                        google.setAllCalendarsEnabled(action.enables)
                    }
                }
                Button("Disconnect", role: .destructive) { store.disconnectGoogleCalendar() }
                    .foregroundStyle(theme.destructive)
                Spacer()
            }
            .font(CalarmFont.boardDetail)
            .frame(minHeight: CalarmTheme.minimumTouchTarget)
        } else {
            BoardSectionLabel(title: "Google")
            if GoogleOAuthConfig.isConfigured {
                Button(action: connectGoogle) {
                    BoardLine(
                        title: isConnectingGoogle ? "Connecting…" : "Connect Google Calendar",
                        detail: "Faster updates than iOS Calendar sync",
                        value: "",
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .disabled(isConnectingGoogle)
            } else {
                Text("Add GoogleService-Info.plist to enable Google Calendar. See scripts/setup-google-oauth.sh.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var outlookSection: some View {
        if outlook.isWanted {
            BoardSectionLabel(title: "Outlook · \(outlook.connectedAccount ?? "connected")")
            if !outlook.isConnected {
                Button(action: connectOutlook) {
                    BoardLine(
                        title: isConnectingOutlook ? "Connecting…" : "Sign in to Outlook again",
                        detail: "Showing the last events CALarm saw until you do",
                        value: "",
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .disabled(isConnectingOutlook)
            } else if outlook.availableCalendars.isEmpty {
                BoardLine(title: "Loading Outlook calendars…", value: "")
            } else {
                ForEach(outlook.availableCalendars) { calendar in
                    let isOn = outlook.isCalendarEnabled(calendar.id)
                    calendarLine(
                        title: calendar.title,
                        color: CalendarColor.color(fromHex: calendar.colorHex),
                        isBusyOnly: false,
                        count: eventCount(source: .outlook, calendarTitle: calendar.title),
                        isOn: isOn
                    ) {
                        outlook.setCalendarEnabled(calendar.id, enabled: !isOn)
                        Task { await store.reload(reportingAlarmChanges: false) }
                    }
                }
            }
            HStack(spacing: 16) {
                if outlook.isConnected {
                    Button("Sync now") { Task { await store.reload() } }
                        .foregroundStyle(theme.accent)
                    if let action = outlookBulkAction {
                        bulkButton(action, identifier: "settings.calendars.outlook.bulk") {
                            outlook.setAllCalendarsEnabled(action.enables)
                        }
                    }
                }
                Button("Disconnect", role: .destructive) { store.disconnectOutlookCalendar() }
                    .foregroundStyle(theme.destructive)
                Spacer()
            }
            .font(CalarmFont.boardDetail)
            .frame(minHeight: CalarmTheme.minimumTouchTarget)
        } else if MicrosoftOAuthConfig.isConfigured {
            BoardSectionLabel(title: "Outlook")
            Button(action: connectOutlook) {
                BoardLine(
                    title: isConnectingOutlook ? "Connecting…" : "Connect Outlook Calendar",
                    detail: "Outlook.com, Hotmail and Microsoft 365",
                    value: "",
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)
            .disabled(isConnectingOutlook)
        }
    }

    @ViewBuilder
    private var eventKitSection: some View {
        BoardSectionLabel(title: "iOS calendars")
        if eventKitCalendars.isEmpty {
            Text(store.authorizationStatus == .fullAccess ? "No calendars found." : "Grant calendar access to choose calendars.")
                .font(CalarmFont.boardDetail)
                .foregroundStyle(theme.textSecondary)
        } else {
            ForEach(eventKitCalendars) { calendar in
                calendarLine(
                    title: calendar.title,
                    color: CalendarColor.color(fromHex: calendar.colorHex),
                    isBusyOnly: false,
                    count: eventCount(source: .eventKit, calendarTitle: calendar.title),
                    isOn: calendar.isEnabled
                ) {
                    store.calendarService.setCalendarEnabled(calendar.id, enabled: !calendar.isEnabled)
                    Task { await store.reload(reportingAlarmChanges: false) }
                }
            }
            if let action = eventKitBulkAction {
                HStack(spacing: 16) {
                    bulkButton(action, identifier: "settings.calendars.ios.bulk") {
                        store.calendarService.setAllCalendarsEnabled(action.enables)
                    }
                    Spacer()
                }
                .font(CalarmFont.boardDetail)
                .frame(minHeight: CalarmTheme.minimumTouchTarget)
            }
            if !google.isConnected && !outlook.isConnected {
                Text("Without Google or Outlook, iOS syncs these on its own schedule, often minutes behind.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 10)
            }
        }
    }

    private func calendarLine(
        title: String,
        color: Color?,
        isBusyOnly: Bool,
        count: Int,
        isOn: Bool,
        onToggle: @escaping () -> Void
    ) -> some View {
        BoardLine(title: title, dotColor: color) {
            HStack(spacing: 8) {
                if isBusyOnly {
                    Text("BUSY")
                        .font(CalarmFont.boardLabel)
                        .tracking(1.5)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .overlay {
                            RoundedRectangle(cornerRadius: 4).strokeBorder(theme.surfaceStroke, lineWidth: 1)
                        }
                }
                Text(isOn ? "\(count)" : "—")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(isOn ? theme.accent : theme.textSecondary)
                    .monospacedDigit()
                    .accessibilityLabel(isOn ? "\(count) upcoming events" : "Off")
                ArmSquareToggle(isOn: isOn, label: title, onToggle: onToggle)
            }
        }
    }

    private func bulkButton(
        _ action: CalendarBulkAction,
        identifier: String,
        apply: @escaping () -> Void
    ) -> some View {
        Button(action.title) {
            apply()
            Task { await store.reload(reportingAlarmChanges: false) }
        }
        .foregroundStyle(theme.accent)
        .accessibilityIdentifier(identifier)
    }

    private func eventCount(source: CalendarSource, calendarTitle: String) -> Int {
        CalendarSelectionPolicy.upcomingCount(in: store.events, source: source, calendarTitle: calendarTitle, now: Date())
    }

    private func connectOutlook() {
        isConnectingOutlook = true
        Task {
            do {
                try await store.connectOutlookCalendar()
            } catch OutlookCalendarAPIError.cancelled {
                // The user closed the sign-in sheet; nothing to report.
            } catch {
                outlookConnectError = error.localizedDescription
            }
            isConnectingOutlook = false
        }
    }

    private func connectGoogle() {
        guard let presenter = UIApplication.shared.calarmTopViewController else {
            googleConnectError = "Could not present Google sign-in."
            return
        }
        isConnectingGoogle = true
        Task {
            do {
                try await store.connectGoogleCalendar(from: presenter)
            } catch {
                googleConnectError = error.localizedDescription
            }
            isConnectingGoogle = false
        }
    }
}
