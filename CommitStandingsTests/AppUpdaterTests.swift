import XCTest
import Sparkle
@testable import CommitStandings

@MainActor
final class AppUpdaterTests: XCTestCase {
    /// `startingUpdater: false` keeps Sparkle's scheduler from starting under test — we only
    /// exercise the observable lifecycle state, not the real update session.
    private func makeUpdater() -> AppUpdater {
        AppUpdater(startingUpdater: false)
    }

    private func makeAppcastItem(build: String, displayVersion: String) throws -> SUAppcastItem {
        try XCTUnwrap(SUAppcastItem(dictionary: [
            "sparkle:version": build,
            "sparkle:shortVersionString": displayVersion,
            "enclosure": [
                "url": "https://example.com/CommitStandings-\(displayVersion).app.zip",
            ],
        ]))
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

    func testStagedAutomaticUpdateSurfacesGentleReminderWithoutStallingScheduler() throws {
        // Regression: with SUAutomaticallyUpdate = true (the default), Sparkle stages downloads
        // silently via willInstallUpdateOnQuit without invoking standardUserDriverWillHandleShowingUpdate
        // for 7 days. Menu-bar users rarely quit manually, so the staged callback must light up the
        // gentle dot + banner right away while returning false so Sparkle's scheduler keeps running.
        let updater = makeUpdater()
        let item = try makeAppcastItem(build: "56", displayVersion: "0.1.54")
        var immediateInstallInvoked = false

        let handledByDelegate = updater.sparkleUpdaterDelegate.updater?(
            updater.sparkleUpdater,
            willInstallUpdateOnQuit: item,
            immediateInstallationBlock: { immediateInstallInvoked = true }
        )

        XCTAssertEqual(handledByDelegate, false)
        XCTAssertFalse(immediateInstallInvoked)
        XCTAssertTrue(updater.updateAvailable)
        XCTAssertEqual(updater.latestVersion, "0.1.54")
        XCTAssertTrue(UpdatePromptState.shouldShowBanner(
            updateAvailable: updater.updateAvailable,
            latestVersion: updater.latestVersion,
            dismissedVersion: nil
        ))
    }

    func testNewerStagedUpdateSupersedesDismissedVersion() throws {
        let updater = makeUpdater()
        let older = try makeAppcastItem(build: "56", displayVersion: "0.1.54")
        let newer = try makeAppcastItem(build: "57", displayVersion: "0.1.55")

        _ = updater.sparkleUpdaterDelegate.updater?(
            updater.sparkleUpdater,
            willInstallUpdateOnQuit: older,
            immediateInstallationBlock: {}
        )
        XCTAssertFalse(UpdatePromptState.shouldShowBanner(
            updateAvailable: updater.updateAvailable,
            latestVersion: updater.latestVersion,
            dismissedVersion: "0.1.54"
        ))

        _ = updater.sparkleUpdaterDelegate.updater?(
            updater.sparkleUpdater,
            willInstallUpdateOnQuit: newer,
            immediateInstallationBlock: {}
        )
        XCTAssertTrue(updater.updateAvailable)
        XCTAssertEqual(updater.latestVersion, "0.1.55")
        XCTAssertTrue(UpdatePromptState.shouldShowBanner(
            updateAvailable: updater.updateAvailable,
            latestVersion: updater.latestVersion,
            dismissedVersion: "0.1.54"
        ))
    }

    func testFinishUpdateSessionClearsStagedUpdateIndicator() throws {
        let updater = makeUpdater()
        let item = try makeAppcastItem(build: "56", displayVersion: "0.1.54")

        _ = updater.sparkleUpdaterDelegate.updater?(
            updater.sparkleUpdater,
            willInstallUpdateOnQuit: item,
            immediateInstallationBlock: {}
        )
        XCTAssertTrue(updater.updateAvailable)

        updater.sparkleUserDriverDelegate.standardUserDriverWillFinishUpdateSession?()
        XCTAssertFalse(updater.updateAvailable)
        XCTAssertNil(updater.latestVersion)
    }
}
