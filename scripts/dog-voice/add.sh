#!/usr/bin/env bash
# Adds a voice recording to Dog mode on the Samsung Frame app.
#   scripts/dog-voice/add.sh <recording> <who> [title]
#   e.g. scripts/dog-voice/add.sh ~/Downloads/"New Recording 3.m4a" Riley "Charlotte's Web, chapter 1"
# Any format ffmpeg reads (Voice Memos .m4a, .mp3, .wav, a video). It trims silence at both ends, turns it into a
# mono MP3 at the loudness Dog mode expects (-19 LUFS), saves it in public/dog/voice/ and lists it in
# public/dog/voice.json. Commit and merge: the TV reads the list from the website, so no reinstall is needed.
set -euo pipefail
src="${1:?recording file}"; who="${2:?who is speaking, e.g. Riley}"; title="${3:-}"
root="$(cd "$(dirname "$0")/../.." && pwd)"
slug="$(echo "$who" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-')$(date +%Y%m%d-%H%M%S)"
out="$root/public/dog/voice/$slug.mp3"
ffmpeg -v error -y -i "$src" -vn -ac 1 \
  -af "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.3,areverse,silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.3,areverse,highpass=f=80,loudnorm=I=-19:TP=-2:LRA=11" \
  -ar 44100 -c:a libmp3lame -b:a 96k "$out"
secs="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")"
python3 - "$root/public/dog/voice.json" "$slug.mp3" "$who" "$title" "$secs" <<'PY'
import json, sys
path, file, who, title, secs = sys.argv[1:]
data = json.load(open(path))
data.setdefault("clips", []).append({"file": file, "who": who, "title": title, "seconds": round(float(secs))})
open(path, "w").write(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
PY
echo "Added $out ($(printf '%.0f' "$secs") s). Commit public/dog/ and merge to put it on the TV."
