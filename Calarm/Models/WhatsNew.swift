//
//  WhatsNew.swift
//  Calarm
//

import Foundation

/// The user-facing changelog: a short "thanks for updating" note after an update, and every
/// version in Settings → What's new. The text lives in `Calarm/WhatsNew/whats-new.json`, the
/// one source shared with Android (an asset there) and the store release notes
/// (`scripts/whats-new.py`). Android's twin is `core/WhatsNew.kt`; keep the rules alike.
nonisolated struct WhatsNewNote: Decodable, Equatable, Identifiable, Sendable {
    let title: String
    let detail: String
    var platforms: [String]?

    var id: String { title }
}

nonisolated struct WhatsNewRelease: Decodable, Equatable, Identifiable, Sendable {
    let version: String
    /// `yyyy-MM-dd`.
    let date: String
    var platforms: [String]?
    let notes: [WhatsNewNote]

    var id: String { version }
}

nonisolated enum WhatsNew {
    static let platform = "ios"
    /// The app version whose notes the person has seen (or, on a fresh install, the version
    /// they started on). Android uses the same key.
    static let lastSeenVersionKey = "calarm.whatsNew.lastSeenVersion"
    static let resourceName = "whats-new"

    private struct File: Decodable {
        let versions: [WhatsNewRelease]
    }

    /// Releases and notes for `platform`, newest first. Bad JSON yields no releases rather
    /// than a crash: the feature is a courtesy.
    static func parse(_ data: Data, platform: String = platform) -> [WhatsNewRelease] {
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.versions
            .filter { applies($0.platforms, to: platform) }
            .map { release in
                WhatsNewRelease(
                    version: release.version,
                    date: release.date,
                    platforms: release.platforms,
                    notes: release.notes.filter { applies($0.platforms, to: platform) }
                )
            }
            .filter { !$0.notes.isEmpty }
            .sorted { compare($0.version, $1.version) == .orderedDescending }
    }

    static func load(from bundle: Bundle = .main) -> [WhatsNewRelease] {
        guard let url = bundle.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return parse(data)
    }

    /// Numeric, part by part, missing parts read as 0: "1.0" == "1.0.0" < "1.0.2" < "1.0.10".
    static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = numbers(lhs), right = numbers(rhs)
        for index in 0..<max(left.count, right.count) {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    /// What to store the first time this feature runs on an install (no stored version yet).
    /// A fresh install starts on `current` and is told nothing; someone who used an earlier
    /// version gets the notes of `current`, so the baseline is the newest listed version
    /// below it.
    static func initialLastSeen(isReturningUser: Bool, current: String, releases: [WhatsNewRelease]) -> String {
        guard isReturningUser else { return current }
        return releases.first { compare($0.version, current) == .orderedAscending }?.version ?? "0"
    }

    /// Releases newer than `lastSeen`, up to and including `current`, newest first. Empty
    /// when there is nothing new, including a downgrade or a version with no notes.
    static func releasesToAnnounce(_ releases: [WhatsNewRelease], lastSeen: String?, current: String) -> [WhatsNewRelease] {
        guard let lastSeen, !lastSeen.isEmpty else { return [] }
        return releases.filter {
            compare($0.version, lastSeen) == .orderedDescending
                && compare($0.version, current) != .orderedDescending
        }
    }

    /// "14 Dec 2026" for a `yyyy-MM-dd` date; the raw text if it does not parse.
    static func displayDate(_ raw: String, locale: Locale = .current) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(identifier: "UTC")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: raw) else { return raw }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        return formatter.string(from: date)
    }

    private static func applies(_ platforms: [String]?, to platform: String) -> Bool {
        guard let platforms, !platforms.isEmpty else { return true }
        return platforms.contains(platform)
    }

    private static func numbers(_ version: String) -> [Int] {
        version.split(separator: ".").map { part in
            Int(part.prefix { $0.isNumber }) ?? 0
        }
    }
}
