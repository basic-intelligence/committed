import Foundation

/// The Sample board's finished year, for its year in review: the same five people, the same numbers
/// on every launch and in any year. It agrees with the Sample board where the two overlap (Odile M
/// contributes every day) and gives the story something to tell: Ari Linden passes Ines Volk on
/// December 28 and wins by 12, after a 41-day streak through October.
enum SampleYear {
    /// `login`'s year, January 1 first; nil for someone without one.
    static func days(in year: Int, for login: String) -> [Int]? {
        let calendar = CalendarYear(year)
        let days = calendar.dayCount
        switch login {
        case "ari-linden": return ari(calendar)
        case "ines-volk":
            // Level with Ari's total less 12, and ahead until three days before the end.
            let mine = ari(calendar)
            let total = mine.reduce(0, +) - 12
            let last = [1, 2, 0, 2]
            var counts = fill(calendar, seed: 21, active: { _ in 0.8 }, weight: { 1 + 0.35 * sin(Double($0) / 31) })
            for (offset, count) in last.enumerated() { counts[days - 4 + offset] = count }
            scale(&counts, over: 0..<(days - 4), to: total - last.reduce(0, +))
            return counts
        case "odile-m":
            var counts = fill(calendar, seed: 22, active: { _ in 1 }, weight: { _ in 1 })
            scale(&counts, over: 0..<days, to: 1_904)
            return counts
        case "ezra-q":
            var counts = fill(calendar, seed: 23, active: { calendar.weekday(of: $0) >= 5 ? 0.72 : 0.45 },
                              weight: { calendar.weekday(of: $0) >= 5 ? 2.1 : 1 })
            scale(&counts, over: 0..<days, to: 1_538)
            counts[calendar.monthStarts[2] + 2] = 96
            return counts
        case "bram-ott":
            var counts = fill(calendar, seed: 24, active: { $0 < calendar.monthStarts[6] ? 0.3 : 0.55 },
                              weight: { $0 < calendar.monthStarts[6] ? 1 : 1.5 })
            scale(&counts, over: 0..<days, to: 611)
            return counts
        default: return nil
        }
    }

    private static func ari(_ calendar: CalendarYear) -> [Int] {
        // July off, October huge.
        let months = [0.55, 0.65, 1.1, 0.75, 0.55, 0.65, 0.3, 0.8, 1.05, 1.9, 0.75, 1]
        let streak = (calendar.monthStarts[8] + 13)...(calendar.monthStarts[9] + 23)
        let best = calendar.monthStarts[9] + 13
        let days = calendar.dayCount
        var counts = fill(calendar, seed: 20, active: { day in
            if streak.contains(day) { return 1 }
            if day == streak.lowerBound - 1 || day == streak.upperBound + 1 { return 0 }
            return switch calendar.weekday(of: day) { case 6: 0.16; case 5: 0.4; default: 0.82 }
        }, weight: { months[calendar.month(of: $0)] })
        counts[0] = max(counts[0], 4)
        scale(&counts, over: 0..<(days - 4), to: 2_370)
        // October 14 stands alone, whatever the seed put around it.
        for day in counts.indices { counts[day] = min(counts[day], 38) }
        counts[best] = 52
        // The last four days take the lead.
        for (offset, count) in [28, 2, 3, 3].enumerated() { counts[days - 4 + offset] = count }
        return counts
    }

    /// Made-up days: each is active with probability `active`, and busy in proportion to `weight`.
    private static func fill(_ calendar: CalendarYear, seed: UInt64, active: (Int) -> Double,
                             weight: (Int) -> Double) -> [Int] {
        var random = SampleCalendar.SplitMix(seed: seed)
        return (0..<calendar.dayCount).map { day in
            let chance = Double(random.next() % 1_000) / 1_000
            let size = Double(random.next() % 1_000) / 1_000
            return chance < active(day) ? max(1, Int((120 * weight(day) * (0.25 + size * size)).rounded())) : 0
        }
    }

    /// Scales the active days in `range` so they add up to exactly `total`, each keeping at least 1.
    private static func scale(_ counts: inout [Int], over range: Range<Int>, to total: Int) {
        let active = range.filter { counts[$0] > 0 }
        let sum = active.reduce(0) { $0 + counts[$1] }
        guard sum > 0, total >= active.count else { return }
        for day in active { counts[day] = max(1, counts[day] * total / sum) }
        var left = total - active.reduce(0) { $0 + counts[$1] }
        var index = 0
        while left != 0 {
            let day = active[index % active.count]
            if left > 0 { counts[day] += 1; left -= 1 } else if counts[day] > 1 { counts[day] -= 1; left += 1 }
            index += 1
        }
    }
}
