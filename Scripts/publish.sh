#!/usr/bin/env bash
# Publishes what Scripts/release.sh built, after checking it as a stranger's Mac would.
#
# Usage: bash Scripts/publish.sh <version> <notes.md>
#
# The feed is pushed last, once the DMG it names can be downloaded: an installed Gizmate never sees an update that is
# not there. CI must have passed on the commit the release was built from; it waits for a run that is still going.

set -euo pipefail

VERSION="${1:-}"
NOTES="${2:-}"
[ -n "$VERSION" ] && [ -s "$NOTES" ] || { echo "usage: $0 <version> <notes.md>" >&2; exit 1; }
NOTES="$(cd "$(dirname "$NOTES")" && pwd)/$(basename "$NOTES")"

cd "$(dirname "${BASH_SOURCE[0]}")/.."
REPO="ChoiVadim/gizmate"
TAG="gizmate-v$VERSION"
DMG="dist/Gizmate-$VERSION.dmg"
SIGN_UPDATE="${SPARKLE_BIN:-.build/artifacts/sparkle/Sparkle/bin}/sign_update"
export GH_TOKEN="${GH_TOKEN:-$(gh auth token -u ChoiVadim)}"
stop() { echo "$1" >&2; exit 1; }

echo "Checking $DMG"
[ -f "$DMG" ] || stop "$DMG is not there: run Scripts/release.sh $VERSION first."
[ "$(git status --porcelain | sed 's/^...//' | LC_ALL=C sort | tr '\n' ' ')" = "Resources/Info.plist appcast-gizmate.xml " ] ||
    stop "Only Info.plist and the appcast should have changed."
git fetch -q origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || stop "main moved since the build: build it again."
xcrun stapler validate -q "$DMG"
spctl -a -t open --context context:primary-signature "$DMG"
MOUNT="$(mktemp -d)"
trap 'hdiutil detach -quiet "$MOUNT" 2>/dev/null || true; rmdir "$MOUNT" 2>/dev/null || true' EXIT
hdiutil attach -quiet -nobrowse -readonly -noautoopen -mountpoint "$MOUNT" "$DMG"
APP="$MOUNT/Gizmate.app"
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$2"; }
for key in CFBundleShortVersionString CFBundleVersion SUFeedURL SUPublicEDKey; do
    [ "$(plist $key "$APP/Contents/Info.plist")" = "$(plist $key Resources/Info.plist)" ] || stop "$key in the DMG is not the one in the repo."
done
[ "$(plist CFBundleShortVersionString "$APP/Contents/Info.plist")" = "$VERSION" ] || stop "The DMG holds another version."
plist GizmateTelegramApp "$APP/Contents/Info.plist" >/dev/null
lipo "$APP/Contents/MacOS/Gizmate" -verify_arch arm64 x86_64
codesign --verify --deep --strict "$APP"
spctl -a "$APP"
xmllint --noout appcast-gizmate.xml
SIGNATURE="$(grep -A12 "<title>Version $VERSION</title>" appcast-gizmate.xml | sed -n 's/.*edSignature="\([^"]*\)".*/\1/p' | head -n1)"
"$SIGN_UPDATE" --verify "$DMG" "$SIGNATURE"

echo "Checking CI"
RUN="$(gh run list -R "$REPO" --workflow macos-ci.yml --commit "$(git rev-parse HEAD)" -L 1 --json databaseId --jq '.[0].databaseId // empty')"
[ -n "$RUN" ] || stop "CI has not run on this commit: gh workflow run macos-ci.yml -R $REPO"
gh run watch "$RUN" -R "$REPO" --exit-status --interval 20 >/dev/null || stop "CI did not pass: gh run view $RUN -R $REPO"

echo "Publishing $TAG"
git add Resources/Info.plist appcast-gizmate.xml
git commit -qm "Release Gizmate $VERSION"
git tag "$TAG"
git push -q origin "$TAG"
gh release create "$TAG" "$DMG" -R "$REPO" --prerelease --title "Gizmate $VERSION" --notes-file "$NOTES"
# GitHub answers 404 for a few seconds after a release is made.
PUBLIC=".build/public.dmg"
curl -sfL --retry 10 --retry-all-errors --retry-delay 5 -o "$PUBLIC" "https://github.com/$REPO/releases/download/$TAG/Gizmate-$VERSION.dmg" &&
    cmp "$PUBLIC" "$DMG" || stop "The public DMG is not this one. The feed was not pushed: once it is right, git push origin main."
rm -f "$PUBLIC"
git push -q origin main
echo "Gizmate $VERSION is out. The feed shows it within five minutes."
