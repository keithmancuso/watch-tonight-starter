# Watch Tonight — native Apple apps: ARCHITECTURE

> 2026-12-29: What's New (the New tab, its pitch/tray views, `WhatsNewStore`, `DailyPitch`) and the services recap (`RecapStore`) were removed from every app. Sections below that describe them are history. The Watching hero now draws only from Alex's own lists and changes daily (`WatchingHeroSlide.slides`); Apple TV has a News tab instead of the News tile on New.

Status: authoritative. This document reconciles the four platform/architecture specs and their critic findings. Every
decision below is final for v1; deviations require editing this file first. Companion: `apple/UI-SPEC.md`.

Repo: `/path/to/watch-tonight`. Date of record: 2026-08-31. Toolchain: Xcode 26.4 (17E192), Swift 6.3
compiler (Swift 6 language mode), XcodeGen 2.45.3, Python 3 + Pillow 11.3. Installed simulator runtimes: tvOS 26.4,
watchOS 26.4 only (iOS and visionOS are compile-only on this machine).

---

## 0a. Orchestrator overrides (supersede anything below that conflicts)

| # | Topic | Override |
|---|---|---|
| O0 | Working directory | All work happens in the git worktree `/path/to/watch-tonight/.claude/worktrees/apple-native` on branch `apple-native` (another session wiped the main working tree on 2026-08-31). Use absolute paths under that worktree for every file operation, `git -C` for git, and never touch `/path/to/watch-tonight` itself. `node_modules` is symlinked into the worktree. |
| O1 | Mutation identity (replaces D3) | **No `id` on the wire.** `ShowPatch` is keyed by `title` + `service` only (exactly what the live backend accepts today; an unknown `id` field would fail Convex argument validation until the backend is redeployed). Server-side, `patchShows` now resolves matches via the `by_title_and_service` index with `.collect()` (duplicate rows no longer throw) — already applied in `convex/shows.ts`. |
| O2 | Backend deploy | **Nobody runs `npx convex deploy` or `vercel deploy`.** Backend edits (`convex/http.ts` `/service-meta` + 409 `{ok:false,error}` on `/update-shows`; `convex/shows.ts` index lookup + `ConvexError`; `app/api/chat/route.ts` model id) are already applied, typechecked and committed on this branch; the user deploys Convex. The apps must work against the **currently deployed** backend: `/service-meta` may 404, `/update-shows` failures may be an opaque HTTP 500 with `{"code": "..."}` (show "Couldn't save change"), and per-show `/api/chat` may stream `{"type":"error","errorText":"model: …"}` until Vercel redeploys (render as an assistant error state). |
| O3 | Chat model (replaces D18) | `app/api/chat/route.ts` and `/api/agent` both use `anthropic("claude-opus-5")` (Opus 5 since 2026-09-02; previously `claude-sonnet-4-6`, verified streaming OK in production on 2026-08-31). |
| O4 | Captured fixtures | Real production captures already exist at `apple/Packages/WatchTonightKit/Tests/WatchTonightKitTests/Fixtures/`: `sse-agent-ok.txt`, `sse-chat-error.txt`, `sse-tools.txt` (list_shows tool call: tool-input-start/-delta/-available → tool-output-available → text), `sse-sources.txt` (provider `web_search` + `source-url` parts + markdown). Use them as-is; do not make further paid requests to the chat endpoints except one smoke test during verification. |
| O5 | Git hygiene | Commit early and often on `apple-native` (small, descriptive commits, `Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>`), but do NOT push and do NOT merge; the orchestrator pushes. Stage only paths you own. |
| O6 | Priority tiers | Implement in this order and keep the project compiling at every step. **P0** (must ship): data layer, all list screens, detail, ~~swipe deck~~ (removed 2026-09-01 with the New tab), status/watcher/star, search, settings, chat (agent + per-show), tvOS parity with the old app plus Detail/Settings, loading/empty/error/offline states, VoiceOver labels, Dynamic Type, Reduce Motion. **P1**: macOS menu bar + shortcuts, toolbar, hover chrome, keyboard grid navigation, transient notices, dock badge, multiple windows. **P2** (only if P0/P1 are done and green): Quick Look of artwork, type-select, filter scope bar, sort/card-size options, TabViewCustomization persistence, Spotlight/quick actions, Top Shelf. Never let a P2 item break the build. |
| O7 | Deployment target sanity | If any SwiftUI API named in this spec does not exist on the 26.4 SDKs, use the nearest shipping API and note the substitution in a `// SPEC-DEVIATION:` comment; do not invent availability wrappers around nonexistent symbols. |

---

## 0. Decisions log (resolving blockers / majors / conflicts)

