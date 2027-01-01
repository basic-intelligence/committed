import Foundation
import Testing
@testable import CommitStandings

/// The year in review's rules: what counts, who wins, and what it says. Everything here is worked
/// out from day counts alone.
struct YearInReviewTests {
    private typealias Person = YearInReview.Person

    /// A 2026 of zeros with these days set ("10-14": 52).
    private func days(_ counts: [String: Int], year: Int = 2026) -> [Int] {
        let calendar = CalendarYear(year)
        return (0..<calendar.dayCount).map { counts[String(calendar.key(of: $0).dropFirst(5))] ?? 0 }
    }

    private func every(_ count: Int, year: Int = 2026, where include: (Int) -> Bool = { _ in true }) -> [Int] {
        (0..<CalendarYear(year).dayCount).map { include($0) ? count : 0 }
    }

    private func review(_ you: [Int], _ others: [String: [Int]] = [:], year: Int = 2026, everyoneLoaded: Bool = true) -> YearInReview {
        YearInReview(year: year, you: Person(login: "me", days: you),
                     others: others.sorted { $0.key < $1.key }.map { Person(login: $0.key, days: $0.value) },
                     everyoneLoaded: everyoneLoaded)
    }

    // MARK: The calendar

    @Test(arguments: [(2026, 365, 3), (2027, 365, 4), (2028, 366, 5), (2000, 366, 5), (2100, 365, 4)])
    func aYearKnowsItsDaysAndWhereItStarts(year: Int, days: Int, weekday: Int) {
        let calendar = CalendarYear(year)
        #expect(calendar.dayCount == days)
        #expect(calendar.firstWeekday == weekday)
        #expect(calendar.key(of: 0) == "\(year)-01-01")
        #expect(calendar.key(of: days - 1) == "\(year)-12-31")
    }

    @Test func leapDayHasItsOwnSquare() {
        let calendar = CalendarYear(2028)
        #expect(calendar.key(of: 59) == "2028-02-29")
        #expect(calendar.longDate(59) == "February 29")
        #expect(calendar.shortDate(60) == "Mar 1")
        #expect(calendar.days(inMonth: 1).count == 29)
    }

    // MARK: Your year

    @Test func aYearOfNothingHasNothingToSay() {
        let review = review(every(0), ["ana": every(1)])
        #expect(review.total == 0)
        #expect(review.streak == nil && review.bestDay == nil && review.bestMonth == nil && review.quietDay == nil)
        #expect(review.race == nil && review.awards.isEmpty && review.featuredAward == nil)
        #expect(Set(review.levels) == [0])
    }

    @Test func totalsStreakAndBestDay() {
        let review = review(days(["03-01": 2, "03-02": 1, "03-03": 4, "05-09": 9, "08-01": 9, "08-02": 1]))
        #expect(review.total == 26)
        #expect(review.activeDays == 6)
        #expect(review.streak?.length == 3)
        #expect(review.streak.map(review.span) == "March 1 to March 3")
        // Two days share the best: the earlier holds it.
        #expect(review.bestDay.map { review.calendar.longDate($0.day) } == "May 9")
    }

    @Test func aStreakCanRunToTheYearsLastDay() {
        #expect(review(days(["12-30": 1, "12-31": 1])).streak.map(review(every(0)).span) == "December 30 to December 31")
        #expect(review(every(1)).streak?.length == 365)
        // One day alone isn't a streak.
        #expect(review(days(["12-31": 5])).streak == nil)
    }

    @Test func aShortCalendarReadsZeroToTheEnd() {
        let review = review([3, 4])
        #expect(review.days.count == 365)
        #expect(review.total == 7)
    }

    @Test func levelsAreQuartersOfYourOwnActiveDays() {
        #expect(YearInReview.levels([0, 1, 2, 3, 4]) == [0, 1, 2, 3, 4])
        #expect(YearInReview.levels([0, 7, 7]) == [0, 3, 3])
        #expect(YearInReview.levels([1, 1, 1, 900]) == [1, 1, 1, 4])
    }

    @Test func theMonthIsHugeOnlyWhenItStandsOut() {
        let steady = review(every(1))
        #expect(steady.bestMonth?.month == 0)
        #expect(steady.monthVerdict == ["was", "your", "best."])
        let october = review(every(1).enumerated().map { CalendarYear(2026).month(of: $0.offset) == 9 ? 6 : $0.element })
        #expect(october.bestMonth?.month == 9)
        #expect(october.monthVerdict == ["was", "huge."])
    }

