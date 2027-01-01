import Foundation

/// One calendar year as GitHub's civil days name it: day 0 is January 1. The year in review works
/// in these day numbers, so a year reads the same in every time zone.
struct CalendarYear: Hashable, Sendable {
    let year: Int
    /// Days before each month starts, January first.
    let monthStarts: [Int]
    let dayCount: Int
    /// The weekday of January 1, Monday = 0. Weeks start on Monday here, as `FixedWeek` has them.
    let firstWeekday: Int

    init(_ year: Int) {
        self.year = year
        var starts: [Int] = []
        var days = 0
        for month in 1...12 {
            starts.append(days)
            days += CalendarMonth(year: year, month: month).dayCount
        }
        monthStarts = starts
        dayCount = days
        // Days from Monday, January 1, year 1 (proleptic Gregorian).
        let before = year - 1
        firstWeekday = (before * 365 + before / 4 - before / 100 + before / 400) % 7
    }

    /// 0 (January) through 11.
    func month(of day: Int) -> Int {
        monthStarts.lastIndex { $0 <= day } ?? 0
    }

    func days(inMonth month: Int) -> Range<Int> {
        let end = month + 1 < 12 ? monthStarts[month + 1] : dayCount
        return monthStarts[month]..<end
    }

    /// Monday = 0 … Sunday = 6.
    func weekday(of day: Int) -> Int { (day + firstWeekday) % 7 }

    /// The `"YYYY-MM-DD"` key GitHub's calendar uses.
    func key(of day: Int) -> String {
        let month = month(of: day)
        return ContributionHistory.key(year: year, month: month + 1, day: day - monthStarts[month] + 1)
    }

    static func monthName(_ month: Int) -> String { CalendarMonth(year: 2000, month: month + 1).name }

    /// "October 14".
    func longDate(_ day: Int) -> String {
        let month = month(of: day)
        return "\(Self.monthName(month)) \(day - monthStarts[month] + 1)"
    }

    /// "Oct 14".
    func shortDate(_ day: Int) -> String {
        let month = month(of: day)
        return "\(Self.monthName(month).prefix(3)) \(day - monthStarts[month] + 1)"
    }

    static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
}
