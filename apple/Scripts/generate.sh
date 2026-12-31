#!/bin/bash
# Regenerates apple/WatchTonight.xcodeproj (and the multiplatform icons when missing). ARCHITECTURE §1, §9.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f WatchTonight/Resources/Assets.xcassets/AppIcon.appiconset/ios-1024.png ]; then
  echo "→ icons missing; running make_icons.py"
  python3 Scripts/make_icons.py
fi

/opt/homebrew/bin/xcodegen generate
