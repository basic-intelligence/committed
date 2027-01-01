import Foundation
import Observation

/// Reads one person's whole calendar year, January 1 first. Separate from `ContributionsFetching`,
/// whose page covers the past year ending today and so loses early January within days.
protocol YearContributionsFetching: Sendable {
    func days(in year: Int, for username: String) async -> Result<[Int], ContributionsError>
}

/// The board's own client, asking the same page for one calendar year.
extension ContributionsClient: YearContributionsFetching {
    /// The whole of `year`, January 1 first, from the same page asked for that year.
    func days(in year: Int, for username: String) async -> Result<[Int], ContributionsError> {
        let calendar = CalendarYear(year)
        let query = [
            URLQueryItem(name: "from", value: calendar.key(of: 0)),
            URLQueryItem(name: "to", value: calendar.key(of: calendar.dayCount - 1)),
        ]
        return await history(for: username, query: query).flatMap { history in
            let keys = (0..<calendar.dayCount).map(calendar.key)
            // Another year's page would read as a year of zeros.
            guard keys.contains(where: { history.days[$0] != nil }) else {
                return .failure(.parseFailed("No days in \(year)"))
            }
            return .success(keys.map { history.days[$0] ?? 0 })
        }
    }
}

/// For graphs without a source of years (tests, previews): nobody has one.
struct NoYearContributions: YearContributionsFetching {
    func days(in year: Int, for username: String) async -> Result<[Int], ContributionsError> {
        .failure(.network("No year"))
    }
}

/// Your finished year's daily counts, kept on this device so the year in review opens at once and
/// works offline.
struct YearArchive: Codable, Equatable, Sendable {
    struct Person: Codable, Equatable, Sendable {
        var days: [Int]?
        var fetchedAt: Date
    }

    var year: Int
    /// Only yours. The first builds saved everyone's on the board, which the store removes.
    var people: [String: Person] = [:]
    /// Whose card was dismissed from the Board.
    var dismissedBy: String?
}

protocol YearArchivePersistence: Sendable {
    func load() -> YearArchive?
    func save(_ archive: YearArchive?)
}

final class InMemoryYearArchivePersistence: YearArchivePersistence, @unchecked Sendable {
    private var storage: YearArchive?
    init(_ archive: YearArchive? = nil) { storage = archive }
    func load() -> YearArchive? { storage }
    func save(_ archive: YearArchive?) { storage = archive }
}

/// `Application Support/<bundle id>/year-in-review.json`, beside the contribution history.
final class FileYearArchivePersistence: YearArchivePersistence, @unchecked Sendable {
    private let url: URL

    init(url: URL) { self.url = url }