| # | Topic | Decision |
|---|---|---|
| D1 | Package tools version | `// swift-tools-version: 6.2` (required for `.v26` platform enums). Swift 6 language mode via `swiftLanguageMode(.v6)`. Kit has **no** default actor isolation; app targets set `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. |
| D2 | Starred show + non-eligible status | `/update-shows` silently drops status changes on starred shows unless `isStarred:false` is sent (`wouldClearStar` in `convex/shows.ts`). `ShowStore.setStatus` always sends `isStarred: false` when `show.effectiveIsStarred && !status.isStarEligible`. Tested. |
| D3 | Mutation identity | `ShowPatch` carries `id` (Convex `_id`). Backend (`convex/shows.ts`) gains optional `id` and prefers `ctx.db.get(id)`; title lookup uses the `by_title_and_service` index with `.collect()` (no `.unique()` throw on duplicate "The Boroughs"). |
| D4 | Server error text | Convex hides thrown messages in prod (`{"code":"... Server Error"}`, HTTP 500). `convex/http.ts` wraps `patchShows` in try/catch and returns `{error}` with 409. Kit parses `{error}`; otherwise shows "Couldn't save change". |
| D5 | `/service-meta` | Route is already in `convex/http.ts` (uncommitted) and responds 200 in prod **but the data is dead** (newest `lastScraped` 2026-03-30; nothing writes `service_meta`). Apps treat it as advisory: freshness is derived from the shows payload (`newestActivity`); service meta is shown only when its newest `lastScraped` is within 7 days of `newestActivity`; 404 tolerated. Backend follow-up: make `check-streaming` write `service_meta` (out of app scope). |
| D6 | Freshness copy | "Updated {relative}" = last successful `GET /shows`. "Shows changed {relative}" = `newestActivity`. Stale warning only when `newestActivity` > 6 h old. Never "5 months ago" from dead meta. |
| D7 | Colors | Dark palette is the web palette converted from OKLCH (`#0A0A0A`, `#171717`, `#262626`, `#A1A1A1`) — not the brief's `#232323`. Tokens live in the Kit asset catalog with Any/Dark variants. Text uses semantic `.primary/.secondary/.tertiary` (vibrancy, Increase Contrast) — never literal foreground hex. visionOS never paints `wt.background` (system glass window). No `Color(light:dark:)` (does not exist). |
| D8 | Liquid Glass | Only on floating chrome: chat composer bar, transient notice pill, detail hero controls (in one `GlassEffectContainer`), tvOS detail action buttons. Never inside scrolling content (cards, rows, bubbles, tool rows), never glass-in-glass. All uses go through `wtGlass(in: some InsettableShape)` (visionOS → `glassBackgroundEffect`). |
| D9 | Zoom transitions | `NavigationTransition.zoom` is unavailable on macOS. Kit `wtZoomSource(id:in:)` / `wtZoomTransition(sourceID:in:)` are identity on macOS. |
| D10 | Errors | No self-dismissing toasts for actionable errors. Refresh failure/offline → persistent status in the title/subtitle/footer area per platform. Mutation failure → rollback + `TransientNotice` ("Couldn't update X · Retry") that never auto-dismisses while VoiceOver is on (8 s otherwise) + `AccessibilityNotification.Announcement` + `.error` haptic. `ShowStore` does not run dismiss timers. |
| D11 | Store events | No `AsyncStream` property. `ShowStore.lastEvent: StoreEvent?` (carries `UUID`) consumed by each app's UI-state object via `onChange`. |
| D12 | Refresh/mutation race | `pendingMutations: [Show.ID: Int]`; `applySnapshot` keeps local rows for pending ids; `mutationGeneration` guard discards a fetch that started before a mutation; one reconcile refresh when pending count hits 0. |
| D13 | Scene phase | Reference-counted `sceneDidBecomeActive(id:)` / `sceneDidResignActive(id:)` from every window root (Kit `SceneActivityReporter` modifier). Polling runs while `activeSceneCount > 0`. |
| D14 | Settings | One `AppSettings` (`@MainActor @Observable`, UserDefaults write-through, `didSet`). No `@AppStorage` anywhere for store-read keys. No "default watcher". `@SceneStorage` allowed only for per-window UI state (tab, path, search text, filter). |
| D15 | Images | `ImageLoader` actor returns `LoadedImage` wrapping `CGImage` (`@unchecked Sendable`); `RemoteImage` renders `Image(decorative:scale:)`. Synchronous `ImageMemoryCache.cached(for:)` so cache hits render without fade. Flixster double-`https://` URLs are passed through **unmodified** (percent-encoding gets HTTP 400; `URL(string:)` accepts the raw string on OS 26). |
| D16 | Chat views | Kit owns chat *logic* (`ChatSession`, `ChatClient`, `SSEParser`, `UIMessageReducer`, `ChatStorage`, `MarkdownBlockParser`, `ToolDisplay`). Chat *views* live in the multiplatform app target (`WatchTonight/Features/Chat`). tvOS has no chat views (removed 2026-09-02, D27). |
| D17 | Markdown | Parse once with `AttributedString(markdown:options: .full)`, group runs by `presentationIntent` into `MarkdownBlock`s; render one `Text` per block. Tables degrade to monospaced text. Selection across blocks is lost (accepted). |
| D18 | Chat endpoints | Per-show `/api/chat` currently streams `error "model: claude-sonnet-4-20250514"`. Kit renders `error` chunks as an assistant error state. Backend task (foundation): change `app/api/chat/route.ts` model to the one `/api/agent` already uses (`claude-sonnet-4-6`). |
| D19 | Chat history key | `agent` and `show-<first 24 hex of SHA256("\(service.rawID)|\(title)")>` (service **id**, not display name; stable across renames). Web localStorage is not shared anyway. Histories are per device (no iCloud sync), capped at 200 messages, and every send replays the whole sanitized transcript, so a conversation continues across days. User messages carry `metadata["wt.createdAt"]` (seconds since 1970, set from the session clock) for day dividers; `sanitizedHistory` strips it before the request. |
| D20 | Deployment targets | iOS/macOS/tvOS/visionOS 26.0 as decided. `tabViewBottomAccessory(isEnabled:)` is iOS 26.1+, so the iOS chat pill uses an availability wrapper: 26.1+ `isEnabled:`; 26.0 unconditional accessory whose content is `EmptyView` on regular width. |
| D21 | Tabs | `AppTab { search, home, watching, next, done, chat }`. Regular width (iPad / Mac / visionOS): Watching, Next, Done, Chat plus `Tab(role: .search)`. iPhone (compact): **Home** (Continue Watching + Up Next trays, UI-SPEC §5) and Done plus Search; Chat via the bottom accessory. `AppTab.primaryTabs(compact:)` / `resolved(compact:)` fold watching/next → home on compact and home → watching on regular, so a `SceneStorage` selection survives size-class changes. No recommendations tab anywhere (New tab + swipe deck removed 2026-09-01; `recommended` rows list under Next). tvOS: Search · Watching · Next · Done · Profile (Who's Watching + Settings). |
| D22 | Keyboard | One shortcut table (UI-SPEC §9). Bare keys (←/→/↓, `.`) are handled only by `.onKeyPress` inside the focused view and ignored while any text field is focused; menu items use ⌘-modified equivalents. Star = ⌥⌘S (not ⇧⌘S, HIG-reserved). |
| D23 | Search | `ShowLists.filtered(query:)` in Kit; `Tab(role: .search)` everywhere; results grouped by status. |
| D24 | Done screen | `List` with sections on all non-tvOS platforms (`.inset(alternatesRowBackgrounds:)` on macOS). No `Table`, no multi-select, no drag-to-sidebar in v1 (v1.1 candidates, recorded). |
| D25 | macOS detail | Pushed into the content column (same `NavigationStack` per tab); ⌥⌘N opens the show in its own window. Chat column appears at content width ≥ 900. |
| D26 | tvOS focus | No `onMoveCommand` anywhere. Detail is a horizontal carousel of full-bleed cards (UI-SPEC §9, 2026-09-02): prev/next happens by moving focus into the neighbouring card (hero region or action row), and the screen re-centres the focused card with `ScrollViewReader.scrollTo`. Default focus = the current card's Open button via `defaultFocus` (`prefersDefaultFocus` inside the lazy stack lost to the hero). (The remote-driven swipe deck was removed 2026-09-01.) |
| D27 | tvOS chat | **None.** The agent "Ask" tab, the per-show chat sheet, `TVChatStore` and the Ask/Web App URL settings were removed on 2026-09-02 (the 10-ft chat UI did not work well). `AppSettings.chatEnabled` / `webAppURL` stay in Kit for the other platforms; tvOS ignores them. |
| D28 | Project file | `apple/WatchTonight.xcodeproj` is committed, but **only foundation/integrator** regenerates and commits it. Sources are folder references, so adding files needs no spec edits. Workstreams never stage the pbxproj. |
| D29 | Title tie-break | `localizedCompare` (closest to JS `localeCompare`). |
| D30 | Waiting-for-next-episode undated fallback | Web rule (`statusChangedAt` desc), not the old tvOS rule. |
| D31 | Deep-link fallback | Part of `DeepLinkPlan`: `.web(URL)`, `.searchInApp(URL)`, `.appStore(URL)`, `.none`. tvOS has no browser → never `.web`. Failure surfaces as a `confirmationDialog`, never a toast. |
| D32 | Icons | `Scripts/make_icons.py` writes an Icon Composer `AppIcon.icon` bundle (3 layers) plus a flat `AppIcon.appiconset` fallback and the visionOS `solidimagestack`. tvOS brandassets regenerated only with `--tvos`. Verify `.icon` with the macOS build; if actool rejects it, fall back to the appiconset (already in the catalog). |
| D33 | Dock badge (macOS) | `DockBadgeController.newEpisodeCount(lists)` = shows in `continueWatching + queued` with `hasNewEpisodes`, for the current watcher; Settings toggles "Show new-episode count on the Dock icon" and "Count new episodes for all watchers". No tab/sidebar badges anywhere. |
| D34 | tvOS Top Shelf | `WatchTonightTVTopShelf` (`com.apple.tv-top-shelf`, embedded in the tvOS app, `targets/WatchTonightTVTopShelf.yml`) returns `TVTopShelfSectionedContent` — "Continue Watching" (`lists.continueWatching`) and "Up Next" (`lists.queued`) for the **Together** watcher, fetched live from `AppSettings.defaultAPIBaseURL` (no app group: the extension cannot read the app's settings or snapshot cache). Items use the remote 16:9 thumbnail (`.hdtv`), `displayAction` = `AppRoute.show(ref).url`, `playAction` = the same URL + `play=1`. The tvOS app handles both in `RootTabView.handle(_:)` via `onOpenURL` (tabs switch at once; a show waits in `TVNavigation.routedShow` until the store can resolve it; `play=1` opens the service via `TVDeepLinkOpener`). Signing the extension needs its own team profile (`com.example.WatchTonight.TopShelf`), which automatic signing creates only with an Apple ID signed into Xcode. |

---

## 1. Repository layout

```
apple/
  ARCHITECTURE.md · UI-SPEC.md
  project.yml                          # root spec: options, settings, packages, includes  (foundation)
  targets/WatchTonight.yml             # multiplatform app target                           (foundation)
  targets/WatchTonightTV.yml           # tvOS app target                                    (foundation)
  WatchTonight.xcodeproj/              # generated, committed by foundation/integrator only
  .gitignore
  Scripts/
    generate.sh                        # xcodegen generate (+ icons if missing)
    make_icons.py                      # Pillow icon generator (§10)
    gen_colors.py                      # OKLCH → sRGB colorset generator from app/globals.css + app/types.ts
    verify.sh                          # all build/test commands in §11
  Packages/WatchTonightKit/            # local SPM package (§3)
  WatchTonight/                        # ONE app target: iOS (iPhone+iPad), macOS, visionOS
    App/                               # foundation: entry point, router, dependencies, hook-point protocols
      WatchTonightApp.swift            # @main; WindowGroup(s); #if os(macOS) MacScenes()
      AppDependencies.swift            # builds ShowStore/ChatStore/AppSettings/ImageLoader, injects .environment
      AppRouter.swift                  # AppRoute handling (onOpenURL), per-scene state
      AppTab.swift                     # enum AppTab: search, home, watching, next, done, chat; primaryTabs(compact:), resolved(compact:), listTab, ⌘1–⌘4
      RootView.swift                   # applies PlatformTabViewChrome to RootTabView, SceneActivityReporter
      FocusedValues+WatchTonight.swift # @Entry focused values (focusedShow, detailNavigation, chatActions, gridSelection, sceneActions)
      DetailRequest.swift              # struct DetailRequest { list: [Show.ID]; current: Show.ID }
    Features/
      Root/        RootTabView, RootSelection, DestinationStack, StackRoute (StackRoute + HomeList), SidebarChrome,
                   WatcherMenu, WatcherRowPicker, TabSubtitle                                       (ios-shell-and-lists)
      Library/     WatchingScreen, NextScreen, DoneScreen, DoneRow, ServiceScreen, ShowGridView,
                   ShowCardView, ShowRowView, CardButtonStyle, StatusMenuButton, SectionHeader      (ios-shell-and-lists)
      Search/      SearchScreen, ServiceChips, BrowseSection                                        (ios-shell-and-lists)
      Detail/      ShowPagerView, ShowDetailView, DetailHero, DetailMetaRow, TrailerPlayerView       (ios-shell-and-lists)
      Home/        HomeScreen (+ PlaceholderTrays, HomeBarChrome), HomeHeroPager (+ HomeHero), ShowTray (+ ShowTrayHeader), TrayCardView, HomeListScreen  (ios-shell-and-lists; iPhone only)
      Settings/    SettingsScreen, ConnectionTestRow, AboutScreen                                   (swipe-and-settings)
      Chat/        AgentChatScreen, ShowChatSection, ChatThreadView, ChatMessageView, MarkdownText,
                   ShimmerText, ToolCallRow, SourcesDisclosure, SuggestionChips, ChatInputBar,
                   ChatAccessoryPill, JumpToLatestPill, ChatStore.swift                              (chat-ui)
      Shared/      TransientNotice.swift, StatusBannerText.swift (copy helpers)                     (ios-shell-and-lists)
    Platform/
      iOS/         PlatformCommands, PlatformGridBehavior, PlatformCardChrome, PlatformTabViewChrome,
                   PlatformToolbarItems, PlatformDetailPresentation, PlatformLifecycle, Haptics      (ios-shell-and-lists)
      macOS/       same file names + MacScenes.swift, MacCommands.swift, DockBadgeController.swift,
                   WorkspaceOpener.swift, KeyboardShortcutsSheet.swift, DebugScreenshot.swift        (mac-polish)
      visionOS/    same hook file names (minimal)                                                   (ios-shell-and-lists)
    Resources/     Assets.xcassets (AppIcon.appiconset, AppIcon.solidimagestack, AccentColor), AppIcon.icon/,
                   Info.plist, WatchTonight.entitlements (generated by XcodeGen, committed)          (foundation)
  WatchTonightTV/                      # tvOS target (git mv from apple-tv/)                        (tvos-app after foundation)
    WatchTonightTVApp.swift, Root/, Screens/, Components/, Support/, Assets.xcassets/, Info.plist
```

`destinationFilters` keep `Platform/iOS` out of the macOS/visionOS compile and vice versa. `Features/**` compiles for all
three destinations of the multiplatform target, so feature code must use the Kit compat modifiers (§3.10) and may use
`#if os(...)` **only at file scope** (whole-file alternatives), never inside a view body.

### 1.1 Hook points (foundation creates stubs; platform workstreams fill them)

Each `Platform/<os>/` folder contains one file per hook with the **same type name**; XcodeGen's destination filter picks
the right one. Shared feature code calls these without `#if`:

| Type | Kind | Shared call site | Purpose |
|---|---|---|---|
| `PlatformCommands: Commands` | `Commands` | `WatchTonightApp` `.commands { PlatformCommands() }` | Menu bar (macOS), iPad hardware shortcuts (iOS). Stub: `EmptyCommands()` |
| `PlatformTabViewChrome: ViewModifier` | modifier on the root `TabView` | `RootView` | iOS: `tabBarMinimizeBehavior`, chat accessory; macOS: sidebar footer (status), `handlesExternalEvents`; visionOS: ornament. Stub: identity |
| `PlatformToolbarItems: ToolbarContent` | toolbar content | every list screen `.toolbar { PlatformToolbarItems(context:) }` | iOS: gear + watcher menu (compact); macOS: watcher picker, filter, view options, refresh. Stub: empty |
| `PlatformGridBehavior: ViewModifier` | modifier on `ShowGridView` | `ShowGridView` | macOS: focusable grid, arrow keys, Return, Space preview, type-select, selection ring. Stub: identity |
| `PlatformCardChrome: ViewModifier` | modifier on `ShowCardView` | `ShowCardView` | iOS: `.hoverEffect(.lift)`; macOS: `.onHover` reveal + `.help`. Stub: identity |
| `PlatformDetailPresentation: ViewModifier` | `init(request: Binding<DetailRequest?>, path: Binding<[StackRoute]>, namespace:)` | each tab's `DestinationStack` | iOS: fullScreenCover/sheet with zoom; macOS: `path.append`; visionOS: sheet. Stub: `.sheet` |
| `PlatformLifecycle: ViewModifier` | modifier on `RootView` | `RootView` | macOS: dock badge, window tabbing off; iOS: quick actions/Spotlight indexing (v1.1). Stub: identity |
| `MacScenes: Scene` (macOS only) | extra scenes | `WatchTonightApp` under `#if os(macOS)` | `Settings`, `Window("About")`, `WindowGroup(for: ShowRef.self)`. Stub: `Settings { SettingsScreen() }` |

Foundation also creates placeholder screens (`ContentUnavailableView("Coming soon")`) with the exact type names listed in
§1 so `RootTabView`, `AppRouter`, and the tvOS root compile from day one.

### 1.2 Migration from `apple-tv/` (foundation, first commit)

```bash
cd /path/to/watch-tonight
mkdir -p apple/Scripts apple/targets apple/Packages apple/WatchTonight/{App,Features,Platform/{iOS,macOS,visionOS},Resources}
git mv apple-tv/WatchTonight apple/WatchTonightTV           # keeps history for Assets.xcassets + views
git mv apple-tv/.gitignore apple/.gitignore                 # extend (below)
git rm -q apple-tv/project.yml                               # replaced by apple/project.yml + targets/*.yml
git rm -r -q apple-tv/WatchTonight.xcodeproj                 # regenerated at apple/WatchTonight.xcodeproj
rm -rf apple-tv
# inside apple/WatchTonightTV: git rm Models.swift ShowStore.swift (logic moves to Kit);
#   rename WatchTonightApp.swift → WatchTonightTVApp.swift; rewrite remaining views against WatchTonightKit
#   (foundation does the minimum to compile: RootTabView with placeholder screens; tvos-app does the rest).
# CLAUDE.md: replace "apple-tv/" with "apple/" in Platforms and Tech Stack; add apple/ARCHITECTURE.md + UI-SPEC.md links.
```

`apple/.gitignore`: `build/`, `DerivedData/`, `xcuserdata/`, `*.xcuserdatad`, `*.xcworkspace`, `Packages/**/.build/`,
`Packages/**/.swiftpm/`, `.DS_Store`, `Scripts/__pycache__/`.

Known fix: the old pbxproj set `ASSETCATALOG_COMPILER_APPICON_NAME = "App Icon & Top Shelf Image"` while the catalog is
`AppIcon.brandassets`; the new spec sets `AppIcon`.

---

## 2. XcodeGen spec (full contents)

### 2.1 `apple/project.yml`

```yaml
name: WatchTonight
options:
  bundleIdPrefix: com.example
  xcodeVersion: "26.4"
  developmentLanguage: en
  createIntermediateGroups: true
  generateEmptyDirectories: true
  deploymentTarget:
    iOS: "26.0"
    macOS: "26.0"
    tvOS: "26.0"
    visionOS: "26.0"

settings:
  base:
    SWIFT_VERSION: "6.0"                       # Swift 6 language mode
    SWIFT_STRICT_CONCURRENCY: complete
    SWIFT_APPROACHABLE_CONCURRENCY: YES
    SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor   # app targets only (the Kit package is nonisolated by default)
    DEVELOPMENT_TEAM: YOURTEAMID
    CODE_SIGN_STYLE: Automatic
    MARKETING_VERSION: "2.0"
    CURRENT_PROJECT_VERSION: 1
    ENABLE_USER_SCRIPT_SANDBOXING: YES
    SWIFT_EMIT_LOC_STRINGS: YES
    ENABLE_PREVIEWS: YES
    ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: AccentColor
    ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
  configs:
    Debug:
      SWIFT_ACTIVE_COMPILATION_CONDITIONS: DEBUG
    Release:
      SWIFT_COMPILATION_MODE: wholemodule

packages:
  WatchTonightKit:
    path: Packages/WatchTonightKit

include:
  - path: targets/WatchTonight.yml
    relativePaths: false
  - path: targets/WatchTonightTV.yml
    relativePaths: false

schemes:
  WatchTonightKitTests:                 # name must differ from the package product (avoids duplicate scheme listing)
    build:
      targets:
        WatchTonight: [test]
    test:
      gatherCoverageData: true
      targets:
        - package: WatchTonightKit/WatchTonightKitTests
```

### 2.2 `apple/targets/WatchTonight.yml`

```yaml
targets:
  WatchTonight:
    type: application
    supportedDestinations: [iOS, macOS, visionOS]
    sources:
      - path: WatchTonight
        excludes: ["Platform/**", "Resources/AppIcon.icon/**"]
      - path: WatchTonight/Resources/AppIcon.icon        # Icon Composer bundle (XcodeGen ≥ 2.45.1 treats .icon as a resource)
        type: folder
      - path: WatchTonight/Platform/iOS
        destinationFilters: [iOS]
      - path: WatchTonight/Platform/macOS
        destinationFilters: [macOS]
      - path: WatchTonight/Platform/visionOS
        destinationFilters: [visionOS]
    dependencies:
      - package: WatchTonightKit
    info:
      path: WatchTonight/Resources/Info.plist
      properties:
        CFBundleDisplayName: Watch Tonight
        CFBundleShortVersionString: $(MARKETING_VERSION)
        CFBundleVersion: $(CURRENT_PROJECT_VERSION)
        LSApplicationCategoryType: public.app-category.entertainment
        LSMinimumSystemVersion: $(MACOSX_DEPLOYMENT_TARGET)
        NSHumanReadableCopyright: "© 2026 Watch Tonight"
        ITSAppUsesNonExemptEncryption: false
        UILaunchScreen: {}
        UIApplicationSceneManifest:
          UIApplicationSupportsMultipleScenes: true
        UISupportedInterfaceOrientations: [UIInterfaceOrientationPortrait, UIInterfaceOrientationLandscapeLeft, UIInterfaceOrientationLandscapeRight]
        UISupportedInterfaceOrientations~ipad: [UIInterfaceOrientationPortrait, UIInterfaceOrientationPortraitUpsideDown, UIInterfaceOrientationLandscapeLeft, UIInterfaceOrientationLandscapeRight]
        UIRequiresFullScreen: false
        LSApplicationQueriesSchemes: [nflx, aiv, peacocktv, hulu, disneyplus, hbomax, youtube, vnd.youtube]
        CFBundleURLTypes:
          - CFBundleURLName: com.example.WatchTonight
            CFBundleURLSchemes: [watchtonight]
        UTExportedTypeDeclarations:
          - UTTypeIdentifier: com.example.watchtonight.showref
            UTTypeConformsTo: [public.data]
            UTTypeDescription: Watch Tonight Show Reference
    entitlements:
      path: WatchTonight/Resources/WatchTonight.entitlements
      properties:
        com.apple.security.app-sandbox: true
        com.apple.security.network.client: true
        com.apple.developer.associated-domains: ["applinks:tv.example.com"]
    settings:
      base:
        PRODUCT_NAME: WatchTonight
        PRODUCT_BUNDLE_IDENTIFIER: com.example.WatchTonight
        TARGETED_DEVICE_FAMILY: "1,2,7"
        SUPPORTS_MACCATALYST: NO
        ENABLE_HARDENED_RUNTIME: YES
    scheme:
      gatherCoverageData: true
      testTargets:
        - package: WatchTonightKit/WatchTonightKitTests
      commandLineArguments:
        "--wt-screenshot": false
```

Fallback if the iOS device signing rejects the sandbox entitlement: `"CODE_SIGN_ENTITLEMENTS[sdk=macosx*]"` scoped key.
Fallback if visionOS causes friction: drop `visionOS` from `supportedDestinations`, `TARGETED_DEVICE_FAMILY: "1,2"`,
delete `Platform/visionOS` and `AppIcon.solidimagestack`.

### 2.3 `apple/targets/WatchTonightTV.yml`

```yaml
targets:
  WatchTonightTV:
    type: application
    platform: tvOS
    sources:
      - path: WatchTonightTV
    dependencies:
      - package: WatchTonightKit
    info:
      path: WatchTonightTV/Info.plist
      properties:
        CFBundleDisplayName: Watch Tonight
        CFBundleShortVersionString: $(MARKETING_VERSION)
        CFBundleVersion: $(CURRENT_PROJECT_VERSION)
        LSApplicationCategoryType: public.app-category.entertainment
        UILaunchScreen: {}
        LSApplicationQueriesSchemes: [nflx, aiv, peacocktv, youtube, hulu, disneyplus]
        CFBundleURLTypes:
          - CFBundleURLName: com.example.WatchTonight
            CFBundleURLSchemes: [watchtonight]
    settings:
      base:
        PRODUCT_NAME: WatchTonight
        PRODUCT_BUNDLE_IDENTIFIER: com.example.WatchTonight
    scheme:
      testTargets:
        - package: WatchTonightKit/WatchTonightKitTests
      commandLineArguments:
        "-WTScreenshotTab watching": false
```

No `GENERATE_INFOPLIST_FILE` / `INFOPLIST_KEY_*` on either target (single Info.plist source of truth). Phase 2 Top Shelf
extension (`type: tv-app-extension`, bundle id `com.example.WatchTonight.TopShelf`, App Group
`group.com.example.WatchTonight`) is not part of v1.

---

## 3. WatchTonightKit

### 3.1 `Package.swift`

```swift
// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "WatchTonightKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .visionOS(.v26)],
    products: [.library(name: "WatchTonightKit", targets: ["WatchTonightKit"])],
    targets: [
        .target(name: "WatchTonightKit",
                resources: [.process("Resources")],            // Colors.xcassets, Localizable.xcstrings
                swiftSettings: [.swiftLanguageMode(.v6)]),
        .testTarget(name: "WatchTonightKitTests",
                    dependencies: ["WatchTonightKit"],
                    resources: [.copy("Fixtures")],
                    swiftSettings: [.swiftLanguageMode(.v6)]),
    ]
)
```

Zero dependencies. One library target.

### 3.2 Source tree

```
Sources/WatchTonightKit/
  Models/      Show.swift, Show+Derived.swift, Show+Mutations.swift, ShowStatus.swift, Watcher.swift,
               StreamingService.swift, ServiceMetaRecord.swift, ShowPatch.swift, ShowRef.swift, ListTab.swift
  Sorting/     ShowSorting.swift, ShowLists.swift, ShowSearch.swift
  Networking/  WatchTonightAPI.swift, APIError.swift, URLSession+WatchTonight.swift, JSONCoding.swift, LenientArray.swift
  Store/       ShowStore.swift, ShowStore+Mutations.swift, ShowStore+Refresh.swift, SnapshotCache.swift,
               StoreError.swift, StoreEvent.swift, LoadPhase.swift, AppSettings.swift, NetworkMonitor.swift
  Chat/        UIMessage.swift, UIMessagePart.swift, ToolInvocation.swift, JSONValue.swift, UIMessageChunk.swift,
               SSEParser.swift, UIMessageChunkDecoder.swift, UIMessageReducer.swift, ChatClient.swift, ChatSession.swift,
               ChatStorage.swift, ChatTarget.swift, ChatError.swift, ToolDisplay.swift, MarkdownBlockParser.swift
  Images/      ImageLoader.swift, ImageMemoryCache.swift, ImageURLSanitizer.swift, LoadedImage.swift, RemoteImage.swift
  DeepLinks/   DeepLinkPlatform.swift, DeepLinkPlan.swift, DeepLinkResolver.swift, TrailerLink.swift, DeepLinkOpener.swift, AppRoute.swift
  Design/      WTColor.swift, WTSpacing.swift, WTRadius.swift, WTMotion.swift, WTFont.swift, OKLCH.swift, PlatformCompat.swift
  Views/       ServiceDot.swift, ServiceLabel.swift, NewEpisodesBadge.swift, StarBadge.swift, StatusLabel.swift,
               RatingPill.swift, ShowActionsMenu.swift, EmptyState.swift, PlaceholderCard.swift, ShowArtwork.swift,
               FreshnessText.swift, WatcherPicker.swift, SceneActivityReporter.swift
  Support/     Clock.swift, Log.swift, FileLocations.swift, RelativeDate.swift, Formatting.swift, NextEpisodeFormatter.swift
  Resources/   Colors.xcassets, Localizable.xcstrings
Tests/WatchTonightKitTests/
  Fixtures/    shows-live-sample.json (≈40 rows incl. stray "next" service, flixster double-https, aiv:// gti, peacock deeplink,
               amazon /dp/, hulu, duplicate "The Boroughs" pair, the dated nextEpisodeAirDate row, a recommended row,
               status absent, watcher riley, empty thumbnail), service-meta-live.json, sse-agent-ok.txt, sse-chat-error.txt,
               sse-tools.txt, sse-sources.txt, markdown-agent-reply.md
  <one test file per §8 group>
```

### 3.3 Models

```swift
public struct Show: Codable, Hashable, Identifiable, Sendable {
    public var id: String                 // "_id"
    public var creationTime: Double       // "_creationTime" (ms, fractional)
    public var title: String
    public var service: String            // raw id; see StreamingService
    public var thumbnailUrl: String       // may be ""
    public var progress: String
    public var hasNewEpisodes: Bool
    public var statusRaw: String?         // "status"  (raw so unknown values survive round-trips)
    public var watcherRaw: String?        // "watcher"
    public var trailerUrl: String?
    public var appUrl: String?
    public var sortOrder: Double?
    public var statusChangedAt: Double?
    public var lastProgressAt: Double?
    public var nextEpisodeAirDate: String?  // yyyy-MM-dd
    public var nextEpisodeCode: String?     // "S2 E6"
    public var isStarred: Bool?
    public var starredAt: Double?
    public var rottenTomatoesScore: Double?  // critics Tomatometer 0–100 (filled by check-streaming / manage-shows)
    public var metacriticScore: Double?      // Metascore 0–100
    public var ratingsCheckedAt: Double?     // ms; last critic-score lookup
}
public extension Show {   // Show+Derived.swift (pure)
    var status: ShowStatus?; var hasUnknownStatus: Bool
    var watcher: Watcher?;  var hasUnknownWatcher: Bool
    var effectiveStatus: ShowStatus        // status ?? .watching
    var effectiveWatcher: Watcher          // watcher ?? .together
    var effectiveIsStarred: Bool           // isStarred == true
    var isStarEligible: Bool               // effectiveStatus.isStarEligible
    var streamingService: StreamingService // StreamingService(rawID: service)
    var createdAt: Date; var statusChangedDate: Date?; var lastProgressDate: Date?; var starredDate: Date?
    var nextEpisodeDate: Date?             // Date.ISO8601FormatStyle().year().month().day(), UTC
    var nextEpisodeSummary: String?        // "Next: S2 E6 · May 20" (year only when not current year — web formatNextEpisode)
    var nextEpisodeRelative: String?       // "Today" / "Tomorrow" / "Thu" / "Sep 4" (tvOS under-card date)
    var displayProgress: String?           // nil for "" and "Not started"
    var ratingPercent: Int?                // rottenTomatoesScore, else legacy ^RT: (\d+)%$ progress
    var metacritic: Int?
    var ratingsSummary: String?            // "🍅 92% · MC 78" (either score may be absent; nil when both are)
    var ratingsSpoken: String?             // "92 percent on Rotten Tomatoes, Metacritic 78"
    var cardCaption: String?               // nextEpisodeSummary → ratingsSummary when effectiveStatus.isQueued → displayProgress
    var cardCaptionSpoken: String?
    var progressSpoken: String             // "Season 2, Episode 5" / "95 percent on Rotten Tomatoes" (VoiceOver)
    var thumbnailURL: URL?                 // ImageURLSanitizer.url(from:)
    var statusChangedSortKey: Double       // statusChangedAt ?? creationTime (non-optional sort keys)
    var lastProgressSortKey: Double
    var ref: ShowRef
}
public extension Show {   // Show+Mutations.swift — mirrors server semantics
    func withStatus(_ s: ShowStatus, now: Date) -> Show   // statusRaw = s == .watching ? nil : s.rawValue; statusChangedAt = now; clears star if !s.isStarEligible
    func withWatcher(_ w: Watcher) -> Show                 // watcherRaw = w == .together ? nil : w.rawValue
    func withStarred(_ b: Bool, now: Date) -> Show         // isStarred = b ? true : nil; starredAt = b ? now : nil
}

public enum ShowStatus: String, Codable, CaseIterable, Sendable, Identifiable {
    case watching, upNext = "up_next", waitingForNextEpisode = "waiting_for_next_episode", completed,
         waitingForNextSeason = "waiting_for_next_season", abandoned, notInterested = "not_interested", recommended
    public var displayName: String   // Watching, Up Next, Waiting for Next Episode, Completed, Waiting for Next Season, Abandoned, Not Interested, Recommended
    public var systemImage: String   // play.circle, text.badge.plus, hourglass, checkmark.circle, clock, hand.wave, nosign, sparkles
    public var isStarEligible: Bool  // watching, upNext, waitingForNextEpisode
    public var isQueued: Bool        // upNext, waitingForNextSeason, recommended — cards lead with critic scores
    public var listTab: ListTab         // watching/waitingForNextEpisode → .watching; upNext/waitingForNextSeason/recommended → .next; rest → .done
    public static let menuOrder: [ShowStatus]  // web SHOW_STATUSES order: watching, upNext, waitingForNextEpisode, completed, waitingForNextSeason, abandoned, notInterested, recommended
}

public enum Watcher: String, Codable, CaseIterable, Sendable, Identifiable {
    case together, alex, riley
    public var displayName: String      // Together, Alex, Riley
    public var systemImage: String      // person.2.fill, k.circle.fill, a.circle.fill
}

public enum StreamingService: Hashable, Sendable, Identifiable {
    case netflix, max, disney, peacock, paramount, prime, appletv, starz, recommendations, unknown(String)
    public init(rawID: String)
    public var rawID: String; public var displayName: String   // Netflix, Max, Disney+, Peacock, Paramount+, Prime Video, Apple TV+, Recommended, <capitalized raw>
    public var color: Color                                      // WTColor.service(self)
    public var appName: String                                   // "Netflix", "Apple TV", "Prime Video", …
    public var appStoreURL: URL?                                 // for DeepLinkPlan fallback
    public static let known: [StreamingService]                  // ordered for filters/legends (no .unknown)
}

public struct ServiceMetaRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: String; public var creationTime: Double
    public var service: String; public var lastScraped: String; public var status: String; public var error: String?
    public var lastScrapedDate: Date?     // Date.ISO8601FormatStyle with and without fractional seconds
    public var isError: Bool              // status == "error"
}

public struct ShowPatch: Encodable, Hashable, Sendable {
    public var id: String?                // Convex _id (preferred by the patched backend)
    public var title: String; public var service: String
    public var status: ShowStatus?; public var watcher: Watcher?; public var isStarred: Bool?
    public var progress: String?; public var hasNewEpisodes: Bool?
    public var nextEpisodeAirDate: String?; public var nextEpisodeCode: String?   // "" clears server-side
    public static func returnDate(_ d: String?, for show: Show) -> ShowPatch  // yyyy-MM-dd or nil; always sends nextEpisodeCode:"" (field .returnDate)
    public static func status(_ s: ShowStatus, for show: Show) -> ShowPatch   // adds isStarred:false when show.effectiveIsStarred && !s.isStarEligible (D2)
    public static func watcher(_ w: Watcher, for show: Show) -> ShowPatch
    public static func starred(_ b: Bool, for show: Show) -> ShowPatch
}

public struct ShowRef: Codable, Hashable, Sendable, Transferable {   // identity for routes, windows, drag
    public var id: String; public var service: String; public var title: String
    // CodableRepresentation(contentType: .watchTonightShowRef) + ProxyRepresentation(exporting: web URL)
}
public enum ListTab: String, CaseIterable, Sendable { case watching, next, done }   // iPhone Home shows watching + next as trays
```

### 3.4 Sorting, lists, search

```swift
public enum ShowSorting {
    public static func compareCreatedNewest(_ a: Show, _ b: Show) -> Bool   // creationTime desc, tie → title localizedCompare asc
    public static func compareCreatedOldest(_ a: Show, _ b: Show) -> Bool
    public static func byRecent(_ key: KeyPath<Show, Double?> & Sendable) -> @Sendable (Show, Show) -> Bool  // (b ?? 0) - (a ?? 0) desc, tie → createdNewest
    public static func starredFirst(_ fallback: @escaping @Sendable (Show, Show) -> Bool) -> @Sendable (Show, Show) -> Bool
    public static func byUpcomingAirDate(_ a: Show, _ b: Show) -> Bool       // dated asc (string <), dated before undated, else byRecent(\.statusChangedAt)
    public static func watching(_: [Show]) -> [Show]              // starredFirst(byRecent(\.lastProgressAt))
    public static func waitingForNextEpisode(_: [Show]) -> [Show] // byUpcomingAirDate
    public static func upNext(_: [Show]) -> [Show]                // starredFirst(compareCreatedNewest)
    public static func waitingForNextSeason(_: [Show]) -> [Show]  // byRecent(\.statusChangedAt)
    public static func done(_: [Show]) -> [Show]                  // compareCreatedOldest
    public static func recommended(_: [Show]) -> [Show]           // compareCreatedOldest
}

public struct ShowLists: Hashable, Sendable {
    public var recommended, watching, waitingForNextEpisode, upNext, waitingForNextSeason, completed, abandoned, notInterested: [Show]
    public var excludedUnknownCount: Int
    public init(shows: [Show], watcher: Watcher)      // filter effectiveWatcher == watcher && !hasUnknownStatus && !hasUnknownWatcher
    public var newestActivity: Date?; public var isEmpty: Bool
    public var continueWatching: [Show]   // watching + waitingForNextEpisode (Home tray 1)
    public var queued: [Show]             // upNext + waitingForNextSeason (Next tab; Home trays 2 and 3 use upNext / waitingForNextSeason directly)
    public var heroShows: [Show]          // Home hero pages: (continueWatching + queued).filter(effectiveIsStarred), tray order; empty when nothing is starred
    public func detailSequence(for tab: ListTab) -> [Show]   // watching: continueWatching; next: queued; done: completed + abandoned + notInterested
    public func sections(for tab: ListTab) -> [[Show]]; public func count(for tab: ListTab) -> Int
    public func sectionCount(for tab: ListTab) -> Int
    // canStar / canMove / starLimit removed 2026-09-02: there is no star cap; `Show.isStarEligible` is the only gate
    public func filtered(query: String, services: Set<String> = []) -> ShowLists   // ShowSearch.matches on title, service displayName, progress, status displayName; localizedStandardContains
    public var newestActivity: Date?                        // max(lastProgressAt, statusChangedAt, creationTime) over ALL shows passed to init (not watcher-filtered)
}
public enum ShowSearch { public static func matches(_ show: Show, query: String) -> Bool }
```

### 3.5 Networking

```swift
public protocol WatchTonightAPIClient: Sendable {
    func fetchShows() async throws(APIError) -> [Show]
    func fetchServiceMeta() async throws(APIError) -> [ServiceMetaRecord]
    func patchShows(_ patches: [ShowPatch]) async throws(APIError)
    func deleteShow(_ show: Show) async throws(APIError)          // POST {base}/delete-show {"title","service"}
}
public struct WatchTonightAPI: WatchTonightAPIClient {
    public init(baseURL: URL, session: URLSession = .watchTonightAPI)
    // GET {base}/shows · GET {base}/service-meta · POST {base}/update-shows {"patches":[...]} · POST {base}/delete-show
    // Array decoding is lenient: [LenientElement<Show>] — one bad row is logged and skipped, never blanks the app.
}
public enum APIError: Error, Sendable, LocalizedError, Equatable {
    case invalidBaseURL(String), offline, cancelled, notFound
    case transport(code: Int, description: String)
    case httpStatus(Int, message: String?)      // message = body.error (D4) when present, else nil
    case decoding(description: String, snippet: String)
    public var errorDescription: String?; public var isRetryable: Bool
}
extension URLSession { public static let watchTonightAPI: URLSession }   // timeoutIntervalForRequest 20, User-Agent "WatchTonight/<v> (<platform>)"
enum JSONCoding { static func decoder() -> JSONDecoder; static func encoder() -> JSONEncoder /* sortedKeys */ }
```

### 3.6 Store, settings, cache

```swift
public enum RefreshReason: Sendable { case launch, sceneActive, timer, afterMutation, manual, settingsChanged, reconnected }
public enum LoadPhase: Sendable, Equatable { case idle, loadingInitial, loaded, failedInitial(APIError) }
public struct StoreError: Identifiable, Sendable, Equatable {
    public let id: UUID; public let message: String; public let kind: Kind; public let retry: Retry?
    public enum Kind: Sendable { case refresh, mutation, offline }
    public enum Retry: Sendable, Equatable { case refresh; case patch(ShowPatch, showID: Show.ID) }
}
public struct StoreEvent: Identifiable, Sendable, Equatable {
    public let id: UUID; public let kind: Kind; public let date: Date
    public enum Kind: Sendable, Equatable { case mutationApplied(showID: Show.ID, summary: String), mutationFailed(StoreError),
                                             refreshFailed(StoreError), wentOffline, cameOnline, refreshed }
}

@MainActor @Observable
public final class ShowStore {
    public private(set) var shows: [Show] = []
    public private(set) var lists: ShowLists                      // recomputed in shows.didSet and on watcher change (no hashing)
    public private(set) var serviceMeta: [ServiceMetaRecord] = []
    public private(set) var phase: LoadPhase = .idle
    public private(set) var refreshing: RefreshReason?           // only .manual drives visible spinners
    public private(set) var isShowingCachedSnapshot = false
    public private(set) var lastRefreshedAt: Date?               // last successful GET /shows
    public var newestActivity: Date?                             // lists.newestActivity
    public var isDataStale: Bool                                 // newestActivity older than 6 h
    public var serviceMetaIsUsable: Bool                         // newest lastScrapedDate within 7 days of newestActivity (D5)
    public private(set) var lastError: StoreError?               // no auto-clear timer (D10); cleared on next success or dismissError()
    public private(set) var lastEvent: StoreEvent?               // D11
    public private(set) var pendingMutations: [Show.ID: Int] = [:]
    public var isOnline: Bool                                    // NetworkMonitor
    public var selectedWatcher: Watcher { get set }              // proxies AppSettings.selectedWatcher; setter recomputes lists

    public init(cache: SnapshotCache, settings: AppSettings, network: NetworkMonitor, clock: any Clock = SystemClock(),
                apiFactory: @escaping @Sendable (URL) -> any WatchTonightAPIClient = { WatchTonightAPI(baseURL: $0) })
                                                     // designated; the factory is re-invoked whenever apiBaseURL changes
    public convenience init(api: any WatchTonightAPIClient, cache: SnapshotCache, settings: AppSettings,
                            network: NetworkMonitor, clock: any Clock = SystemClock())   // fixed client (tests/previews)
    public func start() async                        // load snapshot → phase .loaded; then refresh(.launch)
    public func refresh(_ reason: RefreshReason) async  // coalesced single-flight; second call marks refreshAgain
    public func sceneDidBecomeActive(id: String)     // D13: count += 1; if 1 → refresh(.sceneActive) when lastRefreshedAt > 15 s old; start 60 s poll
    public func sceneDidResignActive(id: String)     // count -= 1; if 0 → cancel poll
    public func settingsDidChange()                  // base URL changed → rebuild api via apiFactory, clear, drop snapshot, refresh(.settingsChanged); also triggered automatically by observing settings.apiBaseURL
    public func dismissError()
    public func retry(_ retry: StoreError.Retry) async
    public func show(withID id: Show.ID) -> Show?
    public func setStatus(_ status: ShowStatus, for show: Show) async
    public func setWatcher(_ watcher: Watcher, for show: Show) async
    public func setStarred(_ isStarred: Bool, for show: Show) async   // no-op unless show.isStarEligible (no cap)
    @discardableResult public func delete(_ show: Show) async -> Bool  // optimistic removal; refused offline or while pending; row restored on failure
    // swipe(_:_:) / undoSwipe(_:) / SwipeDecision removed 2026-09-01 with the New tab
}
```

Mutation algorithm (`applyPatch`): (1) guard no pending mutation for the id; `setStarred(true)` also guards `isStarEligible`;
(2) capture previous row, write optimistic row, `pendingMutations[id] += 1`, `mutationGeneration += 1`, emit
`.mutationApplied`; (3) `try await api.patchShows([patch])`; success → decrement; when the id's count hits 0 run
`refresh(.afterMutation)`; (4) failure → restore previous row (only if the row still holds our optimistic value),
decrement, `lastError(kind: .mutation, message:, retry: .patch)`, emit `.mutationFailed`, reconcile refresh;
(5) `applySnapshot` keeps local rows for ids with pending count > 0 and discards payloads whose `generationAtStart !=
mutationGeneration` (loops once more). After a reconcile, if the server row differs from the optimistic row (e.g. silent
no-op), emit `.mutationFailed` with "Server did not apply the change".

Refresh policy: launch (snapshot first), scene active (≥ 15 s since last), after each mutation, every 60 s while
`activeSceneCount > 0` and online, manual, on reconnect. `/shows` and `/service-meta` run via `async let`; meta failure
never fails the refresh (404 → stop polling meta this session).

```swift
public actor SnapshotCache {
    public struct Snapshot: Codable, Sendable { var shows: [Show]; var serviceMeta: [ServiceMetaRecord]; var savedAt: Date; var baseURL: String; var version: Int }
    public init(directory: URL = FileLocations.cacheDirectory)   // Caches/WatchTonight/snapshot-v1.json
    public func load(baseURL: String) async -> Snapshot?; public func save(_:) async; public func clear() async
}
@MainActor @Observable public final class NetworkMonitor { public private(set) var isOnline: Bool; public init(); public func start(); public func stop() }  // NWPathMonitor

@MainActor @Observable
public final class AppSettings {
    public var apiBaseURL: URL            // "apiBaseURL"  default https://your-deployment.convex.site (validated https/http + host)
    public var webAppURL: URL?            // "webAppURL"   default https://tv.example.com ; nil/empty disables chat
    public var selectedWatcher: Watcher   // "selectedWatcher" (same key + raw values as the old tvOS app)
    public var appearance: Appearance     // "appearance" system|dark|light → ColorScheme?
    public var refreshInterval: Duration? // "refreshInterval" 60 s default; nil = off
    public var trailersInline: Bool       // "trailersInline" default true (iOS/macOS/visionOS WebView)
    public var chatEnabled: Bool          // "chatEnabled" default true (tvOS "Show Ask tab"; also honored elsewhere)
    public var primaryCardAction: PrimaryCardAction // "primaryCardAction" details|openApp (tvOS Select)
    public var cardSize: CardSize         // "cardSize" small|medium|large (macOS/iPad)
    public var showCountsInSidebar: Bool  // "showCountsInSidebar" (macOS) default false — no consumer since the New tab was removed (2026-09-01)
    public var dockBadgeEnabled: Bool; public var dockBadgeAllWatchers: Bool   // macOS
    public var useTVAppForAppleTV: Bool   // macOS default true
    public init(defaults: UserDefaults = .standard)   // @ObservationIgnored defaults; every setter writes through in didSet
    public func resetToDefaults(); public func testConnection() async -> ConnectionReport   // GET /shows → count + ms or error
}
```

### 3.7 Chat

Wire facts: `POST {webAppURL}/api/chat` or `/api/agent`, JSON `{"id", "messages":[UIMessage], "trigger":"submit-message",
"showContext"?: {title, service (display name), progress}}`; response `text/event-stream`, `data: <json>\n\n` per chunk,
`data: [DONE]\n\n` terminator.

```swift
public struct UIMessage: Codable, Hashable, Identifiable, Sendable {
    public var id: String; public var role: Role; public var parts: [UIMessagePart]; public var metadata: JSONValue?
    public enum Role: String, Codable, Sendable { case system, user, assistant }
    public static func user(_ text: String) -> UIMessage
    public var plainText: String; public var textParts: [String]; public var toolParts: [ToolInvocation]; public var sources: [(id: String, url: URL, title: String?)]
}
public enum UIMessagePart: Hashable, Sendable, Codable {   // keyed on "type" (text, reasoning, source-url, source-document, file, step-start, tool-<name>, dynamic-tool, data-<name>)
    case text(text: String, state: StreamState?), reasoning(text: String, state: StreamState?)
    case sourceURL(sourceId: String, url: String, title: String?), sourceDocument(sourceId: String, mediaType: String, title: String, filename: String?)
    case file(mediaType: String, url: String, filename: String?), stepStart
    case tool(ToolInvocation), data(type: String, id: String?, data: JSONValue), unknown(type: String, raw: JSONValue)
    public enum StreamState: String, Codable, Sendable { case streaming, done }
}
public struct ToolInvocation: Hashable, Sendable, Codable {
    public var toolName: String; public var toolCallId: String; public var isDynamic: Bool
    public var state: State; public var input: JSONValue?; public var inputText: String; public var output: JSONValue?; public var errorText: String?
    public var providerExecuted: Bool?; public var title: String?
    public enum State: String, Codable, Sendable { case inputStreaming = "input-streaming", inputAvailable = "input-available", approvalRequested = "approval-requested", outputAvailable = "output-available", outputError = "output-error", outputDenied = "output-denied" }
    public var isMutating: Bool   // set_show_status, set_show_watcher, set_show_starred, update_show_progress, add_show
}
public enum ToolDisplay {
    public static func name(for toolName: String) -> String   // list_shows "Listing shows", search_shows "Searching shows", set_show_status "Updating status", set_show_watcher "Updating watcher", set_show_starred "Updating star", update_show_progress "Updating progress", add_show "Adding show", get_service_meta "Checking services", web_search & webSearch "Searching the web", else humanized snake_case
    public static func stateLabel(_ s: ToolInvocation.State) -> String   // Pending, Running, Completed, Error (+ Approval, Denied)
}
public indirect enum JSONValue: Hashable, Sendable, Codable { case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue]); public var prettyPrinted: String }

public enum UIMessageChunk: Sendable, Hashable {
    case start(messageId: String?, messageMetadata: JSONValue?), startStep, finishStep
    case textStart(id: String), textDelta(id: String, delta: String), textEnd(id: String)
    case reasoningStart(id: String), reasoningDelta(id: String, delta: String), reasoningEnd(id: String)
    case sourceURL(sourceId: String, url: String, title: String?), sourceDocument(sourceId: String, mediaType: String, title: String, filename: String?)
    case file(url: String, mediaType: String)
    case toolInputStart(toolCallId: String, toolName: String, dynamic: Bool, providerExecuted: Bool?, title: String?)
    case toolInputDelta(toolCallId: String, inputTextDelta: String)
    case toolInputAvailable(toolCallId: String, toolName: String, input: JSONValue, dynamic: Bool, providerExecuted: Bool?)
    case toolInputError(toolCallId: String, toolName: String, input: JSONValue?, errorText: String)
    case toolApprovalRequest(approvalId: String, toolCallId: String)
    case toolOutputAvailable(toolCallId: String, output: JSONValue, preliminary: Bool?), toolOutputError(toolCallId: String, errorText: String), toolOutputDenied(toolCallId: String)
    case data(type: String, id: String?, data: JSONValue, transient: Bool), messageMetadata(JSONValue)
    case finish(finishReason: String?, messageMetadata: JSONValue?), error(errorText: String), abort(reason: String?)
    case unknown(type: String)
}
public struct SSEEvent: Hashable, Sendable { public var event: String?; public var data: String; public var id: String?; public var isDone: Bool }
public struct SSEParser: Sendable { public init(); public mutating func feed(line: String) -> SSEEvent?; public mutating func finish() -> SSEEvent? }
// data: (one optional leading space stripped), multi-line data joined "\n", event:/id: captured, ":" comments and retry: ignored, BOM stripped.
public enum UIMessageChunkDecoder { public static func decode(_ event: SSEEvent) throws(ChatError) -> UIMessageChunk? }  // nil for [DONE]
public struct UIMessageReducer: Sendable {
    public private(set) var message: UIMessage
    public init(messageID: String)
    public enum Outcome: Sendable, Equatable { case continueStreaming, finished(reason: String?), failed(errorText: String), aborted(reason: String?) }
    public mutating func apply(_ chunk: UIMessageChunk) -> Outcome
    // text/reasoning by id; tool parts by toolCallId (created on first sight); data-* appended unless transient; metadata merged from start/finish/message-metadata; unknown ignored
}
public enum ChatTarget: Hashable, Sendable {
    case agent
    case show(ref: ShowRef, title: String, serviceDisplayName: String, progress: String)
    public var path: String; public var showContext: ShowContext?; public var storageKey: String   // D19
    public var suggestions: [String]  // agent: "What should I watch tonight?", "Mark Severance as up next", "What's Riley watching alone?", "Recommend something new"
                                      // show: "Who are the main cast members?", "Recap where I left off", "Any shows like this?"
    public var emptyTitle: String; public var emptySubtitle: String   // "Ask anything about your shows" / "I won't spoil anything past {progress}." or "I'll keep it spoiler-free."
}
public struct ShowContext: Codable, Hashable, Sendable { public var title: String; public var service: String; public var progress: String }
public struct ChatRequest: Sendable { public var endpoint: URL; public var chatId: String; public var messages: [UIMessage]; public var showContext: ShowContext? }
public struct ChatClient: Sendable {
    public init(session: URLSession = .watchTonightChat)   // request timeout 120 s, resource 300 s, no cache
    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<UIMessageChunk, Error>   // producer Task cancelled in onTermination; Task.checkCancellation per line
}
public enum ChatError: Error, Sendable, LocalizedError, Equatable { case http(Int, body: String?), notEventStream(contentType: String?), transport(String), malformedChunk(String), server(errorText: String), cancelled, disabled }

@MainActor @Observable
public final class ChatSession {
    public private(set) var target: ChatTarget   // updateTarget(_:) adopts a refreshed target with the same storageKey (progress moved)
    public private(set) var messages: [UIMessage] = []
    public private(set) var status: Status = .idle     // idle, submitted, streaming, error(String)
    public private(set) var isLoaded = false
    public private(set) var hasUnreadReply = false     // set when a reply finishes while `isPresented == false`
    public var isPresented = false                     // set by the presenting view
    public var draft = ""
    public enum Status: Sendable, Equatable { case idle, submitted, streaming, error(String) }
    public init(target: ChatTarget, client: ChatClient, storage: ChatStorage, settings: AppSettings, store: ShowStore?)
    public func load() async
    public func send(_ text: String) async     // persist after user append and on finish; history sanitized (non-empty text + completed tool parts only)
    public func stop()                         // keeps partial text, status .idle
    public func retryLast() async; public func clear() async
    public var canSend: Bool; public var isBusy: Bool
    // On tool-output-available for a mutating tool → store?.refresh(.afterMutation)
}
public actor ChatStorage { public init(directory: URL = FileLocations.chatDirectory); public func load(_ key: String) async -> [UIMessage]; public func save(_: [UIMessage], key: String) async; public func delete(_ key: String) async; public func deleteAll() async }
// Application Support/WatchTonight/Chats/<key>.json (Caches on tvOS); cap 200 messages; debounce 300 ms in ChatSession.

public enum MarkdownBlock: Hashable, Sendable {
    case paragraph(AttributedString), heading(level: Int, AttributedString), listItem(ordinal: Int?, depth: Int, AttributedString)
    case codeBlock(language: String?, String), blockQuote([MarkdownBlock]), table(rawText: String), thematicBreak
}
public enum MarkdownBlockParser { public static func blocks(from markdown: String) -> [MarkdownBlock] }   // D17; failurePolicy .returnPartiallyParsedIfPossible
```

### 3.8 Images

```swift
public enum ImageURLSanitizer { public static func url(from raw: String) -> URL? }   // trim; "" → nil; URL(string:) (accepts flixster double scheme on OS 26); require http/https + host; never rewrite
public struct LoadedImage: @unchecked Sendable { public let cgImage: CGImage; public let pixelSize: CGSize }   // CGImage is immutable
public final class ImageMemoryCache: @unchecked Sendable { public func cached(for key: String) -> LoadedImage?; /* LRU by byte cost + Mutex; emptied on memory pressure */ }
public actor ImageLoader {
    public static let shared = ImageLoader()
    public nonisolated let memory: ImageMemoryCache
    public init(session: URLSession = .watchTonightImages, memoryLimitBytes: Int = 96 << 20)
    // URLCache 32 MB / 256 MB in Caches/WatchTonight/Images; Accept image/avif,image/webp,image/apng,image/*,*/*;q=0.8; Safari-like UA per platform
    public func image(for url: URL, maxPixelSize: Int?) async throws -> LoadedImage   // in-flight Task dedupe by key "\(url)#\(maxPixelSize ?? 0)"; ImageIO thumbnail decode
    public func prefetch(_ urls: [URL], maxPixelSize: Int?)
    public func clearMemoryCache(); public func diskCacheSizeBytes() async -> Int; public func clearDiskCache() async
    public static func key(for url: URL, maxPixelSize: Int?) -> String
}
public struct RemoteImage<Placeholder: View>: View {
    public init(url: URL?, maxPixelSize: Int?, contentMode: ContentMode = .fill, @ViewBuilder placeholder: @escaping () -> Placeholder)
    // Synchronous memory hit → no animation. Async arrival → 0.2 s opacity fade (none under Reduce Motion). Failure → placeholder; retry after 60 s on reappear.
}
public struct ShowArtwork: View { public init(show: Show, maxPixelSize: Int?, cornerRadius: CGFloat) }   // 16:9; portrait posters sit on a blurred fill copy of themselves; placeholder = wt.muted + `tv` symbol
```

### 3.9 Deep links and routes

```swift
public enum DeepLinkPlatform: Sendable { case iOS, macOS, tvOS, visionOS; public static var current: DeepLinkPlatform { /* computed with #if os */ } }
public struct DeepLinkPlan: Hashable, Sendable {
    public var candidates: [URL]          // tried in order
    public var fallback: Fallback         // D31
    public var label: String              // "Open in Netflix" / "Open Paramount+" (opensShowDirectly == false)
    public var opensShowDirectly: Bool
    public var service: StreamingService
    public enum Fallback: Hashable, Sendable { case web(URL), searchInApp(URL), appStore(URL), none }
}
public enum DeepLinkResolver {
    public static func plan(for show: Show, platform: DeepLinkPlatform = .current) -> DeepLinkPlan?        // nil when service unknown and no appUrl
    public static func trailerPlan(for show: Show, platform: DeepLinkPlatform = .current) -> DeepLinkPlan?
}
public enum TrailerLink { public static func videoID(from: String) -> String?; public static func embedURL(id: String) -> URL /* https://www.youtube-nocookie.com/embed/{id}?rel=0&playsinline=1 */; public static func embedHTML(id: String) -> String; public static let embedPageBaseURL: URL /* https://tv.example.com/ — the inline player loads embedHTML via WebPage.load(html:baseURL:) so the iframe request carries a Referer; loading embedURL top-level yields YouTube "configuration error 153" */; public static func watchURL(id: String) -> URL }
@MainActor public struct DeepLinkOpener {
    public init(openURL: OpenURLAction)
    public func open(_ plan: DeepLinkPlan) async -> Bool   // iOS/visionOS: canOpenURL for custom schemes then openURL completion chain; tvOS: openURL chain; macOS: first https candidate (custom schemes never attempted)
}
public enum AppRoute: Hashable, Sendable {
    case tab(String), show(ShowRef)
    public init?(url: URL)   // watchtonight://tab/{home|watching|next|done|chat|search} (home, search native-only; compact folds watching/next → Home); watchtonight://show?id=&service=&title=; https://tv.example.com/?tab= and /show/{service}/{title}
    public var url: URL
}
```

Resolution table (`stored` = non-empty `appUrl`; `q` = percent-encoded title):

| Service | iOS / visionOS candidates → fallback | tvOS candidates → fallback | macOS candidates → fallback |
|---|---|---|---|
| netflix | `nflx://www.netflix.com{path}` of stored; stored https → `.web(https://www.netflix.com/search?q=)`; no stored: `nflx://www.netflix.com/search?q=` → `.web(search)` | same candidates → `.searchInApp(nflx://…/search?q=)`, else `.appStore` | stored https → `.web(search)` |
| disney (disneyplus.com, hulu.com) | stored https (universal link; Hulu opens Hulu app if installed, else Disney+) → `.web(https://www.disneyplus.com/search/q)` | same → `.searchInApp(https://www.disneyplus.com/search/q)` | same → `.web` |
| max (play.hbomax.com, play.max.com, max.com, hbomax.com, hbo.max.com) | stored https → `.web(https://play.hbomax.com/search?q=)` | same → `.searchInApp(https://play.hbomax.com/search?q=)` | same → `.web` |
| peacock | stored https (deeplinkData preserved byte-for-byte), `peacocktv://search?query=q` → `.web(https://www.peacocktv.com/search)` | stored, `peacocktv://search?query=q` → `.appStore` | stored → `.web(https://www.peacocktv.com/search)` |
| paramount | stored https → `.web(https://www.paramountplus.com/search/)` | `https://link.us.paramountplus.com/` only; `opensShowDirectly = false`, label "Open Paramount+" | stored → `.web(https://www.paramountplus.com/search/)` |
| prime (amazon.com, primevideo.com, watch.amazon.com, aiv://) | `aiv://` stored pass-through; `amazon.com/dp/{ASIN}` or `/gp/video/detail/{ASIN}` → `aiv://aiv/detail/{ASIN}`; `primevideo.com/detail/{id}` → `aiv://aiv/detail/{id}`; then stored https → `.web(https://www.primevideo.com/search/ref=atv_nb_sr?phrase=q)` | same custom-scheme candidates; `aiv://aiv/home` → `.appStore` | `aiv://aiv/detail?gti={gti}` → `https://www.primevideo.com/detail/{gti}`; `aiv://aiv/detail/{id}` → `https://www.primevideo.com/detail/{id}`; stored https → `.web(search)` |
| appletv | stored https (TV app) → `.web(https://tv.apple.com/us/search?term=q)` | same → `.searchInApp(https://tv.apple.com/us/search/q)` | stored https; opened via `com.apple.TV` when `useTVAppForAppleTV` else browser → `.web(search)` |
| starz | stored https → `.web(https://www.starz.com/us/en/search?q=)` | same → `.searchInApp(https://www.starz.com/us/en/search?q=)` | same → `.web` |
| recommendations / unknown | stored https if any → `.none`; else `plan == nil` (Open button hidden; trailer is primary) | same | same |
| trailer | `youtube://www.youtube.com/watch?v={id}` → `.web(watchURL)`; inline embed via `TrailerLink.embedURL` | `youtube://watch/{id}` → `.appStore(YouTube)` | `.web(watchURL)` (inline embed available) |

---

### 3.10 Design tokens (`Design/`)

Colors are asset-catalog colorsets in `Resources/Colors.xcassets` generated by `Scripts/gen_colors.py` from
`app/globals.css` and `app/types.ts` (OKLCH → sRGB; `OKLCHTests` pin the values). Names are `wt.<token>`.

| Token (`WTColor.`) | Dark | Light | Use |
|---|---|---|---|
| `background` | #0A0A0A | #FFFFFF | canvas (iOS/macOS/tvOS). **Never applied on visionOS.** |
| `card` | #171717 | #FFFFFF (+ `border` hairline) | card bodies, sheets, tray cards, user bubble on tvOS |
| `muted` | #262626 | #F5F5F5 | placeholders, code boxes, user bubble, chips fill |
| `border` | white 10 % | black 10 % | hairlines |
| `brand` | #D97757 | #C2603F | Clawd orange (matches the icon; deeper in light mode for contrast). AccentColor asset; links, selection, send button, Who's Watching ring. Sparing. |
| `star` | #FACC15 | #CA8A04 | starred |
| `newBadge` / `newBadgeText` | #EAB308 / #000000 | same | "New" pill (web parity) |
| `positive` | #22C55E | #16A34A | Up Next stamp, completed tool state |
| `negative` | #EF4444 | #DC2626 | Not Interested stamp, errors |
| `info` | #3B82F6 | #2563EB | Seen It |
| `service(.netflix)` | #FB2C36 | | service dot/label (web red-500 OKLCH) |
| `service(.max)`, `service(.disney)` | #2B7FFF | | |
| `service(.peacock)` | #FDC700 | #B45309 (text variant) | yellow needs a dark text variant in light mode |
| `service(.paramount)` | #51A2FF | | |
| `service(.appletv)` | #D4D4D4 | #525252 | |
| `service(.prime)` | #00D3F2 | #0E7490 | |
| `service(.starz)` | #B98CEA | | added 2026-09-02 (Tip Toe); `SERVICE_META.starz` in `app/types.ts` |
| `service(.recommendations)` | #57CB60 | #15803D | |
| `service(.unknown)` | `.secondary` | | |

Text: `.primary`, `.secondary`, `.tertiary` only (no `foreground`/`mutedForeground` tokens — D7). Service pills with white
text on brand fill exist **only** inside artwork overlays forced `.environment(\.colorScheme, .dark)`; elsewhere service =
`ServiceDot` (8 pt) + name in `.secondary`.

```swift
public enum WTSpacing { xxs 2, xs 4, sm 8, md 12, lg 16, xl 20, xxl 24, xxxl 32; static var gridGutter: CGFloat { #if os(tvOS) 48 #elseif os(macOS) 16 #else 12 #endif } }
public enum WTRadius { card 12 (tvOS 16), thumb 6, bubble 18, input 22, button 12, hero 16 (tvOS 20), row 14; all .continuous; use ConcentricRectangle inside glass/sheet containers }
public enum WTMotion {
    static let press = Animation.snappy(duration: 0.2); layout = .spring(duration: 0.45, bounce: 0.2); settle = .spring(duration: 0.45, bounce: 0.35)
    static let swipeCommit = .spring(duration: 0.35, bounce: 0.2); swipeCancel = .interactiveSpring(response: 0.3, dampingFraction: 0.75)   // unused since the swipe deck was removed (2026-09-01); kept for now
    static let fade = .easeOut(duration: 0.2); hover = .snappy(duration: 0.18); reflow = .smooth(duration: 0.25)
    static func resolved(_ a: Animation, reduceMotion: Bool) -> Animation?   // reduceMotion → .easeInOut(0.18) (or nil for translations)
}
public enum WTFont { cardTitle .subheadline.weight(.semibold) (tvOS .callout.semibold), meta .caption, sectionHeader .headline, eyebrow .caption.weight(.semibold) uppercase tracking 0.5; counts .monospacedDigit() + .rounded }
```

`PlatformCompat.swift` (every shared use of these APIs goes through the wrapper; verified availability matrix):

```swift
public extension View {
    func wtGlass(_ glass: GlassStyle = .regular, in shape: some InsettableShape = Capsule()) -> some View   // visionOS: glassBackgroundEffect(in:); others: glassEffect(_, in:)
    func wtGlassButtonStyle(prominent: Bool = false) -> some View   // visionOS: .bordered/.borderedProminent; others: .glass/.glassProminent
    func wtZoomSource(id: some Hashable, in ns: Namespace.ID) -> some View          // macOS: identity
    func wtZoomTransition(sourceID: some Hashable, in ns: Namespace.ID) -> some View // macOS: identity (system push)
    func wtSoftEdge(_ edge: VerticalEdge) -> some View       // scrollEdgeEffectStyle(.soft, for:) except visionOS
    func wtSubtitle(_ text: Text) -> some View                // navigationSubtitle except visionOS/tvOS (identity)
    func wtWindowCanvas() -> some View                        // macOS: containerBackground(WTColor.background, for: .window); iOS/tvOS: background(WTColor.background); visionOS: identity
    func wtLinkPointer() -> some View                         // macOS: pointerStyle(.link); others identity
    func wtDismissesKeyboardInteractively() -> some View      // scrollDismissesKeyboard(.interactively) except visionOS/tvOS/macOS
    func wtTextSelectable() -> some View                      // textSelection(.enabled) except tvOS
}
```

### 3.11 Shared views (`Views/`, compile on all four platforms)

`ServiceDot(service)`, `ServiceLabel(show)` (dot + name, `.secondary`), `NewEpisodesBadge()`, `StarBadge(isStarred:, isUpdating:, action:)`
(rendered only for star-eligible shows; `Request { star, unstar }`),
`StatusLabel(status)`, `RatingPill(percent)`, `ShowActionsMenu(subject, store:, whatsNew:, style:, hooks:, extra:)` (the one show
menu on every screen and platform: links (hooks) / Star (`ShowStore.star` moves ineligible shows to Up Next) / Move to (`actionMenuOrder`) /
Watcher / extra / Remove (hook); `ShowActionSubject` is a list row or a What's New tile; `.flat` style for dialogs),
`EmptyState(kind:)` (`Kind { nothingWatching, nothingQueued, nothingToWatch, nothingDone, noSearchResults(String), noFilterMatches, error(message:) }`; copy table in UI-SPEC §11), `PlaceholderCard()`, `ShowArtwork`, `FreshnessText(store:)` (uses
`Text(date, format: .relative(presentation: .named))` inside `TimelineView(.periodic(by: 60))`, "Just now" < 60 s),
`WatcherPicker(selection:)`, `SceneActivityReporter(store:)`
modifier (wires `scenePhase` per window to D13). `import Accessibility` wherever `AccessibilityNotification.Announcement` is used.

---

## 4. Concurrency rules (Swift 6 strict)

1. Kit: no default actor isolation. `@MainActor` explicitly on `ShowStore`, `ChatSession`, `AppSettings`, `NetworkMonitor`,
   `DeepLinkOpener`, all views. Actors: `ImageLoader`, `SnapshotCache`, `ChatStorage`. App targets set
   `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
2. Every model is a `Sendable` value type. `WatchTonightAPI`, `ChatClient` are `Sendable` structs holding `URLSession` + `URL`.
   Stores receive plain values (`baseURL`) or `any WatchTonightAPIClient`, never the settings object on a background task.
3. No `static let` of non-Sendable classes (`ISO8601DateFormatter`, `NSCache` wrappers). Use `Date.FormatStyle`,
   `Date.ISO8601FormatStyle`, `Date.RelativeFormatStyle`. `ImageMemoryCache` is `@unchecked Sendable` with an internal lock.
4. Key paths passed into `@Sendable` closures are typed `KeyPath<Show, Double?> & Sendable`.
5. `static var` platform constants are computed getters (`WTSpacing.gridGutter`, `DeepLinkPlatform.current`).
6. Long-lived tasks (`pollTask`, `streamTask`) are `Task<Void, Never>` in `@ObservationIgnored` properties, created inside
   `@MainActor` methods; never `Task.detached`. `AsyncThrowingStream.onTermination` cancels producers.
7. No `@AppStorage`, `ObservableObject`, `@Published` anywhere. `@SceneStorage` only for per-window UI state.
8. AppKit/UIKit touch points (`NSApp.dockTile`, `NSWorkspace`, `UIApplication.canOpenURL`) live in `@MainActor` helpers.
9. Tests: Swift Testing, `@MainActor @Test` for store tests with `MockAPI` actor + `ManualClock`; temp directories per test.

---

## 5. Refresh & persistence policy (summary)

| Trigger | Behaviour |
|---|---|
| Cold start | `SnapshotCache.load` → render instantly (`isShowingCachedSnapshot`), then `refresh(.launch)`. No cache → placeholders. |
| Scene active | `sceneDidBecomeActive(id)`; refresh if ≥ 15 s since last success; start 60 s poll when first scene becomes active. |
| Scene resign | `sceneDidResignActive(id)`; poll stops when no scene is active. |
| After mutation | Reconcile refresh when the show's pending count returns to 0 (D12). |
| Timer | every `AppSettings.refreshInterval` (default 60 s) while active and online; only `.manual` shows spinners. |
| Manual | pull-to-refresh / ⌘R / tvOS footer button / Settings "Refresh now". |
| Reconnect | `NetworkMonitor` online edge → `refresh(.reconnected)`. |
| Persistence | Snapshot saved after every successful `/shows` (atomic, JSON, keyed by baseURL). Chat JSON per `storageKey`. Image disk cache via URLCache. Settings in UserDefaults. |
| Offline | `lastError(kind: .offline)` persistent status; mutations still apply optimistically and POST when online (queued in `pendingPatches`, coalesced per `{id, field}`: later patch replaces earlier). |

---

## 6. Chat protocol & parser design

`ChatClient.stream`: POST JSON with `Accept: text/event-stream`; non-2xx → `ChatError.http`; wrong content-type →
`.notEventStream`; read `bytes.lines`, feed `SSEParser`, decode with `UIMessageChunkDecoder`, yield chunks; finish on
`[DONE]` or EOF. `ChatSession.send`: append user message → persist → create `UIMessageReducer(messageID: UUID)` and an
assistant placeholder → for each chunk apply and publish `messages[last] = reducer.message` → `finished` → persist,
`hasUnreadReply = !isPresented`; `failed(errorText)` → status `.error(text)`, assistant message keeps any partial text and
gets an error marker; `aborted` → idle. A `start(messageId:)` renames the assistant message. Mutating tool
`output-available` → `store.refresh(.afterMutation)`. History sent to the server = prior messages with only non-empty
text parts and tool parts in `outputAvailable/outputError` (avoids `convertToModelMessages` failures on partial tools).

---

## 7. Backend changes (foundation; commit together with the Apple work and `npx convex deploy`)

### 7.1 `convex/http.ts`

```ts
function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...corsHeaders },
  });
}