    @Test func theQuietDayNeedsAYearLongEnoughAndADayMissed() {
        let calendar = CalendarYear(2026)
        let noSundays = review(every(2) { calendar.weekday(of: $0) != 6 })
        #expect(noSundays.quietDayTitle == "Sundays.")
        #expect(noSundays.quietDayDetail == "You showed up for 0 of 52.")
        #expect(review(every(1)).quietDay == nil)
        #expect(review(every(1) { $0 < 20 }).quietDay == nil)
    }

    // MARK: Against the board

    @Test func nothingIsComparedUntilEveryoneHasAnswered() {
        let review = review(every(2), ["ana": every(1)], everyoneLoaded: false)
        #expect(review.total == 730)
        #expect(review.race == nil && review.awards.isEmpty && review.fixed == nil)
        #expect(!review.notes.contains { $0.label == "Fixed" })
    }

    @Test func theRaceIsWithWhoeverIsNearest() {
        let won = review(every(3), ["ana": every(2), "ben": every(1)])
        #expect(won.race?.rival == "ana")
        #expect(won.raceHeadline == ["You won", "by 365."])
        #expect(won.raceGap == nil)
        #expect(won.raceStory == "You led all year.")

        let third = review(every(1), ["ana": every(2), "ben": every(3), "cy": every(0)])
        #expect(third.race?.rival == "ana")
        #expect(third.raceHeadline == ["You came", "3rd of 4."])
        #expect(third.raceGap == "365 behind ana.")
    }

    @Test func aTieCountsForYou() {
        let review = review(every(1), ["ana": every(1)])
        #expect(review.raceHeadline == ["You tied", "for first."])
        #expect(review.awards.first?.isYou == true)
    }

    @Test func passingSomeoneIsDatedAndFixed() {
        // Ana leads from January 1; you pass her on December 28.
        var you = every(1)
        you[CalendarYear(2026).monthStarts[11] + 27] = 400
        let review = review(you, ["ana": every(2)])
        #expect(review.raceStory == "You took the lead on December 28.")
        #expect(review.fixed == .init(login: "ana", day: 361))
        #expect(review.notes.contains { $0.title == "ana being ahead" && $0.detail == "Resolved December 28" })
    }

    @Test(arguments: [(1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (11, "11th"), (12, "12th"), (13, "13th"),
                      (21, "21st"), (102, "102nd"), (111, "111th")])
    func ordinals(number: Int, text: String) {
        #expect(YearInReview.ordinal(number) == text)
    }

    // MARK: Awards

    @Test func eachAwardGoesToWhoeverEarnedIt() throws {
        let calendar = CalendarYear(2026)
        let review = review(every(10) { $0 % 2 == 0 }, [
            "ana": every(1),
            "ben": every(5) { calendar.weekday(of: $0) >= 5 },
            "cy": days(["03-03": 96, "09-09": 97]),
        ])
        let winners = Dictionary(uniqueKeysWithValues: review.awards.map { ($0.kind, $0) })
        #expect(winners[.mostContributions]?.isYou == true)
        #expect(winners[.longestStreak]?.winner == "ana")
        #expect(winners[.biggestDay]?.winner == "cy")
        #expect(winners[.weekendShipper]?.winner == "ben")
        #expect(winners[.steadiestPace]?.winner == "ana")
        let biggest = try #require(winners[.biggestDay])
        #expect(review.caption(biggest) == "97 on Sep 9")
        let weekends = try #require(winners[.weekendShipper])
        #expect(review.caption(weekends) == "100% Sat + Sun")
        // The story reveals someone else's, the longest streak first.
        #expect(review.featuredAward?.kind == .longestStreak)
        #expect(review.cabinetHeadline == ["You took", "one home."])
    }

    @Test func aFewContributionsCantWinOnAPercentage() {
        let review = review(every(1), ["ana": days(["01-03": 5])])
        #expect(review.awards.first { $0.kind == .weekendShipper }?.winner == "me")
    }

    @Test func takingEveryAwardShowsYours() {
        let review = review(every(5).enumerated().map { $0.offset > 181 ? 9 : $0.element }, ["ana": days(["01-01": 1])])
        #expect(review.awards.allSatisfy { $0.isYou })
        #expect(review.cabinetHeadline == ["You took", "every one."])
        #expect(review.featuredAward?.isYou == true)
    }

    // MARK: The notes

    @Test func theNotesAsMarkdown() {
        let review = review(days(["03-01": 2, "03-02": 1]))
        #expect(review.markdown == """
        ## me v2026

        **New**
        - 3 contributions (across 2 days)

        **Uptime**
        - 2 days in a row (March 1 to March 2)

        **Improved**
        - Best day: 2 (March 1)

        **Changed**
        - March: 3 (your biggest month)

        Made with [Committed](https://gitcommitted.app)

        """)
    }
}
