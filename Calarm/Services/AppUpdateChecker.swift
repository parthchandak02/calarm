//
//  AppUpdateChecker.swift
//  Calarm
//

import Foundation

/// Asks Apple's public lookup endpoint which CALarm version is on the App Store. iOS has no
/// in-app update API, so this and a link to the store is the whole mechanism. The request
/// carries only the app's public store ID, and an ephemeral session keeps no cookies.
@MainActor
enum AppUpdateChecker {
    private static var isChecking = false
    private static let session = URLSession(configuration: .ephemeral)

    static func checkIfDue(
        session: URLSession? = nil,
        defaults: UserDefaults = .standard,
        now: Date = Date(),
        systemVersion: String = currentSystemVersion
    ) async {
        let lastCheck = defaults.object(forKey: AppUpdate.lastCheckKey) as? Double
        guard !isChecking,
              AppUpdate.isCheckDue(lastCheck: lastCheck.map(Date.init(timeIntervalSince1970:)), now: now) else { return }
        isChecking = true
        defer { isChecking = false }

        // A failed lookup is not recorded, so the next time CALarm opens it tries again.
        guard let (data, response) = try? await (session ?? Self.session).data(from: AppUpdate.lookupURL),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let store = AppUpdate.parse(data) else { return }

        let latest = AppUpdate.isInstallable(store, systemVersion: systemVersion) ? store.version : ""
        defaults.set(latest, forKey: AppUpdate.latestVersionKey)
        defaults.set(now.timeIntervalSince1970, forKey: AppUpdate.lastCheckKey)
    }

    static func hideForADay(defaults: UserDefaults = .standard, now: Date = Date()) {
        defaults.set(now.addingTimeInterval(AppUpdate.interval).timeIntervalSince1970, forKey: AppUpdate.hiddenUntilKey)
    }

    nonisolated static var currentSystemVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}
