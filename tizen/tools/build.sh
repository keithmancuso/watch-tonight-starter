#!/bin/bash
# Package, sign and (optionally) install Watch Tonight on the Samsung TV. Native on Apple silicon: Tizen's Java
# packager runs on Homebrew's arm64 JDK, and tools/sdb.py replaces Samsung's Intel-only sdb.
# JDK 17 hides the internal Base64 class the signer uses to read profiles.xml.
export JAVA_TOOL_OPTIONS="--add-exports=java.xml/com.sun.org.apache.xerces.internal.impl.dv.util=ALL-UNNAMED ${JAVA_TOOL_OPTIONS:-}"
#
#   tizen/tools/build.sh            # build dist/WatchTonight.wgt
#   tizen/tools/build.sh --install  # build, install on the TV and launch it
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$(dirname "$HERE")"
TIZEN="${TIZEN:-$HOME/tizen-studio/tools/ide/bin/tizen}"
PROFILE="${PROFILE:-WatchTonight}"
PROFILE_DIR="${PROFILE_DIR:-$HOME/SamsungCertificate/$PROFILE}"
DIST="$APP/dist"
WORK="$(mktemp -d)"
previous=""
cleanup() {
  if [ -n "$previous" ]; then
    "$TIZEN" cli-config "profiles.path=$previous" >/dev/null
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

[ -x "$TIZEN" ] || { echo "Tizen CLI not found at $TIZEN"; exit 1; }
[ -f "$PROFILE_DIR/profiles.xml" ] || { echo "No signing profile at $PROFILE_DIR (run tools/samsung_cert.py first)"; exit 1; }

mkdir "$WORK/app"
# The API key for the Convex server (README, "API key"). Without it the app would open to empty screens.
KEY="${WT_API_KEY:-$(cat "$HOME/.watch-tonight/api-key" 2>/dev/null || true)}"
[[ "$KEY" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "No API key: put it in ~/.watch-tonight/api-key or set WT_API_KEY"; exit 1; }
cp -R "$APP"/{config.xml,index.html,icon.png,css,img,js,service} "$WORK/app/"
printf "window.WT_API_KEY = '%s';\n" "$KEY" > "$WORK/app/js/key.js"
previous=$("$TIZEN" cli-config -l | sed -n 's/^profiles.path=//p')
"$TIZEN" cli-config "profiles.path=$PROFILE_DIR/profiles.xml" >/dev/null
"$TIZEN" package -t wgt -s "$PROFILE" -- "$WORK/app"
mkdir -p "$DIST"
mv "$WORK/app/"*.wgt "$DIST/WatchTonight.wgt"
echo "Built $DIST/WatchTonight.wgt"

if [ "${1:-}" = "--install" ]; then
  python3 -I "$HERE/sdb.py" install "$DIST/WatchTonight.wgt" WTnight001
  python3 -I "$HERE/sdb.py" launch WTnight001.WatchTonight
fi
