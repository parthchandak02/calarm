//
//  EventAlarmPreferences.swift
//  Calarm
//

import EventKit
import Foundation

struct EventOverride: Codable, Equatable {
    /// `nil` = no per-event override (use default-for-new-events policy).
    /// `[]` = user explicitly turned alarms off for this event.
    var alarmOffsets: [String]?
    /// Offsets preserved when the user pauses alarms from the schedule list.
    var pausedAlarmOffsets: [String]?
    /// Legacy single-offset storage (migrated on read).
    var legacyOffsetMinutes: Int?
    var legacyEnabled: Bool?
    /// The user armed this event by hand although they declined it, so it rings anyway.
    var ringWhenDeclined: Bool?
}

/// Declined meetings ring only when the user asks: the setting for all of them, or arming
/// one by hand. The owner's call (2026-12-02), deliberately not fail-open: a declined
/// meeting is one the user said they will not attend, and its alarm was pure noise.
enum DeclinedEventPolicy {
    nonisolated static func offsets(
        _ offsets: [AlarmOffsetOption],
        isDeclined: Bool,
        ringDeclinedEvents: Bool,
        armedByHand: Bool
    ) -> [AlarmOffsetOption] {
        guard isDeclined, !ringDeclinedEvents, !armedByHand else { return offsets }
        return []
    }
}

@MainActor
final class EventAlarmPreferences {
    init() {}

    var defaultAlarmOffset: AlarmOffsetOption {
        get {
            if let raw = CalarmPersistence.string(forKey: CalarmPersistence.Key.defaultAlarmOffset),
               let value = AlarmOffsetOption(rawValue: raw) {
                return value
            }
            if CalarmPersistence.objectExists(forKey: CalarmPersistence.Key.legacyDefaultOffsetMinutes) {
                return AlarmOffsetOption.nearest(
                    toMinutes: CalarmPersistence.integer(forKey: CalarmPersistence.Key.legacyDefaultOffsetMinutes)
                )
            }
            return .noAlarm
        }
        set {
            CalarmPersistence.setString(newValue.rawValue, forKey: CalarmPersistence.Key.defaultAlarmOffset)
        }
    }

    var ringDeclinedEvents: Bool {
        get { CalarmPersistence.bool(forKey: CalarmPersistence.Key.ringDeclinedEvents) }
        set { CalarmPersistence.setBool(newValue, forKey: CalarmPersistence.Key.ringDeclinedEvents) }
    }

    /// Settings → Alarms → Pause all alarms. Withholds rings only; per-event settings stay.
    var pausedUntil: Date? {
        get { AlarmPause.persistedUntil }
        set { AlarmPause.persistedUntil = newValue }
    }

    /// What actually rings for an event: its stored or default offsets after the
    /// declined-meeting rule. `alarmOffsets(for:)` stays the raw stored value.
    func effectiveAlarmOffsets(for occurrenceID: String, isDeclined: Bool) -> [AlarmOffsetOption] {
        SmartArming.offsets(
            baseAlarmOffsets(for: occurrenceID, isDeclined: isDeclined),
            hasUserChoice: hasOverride(for: occurrenceID),
            isDeclined: isDeclined,
            enabled: smartArmingEnabled,
            decision: smartArmingDecisions[occurrenceID],
            autoOffset: defaultAlarmOffset.enablingFallback
        )
    }

    /// What rings without the model: stored or default offsets after the declined rule.
    private func baseAlarmOffsets(for occurrenceID: String, isDeclined: Bool) -> [AlarmOffsetOption] {
        DeclinedEventPolicy.offsets(
            alarmOffsets(for: occurrenceID),
            isDeclined: isDeclined,
            ringDeclinedEvents: ringDeclinedEvents,
            armedByHand: overrides(for: occurrenceID).ringWhenDeclined == true
        )
    }

    // MARK: Smart arming

    var smartArmingEnabled: Bool {
        get { CalarmPersistence.bool(forKey: CalarmPersistence.Key.smartArmingEnabled) }
        set { CalarmPersistence.setBool(newValue, forKey: CalarmPersistence.Key.smartArmingEnabled) }
    }

