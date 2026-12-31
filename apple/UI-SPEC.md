# Watch Tonight — native Apple apps: UI SPEC

> 2026-12-29: What's New (the New tab, its pitch/tray views, `WhatsNewStore`, `DailyPitch`) and the services recap (`RecapStore`) were removed from every app. Sections below that describe them are history. The Watching hero now draws only from Alex's own lists and changes daily (`WatchingHeroSlide.slides`); Apple TV has a News tab instead of the News tile on New.

Companion to `apple/ARCHITECTURE.md` (decisions D1–D33, Kit API, tokens). This file is the per-platform UI contract:
iPhone, iPad, Mac, Apple TV, visionOS. Parity sources (the web version, retired 2026-12-31): `app/components/Dashboard.tsx`, `ShowCard.tsx`,
`ShowDetailPage.tsx`, `ShowCarousel.tsx`, `StatusPicker.tsx`, `AgentChat.tsx`, `ShowChat.tsx`, and the retired
`apple-tv/` app. Business rules are never re-derived in views — they come from `ShowLists`/`ShowStore`.

---

## 1. Principles

1. **Idiomatic per platform, one data layer.** Same Kit, same `Tab` declarations where the platform allows; platform
   differences live in `Platform/<os>/` hook files (ARCHITECTURE §1.1), not in `#if` inside view bodies.
2. **Content first; glass is chrome.** Near-black neutral canvas (web palette). Liquid Glass only on floating chrome
   (composer, transient notice, detail hero controls, tvOS action buttons). Never on cards, rows, bubbles, tool rows.
3. **Instant.** Cached snapshot renders before the first byte. Lists never spin when a cache exists. Optimistic mutations.
4. **Motion means something.** Springs for user-caused state; `.blurReplace` for swaps; zoom card→detail (not on Mac).
   Every animation has a Reduce Motion fallback via `WTMotion.resolved`.
5. **Every gesture has a non-gesture twin.** Tray cards → context menu + VoiceOver actions + the tray's full list; swipe
   actions → context menu; paging → chevrons + keys; focus → remote directions.
6. **Status lives in the title area, not in toasts.** Refresh/offline state is persistent text; only mutation failures
   use a transient capsule (never auto-dismissed under VoiceOver).

---

## 2. Information architecture (all platforms)

| Destination | systemImage | Content | Visibility |
|---|---|---|---|
| Search | `Tab(role: .search)` | `SearchScreen` | always (system placement: iPhone separated button, iPad/Mac sidebar field, tvOS leading tab) |
| Home | `house` | `HomeScreen`: "Continue Watching ›" + "Up Next ›" trays (§5) | compact width only (iPhone, Slide Over) — replaces Watching + Next there. No badge. |
| Watching | `play.circle` | watching grid + "Waiting for Next Episode" | regular width (iPad / Mac / visionOS) and tvOS |
| Next | `text.badge.plus` | up-next grid + "Waiting for Next Season" | regular width and tvOS |
| Done | `checkmark.circle` | compact rows: Completed / Abandoned / Not Interested | always |
| Chat | `bubble.left.and.bubble.right` | agent chat | iPhone compact: hidden (bottom accessory instead); else visible when `webAppURL != nil && chatEnabled`; not on tvOS (removed 2026-09-02) |
| Settings | — | Settings form | iOS sheet (gear on compact, sidebar bottom bar on regular); macOS `Settings` scene; tvOS button on the Profile screen (`fullScreenCover`) |
| Profile / Who's Watching (tvOS only) | watcher glyph | "Who's watching?" tiles + Settings button | tvOS trailing icon tab, accessibilityLabel "Who's watching, currently {Watcher}" |

`AppTab { search, home, watching, next, done, chat }`; `AppTab.primaryTabs(compact:)` = `[.home, .done]` on compact,
`[.watching, .next, .done]` on regular (Search first and Chat last are added by `RootTabView`). `AppTab.resolved(compact:)`
folds `.watching`/`.next` → `.home` on compact and `.home` → `.watching` on regular; every tab selection (menu, deep link,
routed show, size-class change) goes through it, so a window that shrinks to compact while on Watching, Next or Chat lands on
Home and one that grows while on Home lands on Watching. Keyboard ⌘1–⌘4 are fixed: Watching, Next, Done, Chat (iPad: ⌘1/⌘2
fold to Home on compact; ⌘4 disabled when Chat is hidden). Tab selection is `@SceneStorage("selectedTab")` per window.
There is no recommendations tab: `recommended` rows are reachable only from Search and the service screens
(`ShowStatus.recommended.listTab == .next`).

Per-tab `NavigationStack(path: [StackRoute])` (`DestinationStack`; `StackRoute { show(ShowRef), list(HomeList) }`),
`@SceneStorage` encodes the path as Data; `.navigationDestination(for: StackRoute.self)` → `ShowDetailView` (macOS push) or
`HomeListScreen` (Home tray full lists, every platform). Detail opens via `PlatformDetailPresentation(request:path:)` with
the list = `lists.detailSequence(for: tab)` (`.watching` → `continueWatching`, `.next` → `queued`, `.done` → completed +
abandoned + notInterested), a Home tray's order, or the search/service result order.

Deep links: `watchtonight://tab/{home|watching|next|done|chat|search}`, `watchtonight://show?id=&service=&title=`, universal
`https://tv.example.com/?tab={watching|next|done|chat}` and `/show/{service}/{title}` (AASA file is a web follow-up;
`home` and `search` are native-only and rejected as web `?tab=` values). A routed show opens on `AppTab(listTab:
status.listTab).resolved(compact:)`. macOS root has `.handlesExternalEvents(preferring: ["*"], allowing: ["*"])` so links
reuse the frontmost window.

---

## 3. Design tokens in use (see ARCHITECTURE §3.10 for values)