// GET /service-meta — last scrape time + status per streaming service (advisory; see ARCHITECTURE D5).
http.route({
  path: "/service-meta",
  method: "GET",
  handler: httpAction(async (ctx) => {
    const meta = await ctx.runQuery(api.shows.listServiceMeta);
    return jsonResponse(meta); // [{ _id, _creationTime, service, lastScraped (ISO-8601 string), status: "success"|"error", error? }]
  }),
});

// POST /update-shows — surface validation errors (ineligible star, duplicate rows) as JSON instead of an opaque 500.
// POST /delete-show {title, service} — same 409 `{ok:false,error}` contract (`api.shows.removeShow`).
http.route({
  path: "/update-shows",
  method: "POST",
  handler: httpAction(async (ctx, req) => {
    const body = await req.json();
    try {
      await ctx.runMutation(api.shows.patchShows, { patches: body.patches });
      return jsonResponse({ ok: true });
    } catch (e) {
      const message = e instanceof Error ? e.message : String(e);
      return jsonResponse({ ok: false, error: message.replace(/^\[Request ID: [^\]]+\] Server Error\s*/i, "") || "Couldn't save change" }, 409);
    }
  }),
});
```

### 7.2 `convex/shows.ts` (`patchShows`)

Add `id: v.optional(v.id("shows"))` to the patch validator and resolve the target as:

```ts
const targets = patch.id
  ? [await ctx.db.get(patch.id)].filter(Boolean)
  : await ctx.db.query("shows").withIndex("by_title_and_service", (q) => q.eq("title", patch.title).eq("service", patch.service)).collect();
