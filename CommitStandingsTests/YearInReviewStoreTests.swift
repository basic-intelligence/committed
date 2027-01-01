import Foundation
import Testing
@testable import CommitStandings

/// When the year in review appears, and what it fetches: nothing before New Year, your own year once,
/// and never anyone else's.
@MainActor
struct YearInReviewStoreTests {
    final class Clock: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    /// A count for every day of each person's year, or a failure. Keeps the requests.
    actor Years: YearContributionsFetching {
        var answers: [String: Result<Int, ContributionsError>]
        private(set) var requests: [String] = []
        init(_ answers: [String: Result<Int, ContributionsError>]) { self.answers = answers }
        func set(_ login: String, _ answer: Result<Int, ContributionsError>) { answers[login] = answer }
        func days(in year: Int, for username: String) async -> Result<[Int], ContributionsError> {
            requests.append(username)
            return (answers[username] ?? .failure(.userNotFound)).map {
                Array(repeating: $0, count: CalendarYear(year).dayCount)
            }
        }
    }

    static func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

    let clock = Clock(YearInReviewStoreTests.date("2027-01-02T09:00:00Z"))
    let board = StandingsStore(persistence: InMemoryCompetitorPersistence())
    let saved = InMemoryYearArchivePersistence()
    let client = Years(["me": .success(2), "ana": .success(1), "ben": .success(3)])

    init() { board.replaceRoster(owner: "me", members: ["ana", "ben"]) }

    private func launch(zone: TimeZone = .gmt) -> YearInReviewStore {
        YearInReviewStore(store: board, client: client, persistence: saved, now: { [clock] in clock.now }, timeZone: { zone })
    }

    // MARK: When

    @Test func nothingShowsBeforeTheFirstYearEnds() async {
        clock.now = Self.date("2026-12-31T23:59:00Z")
        let years = launch()
        #expect(years.year == nil)
        await years.load()
        #expect(await client.requests.isEmpty)
        #expect(years.review == nil && years.card == nil)
    }

    @Test func theYearEndsOnThisDevicesClock() {
        clock.now = Self.date("2027-01-01T03:00:00Z")
        #expect(launch().year == 2026)
        #expect(launch(zone: TimeZone(identifier: "America/Los_Angeles")!).year == nil)
    }

    @Test func theCardGoesAfterJanuaryAndTheYearStays() async {
        let years = launch()
        await years.prepare()
        #expect(years.card?.year == 2026)
        clock.now = Self.date("2027-02-01T09:00:00Z")
        #expect(years.card == nil)
        #expect(years.review?.total == 730)
        // Outside January nothing loads by itself; opening it does.
        saved.save(nil)
        let later = launch()
        await later.prepare()
        #expect(later.review == nil)
        await later.load()
        #expect(later.review?.total == 730)
    }

    @Test func aDismissedCardStaysGoneAcrossLaunches() async {
        let years = launch()
        await years.prepare()
        years.dismissCard()
        #expect(years.card == nil)
        #expect(launch().card == nil)
        #expect(launch().review != nil)
    }

    @Test func aYearWithNothingInItHasNoCard() async {
        await client.set("me", .success(0))
        let years = launch()
        await years.prepare()
        #expect(years.card == nil)
        #expect(years.review?.total == 0)
    }

    // MARK: Fetching

    @Test func onlyYourYearIsFetchedAndOnlyOnce() async {
        clock.now = Self.date("2027-01-05T09:00:00Z")
        await launch().load()
        let years = launch()
        await years.load()
        #expect(await client.requests == ["me"])
        #expect(years.review?.total == 730)
    }

    /// The first builds saved the whole board's years. Updating keeps yours, and the dismissed card,
    /// whichever month it happens in.
    @Test(arguments: ["2027-01-05T09:00:00Z", "2027-06-05T09:00:00Z"])
    func everyoneElsesSavedYearIsRemoved(on day: String) async {
        clock.now = Self.date(day)
        let everyone = ["me", "ana", "ben"].map { ($0, YearArchive.Person(days: Array(repeating: 1, count: 365), fetchedAt: clock.now)) }
        saved.save(YearArchive(year: 2026, people: Dictionary(uniqueKeysWithValues: everyone), dismissedBy: "me"))
        let years = launch()
        await years.prepare()
        #expect(await client.requests.isEmpty)
        #expect(saved.load()?.people.keys.sorted() == ["me"])
        #expect(saved.load()?.dismissedBy == "me")
        #expect(years.review?.total == 365)
    }

