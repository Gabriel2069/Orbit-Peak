#!/bin/bash
# Local fallback, public source only. No automatic installation or publishing.
set -euo pipefail
test "$(uname -s)" = Darwin && test "$(uname -m)" = arm64 || {
  echo "Requires an Apple Silicon Mac." >&2; exit 1;
}
export DEVELOPER_DIR="/Applications/Xcode_26.1.1.app/Contents/Developer"
if [ ! -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]; then
  echo "Install free Xcode 26.1.1 from Apple Developer first (full Xcode, not just command line tools)." >&2
  exit 1
fi
command -v python3 >/dev/null || { echo "Python 3 required." >&2; exit 1; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$(git -C "$ROOT" rev-parse HEAD)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/orbit-peak-build.XXXXXXXX")"
export RUNNER_TEMP="$WORK/work"
# A local build is deliberately not advertised as a new official release.
# Current last published version: 3.6.18. Future releases remain detectable.
export GITHUB_RUN_NUMBER=18
mkdir -p "$RUNNER_TEMP" "$WORK/source"
trap 'code=$?; if [ "$code" -ne 0 ]; then echo "Build failed. Diagnostics retained in $WORK" >&2; fi' EXIT
git -C "$ROOT" archive "$BASE" | tar -x -C "$WORK/source"
cd "$WORK/source"
python3 script/peak_prepare_public.py
swift script/render-peak-icon.swift

set -euo pipefail
xcodebuild -version
xcodebuild -project Sapphire.xcodeproj -scheme Sapphire \
  -configuration Release -xcconfig config/LocalPublic.xcconfig \
  -derivedDataPath "$RUNNER_TEMP/PeakBuild" \
  -clonedSourcePackagesDirPath "$RUNNER_TEMP/PeakPackages" \
  -onlyUsePackageVersionsFromResolvedFile \
  -destination 'platform=macOS,arch=arm64' \
  CODE_SIGNING_ALLOWED=NO build 2>&1 | tee "$RUNNER_TEMP/peak-build.log"

set -euo pipefail
SOURCE="$RUNNER_TEMP/PeakBuild/Build/Products/Release/Sapphire.app"
STAGE="$RUNNER_TEMP/PeakImage"
APP="$STAGE/Orbit Peak.app"
mkdir -p "$STAGE" dist
ditto "$SOURCE" "$APP"
INFO="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO" | grep -Fx io.github.gabriel2069.orbitpeak
EXE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$INFO")"
test -f "$APP/Contents/MacOS/$EXE"
lipo -archs "$APP/Contents/MacOS/$EXE" | tr ' ' '\n' | grep -Fx arm64
VERSION="3.6.$GITHUB_RUN_NUMBER"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$INFO"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $GITHUB_RUN_NUMBER" "$INFO"
/usr/libexec/PlistBuddy -c 'Set :CFBundleName Orbit Peak' "$INFO" || /usr/libexec/PlistBuddy -c 'Add :CFBundleName string Orbit Peak' "$INFO"
# Remove privileged service and private placeholder extensions from the staged copy only.
rm -rf "$APP/Contents/Library/LaunchDaemons" "$APP/Contents/Library/LaunchServices" \
  "$APP/Contents/Library/SystemExtensions" "$APP/Contents/PlugIns" \
  "$APP/Contents/MacOS/com.shariq.sapphireHelper" "$APP/Contents/Library/LoginItems"
if find "$APP" -name 'com.shariq.sapphireHelper*' -o -name '*.dext' -o -name '*.systemextension' | grep -q .; then
  echo 'Unexpected privileged component remains'; exit 1
fi
# No paid developer identity or notarization. Do not grant upstream entitlements.
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
# Build the in-app update archive from the exact signed app in the DMG.
/usr/bin/ditto -c -k --keepParent "$APP" dist/Orbit-Peak-arm64.zip
VERIFY="$RUNNER_TEMP/PeakZipVerify"
mkdir -p "$VERIFY"
/usr/bin/ditto -x -k dist/Orbit-Peak-arm64.zip "$VERIFY"
codesign --verify --deep --strict "$VERIFY/Orbit Peak.app"
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$VERIFY/Orbit Peak.app/Contents/Info.plist" | grep -Fx "$VERSION"
ln -s /Applications "$STAGE/Applications"
printf '%s\n' 'Orbit Peak public preview. Quit Sapphire before opening Peak. This is an ad-hoc signed, non-notarized build. Import your backup in Settings. Privileged battery controls and private extensions are not included. No automated runtime validation has been completed.' > "$STAGE/READ-ME.txt"
hdiutil create -ov -volname 'Orbit Peak' -srcfolder "$STAGE" -format UDZO dist/Orbit-Peak-arm64.dmg
# hdiutil can briefly report EAGAIN immediately after closing a new image.
# Retry only that transient condition; all other verification failures are fatal.
verified=0
for delay in 0 2 5 10 20 30; do
  if [ "$delay" -gt 0 ]; then sleep "$delay"; fi
  if verify_output="$(hdiutil verify dist/Orbit-Peak-arm64.dmg 2>&1)"; then
    printf '%s\n' "$verify_output"
    verified=1
    break
  fi
  printf '%s\n' "$verify_output" >&2
  if ! printf '%s\n' "$verify_output" | grep -Fqi 'Resource temporarily unavailable'; then
    exit 1
  fi
done
if [ "$verified" -ne 1 ]; then
  echo 'DMG verification did not complete; refusing to publish.' >&2
  exit 1
fi
(cd dist && shasum -a 256 Orbit-Peak-arm64.dmg Orbit-Peak-arm64.zip > SHA256SUMS.txt)

OUT="$(mktemp -d "$HOME/Downloads/Orbit-Peak-local.XXXXXXXX")"
cp dist/Orbit-Peak-arm64.dmg dist/Orbit-Peak-arm64.zip dist/SHA256SUMS.txt "$OUT/"
printf '%s\n' "$BASE" > "$OUT/SOURCE-COMMIT.txt"
(cd "$OUT" && shasum -a 256 -c SHA256SUMS.txt)
echo "Verified local DMG: $OUT/Orbit-Peak-arm64.dmg"
/usr/bin/open -R "$OUT/Orbit-Peak-arm64.dmg"