for (const show of targets) { /* existing update logic, unchanged */ }
```

Use `throw new ConvexError(...)` for validation failures so `e.data` carries the text in prod (http.ts reads
`e instanceof ConvexError ? e.data : e.message`). The per-watcher star cap (`assertCanStar`) was removed 2026-09-02.

### 7.3 `app/api/chat/route.ts`

Replace `anthropic("claude-sonnet-4-20250514")` with the model the agent route already uses (`claude-sonnet-4-6`) — the
current id streams an `error` chunk in production (D18).

### 7.4 Follow-ups (not v1 app scope, recorded)

`service_meta` has no writer since March; add a `POST /service-meta` route or have `check-streaming` call an upsert
mutation. `listAll` uses `.take(500)`; table has 423 rows — raise or paginate before it silently truncates.

---

## 8. Test list (Swift Testing)

Decoding: live fixture decodes; stray `next` service → `.unknown("next")` with displayName "Next"; status absent →
`.watching`; unknown status/watcher excluded + counted; lenient array skips one malformed row; round-trip preserves raw
values; `ServiceMetaRecord` parses both ISO forms; `ShowPatch.status(.completed, for: starredShow)` encodes `isStarred:false`
and `id`; wrapper `{"patches":[...]}` with sorted keys.

Sorting: watching order (starred → starredAt desc → lastProgressAt desc → created desc → title); `byRecent` nil handling;
waiting-next-episode dated asc / undated last / undated tie statusChangedAt desc; upNext; waitingForNextSeason; done and
recommended oldest first; `detailSequence` concatenations (`continueWatching` / `queued`); `sections(for:)` / `count(for:)`; recommended rows list under Next.

Star & moves: no cap — only `isStarEligible` gates starring (store test: third star for one watcher succeeds, completed
row is refused); `withStatus` clears star and bumps `statusChangedAt` to injected now; `withWatcher(.together)` → nil;
`withStarred`. Delete: row removed + `deleteShow` called, restored on failure with the server message, refused offline.

Store (`MockAPI` actor): optimistic → failure → rollback + `.mutation` error + reconcile; success → reconcile refresh;
pending blocks double taps; stale fetch discarded mid-mutation; two scenes — one resigns, poll continues; `/service-meta`
404 → still succeeds, meta unusable; meta older than 7 days → `serviceMetaIsUsable == false`; snapshot rendered before
network; watcher change recomputes `lists`; offline queue coalesces per field; `{error}` body surfaced.

Search: `filtered(query:)` matches title/service/progress/status case- and diacritic-insensitively; service chip filter.

SSE/chat: parser block rules; every chunk type decodes (incl. `messageMetadata` on start/finish); reducer replays
`sse-agent-ok.txt` (text "OK", finished "stop"), `sse-chat-error.txt` (failed "model: …"), `sse-tools.txt` (input deltas →
input-available → output-available), `sse-sources.txt`; abort; `UIMessage` Codable round-trip to AI-SDK shapes
(`tool-web_search`, `dynamic-tool`, `source-url`); history sanitizer; `ChatRequest` body shape; `ChatTarget.storageKey`
stability; `ToolDisplay` maps `webSearch` and `web_search`.

Markdown: headings, bullet/ordered lists, nested list depth, fenced code, blockquote, inline bold/link survive per block,
table falls back to raw text, partial (streaming) input never throws.

Images/links/theme: sanitizer (flixster absoluteString equality, "" → nil, whitespace, `javascript:` → nil, `not a url` →
nil via host gate); `DeepLinkResolver` table-driven × 4 platforms incl. gti pass-through/conversion, `/dp/ASIN`,
peacock deeplinkData byte-for-byte, paramount tvOS, no-appUrl fallbacks, `opensShowDirectly`; `TrailerLink` ids
(`watch?v=`, `youtu.be`, `/shorts/`, `/embed/`); `AppRoute` parse/print; OKLCH converter pins (#0A0A0A, #171717, #262626,
#A1A1A1, #FAFAFA, netflix #FB2C36 ±3); `NextEpisodeFormatter` (Today/Tomorrow/weekday/date/year rule).

---

## 9. Build & verify commands (`apple/Scripts/verify.sh`)

```bash
cd /path/to/watch-tonight/apple
xcodegen generate                                                   # regenerates project, Info.plists, entitlements
python3 Scripts/gen_colors.py                                      # Kit Colors.xcassets from web CSS
python3 Scripts/make_icons.py                                      # multiplatform icons (add --tvos to regenerate TV brandassets)

