import Foundation
import Observation

/// Plays a soundtrack alongside the story. iPhone only; the Mac's story is silent.
@MainActor
protocol YearSoundtrack: AnyObject {
    func play(from position: Double)
    func pause()
    func stop()
    var isMuted: Bool { get set }
}

/// The story's clock: plays, holds and jumps between chapters. Views ask it for the time at each
/// frame; it wakes only at chapter boundaries.
@MainActor @Observable
final class YearStoryPlayer {
    let timeline: YearStoryTimeline
    private(set) var isPlaying = false
    /// The chapter on screen, for VoiceOver, haptics and stills.
    private(set) var index = 0
    private(set) var isFinished = false
    /// Held for a screenshot: playing waits until someone moves to another chapter.
    private var isHeld = false
    /// Off for VoiceOver: chapters wait to be turned.
    var advances = true {
        didSet { if advances != oldValue, isPlaying { schedule() } }
    }

    private var anchorTime = 0.0
    private var anchorDate = Date.distantPast
    @ObservationIgnored private var boundary: Task<Void, Never>?
    @ObservationIgnored private let soundtrack: (any YearSoundtrack)?

    init(timeline: YearStoryTimeline, soundtrack: (any YearSoundtrack)? = nil) {
        self.timeline = timeline
        self.soundtrack = soundtrack
    }

    var chapter: YearStoryTimeline.Chapter { timeline.entries[index].chapter }

    /// The story's time at `date`.
    func time(at date: Date) -> Double {
        guard isPlaying else { return anchorTime }
        let time = anchorTime + max(0, date.timeIntervalSince(anchorDate))
        // Without auto-advance a chapter plays through, then waits just short of the next.
        return min(time, advances ? timeline.duration : timeline.entries[index].end - 0.02)
    }

    func play() {
        guard !isPlaying, !isFinished, !isHeld else { return }
        anchorDate = Date()
        isPlaying = true
        soundtrack?.play(from: timeline.music(at: anchorTime))
        schedule()
    }

    func pause() {
        guard isPlaying else { return }
        anchorTime = time(at: Date())
        isPlaying = false
        boundary?.cancel()
        soundtrack?.pause()
    }

    /// The next chapter, or the share screen after the last.
    func next() {
        if index + 1 < timeline.entries.count { jump(to: index + 1) } else { finish() }
    }

    /// Back to this chapter's start, or the one before when it has only just begun.
    func previous() {
        let elapsed = time(at: Date()) - timeline.entries[index].start
        jump(to: elapsed > 1.5 ? index : max(0, index - 1))
    }

    func jump(to index: Int) {
        seek(to: timeline.entries[index].start)
    }

    /// Holds still at `time`, for screenshots.
    func hold(at time: Double) {
        pause()
        isHeld = true
        anchorTime = min(max(time, 0), timeline.duration)
        index = timeline.index(at: min(anchorTime, timeline.duration - 0.001))
    }

    func replay() {
        isFinished = false
        seek(to: 0)
        play()
    }

    /// Closed: the sound stops with it.
    func stop() {
        pause()
        soundtrack?.stop()
    }

    #if DEBUG
    /// Straight to the share screen, for screenshots.
    func finishNow() { finish() }
    #endif

    private func seek(to time: Double) {
        isHeld = false
        anchorTime = time
        anchorDate = Date()
        index = timeline.index(at: time)
        guard isPlaying else { return }
        soundtrack?.play(from: timeline.music(at: time))
        schedule()
    }

    private func finish() {
        boundary?.cancel()
        anchorTime = timeline.duration
        isPlaying = false
        isFinished = true
        // The last hit rings out under the share screen.
        soundtrack?.play(from: YearStoryTimeline.musicEnd)
    }

    private func schedule() {
        boundary?.cancel()
        guard advances else { return }
        let wait = timeline.entries[index].end - time(at: Date())
        boundary = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, wait)))
            guard !Task.isCancelled, let self, self.isPlaying else { return }
            if self.index + 1 < self.timeline.entries.count {
                let left = self.index
                self.index += 1
                // Where a chapter was left out, the music moves on to the next one's bars.
                let entries = self.timeline.entries
                if abs(entries[left].music + entries[left].duration - entries[self.index].music) > 0.01 {
                    self.soundtrack?.play(from: entries[self.index].music)
                }
                self.schedule()
            } else {
                self.finish()
            }
        }
    }
}