    static func live() -> FileYearArchivePersistence? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = support.appendingPathComponent(Bundle.main.bundleIdentifier ?? "Committed", isDirectory: true)
        return FileYearArchivePersistence(url: folder.appendingPathComponent("year-in-review.json"))
    }

    func load() -> YearArchive? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(YearArchive.self, from: $0) }
    }

    func save(_ archive: YearArchive?) {
        guard let archive else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        guard let data = try? JSONEncoder().encode(archive) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

/// Your year in review, from January 1 of the next year until the following one replaces it. Through
/// January the Board shows a card for it; after that it stays in your own person view (iPhone) and
/// the ⋯ menu (Mac).
///
/// The year comes from your public contribution graph on GitHub, one page, fetched once the year has
/// ended and saved. A year fetched in its first day after New Year is fetched again later, since
/// late pushes still land on December 31. The counts never leave the device.
@MainActor @Observable
final class YearInReviewStore {
    /// The first year with a review: nobody gets one for a year before the feature existed.
    static let firstYear = 2026

    private(set) var isLoading = false
    private var archive: YearArchive?
    /// Changes on sign-out, so a fetch in flight can't fill the next account's year.
    private var generation = 0
    /// The last review worked out, and what it came from.
    @ObservationIgnored private var derived: (key: DerivedKey, review: YearInReview)?

    private struct DerivedKey: Equatable {
        let year: Int
        let login: String
        let days: [Int]
    }

    private let store: StandingsStore
    private let client: any YearContributionsFetching
    private let persistence: any YearArchivePersistence
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone

    init(
        store: StandingsStore,
        client: any YearContributionsFetching = NoYearContributions(),
        persistence: any YearArchivePersistence = InMemoryYearArchivePersistence(),
        now: @escaping @Sendable () -> Date = { Date() },
        timeZone: @escaping @Sendable () -> TimeZone = { .current }
    ) {
        self.store = store
        self.client = client
        self.persistence = persistence
        self.now = now
        self.timeZone = timeZone
        archive = persistence.load()
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone()
        return calendar
    }

    // MARK: When

    /// The year to look back on: the last finished one, here on this device. nil before the first.
    var year: Int? {
        let last = calendar.component(.year, from: now()) - 1
        return last >= Self.firstYear ? last : nil
    }

    /// January, when the Board shows the card.
    var isCardSeason: Bool {
        year != nil && calendar.component(.month, from: now()) == 1
    }

    // MARK: What

    /// Your finished year, once your counts are here.
    var review: YearInReview? {
        guard let year, let me = store.selfCompetitor?.username, let archive, archive.year == year,
              let days = archive.people[me]?.days else { return nil }
        let key = DerivedKey(year: year, login: me, days: days)
        if let derived, derived.key == key { return derived.review }
        let review = YearInReview(year: year, login: me, days: days)
        derived = (key, review)
        return review
    }

    /// The Board's card: in January, once there's a year worth opening, until you dismiss it.
    var card: YearInReview? {
        guard isCardSeason, let review, review.total > 0, archive?.dismissedBy != review.login else { return nil }
        return review
    }

    func dismissCard() {
        guard let me = store.selfCompetitor?.username else { return }
        archive?.dismissedBy = me
        persistence.save(archive)
    }

    // MARK: Loading

    /// The Board calls this after each refresh: in January the year loads ahead, so the card opens
    /// at once. Nothing is fetched twice once the year has settled.
    func prepare() async {
        forgetEveryoneElse()
        guard isCardSeason else { return }
        await load()
    }

    /// Fetches your year when it isn't saved yet or hadn't settled, and tries once more if it fails.
    func load() async {
        guard !isLoading, let year, let me = store.selfCompetitor?.username else { return }
        let started = generation
        forgetEveryoneElse()
        if archive?.year != year { archive = YearArchive(year: year) }
        guard isStale(me) else { return }
        isLoading = true
        defer { if generation == started { isLoading = false } }
        for _ in 0..<2 {
            let result = await client.days(in: year, for: me)
            guard generation == started, !Task.isCancelled else { return }
            // When GitHub doesn't answer, or sends a page without a calendar, what's saved stays.
            guard case let .success(days) = result else { continue }
            archive?.people[me] = .init(days: days, fetchedAt: now())
            persistence.save(archive)
            return
        }
    }

    /// The first builds saved everyone's year on the board. Those counts go at the first refresh, in
    /// any month.
    private func forgetEveryoneElse() {
        guard let me = store.selfCompetitor?.username, var mine = archive,
              mine.people.keys.contains(where: { $0 != me }) else { return }
        mine.people = mine.people.filter { $0.key == me }
        archive = mine
        persistence.save(mine)
    }

    /// Never fetched, or fetched before the year's last day had settled and more than an hour ago.
    private func isStale(_ login: String) -> Bool {
        guard let archive, let person = archive.people[login], person.days != nil else { return true }
        let now = now()
        let ended = calendar.date(from: DateComponents(year: archive.year + 1, month: 1, day: 1)) ?? now
        return person.fetchedAt < ended.addingTimeInterval(86_400) && now.timeIntervalSince(person.fetchedAt) > 3_600
    }

    /// Disconnect GitHub: this account's year goes with its board.
    func reset() {
        generation += 1
        isLoading = false
        archive = nil
        derived = nil
        persistence.save(nil)
    }
}
