import Foundation
import Testing
@testable import CommitStandings

/// When the year in review appears, and what it fetches: nothing before New Year, each person once,
/// and never another account's year.
@MainActor
struct YearInReviewStoreTests {
    final class Clock: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    /// Everyone's year: a count for every day, or a failure. Counts the requests.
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

    @Test func everyoneIsFetchedOnceAndSaved() async {
        clock.now = Self.date("2027-01-05T09:00:00Z")
        await launch().load()
        let years = launch()
        await years.load()
        #expect(await client.requests.sorted() == ["ana", "ben", "me"])
        #expect(years.isComplete)
        #expect(years.review?.raceHeadline == ["You came", "2nd of 3."])
    }

    @Test func aYearFetchedOnNewYearsDayIsFetchedAgainOnceItHasSettled() async {
        clock.now = Self.date("2027-01-01T08:00:00Z")
        let years = launch()
        await years.load()
        await years.load()
        #expect(await client.requests.count == 3)
        await client.set("me", .success(4))
        clock.now = Self.date("2027-01-02T08:00:00Z")
        await years.load()
        #expect(await client.requests.count == 6)
        #expect(years.review?.total == 1_460)
        await years.load()
        #expect(await client.requests.count == 6)
    }

    @Test func someoneMissingLeavesOutTheComparisonsUntilTheyAnswer() async {
        await client.set("ben", .failure(.network("offline")))
        let years = launch()
        await years.load()
        // Tried twice, then left for the next time.
        #expect(await client.requests.count { $0 == "ben" } == 2)
        #expect(!years.isComplete)
        #expect(years.review?.total == 730)
        #expect(years.review?.awards.isEmpty == true)
        await client.set("ben", .success(3))
        await years.load()
        #expect(years.review?.race?.rival == "ben")
    }

    /// GitHub can't load one busy person's page, out of four: the rest are still compared.
    @Test func oneBrokenPageDoesntHoldUpEveryoneElse() async {
        board.replaceRoster(owner: "me", members: ["ana", "ben", "cleo"])
        await client.set("cleo", .failure(.network("HTTP 502")))
        let years = launch()
        await years.prepare()
        #expect(years.isComplete)
        #expect(years.review?.race?.people == 3)
        #expect(years.card != nil)
        // It isn't asked for again on every refresh, or after a relaunch, until an hour has passed.
        await years.prepare()
        let later = launch()
        await later.prepare()
        #expect(later.review?.race?.people == 3)
        #expect(await client.requests.count { $0 == "cleo" } == 2)
        clock.now += 3_700
        await client.set("cleo", .success(9))
        await later.prepare()
        #expect(later.review?.race?.people == 4)
        #expect(later.review?.race?.rival == "ben")
        #expect(saved.load()?.leftOut == nil)
    }

    /// Checking a left-out person again keeps the card on the Board.
    @Test func theCardStaysDuringARecheck() async {
        board.replaceRoster(owner: "me", members: ["ana", "ben", "cleo"])
        let everyone = ["me", "ana", "ben"].map { ($0, YearArchive.Person(days: Array(repeating: 1, count: 365), fetchedAt: clock.now)) }
        saved.save(YearArchive(year: 2026, people: Dictionary(uniqueKeysWithValues: everyone),
                               leftOut: ["cleo": clock.now - 7_200]))
        let gate = Gate()
        let years = YearInReviewStore(store: board, client: gate, persistence: saved,
                                      now: { [clock] in clock.now }, timeZone: { .gmt })
        let loading = Task { await years.prepare() }
        await gate.waitForRequest()
        #expect(years.isLoading && years.card != nil)
        await gate.open()
        await loading.value
        #expect(years.review?.race?.people == 4)
    }

    /// Too many missing is more likely the connection: nobody is compared, and it asks again at once.
    @Test func severalMissingPeopleArentLeftOut() async {
        board.replaceRoster(owner: "me", members: ["ana", "ben", "cleo"])
        for login in ["ben", "cleo"] { await client.set(login, .failure(.network("offline"))) }
        let years = launch()
        await years.load()
        #expect(!years.isComplete && years.review?.awards.isEmpty == true)
        #expect(saved.load()?.leftOut == nil)
        for login in ["ben", "cleo"] { await client.set(login, .success(3)) }
        await years.load()
        #expect(years.review?.race?.people == 4)
    }

    /// GitHub answered with a page that has no calendar on it: ask again, and keep what's saved.
    @Test func anUnreadablePageIsAskedForAgain() async {
        await client.set("ben", .failure(.parseFailed("No day cells found")))
        let years = launch()
        await years.load()
        #expect(!years.isComplete)
        #expect(years.review?.awards.isEmpty == true)
        await client.set("ben", .success(3))
        await years.load()
        #expect(years.review?.race?.rival == "ben")
    }

    @Test(arguments: [ContributionsError.parseFailed("No day cells found"), .network("HTTP 502"), .userNotFound])
    func aFailedRecheckKeepsTheYear(error: ContributionsError) async {
        clock.now = Self.date("2027-01-01T00:30:00Z")
        let years = launch()
        await years.load()
        await client.set("ben", .failure(error))
        clock.now = Self.date("2027-01-02T09:00:00Z")
        await years.load()
        #expect(years.isComplete)
        #expect(years.review?.race?.rival == "ben")
    }

    @Test func tryAgainAsksForYourOwnYear() async {
        await client.set("me", .failure(.userNotFound))
        let years = launch()
        await years.load()
        #expect(years.review == nil)
        await client.set("me", .success(2))
        await years.load()
        #expect(years.review?.total == 730)
    }

    @Test func someoneWithoutACalendarIsntInTheYear() async {
        await client.set("ben", .failure(.userNotFound))
        let years = launch()
        await years.load()
        #expect(years.isComplete)
        #expect(years.review?.race?.people == 2)
    }

    @Test func hiddenPeopleArentCompared() async {
        board.setHidden(true, username: "ben")
        let years = launch()
        await years.load()
        #expect(await client.requests.contains("ben") == false)
        #expect(years.review?.raceHeadline == ["You won", "by 365."])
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
            "me": .init(days: [1, 2], fetchedAt: clock.now), "org": .init(days: nil, fetchedAt: clock.now),
        ], dismissedBy: "me")
        file.save(archive)
        #expect(file.load() == archive)
        file.save(nil)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