    var smartArmingDecisions: [String: SmartArmingDecision] {
        get { CalarmPersistence.decode([String: SmartArmingDecision].self, forKey: CalarmPersistence.Key.smartArmingDecisions) ?? [:] }
        set {
            if newValue.isEmpty {
                CalarmPersistence.remove(forKey: CalarmPersistence.Key.smartArmingDecisions)
            } else {
                CalarmPersistence.encode(newValue, forKey: CalarmPersistence.Key.smartArmingDecisions)
            }
        }
    }

    var smartArmingExamples: [SmartArmingExample] {
        get { CalarmPersistence.decode([SmartArmingExample].self, forKey: CalarmPersistence.Key.smartArmingExamples) ?? [] }
        set { CalarmPersistence.encode(newValue, forKey: CalarmPersistence.Key.smartArmingExamples) }
    }

    /// The model's reason, only while its arm is what actually rings.
    func smartArmReason(for occurrenceID: String, isDeclined: Bool) -> String? {
        let decision = smartArmingDecisions[occurrenceID]
        guard SmartArming.applies(
            baseOffsetsEmpty: baseAlarmOffsets(for: occurrenceID, isDeclined: isDeclined).isEmpty,
            hasUserChoice: hasOverride(for: occurrenceID),
            isDeclined: isDeclined,
            enabled: smartArmingEnabled,
            decision: decision
        ) else { return nil }
        return decision?.reason
    }

    /// Whether the event rings without the model, for choosing what to ask it about.
    func isArmedWithoutModel(_ occurrenceID: String, isDeclined: Bool) -> Bool {
        !baseAlarmOffsets(for: occurrenceID, isDeclined: isDeclined).isEmpty
    }

    func recordSmartArmingChoice(title: String, armed: Bool) {
        guard smartArmingEnabled else { return }
        smartArmingExamples = SmartArming.recording(SmartArmingExample(title: title, armed: armed), into: smartArmingExamples)
    }

    func markArmedByHandWhileDeclined(_ occurrenceID: String) {
        var override = overrides(for: occurrenceID)
        override.ringWhenDeclined = true
        save(override, for: occurrenceID)
    }

    var defaultSnooze: SnoozeDurationOption {
        get {
            let minutes = CalarmPersistence.objectExists(forKey: CalarmPersistence.Key.defaultSnoozeMinutes)
                ? CalarmPersistence.integer(forKey: CalarmPersistence.Key.defaultSnoozeMinutes)
                : SnoozeDurationOption.fiveMinutes.rawValue
            return SnoozeDurationOption(rawValue: minutes) ?? .fiveMinutes
        }
        set {
            CalarmPersistence.setInteger(newValue.rawValue, forKey: CalarmPersistence.Key.defaultSnoozeMinutes)
        }
    }

    /// Copy legacy bare `eventIdentifier` overrides to each in-window occurrence, then remove legacy keys.
    func migrateLegacyKeys(for ekEvents: [EKEvent]) {
        var all = allOverrides()
        let legacyKeys = all.keys.filter { EventOccurrenceID.isLegacyBareIdentifier($0) }
        guard !legacyKeys.isEmpty else { return }

        for legacyKey in legacyKeys {
            guard let override = all[legacyKey] else { continue }
            let matching = ekEvents.filter { $0.eventIdentifier == legacyKey }
            // Keep unmatched legacy keys until an in-window EKEvent appears.
            guard !matching.isEmpty else { continue }
            for ekEvent in matching {
                guard let eventIdentifier = ekEvent.eventIdentifier else { continue }
                let occurrence = EventOccurrenceID(eventIdentifier: eventIdentifier, startDate: ekEvent.startDate)
                if all[occurrence.rawValue] == nil {
                    all[occurrence.rawValue] = override
                }
            }
            all.removeValue(forKey: legacyKey)
        }
        persist(all)
    }

    func alarmOffsets(for occurrenceID: String) -> [AlarmOffsetOption] {
        let override = overrides(for: occurrenceID)
        var flagsOnly = override
        flagsOnly.ringWhenDeclined = nil
        let hasStoredOverride = allOverrides()[occurrenceID] != nil && flagsOnly != EventOverride()

        if let rawValues = override.alarmOffsets {
            return rawValues.compactMap(AlarmOffsetOption.init(rawValue:))
        }
        if override.legacyEnabled == true, let minutes = override.legacyOffsetMinutes {
            return [AlarmOffsetOption.nearest(toMinutes: minutes)]
        }
        if override.legacyEnabled == true {
            return defaultOffsetsForNewEvents
        }
        if hasStoredOverride {
            return []
        }
        return defaultOffsetsForNewEvents
    }

