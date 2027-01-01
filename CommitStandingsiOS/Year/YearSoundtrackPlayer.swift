import AVFoundation
import UIKit

/// The story's drums, when this build has them. The recording is licensed to one person, so it's
/// not in the repo: `scripts/testflight.sh` puts it in `CommitStandingsiOS/Soundtrack/` for a
/// release, and any other build plays the story without sound.
///
/// It follows the Ring/Silent switch, and keeps quiet when something else is already playing.
@MainActor
final class YearSoundtrackPlayer: YearSoundtrack {
    static let resource = "year-in-review"
    private static let mutedKey = "yearInReview.muted"

    private let player: AVAudioPlayer
    private let defaults: UserDefaults
    private var isSessionActive = false
    private var fade: Task<Void, Never>?

    /// nil when the build has no recording.
    static func bundled(in bundle: Bundle = .main, defaults: UserDefaults = .standard) -> YearSoundtrackPlayer? {
        bundle.url(forResource: resource, withExtension: "m4a").flatMap { YearSoundtrackPlayer(url: $0, defaults: defaults) }
    }

    init?(url: URL, defaults: UserDefaults = .standard) {
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        self.player = player
        self.defaults = defaults
        isMuted = defaults.bool(forKey: Self.mutedKey) || UIAccessibility.isVoiceOverRunning
            || AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        player.volume = isMuted ? 0 : 1
        player.prepareToPlay()
    }

    /// Muted for this story when something else is playing or VoiceOver is on; remembered only
    /// when you choose it.
    var isMuted: Bool {
        didSet {
            guard isMuted != oldValue else { return }
            defaults.set(isMuted, forKey: Self.mutedKey)
            player.setVolume(isMuted ? 0 : 1, fadeDuration: 0.15)
            if !isMuted { activate() }
        }
    }

    func play(from position: Double) {
        fade?.cancel()
        if !isMuted { activate() }
        player.volume = isMuted ? 0 : 1
        // At the very end there's nothing left to play.
        guard position < player.duration else { return }
        player.currentTime = position
        player.play()
    }

    /// A short fade, so holding the story doesn't click.
    func pause() {
        fade?.cancel()
        player.setVolume(0, fadeDuration: 0.12)
        fade = Task { [player] in
            try? await Task.sleep(for: .milliseconds(130))
            if !Task.isCancelled { player.pause() }
        }
    }

    func stop() {
        fade?.cancel()
        player.setVolume(0, fadeDuration: 0.3)
        fade = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, let self else { return }
            self.player.stop()
            if self.isSessionActive {
                self.isSessionActive = false
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    /// Ambient: mixes with other audio and obeys the silent switch.
    private func activate() {
        guard !isSessionActive else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient)
        try? session.setActive(true)
        isSessionActive = true
    }
}
