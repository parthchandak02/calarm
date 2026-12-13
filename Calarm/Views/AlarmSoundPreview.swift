//
//  AlarmSoundPreview.swift
//  Calarm
//

import AVFoundation
import Foundation

/// Settings → Alarms → Sound → Preview: a short, quiet sample of a bundled sound. The system
/// alarm sound has no file an app can play, so it has no preview.
@MainActor
final class AlarmSoundPreview {
    static let shared = AlarmSoundPreview()

    /// Long enough to recognise the sound, short enough never to pass for a real alarm.
    static let maxSeconds: Double = 3
    static let volume: Float = 0.4

    private var player: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    func canPreview(_ sound: AlarmSound) -> Bool {
        url(for: sound) != nil
    }

    func play(_ sound: AlarmSound) {
        stop()
        guard let url = url(for: sound) else { return }
        let session = AVAudioSession.sharedInstance()
        // Playback, not ambient: the user pressed Preview, so it should be heard with the
        // Ring/Silent switch on silent, as the alarm itself will be.
        try? session.setCategory(.playback, options: [.duckOthers])
        try? session.setActive(true)
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = Self.volume
        player.numberOfLoops = 0
        player.play()
        self.player = player
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.maxSeconds))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        stopTask?.cancel()
        stopTask = nil
        guard let player else { return }
        player.stop()
        self.player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func url(for sound: AlarmSound) -> URL? {
        sound.fileName.flatMap { Bundle.main.url(forResource: $0, withExtension: nil) }
    }
}
