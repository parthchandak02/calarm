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
    func effectiveAlarmOffsets(for occurrenceID: String, isDeclined: Bool, seriesID: String? = nil) -> [AlarmOffsetOption] {
        SmartArming.offsets(
            baseAlarmOffsets(for: occurrenceID, isDeclined: isDeclined, seriesID: seriesID),
            effect: smartArmingEffect(for: occurrenceID, isDeclined: isDeclined, seriesID: seriesID),
            autoOffset: defaultAlarmOffset.enablingFallback
        )
    }

    /// What rings without the model: stored or default offsets after the declined rule.
    private func baseAlarmOffsets(for occurrenceID: String, isDeclined: Bool, seriesID: String?) -> [AlarmOffsetOption] {
        DeclinedEventPolicy.offsets(
            alarmOffsets(for: occurrenceID, seriesID: seriesID),
            isDeclined: isDeclined,
            ringDeclinedEvents: ringDeclinedEvents,
            armedByHand: overrides(for: occurrenceID).ringWhenDeclined == true
        )
    }

    // MARK: Smart arming

    /// Set by the store from `SmartArmingModel`.
    var smartArmingModelAvailable = true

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

    var smartArmingRules: [String] {
        get { CalarmPersistence.decode([String].self, forKey: CalarmPersistence.Key.smartArmingRules) ?? [] }
        set { CalarmPersistence.encode(newValue, forKey: CalarmPersistence.Key.smartArmingRules) }
    }

    private func smartArmingEffect(for occurrenceID: String, isDeclined: Bool, seriesID: String?) -> SmartArmingEffect {
        SmartArming.effect(
            hasUserChoice: hasUserChoice(for: occurrenceID, seriesID: seriesID),
            isDeclined: isDeclined,
            enabled: smartArmingEnabled,
            modelAvailable: smartArmingModelAvailable,
            decision: smartArmingDecisions[occurrenceID]
        )
    }

    /// The model's answer, only while it is what decides: an alarm it rings, or a default
    /// alarm it left off.
    func smartArmingMark(for occurrenceID: String, isDeclined: Bool, seriesID: String? = nil) -> SmartArmingMark? {
        guard let decision = smartArmingDecisions[occurrenceID] else { return nil }
        switch smartArmingEffect(for: occurrenceID, isDeclined: isDeclined, seriesID: seriesID) {
        case .none:
            return nil
        case .silenced where baseAlarmOffsets(for: occurrenceID, isDeclined: isDeclined, seriesID: seriesID).isEmpty:
            return nil
        case .armed, .silenced:
            return SmartArmingMark(armed: decision.arm, reason: decision.reason)
        }
    }

    /// The earliest ring without the model, for choosing what to ask it about.
    func leadWithoutModel(_ occurrenceID: String, isDeclined: Bool, seriesID: String? = nil) -> TimeInterval? {
        baseAlarmOffsets(for: occurrenceID, isDeclined: isDeclined, seriesID: seriesID).map(\.leadTime).max()
    }

    /// Arming a series is the user's choice for each occurrence in it, so smart arming stays out.
    func hasUserChoice(for occurrenceID: String, seriesID: String?) -> Bool {
        hasOverride(for: occurrenceID) || seriesOffsets(for: seriesID) != nil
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

    /// The stored choice: the occurrence's own, else its armed series', else the default.
    func alarmOffsets(for occurrenceID: String, seriesID: String? = nil) -> [AlarmOffsetOption] {
        SeriesArming.offsets(
            own: ownAlarmOffsets(for: occurrenceID),
            series: seriesOffsets(for: seriesID),
            fallback: defaultOffsetsForNewEvents
        )
    }

    /// Nil when the occurrence follows its series or the default; `[]` when turned off.
    private func ownAlarmOffsets(for occurrenceID: String) -> [AlarmOffsetOption]? {
        guard let override = allOverrides()[occurrenceID] else { return nil }
        var flagsOnly = override
        flagsOnly.ringWhenDeclined = nil

        if let rawValues = override.alarmOffsets {
            return rawValues.compactMap(AlarmOffsetOption.init(rawValue:))
        }
        if override.legacyEnabled == true, let minutes = override.legacyOffsetMinutes {
            return [AlarmOffsetOption.nearest(toMinutes: minutes)]
        }
        if override.legacyEnabled == true {
            return nil
        }
        return flagsOnly != EventOverride() ? [] : nil
    }

    // MARK: Every occurrence

    /// The armed series' offsets, or nil when the series is not armed.
    func seriesOffsets(for seriesID: String?) -> [AlarmOffsetOption]? {
        guard let seriesID, let stored = allSeriesOverrides()[seriesID] else { return nil }
        let offsets = stored.alarmOffsets.compactMap(AlarmOffsetOption.init(rawValue:))
        return offsets.isEmpty ? nil : offsets
    }

    func isSkippedInSeries(_ occurrenceID: String, seriesID: String?) -> Bool {
        SeriesArming.isSkipped(own: ownAlarmOffsets(for: occurrenceID), series: seriesOffsets(for: seriesID))
    }

    /// "Every occurrence" on arms the series with `current` (the default when empty) and has
    /// this occurrence follow it. Off ("Only this one") disarms the series and keeps this
    /// occurrence's alarms as its own.
    func setSeriesArmed(_ armed: Bool, occurrenceID: String, seriesID: String, current: [AlarmOffsetOption], now: Date = Date()) {
        var all = allSeriesOverrides()
        if armed {
            let offsets = current.filter(\.isSchedulable).reduce(into: [AlarmOffsetOption]()) { result, offset in
                if !result.contains(offset) { result.append(offset) }
            }
            let stored = offsets.isEmpty ? [defaultAlarmOffset.enablingFallback] : offsets
            all[seriesID] = SeriesOverride(alarmOffsets: stored.map(\.rawValue), lastSeen: now.timeIntervalSince1970)
            persistSeries(all)
            followSeries(occurrenceID)
        } else {
            let following = ownAlarmOffsets(for: occurrenceID) == nil
            all.removeValue(forKey: seriesID)
            persistSeries(all)
            if following, !current.isEmpty {
                setAlarmOffsets(current, for: occurrenceID)
            }
        }
    }

    /// Re-arms a skipped occurrence of an armed series by handing it back to the series.
    /// Returns false when the series is not armed or the occurrence has alarms of its own.
    @discardableResult
    func rearmInSeries(_ occurrenceID: String, seriesID: String?) -> Bool {
        guard seriesOffsets(for: seriesID) != nil else { return false }
        let own = ownAlarmOffsets(for: occurrenceID)
        guard own == nil || own?.isEmpty == true else { return false }
        followSeries(occurrenceID)
        return true
    }

    /// Clears the occurrence's own alarms so it follows its series; the declined flag stays.
    func followSeries(_ occurrenceID: String) {
        var override = overrides(for: occurrenceID)
        override.alarmOffsets = nil
        override.pausedAlarmOffsets = nil
        override.legacyEnabled = nil
        override.legacyOffsetMinutes = nil
        save(override, for: occurrenceID)
    }

    /// Called after every sync with the series it returned. See `SeriesArming.refreshed`.
    func recordSeenSeries(_ seen: Set<String>, now: Date = Date()) {
        let stored = allSeriesOverrides()
        guard !stored.isEmpty else { return }
        let refreshed = SeriesArming.refreshed(stored, seen: seen, now: now)
        if refreshed != stored { persistSeries(refreshed) }
    }

    private func allSeriesOverrides() -> [String: SeriesOverride] {
        CalarmPersistence.decode([String: SeriesOverride].self, forKey: CalarmPersistence.Key.seriesOverrides) ?? [:]
    }

    private func persistSeries(_ overrides: [String: SeriesOverride]) {
        if overrides.isEmpty {
            CalarmPersistence.remove(forKey: CalarmPersistence.Key.seriesOverrides)
        } else {
            CalarmPersistence.encode(overrides, forKey: CalarmPersistence.Key.seriesOverrides)
        }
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

    func addAlarmOffset(_ offset: AlarmOffsetOption, for occurrenceID: String, seriesID: String? = nil) {
        var current = alarmOffsets(for: occurrenceID, seriesID: seriesID)
        guard !current.contains(offset) else { return }
        current.append(offset)
        setAlarmOffsets(current, for: occurrenceID)
    }

    func removeAlarmOffset(_ offset: AlarmOffsetOption, for occurrenceID: String, seriesID: String? = nil) {
        let current = alarmOffsets(for: occurrenceID, seriesID: seriesID).filter { $0 != offset }
        setAlarmOffsets(current, for: occurrenceID)
    }

    func hasPausedAlarms(for occurrenceID: String) -> Bool {
        guard let paused = allOverrides()[occurrenceID]?.pausedAlarmOffsets else { return false }
        return !paused.isEmpty
    }

    /// Pause alarms but preserve configured offsets for a later resume.
    func pauseAlarms(for occurrenceID: String, seriesID: String? = nil) {
        let current = alarmOffsets(for: occurrenceID, seriesID: seriesID)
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
