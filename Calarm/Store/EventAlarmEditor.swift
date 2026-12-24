//
//  EventAlarmEditor.swift
//  Calarm
//
//  What arming, disarming and re-timing an event's alarms does to the schedule and to the
//  saved per-event choices. `ScheduleStore` owns the permission prompts and the reschedule;
//  this owns the rules, so they are tested without AlarmKit.
//

import Foundation

@MainActor
struct EventAlarmEditor {
    let preferences: EventAlarmPreferences

    /// The bell button. Off pauses a multi-alarm event (so turning it back on restores the
    /// same alarms) and clears a single one; in an armed series either skips this occurrence.
    /// On hands a skipped occurrence back to its series, else restores paused alarms, else
    /// arms the default (ten minutes when the default is "No alarm"). Returns false for an unknown event.
    @discardableResult
    func toggle(_ eventID: String, in events: inout [ScheduleEvent], defaultOffset: AlarmOffsetOption) -> Bool {
        guard let index = events.firstIndex(where: { $0.id == eventID }) else { return false }
        let seriesID = events[index].seriesID

        if events[index].alarmEnabled {
            if events[index].alarmOffsets.count > 1 {
                preferences.pauseAlarms(for: eventID, seriesID: seriesID)
            } else {
                preferences.setAlarmOffsets([], for: eventID)
            }
            events[index].alarmOffsets = []
        } else {
            // In an armed series, on means "ring with the rest of the series again".
            if !preferences.rearmInSeries(eventID, seriesID: seriesID) {
                if preferences.hasPausedAlarms(for: eventID) {
                    preferences.resumeAlarms(for: eventID, defaultOffset: defaultOffset)
                } else {
                    arm(events[index], with: defaultOffset.enablingFallback)
                }
            }
            if events[index].isDeclined {
                preferences.markArmedByHandWhileDeclined(eventID)
            }
            refresh(index, in: &events)
        }
        return true
    }

    @discardableResult
    func addOffset(_ offset: AlarmOffsetOption, for eventID: String, in events: inout [ScheduleEvent]) -> Bool {
        guard let index = events.firstIndex(where: { $0.id == eventID }) else { return false }
        guard !events[index].alarmOffsets.contains(offset) else { return false }

        let seriesID = events[index].seriesID
        // What smart arming decided, or what the series gives, is not stored as this
        // occurrence's own; keep what rings now (nothing, if the model left it off) beside the
        // one they add.
        if preferences.smartArmingMark(for: eventID, isDeclined: events[index].isDeclined, seriesID: seriesID) != nil
            || (!preferences.hasOverride(for: eventID) && preferences.seriesOffsets(for: seriesID) != nil) {
            preferences.setAlarmOffsets(events[index].alarmOffsets, for: eventID)
        }
        preferences.addAlarmOffset(offset, for: eventID, seriesID: seriesID)
        if events[index].isDeclined {
            preferences.markArmedByHandWhileDeclined(eventID)
        }
        refresh(index, in: &events)
        return true
    }

    @discardableResult
    func removeOffset(_ offset: AlarmOffsetOption, for eventID: String, in events: inout [ScheduleEvent]) -> Bool {
        guard let index = events.firstIndex(where: { $0.id == eventID }) else { return false }
        preferences.removeAlarmOffset(offset, for: eventID, seriesID: events[index].seriesID)
        refresh(index, in: &events)
        return true
    }

    /// "Every occurrence" on or off from one occurrence; every occurrence of the series is
    /// re-read. Returns false for an unknown event or one that does not repeat.
    @discardableResult
    func setSeriesArmed(_ armed: Bool, for eventID: String, in events: inout [ScheduleEvent]) -> Bool {
        guard let index = events.firstIndex(where: { $0.id == eventID }),
              let seriesID = events[index].seriesID else { return false }
        preferences.setSeriesArmed(armed, occurrenceID: eventID, seriesID: seriesID, current: events[index].alarmOffsets)
        for other in events.indices where events[other].seriesID == seriesID {
            refresh(other, in: &events)
        }
        return true
    }

    /// Arms an event nothing rings. One the model left off still has the default stored, so
    /// adding that same offset would change nothing and it would stay silent.
    private func arm(_ event: ScheduleEvent, with offset: AlarmOffsetOption) {
        if preferences.smartArmingMark(for: event.id, isDeclined: event.isDeclined, seriesID: event.seriesID) != nil {
            preferences.setAlarmOffsets([offset], for: event.id)
        } else {
            preferences.addAlarmOffset(offset, for: event.id)
        }
    }

    private func refresh(_ index: Int, in events: inout [ScheduleEvent]) {
        events[index].alarmOffsets = preferences.effectiveAlarmOffsets(
            for: events[index].id,
            isDeclined: events[index].isDeclined,
            seriesID: events[index].seriesID
        )
    }

    /// Re-reads every event's alarms after a setting that feeds `effectiveAlarmOffsets`
    /// changed, such as the default alarm.
    func refreshAll(_ events: inout [ScheduleEvent]) {
        for index in events.indices {
            refresh(index, in: &events)
        }
    }

    /// After "Ring declined meetings" changes.
    func refreshDeclined(_ events: inout [ScheduleEvent]) {
        for index in events.indices where events[index].isDeclined {
            refresh(index, in: &events)
        }
    }

    /// Gives `ids` exactly `offset`, for "apply the new default to armed events".
    @discardableResult
    func align(_ ids: Set<String>, to offset: AlarmOffsetOption, in events: inout [ScheduleEvent]) -> Bool {
        guard !ids.isEmpty else { return false }
        for index in events.indices where ids.contains(events[index].id) {
            preferences.setAlarmOffsets([offset], for: events[index].id)
            refresh(index, in: &events)
        }
        return true
    }

    /// "All alarms" on or off. On arms every upcoming unarmed event with `offset`, skipping
    /// declined meetings unless they ring; off disarms everything. Returns whether anything
    /// changed.
    @discardableResult
    func setAll(_ enabled: Bool, offset: AlarmOffsetOption, ringDeclined: Bool, in events: inout [ScheduleEvent]) -> Bool {
        var changed = false
        if enabled {
            for index in events.indices where !events[index].isAlarmInPast && events[index].alarmOffsets.isEmpty
                && (!events[index].isDeclined || ringDeclined) {
                arm(events[index], with: offset)
                refresh(index, in: &events)
                changed = true
            }
        } else {
            for index in events.indices where events[index].alarmEnabled {
                preferences.setAlarmOffsets([], for: events[index].id)
                events[index].alarmOffsets = []
                changed = true
            }
        }
        return changed
    }
}
