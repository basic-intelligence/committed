# Distributing Committed

Committed ships a Mac menu-bar app and a Windows tray app. The Mac build is distributed as a signed, notarized DMG with the app and an Applications shortcut inside. Windows uses an unsigned per-user NSIS installer prepared in CI.

The local Debug workflow is intentionally separate. The release script passes signing, bundle ID, and deployment overrides at package time instead of changing how Debug launches from Xcode.

## Requirements

- Apple Developer Program membership.
- Xcode installed and selected with `xcode-select`.
- A Developer ID Application certificate available in your login keychain.
- A notarization credential saved with `notarytool`.
- A Sparkle EdDSA signing key for update appcasts.

Create the notarization credential once:

```sh
xcrun notarytool store-credentials "CommitStandingsNotary" \
  --apple-id "you@example.com" \
  --team-id "82P3N9JUM7" \
  --password "app-specific-password"
```

Use an app-specific password from appleid.apple.com, not your normal Apple ID password.

Create the Sparkle signing key once:

```sh
.build/sparkle-tools/Sparkle-2.9.2/bin/generate_keys --account "Digg Commit Standings"
```

This key is separate from the Apple certificate. Apple signs and notarizes the app; Sparkle signs update feeds so installed apps only accept trusted updates.

## Check Readiness

Run the preflight check before trying to package:

```sh
./scripts/package-release.sh --check
```

It verifies that the Digg Developer ID certificate is installed, the notary profile exists, and Xcode can resolve the release build settings. If it reports missing items, those require Apple account/team access.

## Build The DMG

```sh
./scripts/package-release.sh
```

By default, the release package uses the Digg Apple team detected from Diem's EAS config:

- Team ID: `82P3N9JUM7`
- Bundle ID: `com.digg.commitstandings`

The script:

- Archives a Release build.
- Exports it with Developer ID signing.
- Verifies the app signature with `codesign` and `spctl`.
- Notarizes and staples the exported app.
- Creates a Sparkle update zip.
- Generates a signed `appcast.xml`.
- Creates a drag-to-Applications DMG.
- Notarizes and staples the DMG.
- Validates the final DMG with `hdiutil`, `stapler`, and `spctl`.

Output lands in `dist/`.

The important outputs are:

- `CommitStandings-...dmg`: first install, drag to Applications.
- `CommitStandings-...app.zip`: Sparkle update payload.
- `appcast.xml`: Sparkle update feed.
- `Committed.dmg`: stable download name, required on every release.

The product and the app inside the DMG are named **Committed** / `Committed.app`.
Internal target, executable, bundle ID, versioned asset names, and signing-key
account names deliberately retain their existing identifiers for update continuity.

## GitHub Releases Updates

Increment the version and build in `CommitStandings/Info.plist` and add the matching Desktop entry in the [changelog](../CHANGELOG.md). Preview the public notes with `scripts/publish-release.sh --print-notes`. Land the change on `main` for the active publisher to ship it.

### GitHub Actions releases

**Release desktop** runs the existing Windows release job for the same commit,
then builds, signs, notarizes, and publishes both platforms together. Existing
build and test workflows run separately.

The GitHub Actions job reads these values from the source repository's
`macos-release` environment, which allows only the `main` branch.

| Environment secret | Value |
| --- | --- |
| `MACOS_DEVELOPER_ID_P12_BASE64` | Base64 of the password-protected Digg Developer ID Application identity exported as a PKCS#12 file |
| `MACOS_DEVELOPER_ID_P12_PASSWORD` | Password for the PKCS#12 export |
| `MACOS_NOTARY_KEY` | Private key file contents for the Digg App Store Connect team key used by `notarytool` |
| `MACOS_SPARKLE_PRIVATE_KEY` | Existing Sparkle private key for this app |
| `RELEASE_APP_PRIVATE_KEY` | Private key of the GitHub App installed on the public releases repository |

Set the environment variables `MACOS_NOTARY_KEY_ID`, `MACOS_NOTARY_ISSUER_ID`,
and `RELEASE_APP_CLIENT_ID`. Install the publishing app only on
`basic-intelligence/commit-standings-releases` with repository **Contents: Read and write**.
The workflow mints a short-lived token scoped to that repository and verifies
the Sparkle key against the public key in the app before packaging.

Use a dry run before switching publishers. Supply the version currently on
`main` as the `version` input, and set `dry_run=true`.

```sh
gh workflow run release-desktop.yml --repo basic-intelligence/committed --ref main -f version=0.1.54 -f dry_run=true
```

