#!/bin/bash
# Build & verify every destination (ARCHITECTURE §9). Usage: Scripts/verify.sh [--no-tests] [--tvos-run]
set -euo pipefail
cd "$(dirname "$0")/.."
RUN_TESTS=1; TVOS_RUN=0
for arg in "$@"; do
  case "$arg" in
    --no-tests) RUN_TESTS=0 ;;
    --tvos-run) TVOS_RUN=1 ;;
  esac
done

step() { printf '\n\033[1m→ %s\033[0m\n' "$*"; }

step "xcodegen generate"
/opt/homebrew/bin/xcodegen generate
step "gen_colors.py"
python3 Scripts/gen_colors.py
step "make_icons.py"
python3 Scripts/make_icons.py

if [ "$RUN_TESTS" = 1 ]; then
  step "Kit tests (swift test)"
  ( cd Packages/WatchTonightKit && swift test )
  step "Kit tests via xcodebuild (scheme WatchTonightKitTests)"
  xcodebuild test -project WatchTonight.xcodeproj -scheme WatchTonightKitTests -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd -quiet
fi

step "macOS build"
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonight -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd -quiet

# iOS / visionOS platforms are not installed here: no simulator destination resolves and actool cannot compile
# catalogs for them, so these are compile-only builds with asset catalogs excluded (ARCHITECTURE §9).
step "iOS build (compile only)"
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonight -sdk iphonesimulator -derivedDataPath build/dd-ios CODE_SIGNING_ALLOWED=NO 'EXCLUDED_SOURCE_FILE_NAMES=*.xcassets *.icon' -quiet

step "visionOS build (compile only)"
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonight -sdk xrsimulator -derivedDataPath build/dd-xr CODE_SIGNING_ALLOWED=NO 'EXCLUDED_SOURCE_FILE_NAMES=*.xcassets *.icon' -quiet

step "tvOS Simulator build"
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonightTV -destination 'generic/platform=tvOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet

if [ "$TVOS_RUN" = 1 ]; then
  step "tvOS Simulator run + screenshot"
  UDID=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print(next(x["udid"] for k,v in d.items() if "tvOS" in k for x in v if "Apple TV 4K (3rd generation)" == x["name"]))')
  xcrun simctl boot "$UDID" || true
  xcrun simctl bootstatus "$UDID" -b
  xcrun simctl install "$UDID" build/dd/Build/Products/Debug-appletvsimulator/WatchTonight.app
  xcrun simctl launch "$UDID" com.example.WatchTonight -WTScreenshotTab watching
  sleep 4
  xcrun simctl io "$UDID" screenshot /tmp/tv-watching.png
  echo "screenshot: /tmp/tv-watching.png"
fi

step "all green"
