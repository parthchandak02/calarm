//
//  AlarmSoundPolicy.swift
//  Calarm
//

import Foundation

/// Whether alarms ring or only vibrate.
///
/// Vibrate means vibrate only. A ringing fallback a minute later used to follow an
/// undismissed vibration; the owner ruled one ring per chosen offset, so it is gone.
/// `AlarmSchedulingHelpers.fallbackAlarmID` survives only to cancel fallbacks left by
/// earlier builds.
///
/// iOS offers no way to read the Ring/Silent switch, and CALarm is not running when an alarm
/// fires, so "vibrate when the phone is silent" cannot be automatic. Vibrating is chosen
/// instead by a manual setting or by a Focus filter. AlarmKit has no vibrate-only sound
/// either; a silent sound file is the only route, and the system still vibrates.
nonisolated enum AlarmSoundPolicy {
    static let silentSoundName = "calarm-silence.caf"

    static func vibrates(manualSetting: Bool, focusActive: Bool) -> Bool {
        manualSetting || focusActive
    }

    /// What the activity log and Status say, including which switch asked for vibration.
    static func label(manualSetting: Bool, focusActive: Bool) -> String {
        switch (manualSetting, focusActive) {
        case (false, false): "ring"
        case (true, false): "vibrate · setting"
        case (false, true): "vibrate · focus"
        case (true, true): "vibrate · setting + focus"
        }
    }

    /// The file AlarmKit plays, or nil for the system sound. Vibrating wins over any chosen
    /// sound: the silent file is the only way AlarmKit vibrates without ringing.
    static func soundFileName(vibrates: Bool, sound: AlarmSound) -> String? {
        vibrates ? silentSoundName : sound.fileName
    }

    /// The sound part of a stored signature: `ring` for the system sound, so alarms armed
    /// before sounds could be chosen need no reschedule; `ring:<id>` for a bundled sound.
    static func signatureSuffix(vibrates: Bool, sound: AlarmSound) -> String {
        if vibrates { return "vibrate" }
        return sound == .system ? "ring" : "ring:\(sound.rawValue)"
    }

    /// The sound an alarm was scheduled with, read from its stored `title|ring`,
    /// `title|ring:<id>` or `title|vibrate` signature. Nil for an alarm scheduled without
    /// one, like the test alarm.
    static func vibrates(signature: String?) -> Bool? {
        guard let signature, let bar = signature.lastIndex(of: "|") else { return nil }
        let suffix = signature[signature.index(after: bar)...]
        if suffix == "vibrate" { return true }
        if suffix == "ring" || suffix.hasPrefix("ring:") { return false }
        return nil
    }

    @MainActor static var vibratesNow: Bool {
        vibrates(manualSetting: manualSetting, focusActive: focusActive)
    }

    @MainActor static var soundNow: AlarmSound {
        AlarmSound.resolved(from: CalarmPersistence.string(forKey: CalarmPersistence.Key.alarmSound))
    }

    @MainActor static var signatureSuffixNow: String {
        signatureSuffix(vibrates: vibratesNow, sound: soundNow)
    }

    @MainActor static var labelNow: String {
        let base = label(manualSetting: manualSetting, focusActive: focusActive)
        return vibratesNow || soundNow == .system ? base : "\(base) · \(soundNow.title)"
    }

    @MainActor private static var manualSetting: Bool {
        CalarmPersistence.bool(forKey: CalarmPersistence.Key.vibrateInsteadOfRinging)
    }

    @MainActor private static var focusActive: Bool {
        CalarmPersistence.bool(forKey: CalarmPersistence.Key.focusVibrate)
    }
}

/// Settings → Alarms → Sound. Raw values are stored under `calarm.alarm.sound`, the same key
/// and ids as Android. The bundled files come from `scripts/generate-alarm-sounds.py`.
nonisolated enum AlarmSound: String, CaseIterable, Identifiable, Sendable {
    case system
    case beacon
    case klaxon
    case chime
    case pulse
    case rise

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System default"
        case .beacon: "Beacon"
        case .klaxon: "Klaxon"
        case .chime: "Chime"
        case .pulse: "Pulse"
        case .rise: "Rise"
        }
    }

    var tileLabel: String {
        self == .system ? "SYSTEM" : rawValue.uppercased()
    }

    /// The bundle file, or nil for the system sound.
    var fileName: String? {
        self == .system ? nil : "calarm-\(rawValue).caf"
    }

    /// An unknown or missing id, such as Android's picked phone tone, rings the system sound:
    /// a setting that cannot be honoured must still ring.
    static func resolved(from rawValue: String?) -> AlarmSound {
        rawValue.flatMap(AlarmSound.init(rawValue:)) ?? .system
    }
}