Once the credentials and dry run are ready, use
`python3 scripts/auto_release.py uninstall` on the publishing Mac to unload the
local scheduler. Then set the source repository variable
`COMMITTED_ACTIONS_RELEASES_ENABLED` to `true`. This hands publishing to GitHub
Actions. Merge a version bump to release normally, or dispatch **Release desktop**
for a version already on `main`.

### Local automatic releases

`scripts/auto_release.py` runs as the launchd agent `com.basicintelligence.committed.auto-release`
on the publishing Mac, every 30 minutes and at login. Each run:

1. Resets a dedicated checkout (`~/.local/share/committed-release/checkout`, a worktree of
   `~/Projects/committed`) to `origin/main`. The script refuses to reset any other path.
2. Reads the version and build from `Info.plist` and the newest item in the published
   `appcast.xml`. It continues only when both are higher. A version bump without a build
   bump opens an issue instead, as does a missing changelog entry.
3. Starts **Prepare Windows release** for the exact commit if it has no successful run, then
   exits. A later run continues after the build succeeds. It retries the Windows build
   once, then opens an issue.
4. Runs `apple-session run --app "Committed" --worktree <checkout> -- scripts/publish-release.sh`.
   It makes two publish attempts per commit at most. Success and failure post a macOS
   notification; failure also opens one issue in `basic-intelligence/committed`.

```sh
python3 scripts/auto_release.py status     # what a run would do now (no Windows dispatch, no publish)
python3 scripts/auto_release.py run        # check and publish now, sharing the agent's lock
python3 scripts/auto_release.py install    # create the checkout and load the agent
python3 scripts/auto_release.py uninstall  # unload the agent
```

The agent runs the script from the dedicated checkout, so changes to it take effect once
they merge. Logs go to `~/.local/state/committed-release/logs/`. `state.json` there counts
attempts per commit and records which issues were opened. To retry a commit after a
fix, delete its entry. The job never bumps versions. If a release was created but failed
its link checks, the appcast already reports that version, so the job won't publish it
again; fix that release by hand.

`publish-release.sh` is what the job runs, and can also be run by hand from a clean `main`:

```sh
./scripts/publish-release.sh
```

The script takes the release notes from that version's changelog entry, uploads all seven assets (four Mac and three Windows), marks the release latest, and verifies the public links. Do not hand-assemble a release: missing `Committed.dmg` breaks the
permanent download link. Appcast payload URLs must use the permanent per-tag
`releases/download/v<version>/` path.

Publishing needs a successful **Prepare Windows release** run for the same commit. The
automatic job starts it; by hand:

```sh
gh workflow run windows-release.yml --repo basic-intelligence/committed --ref main
```

The workflow builds an unsigned x64 per-user NSIS
installer, signs the updater payload using `TAURI_SIGNING_PRIVATE_KEY` and
`TAURI_SIGNING_PRIVATE_KEY_PASSWORD`, and uploads `windows-release-<full-sha>`.
It never publishes a release. The Mac publishing script downloads this artifact
and refuses to continue if its version, source commit, filenames or SHA-256
digests differ from the current checkout. Node 24 and authenticated `gh` are
required on the publishing Mac. An already downloaded artifact can be supplied
with `WINDOWS_DIST_DIR=/path/to/artifact`.

Windows adds three public assets to the same release:

- `Committed-<version>-<sha8>-x64-setup.exe`: permanent updater payload.
- `Committed-Setup.exe`: identical stable download copy.
- `latest-windows.json`: version, payload URL and Tauri signature.

The manifest's installer URL is per-tag, never `latest/download/`. The update
endpoint itself uses `releases/latest/download/latest-windows.json`. Automatic
Updates downloads and verifies in the background, then installs on Quit or
**Restart to update**. Check for Updates works even with Automatic Updates off.

The dedicated updater key is separate from Sparkle and Authenticode. Back up
the private key and password outside the source tree; losing them prevents
updates to installed Windows copies. Never rotate the public key casually.
Windows builds remain unsigned, with no paid signing service or Store dependency.
Ship x64 first; Windows 11 ARM devices use x64 emulation.

Run the combined publishing script on a Mac before deploying the Windows download
announcement. A PC must never run either Mac packaging/publishing script. See
[Windows verification](windows-verification.md) for installer and update checks.

The site's Windows download starts behind
`NEXT_PUBLIC_WINDOWS_DOWNLOAD_AVAILABLE=false`, so merging source cannot expose a
missing installer link. After the script verifies the combined release's public
URLs, set that public build flag to `true` for the site and redeploy.

The public source lives in `basic-intelligence/committed`; official downloads and updates
remain in the separate release repository. The installed app must be able to fetch
this unauthenticated URL:

```text
https://github.com/basic-intelligence/commit-standings-releases/releases/latest/download/appcast.xml
```

