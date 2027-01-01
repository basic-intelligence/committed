import Foundation
import SwiftUI
import Testing
import UIKit
@testable import CommitStandingsiOS

/// The year in review through `AppModel` on the Sample board: the card in January, the story it
/// opens, the images it shares, and nothing before New Year.
@MainActor
struct YearInReviewAppTests {
    private func model(_ date: String, failing: Bool = false) async throws -> AppModel {
        let now = try Date(date, strategy: .iso8601)
        let services = SampleServices.make(.init(includesFailingCompetitor: failing), now: { now })
        let model = AppModel(services: services, backgroundTime: FakeBackgroundTime(), now: { now })
        await services.auth.refreshIdentity()
        await services.refresh.refreshAll(reason: .manual)
        return model
    }

    @Test func januaryHasACardThatPlaysTheSampleYear() async throws {
        let model = try await model("2027-01-02T12:00:00Z")
        await model.years.prepare()
        let review = try #require(model.years.card)
        #expect(review.year == 2026)
        #expect(review.streak?.length == 41)
        #expect(review.bestDay.map { review.calendar.longDate($0.day) } == "October 14")
        #expect(review.raceHeadline == ["You won", "by 12."])
        #expect(review.raceStory == "You took the lead on December 28.")
        #expect(review.featuredAward?.winner == "odile-m")
        #expect(YearStoryTimeline(review).entries.map(\.chapter) == YearStoryTimeline.Chapter.allCases)

        model.years.dismissCard()
        #expect(model.years.card == nil)
        #expect(model.years.review != nil)
    }

    /// The sample year tells the same story whichever year it's asked for.
    @Test(arguments: [2026, 2027, 2028, 2031])
    func theSampleYearHoldsInAnyYear(year: Int) throws {
        let others = SampleServices.people.filter { $0 != SampleServices.owner }
        let review = YearInReview(
            year: year, you: .init(login: SampleServices.owner, days: try #require(SampleYear.days(in: year, for: SampleServices.owner))),
            others: others.map { .init(login: $0, days: SampleYear.days(in: year, for: $0) ?? []) }
        )
        #expect(review.raceHeadline == ["You won", "by 12."])
        #expect(review.raceStory == "You took the lead on December 28.")
        #expect(review.streak?.length == 41)
        #expect(Set(review.awards.map(\.winner)).count > 2)
    }

    @Test func nothingShowsBeforeNewYear() async throws {
        // Still 2026 in every time zone.
        let model = try await model("2026-12-30T12:00:00Z")
        await model.years.prepare()
        #expect(model.years.year == nil)
        #expect(model.years.card == nil)
    }

    @Test func someoneWithoutAYearDoesntHoldUpTheAwards() async throws {
        let model = try await model("2027-01-02T12:00:00Z", failing: true)
        await model.years.prepare()
        #expect(model.years.isComplete)
        #expect(model.years.review?.awards.count == 6)
    }

    @Test func everyImageIsAStoryReadyToShare() async throws {
        let model = try await model("2027-01-02T12:00:00Z")
        await model.years.load()
        let review = try #require(model.years.review)
        for poster in YearPoster.allCases {
            let url = try YearPosterRenderer.file(poster, of: review, faces: YearFaces())
            let image = try #require(UIImage(contentsOfFile: url.path))
            #expect(image.size.width * image.scale == 1080)
            #expect(image.size.height * image.scale == 1920)
            Attachment.record(try Data(contentsOf: url), named: "year-\(poster.rawValue).png")
        }
    }

    /// Open, the iPhone Duo is nearly square: the story keeps its shape in the middle. The
    /// simulator can't be opened from the command line.
    @Test(arguments: [17.5, 37, 43.5])
    func theStoryFitsTheOpenDuo(time: Double) async throws {
        let model = try await model("2027-01-02T12:00:00Z")
        await model.years.load()
        let review = try #require(model.years.review)
        let size = CGSize(width: 951, height: 669)
        let stage = YearStage(size: size, top: 52, bottom: 21)
        let frame = YearStoryFrame(review: review, timeline: YearStoryTimeline(review), stage: stage, time: time)
            .environment(\.colorScheme, .dark)
        let image = try #require(ImageRenderer(content: frame).uiImage)
        #expect(image.size == size)
        Attachment.record(try #require(image.pngData()), named: "year-open-duo-\(time).png")
    }

    /// A build without the licensed recording plays the story silently.
    @Test func aBuildWithoutTheSoundtrackHasNoPlayer() {
        #expect(YearSoundtrackPlayer.bundled(in: Bundle(for: FakeBackgroundTime.self)) == nil)
    }
}
