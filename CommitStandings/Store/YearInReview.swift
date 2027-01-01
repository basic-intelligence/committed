import Foundation

/// Your year in review: a finished calendar year of your daily Contributions, and how it compared
/// with the people on your board. Worked out from counts alone (`YearCounts`), with no clock and no
/// network, so the story, the share images and the tests all read the same numbers.
///
/// The rules:
/// - Only the year's own days count, January 1 through December 31.
/// - A streak is 2 days or more. When several runs, days or months share a best, the earliest holds
///   it, as in Your records.
/// - Against other people, a tie counts for you, then for whoever comes first on the board.
/// - Nothing is compared until everyone on the board has answered (`everyoneLoaded`): a missing
///   person could be the one who won.
struct YearInReview: Equatable, Sendable {
    /// One person's year: a count for each day, January 1 first.
    struct Person: Equatable, Sendable {
        let login: String
        let days: [Int]
    }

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

    /// You and the person nearest you in the year's totals: whoever came second if you won, or the
    /// one just ahead of you.
    struct Race: Equatable, Sendable {
        let rank: Int
        let people: Int
        let rival: String
        let yourTotal: Int
        let rivalTotal: Int
        /// Running totals, one per day.
        let yours: [Int]
        let theirs: [Int]
        let story: PersonSummary.Story

        var gap: Int { abs(yourTotal - rivalTotal) }
        var youWon: Bool { rank == 1 }
    }

    /// Someone you passed during the year and stayed ahead of.
    struct Fixed: Equatable, Sendable {
        let login: String
        let day: Int
    }

    enum AwardKind: String, CaseIterable, Sendable {
        case mostContributions, longestStreak, biggestDay, weekendShipper, strongestFinish, steadiestPace
    }

    struct Award: Equatable, Sendable, Identifiable {
        let kind: AwardKind
        let winner: String
        let isYou: Bool
        /// The winning number: a count, days, or a whole percentage.
        let value: Int
        /// The winner's days it's about, for the squares: their streak, their biggest day, their
        /// weekends. Empty when it's the whole year.
        let days: [Int]
        /// The winner's square brightness for each day, 0 to 4.
        let levels: [Int]

        var id: AwardKind { kind }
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
    let race: Race?
    let fixed: Fixed?
    let awards: [Award]
    /// Everyone the awards compared, by total, the most first.
    let contenders: [String]

    var year: Int { calendar.year }

    /// The award the story reveals: someone else's, the longest streak for choice. Yours when you
    /// took them all.
    var featuredAward: Award? {
        let order: [AwardKind] = [.longestStreak, .biggestDay, .steadiestPace, .weekendShipper, .strongestFinish,
                                  .mostContributions]
        let ranked = order.compactMap { kind in awards.first { $0.kind == kind } }
        return ranked.first { !$0.isYou } ?? ranked.first
    }

    /// The days a year needs before its quietest weekday says anything.
    static let minimumDaysForQuietDay = 60
    /// The contributions someone needs before a percentage of them wins an award.
    static let minimumForShares = 100

    // MARK: Derivation

