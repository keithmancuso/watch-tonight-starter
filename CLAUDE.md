# CLAUDE.md

Watch Tonight: a personal TV tracker. Start with README.md for what each folder is.

- The list is filled by an agent that follows `docs/daily-check.md` once a day, through `scripts/wt-curl`.
- The apps' web server: `npm run dev`, `npm run build`, `npm run lint`. Next.js route handlers in `app/api`, plus
  `public/`; path alias `@/*`. There is no web version.
- Backend: read `convex/_generated/ai/guidelines.md` before changing anything in `convex/`. A plain `query`, `mutation`
  or `httpAction` is open to anyone who knows the address, so use `withKey` or `internal*`
  (`docs/api-key.md`).
- Apple apps: `apple/ARCHITECTURE.md` and `apple/UI-SPEC.md`. Logic goes in `apple/Packages/WatchTonightKit`, which has
  the tests (`swift test`). Project files come from `apple/project.yml` with `apple/Scripts/generate.sh`.
- TV app: plain JavaScript, no build step. Open `tizen/index.html` in Chromium at 1920x1080 to work on it; arrow keys,
  Enter and Escape are the remote. Sizes, colors and the one focus style are variables at the top of `tizen/css/app.css`.
- A change to shared behavior (data, API, list rules) goes in every app.
