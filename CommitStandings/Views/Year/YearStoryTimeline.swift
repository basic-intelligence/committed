import Foundation

/// The year in review's running order. Every frame is worked out from one number, the story's time,
/// so skipping, holding and Reduce Motion only move that number. Chapters with nothing to say are
/// left out, and each one runs for whole 2-second bars of the soundtrack (120 bpm), so the music
/// can jump to a chapter's own bars without losing the beat.
struct YearStoryTimeline: Equatable, Sendable {
    enum Chapter: Int, CaseIterable, Sendable {
        /// January 1, then out to the calendar, to your biggest month.
        case days
        /// The whole year and its total.
        case total
        case streak
        case quietDay
        case notes
        /// "And the trophy goes to…"
        case trophy
        case award
        case race
        case cabinet
    }

    struct Entry: Equatable, Sendable {
        let chapter: Chapter
        let start: Double
        let duration: Double
        /// Where this chapter sits in the soundtrack.
        let music: Double
        var end: Double { start + duration }
    }

    let entries: [Entry]

    /// Each chapter's length in seconds, in order. The soundtrack is scored to exactly these.
    static let lengths: [(chapter: Chapter, seconds: Double)] = [
        (.days, 8), (.total, 4), (.streak, 6), (.quietDay, 4), (.notes, 6),
        (.trophy, 2), (.award, 8), (.race, 6), (.cabinet, 6),
    ]

    /// Where the share screen starts in the soundtrack: the last hit, and its tail.
    static let musicEnd = lengths.reduce(0) { $0 + $1.seconds }

    init(chapters: Set<Chapter>) {
        var entries: [Entry] = []
        var start = 0.0
        var music = 0.0
        for (chapter, seconds) in Self.lengths {
            if chapters.contains(chapter) {
                entries.append(Entry(chapter: chapter, start: start, duration: seconds, music: music))
                start += seconds
            }
            music += seconds
        }
        self.entries = entries
    }

    init(_ review: YearInReview) {
        var chapters: Set<Chapter> = [.days, .total, .notes]
        if review.streak != nil { chapters.insert(.streak) }
        if review.quietDay != nil { chapters.insert(.quietDay) }
        if review.featuredAward != nil, review.race != nil {
            chapters.formUnion([.trophy, .award, .race, .cabinet])
        }
        self.init(chapters: chapters)
    }

    var duration: Double { entries.last?.end ?? 0 }

    func index(at time: Double) -> Int {
        entries.lastIndex { $0.start <= time } ?? 0
    }

    func entry(at time: Double) -> Entry { entries[index(at: time)] }

    func contains(_ chapter: Chapter) -> Bool { entries.contains { $0.chapter == chapter } }

    /// Seconds since `chapter` started, negative before it; far negative when it's left out.
    func local(_ chapter: Chapter, at time: Double) -> Double {
        entries.first { $0.chapter == chapter }.map { time - $0.start } ?? -1_000
    }

    /// The chapter that follows `chapter` in this story.
    func next(after chapter: Chapter) -> Entry? {
        guard let index = entries.firstIndex(where: { $0.chapter == chapter }), index + 1 < entries.count else { return nil }
        return entries[index + 1]
    }

    /// Where the soundtrack should be at `time`.
    func music(at time: Double) -> Double {
        guard time < duration else { return Self.musicEnd }
        let entry = entry(at: time)
        return entry.music + time - entry.start
    }

    /// A moment in the chapter when everything in it has arrived and nothing has left, for Reduce
    /// Motion and VoiceOver, which see stills.
    static func settled(_ chapter: Chapter) -> Double {
        switch chapter {
        case .trophy: 1.2
        case .notes: 5
        default: (lengths.first { $0.chapter == chapter }?.seconds ?? 2) - 0.25
        }
    }
}

/// Easing for the story's clock: each takes how far along it is, 0 to 1.
enum Ease {
    /// How far `time` is from `start` to `end`, clamped.
    static func part(_ time: Double, _ start: Double, _ end: Double) -> Double {
        min(max((time - start) / (end - start), 0), 1)
    }

    static func mix(_ from: Double, _ to: Double, _ p: Double) -> Double { from + (to - from) * p }
    static func out(_ p: Double) -> Double { 1 - pow(1 - p, 4) }
    static func inOut(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }
    static func inOutHard(_ p: Double) -> Double { p < 0.5 ? 16 * pow(p, 5) : 1 - pow(-2 * p + 2, 5) / 2 }
    static func expo(_ p: Double) -> Double { p >= 1 ? 1 : 1 - pow(2, -10 * p) }
    static func slide(_ p: Double) -> Double {
        p <= 0 ? 0 : p >= 1 ? 1 : p < 0.5 ? pow(2, 20 * p - 10) / 2 : (2 - pow(2, -20 * p + 10)) / 2
    }
    static func back(_ p: Double) -> Double { 1 + 2.6 * pow(p - 1, 3) + 1.6 * pow(p - 1, 2) }
    static func spring(_ p: Double) -> Double { p <= 0 ? 0 : p >= 1 ? 1 : 1 - exp(-6.5 * p) * cos(9 * p) }
}
