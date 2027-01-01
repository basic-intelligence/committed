#!/usr/bin/env bash
#
# Upload the iPhone app to TestFlight, release it to every tester, internal and external, and
# submit it to the App Store. Run this for every iPhone upload, so outside testers and the App
# Store never fall behind. See docs/distribution.md → TestFlight.
#
#   1. Takes the next build number from App Store Connect (highest uploaded + 1), so the
#      project's CURRENT_PROJECT_VERSION doesn't need a commit per upload.
#   2. Archives the CommitStandingsiOS scheme (Release, so it uses the deployed relay) and uploads it.
#   3. Waits for processing, adds the build to the external "Friends" group, and submits it
#      for TestFlight beta review. Testers get it once Apple approves it. The internal
#      "Digg Inc." group gets every build without review.
#   4. Submits the build to App Review as the version appstore/metadata is for
#      (scripts/appstore_submit.py), released as soon as Apple approves it. Skip this with
#      --testflight-only, only when someone asked for a TestFlight-only build. While an earlier
#      version is still in review, the build stays on TestFlight and the script prints the
#      appstore_submit.py command to run once that version is out.
#
# Usage:
#   scripts/testflight.sh --notes-file notes.txt
#   scripts/testflight.sh --notes-file notes.txt --testflight-only
#   scripts/testflight.sh --notes-file notes.txt --without-soundtrack
#
# The year in review's soundtrack is licensed to one person, so it's not in the repo. The script
# copies it into the build from COMMITTED_SOUNDTRACK and stops when it isn't there, so a release
# can't go out silent by accident. --without-soundtrack uploads a build without it.
#
# The notes are the build's "What to Test" text, written with the release-notes skill as
# .agents/rules/testflight-notes.md requires: plain text, category headings and bullets kept.
# The script won't upload without them, and prints back what App Store Connect saved.
#
# Needs the asc CLI signed in to the Digg Inc. team, and the team API key file. Xcode signs the
# upload in Apple's cloud when that key may do so. When it can't, sign with a distribution
# certificate on this Mac: put its SHA-1 and the two profiles in TESTFLIGHT_SIGNING
# (docs/distribution.md → Signing on a Mac without cloud signing).
#
# Override any of these with environment variables:
#   ASC_KEY_ID              default: asc's default credential
#   ASC_ISSUER_ID           default: Digg Inc.'s issuer
#   ASC_PRIVATE_KEY_PATH    default: ~/.asc/keys/AuthKey_<ASC_KEY_ID>.p8
#   TESTFLIGHT_GROUPS       default: Friends (external groups to add the build to)
#   COMMITTED_SOUNDTRACK    default: ~/.config/committed/year-in-review.m4a
#   TESTFLIGHT_SIGNING      default: ~/.config/committed/testflight-signing.plist, if it exists
#   TESTFLIGHT_SIGNING_SCOPE
#                           default: ~/.local/share/apple-session/signing_scope.py, if it exists
#
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_ID="6831797452"   # App Store Connect: Committed: Commit Leaderboard
TEAM_ID="82P3N9JUM7"  # Digg Inc.
BETA_GROUPS="${TESTFLIGHT_GROUPS:-Friends}"
OUT_DIR="${ROOT_DIR}/build/testflight"

cd "${ROOT_DIR}"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "error: the working tree has uncommitted changes. TestFlight builds come from a commit." >&2
  exit 1
fi
BRANCH="$(git branch --show-current)"
# A worktree can't check out main while another one has it, so main's commit detached counts too.
if [[ "${BRANCH}" != "main" && "$(git rev-parse HEAD)" != "$(git rev-parse origin/main 2>/dev/null)" ]]; then
  echo "warning: uploading $(git rev-parse --short HEAD) from '${BRANCH:-a detached HEAD}', not main." >&2
fi

NOTES_FILE=""
APP_STORE=1
WITH_SOUNDTRACK=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --notes-file) NOTES_FILE="${2:-}"; shift 2 ;;
    --testflight-only) APP_STORE=0; shift ;;
    --without-soundtrack) WITH_SOUNDTRACK=0; shift ;;
    *) echo "error: unknown argument '$1'. Usage: scripts/testflight.sh --notes-file <file> [--testflight-only] [--without-soundtrack]" >&2; exit 1 ;;
  esac
done
if [[ -z "${NOTES_FILE}" || ! -s "${NOTES_FILE}" ]]; then
  echo "error: What to Test notes are required: scripts/testflight.sh --notes-file <file>." >&2
  echo "  Write them with the release-notes skill; see .agents/rules/testflight-notes.md." >&2
  exit 1
