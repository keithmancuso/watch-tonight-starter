#!/bin/bash
# Runs watch_later.mjs on the Mac mini six times a day (8:07, 12:07, 16:07, 18:07, 20:07, 22:07), which fills the
# Frame's Watch later tray from Alex's YouTube Watch Later, and Riley's on Riley's view once that is signed in.
#   install_watch_later.sh              install or update, and run it once now
#   install_watch_later.sh --sign-in    open the Chrome window to sign in to YouTube; quit that Chrome when done
#   install_watch_later.sh --sign-in riley   the same for Riley's account, in a Chrome profile of its own
#   install_watch_later.sh --uninstall  stop and remove (the signed-in profiles stay)
set -euo pipefail

LABEL=com.watchtonight.watchlater
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOGDIR="$HOME/Library/Logs/WatchTonight"
HERE="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/Library/Application Support/WatchTonight/watch-later"   # a stable copy, so removing a worktree is safe
PROFILE="$HOME/.chrome-youtube-wl"   # Alex's; Riley's is the same with -riley

case "${1:-}" in
  --sign-in)
    case "${2:-}" in "") ;; riley) PROFILE="$PROFILE-riley" ;; *) echo "usage: $0 --sign-in [riley]"; exit 1 ;; esac
    mkdir -p "$PROFILE" && chmod 700 "$PROFILE"
    open -na "Google Chrome" --args --user-data-dir="$PROFILE" --no-first-run "https://www.youtube.com/playlist?list=WL"
    exit 0 ;;
  --uninstall)
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    rm -f "$PLIST"
    echo "Removed $LABEL"
    exit 0 ;;
  "") ;;
  *) echo "usage: $0 [--sign-in [riley]|--uninstall]"; exit 1 ;;
esac

[ -d "$PROFILE" ] || { echo "Sign in first: $0 --sign-in"; exit 1; }
# Homebrew's own link, not the versioned path behind it, so that a Node upgrade doesn't break the job.
NODE=/opt/homebrew/bin/node
[ -x "$NODE" ] || NODE="$(command -v node)"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
mkdir -p "$DEST" "$LOGDIR" "$(dirname "$PLIST")"
cp "$HERE/watch_later.mjs" "$DEST/"

TIMES=""
for hour in 8 12 16 18 20 22; do
  TIMES="$TIMES<dict><key>Hour</key><integer>$hour</integer><key>Minute</key><integer>7</integer></dict>"
done

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$NODE</string><string>$DEST/watch_later.mjs</string></array>
  <key>RunAtLoad</key><true/>
  <key>StartCalendarInterval</key><array>$TIMES</array>
  <key>StandardOutPath</key><string>$LOGDIR/watch-later.log</string>
  <key>StandardErrorPath</key><string>$LOGDIR/watch-later.log</string>
</dict>
</plist>
PLIST

launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Installed $LABEL ($NODE); log: $LOGDIR/watch-later.log"
