import Foundation
import SwiftUI
import Testing
@testable import CommitStandings

/// The story's running order and its player: what's left out, where the music goes, and what a tap
/// does.
@MainActor
struct YearStoryTests {
    private final class Drums: YearSoundtrack {
        var isMuted = false
        var log: [String] = []
        func play(from position: Double) { log.append("play \(position.rounded(.down))") }
        func pause() { log.append("pause") }
        func stop() { log.append("stop") }
    }

    private func review(_ you: [Int], _ other: [Int]? = nil) -> YearInReview {
        YearInReview(year: 2026, you: .init(login: "me", days: you), others: other.map { [.init(login: "ana", days: $0)] } ?? [])
    }

    /// Everything: a streak, a quiet day, someone to race.
    private var full: YearInReview {
        review((0..<365).map { $0 % 7 == 3 ? 0 : 2 }, Array(repeating: 1, count: 365))
    }

    // MARK: Running order

    @Test func aFullYearPlaysEveryChapterInStepWithTheMusic() {
        let timeline = YearStoryTimeline(full)
        #expect(timeline.entries.map(\.chapter) == YearStoryTimeline.Chapter.allCases)
        #expect(timeline.duration == 50)
        #expect(timeline.entries.allSatisfy { $0.start == $0.music })
        // Whole 2-second bars, so a jump never loses the beat.
        #expect(YearStoryTimeline.lengths.allSatisfy { $0.seconds.truncatingRemainder(dividingBy: 2) == 0 })
    }

    @Test func aYearAloneSkipsTheAwardsAndEndsOnTheNotes() {
        let timeline = YearStoryTimeline(review((0..<365).map { $0 == 5 ? 3 : 0 }))
        #expect(timeline.entries.map(\.chapter) == [.days, .total, .notes])
        // Without a streak the notes start sooner, over their own bars.
        #expect(timeline.local(.notes, at: 13) == 1)
        #expect(timeline.music(at: 13) == 23)
        #expect(timeline.music(at: timeline.duration) == YearStoryTimeline.musicEnd)
    }

    @Test func stillsFallInsideTheirChapters() {
        for (chapter, seconds) in YearStoryTimeline.lengths {
            #expect((0..<seconds).contains(YearStoryTimeline.settled(chapter)))
        }
    }

    // MARK: Playing

    @Test func tapsMoveByChapterAndTheLastOneOpensTheShareScreen() {
        let drums = Drums()
        let player = YearStoryPlayer(timeline: YearStoryTimeline(full), soundtrack: drums)
        player.play()
        player.next()
        #expect(player.chapter == .total)
        #expect(drums.log == ["play 0.0", "play 8.0"])
        player.previous()
        #expect(player.chapter == .days)
        for _ in 0..<9 { player.next() }
        #expect(player.isFinished && !player.isPlaying)
        #expect(drums.log.last == "play 50.0")
        player.play()
        #expect(!player.isPlaying)
        player.replay()
        #expect(player.isPlaying && !player.isFinished && player.index == 0)
        player.stop()
        #expect(drums.log.last == "stop")
    }

    @Test func holdingStopsTheClock() {
        let player = YearStoryPlayer(timeline: YearStoryTimeline(full))
        player.play()
        player.pause()
        let time = player.time(at: Date())
        #expect(player.time(at: Date().addingTimeInterval(20)) == time)
        // Moving while held stays held.
        player.next()
        #expect(!player.isPlaying && player.time(at: Date()) == 8)
    }

    @Test func withVoiceOverAChapterWaitsToBeTurned() {
        let player = YearStoryPlayer(timeline: YearStoryTimeline(full))
        player.advances = false
        player.play()
        #expect(player.time(at: Date().addingTimeInterval(60)) < 8)
        #expect(player.chapter == .days)
    }

    @Test func itMovesOnByItself() async throws {
        let player = YearStoryPlayer(timeline: YearStoryTimeline(chapters: [.trophy]))
        player.play()
        let deadline = ContinuousClock.now + .seconds(10)
        while !player.isFinished, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(player.isFinished)
    }

    // MARK: Words

    @Test func everyChapterReadsAloud() {
        let review = full
        for chapter in YearStoryTimeline.Chapter.allCases {
            let text = review.spoken(chapter)
            #expect(!text.isEmpty && !text.contains("nil") && !text.contains("Optional"))
        }
        #expect(review.spoken(.race).hasPrefix("You won by 261."))
    }
}

/// Draws the story for the years most likely to trip it: every half second of each, and every image.
@MainActor
struct YearStoryRenderTests {
    /// The scroll stops on your biggest month's first week, and that's the month it names, whichever
    /// day of the week the month begins on.
    @Test(arguments: 2026...2037)
    func theCalendarStopsOnYourBiggestMonth(year: Int) {
        let calendar = CalendarYear(year)
        for month in 0..<12 {
            let days = calendar.days(inMonth: month)
            let review = YearInReview(year: year, you: Self.person("me", { days.contains($0) ? 20 : 1 }, year: year), others: [])
            #expect(review.bestMonth?.month == month)
            #expect(YearCalendarScene.month(atRow: YearCalendarScene.targetRow(in: review), in: review) == month)
            #expect(YearCalendarScene.month(atRow: 0, in: review) == 0)
        }
    }

    private nonisolated static func person(_ login: String, _ count: (Int) -> Int, year: Int) -> YearInReview.Person {
        .init(login: login, days: (0..<CalendarYear(year).dayCount).map(count))
    }

    nonisolated static let reviews: [(String, YearInReview)] = [
        ("one contribution, alone", YearInReview(year: 2026, you: person("a", { $0 == 364 ? 1 : 0 }, year: 2026), others: [])),
        ("every day, a leap year, long names", YearInReview(
            year: 2028, you: person("a-login-of-thirty-nine-characters-long1", { 900 + $0 % 7 * 400 }, year: 2028),
            others: [person("another-login-of-thirty-nine-character1", { 900 + $0 % 5 * 500 }, year: 2028)])),
        ("you took nothing", YearInReview(
            year: 2027, you: person("me", { $0 % 11 == 0 ? 1 : 0 }, year: 2027),
            others: (0..<30).map { n in person("pal-\(n)", { ($0 + n) % 3 + n }, year: 2027) })),
        ("only the others' year", YearInReview(
            year: 2026, you: person("me", { $0 == 0 ? 1 : 0 }, year: 2026), others: [person("ana", { _ in 0 }, year: 2026)])),
    ]

    @Test(arguments: reviews.indices)
    func everyMomentDraws(index: Int) throws {
        let (_, review) = Self.reviews[index]
        let timeline = YearStoryTimeline(review)
        let stage = YearStage(size: CGSize(width: 195, height: 422), top: 50, bottom: 17)
        for time in stride(from: 0, through: timeline.duration, by: 0.5) {
            let renderer = ImageRenderer(content: YearStoryFrame(review: review, timeline: timeline, stage: stage, time: time))
            let image = try #require(renderer.cgImage)
            #expect(image.width == 195 && image.height == 422)
        }
        for poster in YearPoster.tabs(for: review) {
            #expect(ImageRenderer(content: YearPosterView(review: review, poster: poster, width: 270)).cgImage?.width == 270)
        }
    }
}
