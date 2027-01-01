import Foundation

/// Your year in review: a finished calendar year of your own daily Contributions, and nobody else's.
/// Worked out from counts alone, with no clock and no network, so the story, the share images and the
/// tests all read the same numbers.
///
/// The rules:
/// - Only the year's own days count, January 1 through December 31.
/// - A streak is 2 days or more. When several runs, days or months share a best, the earliest holds
///   it, as in Your records.
/// - Everyone with a contribution wins one trophy, for what stood out in their own year (`AwardKind`).
struct YearInReview: Equatable, Sendable {
    struct Streak: Equatable, Sendable {
        let first: Int
        let last: Int
        var length: Int { last - first + 1 }
    }

    struct DayCount: Equatable, Sendable {
        let day: Int
        let count: Int
    }

    struct Month: Equatable, Sendable {
        /// 0 (January) through 11.
        let month: Int
        let total: Int
        /// The month's own biggest day.
        let topDay: DayCount
        /// Well above your usual month (1.4 times the average), and a few hundred or more in the year.
        let isHuge: Bool
    }

    /// The weekday you showed up least on.
    struct QuietDay: Equatable, Sendable {
        /// Monday = 0 … Sunday = 6.
        let weekday: Int
        let active: Int
        /// How many of them the year had: 52 or 53.
        let of: Int
    }

    /// What the trophy is for. The first of these your year reaches wins it.
    enum AwardKind: String, CaseIterable, Sendable {
        /// 30% or more of your contributions on Saturdays and Sundays; two days in seven are 29%.
        case weekendShipper
        /// July to December at least half again as busy as January to June.
        case strongFinish
        /// A contribution on at least four days in five.
        case steadyPace
        /// Your biggest day, which every year has.
        case bigDay
    }

    struct Award: Equatable, Sendable {
        let kind: AwardKind
        /// The winning number: a count, days, or a whole percentage.
        let value: Int
        /// The days it's about, for the squares. Empty when it's the whole year.
        let days: [Int]
    }

    let calendar: CalendarYear
    let login: String
    let days: [Int]
    /// Square brightness for each day, 0 (none) to 4 (your busiest quarter).
    let levels: [Int]
    let total: Int
    let activeDays: Int
    let streak: Streak?
    let bestDay: DayCount?
    let bestMonth: Month?
    /// Days with a contribution on each weekday, Monday first.
    let activeByWeekday: [Int]
    /// nil for a short or a perfect year, where no weekday stands out.
    let quietDay: QuietDay?
    /// nil only for a year with nothing in it.
    let award: Award?

    var year: Int { calendar.year }

    /// The days a year needs before its quietest weekday says anything.
    static let minimumDaysForQuietDay = 60
    /// The contributions a year needs before a percentage of them wins the trophy.
    static let minimumForShares = 100

    // MARK: Derivation

    /// `days` is a count for each day of `year`, January 1 first.
    init(year: Int, login: String, days: [Int]) {
        let calendar = CalendarYear(year)
        let days = Self.fitted(days, to: calendar)
        self.calendar = calendar
        self.login = login
        self.days = days
        levels = Self.levels(days)
        total = days.reduce(0, +)
        activeDays = days.count { $0 > 0 }
        streak = Self.longestStreak(days)
        bestDay = Self.biggestDay(days)
        bestMonth = Self.bestMonth(days, in: calendar)

        var active = Array(repeating: 0, count: 7)
        var all = Array(repeating: 0, count: 7)
        var counts = Array(repeating: 0, count: 7)
        for (day, count) in days.enumerated() {
            let weekday = calendar.weekday(of: day)
            all[weekday] += 1
            counts[weekday] += count
            if count > 0 { active[weekday] += 1 }
        }
        activeByWeekday = active
        // The fewest days, then the fewest contributions, then the later in the week.
        let quietest = (0..<7).min { (active[$0], counts[$0], -$0) < (active[$1], counts[$1], -$1) } ?? 6
        quietDay = activeDays >= Self.minimumDaysForQuietDay && active[quietest] < all[quietest]
            ? QuietDay(weekday: quietest, active: active[quietest], of: all[quietest]) : nil
        award = Self.award(days, in: calendar)
    }

