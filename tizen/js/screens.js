/* Screens: Watching (home: who's-watching switch, hero, app links, trays) · Sports · Movies · News · Settings. New and Next were dropped on the TV. */
(function () {
  var esc = WT.esc, store = WT.store, nav = WT.nav;
  var screens = {};
  WT.screens = screens;

  /** `width` is the pixel width to fetch (see WT.art); tiles default to 640 for a 320 px tile scaled up on focus. */
  function img(url, cls, width) {
    if (!url) return '<div class="noart ' + (cls || '') + '"></div>';
    return '<img class="' + (cls || '') + (WT.artSeen[url] ? '' : ' coming') + '" src="' + esc(WT.art(url, width === undefined ? 640 : width)) + '" data-orig="' + esc(url) + '" loading="lazy" decoding="async" alt="" onload="WT.fitArt(this)" onerror="WT.artFailed(this)">';
  }

  function serviceTag(serviceID) {
    var s = WT.service(serviceID);
    return '<span class="svc"><i style="background:' + s.color + '"></i>' + esc(s.name) + '</span>';
  }

  // ------------------------------------------------------------------ show tiles

  /** The service's logo on its own color in a tile's corner, so a row can be read without stopping on each tile. */
  function serviceBadge(id) {
    var s = WT.service(id);
    var mark = LOGOS[id] ? '<img src="img/logos/' + id + '.svg" alt="">' : id === 'peacock' ? '<b class="wordmark">peacock</b>' : '<b>' + esc(s.name) + '</b>';
    return '<span class="svc-badge app-' + esc(id) + '" aria-label="' + esc(s.name) + '">' + mark + '</span>';
  }

  /** 16:9 poster tile for a list row. OK → straight to the app, hold → menu, Play/Pause → watch (or trailer for Up Next). */
  function showTile(show, opts) {
    opts = opts || {};
    var key = nav.register({ kind: 'show', show: show });
    var badges = '';
    if (show.isStarred) badges += '<span class="star" aria-hidden="true">\u2605</span>';
    if (show.hasNewEpisodes) badges += '<span class="pill new">New episodes</span>';
    // "S6 E0" is how a season he hasn't started comes in.
    var progress = (WT.displayProgress(show) || '').replace(/^S(\d+) E0$/, 'Season $1');
    var sub = [progress, opts.subtitle ? WT.nextEpisodeLine(show) : null].filter(Boolean).join(' \u00B7 ');
    return '<div class="card">' +
      '<div class="tile f" data-on="watch" data-hold="menu" data-play="play" data-k="' + key + '">' +
        img(show.thumbnailUrl) + badges + serviceBadge(show.service) +
      '</div>' +
      '<div class="meta"><div class="title-line"><span class="t">' + esc(show.title) + '</span></div>' +
        metaLine(WT.ratingPercent(show), sub) + '</div>' +
    '</div>';
  }

  /** The muted line under a tile's title: Rotten Tomatoes score, then whatever else there is. */
  function metaLine(percent, text) {
    var rt = WT.tomato(percent);
    return rt || text ? '<div class="sub one">' + rt + (text ? '<span>' + esc(text) + '</span>' : '') + '</div>' : '';
  }

  // What a tab looks like before its first data: the shapes it is about to fill.
  var WAIT_HERO = '<div class="hero waiting" aria-label="Loading"><div class="w-hero"><i class="w-line"></i><i class="w-title"></i><i class="w-line long"></i><i class="w-btn"></i></div></div>';
  var WAIT_GAMES = '<div class="waiting w-up"><i class="w-row"></i><i class="w-row"></i></div>';
  var WAIT_TRAY = '<div class="waiting w-up"><section class="tray"><i class="w-head"></i><div class="row">' +
    [220, 170, 250, 190, 230, 200].map(function (w) {
      return '<div class="card"><i class="tile"></i><div class="meta"><i class="w-line" style="width:' + w + 'px"></i></div></div>';
    }).join('') + '</div></section></div>';

  function placeholder(message, detail) {
    return '<div class="empty"><h2>' + esc(message) + '</h2>' + (detail ? '<p>' + esc(detail) + '</p>' : '') + '</div>';
  }

  function footer() {
    if (!store.lastRefresh) return '';
    var mins = Math.round((Date.now() - store.lastRefresh) / 60000);
    return '<p class="footer">Updated ' + (mins < 1 ? 'just now' : mins + ' min ago') + '</p>';
  }

  // ------------------------------------------------------------------ New on YouTube (tray on Watching)

  function ago(ms) {
    var mins = Math.max(0, Math.round((Date.now() - ms) / 60000));
    if (mins < 60) return mins <= 1 ? 'Just now' : mins + ' min ago';
    var hours = Math.round(mins / 60);
    if (hours < 24) return hours + (hours === 1 ? ' hour ago' : ' hours ago');
    var days = Math.round(hours / 24);
    return days === 1 ? 'Yesterday' : days + ' days ago';
  }

  /** Newest uploads from the subscriptions of whoever's view it is (`store.youtubeAccount`). Before sign-in it's one Connect tile; hidden if the backend isn't set up. */
  function youtubeRow() {
    var y = store.youtube();
    if (!y || !y.configured) return '';
    var items;
    if (!y.connected) {
      var riley = store.youtubeAccount() === 'riley';
      var ck = nav.register({ kind: 'ytConnect', account: store.youtubeAccount() });
      items = '<div class="card"><div class="tile yt-connect f" data-on="ytConnect" data-hold="ytConnect" data-play="ytConnect" data-k="' + ck + '">' +
        '<span class="yt-mark">\u25B6</span><span>Connect ' + (riley ? 'Riley\u2019s ' : '') + 'YouTube</span></div>' +
        '<div class="meta"><div class="note">' + (riley ? 'Sign in once, on Riley\u2019s phone.' : 'Sign in once with your phone to see new videos from the channels you subscribe to.') + '</div></div></div>';
    } else if (!(y.videos || []).length) {
      return '';
    } else {
      items = y.videos.slice(0, 30).map(function (video) {
        var k = nav.register({ kind: 'yt', video: video });
        return '<div class="card"><div class="tile f" data-on="ytOpen" data-hold="ytApp" data-play="ytOpen" data-k="' + k + '">' +
          img(video.thumbnailUrl) + '</div>' +
          '<div class="meta"><div class="title-line"><span class="t">' + esc(video.title) + '</span></div>' +
          '<div class="sub">' + esc(video.channelTitle) + ' \u00B7 ' + esc(ago(video.publishedAt)) + '</div></div></div>';
      }).join('');
    }
    return '<section class="tray youtube reveal-unit"><h2>New on YouTube</h2>' +
      '<div class="row-scroll"><div class="row">' + items + '</div></div></section>';
  }

  /** The newest of that account's YouTube Watch Later, which YouTube hides from every app: the Mac Mini reads the page and
   *  posts it (tools/watch_later.mjs). Hidden until the first list is in. */
  function savedRow() {
    var y = store.youtube(), saved = (y && y.saved) || [];
    if (!saved.length) return '';
    return '<section class="tray youtube reveal-unit"><h2>Watch later' + (y.savedNeedsSignIn ? ' \u00B7 sign in to YouTube again on the Mac Mini' : '') + '</h2><div class="row-scroll"><div class="row">' + saved.map(function (video) {
      var k = nav.register({ kind: 'yt', video: video });
      return '<div class="card"><div class="tile f" data-on="ytOpen" data-hold="ytApp" data-play="ytOpen" data-k="' + k + '">' +
        img(video.thumbnailUrl) + '</div>' +
        '<div class="meta"><div class="title-line"><span class="t">' + esc(video.title) + '</span></div>' +
        '<div class="sub">' + esc([video.channelTitle, video.length].filter(Boolean).join(' \u00B7 ')) + '</div></div></div>';
    }).join('') + '</div></div></section>';
  }

  /** A channel's round picture, over its first letter until it's in (or if YouTube won't give it). */
  function channelLogo(channel) {
    return '<b>' + esc(channel.title.charAt(0).toUpperCase()) + '</b><img src="' + esc(channel.logoUrl) + '" loading="lazy" decoding="async" alt="" onerror="this.remove()">';
  }

  /** The channels Alex subscribes to, the latest to put something up first. OK opens the channel's
   *  recent videos (`channelPage`). */
  function channelsRow() {
    var y = store.youtube(), channels = y && y.connected ? store.youtubeChannels() : [];
    if (!channels.length) return '';
    return '<section class="tray channels reveal-unit"><h2>Your YouTube channels</h2><div class="row-scroll"><div class="row">' + channels.map(function (c) {
      var k = nav.register({ kind: 'ytChannel', channel: c });
      return '<div class="card"><div class="tile ch-logo f" data-on="ytChannel" data-play="ytChannel" data-k="' + k + '">' + channelLogo(c) + '</div>' +
        '<div class="meta"><div class="title-line"><span class="t">' + esc(c.title) + '</span></div><div class="sub">' + esc(ago(c.publishedAt)) + '</div></div></div>';
    }).join('') + '</div></div></section>';
  }

  /** One channel, full screen in the sheet: its picture and recent videos, newest first. `videos` is null while they load. */
  screens.channelPage = function (channel, videos, note) {
    var cards = videos ? videos.map(function (v, i) {
      var video = Object.assign({ channelTitle: channel.title }, v);
      var k = nav.register({ kind: 'yt', video: video });
      var facts = [v.age || (v.publishedAt ? ago(v.publishedAt) : ''), typeof v.views === 'string' ? v.views : ''].filter(Boolean).join(' \u00B7 ');
      return '<div class="card reveal-unit"' + (i < 5 ? ' data-scroll-top' : '') + '><div class="tile f" data-on="ytOpen" data-hold="ytApp" data-play="ytOpen" data-k="' + k + '">' +
        img(v.thumbnailUrl) + (v.length ? '<span class="pill length">' + esc(v.length) + '</span>' : '') + '</div>' +
        '<div class="meta"><div class="title-line"><span class="t">' + esc(v.title) + '</span></div><div class="sub">' + esc(facts) + '</div></div></div>';
    }).join('') : new Array(11).join('<div class="card"><div class="tile"></div></div>');
    return '<div class="ch-head"><div class="ch-logo">' + channelLogo(channel) + '</div><div><h2>' + esc(channel.title) + '</h2>' +
      '<p>' + esc(note || 'Recent videos') + '</p></div></div>' +
      '<section class="tray ch-videos' + (videos ? '' : ' waiting') + '"><div class="grid">' + cards + '</div></section>';
  };

  /** One horizontally scrolling row of show tiles under a heading. */
  function showTray(title, shows, opts) {
    if (!shows.length) return '';
    var optsFor = typeof opts === 'function' ? opts : function () { return opts; };
    return '<section class="tray reveal-unit"><h2>' + esc(title) + ' <span class="count">' + shows.length + '</span></h2>' +
      '<div class="row-scroll"><div class="row">' + shows.map(function (s) { return showTile(s, optsFor(s)); }).join('') + '</div></div></section>';
  }

  /** Top 10: the most popular shows on his services that he isn't already watching or done with,
   *  numbered in order, with the ones on Up Next marked. OK plays the trailer, since he hasn't decided yet; on one that's
   *  on Up Next he has seen it, so OK opens the show. Hold → menu, Play/Pause as on other tiles. */
  function topTray() { return rankedTray('Top 10 on your services', store.topTen()); }

  /** Only in Riley's view: what the rest of the world is watching that wasn't made in the US, most popular
   *  first (lib/topAbroad.ts), with where each is from. Works like the Top 10. One that none of their services has keeps
   *  its place and says so; OK plays its trailer, or opens its details when there is none. What she adds goes on her list. */
  function abroadTray() {
    if (store.watcher !== 'riley') return '';
    return rankedTray('Top 10 outside the US', store.topTenAbroad(), { watcher: 'riley' });
  }

  function rankedTray(title, top, extra) {
    if (!top.length) return '';
    return '<section class="tray reveal-unit"><h2>' + esc(title) + '</h2><div class="row-scroll"><div class="row">' + top.map(function (e, i) {
      var t = e.tile;
      var tile = Object.assign({ note: t.synopsis }, t, extra);
      var trailer = !e.upNext && t.trailerUrl ? tile : null;
      var service = e.show ? e.show.service : t.service;
      var k = nav.register({ kind: e.show ? 'show' : 'tile', show: e.show, tile: tile, trailer: trailer });
      var on = trailer ? 'topTrailer' : service ? 'watch' : 'menu';
      var pill = e.upNext ? '\u2713 Up Next' : service ? '' : WT.whereElse(t);
      return '<div class="card"><div class="tile f" data-on="' + on + '" data-hold="menu" data-play="' + (service ? 'play' : on) + '" data-k="' + k + '">' +
        img(t.thumbnailUrl || (e.show && e.show.thumbnailUrl)) + '<span class="rank">' + (i + 1) + '</span>' +
        (pill ? '<span class="pill">' + esc(pill) + '</span>' : '') + (service ? serviceBadge(service) : '') +
        '</div><div class="meta"><div class="title-line"><span class="t">' + esc(t.title) + '</span></div>' +
        metaLine(t.rottenTomatoesScore, [t.from || t.year, trailer ? (/&/.test(t.from || '') ? '\u25B6' : '\u25B6 Trailer') : ''].filter(Boolean).join(' \u00B7 ')) + '</div></div>';
    }).join('') + '</div></div></section>';
  }

  // ------------------------------------------------------------------ Watching (home)

  // Streaming apps for the quick-links row on Watching (no Hulu: Alex watches it inside Disney+), in a fixed order so the remote path to each one never moves.
  var QUICK_APPS = ['netflix', 'prime', 'disney', 'max', 'peacock', 'paramount', 'appletv', 'starz', 'youtube', 'spotify'];
  // Bundled logos (img/logos, drawn white on the brand colour). Peacock has no free SVG, so it gets a type wordmark.
  var LOGOS = { netflix: 1, prime: 1, disney: 1, max: 1, paramount: 1, appletv: 1, starz: 1, youtube: 1, spotify: 1 };

  /** Top row of Watching: one button per streaming app; OK opens the app's home screen. Apps the TV reports as
   *  missing are hidden (all show while the app list is unknown). */
  function quickLinks() {
    var apps = QUICK_APPS.filter(function (id) {
      if (id === 'starz' && !store.shows.some(function (s) { return s.service === 'starz'; })) return false;
      return WT.launch.isInstalled(id) !== false;
    });
    return '<div class="quick-links reveal-unit" data-scroll-top>' + apps.map(function (id) {
      var s = WT.service(id);
      var logo = LOGOS[id] ? '<img class="logo" src="img/logos/' + id + '.svg" alt="">' :
        id === 'peacock' ? '<span class="wordmark">peacock<i></i></span>' : esc(s.app);
      return '<div class="app-link f app-' + id + '" data-on="openApp" data-k="' + nav.register(id) + '" aria-label="' + esc(s.app) + '">' + logo + '</div>';
    }).join('') + '</div>';
  }

  // ------------------------------------------------------------------ Watching hero ("what to watch tonight", from his own lists)

  /** Up to six suggestions from Alex's own lists, changing once a day (Pacific): Watching shows with new episodes
   *  first, then two Watching shows and three Up Next shows picked by a per-day shuffle, then the rest of that shuffle
   *  until six. Each slide is { subject, kicker, line, show-like fields }. Mirrors `WatchingHeroSlide.slides`. */
  // ------------------------------------------------------------------ tonight's game in the hero

  var GAME_SOON_MS = 90 * 60 * 1000;     // a game on Alex's services takes the first hero slide 90 min before it starts
  var GAME_ON_MS = 3 * 3600 * 1000;      // and keeps it until it ends (the schedule can lag up to 15 min, so after
                                         // start time it counts as on until ESPN says Final or three hours pass)

  /** The game for the hero right now: on one of Alex's services, live or starting within 90 minutes. Live beats
   *  soon; otherwise the earliest start wins. Null when there isn't one (suggestion #1). */
  screens.heroGame = function (now) {
    var games = (store.sports && store.sports.games) || [];
    now = now || Date.now();
    var best = null, bestRank = null;
    games.forEach(function (g) {
      if (!g.watch || !g.watch.length || g.isFinal || g.timeTBD) return;
      var start = new Date(g.startTime).getTime();
      if (isNaN(start)) return;
      var on = g.isLive || (start <= now && now - start < GAME_ON_MS);
      if (!on && (start <= now || start - now > GAME_SOON_MS)) return;
      var rank = (on ? 0 : 1) * 1e13 + start;
      if (bestRank === null || rank < bestRank) { best = g; bestRank = rank; }
    });
    return best;
  };

  /** Changes when the hero's game slide should appear, change or drop off (app.js redraws Home when it does). */
  screens.heroGameKey = function () {
    var g = screens.heroGame();
    if (!g) return '';
    var start = new Date(g.startTime).getTime();
    return g.id + (g.isLive || start <= Date.now() ? ':on' : ':soon') + (screens.lineupFirst(g) ? ':lineup' : '');
  };

  /** True while OK on a game shows its starting lineups instead of opening the app: at least one
   *  team has announced and the game hasn't started. */
  screens.lineupFirst = function (g) {
    return !!store.lineups[g.id] && !g.isLive && !g.isFinal && new Date(g.startTime).getTime() > Date.now();
  };

  /** Which games open on their lineups right now; app.js redraws when it changes (announced, or tip-off). */
  screens.lineupKey = function () {
    return ((store.sports && store.sports.games) || []).filter(screens.lineupFirst).map(function (g) { return g.id; }).join();
  };

  /** What OK does, as the words on the game's button. */
  function gameButton(g) { return screens.lineupFirst(g) ? 'Starting lineups' : '\u25B6 Watch'; }

  /** True once a game has started (or ESPN says live) and isn't over. */
  function gameOn(g, now) {
    var start = new Date(g.startTime).getTime();
    return !g.isFinal && (g.isLive || (!g.timeTBD && start <= now && now - start < GAME_ON_MS));
  }

  /** The hero's kicker for a game today: On now, Starts in N min, Tonight at 7:30 PM, Final. */
  function gameKicker(g, now) {
    if (g.isFinal) return 'Final';
    if (gameOn(g, now)) return 'On now';
    if (g.timeTBD) return 'Time TBD';
    var start = new Date(g.startTime);
    var mins = Math.max(1, Math.round((start.getTime() - now) / 60000));
    if (mins <= 60) return 'Starts in ' + mins + ' min';
    return (start.getHours() >= 17 ? 'Tonight at ' : 'Today at ') + WT.clock(start);
  }

  function gameSlide(g) {
    var now = Date.now();
    var on = g.isLive || new Date(g.startTime).getTime() <= now;
    return { subject: { kind: 'game', game: g }, item: g, game: g, kicker: on ? 'On now' : gameKicker(g, now), live: on };
  }

  // Each NBA team's color, by ESPN's abbreviation. Teams whose first color is black or nearly so use a lighter one of
  // theirs, so there is something to glow.
  var TEAM = { ATL: '200,16,46', BOS: '0,131,72', BKN: '120,126,138', CHA: '0,140,168', CHI: '206,17,65', CLE: '150,10,70', DAL: '0,100,177',
    DEN: '254,190,36', DET: '200,16,46', GS: '29,82,170', HOU: '206,14,45', IND: '253,187,48', LAC: '200,16,46', LAL: '110,60,170', MEM: '93,118,169',
    MIA: '172,12,52', MIL: '0,110,64', MIN: '40,110,190', NO: '180,151,90', NY: '245,132,38', OKC: '0,122,193', ORL: '1,80,181', PHI: '29,82,170',
    PHX: '229,96,32', POR: '224,58,62', SA: '150,160,170', SAC: '100,50,145', TOR: '217,18,68', UTAH: '110,50,170', WSH: '227,24,55' };
  /** The two teams' colors as CSS variables, away on the left like its logo; empty for tennis. */
  function teamColors(g) {
    if (g.league !== 'nba' || !g.away || !g.home) return '';
    var a = TEAM[g.away.abbreviation], h = TEAM[g.home.abbreviation];
    return a && h ? ' style="--away:' + a + ';--home:' + h + '"' : '';
  }

  /** Both team logos big on the right over a dark radial glow (Home hero game slide and Sports tab game heroes). */
  function gameBackdrop(g) {
    function logo(team, cls) { return team && team.logo ? '<img class="' + cls + '" src="' + esc(team.logo) + '" alt="" decoding="async">' : ''; }
    if (!(g.away && g.away.logo) && !(g.home && g.home.logo)) return '<div class="game-backdrop"></div>';   // tennis
    var colors = teamColors(g);
    return '<div class="game-backdrop' + (colors ? ' colors' : '') + '"' + colors + '>' + logo(g.away, 'away') + '<span class="at">@</span>' + logo(g.home, 'home') + '</div>';
  }

  /** Kicker, matchup, service and league, records: the text of a game hero. */
  function gameHeroText(g, kicker, live, showTime) {
    var where = (g.watch || []).map(function (w) { return WT.service(w.service).name; }).join(' or ');
    var meta = [g.leagueName || ''];
    if (showTime && !g.timeTBD) meta.push(WT.clock(new Date(g.startTime)));
    return '<div class="hero-kicker">' + esc(kicker) + (live ? '<span class="pill live">LIVE</span>' : '') + '</div>' +
      '<h1>' + esc(g.title) + '</h1>' +
      '<div class="hero-meta">' + (where ? serviceTag(g.watch[0].service) : '') + '<span>' + esc(meta.filter(Boolean).join(' \u00B7 ')) + '</span></div>' +
      (standingsLine(g) || (where ? '<p class="hero-line">On ' + esc(where) + '</p>' : ''));
  }

  function heroBackdrop(slide) {
    if (slide.day) return WT.day.backdrop(slide.day);
    if (!slide.game) return img(slide.item.thumbnailUrl, '', 1920);
    return gameBackdrop(slide.game);
  }

  function heroSlides() {
    var slides = [], seen = {};
    var game = screens.heroGame();
    if (game) slides.push(gameSlide(game));
    var day = WT.heroDay(), max = game ? 7 : 6;
    function add(show, kicker, line) {
      var key = WT.normalizeTitle(show.title);
      if (seen[key] || !show.thumbnailUrl || slides.length >= max) return;
      seen[key] = true;
      slides.push({ subject: { kind: 'show', show: show }, item: show, kicker: kicker, line: line });
    }
    function shuffled(list) {
      return list.map(function (s) { return { s: s, r: WT.dailyRank(day, s.title) }; })
        .sort(function (a, b) { return a.r - b.r; }).map(function (x) { return x.s; });
    }
    function progressLine(s) { var p = WT.displayProgress(s); return p ? 'You\u2019re on ' + p : null; }
    var lists = store.lists();
    var watching = shuffled(lists.watching), upNext = shuffled(lists.upNext);
    var resume = 'Pick up where you left off', queued = 'From your Up Next';
    lists.watching.filter(function (s) { return s.hasNewEpisodes; }).forEach(function (s) { add(s, 'New episodes', progressLine(s)); });
    watching.slice(0, 2).forEach(function (s) { add(s, resume, progressLine(s)); });
    upNext.slice(0, 3).forEach(function (s) { add(s, queued, null); });
    watching.forEach(function (s) { add(s, resume, progressLine(s)); });
    upNext.forEach(function (s) { add(s, queued, null); });
    // What today is (js/day.js): up front on a holiday, after the first show on an ordinary day.
    var today = WT.day.slide();
    if (today) slides.splice((game ? 1 : 0) + (today.day.level === 'theme' ? 0 : 1), 0, today);
    return slides;
  }

  // The heroes that page through slides: one engine for Home and Movies. Each says what its slides are, their words and their one button; `index` is the slide
  // that's up and `shown` the set it belongs to. A slide has { item: {title, thumbnailUrl}, kicker, logo?: what WT.logos
  // looks up }, or is a game.
  var HEROES = {
    watching: { index: 0, shown: [], slides: heroSlides, text: heroText, button: heroButtons },
    movies: { index: 0, shown: [], slides: movieSlides, text: movieHeroText, button: movieHeroButton }
  };
  screens.hasHero = function (tab) { return !!HEROES[tab]; };
  /** Back to the first slide: a new day's set, or a game that just took the first place. */
  screens.resetHero = function (tab) { HEROES[tab].index = 0; };

  /** How a slide's title art is looked up: [kind, title, year]; null for a game. */
  function heroLogo(slide) { return slide.game || slide.day ? null : slide.logo || ['series', slide.item.title, null]; }

  function heroText(slide) {
    if (slide.game) return gameHeroText(slide.game, slide.kicker, slide.live, !slide.live);
    if (slide.day) return WT.day.words(slide.day);
    var item = slide.item;
    var score = item.rottenTomatoesScore != null ? Math.round(item.rottenTomatoesScore) : null;
    return '<div class="hero-kicker">' + esc(slide.kicker) + '</div>' +
      WT.logos.headline('series', item.title) +
      '<div class="hero-meta">' + serviceTag(item.service) + WT.tomato(score) + '</div>' +
      (slide.line ? '<p class="hero-line">' + esc(slide.line) + '</p>' : '');
  }

  /** One button that just says Watch, since the service is named above it: OK watches, holding it opens the
   *  full menu as on every tile, Left/Right page the hero (the dots show where). */
  function heroButtons(slide) {
    if (slide.game) {
      var g = slide.game;
      var gk = nav.register(slide.subject);
      return '<div class="hero-btn f primary" data-step="heroStep" data-up="#tabs .tab.selected" data-on="game" data-hold="gameMenu" data-play="gameWatch" data-k="' + gk + '">' + gameButton(g) + '</div>';
    }
    var k = nav.register(slide.subject);
    if (slide.day) {
      return '<div class="hero-btn f primary" data-step="heroStep" data-up="#tabs .tab.selected" data-on="dayOpen" data-play="dayOpen" data-k="' + k + '">' + esc(WT.day.button(slide.day)) + '</div>';
    }
    return '<div class="hero-btn f primary" data-step="heroStep" data-up="#tabs .tab.selected" data-on="watch" data-hold="menu" data-play="play" data-k="' + k + '">\u25B6 Watch</div>';
  }

  function heroDots(count, index) {
    if (count < 2) return '';
    var d = '';
    for (var i = 0; i < count; i++) d += '<i' + (i === index ? ' class="on"' : '') + '></i>';
    return d;
  }

  function hero(tab) {
    var h = HEROES[tab], slides = h.slides();
    h.shown = slides;
    if (!slides.length) return '';
    if (h.index >= slides.length) h.index = 0;
    var slide = slides[h.index];
    function up(s) { return h.shown === slides && slides[h.index] === s; }
    if (!WT.ambient.now(slide)) {
      WT.ambient.load(slide).then(function (color) {
        if (!up(slide)) return;
        if (WT.app.tab === tab) WT.ambient.show(color);
        else if (WT.ambient.now(slide)) WT.app.drop(tab);     // drawn ahead, off the page: once more, in its color
      });
    }
    slides.forEach(function (s) {
      var l = heroLogo(s);
      if (!l) return;
      var had = WT.logos.now(l[0], l[1], l[2]);
      WT.logos.load(l[0], l[1], l[2], s === slide).then(function (logo) {
        // The one on screen was drawn before its logo was known: swap it in. The others will have theirs when they come up.
        if (had || !logo || !up(s)) return;
        if (WT.app.tab !== tab) return WT.app.drop(tab);
        var h1 = document.querySelector('#screen #hero-text h1');
        if (h1 && h1.textContent === s.item.title) h1.outerHTML = WT.logos.headline(l[0], l[1], l[2]);
      });
    });
    var amb = '<div class="amb in" style="' + WT.ambient.style(WT.ambient.now(slide)) + '"></div>';
    return '<div class="home-wash amb-stack">' + amb + '</div>' +
      '<section class="hero reveal-unit" data-scroll-top>' +
      '<div class="backdrop" id="hero-backdrop">' + heroBackdrop(slide) + '</div>' +
      '<div class="hero-tint amb-stack">' + amb + '</div>' +
      '<div class="hero-text" id="hero-text">' + h.text(slide) + '</div>' +
      '<div class="hero-buttons" id="hero-buttons">' + h.button(slide) + '</div>' +
      '<div class="hero-dots" id="hero-dots">' + heroDots(slides.length, h.index) + '</div>' +
    '</section>';
  }

  /** Moves the current tab's hero to the next suggestion in place (crossfade), keeping focus on the button. By hand
   *  (Left/Right) the words change at once and the picture follows; on its own, both wait for the picture. */
  screens.advanceHero = function (step, byHand) {
    var tab = WT.app.tab, h = HEROES[tab];
    var slides = h ? h.shown : [];
    var backdrop = document.querySelector('#screen #hero-backdrop');
    if (slides.length < 2 || !backdrop) return;
    h.index = (h.index + (step || 1) + slides.length) % slides.length;
    var at = h.index, slide = slides[at];
    if (byHand) heroWords(h, slide);
    var next = document.createElement('div');
    next.className = 'layer';
    next.innerHTML = heroBackdrop(slide);
    var pics = [].slice.call(next.querySelectorAll('img'));
    pics.forEach(function (pic) { pic.loading = 'eager'; });      // a lazy image outside the page would never load
    // Decode the 1920 px backdrop off-screen first, so the crossfade doesn't stall the remote while it decodes.
    var ready = Promise.all(pics.map(function (pic) { return pic.decode ? pic.decode().catch(function () {}) : null; }));
    var timeout = new Promise(function (resolve) { setTimeout(resolve, 3000); });
    var color = null;
    var tint = WT.ambient.load(slide).then(function (c) {
      color = c;
      // Later than the picture (a slow fetch): catch up if this slide is still the one showing.
      if (shown && WT.app.tab === tab && h.shown === slides && slides[h.index] === slide) WT.ambient.show(c);
    });
    var shown = false;
    var l = heroLogo(slide);
    var logo = l && WT.logos.load(l[0], l[1], l[2], true);
    Promise.race([Promise.all([ready, tint, logo]), timeout]).then(function () {
      if (h.shown !== slides || h.index !== at) return;   // paged on since
      if (!document.body.contains(backdrop) || WT.app.tab !== tab) { WT.app.drop(tab); return; }   // he moved to another tab meanwhile
      backdrop.appendChild(next);
      WT.day.look();
      shown = true;
      WT.ambient.show(color);
      requestAnimationFrame(function () { next.classList.add('in'); });
      setTimeout(function () { while (backdrop.children.length > 1) backdrop.removeChild(backdrop.firstChild); }, 700);
      if (!byHand) heroWords(h, slide);
    });
  };

  function heroWords(h, slide) {
    var text = document.querySelector('#screen #hero-text');
    text.classList.add('swap');
    clearTimeout(wordsTimer);
    wordsTimer = setTimeout(function () { text.innerHTML = h.text(slide); text.classList.remove('swap'); }, 180);
    var buttons = document.querySelector('#screen #hero-buttons');
    var had = buttons.contains(nav.current);
    buttons.innerHTML = h.button(slide);
    if (had) nav.focus(buttons.firstElementChild, { instant: true });
    document.querySelector('#screen #hero-dots').innerHTML = heroDots(h.shown.length, h.index);
  }
  var wordsTimer = null;

  /** True when the hero of Home or Movies is mostly scrolled away (Alex is down in the trays). */
  screens.heroHidden = function () {
    var pane = document.querySelector('#screen .home.scroll-y');
    return !pane || pane.scrollTop > 500;
  };

  /** What a tab can show, switched by pressing OK on its icon in the menu.
   *  A new one only needs an entry here. */
  screens.SWITCH = {
    watching: { title: 'Who\u2019s watching', options: WT.WATCHERS.map(function (w) { return [w.id, w.name]; }),
      value: function () { return store.watcher; } },
    weather: { title: 'Weather', options: [['now', 'Today'], ['history', 'Averages']],
      value: function () { return WT.weather.view; } },
    sports: { title: 'Sports', options: [['mine', 'Streaming'], ['standings', 'Standings'], ['all', 'All games']],
      value: function () { return screens.sportsFilter; } }
  };
  screens.switchLabel = function (tab) {
    var s = screens.SWITCH[tab], now = s && s.options.filter(function (o) { return o[0] === s.value(); })[0];
    return now ? now[1] : '';
  };

  /** Watching is the home screen: hero, app links, then horizontal trays (Continue watching, Watch later, New on YouTube, Your YouTube channels, Top 10 outside the US (Riley's view), Top 10, Up next,
   *  Waiting for next season). */
  /** Leaving and Goodnight, cards on Settings since 2026-12-31. See js/scenes.js. */
  var SCENE_ICONS = {
    leaving: '<svg class="gear-icon" viewBox="0 0 24 24" width="36" height="36" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
      '<path d="M13 4h5a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-5"/><path d="M4 12h10"/><path d="M10 8l4 4-4 4"/></svg>',
    goodnight: '<svg class="gear-icon" viewBox="0 0 24 24" width="36" height="36" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
      '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z"/></svg>'
  };
  screens.watching = function () {
    var heroHTML = hero('watching') || (!store.loaded.shows && !store.shows.length ? WAIT_HERO : '');
    var head = heroHTML + '<div class="pad' + (heroHTML ? ' under-hero' : '') + '">' + quickLinks() + '</div>';
    if (!store.loaded.shows && !store.shows.length) return '<div class="screen library home">' + head + WAIT_TRAY + '</div>';
    if (store.errors.shows && !store.shows.length) return '<div class="screen library home">' + head + placeholder('Couldn\u2019t load your shows', store.errors.shows) + '</div>';
    var l = store.lists();
    // Continue watching is everything Alex is watching: in progress first, then shows waiting on their next episode.
    var trays = showTray('Continue watching' + (store.watcher === 'together' ? '' : ' \u00B7 ' + screens.switchLabel('watching')), l.watching.concat(l.waitingForNextEpisode), function (s) {
        return { subtitle: l.watching.indexOf(s) < 0 };
      }) +
      savedRow() +
      youtubeRow() +
      channelsRow() +
      abroadTray() +
      topTray() +
      showTray('Up next', l.upNext, { subtitle: true }) +
      showTray('Waiting for next season', l.waitingForNextSeason, { subtitle: true });
    if (!trays) trays = placeholder('Nothing here yet', 'Shows you start on any service show up here after the next check.');
    return '<div class="screen library home scroll-y" data-top="100">' + head + trays +
      '<div class="pad tail-pad">' + footer() + '</div></div>';
  };

  // ------------------------------------------------------------------ Sports

  screens.sportsFilter = WT.storage.get('sportsFilter', 'mine');

  /** The game at the top of Sports: one that's on, else the next to start, his services before other channels. */
  function topGame(games, now) {
    var best = null, bestRank = null;
    games.forEach(function (g) {
      if (g.isFinal) return;
      var start = new Date(g.startTime).getTime();
      var rank = (g.watch && g.watch.length ? 0 : 1) * 1e15 + (gameOn(g, now) ? 0 : 1) * 1e14 + start;
      if (bestRank === null || rank < bestRank) { best = g; bestRank = rank; }
    });
    return best;
  }

  /** There is nothing to watch long before a game, so its hero has no button until 90 minutes before the start, when
   *  it also reaches the TV tab's hero. Ones on other channels keep Details. */
  function heroHasButton(g, now) {
    return !(g.watch && g.watch.length) || gameOn(g, now) || screens.lineupFirst(g) ||
      (!g.timeTBD && new Date(g.startTime).getTime() - now <= GAME_SOON_MS);
  }

  /** The same hero as Home's: one game across the top. */
  function sportsHero(g, now) {
    var watch = g.watch || [], on = gameOn(g, now), start = new Date(g.startTime);
    var today = WT.dayLabel(start) === 'Today';
    var kicker = today ? gameKicker(g, now) : WT.dayLabel(start) + (g.timeTBD ? '' : ' at ' + WT.clock(start));
    var up = ' data-up="#tabs .tab.selected"';
    return '<section class="hero reveal-unit" data-scroll-top><div class="backdrop">' + gameBackdrop(g) + '</div><div class="hero-shade"></div>' +
      '<div class="hero-text">' + gameHeroText(g, kicker, on, false) +
        (watch.length ? '' : '<p class="hero-line">On ' + esc((g.broadcasts || []).join(', ') || 'a local channel') + '</p>') + '</div>' +
      '<div class="hero-buttons">' + (!heroHasButton(g, now) ? '' : watch.length ?
        '<div class="hero-btn f primary"' + up + ' data-on="game" data-hold="gameMenu" data-play="gameWatch" data-k="' + nav.register({ kind: 'game', game: g }) + '">' + gameButton(g) + '</div>' :
        '<div class="hero-btn f"' + up + ' data-on="gameMenu" data-hold="gameMenu" data-play="gameMenu" data-k="' + nav.register({ kind: 'game', game: g }) + '">' + (screens.lineupFirst(g) ? 'Starting lineups' : 'Details') + '</div>') + '</div>' +
    '</section>';
  }

  /** Both conferences on one screen, West on the left and East on the right as on a map. The lines
   *  fall under 6th (straight into the playoffs) and 10th (the play-in). Nothing here takes focus. */
  function standingsScreen() {
    var s = store.standings;
    if (!s) return '<div class="screen">' + placeholder(store.errors.standings ? 'Couldn\u2019t load the standings' : 'Loading the standings\u2026', store.errors.standings) + '</div>';
    return '<div class="screen standings-page">' + [['West', 'Western Conference'], ['East', 'Eastern Conference']].map(function (c) {
      return '<section class="conf"><div class="st-row st-head"><h2>' + c[1] + '</h2><span>W-L</span><span>GB</span><span>Last 10</span><span>Streak</span></div>' +
        s[c[0]].map(function (t, i) {
          return '<div class="st-row' + (i === 5 || i === 9 ? ' cut' : '') + (i > 9 ? ' out' : '') + '"><b>' + (i + 1) + '</b>' + (t.logo ? img(t.logo, 'logo') : '<i></i>') +
            '<span class="st-name">' + esc(t.name) + '</span><span class="st-rec">' + esc(t.record) + '</span><span>' + esc(t.back === '-' ? '\u2013' : t.back) + '</span>' +
            '<span>' + esc(t.lastTen) + '</span><span class="' + (/^W/.test(t.streak) ? 'st-up' : '') + '">' + esc(t.streak) + '</span></div>';
        }).join('') + '</section>';
    }).join('') + '</div>';
  }

  screens.sports = function () {
    if (screens.sportsFilter === 'standings') return standingsScreen();
    var data = store.sports;
    if (!data) return '<div class="screen">' + (store.loaded.sports ? placeholder('Couldn\u2019t load the schedule', store.errors.sports) : WAIT_HERO + WAIT_GAMES) + '</div>';
    var now = Date.now();
    var games = (data.games || []).filter(function (g) {
      var start = new Date(g.startTime).getTime();
      return !g.isFinal || (now - start < 12 * 3600 * 1000 && WT.dayKey(new Date(start)) === WT.dayKey(new Date()));
    });
    var mine = games.filter(function (g) { return g.watch && g.watch.length; });
    var shown = screens.sportsFilter === 'mine' ? mine : games;
    var top = topGame(shown, now);
    var html = '<div class="screen sports scroll-y" data-top="100">' + (top ? sportsHero(top, now) : '') +
      '<div class="pad' + (top ? ' under-hero' : ' no-hero') + '">';
    if (!shown.length) {
      html += placeholder('No games on your services this week', 'Press OK on the Sports icon and pick All to see the ones on other channels.');
    }
    var lastDay = null;
    shown.forEach(function (g) {
      if (g === top) return;
      var start = new Date(g.startTime);
      var day = WT.dayKey(start);
      var today = WT.dayLabel(start) === 'Today';
      if (day !== lastDay) {
        if (lastDay) html += '</div>';
        var label = WT.dayLabel(start);
        if (screens.sportsFilter === 'mine' && today) {
          var others = games.filter(function (x) { return WT.dayKey(new Date(x.startTime)) === day && !(x.watch && x.watch.length); }).length;
          if (others) label += ' <span class="count">' + others + ' more on other channels</span>';
        }
        html += '<h2 class="section">' + label + '</h2><div class="games' + (today ? ' today' : '') + '">';
        lastDay = day;
      }
      // Today's other games on his services keep the hero look, two to a row; the rest stay compact rows.
      html += today && g.watch && g.watch.length ? gameHero(g, now) : gameRow(g, start);
    });
    if (lastDay) html += '</div>';
    return html + '</div></div>';
  };

  function ordinal(n) {
    var tens = n % 100;
    return n + (tens >= 11 && tens <= 13 ? 'th' : ['th', 'st', 'nd', 'rd'][n % 10] || 'th');
  }

  /** "25-15 · 3rd in West", same words as teamStandingText in lib/sports.ts. */
  function standingText(team) {
    if (!team) return '';
    var place = team.standing ? ordinal(team.standing.rank) + ' in ' + team.standing.conference : '';
    return [team.record, place].filter(Boolean).join(' \u00B7 ');
  }

  /** Each team's record and conference place, away team first like the title. Empty for tennis. */
  function standingsLine(g) {
    var parts = [g.away, g.home].map(function (team) {
      var text = standingText(team);
      return text ? '<span><b>' + esc(team.shortName) + '</b> ' + esc(text) + '</span>' : '';
    }).filter(Boolean);
    return parts.length ? '<div class="standings">' + parts.join('') + '</div>' : '';
  }

  /** Today's games on the Sports tab, each drawn like the Home hero's game slide: logos big on
   *  the right, kicker with LIVE, matchup, service, records, and Watch on the service. The whole card is one focus
   *  stop: OK watches (or opens the picker when several services carry it), hold opens the game menu. */
  function gameHero(g, now) {
    var on = gameOn(g, now);
    var watch = g.watch || [];
    var action = watch.length && !g.isFinal ? '<span class="hero-btn primary">' + gameButton(g) + '</span>' :
      g.isFinal ? '' : '<span class="quiet">' + esc((g.broadcasts || []).join(', ') || 'Not on your services') + '</span>';
    var k = nav.register({ kind: 'game', game: g });
    return '<div class="game-hero f' + (watch.length && !g.isFinal ? '' : ' plain') + (g.isFinal ? ' final' : '') +
        '" data-on="game" data-hold="gameMenu" data-play="gameWatch" data-k="' + k + '">' +
      gameBackdrop(g) + '<div class="hero-shade"></div>' +
      '<div class="gh-text">' + gameHeroText(g, gameKicker(g, now), on, false) +
        (action ? '<div class="gh-action">' + action + '</div>' : '') + '</div>' +
    '</div>';
  }

  function gameRow(g, start) {
    var status = g.isLive ? '<span class="pill live">LIVE</span>' : g.isFinal ? '<span class="pill final">Final</span>' : '';
    var time = g.timeTBD ? 'TBD' : WT.clock(start);
    var logos = (g.away && g.away.logo ? img(g.away.logo, 'logo') : '') + (g.home && g.home.logo ? img(g.home.logo, 'logo') : '');
    var watch = (g.watch || []).map(function (w) {
      return '<span class="btn">\u25B6 ' + esc(WT.service(w.service).app) + '</span>';
    }).join('');
    var k = nav.register({ kind: 'game', game: g });
    var colors = teamColors(g);
    return '<div class="game f' + (watch ? '' : ' plain') + (colors ? ' colors' : '') + '"' + colors + ' data-on="game" data-hold="gameMenu" data-play="gameWatch" data-k="' + k + '">' +
      '<div class="when">' + esc(time) + status + '</div>' +
      '<div class="logos">' + logos + '</div>' +
      '<div class="what"><div class="t">' + esc(g.title) + '</div><div class="sub">' + esc(g.leagueName || '') +
        (g.broadcasts && g.broadcasts.length ? ' · ' + esc(g.broadcasts.join(', ')) : '') + '</div>' + standingsLine(g) + '</div>' +
      '<div class="actions">' + (screens.lineupFirst(g) ? '<span class="btn">Starting lineups</span>' : watch || (g.isFinal ? '' : '<span class="quiet">' + esc((g.broadcasts || []).join(', ') || 'Not on your services') + '</span>')) + '</div>' +
    '</div>';
  }

  // ------------------------------------------------------------------ Movies (always dark)

  /** The Movies trays, laid out and worked like Home's. The two top 10s are Rotten Tomatoes'
   *  (convex/movieCharts.ts). In the theaters one everything plays its trailer, since there is nothing to stream yet. */
  function movieTrays() {
    var m = store.movies || {};
    return [
      { title: 'Top 10 streaming', kicker: 'Top 10 streaming', movies: m.topStreaming, ranked: true },
      { title: 'Top 10 in theaters', kicker: 'In theaters', movies: m.topTheaters, ranked: true, trailers: true },
      { title: 'New on your services', kicker: 'New on your services', movies: m.streaming },
      { title: 'Worth renting now', kicker: 'Worth renting', movies: m.worthRenting },
      { title: 'Still premium', kicker: 'Still premium', movies: m.premium }
    ].filter(function (t) { return (t.movies || []).length; });
  }

  screens.movies = function () {
    if (!store.movies) return '<div class="screen dark">' + (store.loaded.movies ? placeholder('Couldn\u2019t load movies', store.errors.movies) : WAIT_HERO + WAIT_TRAY) + '</div>';
    var trays = movieTrays();
    if (!trays.length) return '<div class="screen dark">' + placeholder('No movies yet', 'Movie prices are checked every few hours.') + '</div>';
    return '<div class="screen library home movies dark scroll-y" data-top="100">' + hero('movies') + trays.map(function (t) {
      return '<section class="tray reveal-unit"><h2>' + esc(t.title) + (t.ranked ? '' : ' <span class="count">' + t.movies.length + '</span>') + '</h2>' +
        '<div class="row-scroll"><div class="row">' + t.movies.map(function (movie, i) { return movieTile(movie, t, i); }).join('') + '</div></div></section>';
    }).join('') + '<div class="pad tail-pad">' + footer() + '</div></div>';
  };

  /** As on Home: OK → details, hold → the same menu, Play/Pause → straight to it. In theaters OK plays the trailer. */
  function movieTile(movie, tray, i) {
    var k = nav.register({ kind: 'movie', movie: movie });
    var open = tray.trailers ? 'movieTrailer' : 'movieOpen';
    var note = tray.trailers ? (movie.trailerUrl ? '\u25B6 Trailer' : '') :
      movie.streamingService ? runtime(movie) : moviePrice(movie);
    return '<div class="card"><div class="tile f" data-on="' + (tray.trailers ? open : 'movieMenu') + '" data-hold="movieMenu" data-play="' + open + '" data-k="' + k + '">' +
      img(movie.backdropUrl || movie.posterUrl) + (tray.ranked ? '<span class="rank">' + (i + 1) + '</span>' : '') +
      (movie.streamingService && !tray.trailers ? serviceBadge(movie.streamingService) : '') +
      (movie.droppedFrom && !movie.streamingService && !tray.ranked ? '<span class="pill drop">was ' + WT.money(movie.droppedFrom) + '</span>' : '') +
      '</div><div class="meta"><div class="title-line"><span class="t">' + esc(movie.title) + '</span></div>' +
      metaLine(movie.rottenTomatoesScore, note) + '</div></div>';
  }

  function movieYear(movie) { return Number((movie.releaseDate || '').slice(0, 4)) || movie.year || null; }
  function runtime(movie) { return movie.runtime ? Math.floor(movie.runtime / 60) + 'h ' + (movie.runtime % 60) + 'm' : ''; }
  function moviePrice(movie) {
    return movie.rentPrice != null ? 'Rent ' + WT.money(movie.rentPrice) : movie.buyPrice != null ? 'Buy ' + WT.money(movie.buyPrice) : '';
  }

  // ---- the hero: movies from every tray, a new set each day

  var MOVIE_SLIDES = 8;
  /** Goes around the trays, one movie from each, until there are eight. Each tray offers its first six with wide art
   *  that critics didn't pan, in the day's shuffled order. */
  function movieSlides() {
    var day = WT.heroDay(), seen = {}, slides = [];
    var trays = movieTrays().map(function (t) {
      var all = t.movies.map(function (movie, i) { return { movie: movie, place: i + 1 }; })
        .filter(function (e) { return e.movie.backdropUrl && (!t.trailers || e.movie.trailerUrl); });
      var good = all.filter(function (e) { return e.movie.rottenTomatoesScore == null || e.movie.rottenTomatoesScore >= 60; });
      return { tray: t, picks: (good.length ? good : all).slice(0, 6)
        .map(function (e) { e.rank = WT.dailyRank(day, e.movie.title); return e; })
        .sort(function (a, b) { return a.rank - b.rank; }) };
    });
    while (slides.length < MOVIE_SLIDES && trays.some(function (t) { return t.picks.length; })) {
      trays.forEach(function (t) {
        var e;
        do { e = t.picks.shift(); } while (e && seen[e.movie.jwId]);
        if (!e || slides.length >= MOVIE_SLIDES) return;
        seen[e.movie.jwId] = true;
        slides.push({ movie: e.movie, trailer: !!t.tray.trailers, item: { title: e.movie.title, thumbnailUrl: e.movie.backdropUrl },
          logo: ['movie', e.movie.title, movieYear(e.movie)],
          kicker: t.tray.kicker + (t.tray.ranked ? ' \u00B7 No. ' + e.place : '') });
      });
    }
    return slides;
  }

  function movieHeroText(slide) {
    var movie = slide.movie, bits = [movieYear(movie), runtime(movie)];
    if (movie.droppedFrom && !movie.streamingService) bits.push('Was ' + WT.money(movie.droppedFrom));
    return '<div class="hero-kicker">' + esc(slide.kicker) + '</div>' + WT.logos.headline.apply(null, slide.logo) +
      '<div class="hero-meta">' + (movie.streamingService && !slide.trailer ? serviceTag(movie.streamingService) : '') + WT.tomato(movie.rottenTomatoesScore) +
        '<span>' + esc(bits.filter(Boolean).join(' \u00B7 ')) + '</span></div>' +
      (movie.synopsis ? '<p class="hero-line">' + esc(movie.synopsis) + '</p>' : '');
  }

  /** One button, like Home's: it says what OK does, holding it opens the movie's menu, Left/Right page the hero. */
  function movieHeroButton(slide) {
    var movie = slide.movie, on = slide.trailer ? 'movieTrailer' : 'movieOpen';
    var label = slide.trailer ? 'Watch trailer' : movie.streamingService ? 'Watch' : moviePrice(movie) || 'Watch';
    return '<div class="hero-btn f primary" data-step="heroStep" data-up="#tabs .tab.selected" data-on="' + on + '" data-hold="movieMenu" data-play="' + on +
      '" data-k="' + nav.register({ kind: 'movie', movie: movie }) + '">\u25B6 ' + esc(label) + '</div>';
  }

  // ------------------------------------------------------------------ News (always dark)

  function newsDate(iso) {
    var d = new Date(iso + 'T12:00:00');
    var today = new Date(); today.setHours(12, 0, 0, 0);
    var days = Math.round((today - d) / 86400000);
    if (days === 0) return 'Today';
    if (days === 1) return 'Yesterday';
    return d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' });
  }

  /** Today's story, filling the screen and playing with sound as soon as the tab opens, like Dog mode.
   *  js/news.js runs it. Nothing here is registered, so the page below can be redrawn without touching the video. */
  function newsHero(video, more) {
    return '<section class="hero stage reveal-unit" data-scroll-top data-date="' + esc(video.date) + '" data-src="' + esc(video.videoUrl) + '">' +
      '<video id="news-stage" playsinline preload="none" poster="' + esc(video.posterUrl || '') + '"></video>' +
      '<div class="stage-bar">' +      // no title here: the video opens with its own, right where one would go
        '<div class="hero-btn f primary" data-up="#tabs .tab.selected" data-down="#front .fp-card.lead .fp-art||#screen .story-tile" data-step="newsSkip" data-on="newsPlay" data-play="newsPlay">\u25B6 Play</div>' +
        '<div class="stage-line"><i></i></div><div class="stage-more">' + esc(more) + ' \u25BE</div></div>' +
    '</section>';
  }

  function liveTile(c) {
    var k = nav.register({ kind: 'live', channel: c });
    var st = WT.live.state[c.id];
    var art = st && st.videoId ? '<img src="https://i.ytimg.com/vi/' + esc(st.videoId) + '/hqdefault_live.jpg" alt="" onerror="WT.artFailed(this)"><div class="live-shade"></div>' : '';
    var badge = st && st.videoId ? '<span class="pill live-badge">LIVE</span>' : '';
    var sub = st && st.videoId ? st.title : (st && c.youtube ? 'Not live right now' : c.note);
    return '<div class="card live-card reveal-unit' + (st && c.youtube && !st.videoId ? ' off' : '') + '" id="live-' + c.id + '">' +
      '<div class="tile channel f" style="--ch:' + c.color + '" data-on="liveOpen" data-hold="liveOpen" data-play="liveOpen" data-k="' + k + '">' +
        art + (st && st.videoId ? '' : '<div class="ch-name">' + esc(c.name) + '</div>') + badge + '</div>' +
      '<div class="meta"><div class="title-line"><span class="t">' + esc(c.name) + '</span></div><div class="sub one">' + esc(sub) + '</div></div></div>';
  }

  /** Updates one channel tile in place after its live lookup (no full re-render, so focus and scroll stay put). */
  screens.updateLive = function (c) {
    var old = document.getElementById('live-' + c.id);
    if (!old) return;
    var focused = old.querySelector('.focused');
    var wrap = document.createElement('div');
    wrap.innerHTML = liveTile(c);
    var fresh = wrap.firstChild;
    old.parentNode.replaceChild(fresh, old);
    if (focused) nav.focus(fresh.querySelector('.f'), { instant: true });
  };

  // The front page (2026-12-31): the day's other top stories under the video, like a newspaper's front page.
  // Pictures only and a headline each (Alex won't read stories on the TV); the graphics are drawn by the morning run.
  // Keep SECTION in step with scripts/news-video/front/cards.mjs.
  var SECTION = { World: '#ff5a4e', US: '#4f8cff', Politics: '#a970ff', Business: '#2fc78a', Tech: '#22c3e6',
    Science: '#19d3b4', Climate: '#ffb020', Weather: '#ffb020', Health: '#ff7aa8', Sports: '#ff8a2a', Culture: '#ff5fd2',
    Space: '#7a8cff', Crime: '#e0b25a', Media: '#ff5fd2' };
  screens.sectionColor = function (s) { return s.color || SECTION[s.section] || '#ff5a4e'; };

  function frontPage(front, lead) {
    var d = new Date(front.date + 'T12:00:00');
    var when = d.toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' });
    var count = front.stories.length + (lead ? 1 : 0);
    // The masthead and the top three stories scroll as one unit, coming to rest just under the menu.
    return '<section class="front" id="front"><div class="fp-first reveal-unit" data-reveal-top="128">' +
      '<header class="masthead"><h2>The Front Page</h2><div class="mh-side"><b>' + esc(when) + '</b><span>' + count + ' stories today</span></div></header>' +
      '<div class="fp-top">' + fpCard(front.stories[0], 0) +
        '<div class="fp-col">' + front.stories.slice(1, 3).map(function (s, i) { return fpCard(s, i + 1); }).join('') + '</div></div></div>' +
      '<div class="fp-grid">' + front.stories.slice(3).map(function (s, i) { return fpCard(s, i + 3); }).join('') + '</div></section>';
  }

  function fpCard(s, i) {
    var k = nav.register({ kind: 'front', index: i });
    return '<div class="fp-card' + (i === 0 ? ' lead' : i > 2 ? ' reveal-unit' : '') + '" style="--sec:' + esc(screens.sectionColor(s)) + '">' +
      '<div class="fp-art f" data-on="frontOpen" data-k="' + k + '"><img class="' + (WT.artSeen[s.imageUrl] ? '' : 'coming') + '" src="' + esc(s.imageUrl || '') + '" alt="" decoding="async" onload="WT.artIn(this)" onerror="WT.artFailed(this)"></div>' +
      '<div class="fp-text"><div class="fp-sec">' + esc(s.section) + '</div><div class="fp-head">' + esc(s.headline) + '</div>' +
      (s.gist ? '<div class="fp-gist">' + esc(s.gist) + '</div>' : '') + '</div></div>';
  }

  screens.news = function () {
    var videos = store.news || [];
    var html = '<div class="screen news dark scroll-y" data-top="100">';
    if (videos.length) {
      html += newsHero(videos[0], store.front ? store.front.stories.length + ' more stories' : 'More videos');
      if (store.front) html += frontPage(store.front, videos[0]);
      html += '<section class="shelf"><h2>Top Story videos <span class="count">' + videos.length + '</span></h2><div class="row-scroll"><div class="row">' +
        videos.map(function (v) {
          var k = nav.register({ kind: 'news', video: v });
          return '<div class="card"><div class="tile story-tile f" data-on="news" data-hold="news" data-play="news" data-k="' + k + '">' +
            img(v.posterUrl) + '<span class="pill play">\u25B6 ' + (v.durationSec ? Math.round(v.durationSec) + ' s' : 'Play') + '</span></div>' +
            '<div class="meta"><div class="title-line"><span class="t">' + esc(v.title) + '</span></div><div class="sub">' + esc(newsDate(v.date)) + '</div></div></div>';
        }).join('') + '</div></div></section>';
    } else if (store.front) {
      html += '<div class="front-only">' + frontPage(store.front, null) + '</div>';
    } else if (!store.loaded.news) {
      html += WAIT_HERO + WAIT_TRAY;
    } else {
      html += '<section class="hero news-empty"><div class="hero-text"><h1>News</h1><p class="hero-line">' +
        'No story videos yet. A new one is made every morning.' + '</p></div></section>';
    }
    [['local', 'Live \u00B7 San Francisco'], ['national', 'Live \u00B7 National'], ['international', 'Live \u00B7 International']].forEach(function (g) {
      html += '<section class="shelf"><h2>' + esc(g[1]) + '</h2><div class="row-scroll"><div class="row">' +
        WT.live.CHANNELS.filter(function (c) { return c.group === g[0]; }).map(liveTile).join('') + '</div></div></section>';
    });
    return html + '<div class="tail"></div></div>';
  };

  /** True when the News video is scrolled out of sight (it waits there then). */
  screens.newsHeroHidden = function () {
    var pane = document.querySelector('#screen .news.scroll-y');
    return !pane || pane.scrollTop > 500;
  };

  /** The story before/after `video` (step -1 = older), for Left/Right in the player. */
  screens.newsNeighbor = function (video, step) {
    var list = store.news || [];
    var i = -1;
    list.forEach(function (v, j) { if (v.date === video.date) i = j; });
    var j = i - step;   // the list is newest first
    return i >= 0 && j >= 0 && j < list.length ? list[j] : null;
  };

  // ------------------------------------------------------------------ settings

  screens.homeOn = null;     // the TV watcher's switch: true/false, null when it doesn't answer
  screens.inputList = [];

  screens.weather = function () { return WT.weather.screen(); };

  screens.dog = function () { return WT.dog.screen(); };

  /** Settings: a full screen like the other tabs. What he'd press on the way past sits on top as
   *  cards, then this app's own settings and the TV's other inputs. */
  var PAD_ICON = '<svg class="gear-icon" viewBox="0 0 32 32" width="38" height="38" aria-hidden="true"><path d="M10 8.5h12a7.6 7.6 0 0 1 7.400 5.900l1.400 6.200a4.200 4.200 0 0 1-7.400 3.600L20.900 21h-9.800l-2.500 3.200a4.200 4.200 0 0 1-7.400-3.600l1.400-6.200A7.600 7.600 0 0 1 10 8.500z" fill="#7a5cff"/>' +
    '<path d="M10.500 12.800v5.400M7.800 15.500h5.400" stroke="#fff" stroke-width="2.200" stroke-linecap="round"/><circle cx="20.800" cy="17.200" r="1.700" fill="#ffc247"/><circle cx="24" cy="14" r="1.700" fill="#ff5a6e"/></svg>';
  var TV_ICON = '<svg class="gear-icon" viewBox="0 0 24 24" width="36" height="36" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    '<rect x="2.5" y="4" width="19" height="13" rx="2"/><path d="M8 21h8M7 8.500h5M16 8.500h1M7 12.500h1M12 12.500h5"/><circle cx="14" cy="8.500" r="1.500"/><circle cx="10" cy="12.500" r="1.500"/></svg>';
  screens.settings = function () {
    function card(on, label, note, icon, tone, value) {
      return '<div class="set-card f ' + tone + '" data-on="' + on + '"' + (value ? ' data-k="' + nav.register(value) + '"' : '') + '>' +
        icon + '<b>' + label + '</b><span>' + note + '</span></div>';
    }
    function row(on, label, note, value) {
      return '<div class="row-btn f" data-on="' + on + '"' + (value ? ' data-k="' + nav.register(value) + '"' : '') + '>' + label + '<span>' + esc(note) + '</span></div>';
    }
    var inputs = screens.inputList.filter(function (i) { return i.number !== 1; });      // that's Play games
    return '<div class="screen settings"><div class="set-wrap">' +
      '<div class="set-cards">' +
        card('games', 'Play games', 'Switches to HDMI 1', PAD_ICON, 'play') +
        card('systemSettings', 'TV settings', 'Samsung\u2019s own menu', TV_ICON, 'system') +
      '</div><div class="set-cols"><section><h2 class="section">Watch Tonight</h2><div class="list">' +
        row('homeToggle', 'Open Watch Tonight after Home', screens.homeOn == null ? 'Unavailable' : screens.homeOn ? 'On' : 'Off') +
        row('trailersToggle', 'YouTube videos', WT.trailers.inApp() ? 'Play here' : 'Open in YouTube') +
        row('refresh', 'Refresh now', store.lastRefresh ? 'Updated ' + WT.clock(new Date(store.lastRefresh)) : '') +
        row('lab', 'Test streaming links', '') +
      '</div></section>' +
      (inputs.length ? '<section><h2 class="section">Other inputs</h2><div class="list">' + inputs.map(function (i) {
        return row('openInput', 'HDMI ' + i.number, i.connected ? 'Connected' : '', i);
      }).join('') + '</div></section>' : '') +
      '</div><p class="set-foot">Version ' + esc(WT.VERSION) + '</p></div></div>';
  };

  // Fallback samples for a service with nothing usable on Alex's lists.
  var LAB_SAMPLES = {
    netflix: { title: 'Seinfeld', appUrl: 'https://www.netflix.com/title/70153373' },
    prime: { title: 'Spider-Noir', appUrl: 'aiv://aiv/detail?gti=amzn1.dv.gti.984c26f8-021f-4d28-a4ce-ea78b10ff952' },
    disney: { title: 'The Lowdown', appUrl: 'https://www.disneyplus.com/play/077aa8a2-135e-4aa0-a68c-722f119690c3' },
    max: { title: 'The Gilded Age', appUrl: 'https://www.hbomax.com/show/2537da31-ff99-4195-a53e-e0e1ddb1d67e' },
    peacock: { title: 'The Day of the Jackal', appUrl: 'https://www.peacocktv.com/watch/asset/tv/the-day-of-the-jackal/9162023' },
    paramount: { title: 'MobLand', appUrl: 'https://www.paramountplus.com/shows/mobland/' },
    appletv: { title: 'Cape Fear', appUrl: 'https://tv.apple.com/us/show/cape-fear/umc.cmc.377zdzwefgtzkvykexeca9qrc' }
  };
  var LAB_ORDER = ['netflix', 'prime', 'disney', 'max', 'peacock', 'paramount', 'appletv'];
  var VERDICT = { episode: '\u2713 right episode', show: '\u2713 right show', app: '\u2717 front page', none: '\u2717 nothing' };

  /** A show on Alex's lists whose link has the most for that service to go on (Watching first). */
  function labShow(service) {
    var best = null, bestScore = -1;
    (WT.store.shows || []).forEach(function (s) {
      if (!s.appUrl || WT.launch.serviceFor(s.appUrl, s.service) !== service) return;
      var rank = { watching: 2, up_next: 1 }[s.status];
      if (rank == null) return;
      var ids = WT.launch.ids(service, s.appUrl), n = 0;
      for (var k in ids) if (ids[k]) n++;
      var score = n * 10 + rank;
      if (score > bestScore) { best = s; bestScore = score; }
    });
    return best || LAB_SAMPLES[service];
  }

  /** Streaming link test bench: each service × form on one of Alex's own shows, with what he said happened. */
  screens.lab = function (installed) {
    var results = WT.storage.get('launch.results', {});
    var html = '<div class="pad narrow"><h2 class="section">Test streaming links</h2>' +
      '<p class="lab-note">Pick a row and see where the app lands, then press Home. Watch Tonight asks what you saw, and a ' +
      'form that opens the right show becomes the one Watch uses. Leave each app on its own home screen first, so a ' +
      'resume isn\u2019t mistaken for a link.</p><div class="list">';
    var fresh = '', tried = '';   // untested rows first, so there's no hunting for what's left
    LAB_ORDER.forEach(function (service) {
      var show = labShow(service);
      var ok = WT.storage.get('launch.ok.' + service, null);
      WT.launch.forms(service, show.appUrl).forEach(function (f, i) {
        if (f.data == null) return;   // plain open is what Watch already falls back to
        var k = nav.register({ service: service, form: f, title: show.title });
        var said = results[service + ':' + f.key];
        var row = '<div class="row-btn f" data-on="labTry" data-k="' + k + '" id="lab-' + service + '-' + f.key + '">' +
          esc(WT.service(service).app) + ' \u00B7 ' + esc(show.title) + ' \u00B7 ' + (i + 1) + '. ' + esc(f.label) +
          (f.key === ok ? ' \u2605' : '') +
          '<span>' + esc(said ? VERDICT[said.verdict] : (f.data || '').slice(0, 60)) + '</span></div>';
        if (said) tried += row; else fresh += row;
      });
    });
    html += fresh + (tried ? '</div><h2 class="section">Already tested</h2><div class="list">' + tried : '');
    var dk = nav.register({ video: 'Ce0RQq-rjPk' });
    html += '<div class="row-btn f" data-on="labDial" data-k="' + dk + '">YouTube \u00B7 DIAL<span>POST v=Ce0RQq-rjPk to this TV\u2019s cast server</span></div>';
    html += '<div class="row-btn f" data-on="labReset" data-k="' + nav.register(null) + '">Forget these results<span>Watch goes back to the defaults</span></div>';
    html += '</div><h2 class="section">Apps on this TV</h2><div class="apps">' +
      (installed || []).map(function (a) { return '<div>' + esc(a.name) + ' <span>' + esc(a.id) + '</span></div>'; }).join('') +
      '</div></div>';
    return html;
  };

  /** The question after a test launch. */
  screens.labVerdict = function (t) {
    var app = esc(WT.service(t.service).app), title = esc(t.title);
    var html = '<div class="sheet-head"><div class="sheet-title"><h2>Where did ' + app + ' land?</h2>' +
      '<div class="sheet-facts">Test: ' + title + ' \u00B7 ' + esc(t.label) + '</div></div></div><div class="sheet-group">';
    [['episode', 'Playing or ready on the right episode'], ['show', 'On ' + title + '\u2019s page'],
      ['app', 'Just ' + app + '\u2019s front page'], ['none', 'Nothing opened']].forEach(function (v, i) {
      html += '<div class="sheet-btn f' + (i === 0 ? ' primary' : '') + '" data-on="labVerdict" data-k="' +
        nav.register({ test: t, verdict: v[0] }) + '">' + esc(v[1]) + '</div>';
    });
    return html + '</div>';
  };
})();
