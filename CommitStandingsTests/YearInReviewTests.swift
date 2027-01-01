import Foundation
import Testing
@testable import CommitStandings

/// The year in review's rules: what counts, what your trophy is for, and what it says. Everything here
/// is worked out from your own day counts alone.
struct YearInReviewTests {
    /// A 2026 of zeros with these days set ("10-14": 52).
    private func days(_ counts: [String: Int], year: Int = 2026) -> [Int] {
        let calendar = CalendarYear(year)
        return (0..<calendar.dayCount).map { counts[String(calendar.key(of: $0).dropFirst(5))] ?? 0 }
    }

    private func every(_ count: Int, year: Int = 2026, where include: (Int) -> Bool = { _ in true }) -> [Int] {
        (0..<CalendarYear(year).dayCount).map { include($0) ? count : 0 }
    }

    private func review(_ days: [Int], year: Int = 2026) -> YearInReview {
        YearInReview(year: year, login: "me", days: days)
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
        let review = review(every(0))
        #expect(review.total == 0)
        #expect(review.streak == nil && review.bestDay == nil && review.bestMonth == nil && review.quietDay == nil)
        #expect(review.award == nil)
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

    // MARK: Your trophy

    private func line(_ review: YearInReview) -> String? {
        review.award.map { award in
            let line = review.headline(award)
            return "\(award.kind.title): \(line.number)\(line.rest) \(review.detail(award))"
        }
    }

    /// Weekdays and weekends of 2026 at these counts, doubled or not from July.
    private func year(weekday: Int, weekend: Int, fromJuly factor: Int = 1) -> [Int] {
        let calendar = CalendarYear(2026)
        return (0..<365).map { day in
            (calendar.weekday(of: day) >= 5 ? weekend : weekday) * (day >= calendar.monthStarts[6] ? factor : 1)
        }
    }

    @Test func theTrophyIsForWhatStoodOutInYourYear() {
        #expect(line(review(year(weekday: 4, weekend: 5))) == "Weekend shipper: 33% on weekends. Saturdays and Sundays")
        #expect(line(review(year(weekday: 4, weekend: 1, fromJuly: 2)))
            == "Strong finish: +104% from July. Compared with January to June")
        #expect(line(review(every(1))) == "Steady pace: 365 active days. January 1 to December 31")
        #expect(line(review(days(["03-03": 96, "09-09": 97]))) == "Big day: 97 in one day. September 9")
    }

    /// The same amount every day is 29% on weekends, which isn't a weekend shipper.
    @Test func anEvenWeekIsntAWeekendShipper() {
        #expect(review(every(10)).award?.kind == .steadyPace)
        #expect(review(year(weekday: 10, weekend: 11)).award?.kind == .weekendShipper)
    }

    /// Weekends come first, then the finish, then the days.
    @Test func aYearThatReachesSeveralWinsTheFirst() {
        #expect(review(year(weekday: 2, weekend: 9, fromJuly: 3)).award?.kind == .weekendShipper)
        #expect(review(year(weekday: 2, weekend: 2, fromJuly: 3)).award?.kind == .strongFinish)
    }

    @Test func aFewContributionsCantWinOnAPercentage() {
        // All on a Saturday, and all from July.
        #expect(review(days(["01-03": 5])).award?.kind == .bigDay)
        #expect(review(days(["02-02": 1, "08-03": 99, "08-04": 90])).award?.kind == .bigDay)
    }

    @Test func fourDaysInFiveIsSteady() {
        #expect(review(every(1) { $0 < 292 }).award?.kind == .steadyPace)
        #expect(review(every(1) { $0 < 291 }).award?.kind == .bigDay)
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