    @Test func aYearFetchedOnNewYearsDayIsFetchedAgainOnceItHasSettled() async {
        clock.now = Self.date("2027-01-01T08:00:00Z")
        let years = launch()
        await years.load()
        await years.load()
        #expect(await client.requests.count == 1)
        await client.set("me", .success(4))
        clock.now = Self.date("2027-01-02T08:00:00Z")
        await years.load()
        #expect(await client.requests.count == 2)
        #expect(years.review?.total == 1_460)
        await years.load()
        #expect(await client.requests.count == 2)
    }

    /// GitHub didn't answer, or sent a page with no calendar on it: it asks twice, then the next time.
    @Test(arguments: [ContributionsError.parseFailed("No day cells found"), .network("HTTP 502"), .userNotFound])
    func aYearThatDidntLoadIsAskedForAgain(error: ContributionsError) async {
        await client.set("me", .failure(error))
        let years = launch()
        await years.load()
        #expect(await client.requests.count == 2)
        #expect(years.review == nil && years.card == nil && !years.isLoading)
        await client.set("me", .success(2))
        await years.load()
        #expect(years.review?.total == 730)
    }

    @Test(arguments: [ContributionsError.parseFailed("No day cells found"), .network("HTTP 502"), .userNotFound])
    func aFailedRecheckKeepsTheYear(error: ContributionsError) async {
        clock.now = Self.date("2027-01-01T00:30:00Z")
        let years = launch()
        await years.load()
        await client.set("me", .failure(error))
        clock.now = Self.date("2027-01-02T09:00:00Z")
        await years.load()
        #expect(await client.requests.count == 3)
        #expect(years.review?.total == 730)
    }

    /// Checking again behind a finished year keeps the card on the Board.
    @Test func theCardStaysDuringARecheck() async {
        saved.save(YearArchive(year: 2026, people: [
            "me": .init(days: Array(repeating: 2, count: 365), fetchedAt: Self.date("2027-01-01T08:00:00Z")),
        ]))
        let gate = Gate()
        let years = YearInReviewStore(store: board, client: gate, persistence: saved,
                                      now: { [clock] in clock.now }, timeZone: { .gmt })
        let loading = Task { await years.prepare() }
        await gate.waitForRequest()
        #expect(years.isLoading && years.card?.total == 730)
        await gate.open()
        await loading.value
        #expect(years.card?.total == 365)
    }

    @Test func disconnectingForgetsTheYear() async {
        let years = launch()
        await years.load()
        years.reset()
        #expect(years.review == nil)
        #expect(saved.load() == nil)
    }

    @Test func aFetchInFlightCannotFillTheNextAccountsYear() async {
        let gate = Gate()
        let years = YearInReviewStore(store: board, client: gate, persistence: saved,
                                      now: { [clock] in clock.now }, timeZone: { .gmt })
        let loading = Task { await years.load() }
        await gate.waitForRequest()
        #expect(years.isLoading)
        years.reset()
        await gate.open()
        await loading.value
        #expect(years.review == nil && saved.load() == nil && !years.isLoading)
    }

    /// Answers nobody until it's opened.
    actor Gate: YearContributionsFetching {
        private var isOpen = false
        private var hasRequest = false
        func open() { isOpen = true }
        func waitForRequest() async { while !hasRequest { await Task.yield() } }
        func days(in year: Int, for username: String) async -> Result<[Int], ContributionsError> {
            hasRequest = true
            while !isOpen { await Task.yield() }
            return .success(Array(repeating: 1, count: 365))
        }
    }

    @Test func theSavedFileComesBackTheSame() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/year.json")
        let file = FileYearArchivePersistence(url: url)
        #expect(file.load() == nil)
        let archive = YearArchive(year: 2026, people: [
            "me": .init(days: [1, 2], fetchedAt: clock.now),
        ], dismissedBy: "me")
        file.save(archive)
        #expect(file.load() == archive)
        file.save(nil)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