Keep the release-hosting repo public so installed apps can fetch updates without
GitHub credentials. Preserve historical release assets and the existing signing key.

For CI, export the Sparkle private key and store it as a secret:

```sh
.build/sparkle-tools/Sparkle-2.9.2/bin/generate_keys --account "Digg Commit Standings" -x Sparkle-private-key.txt
```

Then pass it to the release script as `SPARKLE_PRIVATE_KEY`. Do not commit the private key.

## Local Packaging Test

Before the Apple credentials are ready, you can validate the script wiring without submitting to Apple:

```sh
./scripts/package-release.sh --skip-notarization --skip-git-check
```

That package is not the one to send to friends. It only proves the archive/export/DMG steps are wired.

## Friend Install Flow

Send friends the notarized `.dmg` from `dist/`.

They open the DMG, drag `Committed.app` to Applications, then launch it from Applications. Because it is Developer ID signed and notarized, Gatekeeper should allow the normal launch path without a scary unsigned-app warning.

## Compatibility

Committed requires macOS 26 or later and supports Apple silicon and Intel.
The release script defaults to `MACOSX_DEPLOYMENT_TARGET=26.0`, matching the app.

To override the Digg defaults for a one-off package:

```sh
TEAM_ID=ABCDE12345 PRODUCT_BUNDLE_IDENTIFIER=com.example.commitstandings ./scripts/package-release.sh
```

## iPhone (TestFlight, then the App Store)

The iPhone app (`CommitStandingsiOS` scheme, display name **Committed**, bundle ID
`com.addisonk.CommitStandings.iOS`, Live rank extension `com.addisonk.CommitStandings.iOS.LiveRank`)
ships through TestFlight first, then the App Store. It is **not** part of the GitHub Release:
`publish-release.sh`, its seven assets, and the Mac and Windows steps above don't change. The iOS
marketing version follows the shared version number.

### Signing and capabilities

- An App ID for the app with **Push Notifications** and the App Group
  `group.com.addisonk.CommitStandings`, and one for the extension with the same App Group.
- `CommitStandingsiOS/CommitStandingsiOS.entitlements` has `aps-environment = development`, which
  is what Debug and development-signed device builds use. Distribution signing for TestFlight and
  the App Store uses `production` (Xcode's automatic signing sets it from the distribution
  profile when exporting; with manual signing, the distribution profile must include Push
  Notifications). Without the entitlement, ActivityKit refuses push-token Live Activities and the
  app falls back to phase 1 (updated only by the app).
- The extension needs no push entitlement.

### Relay build settings

The app reads two build settings through its Info.plist:

| Setting | Debug | Release | Meaning |
|---|---|---|---|
| `COMMITTED_RELAY_URL` | empty | `https://relay.gitcommitted.app` | Base URL of the Committed relay. Empty = no relay: Live rank stays phase 1. |
| `COMMITTED_APNS_ENVIRONMENT` | `sandbox` | `production` | Sent to the relay so it pushes through the APNs host that matches `aps-environment`. |

Set `COMMITTED_RELAY_URL` to the deployed relay (for example `https://committed-relay.<subdomain>.workers.dev`)
for Release before the TestFlight upload, and to a staging Worker or `http://localhost:8787`
(`wrangler dev`) for Debug. For a one-off local build, pass it on the command line:

```sh
xcodebuild -project CommitStandings.xcodeproj -scheme CommitStandingsiOS \
  -destination 'platform=iOS Simulator,name=iPhone Duo' COMMITTED_RELAY_URL=http://localhost:8787 build
```

A TestFlight build is a Release build, so it registers with `apnsEnvironment: production`; the
relay pushes it through `api.push.apple.com`.

### APNs key and relay deploy

1. Create an **APNs auth key** (`.p8`) in the Apple Developer account. Note its key ID and the
   team ID.
2. Deploy the relay from `relay/` (Cloudflare Workers + D1); follow "Setup" in
   [relay/README.md](../relay/README.md): run the HTTP/2 spike first, create the D1 database,
   set `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY` with `wrangler secret put`, then
   `wrangler deploy`. Never set `APNS_ORIGIN` on a deployed relay; it's for local development.
3. Put the deployed URL in `COMMITTED_RELAY_URL` (Release) and upload the build.

### Signing on a Mac without cloud signing

`scripts/testflight.sh` asks Xcode to sign the upload in Apple's cloud, which needs an API key with
that permission. Without it the archive succeeds and the upload stops with "Cloud signing permission
error". Sign with a distribution certificate on the Mac instead: save its SHA-1 and an App Store
profile for the app and for the Live rank extension in `~/.config/committed/testflight-signing.plist`
(or the path in `TESTFLIGHT_SIGNING`), and install both profiles.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>signingCertificate</key><string>CERTIFICATE SHA-1</string>
	<key>provisioningProfiles</key>
	<dict>
		<key>com.addisonk.CommitStandings.iOS</key><string>PROFILE UUID</string>
		<key>com.addisonk.CommitStandings.iOS.LiveRank</key><string>PROFILE UUID</string>
	</dict>