    private var defaultOffsetsForNewEvents: [AlarmOffsetOption] {
        if defaultAlarmOffset == .noAlarm {
            return []
        }
        return [defaultAlarmOffset]
    }

    func setAlarmOffsets(_ offsets: [AlarmOffsetOption], for occurrenceID: String) {
        var override = overrides(for: occurrenceID)
        override.legacyEnabled = nil
        override.legacyOffsetMinutes = nil
        let unique = offsets.reduce(into: [AlarmOffsetOption]()) { result, offset in
            if offset.isSchedulable, !result.contains(offset) {
                result.append(offset)
            }
        }
        override.alarmOffsets = unique.map(\.rawValue)
        save(override, for: occurrenceID)
    }

    func addAlarmOffset(_ offset: AlarmOffsetOption, for occurrenceID: String) {
        var current = alarmOffsets(for: occurrenceID)
        guard !current.contains(offset) else { return }
        current.append(offset)
        setAlarmOffsets(current, for: occurrenceID)
    }

    func removeAlarmOffset(_ offset: AlarmOffsetOption, for occurrenceID: String) {
        let current = alarmOffsets(for: occurrenceID).filter { $0 != offset }
        setAlarmOffsets(current, for: occurrenceID)
    }

    func hasPausedAlarms(for occurrenceID: String) -> Bool {
        guard let paused = allOverrides()[occurrenceID]?.pausedAlarmOffsets else { return false }
        return !paused.isEmpty
    }

    /// Pause alarms but preserve configured offsets for a later resume.
    func pauseAlarms(for occurrenceID: String) {
        let current = alarmOffsets(for: occurrenceID)
        var override = overrides(for: occurrenceID)
        override.legacyEnabled = nil
        override.legacyOffsetMinutes = nil
        override.pausedAlarmOffsets = current.map(\.rawValue)
        override.alarmOffsets = []
        save(override, for: occurrenceID)
    }

    /// Restore alarms from paused offsets, or apply the default enabling offset.
    func resumeAlarms(for occurrenceID: String, defaultOffset: AlarmOffsetOption) {
        var override = overrides(for: occurrenceID)
        override.legacyEnabled = nil
        override.legacyOffsetMinutes = nil
        if let paused = override.pausedAlarmOffsets, !paused.isEmpty {
            override.alarmOffsets = paused
            override.pausedAlarmOffsets = nil
        } else {
            override.alarmOffsets = [defaultOffset.enablingFallback.rawValue]
            override.pausedAlarmOffsets = nil
        }
        save(override, for: occurrenceID)
    }

    func hasOverride(for occurrenceID: String) -> Bool {
        allOverrides()[occurrenceID] != nil
    }

    /// Moves settings to new IDs in one write; a target that already has its own is left alone.
    func moveOverrides(_ moves: [String: String]) {
        guard !moves.isEmpty else { return }
        var all = allOverrides()
        for (from, to) in moves where all[to] == nil {
            guard let override = all.removeValue(forKey: from) else { continue }
            all[to] = override
        }
        persist(all)
    }

    func removeOverride(for occurrenceID: String) {
        var all = allOverrides()
        all.removeValue(forKey: occurrenceID)
        persist(all)
    }

    private func overrides(for occurrenceID: String) -> EventOverride {
        allOverrides()[occurrenceID] ?? EventOverride()
    }

    private func save(_ override: EventOverride, for occurrenceID: String) {
        var all = allOverrides()
        let isEmpty = override.alarmOffsets == nil
            && override.pausedAlarmOffsets == nil
            && override.legacyEnabled == nil
            && override.legacyOffsetMinutes == nil
            && override.ringWhenDeclined == nil
        if isEmpty {
            all.removeValue(forKey: occurrenceID)
        } else {
            all[occurrenceID] = override
        }
        persist(all)
    }

    private func allOverrides() -> [String: EventOverride] {
        CalarmPersistence.decode([String: EventOverride].self, forKey: CalarmPersistence.Key.eventOverrides) ?? [:]
    }

    private func persist(_ overrides: [String: EventOverride]) {
        if overrides.isEmpty {
            CalarmPersistence.remove(forKey: CalarmPersistence.Key.eventOverrides)
        } else {
            CalarmPersistence.encode(overrides, forKey: CalarmPersistence.Key.eventOverrides)
        }
    }
}