# Kit tests (fast path)
( cd Packages/WatchTonightKit && swift test )
# Kit tests via xcodebuild (scheme WatchTonightKitTests)
xcodebuild test -project WatchTonight.xcodeproj -scheme WatchTonightKitTests -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd -quiet
# Kit type-check for every SDK (catches compat regressions)
for sdk in macosx iphoneos appletvos xros; do xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonightKitTests -sdk $sdk -derivedDataPath build/dd-kit-$sdk CODE_SIGNING_ALLOWED=NO 'EXCLUDED_SOURCE_FILE_NAMES=*.xcassets *.icon' -quiet; done

# macOS (full build + run)
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonight -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd -quiet
OUT="$HOME/Library/Containers/com.example.WatchTonight/Data/tmp"; mkdir -p "$OUT"
open -n -W build/dd/Build/Products/Debug/WatchTonight.app --args --wt-screenshot "$OUT/watching" --wt-tab watching   # DebugScreenshot hook (ImageRenderer + layer render, flip the layer PNG)
# iOS DEBUG launch args: --wt-tab <home|watching|next|done|chat|search> [--wt-list <continueWatching|upNext>] (pushes a Home list) [--wt-show <title>]

# iOS — COMPILE ONLY (iOS platform not installed; actool cannot compile catalogs for iphoneos/iphonesimulator)
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonight -sdk iphonesimulator -derivedDataPath build/dd-ios CODE_SIGNING_ALLOWED=NO 'EXCLUDED_SOURCE_FILE_NAMES=*.xcassets *.icon' -quiet
# visionOS — COMPILE ONLY
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonight -sdk xrsimulator -derivedDataPath build/dd-xr CODE_SIGNING_ALLOWED=NO 'EXCLUDED_SOURCE_FILE_NAMES=*.xcassets *.icon' -quiet
# Fast single-file checks
xcrun swiftc -typecheck -target arm64-apple-ios26.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -swift-version 6 -strict-concurrency=complete <files>