</dict>
</plist>
```

If the certificate has its own keychain, unlock it before running the script and lock it again
after. The script runs the archive and the upload through the Mac's signing helper when it's
installed (`TESTFLIGHT_SIGNING_SCOPE`), and stops before building when the keychain is locked. It
takes its own turns in the `apple-session` queue for both, so don't wrap the script in a session: that
would hold the queue while App Store Connect processes the build.

### TestFlight

The iOS targets sign with the Digg Inc. team (`82P3N9JUM7`), set as `DEVELOPMENT_TEAM` on those
targets only; the Mac app keeps signing with the team `package-release.sh` passes. Another developer
owns the App Store name "Committed", so the listing is **Committed: Commit Leaderboard**; the home
screen still shows "Committed" (`CFBundleDisplayName`). `ITSAppUsesNonExemptEncryption = NO` (HTTPS
only), so uploads skip the export-compliance question.

**Upload every build with `scripts/testflight.sh`**, from a clean checkout of `main`:

```bash
scripts/testflight.sh --notes-file notes.txt
```

The notes are the build's **What to Test** text. Write them with the
[release-notes skill](../.agents/skills/release-notes/SKILL.md), as
[TestFlight release notes](../.agents/rules/testflight-notes.md) requires; the script won't
upload without them and prints back what App Store Connect saved.

**Every TestFlight build also goes to the App Store** unless the request says TestFlight only
(`--testflight-only`). The script takes the next build number from App Store Connect, archives the
Release build, uploads it, releases it to every tester, and then submits it to App Review.

TestFlight:

- **Digg Inc.** (internal, team members) gets every build as soon as it processes.
- **Friends** (external, for example people outside the team) gets each build after TestFlight beta
  review, which the script submits. The first build of a version takes a few hours to a day;
  later builds are usually approved quickly. Add people with
  `asc testflight testers add --app 6831797452 --email <email> --group Friends`.

App Store, through [`scripts/appstore_submit.py`](../scripts/appstore_submit.py):

- It submits the build as the version [`appstore/metadata`](../appstore/README.md) is for: it
  creates that version if needed, applies the listing with `appstore_apply.py`, uploads the
  screenshots in `docs/screenshots/app-store/`, validates, attaches the build and submits it.
  The release type is after approval, so Apple releases it as soon as it's approved.
- App Store Connect holds one unreleased version at a time. While an earlier version is waiting for
  review, in review or pending release, the build stays on TestFlight, and the script prints the
  command to submit it once that version is out:
  `python3 scripts/appstore_submit.py --build-number <n>`. A version already submitted with another
  build isn't swapped; cancel that submission first if this build should replace it.

Uploading from Xcode's Organizer instead skips the Friends group, beta review and the App Store,
so outside testers would fall behind. For a new version, bump `MARKETING_VERSION` on the iOS
targets and rename `appstore/metadata/version/<old>` to the new number with a new What's New;
`testflight.sh` refuses to upload when the two differ (unless `--testflight-only`). Build numbers
need no bump.

#### The year in review's soundtrack

The story's drums and sound effects are licensed to one person, so the recording is never in this public repo and
`CommitStandingsiOS/Soundtrack/` is git-ignored. `testflight.sh` copies it into the build from
`~/.config/committed/year-in-review.m4a` (or `COMMITTED_SOUNDTRACK`), stops if it isn't there or
didn't reach the archive, and removes its copy once the archive is built. A build without it works the same and plays silently: that's what CI,
other checkouts and `--without-soundtrack` make. The Mac app is always silent, because hosted
runners build it.

The master, the script that makes it and the license notes are in Addison's private Dropbox, under
Video Production → Committed → Year in review. It's 42 seconds at 120 bpm: the
38-second story and a tail for the share screen. Its bars and effects are timed to
`YearStoryTimeline` and the scenes, so a change to a part's length or its animation needs a new mix.
Sounds used (Ocular Sounds): Pendulum's Soft Wilderness, Shake It, Athletes Unite, Fast Forward and
Off Road loops, the last hit of Nomadica's In Pursuit, and interface effects from Vector.

The App Store privacy label lists the GitHub username and the usernames of people on your board,
linked to device identifiers, for app functionality (sent to the Committed relay).

The iOS icon is a full-bleed, opaque square (iOS applies its own mask); it isn't the Mac icon,
whose rounded shape and transparent margin App Store Connect rejects.