    /// Exactly the year's days: a short calendar reads 0 to the end.
    private static func fitted(_ days: [Int], to calendar: CalendarYear) -> [Int] {
        Array(days.prefix(calendar.dayCount)) + Array(repeating: 0, count: max(0, calendar.dayCount - days.count))
    }

    /// Quarters of your own active days, so a quiet year still shows its shape.
    static func levels(_ days: [Int]) -> [Int] {
        let active = days.filter { $0 > 0 }.sorted()
        guard let least = active.first, let most = active.last else { return days.map { _ in 0 } }
        return days.map { count in
            guard count > 0 else { return 0 }
            guard least < most else { return 3 }
            // How many active days had fewer.
            var low = 0
            var high = active.count
            while low < high {
                let middle = (low + high) / 2
                if active[middle] < count { low = middle + 1 } else { high = middle }
            }
            return min(4, 1 + low * 4 / active.count)
        }
    }

    static func longestStreak(_ days: [Int]) -> Streak? {
        var best: Streak?
        var start: Int?
        for day in 0...days.count {
            if day < days.count, days[day] > 0 {
                if start == nil { start = day }
            } else if let first = start {
                let run = Streak(first: first, last: day - 1)
                if run.length >= 2, run.length > (best?.length ?? 0) { best = run }
                start = nil
            }
        }
        return best
    }

    private static func biggestDay(_ days: [Int]) -> DayCount? {
        var best: DayCount?
        for (day, count) in days.enumerated() where count > (best?.count ?? 0) {
            best = DayCount(day: day, count: count)
        }
        return best
    }

    private static func bestMonth(_ days: [Int], in calendar: CalendarYear) -> Month? {
        let totals = (0..<12).map { days[calendar.days(inMonth: $0)].reduce(0, +) }
        guard let most = totals.max(), most > 0, let month = totals.firstIndex(of: most) else { return nil }
        let range = calendar.days(inMonth: month)
        guard let top = biggestDay(Array(days[range])) else { return nil }
        let year = totals.reduce(0, +)
        return Month(month: month, total: most, topDay: DayCount(day: range.lowerBound + top.day, count: top.count),
                     isHuge: year >= 200 && Double(most) >= 1.4 * Double(year) / 12)
    }

    private static func award(_ days: [Int], in calendar: CalendarYear) -> Award? {
        guard let best = biggestDay(days) else { return nil }
        let total = days.reduce(0, +)
        func percent(_ share: Double) -> Int { Int((share * 100).rounded()) }

        if total >= minimumForShares {
            let weekends = days.indices.filter { calendar.weekday(of: $0) >= 5 }
            let share = Double(weekends.reduce(0) { $0 + days[$1] }) / Double(total)
            if share >= 0.3 { return Award(kind: .weekendShipper, value: percent(share), days: weekends) }

            let july = calendar.monthStarts[6]
            let before = days[..<july].reduce(0, +)
            let growth = Double(total - before) / Double(max(before, 1)) - 1
            // From next to nothing, any growth is thousands of percent.
            if before >= minimumForShares / 2, growth >= 0.5 {
                return Award(kind: .strongFinish, value: percent(growth), days: Array(july..<days.count))
            }
        }
        let active = days.count { $0 > 0 }
        if active * 5 >= days.count * 4 { return Award(kind: .steadyPace, value: active, days: []) }
        return Award(kind: .bigDay, value: best.count, days: [best.day])
    }
}

// MARK: - Copy

extension YearInReview {
    /// "Your 2026".
    static func title(_ year: Int) -> String { "Your \(year)" }

    private static func plural(_ count: Int, _ word: String) -> String { PersonSummary.plural(count, word) }

    /// "Thu, Jan 1".
    var firstDayText: String {
        "\(CalendarYear.weekdayNames[calendar.weekday(of: 0)].prefix(3)), Jan 1"
    }