# tvOS Simulator (build + run + screenshot)
xcodebuild build -project WatchTonight.xcodeproj -scheme WatchTonightTV -destination 'generic/platform=tvOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet
UDID=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print(next(x["udid"] for k,v in d.items() if "tvOS" in k for x in v if "Apple TV 4K (3rd generation)" == x["name"]))')
xcrun simctl boot $UDID; xcrun simctl bootstatus $UDID -b
xcrun simctl install $UDID build/dd/Build/Products/Debug-appletvsimulator/WatchTonight.app
xcrun simctl launch $UDID com.example.WatchTonight -WTScreenshotTab watching
sleep 4; xcrun simctl io $UDID screenshot /tmp/tv-watching.png
```

Never launch the macOS binary directly (no window); always `open -n -W --args`. `screencapture` needs a one-time Screen
Recording grant; the `--wt-screenshot` hook avoids it.

---

## 10. Icons (`Scripts/make_icons.py`, Pillow 11)

Art: "Clawd on a CRT" (chosen 2026-09-02). Terracotta field, vertical gradient `#E08262` → `#C96648`; a black (`#1B181A`)
retro TV set — rabbit-ear antennas, two knobs and four speaker slats on the right, two feet — with a cream (`#F3ECE0`)
screen; Clawd, the Claude Code mascot, in `#D97757` centred on the screen with eyes in the set's black. Geometry is
expressed as fractions of the shorter side and centred, so the one drawing serves the square icons and the tvOS 5:3 and
Top Shelf banners. Full-bleed square sources: no rounded corners, no baked shadow (the OS masks and adds glass). Drawn at
2× and downsampled. The web favicon / apple-touch icon (`lib/icon-art.tsx`, used by `app/icon.tsx` and
`app/apple-icon.tsx`) is the same drawing as an inline SVG on a 1024 canvas — keep the two in sync.

