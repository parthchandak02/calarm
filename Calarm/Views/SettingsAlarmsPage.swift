//
//  SettingsAlarmsPage.swift
//  Calarm
//

import SwiftUI

struct SettingsAlarmsPage: View {
    @EnvironmentObject private var store: ScheduleStore
    @Environment(\.calarmTheme) private var theme
    @State private var draftResumeDay = AlarmPause.earliestResumeDay(now: .now)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(SettingsSummary.alarmsSentence(
                    offset: store.defaultAlarmOffset,
                    snooze: store.defaultSnooze,
                    vibrates: store.vibrateInsteadOfRinging || store.focusVibrate
                ))
                .font(.subheadline)
                .foregroundStyle(theme.textSecondary)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)

                BoardSectionLabel(title: "Default alarm · min before")
                FlapPicker(
                    options: AlarmOffsetOption.defaultPreferenceOptions,
                    selection: store.defaultAlarmOffset,
                    tileLabel: SettingsSummary.offsetTile,
                    accessibilityLabel: \.title,
                    onSelect: store.updateDefaultAlarmOffset
                )

                BoardSectionLabel(title: "Declined meetings")
                FlapPicker(
                    options: [false, true],
                    selection: store.ringDeclinedEvents,
                    columns: 2,
                    tileLabel: { $0 ? "RING" : "SILENT" },
                    accessibilityLabel: { $0 ? "Ring for declined meetings" : "No alarm for declined meetings" },
                    onSelect: store.updateRingDeclinedEvents
                )
                .accessibilityIdentifier("settings.alarms.ringDeclinedEvents")

                Text("Meetings you declined get no alarm unless you arm one yourself.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)

                smartArmingSection
                pauseSection
                BoardSectionLabel(title: "Tell me when an alarm moves")
                FlapPicker(
                    options: [false, true],
                    selection: store.notifyAlarmChanges,
                    columns: 2,
                    tileLabel: { $0 ? "ON" : "OFF" },
                    accessibilityLabel: { $0 ? "Notify when a calendar change moves an alarm" : "No notification when an alarm moves" },
                    onSelect: store.setNotifyAlarmChanges
                )
                .accessibilityIdentifier("settings.alarms.notifyAlarmChanges")

                Text("A quiet notification when a calendar change moves or removes an armed alarm. Settings → Status lists every change either way.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)

                BoardSectionLabel(title: "Snooze · min")
                FlapPicker(
                    options: SnoozeDurationOption.allCases,
                    selection: store.defaultSnooze,
                    tileLabel: SettingsSummary.snoozeTile,
                    accessibilityLabel: \.title,
                    onSelect: store.updateDefaultSnooze
                )

                BoardSectionLabel(title: "Ring again if unanswered · min")
                FlapPicker(
                    options: ReRingOption.allCases,
                    selection: store.reRingOption,
                    columns: ReRingOption.allCases.count,
                    tileLabel: \.tile,
                    accessibilityLabel: { $0 == .off ? "Do not ring again" : "Ring again after \($0.title)" },
                    onSelect: store.setReRingOption
                )
                .accessibilityIdentifier("settings.alarms.reRing")

                Text(SettingsSummary.reRingFootnote(store.reRingOption))
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)

                BoardSectionLabel(title: "Island · min before ring")
                FlapPicker(
                    options: LiveActivityLead.allCases,
                    selection: store.liveActivityLead,
                    columns: 5,
                    tileLabel: SettingsSummary.leadTile,
                    accessibilityLabel: {
                        switch $0 {
                        case .off: "No Live Activity"
                        case .always: "Live Activity always"
                        default: "Live Activity \($0.title)"
                        }
                    },
                    onSelect: store.setLiveActivityLead
                )
                .accessibilityIdentifier("settings.alarms.liveActivityLead")

                Text("The Live Activity appears this long before the alarm rings. OFF rings with no countdown.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)

                BoardSectionLabel(title: "Sound")
                FlapPicker(
                    options: [false, true],
                    selection: store.vibrateInsteadOfRinging,
                    columns: 2,
                    tileLabel: { $0 ? "VIBRATE" : "RING" },
                    accessibilityLabel: { $0 ? "Vibrate instead of ringing" : "Ring" },
                    onSelect: store.setVibrateInsteadOfRinging
                )
                .accessibilityIdentifier("settings.alarms.vibrateInsteadOfRinging")

                FlapPicker(
                    options: AlarmSound.allCases,
                    selection: store.alarmSound,
                    columns: 3,
                    tileLabel: \.tileLabel,
                    accessibilityLabel: { "Alarm sound \($0.title)" },
                    onSelect: { sound in
                        store.setAlarmSound(sound)
                        AlarmSoundPreview.shared.stop()
                    }
                )
                .padding(.top, 8)
                .accessibilityIdentifier("settings.alarms.sound")

                BoardButton(
                    title: "Preview \(store.alarmSound.title)",
                    systemImage: "speaker.wave.2.fill",
                    isDisabled: !AlarmSoundPreview.shared.canPreview(store.alarmSound)
                ) {
                    AlarmSoundPreview.shared.play(store.alarmSound)
                }
                .padding(.top, 10)
                .accessibilityIdentifier("settings.alarms.soundPreview")

                if store.focusVibrate {
                    Text("Vibrating now because of a Focus.")
                        .font(CalarmFont.boardDetail)
                        .foregroundStyle(theme.accent)
                        .padding(.top, 10)
                }

                Text("SYSTEM is the iPhone’s alarm sound, which has no preview. Vibrate plays no sound, whichever is chosen. iOS doesn’t let apps see the silent switch. A Focus can turn vibrate on: iOS Settings → Focus → Focus Filters → CALarm.")
                    .font(CalarmFont.boardDetail)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, CalarmTheme.rowPaddingH)
            .padding(.bottom, 24)
        }
        .boardNavigationTitle("Alarms")
        .onDisappear { AlarmSoundPreview.shared.stop() }
        .confirmationDialog(
            alignmentTitle,
            isPresented: Binding(
                get: { store.pendingDefaultAlignment != nil },
                set: { if !$0 { store.dismissDefaultAlignment() } }
            ),
            titleVisibility: .visible,
            presenting: store.pendingDefaultAlignment
        ) { offer in
            Button("Change \(offer.eventCount) event\(offer.eventCount == 1 ? "" : "s")") {
                store.applyDefaultToArmedEvents()
            }
            Button("Only new events", role: .cancel) {
                store.dismissDefaultAlignment()
            }
        } message: { offer in
            Text("\(offer.eventCount) armed event\(offer.eventCount == 1 ? " has" : "s have") a different alarm. Set \(offer.eventCount == 1 ? "it" : "all") to \(offer.offset.title)?")
        }
    }

    /// Offered only where Apple Intelligence can run; elsewhere it says why not.
    @ViewBuilder
    private var smartArmingSection: some View {
        BoardSectionLabel(title: "Smart arming · experimental")
        // Stays while on, so it can always be turned off.
        if store.smartArmingAvailability.isAvailable || store.smartArmingEnabled {
            FlapPicker(
                options: [false, true],
                selection: store.smartArmingEnabled,
                columns: 2,
                tileLabel: { $0 ? "ON" : "OFF" },
                accessibilityLabel: { $0 ? "Smart arming on" : "Smart arming off" },
                onSelect: store.setSmartArmingEnabled
            )
            .accessibilityIdentifier("settings.alarms.smartArming")
        }

        Text(store.smartArmingAvailability.isAvailable
            ? "The on-device model decides which upcoming events ring, whatever your default alarm is. The ones it picks ring at your default time (\(store.defaultAlarmOffset.enablingFallback.title)); the rest stay silent. It can be wrong, so check what it left off. Until it has checked an event, your default alarm applies. Anything you set yourself stays your call, and it learns from it. \(store.smartArmingAvailability.note)"
            : store.smartArmingAvailability.note)
            .font(CalarmFont.boardDetail)
            .foregroundStyle(theme.textSecondary)
            .padding(.top, 10)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { store.refreshSmartArmingAvailability() }

        if store.smartArmingAvailability.isAvailable, store.smartArmingEnabled {
            SmartArmingReportView(report: store.smartArmingReport)
        }
    }

    /// The day alarms resume: the pause ends at local midnight starting it.
    @ViewBuilder
    private var pauseSection: some View {
        let activeUntil = AlarmPause.activeUntil(store.pausedUntil, now: .now)
        BoardSectionLabel(title: "Pause all alarms")
        BoardLine(title: activeUntil == nil ? "Resume on" : "Paused · resume on") {
            DatePicker(
                "Resume on",
                selection: Binding(
                    get: { activeUntil ?? draftResumeDay },
                    set: { day in
                        if activeUntil == nil {
                            draftResumeDay = day
                        } else {
                            store.pauseAlarms(resumingOn: day)
                        }
                    }
                ),
                in: AlarmPause.earliestResumeDay(now: .now)...,
                displayedComponents: .date
            )
            .labelsHidden()
            .tint(theme.accent)
        }
        .accessibilityIdentifier("settings.alarms.pauseUntil")

        Group {
            if activeUntil == nil {
                BoardButton(title: "Pause alarms", systemImage: "pause.fill") {
                    store.pauseAlarms(resumingOn: draftResumeDay)
                }
            } else {
                BoardButton(title: "Resume now", systemImage: "play.fill", isProminent: true) {
                    store.resumeAllAlarms()
                }
            }
        }
        .padding(.top, 10)
        .accessibilityIdentifier("settings.alarms.pauseAction")

        Text(activeUntil.map { "No calendar alarm rings before \(AlarmPause.dayText($0)). Your alarms stay set and come back by themselves." }
            ?? "For a holiday: no calendar alarm rings before the day you pick. Your alarms stay set and come back by themselves.")
            .font(CalarmFont.boardDetail)
            .foregroundStyle(activeUntil == nil ? theme.textSecondary : theme.accent)
            .padding(.top, 10)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var alignmentTitle: String {
        guard let offer = store.pendingDefaultAlignment else { return "" }
        return "Use \(offer.offset.title) everywhere?"
    }
}