    /// `you` and everyone else on the board, in the board's own order. `everyoneLoaded` is false
    /// while somebody's year couldn't be fetched, which leaves out everything that compares people.
    init(year: Int, you: Person, others: [Person], everyoneLoaded: Bool = true) {
        let calendar = CalendarYear(year)
        let days = Self.fitted(you.days, to: calendar)
        self.calendar = calendar
        login = you.login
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

        let rivals = everyoneLoaded
            ? others.map { Person(login: $0.login, days: Self.fitted($0.days, to: calendar)) } : []
        guard !rivals.isEmpty, total > 0 else {
            race = nil
            fixed = nil
            awards = []
            contenders = []
            return
        }
        let everyone = [Person(login: you.login, days: days)] + rivals
        let ranked = everyone.enumerated()
            .map { (index: $0.offset, person: $0.element, total: $0.element.days.reduce(0, +)) }
            .sorted { ($1.total, $0.index) < ($0.total, $1.index) }
        contenders = ranked.map(\.person.login)
        race = Self.race(ranked.map { ($0.person, $0.total) }, you: you.login)
        fixed = Self.fixed(you: days, rivals: rivals)
        awards = AwardKind.allCases.compactMap { Self.award($0, among: everyone, in: calendar) }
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

    private static func race(_ ranked: [(person: Person, total: Int)], you login: String) -> Race? {
        guard ranked.count > 1, let place = ranked.firstIndex(where: { $0.person.login == login }) else { return nil }
        let rival = ranked[place == 0 ? 1 : place - 1]
        let yours = PersonSummary.Race.running(ranked[place].person.days)
        let theirs = PersonSummary.Race.running(rival.person.days)
        return Race(rank: place + 1, people: ranked.count, rival: rival.person.login,
                    yourTotal: ranked[place].total, rivalTotal: rival.total, yours: yours, theirs: theirs,
                    story: .of(yours: yours, theirs: theirs))
    }

    /// The latest rival you passed for good, once the year's first two weeks had settled.
    private static func fixed(you: [Int], rivals: [Person]) -> Fixed? {
        let yours = PersonSummary.Race.running(you)
        var latest: Fixed?
        for rival in rivals {
            let story = PersonSummary.Story.of(yours: yours, theirs: PersonSummary.Race.running(rival.days))
            guard case let .passed(.you, day, _) = story, day > 14, day - 1 > (latest?.day ?? -1) else { continue }
            latest = Fixed(login: rival.login, day: day - 1)
        }
        return latest
    }

    private static func award(_ kind: AwardKind, among people: [Person], in calendar: CalendarYear) -> Award? {
        /// How a person scores, and the whole number shown for it. nil: not in the running.
        func score(_ days: [Int]) -> (rank: Double, value: Int, days: [Int])? {
            let total = days.reduce(0, +)
            guard total > 0 else { return nil }
            switch kind {
            case .mostContributions:
                return (Double(total), total, [])
            case .longestStreak:
                guard let streak = longestStreak(days) else { return nil }
                return (Double(streak.length), streak.length, Array(streak.first...streak.last))
            case .biggestDay:
                guard let day = biggestDay(days) else { return nil }
                return (Double(day.count), day.count, [day.day])
            case .weekendShipper:
                guard total >= minimumForShares else { return nil }
                let weekend = days.indices.filter { calendar.weekday(of: $0) >= 5 }
                let share = Double(weekend.reduce(0) { $0 + days[$1] }) / Double(total)
                let percent = Int((share * 100).rounded())
                return percent > 0 ? (share, percent, weekend) : nil
            case .strongestFinish:
                let july = calendar.monthStarts[6]
                let before = days[..<july].reduce(0, +)
                guard total >= minimumForShares, before >= minimumForShares / 2 else { return nil }
                let growth = Double(total - before) / Double(before) - 1
                let percent = Int((growth * 100).rounded())
                return percent > 0 ? (growth, percent, Array(july..<days.count)) : nil
            case .steadiestPace:
                let active = days.count { $0 > 0 }
                return (Double(active), active, [])
            }
        }
        var best: (person: Person, rank: Double, value: Int, days: [Int])?
        for person in people {
            guard let score = score(person.days), score.rank > (best?.rank ?? 0) else { continue }
            best = (person, score.rank, score.value, score.days)
        }
        return best.map {
            Award(kind: kind, winner: $0.person.login, isYou: $0.person.login == people[0].login,
                  value: $0.value, days: $0.days, levels: levels($0.person.days))
        }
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
        if let fixed {
            notes.append(Note(label: "Fixed", title: "\(fixed.login) being ahead",
                              detail: "Resolved \(calendar.longDate(fixed.day))"))
        } else if let bestMonth {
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

    // MARK: The race

    /// "You won" / "by 12.", "You came" / "3rd of 6.", "You tied" / "for first."
    var raceHeadline: [String] {
        guard let race else { return [] }
        if race.youWon { return race.gap == 0 ? ["You tied", "for first."] : ["You won", "by \(race.gap.formatted())."] }
        return ["You came", "\(Self.ordinal(race.rank)) of \(race.people)."]
    }

    /// Who passed whom, and when: "You took the lead on December 28."
    var raceStory: String? {
        guard let race else { return nil }
        func name(_ side: PersonSummary.Side) -> String { side == .you ? "You" : race.rival }
        func on(_ day: Int) -> String { calendar.longDate(day - 1) }
        switch race.story {
        case .level: return "Level all year."
        case let .led(side): return "\(name(side)) led all year."
        case let .pulledAhead(side, day): return "\(name(side)) pulled ahead on \(on(day))."
        case let .passed(side, day, _): return "\(name(side)) took the lead on \(on(day))."
        case let .caught(side, day): return "\(name(side)) drew level on \(on(day))."
        }
    }

    /// "412 behind ezra-q." when you didn't win; the winner's gap is the headline.
    var raceGap: String? {
        guard let race, !race.youWon else { return nil }
        return "\(race.gap.formatted()) behind \(race.rival)."
    }

    static func ordinal(_ number: Int) -> String {
        let suffix = switch (number % 100, number % 10) {
        case (11...13, _): "th"
        case (_, 1): "st"
        case (_, 2): "nd"
        case (_, 3): "rd"
        default: "th"
        }
        return "\(number)\(suffix)"
    }

    // MARK: Awards

    /// Over the trophy cabinet: how many you took, or that the winners follow.
    var cabinetHeadline: [String] {
        let yours = awards.count(where: \.isYou)
        if yours == awards.count, yours > 1 { return ["You took", "every one."] }
        switch yours {
        case 0: return ["And the", "winners are…"]
        case 1: return ["You took", "one home."]
        default: return ["You took", "\(yours) home."]
        }
    }

    /// Under an award in the cabinet: "163 days", "1,204 on Mar 3".
    func caption(_ award: Award) -> String {
        switch award.kind {
        case .mostContributions: "\(award.value.formatted()) total"
        case .longestStreak: Self.plural(award.value, "day")
        case .biggestDay: "\(award.value.formatted()) on \(calendar.shortDate(award.days.first ?? 0))"
        case .weekendShipper: "\(award.value)% Sat + Sun"
        case .strongestFinish: "+\(award.value.formatted())% from July"
        case .steadiestPace: "\(award.value) active days"
        }
    }

    /// The award's big line, split around its number: "163 days" / " in a row."
    func headline(_ award: Award) -> (number: String, rest: String) {
        switch award.kind {
        case .mostContributions: ("\(award.value.formatted())", " total.")
        case .longestStreak: ("\(award.value) days", " in a row.")
        case .biggestDay: ("\(award.value.formatted())", " in one day.")
        case .weekendShipper: ("\(award.value)%", " on weekends.")
        case .strongestFinish: ("+\(award.value.formatted())%", " from July.")
        case .steadiestPace: ("\(award.value)", " active days.")
        }
    }

    /// Under the big line: when, or against what.
    func detail(_ award: Award) -> String {
        switch award.kind {
        case .longestStreak:
            guard let first = award.days.first, let last = award.days.last else { return "" }
            return span(Streak(first: first, last: last))
        case .biggestDay: return calendar.longDate(award.days.first ?? 0)
        case .weekendShipper: return "Saturdays and Sundays"
        case .strongestFinish: return "Compared with January to June"
        case .mostContributions, .steadiestPace: return "January 1 to December 31"
        }
    }
}

extension YearInReview.AwardKind {
    var title: String {
        switch self {
        case .mostContributions: "Most contributions"
        case .longestStreak: "Longest streak"
        case .biggestDay: "Biggest day"
        case .weekendShipper: "Weekend shipper"
        case .strongestFinish: "Strongest finish"
        case .steadiestPace: "Steadiest pace"
        }
    }
}