Outputs:
- `WatchTonight/Resources/AppIcon.icon/` — Icon Composer bundle: `icon.json` + `Assets/clawd.svg`, `Assets/set.svg` (vector,
  from the same geometry) and `Assets/back.png` (field) as three groups; shadow + specular on the set and Clawd.
  Verified rules (macOS 26, via the DEBUG About screenshot): `groups` are ordered **front → back** (first group on top);
  every layer is Liquid Glass and translucent unless `"translucency": {"enabled": false}`, which the bundle sets on all
  three; `"glass": false` makes a layer disappear entirely — never use it.
- `WatchTonight/Resources/Assets.xcassets/AppIcon.appiconset/` — fallback: `ios-1024.png` (universal ios) + mac 16/32/128/256/512 @1x/2x.
- `WatchTonight/Resources/Assets.xcassets/AppIcon.solidimagestack/` — visionOS Back/Middle/Front layers (field / set / Clawd), vision idiom 2x 1024.
- `AccentColor.colorset` (`#D97757`, Clawd orange) in both app catalogs.
- `--tvos`: regenerates `WatchTonightTV/Assets.xcassets/AppIcon.brandassets` layers 400×240/800×480, `app_icon_large.png`
  1280×768, Top Shelf 1920×720/3840×1440, Top Shelf Wide 2320×720/4640×1440. Default run leaves the committed tvOS assets untouched.

