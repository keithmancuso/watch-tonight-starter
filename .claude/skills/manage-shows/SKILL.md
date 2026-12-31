---
name: manage-shows
description: Add, remove, or update shows in the watch list — look up show details automatically
allowed-tools: Bash, Read, WebSearch, WebFetch, ToolSearch
---

# Manage Shows

Skill for adding, removing, and updating shows in the Watch Tonight database via Convex HTTP endpoints.

## When the user asks to add, remove, or change a show

### 1. Always look up the show first

When the user mentions a show by name, **always search the web** to find:
- Which **streaming service** it's on (netflix, disney, max, peacock, paramount, appletv, prime)
- The show's **current season/episode count** (for progress field)
- A **thumbnail URL** if available. Prefer landscape/backdrop images close to
  16:9 because the app cards are landscape. Avoid portrait posters unless no
  landscape art exists.

Use `WebSearch` with a query like `"Show Name" TV show streaming service 2026`.

If the show is on multiple services, prefer the one the user already has shows on (check existing shows first). If unclear, ask the user.

### 2. Check if the show already exists

Fetch the current show list:

```bash
scripts/wt-curl "/shows" | python3 -c "
import sys, json
shows = json.load(sys.stdin)
for s in shows:
    if 'SEARCH_TERM' in s['title'].lower():
        print(json.dumps(s, indent=2))
"
```

Replace `SEARCH_TERM` with a lowercase substring of the show title.

### 3. Take the right action

#### Adding a new show (or updating an existing one)
Use the `/add-show` endpoint. This safely adds a single show without affecting other shows on the service:

```bash
scripts/wt-curl "/add-show" -X POST \
  -H "Content-Type: application/json" \
  -d '{
    "title": "Show Title",
    "service": "SERVICE_NAME",
    "thumbnailUrl": "URL_OR_EMPTY_STRING",
    "progress": "Not started",
    "hasNewEpisodes": false,
    "status": "TARGET_STATUS",
    "rottenTomatoesScore": 92,
    "metacriticScore": 78,
    "ratingsCheckedAt": 1756800000000
  }'
```

If the show already exists on that service, it updates the provided fields instead of creating a duplicate.

Shows going to `up_next` lead with critic scores on their cards, so look up the
Rotten Tomatoes Tomatometer (critics, series page) and the Metacritic Metascore
during step 1 and send them as `rottenTomatoesScore` / `metacriticScore` (0–100
integers). Leave out a score that doesn't exist; always send `ratingsCheckedAt`
(ms since epoch). Send `null` to clear a wrong score via `/update-shows`.

Existing thumbnails are sticky. To replace one, first verify the current URL is
broken, returns a non-image, or is clearly a bad crop for the 16:9 card. Then use
`/update-shows` with `"replaceThumbnail": true` and a verified 200/image URL.

**Status mapping for user requests:**
- "add to up next" / "want to watch" → `"up_next"`
- "I'm watching this" → omit the status field (default is watching)
- "recommend" → `"recommended"`
- "finished" / "seen it" → `"completed"`
- "not interested" → `"not_interested"`
- "waiting for next season" → `"waiting_for_next_season"`

#### Updating an existing show's status
If the show already exists and just needs a status change, use `/update-shows`:

```bash
scripts/wt-curl "/update-shows" -X POST \
  -H "Content-Type: application/json" \
  -d '{
    "patches": [{
      "title": "Exact Show Title",
      "service": "current_service",
      "status": "new_status"
    }]
  }'
```

#### Removing a show
Set status to `"not_interested"` — shows are not deleted from the database.

#### Moving a show to a different service
Use `/update-shows` with `newService`:

```bash
scripts/wt-curl "/update-shows" -X POST \
  -H "Content-Type: application/json" \
  -d '{
    "patches": [{
      "title": "Show Title",
      "service": "old_service",
      "newService": "new_service"
    }]
  }'
```

### 4. Confirm the action

After making changes, briefly confirm what was done:
- Show title
- Service
- Status set
- Any thumbnail found

## Valid service names

`netflix`, `disney`, `max`, `peacock`, `paramount`, `appletv`, `prime`, `starz`, `recommendations`

## Valid statuses

`watching`, `up_next`, `completed`, `waiting_for_next_season`, `abandoned`, `not_interested`, `recommended`

## Progress format

- Not started: `"Not started"`
- TV shows: `"S1 E3"` (season and episode)
- Movies: `"0% watched"` or specific progress
- Completed: `"Completed"` or last episode like `"S3 E10"`