- Surfaces: `wt.background`, `wt.card`, `wt.muted`, hairline `wt.border`. visionOS: no canvas fill.
- Text: `.primary`, `.secondary`, `.tertiary` (never literal grays).
- Meaning colors: `wt.star` (yellow), `wt.newBadge` (yellow bg / black text "New"), `wt.positive` (Up Next), `wt.negative`
  (Not Interested, errors), `wt.info` (Seen It), `wt.brand` (#D97757 Clawd orange, #C2603F in light mode — accent, links, send button, selected profile ring).
- Service: `ServiceDot` 6–8 pt + name in `.secondary`. Brand-filled pill with white text only inside dark artwork overlays.
- Radii: card 12 (tvOS 16), thumb 6, bubble 18, input 22, hero 16 (tvOS 20), row 14; `.continuous`; `ConcentricRectangle` inside glass/sheets.
- Type: system text styles only (Dynamic Type). Card title `.subheadline.semibold` 2 lines `reservesSpace`; meta `.caption`;
  section header `.headline` secondary + count `.subheadline` tertiary monospaced; detail title `.title2.bold` compact /
  `.title.bold` regular / `.largeTitle.bold` Mac; eyebrows `.caption.semibold` uppercase tracking 0.5; chat `.body`; code
  `.callout.monospaced()`; tool JSON `.caption.monospaced()`. tvOS: `.callout.semibold` card title (2 lines), `.body` chat.
- Motion: `WTMotion.press/layout/settle/fade/hover/reflow` (`swipeCommit`/`swipeCancel` remain in the Kit but are unused since the deck was retired); counts `.contentTransition(.numericText())`;
  glyph swaps `.contentTransition(.symbolEffect(.replace))`; list identity changes `.animation(WTMotion.layout, value: ids)`.

---

## 4. Shared component inventory (app target `Features/`, built on Kit atoms)

| Component | Owner | Notes |
|---|---|---|
| `RootTabView` | ios-shell | `TabView(selection:)` + `Tab`/`TabSection`, `.tabViewStyle(.sidebarAdaptable)`, `.tabViewCustomization($customization)` (`@SceneStorage`-free; `@AppStorage`-free → stored via `AppSettings.sidebarCustomization` Data), every Tab has `.customizationID("wt.tab.<id>")`, primary tabs `.customizationBehavior(.disabled, for: .sidebar, .tabBar)`; services `TabSection("Services")` `.tabPlacement(.sidebarOnly)` → `ServiceScreen`; `.tabViewSidebarHeader { WatcherSidebarCard }`, `.tabViewSidebarBottomBar { Settings · About }` (regular/Mac); wrapped by `PlatformTabViewChrome` |
| `DestinationStack(selection:)` | ios-shell | `NavigationStack(path: [StackRoute])`, `.navigationDestination(for: StackRoute.self)` (`.show` → `ShowDetailView` on macOS push; `.list` → `HomeListScreen`), `PlatformDetailPresentation`, DEBUG `--wt-list`, `.onExitCommand` precedence: popover/menu → search field (clear+blur) → pop |
| `ShowGridView(shows:, namespace:, onSelect:)` | ios-shell | `LazyVGrid` inside a plain `VStack` in the screen's `ScrollView` (no nested lazy stacks); `.adaptive(minimum: 136, maximum: 220)` compact / `(184, 264)` regular / Mac `cardMin` 176/216/272 by `AppSettings.cardSize`; accessibility sizes → single-column `ShowRowView` list; `.modifier(PlatformGridBehavior(...))` |
| `ShowCardView(show:, context:)` | ios-shell | **ZStack**: `Button` (artwork + caption) with `CardButtonStyle` (scale 0.97 + brightness −0.05, `WTMotion.press`) and `.contextMenu(menuItems:preview:)`; `StarBadge` and `StatusMenuButton` as `.overlay(alignment:)` siblings **outside** the button label, 44 pt hit areas; `.wtZoomSource(id:in:)`; `.modifier(PlatformCardChrome())` |
| `ShowRowView` | ios-shell | 96×54 thumb, title 2 lines, `ServiceLabel · progress`, trailing `StatusLabel` or menu; used in Search/Browse and accessibility grids |
| `DoneRow` | ios-shell | 64×36 thumb r6 · title `.body` · "{Service} · {progress}" `.caption` · `StatusMenuButton`; min height 56 |
| `SectionHeader(title:, systemImage:, count:)` | ios-shell | `Label` `.headline` secondary + count; `.accessibilityAddTraits(.isHeader)`; `Divider` above when not first. Symbols replace web emoji: hourglass, clock, checkmark.circle, hand.wave, nosign |
| `StatusMenuButton` | ios-shell | `Menu { ShowContextMenu(show:) } label: { ellipsis.circle }`: the same show menu as a long press; `onRemove` overrides Remove (detail confirms and dismisses) |
| `TabSubtitle` / `FreshnessText` | ios-shell / Kit | `ToolbarItem(placement: .largeSubtitle)` (iOS) / `navigationSubtitle` (Mac) text: "Updated 2h ago" · "Updating…" (manual only) · "Offline · cached 2h ago" · "Couldn't refresh · Retry" (tappable). `.contentTransition(.numericText())` |
| `TransientNotice` | ios-shell (Features/Shared) | bottom glass capsule (`wtGlass`) above tab bar/accessory: icon + text + optional action button (Retry) + Dismiss; dismiss after 8 s, **never while VoiceOver is on**; posts `AccessibilityNotification.Announcement`; one at a time (latest wins) |
| `ShowPagerView`, `ShowDetailView`, `DetailHero`, `DetailMetaRow`, `TrailerPlayerView` | ios-shell | §6 |
| `HomeScreen`, `PlaceholderTrays`, `ShowTray`, `ShowTrayHeader`, `TrayCardView`, `HomeListScreen` | ios-shell (`Features/Home/`) | §5 |
| `SettingsScreen`, `ConnectionTestRow`, `AboutScreen` | swipe-and-settings | §10 |
| `AgentChatScreen`, `ShowChatSection`, `ChatThreadView`, `ChatMessageView`, `MarkdownText`, `ShimmerText`, `ToolCallRow`, `SourcesDisclosure`, `SuggestionChips`, `ChatInputBar`, `ChatAccessoryPill`, `JumpToLatestPill`, `ChatStore` | chat-ui | §7 |

### 4.1 `ShowCardView` detail

- Artwork: `ShowArtwork(show:, maxPixelSize: 2 × width, cornerRadius: 12)`; fixed 16:9 frame (no layout shift); placeholder
  `wt.muted` + `tv` symbol (also for the 29 empty-thumbnail rows). Top-right `NewEpisodesBadge` ("New", 8 pt inset). Top-left
  `StarBadge` when star-eligible: 28 pt circle `black.opacity(0.45)`, `star`/`star.fill` (`wt.star` when starred, white 75 %
  otherwise); no star cap (removed 2026-09-02) — eligibility is `Show.isStarEligible` only; in-flight → `.symbolEffect(.pulse)`,
  disabled.
- Caption (8/4/8): title 2 lines `reservesSpace`; `HStack(6) { ServiceDot; Text(meta) }` `.caption` secondary where
  `meta = cardCaption ?? service.displayName` (`cardCaption` = `nextEpisodeSummary` → `ratingsSummary` "🍅 92% · MC 78" for queued
  statuses (`ShowStatus.isQueued`: Up Next / Waiting for Next Season / Recommended) → `displayProgress`); trailing `StatusMenuButton`.
- Context menu (preview = artwork 320 wide + title overlay): the **shared show menu** (2026-11-22, Kit `ShowActionsMenu` via
  `ShowContextMenu`; every long press, context menu, ••• button and tvOS action dialog on every screen renders it, What's New tiles
  included): Open in {Service} (if plan) · Watch Trailer (if trailer) ·
  Details & Chat · ― · Star / Unstar (always offered; "Star in Up Next" moves a show that can't hold a star to Up Next first) · ― ·
  Move to ▸ (`actionMenuOrder`, current checked; "Add to ▸" for a tile not on a list, which adds it) · Watcher ▸ (current checked) ·
  ― · Share (`ShareLink`) · Copy Title · ― · Remove from Watch Tonight… (destructive, confirmed by the tab's `DestinationStack`).
- Accessibility: one element (`children: .ignore`), label "{title}, {service}{, progress/next}{, New episodes}{, Starred}",
  trait `.isButton`, hint "Opens details", custom actions: Star/Unstar, Mark {status} ×6, Assign to {watcher} ×2, Open in
  {Service}, Watch trailer. Overlay buttons `accessibilityHidden`.
- Haptics: star `.impact(flexibility: .soft)`; status/watcher `.selection`; failure `.error`.

---

## 5. Home (iPhone) — `HomeScreen` (ios-shell-and-lists, `Features/Home/`)

Compact width only (`AppTab.primaryTabs(compact: true)` = Home · Done). Regular width (iPad / Mac / visionOS) and tvOS keep
the Watching / Next grids of §6.1 — the tray layout is iPhone-first by design; other platforms follow later. Data: Kit
`lists.continueWatching` (= `watching + waitingForNextEpisode`), `lists.upNext` and `lists.waitingForNextSeason`, never
re-derived. `HomeList { continueWatching, upNext, waitingForNextSeason }` (`Features/Root/StackRoute.swift`) carries `title`
("Continue Watching" / "Up Next" / "Waiting for Next Season"), `listTab` (`.watching` / `.next` / `.next` — the detail sequence),
`primaryStatus` (`.watching` / `.upNext` / `.waitingForNextSeason`), `emptyKind` (`.nothingWatching` / `.nothingQueued` /
`.nothingQueued`) and `shows(in:)`.

**Screen**: vertical `ScrollView { VStack(alignment: .leading, spacing: 0) { hero pager?; trays…; FooterStatus } }` (footer
inset `lg` horizontally), `.ignoresSafeArea(.container, edges: .top)` with `width` / `topInset` read through `onGeometryChange`,
`.refreshable { await store.refresh(.manual) }`; toolbar `PlatformToolbarItems(context: ToolbarContext(tab: .home))` (gear ·
watcher menu, §6.1). **With a hero** (`lists.heroShows` non-empty and `store.shows` non-empty) the navigation bar has
no title/subtitle, `.toolbarBackgroundVisibility(.hidden)` and `.scrollEdgeEffectHidden(true, for: .top)` so the glass buttons
float over crisp artwork (Apple TV app style). **Without one** (placeholders, initial error, nothing starred) the
content is padded down by `topInset + WTSpacing.sm`, the title is "Home" `.inline` (`LibraryTitleMode(inline: true)`) with
subtitle = watcher display name (`wtSubtitle`; empty until `phase.isLoaded`) and the top edge is `wtSoftEdge(.top)`.

**Hero pager** (`HomeHeroPager(shows:sequence:width:topInset:)`, §5.1): `shows = lists.heroShows` — every starred show across
Continue Watching and Up Next in tray order (`(continueWatching + queued).filter(effectiveIsStarred)`; starred rows already lead
each bucket, newest star first; empty when nothing is starred); `sequence = heroShows` so the detail pager steps through the
featured shows; they also stay in their trays. Horizontal `ScrollView { LazyHStack(spacing: 0) }`
`.scrollTargetLayout()`, `.scrollTargetBehavior(.paging)`, indicators hidden, `.scrollPosition(id:)` tracking the current
show id; each slide `.containerRelativeFrame(.horizontal)`. Height `min(width × 0.72, 360) + topInset` — short enough that
Continue Watching and the top half of Up Next stay above the fold on an iPhone. Page dots (6 pt circles, white / white 35 %,
`xs + 1` apart, `sm` from the bottom, only with 2+ slides, hit-testing off) overlay the bottom; VoiceOver reads them as
"Featured {n} of {count}". `WTSpacing.md` below the pager.

**Hero slide** (`HomeHero(show:sequence:height:reservesDotRow:)`): `ZStack(alignment: .bottom)`: `RemoteImage(maxPixelSize:
1600, .fill)` clipped (a tall crop of the 16:9 art, placeholder `ArtworkPlaceholder`) under a gradient (black 35 % → clear by
22 %, clear until 45 %, `WTColor.background` 85 % at 80 % → `background` at 100 %) so the art dissolves into the page; the
artwork is a `.plain` button → `openDetail(show, in: lists.heroShows)`. Centered overlay `VStack(spacing: sm)`
(horizontal `lg` padding; bottom `lg + xs` when `reservesDotRow`, else `md`): `NewEpisodesBadge` when `hasNewEpisodes`; title
`.title.bold` white, 2 lines, `minimumScaleFactor 0.7`, shadow; `HStack(5) { ServiceDot 7; "{Service} · {nextEpisodeSummary ??
displayProgress}" }` `.subheadline.medium` white 80 %; controls `HStack(md)`: white capsule `Label("Play {displayProgress}",
systemImage: "play.fill")` `.headline` black (label falls back to `plan.label` when the plan doesn't open the show directly or
there is no progress; hidden when `DeepLinkResolver.plan(for:)` is nil) → `DeepLinkLauncher.open` + `deepLinkFailureDialog`
(§7/§11), and `StarBadge(size: 40)` for star-eligible shows (pulses while pending, `.impact(flexibility: .soft)` haptic). Whole
slide: `.environment(\.colorScheme, .dark)`, `.contextMenu { ShowContextMenu(show:sequence:launcher:) }`. Accessibility:
artwork button label "Featured, {title}, {service}{, next-episode summary | progress spoken}{, New episodes}{, Starred}", hint
"Opens details", custom actions `ShowAccessibilityActions`; text is hidden, Play and Star are their own elements.

**Trays**: rendered in `HomeList.allCases` order (Continue Watching, Up Next, Waiting for Next Season) with `WTSpacing.xxl` below each;
an **empty tray is hidden** (no header). All empty → `EmptyState(.nothingToWatch)` (`minHeight 320`, horizontal `lg` padding, no action).
Phases: `.idle` / `.loadingInitial` with no shows → `PlaceholderTrays` (the first two headers without chevron over 3 `wt.card` r12
rounded rects at the card aspect, `.scrollDisabled(true)`, `.redacted(reason: .placeholder)`, `.accessibilityHidden(true)`);
`.failedInitial` with no shows → `EmptyState(.error(message:))` + Retry (manual refresh) + Open Settings (Settings sheet,
`.presentationSizing(.form)`); a cached snapshot always wins over placeholders/error. No sidebar, no badges.

**Tray** (`ShowTray(list:shows:)`): `VStack(alignment: .leading, spacing: md)`. Header = `NavigationLink(value:
StackRoute.list(list))` `.buttonStyle(.plain)` around `ShowTrayHeader(list:isLink: true)`: `HStack(.firstTextBaseline, xs)
{ Text(title) .title2.bold .primary; chevron.right .title3.semibold .tertiary; Spacer }`, horizontal `lg` padding,
`contentShape(Rectangle())`; accessibility label = title, hint "Shows the full list". Row = horizontal `ScrollView {
LazyHStack(alignment: .top, spacing: md) }` `.scrollTargetLayout()` with horizontal `lg` content padding,
`.scrollTargetBehavior(.viewAligned)`, `.scrollIndicators(.hidden)`, `.scrollClipDisabled()`; each card
`.containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: 12)` (2/5 of the scroll width → ≈ 2.5 cards in view, Apple TV
app style); identity changes `.animation(WTMotion.layout, value: ids)` via `WTMotion.resolved`. Card aspect
`ShowTray.cardAspect = 16 / 13.9` (16:9 artwork + caption strip).

**Card** (`TrayCardView(show:list:sequence:namespace:)`): `Button { openDetail(show, in: sequence) }` with `CardButtonStyle`
(scale 0.97 + brightness −0.05, `WTMotion.press`). Label = `VStack(spacing: 0)`: `ShowArtwork(maxPixelSize: 800, cornerRadius: 0)`
16:9 with `NewEpisodesBadge` top-**left** (`sm` inset); caption strip `VStack(.leading, xxs) { title .subheadline.semibold .primary
1 line; HStack(5) { ServiceDot 6; Text(meta) } WTFont.meta secondary 1 line }` (no status symbol, no kicker), padding horizontal
`md − 2`, vertical `sm`; container `WTColor.card` clipped to r12 `.continuous`. `meta = cardCaption ??
service.displayName` (same rule as §4.1: queued shows lead with critic scores). The only overlay is `StarBadge` top-right (`sm` inset, star-eligible only, pulses while pending), a sibling of
the button label (as `ShowCardView`, §4.1), `accessibilityHidden`; there is **no** inline `StatusMenuButton` — status/watcher
changes go through the context menu, VoiceOver actions or detail. `.contextMenu { ShowContextMenu(show:sequence:launcher:) }`
(same items as §4.1), `ZoomSource(id:namespace:)` (zoom into detail), `PlatformCardChrome`, `deepLinkFailureDialog`, star haptic
`.impact(flexibility: .soft)`. Accessibility: one element (`children: .ignore`), label "{title}, {service}, {status display name}
{, next-episode summary | progress spoken}{, New episodes}{, Starred}", trait `.isButton`, hint "Opens details", default action
opens, custom actions `ShowAccessibilityActions` (Star/Unstar, Mark {status}, Assign to {watcher}, Open in {Service}, Watch trailer).

**Full list** (`HomeListScreen(list:)`, pushed by the tray header through `navigationDestination(for: StackRoute.self)`): title =
list title `.inline`, subtitle "{n} shows"; `List` `.listStyle(.plain)` of `ShowRowView(show:, sequence: shows, showsStatus:
effectiveStatus != list.primaryStatus)` in tray order — the waiting rows carry a `StatusLabel` caption; row insets
`sm / lg / sm / md`, separators hidden, clear row background; `.refreshable`; empty → `EmptyState(list.emptyKind)` `minHeight 320`
(no action). Row tap → detail over the tray order. DEBUG `--wt-list <continueWatching|upNext|waitingForNextSeason>` pushes that list on the Home tab
≈ 0.5 s after launch (screenshots).

---

## 6. Library screens and detail (ios-shell-and-lists)

### 6.1 Watching / Next (regular width and tvOS; compact width shows Home, §5)
`ScrollView { VStack(spacing: 0) { ShowGridView(primary); if !secondary.isEmpty { SectionHeader; ShowGridView(secondary) }; FooterStatus } }`
`.refreshable { await store.refresh(.manual) }` `.wtSoftEdge(.top)`. Watching: primary `lists.watching`, secondary
`lists.waitingForNextEpisode` ("Waiting for Next Episode", `hourglass`); cards there show "Next: S2 E6 · Sep 12" and a
`calendar` pill on artwork when the date is within 7 days. Next: `lists.upNext` + `lists.waitingForNextSeason` ("Waiting for Next
Season", `clock`). Card tap → detail everywhere (tvOS Up Next tap → detail too; trailer is one step away). Empty states: §11.
Footer: `FreshnessText` line ("Shows changed 2h ago · Updated just now"; stale glyph `exclamationmark.triangle` + "Scrape data
may be out of date" when `isDataStale`) — tap → `ServiceStatusList` popover (only when `serviceMetaIsUsable`).

Title mode (`LibraryTitleMode`): iPhone `.large` (collapses), iPad/Mac `.inlineLarge`; Home and pushed lists `.inline`. Toolbar via `PlatformToolbarItems`:
- iPhone: leading `gear` (Settings sheet `.large`), trailing `WatcherMenu` (glyph only) after a `ToolbarSpacer`. No toolbar Refresh
  button (removed 2026-09-02) — manual refresh is pull-to-refresh, the watcher menu's Refresh row, or ⌘R on iPad.
- iPad regular: no gear (Settings in sidebar bottom bar and ⌘,); trailing `WatcherMenu` (glyph + name); subtitle shows freshness only.
- Mac: §8.
`WatcherMenu` = `Menu` with inline `Picker` of `Watcher.allCases` (radio) + divider + Refresh; change → `.selection` haptic, grids animate `WTMotion.reflow`.

### 6.2 Done
`List` `.listStyle(.insetGrouped)` (Mac `.inset(alternatesRowBackgrounds: true)`), `.scrollContentBackground(.hidden)`,
`.listRowBackground(WTColor.card)`, `.listSectionSpacing(WTSpacing.xxl)`; sections Completed (`checkmark.circle`), Abandoned
(`hand.wave`), Not Interested (`nosign`); rows `DoneRow`, oldest created first. Swipe actions are **uniform**: leading full-swipe
→ Watching (`play.circle`, `wt.positive`); trailing → Up Next (`text.badge.plus`, `wt.info`) + More (`ellipsis.circle`, opens
status menu). Context menu = the shared show menu (§4.1), star included. Tap → detail over `completed + abandoned + notInterested`.

### 6.3 Search (`Tab(role: .search)`)
`.searchable(text:, prompt: "Search shows")` + `.searchScopes` { current watcher | Everyone (default) }; iPad/Mac
`.searchToolbarBehavior(.minimize)` (moot on iPhone). Empty query → Browse: `ServiceChips` (capsules `ServiceDot` + name, toggle
filter) then "Recently updated" (12 rows) and "Starred" as `ShowRowView`s. Query → `lists.filtered(query:services:)` grouped by
status in `menuOrder`; no results → `ContentUnavailableView.search(text:)`. Row tap → detail over result order.

### 6.4 Service screens (iPad sidebar / Mac)
`ServiceScreen(service:)` = current watcher's shows on that service grouped by status (reuses `ShowGridView` + `SectionHeader`).

### 6.5 Show detail
Presentation (`PlatformDetailPresentation`): iPhone compact `.fullScreenCover` + `.wtZoomTransition(sourceID: pager.currentID)`
(source id follows the current page; fallback: original card); iPad regular `.sheet` `.presentationSizing(.page)` + zoom;
macOS push (system transition); visionOS `.sheet`. Reduce Motion → `.navigationTransition(.automatic)`.

`ShowPagerView(list:, initialID:)`: horizontal `ScrollView` + `LazyHStack` + `.containerRelativeFrame(.horizontal)` +
`.scrollTargetBehavior(.paging)` + `.scrollPosition(id:)`; `ChatSession`s exist only for current ±1 (web `ShowCarousel` parity).
Keys (iPad/Mac, not while a text field is focused): ←/→ page, Esc dismiss/back, ⌘O open in app, ⌥⌘S star, ⌥⌘←/→ menu twins.
No page-change haptic.

`ShowDetailView` (single column < 900 pt; two columns ≥ 900 pt: left 56 % hero/meta/trailer, right 44 % chat with own scroll):
1. **Hero** 16:9 `maxHeight 280` (Mac 360) `.backgroundExtensionEffect()`; gradient black 50 % → clear → canvas; top bar in
   one `GlassEffectContainer(spacing: 8)`: Close (`xmark`, 36, iPhone only — iPad sheet uses `ToolbarItem(placement: .cancellationAction)`),
   trailing `NewEpisodesBadge` + prev/next chevrons `glassEffectUnion` (disabled at ends; Mac uses toolbar `ControlGroup` `chevron.up/down` instead and no hero chevrons).
   Bottom-left: service eyebrow (`.caption.medium` uppercase white 70 %) + title (white, shadow r2, 2 lines; > 40 chars → 3 lines `minimumScaleFactor 0.8`).
2. **Meta row** (`ViewThatFits`): "{progress} · {ratingsSummary} · {Watcher} · {Status}" `.subheadline` secondary (progress / ratings omitted when empty) ·
   Spacer · `StarBadge` 32 · `Open in {Service}` `.borderedProminent` (hidden when `plan == nil`; `.help` with destination host on Mac;
   failure → `confirmationDialog` with the plan's fallback) · `StatusMenuButton(onDelete:)` whose trailing "Delete Show…" opens
   `confirmationDialog("Delete “{title}”?")` (message: removes the show and its progress; the next scrape adds it back if it is
   still in the service's continue-watching list) → `store.delete(show)`; success dismisses the detail (cover / pop). Not on tvOS.
   **Return date** (Waiting for Next Season only, `DetailReturnDateRow`): `.bordered` "Set Return Date" / "Change Return Date"
   (`calendar`) + footnote "Not announced yet" when empty → popover with a graphical UTC `DatePicker`, Clear / Cancel / Save →
   `store.setReturnDate`. The date itself reads "Returns Thu, Nov 5" in the meta row. Not on tvOS (display only: detail card, focus overlay and the under-card subtitle on Next).
3. **Trailer** (if any): eyebrow "TRAILER"; `TrailerPlayerView` = poster (blurred artwork) + 56 pt `play.fill` glass button → swaps in the inline
   `WebView` (`WebPage` from `DetailTrailerPage.make()` loading `TrailerLink.embedHTML(id:)` with `baseURL` `https://tv.example.com/`
   so YouTube sees a Referer/origin — a bare embed URL fails with "configuration error 153"; `mediaPlaybackBehavior = .allowsInlinePlayback` on iOS/visionOS, `.webViewLinkPreviews(.disabled)`, `.webViewBackForwardNavigationGestures(.disabled)`); "Open in YouTube" link; Mac: `DisclosureGroup` collapsed by default (`AppSettings` remembers).
   Non-YouTube → `Link("Watch Trailer")` bordered.
4. **AI Companion** → `ShowChatSection(show:)` (chat-ui; §7.2) with the composer pinned in `.safeAreaBar(edge: .bottom)` on both layouts
   (single column: `ShowChatComposer` on the page's scroll view; two-column: inside the chat column) + `.wtSoftEdge(.bottom)`.

Context menu on hero = card menu. Switching pages crossfades hero 180 ms (Mac) and swaps the chat session.

---

## 7. Chat (chat-ui)

### 7.1 Entry points
- iPhone compact: `ChatAccessoryPill` via `PlatformTabViewChrome` (ios-shell attaches it; D20 availability wrapper). Expanded:
  52 pt capsule `bubble.left.and.bubble.right` (brand) · "Ask about your shows…" `.subheadline` secondary · `arrow.up.circle.fill`;
  streaming → `ShimmerText("Replying…")`; unread finished reply → first line + dot. Inline placement: glyph + "Ask". Tap → `.sheet`
  `.large`, `.presentationBackground(WTColor.background)`, `.matchedTransitionSource(id: "chatPill")` + zoom. The sheet's
  `isPresented` state lives on `PlatformTabViewChrome`, **not** inside the accessory — the system rebuilds accessory content
  when its placement flips (expanded ↔ inline), which resets any `@State` there and auto-dismissed the sheet. Session lives in
  `ChatStore` (continues when dismissed). VoiceOver: "Chat with your watchlist", value = state.
- iPad/Mac/visionOS: Chat tab → `AgentChatScreen` (nav title "Chat", subtitle "Your watchlist agent", trailing Clear with
  `confirmationDialog` when > 10 messages).
- Detail: `ShowChatSection` (compact: header + transcript inline in the page scroll, composer = `ShowChatComposer` pinned in the
  page's `.safeAreaBar(edge: .bottom)`, a new message scrolls `ShowChatSection.bottomAnchor` into view; two-column: own scroll).
  Header = "AI COMPANION" eyebrow, the spoiler boundary caption (`ChatTarget.emptySubtitle`, tertiary) once messages exist, Clear.
  The section calls `session.updateTarget(.show(show))` on appear and whenever the show's progress changes, so a cached session's
  `showContext.progress` follows the scrape.
- tvOS: none — chat was removed from the Apple TV app on 2026-09-02 (§9).

`ChatStore` (`@MainActor @Observable`, app target): `agent: ChatSession`, `session(for show:) -> ChatSession` (cache of
3, evicts by LRU), `clearAll()`.

### 7.2 Components
- `ChatThreadView(session:)`: `ScrollView { LazyVStack(20) { ForEach(messages) [ChatDayDivider] ChatMessageView; error row } .frame(maxWidth: 720/760) }`
  `.defaultScrollAnchor(.bottom)` `.wtDismissesKeyboardInteractively()`; follow-while-streaming when `isNearBottom`
  (`onScrollGeometryChange`), else `JumpToLatestPill` (glass, "↓ Jump to latest").
- `ChatDayDivider(date:)`: hairline · eyebrow `RelativeDate.dayLabel` ("TODAY" / "YESTERDAY" / "AUG 30" / "JUL 31, 2024") tertiary ·
  hairline, before the first stamped user message of each calendar day (`UIMessage.createdAt`, metadata `wt.createdAt`; legacy
  unstamped messages never open a day). Inline show transcript is inset 16 pt horizontally like the thread.
- `ChatMessageView`: user → trailing bubble `wt.muted` r18 hairline `wt.border` pad 10/14 maxWidth 78 %/560 `.wtTextSelectable()`
  `.contextMenu { Copy }`; assistant → leading `AssistantMark` (26 pt `wt.brand` 14 % disc, `sparkles` brand 12 semibold) + body column,
  in order: `ToolCallRow`s, `MarkdownText(blocks:)`, `SourcesDisclosure`; empty while active →
  `ShimmerText("Thinking…")` (agent) / `ShimmerText("Searching…")` (show). Provider tool parts (`webSearch`/`web_search`) in show chat →
  compact inline "Searching the web…" shimmer row while in flight, collapsed "Searched the web" when done. Labels "You said: …" /
  "Assistant: …"; `Announcement("Reply finished")`.
- `MarkdownText(blocks: [MarkdownBlock])`: paragraph `.body`; heading 1–3 `.headline`/`.subheadline.bold`; list items 16 pt hanging indent
  with `•`/ordinal; code block `.callout.monospaced()` in `wt.muted` r8 horizontal scroll; quote 3 pt brand bar; links via `openURL`
  (`.wtLinkPointer()`); tables raw monospaced. Re-parse only the trailing block while streaming; no per-character animation.
- `ShimmerText`: gradient-mask `phaseAnimator` 1.6 s; Reduce Motion → static secondary text + `ProgressView().controlSize(.mini)`.
- `ToolCallRow(part:)`: collapsed hairline-bordered r10 row: `wrench.and.screwdriver` · `ToolDisplay.name` · state capsule
  (Pending `circle` / Running `clock` pulse / Completed `checkmark.circle.fill` `wt.positive` / Error `xmark.circle.fill` `wt.negative`) ·
  chevron; expanded: "PARAMETERS" + pretty JSON, "RESULT" JSON or error text. Accessibility "Tool: Listing shows, completed", action Expand.
- `SourcesDisclosure`: "Used {n} sources ▾" (brand) → `Link` rows `book` + title/host.
- `SuggestionChips(items:)`: horizontal scroll, `.bordered` capsules tinted brand `.subheadline`; `FlowLayout` at ≥ `.xxLarge`; tap sends.
- `ChatInputBar(session:, placeholder:)`: `HStack(.bottom, 8) { TextField(axis: .vertical).lineLimit(1...6); SendButton }` inside
  `.wtGlass(in: RoundedRectangle(22))`, attached with `.safeAreaBar(edge: .bottom)`. `SendButton`: 32 pt **solid `wt.brand` circle**
  `arrow.up` (no glass-in-glass); disabled when blank; `stop.fill` while busy (stop keeps partial text). Keys: software return = newline;
  hardware `.onKeyPress(.return, phases: .down)`: ⇧/⌥ → newline, else send; `⌘⏎` send; Esc stops; no `.onSubmit`. Typing allowed during
  streaming; send disabled until idle. Focus on open: iPad/Mac yes, iPhone no. Offline → disabled + footnote "Chat needs a connection".
  `webAppURL == nil` → chat surfaces hidden.
- Empty states: agent — `bubble.left.and.bubble.right` `.title` secondary, "Ask anything about your shows", "I can read and update your
  whole watchlist.", chips from `ChatTarget.agent.suggestions`; show — `tv`, "Ask me about {title}", "I won't spoil anything past {progress}."
  / "I'll keep it spoiler-free.", chips from `ChatTarget.show.suggestions`.
- Error (`status == .error`): `ChatErrorRow` inline under the last message: `exclamationmark.triangle` + text + Retry; user message retained.

---

## 8. Mac (mac-polish: `Platform/macOS/` only)

Window: `WindowGroup("Watch Tonight", id: "main")` `.defaultSize(1280×820)`, root `.frame(minWidth: 880, minHeight: 560)`
(applied in `PlatformTabViewChrome`), `.wtWindowCanvas()`; `MacScenes`: `WindowGroup("Show", id: "show", for: ShowRef.self)`
(960×720, no sidebar, prev/next disabled), `Window("About Watch Tonight", id: "about")` (360×440, `.windowResizability(.contentSize)`,
`.windowMinimizeBehavior(.disabled)`, `.defaultLaunchBehavior(.suppressed)`, `.restorationBehavior(.disabled)`), `Settings { SettingsScreen() }`.
`NSWindow.allowsAutomaticWindowTabbing = false` in `PlatformLifecycle`.

Sidebar: system `sidebarAdaptable` rendering with `TabSection("Library")` / `("Assistant")`; no tab badges (the Settings
toggle "Show counts on Watching and Next" is reserved for count badges — not rendered yet); `.tabViewSidebarFooter { StatusFooter }` (freshness + offline + "Couldn't update
Severance · Retry" line; glyph + phrase, never color-only). Filters are **not** sidebar rows.

Toolbar (`PlatformToolbarItems`, `.toolbar(id: "main")`, every item `ToolbarItem(id:)`): `watcher` (Picker `.menu`, icon + name),
`filter` (`line.3.horizontal.decrease.circle`; services check items, "Only New Episodes", Clear; active → `.fill` + count; active
filter renders as a `safeAreaBar(edge: .top)` scope bar "Filtered by Netflix and Max · Clear"), `viewOptions` (`square.grid.2x2`:
Card Size S/M/L, Sort Default/Title/Recently Updated/Service — display-only), `ToolbarSpacer(.fixed)`, `refresh` (enabled while
refreshing; `ProgressView().controlSize(.small)` swaps in), search via `.searchable(placement: .toolbar)`. Subtitle "12 shows ·
Together" (`navigationSubtitle`). Detail toolbar adds `ControlGroup { prev (chevron.up); next (chevron.down) }`, Star, Status menu,
"Open in {Service}" (prominent), overflow (Open in Browser, Watch Trailer, Copy Link, Copy Watch Tonight Link, Open in New Window,
Chat About This Show). Toolbar/sidebar get system glass — no custom glass there.

Grid keyboard/selection (`PlatformGridBehavior`): container `.focusable(true, interactions: [.activate, .edit])` +
`.focusEffectDisabled()`; `selectedID` published via `.focusedSceneValue(\.gridSelection)`; click selects + focuses the grid;
`.onMoveCommand` ←/→ ±1, ↑/↓ ±columns (column count from `onGeometryChange`), crossing sections; `.onKeyPress(.return)` open;
`.space` → `.quickLookPreview($artworkFileURL)` (real Quick Look of the cached artwork file); Home/End/PageUp/PageDown;
type-select (0.8 s buffer); `scrollPosition(id:anchor: .center)`; selection ring 2 pt accent inset −3 only while `gridFocused`;
`.secondary` when `appearsActive == false`. Cards are plain views inside the focusable grid on macOS:
`.accessibilityAddTraits(.isButton)` + `.accessibilityAction(.default) { open }`. Tab order: sidebar → toolbar → scope bar → grid → footer.

Card chrome (`PlatformCardChrome`): `.onHover` → scale 1.02 + shadow r12/0.35 (Reduce Motion: no scale) and reveal outline star + "…";
default arrow cursor; `.help` tooltips with shortcuts on icon buttons; hover suppressed when `appearsActive == false`.

Focused values (`App/FocusedValues+WatchTonight.swift`, foundation): `focusedShow: FocusedShowContext?` and `detailNavigation`
published with `.focusedSceneValue` by `ShowDetailView`/`ShowGridView` (ios-shell publishes, mac-polish consumes; `Equatable`
by show / presence only — never by closure identity); `gridSelection` from `PlatformGridBehavior`; `sceneActions` from
`RootTabView`; `chatActions` with `.focusedValue` (true key-focus dependent). Detail values are `nil` while any `@FocusState`
text field is focused so menu equivalents never fire from the search field or composer.

Menu bar (`MacCommands` referenced from `PlatformCommands`):
- **Watch Tonight**: About (`replacing: .appInfo` → `openWindow(id: "about")`), Settings… ⌘, (system).
- **File**: New Window ⌘N (system) · Open Show in New Window ⌥⌘N · Close ⌘W (`replacing: .newItem` removes default New).
- **Edit**: Undo/Redo (system items; nothing registers with `UndoManager` today — P2) · Copy (⌘C copies link of selection via `.copyable`) · Clear Conversation.
- **View**: Watching ⌘1 · Next ⌘2 · Done ⌘3 · Chat ⌘4 · ― · Watcher ▸ Together ⌃⌘1 / Alex ⌃⌘2 / Riley ⌃⌘3 · Filter by Service ▸ ·
  Only New Episodes · Clear Filters · ― · Card Size ▸ · Larger ⌘+ · Smaller ⌘− · Sort By ▸ · ― · Search ⌘F · Refresh ⌘R · Back ⌘[ · ― ·
  Show/Hide Sidebar ⌃⌘S (system).
- **Show**: Open in {Service} ⌘O · Open in Browser ⌥⌘O · Watch Trailer ⇧⌘T · Copy Watch Tonight Link ⌥⌘C · ― · Star/Unstar ⌥⌘S · ― ·
  Status ▸ Watching ⌥⌘1 … Recommended ⌥⌘8 · Watcher ▸ · ― · Chat About This Show ⇧⌘K · ― · Previous Show ⌥⌘← · Next Show ⌥⌘→.
  No triage items (the deck is gone).
- **Help**: Keyboard Shortcuts… (`KeyboardShortcutsSheet`) · Report an Issue….
Items disable (never hide) when their context is nil. Reserved combos avoided: ⇧⌘S, ⇧⌘C, ⇧⌘3/4/5, ⌃digit, ⌘]/⌘[ only for Back.

Dock badge (`DockBadgeController.newEpisodeCount`): shows with `hasNewEpisodes` in `continueWatching + queued` for the selected
watcher (Settings "Show new-episode count on the Dock icon"; "Count new episodes for all watchers" sums every watcher);
`NSApp.dockTile.badgeLabel` on the main actor, applied from `PlatformLifecycle`.
Deep links: `WorkspaceOpener` — https via `openURL`; `tv.apple.com` → `NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TV")`
when `useTVAppForAppleTV`. `DebugScreenshot` handles `--wt-screenshot <path> [--wt-tab <tab>] [--wt-size WxH]`.

---

## 9. Apple TV (tvos-app: `WatchTonightTV/`)

Layout (`TVLayout`, 1920×1080, 1×): safe insets 80 h / 60 v; content top clearance 40; grid 4 × fixed 400 cards, gutter 48,
row gap 56; card image 400×225 r16; title block 72 (title `.callout.semibold` **2 lines**; under-card subtitle only on the
secondary sections: "Next episode Thu" for Waiting for Next Episode, "Returns Mar 4" for Waiting for Next Season); Done rows 2 columns 856×84 r14 gap 12; detail carousel cards 1700×940 r28, gap 40,
horizontal inset 110 (neighbours peek 70), text inset 64, action row buttons 340 / 300 / 260 wide gap 16; Who tiles 400×400
gap 64; transient notice top-center y ≈ 140 (never over focusable controls).

Tabs (`TVTab { whatsNew, watching, sports, movies, next, profile }`): New · Watching · Sports · Movies · Next · Profile
(Search and Done removed 2026-11-22; News is a tile under the New billboard that plays in the system player, with Previous Day /
Next Day contextual actions). Every show tile shows the Rotten Tomatoes score ("🍅 92%", `TomatoScore`) beside its title; on New, Select and
long-press both open the full show menu (`Menu` + `.contextMenu` with `ShowContextMenu`). Movies is always dark
(watcher-glyph icon tab: "Who's watching?" tiles + Settings button). No chat on tvOS (the Ask tab and the per-show chat sheet
were removed 2026-09-02; the New deck on 2026-09-01). Watching is the launch
tab (`-WTScreenshotTab` may pick another). Default top bar style; `.wtSoftEdge(.top)` on scroll views; no badges.

Components: `ShowPosterCard` — `Button` `.buttonStyle(.card)` (system lift/parallax), `.wtZoomSource`, `.onPlayPauseCommand`
(open in service; Up Next → trailer if present), `.contextMenu { ShowContextMenu }` (Details · Star · Status · Watcher),
focus overlay (bottom gradient, `ServicePill` dark-overlay variant · progress; the Play/Pause hint was dropped 2026-09-02),
`StarBadge`/`NewEpisodesPill` overlays; **accessibility on the Button**
(label/value/hint/actions), external title block `.accessibilityHidden(true)`; title brightness driven by the grid's `@FocusState`.
`DoneRow` — `.buttonStyle(.plain)` + `WTFocusStyle(scale: 1.03)`: focused fill `white.opacity(0.92)`, text flips to black,
shadow 0.35 r20 y10 (system-like pill). `WTFocusStyle.makeBody` returns a nested view reading `@Environment(\.isFocused)`.
`WatcherTile` — `wt.card` rounded rect + circle glyph; focus lift; brand ring + checkmark on the selected tile (glass only on focus).
`PlaceholderGrid` redacted pulse (static under Reduce Motion), `.accessibilityHidden(true)` + one "Loading shows" label.
`LastUpdatedFooter` focusable button: "Shows changed 2h ago · Refresh" / "Refreshing…" / stale glyph / offline `wifi.slash`.

Screens: Watching/Next/Done as §6 with 4-column grids and `SectionHeader`s (SF Symbols). **Detail** (2026-09-02, modelled on the
Apple TV app's show pages): a horizontal `ScrollView` + `LazyHStack` carousel over `lists.detailSequence`, `.viewAligned`,
`scrollPosition(id:anchor: .center)`, `scrollClipDisabled`; each `TVDetailCard` is a 1700×940 r28 card whose artwork fills it
(`ShowArtwork` at card width, top-aligned, clipped; 3 % lift while the hero is focused) under a top→bottom gradient (clear @0.28,
black 0.6 @0.62, black 0.94 @1; opaque under Reduce Transparency). Upper region = invisible **hero button** (Select → open in the
service, or trailer for Up Next; focus shows a centred "Open" / "Trailer" `playpause.fill` capsule; long-press → `ShowContextMenu`).
Bottom-left text block: `ServicePill` · `NewEpisodesPill` · `StarBadge` row, title `.largeTitle.bold` 2 lines (max 1100), meta ("{progress} · {ratingsSummary} · {Watcher} · {Status}", empty parts omitted),
next-episode line, **Open in {Service}** alone on its row (default focus via `defaultFocus`; hidden when `plan == nil`) so
left/right from it reaches the neighbouring card in one move, then a second row Trailer, Status menu / Watcher menu; every
action uses `TVMonoButtonStyle` (dark grey `white: 0.12` @ 0.7 fill · white text · 1 pt `white.opacity(0.22)` border, as in the
Apple TV app; focused = white fill · black text, scale 1.05 — no accent tint, no glass; the star is the same style's `circular`
variant, 48 pt, `wt.star` glyph when starred); caption footer "Added Mar 22 · Last progress Aug 29". Swiping left/right
on the hero, or past the ends of the action row, moves focus into the neighbouring card and the carousel snaps to it
(`focused($focusedCard, equals:)` on each card → `ScrollViewReader.scrollTo(anchor: .center)`), mirroring the iPhone pager. Neighbours
peek 70 pt at both edges; the cover background is plain `wt.background` (no blurred backdrop). Deep-link failure → `confirmationDialog`
with `.searchInApp` / `.appStore` fallback.
**Profile / Who's Watching**: "Who's watching?" title; three tiles; Select → `store.selectedWatcher`, then `.watching`; Settings
`.bordered` button (`gear`, hint "Opens Settings") → `fullScreenCover { NavigationStack { TVSettingsScreen } }` (Back dismisses).
**Settings** `Form`: Connection (API URL, Test connection),
Watching (Watcher, "Pressing a show: Show details / Open streaming app"), Data (Refresh now, service rows
only when `serviceMetaIsUsable` else "Scrape status unavailable", Clear image cache, Reset cached shows), About (version, "Press play/pause on a
show to open it — or its trailer if it hasn't started"). **Search**: `.searchable(prompt: "Search your shows")`, results 4-column grid grouped by status.

Remote map: Select = details (Settings switch can make it open the app) · Play/Pause = open in app (Watching/Done/Detail) or trailer
(Up Next when present) · long-press = context menu · Back = pop (copy says "Back", never "Menu"). Focus order: tab bar → first card
(`defaultFocus`, restored on return) → rows → sections → footer. Accessibility: Bold Text and Increase Contrast honored (no Dynamic Type
on tvOS); `accessibilityReduceTransparency` → opaque `wt.muted` fills; `Announcement` on mutation failures.

Motion (`TVMotion`, full signatures): poster focus = system; `WTFocusStyle` `.spring(duration: 0.30, bounce: 0.15)` in /
`.smooth(duration: 0.22)` out; card → detail zoom; neighbor nav
`offset ±80` + opacity `.easeInOut(duration: 0.28)`; list diff `.smooth(duration: 0.3)`; notice `.spring(duration: 0.35, bounce: 0.2)`;
all with Reduce Motion crossfade variants; detail carousel snap uses the list-diff curve.

Images: card 400×225, hero 880×495, backdrop 480×270 target sizes; prefetch first 12 per grid.

**Top Shelf** (2026-09-02, ARCHITECTURE D34): sectioned content like the Apple TV app's — "Continue Watching" then "Up Next", every
show in each list (Together ordering), 16:9 artwork with the title beneath. Select → the show's detail (carousel over its list);
Play/Pause → the show opens in its streaming app. XCUIRemote tests are still phase 2.

---

## 10. Settings & About (swipe-and-settings)

`SettingsScreen` (`Form` grouped; iPhone sheet `.large`, iPad `.presentationSizing(.form)`, Mac `Settings` scene 520×400 with
General/Advanced tabs):
- **Watcher**: segmented `WatcherPicker` bound to `settings.selectedWatcher` (single source; same control as toolbar).
- **Connections** (Advanced on Mac): API base URL (`.keyboardType(.URL)` etc. — iOS-only modifiers live in a file-scoped `#if os(iOS)`
  helper), Web app URL (empty disables chat), inline validation footnotes, `ConnectionTestRow` → "OK · 423 shows · 184 ms" or error, Reset to defaults.
  Changing the base URL → `store.settingsDidChange()`.
- **Data**: Refresh now; "Updated" / "Shows changed" values; `ServiceStatusList` (only when `serviceMetaIsUsable`); Refresh interval
  Off/30 s/60 s/5 min; Image cache size → Clear; Clear chat history (destructive, confirm).
- **Appearance**: System / Dark / Light (`.preferredColorScheme`).
- **Mac extras** (General): Show counts on Watching and Next; "Show new-episode count on the Dock icon" + "Count new episodes for all
  watchers"; Use the TV app for Apple TV+ links; Play trailers inline.
- **About** row → `AboutScreen`: icon 96 pt (128 on Mac), "Watch Tonight" `.title2.bold`, "Version {short} ({build})", "All your streaming
  shows in one place.", links Built by Watch Tonight · Convex backend host, "No third-party dependencies.", Copy Diagnostics
  (version, OS, base host, cache size). Mac: standalone window (§8).

---

## 11. States and copy

| State | Treatment |
|---|---|
| Cold start, cache | Render cache; subtitle "Updating…" only for manual; diff animates `WTMotion.reflow`. |
| Cold start, no cache | `PlaceholderCard` grid (6 compact / 10 regular / 8 tvOS) `.redacted(.placeholder)` pulse 0.55↔1.0 1.2 s (off under Reduce Motion), `.accessibilityHidden(true)` + "Loading shows". Done: 8 placeholder rows. |
| Refresh failed, cache | Content stays; subtitle/footer "Couldn't refresh · Retry" (tap = retry); Mac `StatusFooter`; tvOS footer. No banner. |
| Refresh failed, no cache | `EmptyState(.error)` → `ContentUnavailableView("Can't reach Watch Tonight", systemImage: "exclamationmark.triangle", description: "{error} Check the API URL in Settings.")` + Retry (default focus on tvOS) + Open Settings. |
| Offline | Subtitle "Offline · cached 2h ago" (`wifi.slash`); mutations queue; chat input disabled "Chat needs a connection". |
| Mutation in flight | Optimistic value shown; star pulses; controls for that show disabled. |
| Mutation failed | Rollback; `TransientNotice("Couldn't update {title}", Retry)`; `.error` haptic; announcement. Mac: footer line + notice; tvOS: top-center notice. |
| Silent server no-op | Reconcile diff → same as mutation failed with "Server did not apply the change". |
| Delete failed | Row re-inserted; `lastError` with the server message (409) or "Couldn't delete {title}."; refused offline with the offline notice. |
| Deep link failed | `confirmationDialog("Couldn't open {App}")` with fallback action (Open website / Search in app / Get the app). |
| Stale scrape | Footer `exclamationmark.triangle` + "Scrape data may be out of date" when `isDataStale`. |
| Image failure | Placeholder; retry after 60 s on reappear; never a broken-image glyph. |

Empty-state copy (`EmptyState.Kind`, actions render only when the caller passes a handler): `.nothingWatching` `play.circle` "Nothing in
progress" / "Shows you start on any service appear here after the next check." (primary "Switch watcher" — wired on tvOS only) ·
`.nothingQueued` `text.badge.plus` "Nothing queued" / "Set a show to Up Next and it will wait for you here." · `.nothingToWatch` `tv`
"Nothing to watch yet" / "Shows you start on any service appear here after the next check, and anything you queue lands in Up Next."
(Home, both trays empty) · `.nothingDone` `checkmark.circle` "Nothing finished yet" / "Completed, abandoned, and skipped shows collect
here." · `.noSearchResults(text)` → `ContentUnavailableView.search(text:)` · `.noFilterMatches` "No shows match your filters" / "Try
clearing a filter or two." + Clear Filters · `.error(message:)` see table above. Chat empty states: §7.2.

---

## 12. Keyboard, menu, remote mappings (unified)

| Action | iPad/Mac | Mac menu | tvOS remote |
|---|---|---|---|
| Tabs | ⌘1–⌘4 (Watching, Next, Done, Chat; iPad compact folds ⌘1/⌘2 to Home) | View | tab bar |
| Search / Refresh / Settings | ⌘F / ⌘R / ⌘, | View / app menu | Search tab / footer button / Settings tab |
| New window / show window / close / back | ⌘N / ⌥⌘N / ⌘W / ⌘[ (Esc) | File, View | Back button |
| Open in service / browser / trailer | ⌘O / ⌥⌘O / ⇧⌘T | Show | Play/Pause (context-dependent) / Trailer action |
| Star · Status · Watcher | ⌥⌘S · ⌥⌘1–8 · (menu) | Show | context menu / Detail actions |
| Chat about show / send / newline / stop | ⇧⌘K / ⏎ or ⌘⏎ / ⇧⏎ or ⌥⏎ / Esc | Show, Edit | — (no chat on tvOS) |
| Detail prev/next | ←/→ (view-local) · ⌥⌘←/→ | Show | neighbor-row buttons |
| Grid navigation | arrows, ⏎ open, Space Quick Look, type-select (Mac) | — | focus engine |
| Watcher switch | ⌃⌘1–3 (Mac) | View ▸ Watcher | Who's Watching tab |

Bare keys are handled only inside the focused view with `.onKeyPress` and return `.ignored` while a text field is focused.

---

## 13. Accessibility checklist (all platforms)

- VoiceOver: labels/values/hints per component; composite elements with custom actions (cards, tray cards, rows, tvOS focused Buttons);
  headers `.isHeader`; decorative art/gradients/placeholders hidden; announcements on reply finished, mutation failure; rotors
  "Starred" / "New episodes" on Mac.
- Dynamic Type (iOS/macOS/visionOS): text styles everywhere; grid → single-column rows at accessibility sizes; chips → `FlowLayout`;
  44 pt targets by padding; `@ScaledMetric` for card min width and thumbnails on Mac. tvOS: Bold Text / Increase Contrast.
- Reduce Motion: all springs → 0.18 s ease or none; zoom → automatic; shimmer static; placeholder pulse off; symbol effects off.
- Reduce Transparency / Increase Contrast: glass degrades automatically; custom translucent fills → opaque `wt.muted`; hairline 25 % white and 3 pt rings under increased contrast.
- Differentiate Without Color: badges carry text and glyphs; service dot always paired with a name for VoiceOver; status text never color-only.
- Keyboard focus: default focus to search field (Search) and composer (Chat) on iPad/Mac only; Full Keyboard Access tab order documented per platform.

---

## 14. visionOS notes (bonus destination; ios-shell owns `Platform/visionOS/`)

Compile must succeed (`-sdk xrsimulator`); runtime is unverified. Root `TabView(.sidebarAdaptable)` renders as the system ornament tab
bar; no `wt.background` fill; `wtGlass` → `glassBackgroundEffect`; `navigationSubtitle`, `scrollEdgeEffectStyle`, `tabViewBottomAccessory`,
`hoverEffect` skipped by the compat layer; Chat is a regular tab; detail is a `.sheet`; hover on buttons is automatic; deep links → web
fallback. Icon = `AppIcon.solidimagestack` (three layers).

---

## 15. Verification per platform

- Mac: build, `--wt-screenshot` each destination + detail (narrow/≥ 900) + Settings + About; Full Keyboard Access pass; Accessibility Inspector;
  Dark/Light × Increase Contrast × Reduce Transparency × Reduce Motion; offline toggle → cached content, footer, rollback.
- iOS/iPad/visionOS: compile per ARCHITECTURE §9; iPhone simulator screenshots of Home (three trays), `--wt-list continueWatching`, Detail,
  Done; device pass for accessory pill, zoom retargeting, tray paging, multi-window, inline YouTube.
- tvOS: simulator screenshots (cold start placeholders → Watching), Next, Done, Detail, Profile, Settings, error
  state; Accessibility Inspector on a focused card; Reduce Motion re-shoot.
- Kit: `swift test` green; SDK type-check for all four platforms.
