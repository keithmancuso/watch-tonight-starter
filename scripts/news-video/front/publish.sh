#!/usr/bin/env bash
# Uploads the front page graphics to Convex and saves the day's front page (GET /news/front serves the newest).
# Usage: front/publish.sh <front.json> <cards dir>     (cards dir holds 01.jpg, 02.jpg ... from front/cards.mjs)
set -euo pipefail
wt() { WT_API="${NEWS_API:-${WT_API:-https://your-deployment.convex.site}}" "$(dirname "${BASH_SOURCE[0]}")/../../wt-curl" "$@"; }
FRONT=$1; DIR=$2
n=$(jq '.stories | length' "$FRONT")
ids=()
for i in $(seq 1 "$n"); do
  f="$DIR/$(printf %02d "$i").jpg"
  url=$(wt "/news/upload-url" -X POST | jq -r .url)
  ids+=("$(curl -fsS -X POST -H "Content-Type: image/jpeg" --data-binary @"$f" "$url" | jq -r .storageId)")
done
printf '%s\n' "${ids[@]}" | jq -R . | jq -s . > "$DIR/ids.json"
jq --slurpfile ids "$DIR/ids.json" '{date, stories: [.stories | to_entries[] | .value + {imageId: $ids[0][.key]} | del(.visual)]}' "$FRONT" \
  | wt "/news/front" -X POST -H "Content-Type: application/json" --data-binary @-
echo
wt "/news/front" | jq '.front | {date, stories: [.stories[] | .headline]}'
