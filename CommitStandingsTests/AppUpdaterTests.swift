import Sparkle
import XCTest
@testable import CommitStandings

@MainActor
final class AppUpdaterTests: XCTestCase {
    /// `startingUpdater: false` keeps Sparkle's scheduler from starting under test — we only
    /// exercise the observable lifecycle state, not the real update session.
    private func makeUpdater() -> AppUpdater {
        AppUpdater(startingUpdater: false)
    }

    private func stage(_ version: String, build: String, on updater: AppUpdater) throws {
        let item = try XCTUnwrap(SUAppcastItem(dictionary: [
            "sparkle:version": build,
            "sparkle:shortVersionString": version,
            "enclosure": ["url": "https://example.com/Committed.zip"]
        ]))
        let delegate: SPUUpdaterDelegate = updater.updaterDelegate
        let postponesChecks = try XCTUnwrap(delegate.updater?(
            updater.updaterController.updater,
            willInstallUpdateOnQuit: item,
            immediateInstallationBlock: { XCTFail("Staging must not trigger an immediate install") }
        ))
        XCTAssertFalse(postponesChecks)
    }

    func testStagedUpdateShowsDisplayVersionAndBanner() throws {
        let updater = makeUpdater()
        try stage("0.1.8", build: "108", on: updater)

        XCTAssertTrue(updater.updateAvailable)
        XCTAssertEqual(updater.latestVersion, "0.1.8")
        XCTAssertTrue(UpdatePromptState.shouldShowBanner(
            updateAvailable: updater.updateAvailable, latestVersion: updater.latestVersion, dismissedVersion: nil
        ))
    }

    func testNewerStagedUpdateShowsBannerAfterDismissal() throws {
        let updater = makeUpdater()
        try stage("0.1.8", build: "108", on: updater)
        let dismissed = try XCTUnwrap(updater.latestVersion)
        try stage("0.1.9", build: "109", on: updater)

        XCTAssertEqual(updater.latestVersion, "0.1.9")
        XCTAssertTrue(UpdatePromptState.shouldShowBanner(
            updateAvailable: updater.updateAvailable, latestVersion: updater.latestVersion, dismissedVersion: dismissed
        ))
    }

    func testFinishingUpdateSessionClearsStagedUpdate() throws {
        let updater = makeUpdater()
        try stage("0.1.8", build: "108", on: updater)
        updater.driverDelegate.standardUserDriverWillFinishUpdateSession()

        XCTAssertFalse(updater.updateAvailable)
        XCTAssertNil(updater.latestVersion)
    }

    func testAutomaticUpdatePreferenceUsesSparkleAndPersists() throws {
        let defaults = UserDefaults.standard
        let domain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        let original = defaults.persistentDomain(forName: domain) ?? [:]
        let keys = ["SUAutomaticallyUpdate", "SUEnableAutomaticChecks"]
        defer {
            for key in keys {
                if let value = original[key] { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
        }

        let updater = makeUpdater()
        updater.setAutomaticUpdates(true)
        XCTAssertTrue(updater.automaticallyDownloadsUpdates)
        XCTAssertTrue(defaults.bool(forKey: "SUAutomaticallyUpdate"))
        XCTAssertTrue(defaults.bool(forKey: "SUEnableAutomaticChecks"))

        updater.setAutomaticUpdates(false)
        XCTAssertFalse(updater.automaticallyDownloadsUpdates)
        XCTAssertFalse(makeUpdater().automaticallyDownloadsUpdates)
        // A user's opt-out survives relaunch and doesn't disable update checks.
        XCTAssertTrue(defaults.bool(forKey: "SUEnableAutomaticChecks"))
    }

    func testStartsWithNoUpdateAvailable() {
        let updater = makeUpdater()
        XCTAssertFalse(updater.updateAvailable)
        XCTAssertNil(updater.latestVersion)
    }

    func testMarkUpdateFoundSetsAvailabilityAndVersion() {
        let updater = makeUpdater()
        updater.markUpdateFound("0.1.8")
        XCTAssertTrue(updater.updateAvailable)
        XCTAssertEqual(updater.latestVersion, "0.1.8")
    }

    func testMarkUpdateResolvedClearsBothAvailabilityAndVersion() {
        // Regression: latestVersion must not linger after the indicator is cleared — the two
        // always move together so a later markUpdateFound can't briefly read a phantom version.
        let updater = makeUpdater()
        updater.markUpdateFound("0.1.8")
        updater.markUpdateResolved()
        XCTAssertFalse(updater.updateAvailable)
        XCTAssertNil(updater.latestVersion)
    }
}
