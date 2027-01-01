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
        /// You, and what you won it for.
        case award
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
        (.trophy, 2), (.award, 8),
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
        if review.award != nil { chapters.formUnion([.trophy, .award]) }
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

/// Squares arriving one at a time. The first few can be counted, each comes sooner after the last,
/// and the final ones ease off as they land. However many there are, the second follows the first
/// after about a sixteenth of the run.
struct YearRamp: Equatable, Sendable {
    let count: Int
    /// When the first square arrives, and the last.
    let start: Double
    let end: Double

    /// How long one square takes to land.
    static let landing = 0.2
    /// How far along the speeding up stops and the easing off begins.
    private static let turn = 0.85

    /// The speeding up is exponential, steeper the more squares there are to fit in, and the easing
    /// off is a parabola that meets it at the same speed.
    private let steepness: Double
    private let rise: Double
    private let fall: Double

    init(count: Int, start: Double, end: Double) {
        self.count = count
        self.start = start
        self.end = end
        let left = 1 - Self.turn
        steepness = max(0.5, 1.5 * log(Double(max(count, 1)) / 10))
        let top = exp(steepness * Self.turn)
        rise = 1 / (top - 1 + steepness * top * left / 2)
        fall = rise * steepness * top / (2 * left)
    }

    /// When square `index`, counting from 0, arrives.
    func arrival(_ index: Int) -> Double {
        guard count > 1 else { return start }
        let share = min(max(Double(index) / Double(count - 1), 0), 1)
        let reached = rise * (exp(steepness * Self.turn) - 1)
        let p = share <= reached ? log(1 + share / rise) / steepness : 1 - sqrt((1 - share) / fall)
        return start + (end - start) * p
    }

    /// How far square `index` has landed, 0 to 1.
    func landed(_ index: Int, at time: Double) -> Double {
        let arrival = arrival(index)
        return Ease.part(time, arrival, arrival + Self.landing)
    }

    /// A flash as square `index` lands, 1 to 0. It's for the squares you can count: the faster they
    /// come, the fainter it gets.
    func flash(_ index: Int, at time: Double) -> Double {
        let arrival = arrival(index)
        guard time >= arrival, time < arrival + 0.45 else { return 0 }
        let gap = index > 0 ? arrival - self.arrival(index - 1) : 1
        return (1 - Ease.part(time, arrival + 0.06, arrival + 0.45)) * min(1, gap / 0.04)
    }

    /// How far through the squares the ramp is, 0 to 1: the last one to arrive, and the way to the next.
    func progress(at time: Double) -> Double {
        let p = Ease.part(time, start, end)
        return p <= Self.turn ? rise * (exp(steepness * p) - 1) : 1 - fall * (1 - p) * (1 - p)
    }

    /// How many squares have arrived.
    func arrived(at time: Double) -> Int {
        guard time >= start, count > 0 else { return 0 }
        return min(count, Int(progress(at: time) * Double(count - 1) + 1e-6) + 1)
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
