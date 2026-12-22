#!/usr/bin/env bash
# Release helper for Gizmate.
#
# Usage: bash Scripts/release.sh <version>
#   version: semver string, e.g. 0.1.0
#
# The DMG is universal (arm64 + x86_64); UNIVERSAL=0 builds for this Mac only.
#
# What it does:
#   1. Updates CFBundleShortVersionString and CFBundleVersion in Info.plist.
#   2. Builds dist/Gizmate.app and dist/Gizmate.dmg via build-app-bundle.sh.
#   3. Calls Sparkle's sign_update to produce an EdDSA signature for the dmg.
#   4. Appends a new <item> to appcast-gizmate.xml.
#
# Scripts/publish.sh then checks the result and publishes it.
#
# Prereqs (one-time):
#   - Generate Sparkle EdDSA keys:  /path/to/Sparkle/bin/generate_keys
#     The private key lives in your macOS Keychain.
#     Replace SUPublicEDKey in Resources/Info.plist with the printed public key.
#   - Make Sparkle's bin/sign_update available in PATH, OR set SPARKLE_BIN
#     to the directory that contains it (e.g. /opt/homebrew/Caskroom/sparkle).

set -euo pipefail

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
    echo "usage: $0 <version>  (e.g. 0.2.0)" >&2
    exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INFO_PLIST="$ROOT/Resources/Info.plist"
APPCAST="$ROOT/appcast-gizmate.xml"
DMG_PATH="$ROOT/dist/Gizmate.dmg"
DMG_URL_BASE="https://github.com/ChoiVadim/gizmate/releases/download"

# Find sign_update.
SIGN_UPDATE=""
if command -v sign_update >/dev/null 2>&1; then
    SIGN_UPDATE="$(command -v sign_update)"
elif [ -n "${SPARKLE_BIN:-}" ] && [ -x "$SPARKLE_BIN/sign_update" ]; then
    SIGN_UPDATE="$SPARKLE_BIN/sign_update"
else
    # Try Homebrew Cellar / common Sparkle locations.
    for candidate in \
        /opt/homebrew/Caskroom/sparkle/*/bin/sign_update \
        /usr/local/Caskroom/sparkle/*/bin/sign_update \
        "$ROOT/.build/checkouts/Sparkle/bin/sign_update"; do
        if [ -x "$candidate" ]; then
            SIGN_UPDATE="$candidate"
            break
        fi
    done
fi

if [ -z "$SIGN_UPDATE" ]; then
    echo "sign_update not found. Install Sparkle from https://github.com/sparkle-project/Sparkle/releases" >&2
    echo "and either add it to PATH or set SPARKLE_BIN to the directory containing sign_update." >&2
    exit 1
fi

# 0. Everything that would stop the release is asked now, not after a quarter of an hour of building.
cd "$ROOT"
stop() { echo "$1" >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "$VERSION is not a version like 0.2.0"
[ -z "$(git status --porcelain)" ] || stop "The working tree has uncommitted changes."
git fetch -q origin main --tags
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || stop "HEAD is not what origin/main has."
[ -z "$(git tag -l "gizmate-v$VERSION")" ] || stop "gizmate-v$VERSION exists already."
[ -n "${DEVELOPER_ID:-}" ] && [ -n "${NOTARIZE_PROFILE:-}" ] || stop "Set DEVELOPER_ID and NOTARIZE_PROFILE first (source .envrc.local)."
security find-identity -v -p codesigning | grep -qF "$DEVELOPER_ID" || stop "No \"$DEVELOPER_ID\" certificate in the Keychain."
xcrun notarytool history --keychain-profile "$NOTARIZE_PROFILE" >/dev/null || stop "Apple's notary does not take the profile $NOTARIZE_PROFILE (docs/RELEASING.md, store-credentials)."
security find-generic-password -s gizmate-telegram-app >/dev/null 2>&1 || stop "No gizmate-telegram-app in the Keychain: Telegram would not sign in."
security find-generic-password -s "https://sparkle-project.org" >/dev/null 2>&1 || stop "No Sparkle signing key in the Keychain."
# A build that stops leaves the version as it was.
trap 'git checkout -q -- Resources/Info.plist appcast-gizmate.xml' ERR INT TERM

# 1. Bump version in Info.plist.
echo "Updating Info.plist to version $VERSION"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$INFO_PLIST"
EXISTING_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$INFO_PLIST")"
NEW_BUILD=$((EXISTING_BUILD + 1))
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $NEW_BUILD" "$INFO_PLIST"

# 2. Build .app + .dmg.
echo "Building .app and .dmg…"
bash "$ROOT/Scripts/build-app-bundle.sh"

if [ ! -f "$DMG_PATH" ]; then
    echo "Build did not produce $DMG_PATH" >&2
    exit 1
fi

# 3. Sign the dmg.
echo "Signing $DMG_PATH with EdDSA key…"
SIGN_OUTPUT="$("$SIGN_UPDATE" "$DMG_PATH")"
# sign_update prints a line like:
#   sparkle:edSignature="…" length="123456"
echo "$SIGN_OUTPUT"

# 4. Append item to the appcast.
#
# The tag is `gizmate-vX.Y.Z`: the README's badge filters on it.
DMG_FILENAME="Gizmate-$VERSION.dmg"
TAG="gizmate-v$VERSION"
DMG_URL="$DMG_URL_BASE/$TAG/$DMG_FILENAME"
PUB_DATE="$(date -u +"%a, %d %b %Y %H:%M:%S +0000")"

ITEM_BLOCK=$(cat <<EOF
        <item>
            <title>Version $VERSION</title>
            <pubDate>$PUB_DATE</pubDate>
            <sparkle:version>$NEW_BUILD</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
            <enclosure
                url="$DMG_URL"
                type="application/octet-stream"
                $SIGN_OUTPUT />
        </item>
EOF
)

# Insert before </channel>.
TMP_APPCAST="$ROOT/.build/appcast.tmp"
ITEM_BLOCK="$ITEM_BLOCK" perl -0pe 's#^[ \t]*</channel>#$ENV{ITEM_BLOCK}\n    </channel>#m' "$APPCAST" > "$TMP_APPCAST"
mv "$TMP_APPCAST" "$APPCAST"

# Rename the dmg so the GitHub Release URL matches.
mv "$DMG_PATH" "$ROOT/dist/$DMG_FILENAME"

echo
echo "Gizmate $VERSION prepared (build $NEW_BUILD, tag $TAG)."
echo
echo "Next: write the release notes to a file, then"
echo "  bash Scripts/publish.sh $VERSION notes.md"
