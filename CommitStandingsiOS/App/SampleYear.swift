import Foundation

/// The Sample board's finished year, for its year in review: Ari Linden's, the same numbers on every
/// launch and in any year. It gives every part of the story something to tell: a 41-day streak through
/// a huge October, quiet Sundays, and a second half well ahead of the first.
enum SampleYear {
    /// Ari's year, January 1 first.
    static func days(in year: Int) -> [Int] {
        let calendar = CalendarYear(year)
        // July off, October huge.
        let months = [0.5, 0.55, 0.8, 0.6, 0.45, 0.55, 0.3, 0.8, 1.05, 1.9, 0.8, 1.05]
        let streak = (calendar.monthStarts[8] + 13)...(calendar.monthStarts[9] + 23)
        let best = calendar.monthStarts[9] + 13
        let days = calendar.dayCount
        var counts = fill(calendar, seed: 20, active: { day in
            if streak.contains(day) { return 1 }
            if day == streak.lowerBound - 1 || day == streak.upperBound + 1 { return 0 }
            return switch calendar.weekday(of: day) { case 6: 0.16; case 5: 0.4; default: 0.82 }
        }, weight: { months[calendar.month(of: $0)] })
        counts[0] = max(counts[0], 4)
        scale(&counts, to: 2_400)
        // October 14 stands alone, whatever the seed put around it.
        for day in counts.indices { counts[day] = min(counts[day], 38) }
        counts[best] = 52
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

    /// Scales the active days so they add up to exactly `total`, each keeping at least 1.
    private static func scale(_ counts: inout [Int], to total: Int) {
        let active = counts.indices.filter { counts[$0] > 0 }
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
