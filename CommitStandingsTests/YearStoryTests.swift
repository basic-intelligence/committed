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

    private func review(_ days: [Int]) -> YearInReview {
        YearInReview(year: 2026, login: "me", days: days)
    }

    /// Everything: a streak, a quiet day, a trophy.
    private var full: YearInReview { review((0..<365).map { $0 % 7 == 3 ? 0 : 2 }) }

    // MARK: Running order

    @Test func aFullYearPlaysEveryChapterInStepWithTheMusic() {
        let timeline = YearStoryTimeline(full)
        #expect(timeline.entries.map(\.chapter) == YearStoryTimeline.Chapter.allCases)
        #expect(timeline.duration == 38)
        #expect(timeline.entries.allSatisfy { $0.start == $0.music })
        // Whole 2-second bars, so a jump never loses the beat.
        #expect(YearStoryTimeline.lengths.allSatisfy { $0.seconds.truncatingRemainder(dividingBy: 2) == 0 })
    }

    @Test func aShortYearSkipsWhatItHasNothingToSayAbout() {
        let timeline = YearStoryTimeline(review((0..<365).map { $0 == 5 ? 3 : 0 }))
        #expect(timeline.entries.map(\.chapter) == [.days, .total, .notes, .trophy, .award])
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

    // MARK: Squares

    /// One at a time, each sooner after the last until they ease off, and all of them in by the end.
    @Test(arguments: [2, 14, 31, 100, 259, 335, 366])
    func squaresLandOneAtATimeFasterAndFaster(count: Int) {
        let ramp = YearRamp(count: count, start: 2, end: 5)
        let arrivals = (0..<count).map(ramp.arrival)
        #expect(arrivals.first == 2)
        #expect(abs(arrivals[count - 1] - 5) < 0.001)
        let gaps = zip(arrivals.dropFirst(), arrivals).map { $0 - $1 }
        #expect(gaps.allSatisfy { $0 > 0 })
        let turn = arrivals.firstIndex { $0 > 2 + 3 * 0.85 } ?? count
        #expect(zip(gaps.dropFirst(), gaps).prefix(max(0, turn - 2)).allSatisfy { $0 < $1 })
        for index in 0..<count { #expect(ramp.arrived(at: arrivals[index] + 1e-6) == index + 1) }
        #expect(ramp.arrived(at: 1.9) == 0 && ramp.arrived(at: 9) == count)
    }

    @Test func aRampOfOneOrNoneHoldsUp() {
        #expect(YearRamp(count: 1, start: 1, end: 2).arrived(at: 1) == 1)
        #expect(YearRamp(count: 0, start: 1, end: 2).arrived(at: 2) == 0)
    }

    /// The total counts the squares as they land, from your biggest month to the whole year.
    @Test func theTotalCountsTheSquaresThatHaveLanded() {
        let review = review((0..<365).map { $0 * 7 % 11 + ((181..<212).contains($0) ? 30 : 0) })
        let counts = stride(from: 0, through: 3, by: 0.05).map { YearCalendarScene.count(at: $0, in: review) }
        #expect(counts.first == review.bestMonth?.total)
        #expect(counts.last == review.total)
        #expect(zip(counts.dropFirst(), counts).allSatisfy { $0 >= $1 })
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
        for _ in 0..<7 { player.next() }
        #expect(player.isFinished && !player.isPlaying)
        #expect(drums.log.last == "play 38.0")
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
        #expect(review.spoken(.award) == "You. Steady pace: 313 active days. January 1 to December 31.")
    }
}

/// Draws the story for the years most likely to trip it: every half second of each, and every image.
@MainActor
struct YearStoryRenderTests {
    /// The squares stop at the end of your biggest month, and that's the month the heading names.
    @Test(arguments: 2026...2037)
    func theCalendarStopsOnYourBiggestMonth(year: Int) {
        let calendar = CalendarYear(year)
        for month in 0..<12 {
            let days = calendar.days(inMonth: month)
            let review = Self.review("me", { days.contains($0) ? 20 : 1 }, year: year)
            #expect(review.bestMonth?.month == month)
            #expect(YearCalendarScene.month(at: 5, in: review) == month)
            #expect(YearCalendarScene.month(at: 2, in: review) == 0)
        }
    }

    /// Every square arrives where it can be seen, on the design and below the heading. One that has
    /// more than a frame to itself is still there when it has landed; the rest stream past.
    @Test(arguments: 2026...2037)
    func noSquareLandsOutOfView(year: Int) {
        let calendar = CalendarYear(year)
        for month in 0..<12 {
            let busiest = calendar.days(inMonth: month)
            let review = Self.review("me", { busiest.contains($0) ? 20 : 1 }, year: year)
            let ramp = YearCalendarScene.opening(in: review)
            let missed = (1..<ramp.count).filter { day in
                let alone = ramp.arrival(day) - ramp.arrival(day - 1) > 1.0 / 60
                return (alone ? [0, YearRamp.landing] : [0]).contains { after in
                    let camera = YearCalendarScene.Camera(at: ramp.arrival(day) + after, in: review)
                    let spot = camera.origin(of: day)
                    return spot.x < 0 || spot.x + camera.cell > YearStage.design.width
                        || spot.y < 230 || spot.y + camera.cell > YearStage.design.height
                }
            }
            #expect(missed.isEmpty, "\(CalendarYear.monthName(month)): days \(missed.prefix(5))")
        }
    }

    private nonisolated static func review(_ login: String, _ count: (Int) -> Int, year: Int) -> YearInReview {
        .init(year: year, login: login, days: (0..<CalendarYear(year).dayCount).map(count))
    }

    nonisolated static let reviews: [(String, YearInReview)] = [
        ("one contribution", review("a", { $0 == 364 ? 1 : 0 }, year: 2026)),
        ("every day, a leap year, a long name", review("a-login-of-thirty-nine-characters-long1", { 900 + $0 % 7 * 400 }, year: 2028)),
        ("a strong finish", review("me", { $0 < 181 ? $0 % 3 : 9_000 }, year: 2027)),
        ("weekends", review("me", { [1, 2].contains($0 % 7) ? 3 : 0 }, year: 2026)),
        ("every eleventh day", review("me", { $0 % 11 == 0 ? 1 : 0 }, year: 2027)),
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
        for poster in YearPoster.allCases {
            #expect(ImageRenderer(content: YearPosterView(review: review, poster: poster, width: 270)).cgImage?.width == 270)
        }
    }
}