fi
NOTES="$(cat "${NOTES_FILE}")"
if (( ${#NOTES} > 4000 )); then
  echo "error: the notes are ${#NOTES} characters; App Store Connect allows 4,000." >&2
  exit 1
fi

SOUNDTRACK="${COMMITTED_SOUNDTRACK:-${HOME}/.config/committed/year-in-review.m4a}"
if (( WITH_SOUNDTRACK )) && [[ ! -s "${SOUNDTRACK}" ]]; then
  echo "error: no soundtrack for the year in review at ${SOUNDTRACK}." >&2
  echo "  Copy it there (docs/distribution.md → TestFlight), or pass --without-soundtrack." >&2
  exit 1
fi

# With a distribution certificate on this Mac, its keychain stays locked and off the search list
# between releases. The scope helper adds it for one command, and fails when it's still locked.
SIGNING="${TESTFLIGHT_SIGNING:-${HOME}/.config/committed/testflight-signing.plist}"
SIGNING_SCOPE="${TESTFLIGHT_SIGNING_SCOPE:-${HOME}/.local/share/apple-session/signing_scope.py}"
if [[ -n "${TESTFLIGHT_SIGNING:-}" && ! -f "${SIGNING}" ]]; then
  echo "error: no signing settings at ${SIGNING}." >&2
  exit 1
fi
# Each signed command takes its own turn in the Mac's native build queue (AGENTS.md → Build & test),
# so the queue is free again while App Store Connect processes the build.
signed() {
  if [[ -f "${SIGNING}" && -f "${SIGNING_SCOPE}" ]]; then
    set -- /usr/bin/python3 -IS "${SIGNING_SCOPE}" "$@"
  fi
  if command -v apple-session > /dev/null; then
    set -- apple-session run --app Committed --worktree "${ROOT_DIR}" -- "$@"
  fi
  "$@"
}
if ! signed true; then
  echo "error: can't sign the upload, so nothing was built." >&2
  exit 1
fi

ASC_KEY_ID="${ASC_KEY_ID:-$(asc auth status --output json | python3 -I -c '
import json, sys
creds = json.load(sys.stdin).get("credentials", [])
print(next((c["keyId"] for c in creds if c.get("isDefault")), ""))')}"
ASC_ISSUER_ID="${ASC_ISSUER_ID:-69a6de6f-b975-47e3-e053-5b8c7c11a4d1}"
ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH:-${HOME}/.asc/keys/AuthKey_${ASC_KEY_ID}.p8}"
if [[ -z "${ASC_KEY_ID}" || ! -f "${ASC_PRIVATE_KEY_PATH}" ]]; then
  echo "error: no App Store Connect API key. Sign asc in (asc auth login) or set ASC_KEY_ID and ASC_PRIVATE_KEY_PATH." >&2
  exit 1
fi
AUTH=(-allowProvisioningUpdates
  -authenticationKeyPath "${ASC_PRIVATE_KEY_PATH}"
  -authenticationKeyID "${ASC_KEY_ID}"
  -authenticationKeyIssuerID "${ASC_ISSUER_ID}")

LAST_BUILD="$(asc builds list --app "${APP_ID}" --paginate --output json | python3 -I -c '
import json, sys
nums = [int(b["attributes"]["version"]) for b in json.load(sys.stdin).get("data", [])
        if b["attributes"].get("version", "").isdigit()]
print(max(nums, default=0))')"
BUILD=$((LAST_BUILD + 1))
VERSION="$(xcodebuild -showBuildSettings -project CommitStandings.xcodeproj -target CommitStandingsiOS \
  -configuration Release 2>/dev/null | awk '$1 == "MARKETING_VERSION" { print $3 }')"

LISTING_VERSION="$(python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1]); import appstore_apply; print(appstore_apply.VERSION)' "${ROOT_DIR}/scripts")"
if (( APP_STORE )) && [[ "${LISTING_VERSION}" != "${VERSION}" ]]; then
  echo "error: the app is ${VERSION} but appstore/metadata is for ${LISTING_VERSION}." >&2
  echo "  Rename appstore/metadata/version/${LISTING_VERSION} to ${VERSION} and update What's New," >&2
  echo "  or pass --testflight-only if this build isn't going to the App Store." >&2
  exit 1
fi

echo "==> Committed ${VERSION} (${BUILD}) from $(git rev-parse --short HEAD) → TestFlight (${BETA_GROUPS})"

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"
cat > "${OUT_DIR}/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyLists-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>teamID</key><string>${TEAM_ID}</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>uploadSymbols</key><true/>
</dict>
</plist>
EOF
if [[ -f "${SIGNING}" ]]; then
  python3 -I -c '
import plistlib, sys
with open(sys.argv[1], "rb") as f: options = plistlib.load(f)
with open(sys.argv[2], "rb") as f: signing = plistlib.load(f)
options.update(signingStyle="manual", signingCertificate=signing["signingCertificate"],
               provisioningProfiles=signing["provisioningProfiles"])
with open(sys.argv[1], "wb") as f: plistlib.dump(options, f)' "${OUT_DIR}/ExportOptions.plist" "${SIGNING}"
fi

# Xcode bundles whatever is in this git-ignored folder (CommitStandingsiOS is synchronized), so the
# recording is there only while this archive builds: a later build in this checkout is silent.
SOUNDTRACK_COPY="${ROOT_DIR}/CommitStandingsiOS/Soundtrack/year-in-review.m4a"
trap 'rm -f "${SOUNDTRACK_COPY}"' EXIT
rm -f "${SOUNDTRACK_COPY}"
if (( WITH_SOUNDTRACK )); then
  mkdir -p "$(dirname "${SOUNDTRACK_COPY}")"
  cp "${SOUNDTRACK}" "${SOUNDTRACK_COPY}"
fi

echo "==> Archiving (log: ${OUT_DIR}/archive.log)"
signed xcodebuild archive -project CommitStandings.xcodeproj -scheme CommitStandingsiOS -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "${OUT_DIR}/Committed.xcarchive" \
  -derivedDataPath "${ROOT_DIR}/build/DerivedData-testflight" \
  CURRENT_PROJECT_VERSION="${BUILD}" "${AUTH[@]}" > "${OUT_DIR}/archive.log" 2>&1 \
  || { grep -E "error:" "${OUT_DIR}/archive.log" | tail -20 >&2 || tail -5 "${OUT_DIR}/archive.log" >&2; exit 1; }

if (( WITH_SOUNDTRACK )) \
  && ! find "${OUT_DIR}/Committed.xcarchive/Products/Applications" -name year-in-review.m4a | grep -q .; then
  echo "error: the archive has no soundtrack for the year in review." >&2
  exit 1
fi
rm -f "${SOUNDTRACK_COPY}"

echo "==> Uploading (log: ${OUT_DIR}/export.log)"
signed xcodebuild -exportArchive -archivePath "${OUT_DIR}/Committed.xcarchive" \
  -exportOptionsPlist "${OUT_DIR}/ExportOptions.plist" -exportPath "${OUT_DIR}/export" \
  "${AUTH[@]}" > "${OUT_DIR}/export.log" 2>&1 \
  || { grep -iE "error" "${OUT_DIR}/export.log" | tail -20 >&2 || tail -5 "${OUT_DIR}/export.log" >&2; exit 1; }

# App Store Connect lists an upload only after a few minutes, and `asc publish --wait` waits for
# processing of a build it can already find, so wait for it to appear first.
echo "==> Waiting for App Store Connect to list build ${BUILD}"
deadline=$((SECONDS + 1800))
until asc builds list --app "${APP_ID}" --paginate --output json 2>/dev/null | python3 -I -c '
import json, sys
sys.exit(0 if any(b["attributes"].get("version") == sys.argv[1] for b in json.load(sys.stdin).get("data", [])) else 1)' "${BUILD}"; do
  if (( SECONDS >= deadline )); then
    echo "error: build ${BUILD} didn't appear within 30 minutes. Distribute it later with:" >&2
    echo "  asc publish testflight --app ${APP_ID} --build-number ${BUILD} --group '${BETA_GROUPS}' --wait --submit --confirm" >&2
    exit 1
  fi
  sleep 30
done

echo "==> Waiting for processing, then adding to ${BETA_GROUPS} and submitting for beta review"
asc publish testflight --app "${APP_ID}" --build-number "${BUILD}" \
  --group "${BETA_GROUPS}" --test-notes "${NOTES}" --locale en-US \
  --wait --timeout 45m --submit --confirm --output table

echo "==> What to Test, as App Store Connect saved it:"
BUILD_ID="$(asc builds list --app "${APP_ID}" --paginate --output json | python3 -I -c '
import json, sys
print(next(b["id"] for b in json.load(sys.stdin)["data"] if b["attributes"].get("version") == sys.argv[1]))' "${BUILD}")"
asc builds test-notes list --build-id "${BUILD_ID}" --output json | python3 -I -c '
import json, sys
for note in json.load(sys.stdin).get("data", []):
    print(note["attributes"].get("whatsNew") or "")'

echo "==> TestFlight: ${VERSION} (${BUILD}). Internal testers have it now; ${BETA_GROUPS} get it after beta review."

if (( ! APP_STORE )); then
  echo "==> App Store: skipped (--testflight-only)."
  exit 0
fi
echo "==> App Store: submitting ${VERSION} (${BUILD}) for App Review"
status=0
python3 "${ROOT_DIR}/scripts/appstore_submit.py" --build-number "${BUILD}" || status=$?
if (( status == 3 )); then
  exit 0  # blocked by an earlier version; appstore_submit.py printed the command to run later
fi
exit "${status}"
