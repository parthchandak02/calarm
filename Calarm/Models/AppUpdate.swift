//
//  AppUpdate.swift
//  Calarm
//

import Foundation

/// Rules for the "a newer CALarm is out" prompt: ask the App Store once a day, show a banner
/// on the schedule until it is closed, then again a day later while the phone is still behind.
/// Android's twin is `core/AppUpdate.kt`; keep the timing alike.
nonisolated enum AppUpdate {
    static let appStoreID = "6787163619"
    static let interval: TimeInterval = 24 * 60 * 60

    static let lastCheckKey = "calarm.update.lastCheck"
    static let latestVersionKey = "calarm.update.latestVersion"
    static let hiddenUntilKey = "calarm.update.hiddenUntil"

    /// No country in the link: the App Store opens it in the phone's own storefront.
    static let storeURL = URL(string: "https://apps.apple.com/app/id\(appStoreID)")!
    static let lookupURL = URL(string: "https://itunes.apple.com/lookup?id=\(appStoreID)")!

    struct StoreVersion: Decodable, Equatable, Sendable {
        let version: String
        let minimumOsVersion: String?
    }

    private struct Lookup: Decodable {
        let results: [StoreVersion]
    }

    static func parse(_ data: Data) -> StoreVersion? {
        try? JSONDecoder().decode(Lookup.self, from: data).results.first
    }

    /// Due a day after the last answer. A last check in the future means the clock moved back.
    static func isCheckDue(lastCheck: Date?, now: Date) -> Bool {
        guard let lastCheck else { return true }
        return lastCheck > now || now.timeIntervalSince(lastCheck) >= interval
    }

    /// An update this iPhone's iOS cannot install would be a dead end in the App Store.
    static func isInstallable(_ store: StoreVersion, systemVersion: String) -> Bool {
        guard let minimum = store.minimumOsVersion else { return true }
        return WhatsNew.compare(minimum, systemVersion) != .orderedDescending
    }

    /// The store's version when it is newer than the running one. TestFlight builds run ahead
    /// of the store and get nil.
    static func available(latest: String, current: String) -> String? {
        guard !latest.isEmpty, WhatsNew.compare(latest, current) == .orderedDescending else { return nil }
        return latest
    }

    /// `hiddenUntil` further than a day ahead can only come from a clock that moved back.
    static func isHidden(until hiddenUntil: Date, now: Date) -> Bool {
        hiddenUntil > now && hiddenUntil.timeIntervalSince(now) <= interval
    }
}
