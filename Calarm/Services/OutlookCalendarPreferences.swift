//
//  OutlookCalendarPreferences.swift
//  Calarm
//

import Foundation

/// Outlook connection state and calendar choices. A deny-list, like the Google and iOS
/// calendar preferences: a calendar added after setup is on until switched off.
final class OutlookCalendarPreferences {
    init() {}

    private enum Key {
        static let connectedAccount = "calarm.outlook.connectedAccount"
        static let disabledCalendarIDs = "calarm.outlook.disabledCalendarIDs"
    }

    /// Set while the user wants Outlook, even if the sign-in has lapsed. Some accounts
    /// return no name, so connecting stores a placeholder rather than nil.
    var connectedAccount: String? {
        get { CalarmPersistence.string(forKey: Key.connectedAccount) }
        set { CalarmPersistence.setString(newValue, forKey: Key.connectedAccount) }
    }

    var isConnected: Bool { connectedAccount != nil }

    var disabledCalendarIDs: Set<String> {
        get { Set(CalarmPersistence.decode([String].self, forKey: Key.disabledCalendarIDs) ?? []) }
        set {
            if newValue.isEmpty {
                CalarmPersistence.remove(forKey: Key.disabledCalendarIDs)
            } else {
                CalarmPersistence.encode(Array(newValue).sorted(), forKey: Key.disabledCalendarIDs)
            }
        }
    }

    func isCalendarEnabled(_ calendarID: String) -> Bool {
        !disabledCalendarIDs.contains(calendarID)
    }

    func setCalendarEnabled(_ calendarID: String, enabled: Bool) {
        var disabled = disabledCalendarIDs
        if enabled {
            disabled.remove(calendarID)
        } else {
            disabled.insert(calendarID)
        }
        disabledCalendarIDs = disabled
    }

    func setAllCalendarsEnabled(_ enabled: Bool, allCalendarIDs: [String]) {
        disabledCalendarIDs = CalendarSelectionPolicy.disabledIDs(allCalendarIDs: allCalendarIDs, enabled: enabled)
    }

    func disconnect() {
        connectedAccount = nil
        disabledCalendarIDs = []
    }
}