    /// "October was huge.", or "October was your best." in a year without a standout.
    var monthVerdict: [String] { bestMonth?.isHuge == true ? ["was", "huge."] : ["was", "your", "best."] }

    /// "October 14, your best day: 612".
    var topDayText: String? {
        guard let bestMonth else { return nil }
        let top = bestMonth.topDay
        let label = top == bestDay ? "your best day" : "its best day"
        return "\(calendar.longDate(top.day)), \(label): \(top.count.formatted())"
    }

    /// "September 14 to October 24".
    func span(_ streak: Streak) -> String {
        "\(calendar.longDate(streak.first)) to \(calendar.longDate(streak.last))"
    }

    /// "Sundays."
    var quietDayTitle: String? { quietDay.map { "\(CalendarYear.weekdayNames[$0.weekday])s." } }

    /// "You showed up for 14 of 52."
    var quietDayDetail: String? { quietDay.map { "You showed up for \($0.active) of \($0.of)." } }

    /// One line of your year's release notes.
    struct Note: Equatable, Sendable, Identifiable {
        let label: String
        let title: String
        let detail: String
        var id: String { label }
    }

    /// "ari-linden v2026", as release notes.
    var notes: [Note] {
        var notes = [Note(label: "New", title: Self.plural(total, "contribution"),
                          detail: "Across \(Self.plural(activeDays, "day"))")]
        if let streak {
            notes.append(Note(label: "Uptime", title: "\(streak.length) days in a row", detail: span(streak)))
        }
        if let bestDay {
            notes.append(Note(label: "Improved", title: "Best day: \(bestDay.count.formatted())",
                              detail: calendar.longDate(bestDay.day)))
        }
        if let bestMonth {
            notes.append(Note(label: "Changed", title: "\(CalendarYear.monthName(bestMonth.month)): \(bestMonth.total.formatted())",
                              detail: "Your biggest month"))
        }
        if let quietDay {
            notes.append(Note(label: "Known", title: "\(CalendarYear.weekdayNames[quietDay.weekday])s",
                              detail: "Closed as won’t fix"))
        }
        return notes
    }

    /// The release notes as Markdown, for a GitHub README.
    var markdown: String {
        let sections = notes.map { note -> String in
            let detail = note.detail.prefix(1).lowercased() + note.detail.dropFirst()
            // Dates keep their capital.
            let isDate = note.label == "Uptime" || note.label == "Improved"
            return "**\(note.label == "Known" ? "Known issues" : note.label)**\n- \(note.title) (\(isDate ? note.detail : detail))"
        }
        return (["## \(login) v\(String(year))"] + sections).joined(separator: "\n\n")
            + "\n\nMade with [Committed](https://gitcommitted.app)\n"
    }

    // MARK: The trophy

    /// The trophy's big line, split around its number: "353" / " active days."
    func headline(_ award: Award) -> (number: String, rest: String) {
        switch award.kind {
        case .weekendShipper: ("\(award.value)%", " on weekends.")
        case .strongFinish: ("+\(award.value.formatted())%", " from July.")
        case .steadyPace: ("\(award.value)", " active days.")
        case .bigDay: ("\(award.value.formatted())", " in one day.")
        }
    }

    /// Under the big line: when, or against what.
    func detail(_ award: Award) -> String {
        switch award.kind {
        case .weekendShipper: "Saturdays and Sundays"
        case .strongFinish: "Compared with January to June"
        case .steadyPace: "January 1 to December 31"
        case .bigDay: calendar.longDate(award.days.first ?? 0)
        }
    }
}

extension YearInReview.AwardKind {
    var title: String { words.joined(separator: " ") }

    /// The title's two words, a line each in the story.
    var words: [String] {
        switch self {
        case .weekendShipper: ["Weekend", "shipper"]
        case .strongFinish: ["Strong", "finish"]
        case .steadyPace: ["Steady", "pace"]
        case .bigDay: ["Big", "day"]
        }
    }
}
