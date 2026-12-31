#!/usr/bin/env bash
# Uploads a rendered day to Convex and saves it as that day's Weather video.
# Usage: publish.sh <out.mp4> <meta.json>
#   meta.json: { date, title, kicker?, summary, sources: [{name,url?}], hi?, lo? }
#   Expects <out>.poster.jpg and <out>.vtt next to the MP4 (render.mjs writes both).
set -euo pipefail
wt() { WT_API="${WEATHER_API:-${WT_API:-https://your-deployment.convex.site}}" "$(dirname "${BASH_SOURCE[0]}")/../wt-curl" "$@"; }
MP4=$1; META=$2; W=${MP4%.mp4}
up() { # file content-type -> storageId
  local url; url=$(wt "/weather-video/upload-url" -X POST | jq -r .url)
  curl -fsS -X POST -H "Content-Type: $2" --data-binary @"$1" "$url" | jq -r .storageId
}
VID=$(up "$MP4" video/mp4); POS=$(up "$W.poster.jpg" image/jpeg); CAP=$(up "$W.vtt" text/vtt)
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$MP4")
jq --arg v "$VID" --arg p "$POS" --arg c "$CAP" --argjson d "$DUR" \
  '. + {videoId:$v, posterId:$p, captionsId:$c, durationSec:$d}' "$META" \
  | wt "/weather-video" -X POST -H "Content-Type: application/json" --data-binary @-
echo
wt "/weather-video?limit=1" | jq '.latest | {date,title,durationSec,videoUrl}'
