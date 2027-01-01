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

/// A finished year's daily counts for the people on the board, kept on this device so the year in
/// review opens at once and works offline.
struct YearArchive: Codable, Equatable, Sendable {
    struct Person: Codable, Equatable, Sendable {
        /// nil: GitHub has no calendar for them (an organization, a renamed account).
        var days: [Int]?
        var fetchedAt: Date
    }

    var year: Int
    var people: [String: Person] = [:]
    /// People whose page GitHub couldn't load while nearly everyone else's came, and when it was
    /// last asked for. The year goes on without them until it does.
    var leftOut: [String: Date]?
    /// Whose card was dismissed from the Board.
    var dismissedBy: String?

    /// Nothing more is needed from `login` to compare everyone else.
    func isSettled(_ login: String) -> Bool { people[login] != nil || leftOut?[login] != nil }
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
/// Years come from GitHub's public contribution graphs, one page each, fetched once a year has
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
        let archive: YearArchive
        let people: [String]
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

    /// Your finished year, once your own counts are here. Without everyone else's it still tells
    /// your year, with nobody compared.
    var review: YearInReview? {
        guard let year, let me = store.selfCompetitor?.username, let archive, archive.year == year,
              let mine = archive.people[me]?.days else { return nil }
        let people = store.visibleCompetitors.map(\.username)
        let key = DerivedKey(archive: archive, people: people)
        if let derived, derived.key == key { return derived.review }
        let others = people.filter { $0 != me }
        let review = YearInReview(
            year: year,
            you: .init(login: me, days: mine),
            others: others.compactMap { login in
                archive.people[login]?.days.map { YearInReview.Person(login: login, days: $0) }
            },
            everyoneLoaded: others.allSatisfy(archive.isSettled)
        )
        derived = (key, review)
        return review
    }

    /// Everyone on the board has answered, with a year or without one, or is left out for now.
    var isComplete: Bool {
        guard let year, let archive, archive.year == year, store.hasSelf else { return false }
        return store.visibleCompetitors.allSatisfy { archive.isSettled($0.username) }
    }

    /// The Board's card: in January, once there's a year worth opening, until you dismiss it.
    var card: YearInReview? {
        // A recheck behind a finished year doesn't take the card away.
        guard isCardSeason, !isLoading || isComplete, let review, review.total > 0, archive?.dismissedBy != review.login
        else { return nil }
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
        guard isCardSeason else { return }
        await load()
    }

    /// Fetches whoever is missing, six at a time, and tries the ones that fail once more.
    func load() async {
        guard !isLoading, let year, store.hasSelf else { return }
        let started = generation
        if archive?.year != year { archive = YearArchive(year: year) }
        var wanted = stale()
        guard !wanted.isEmpty else { return }
        isLoading = true
        defer { if generation == started { isLoading = false } }
        for _ in 0..<2 where !wanted.isEmpty {
            let results = await fetch(wanted, year: year)
            guard generation == started, !Task.isCancelled else { return }
            var updated = archive ?? YearArchive(year: year)
            wanted = []
            for (login, result) in results {
                switch result {
                case let .success(days):
                    updated.people[login] = .init(days: days, fetchedAt: now())
                case .failure(.userNotFound):
                    // No calendar: they aren't in anyone's year, unless it was here before.
                    updated.people[login] = .init(days: updated.people[login]?.days, fetchedAt: now())
                case .failure:
                    // GitHub didn't answer, or sent a page without a calendar. What's saved stays.
                    wanted.append(login)
                }
            }
            archive = updated
            wanted.sort()
        }
        leaveOut(failed: wanted)
        persistence.save(archive)
    }

    /// One page GitHub can't load (it times out on some very busy accounts) shouldn't keep the
    /// awards from everyone else. When at least three in four people answered, whoever didn't is
    /// left out and asked again in an hour. Any fewer, and it's more likely the connection.
    private func leaveOut(failed: [String]) {
        guard var updated = archive, let me = store.selfCompetitor?.username else { return }
        let board = store.visibleCompetitors.map(\.username)
        let missing = board.filter { updated.people[$0] == nil }
        let isFew = !missing.isEmpty && !missing.contains(me) && missing.count * 4 <= board.count
        let asked = updated.leftOut ?? [:]
        updated.leftOut = isFew
            ? Dictionary(uniqueKeysWithValues: missing.map { ($0, failed.contains($0) ? now() : asked[$0] ?? now()) })
            : nil
        archive = updated
    }

    /// People on the board without a settled year: never fetched, left out more than an hour ago,
    /// or fetched before the year's last day had settled and more than an hour ago.
    private func stale() -> [String] {
        guard let archive else { return [] }
        let now = now()
        let ended = calendar.date(from: DateComponents(year: archive.year + 1, month: 1, day: 1)) ?? now
        let settled = ended.addingTimeInterval(86_400)
        return store.visibleCompetitors.map(\.username).filter { login in
            guard let person = archive.people[login] else {
                return archive.leftOut?[login].map { now.timeIntervalSince($0) > 3_600 } ?? true
            }
            // Your own is always worth asking for again: without it there's no year to show.
            if person.days == nil, login == store.selfCompetitor?.username { return true }
            return person.fetchedAt < settled && now.timeIntervalSince(person.fetchedAt) > 3_600
        }
    }

    private func fetch(_ logins: [String], year: Int) async -> [(String, Result<[Int], ContributionsError>)] {
        let client = client
        return await withTaskGroup(of: (String, Result<[Int], ContributionsError>).self) { group in
            var waiting = logins.makeIterator()
            func next() {
                guard let login = waiting.next(), !Task.isCancelled else { return }
                group.addTask { (login, await client.days(in: year, for: login)) }
            }
            for _ in 0..<6 { next() }
            var collected: [(String, Result<[Int], ContributionsError>)] = []
            for await result in group {
                collected.append(result)
                next()
            }
            return collected
        }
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