If the macOS build's actool rejects the `.icon` bundle, remove the folder reference from `targets/WatchTonight.yml`; the
appiconset remains as the icon.

---

## 11. Coding conventions

- Small files (≤ ~200 lines), one primary type per file, file name == type name. Feature folders own their views; Kit owns
  every rule, parser, and network call. Never copy Kit logic into a target.
- Feature code (`WatchTonight/Features/**`) compiles for iOS, macOS, and visionOS: use `wt*` compat modifiers; `#if os(...)`
  only at file scope; platform-only APIs live in `Platform/<os>/`.
- Business rules come from `ShowLists`/`ShowSorting`/`ShowStore` only. Views never sort or filter shows themselves.
- Every `withAnimation` goes through `WTMotion.resolved(_:reduceMotion:)`. Every `symbolEffect` has `isActive: !reduceMotion`.
- Every interactive element: `accessibilityLabel` (and value/hint where state exists); composite cards/rows are one element
  with custom actions; decorative art `.accessibilityHidden(true)`.
- Strings are `LocalizedStringKey` literals; dates via `FormatStyle`; counts `.monospacedDigit()`.
- No toasts with timers for actionable errors (D10). No glass inside scrolling content (D8).
- Commit messages end with `Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>`; commit and push after completing
  work (repo policy). Workstreams never stage `apple/WatchTonight.xcodeproj` (D28).
- Before touching Convex code read `convex/_generated/ai/guidelines.md`.

---

## 12. Risks carried forward

- iOS/visionOS are compile-only here; runtime behaviour (accessory pill, zoom retargeting, Home trays, multi-window, inline YouTube) needs a device/runtime pass.
- Streaming apps change link handling without notice; the resolver is table-driven. Hulu on iOS and Peacock `deeplinkData` universal links are unverified.
- `.icon` bundle format is verified only through the macOS build; fallback appiconset is in place.
- `tabViewBottomAccessory` + `tabBarMinimizeBehavior` + sheets + Slide Over interplay is untested; fallback: show Chat as a fifth tab on compact.
- YouTube embeds can refuse (101/150); "Open in YouTube" is always offered.
- Unknown future server statuses are excluded from lists by design (`excludedUnknownCount` available for a footer hint).
