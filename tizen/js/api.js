/* Data: the same Convex HTTP API and Next.js routes the Apple apps read. Convex needs the API key, which
 * tools/build.sh puts in js/key.js (not in git). */
(function () {
  var API = 'https://your-deployment.convex.site';
  var WEB = 'https://tv.example.com';

  /** Adds the API key to the headers of a call to Convex. Never use it for another address. */
  WT.addKey = function (headers) {
    if (window.WT_API_KEY) headers.Authorization = 'Bearer ' + window.WT_API_KEY;
    return headers;
  };

  function request(method, url, body) {
    var options = { method: method, headers: { Accept: 'application/json' } };
    if (url.indexOf(API + '/') === 0) WT.addKey(options.headers);
    if (body !== undefined) {
      options.headers['Content-Type'] = 'application/json';
      options.body = JSON.stringify(body);
    }
    return fetch(url, options).then(function (res) {
      if (!res.ok) {
        return res.text().then(function (text) {
          var message = 'HTTP ' + res.status;
          try { var j = JSON.parse(text); if (j && j.error) message = j.error; } catch (e) { /* not JSON */ }
          throw new Error(message);
        });
      }
      var type = res.headers.get('content-type') || '';
      return type.indexOf('json') >= 0 ? res.json() : res.text();
    });
  }

  var store = {
    shows: WT.storage.get('shows', []),
    movies: null,
    topShows: WT.storage.get('topShows', null),   // GET /api/top-shows: { checkedAt, shows }, best first (lib/topShows.ts)
    topAbroad: WT.storage.get('topAbroad', null), // GET /api/top-abroad, the same shape: Riley's tray (lib/topAbroad.ts)
    sports: null,
    lineups: {},            // GET /api/lineups: game id -> { away, home }, once a team has announced its starters
    standings: null,        // NBA: {West: [team], East: [team]}, best first
    news: [],
    front: null,             // GET /news/front: { date, stories: [{ headline, gist, section, color, source, imageUrl }] }
    // GET /youtube per account: { configured, connected, videos, saved }. The one on screen is `store.youtube()`.
    youtubeBy: { alex: WT.storage.get('youtube', null), riley: WT.storage.get('youtube.riley', null) },
    watcher: WT.storage.get('watcher', 'together'),
    loaded: { shows: false, movies: false, sports: false },
    errors: {},
    decisions: {},           // normalized title → status set from a tile this session (before the refresh lands)
    listeners: [],
    lastRefresh: 0
  };
  WT.store = store;

  /** True when `value` serializes the same as the last value seen under `key` (and remembers it). */
  var lastJSON = {};
  function unchanged(key, value) {
    var json = JSON.stringify(value);
    var same = lastJSON[key] === json;
    lastJSON[key] = json;
    return same;
  }

  store.onChange = function (fn) { store.listeners.push(fn); };
  function changed(what) {
    store.listeners.forEach(function (fn) { try { fn(what); } catch (e) { WT.log('listener', e); } });
  }
  store.emit = changed;

  store.refreshShows = function () {
    return request('GET', API + '/shows').then(function (rows) {
      rows = Array.isArray(rows) ? rows : [];
      store.lastRefresh = Date.now();
      // Most refreshes bring nothing new: skip the re-render (it rebuilds every tile) and the localStorage write.
      var json = JSON.stringify(rows);
      var same = store.loaded.shows && !store.errors.shows && json === store.showsJSON;
      store.shows = rows;
      store.showsJSON = json;
      store.loaded.shows = true;
      store.errors.shows = null;
      if (same) return;
      WT.storage.set('shows', store.shows);
      changed('shows');
    }).catch(function (e) { store.errors.shows = e.message; changed('shows'); });
  };

  store.refreshMovies = function () {
    return request('GET', API + '/movies').then(function (m) {
      var same = store.movies && !store.errors.movies && unchanged('movies', m);
      store.movies = m; store.loaded.movies = true; store.errors.movies = null;
      if (!same) changed('movies');
    }).catch(function (e) { store.errors.movies = e.message; store.loaded.movies = true; changed('movies'); });
  };

  /** A ranked list of shows from the website. A failure keeps the last one, up to a week (see `ranked`). */
  function refreshChart(name, path) {
    return request('GET', WEB + path).then(function (t) {
      if (!t || !(t.shows || []).length || (store[name] && store[name].checkedAt === t.checkedAt)) return;
      store[name] = t;
      WT.storage.set(name, t);
      changed(name);
    }).catch(function (e) { WT.log(name, e.message); });
  }
  /** The most popular shows on Alex's services. */
  store.refreshTopShows = function () { return refreshChart('topShows', '/api/top-shows'); };
  /** The most popular shows from outside the US, for Riley's view. */
  store.refreshTopAbroad = function () { return refreshChart('topAbroad', '/api/top-abroad'); };

  /** NBA standings straight from ESPN (public, open to any origin; the same source as the records on the game cards). */
  store.refreshStandings = function () {
    return request('GET', 'https://site.api.espn.com/apis/v2/sports/basketball/nba/standings').then(function (r) {
      var out = {};
      (r.children || []).forEach(function (c) {
        out[c.abbreviation || String(c.name).replace(/ern Conference$/, '')] = ((c.standings || {}).entries || []).map(function (e) {
          var stat = {};
          (e.stats || []).forEach(function (s) { stat[s.name] = s; });
          function text(name) { return stat[name] && stat[name].displayValue || ''; }
          return { rank: stat.playoffSeed ? stat.playoffSeed.value : 99, name: e.team.shortDisplayName, abbreviation: e.team.abbreviation,
            logo: e.team.logos && e.team.logos[0] ? e.team.logos[0].href : '', record: text('wins') + '-' + text('losses'),
            back: text('gamesBehind'), lastTen: text('Last Ten Games'), streak: text('streak') };
        }).sort(function (a, b) { return a.rank - b.rank; });
      });
      if (!(out.West || []).length || !(out.East || []).length) throw new Error('ESPN sent no standings.');
      var same = !store.errors.standings && JSON.stringify(out) === JSON.stringify(store.standings);
      store.standings = out; store.errors.standings = null;
      if (!same) changed('standings');
    }).catch(function (e) { store.errors.standings = e.message; changed('standings'); });
  };

  store.refreshSports = function () {
    return request('GET', WEB + '/api/sports').then(function (s) {
      var same = store.sports && !store.errors.sports && unchanged('sports', s);
      store.sports = s; store.loaded.sports = true; store.errors.sports = null;
      if (!same) changed('sports');
    }).catch(function (e) { store.errors.sports = e.message; store.loaded.sports = true; changed('sports'); });
  };

  /** Tonight's announced NBA starters (lib/lineups.ts). A failure keeps the ones already here. */
  store.refreshLineups = function () {
    return request('GET', WEB + '/api/lineups').then(function (r) {
      var games = (r && r.games) || {};
      if (JSON.stringify(games) === JSON.stringify(store.lineups)) return;
      store.lineups = games;
      changed('lineups');
    }).catch(function (e) { WT.log('lineups', e.message); });
  };

  store.refreshNews = function () {
    return request('GET', API + '/news?limit=30').then(function (n) {
      n = Array.isArray(n) ? n : (n && n.videos) || [];
      var same = unchanged('news', n);
      store.news = n;
      if (!same) changed('news');
    }).catch(function () { /* the News tile just stays hidden */ }).then(store.refreshFront);
  };

  /** The News front page: the day's other top stories, made by the same morning run as the video. */
  store.refreshFront = function () {
    return request('GET', API + '/news/front').then(function (r) {
      var f = r && r.front && r.front.stories && r.front.stories.length ? r.front : null;
      var same = unchanged('front', f);
      store.front = f;
      if (!same) changed('news');
    }).catch(function () { /* the front page just stays hidden */ });
  };

  /** Riley's view shows Riley's YouTube; Alex's and Together show Alex's. */
  store.youtubeAccount = function () { return store.watcher === 'riley' ? 'riley' : 'alex'; };
  store.youtube = function () { return store.youtubeBy[store.youtubeAccount()]; };

  function youtubeURL(path, account) { return API + '/youtube' + path + (account === 'riley' ? (path.indexOf('?') < 0 ? '?' : '&') + 'account=riley' : ''); }

  function refreshYouTubeOf(account) {
    var key = account === 'riley' ? 'youtube.riley' : 'youtube';
    return request('GET', youtubeURL('?limit=100', account)).then(function (y) {
      var same = unchanged(key, y);
      store.youtubeBy[account] = y;
      if (same) return;
      WT.storage.set(key, y);
      if (account === store.youtubeAccount()) changed('youtube');
    }).catch(function () { /* keep the last row; it just goes stale */ });
  }
  /** Both accounts, so that switching views doesn't wait. */
  store.refreshYouTube = function () { return Promise.all([refreshYouTubeOf('alex'), refreshYouTubeOf('riley')]); };

  /** The channels the account on screen subscribes to that put something up in the last two weeks, latest first (at most 40). They come
   *  out of the videos already here, which are newest first with up to two per channel. */
  store.youtubeChannels = function () {
    var seen = {}, out = [];
    ((store.youtube() && store.youtube().videos) || []).forEach(function (v) {
      if (!v.channelId) return;
      if (seen[v.channelId]) { seen[v.channelId].videos.push(v); return; }
      out.push(seen[v.channelId] = { channelId: v.channelId, title: v.channelTitle, publishedAt: v.publishedAt, videos: [v],
        logoUrl: WEB + '/api/youtube-channel?logo=1&id=' + v.channelId });
    });
    return out.slice(0, 40);
  };

  /** A channel's last 30 or so videos (lib/youtubeChannel.ts), kept for 10 minutes. */
  var channelPages = {};
  store.youtubeChannel = function (id) {
    var kept = channelPages[id];
    if (kept && Date.now() - kept.at < 10 * 60 * 1000) return Promise.resolve(kept.page);
    return request('GET', WEB + '/api/youtube-channel?id=' + id).then(function (page) {
      channelPages[id] = { at: Date.now(), page: page };
      return page;
    });
  };

  /** Google sign-in for the YouTube row: POST starts it (a code to show), GET polls until its owner finishes on a phone. */
  store.startYouTubeConnect = function (account) { return request('POST', youtubeURL('/connect', account), {}); };
  store.pollYouTubeConnect = function (account) { return request('GET', youtubeURL('/connect', account)); };

  store.refreshAll = function () {
    return Promise.all([store.refreshShows(), store.refreshMovies(), store.refreshSports(), store.refreshLineups(), store.refreshStandings(), store.refreshNews(), store.refreshYouTube(), store.refreshTopShows(), store.refreshTopAbroad()]);
  };

  store.setWatcher = function (watcher) {
    store.watcher = watcher;
    WT.storage.set('watcher', watcher);
    changed('shows');
  };

  // ---------------------------------------------------------------- lists (WatchTonightKit ShowLists/ShowSorting)

  function createdNewest(a, b) {
    if (a._creationTime !== b._creationTime) return b._creationTime - a._creationTime;
    return a.title.localeCompare(b.title);
  }
  function createdOldest(a, b) {
    if (a._creationTime !== b._creationTime) return a._creationTime - b._creationTime;
    return a.title.localeCompare(b.title);
  }
  function byRecent(key) {
    return function (a, b) {
      var d = (b[key] || 0) - (a[key] || 0);
      return d !== 0 ? d : createdNewest(a, b);
    };
  }
  function starredFirst(fallback) {
    return function (a, b) {
      var sa = a.isStarred === true, sb = b.isStarred === true;
      if (sa !== sb) return sa ? -1 : 1;
      if (sa && sb) { var d = (b.starredAt || 0) - (a.starredAt || 0); if (d !== 0) return d; }
      return fallback(a, b);
    };
  }
  function byUpcoming(a, b) {
    var ad = a.nextEpisodeAirDate || '', bd = b.nextEpisodeAirDate || '';
    if (ad && bd) return ad !== bd ? (ad < bd ? -1 : 1) : createdOldest(a, b);
    if (ad) return -1;
    if (bd) return 1;
    return byRecent('statusChangedAt')(a, b);
  }

  store.lists = function () {
    var visible = store.shows.filter(function (s) {
      return WT.effectiveStatus(s) && WT.effectiveWatcher(s) === store.watcher;
    });
    function bucket(status) { return visible.filter(function (s) { return WT.effectiveStatus(s) === status; }); }
    return {
      watching: bucket('watching').sort(starredFirst(byRecent('lastProgressAt'))),
      waitingForNextEpisode: bucket('waiting_for_next_episode').sort(byUpcoming),
      upNext: bucket('up_next').sort(starredFirst(createdNewest)),
      waitingForNextSeason: bucket('waiting_for_next_season').sort(byUpcoming)
    };
  };

  store.showByID = function (id) {
    for (var i = 0; i < store.shows.length; i++) if (store.shows[i]._id === id) return store.shows[i];
    return null;
  };

  /** A list row with the same normalized title as a What's New tile (any watcher). */
  store.libraryShow = function (title) {
    var key = WT.normalizeTitle(title);
    for (var i = 0; i < store.shows.length; i++) if (WT.normalizeTitle(store.shows[i].title) === key) return store.shows[i];
    return null;
  };

  // On a list for any of these, a show isn't news to him: he's watching it, has seen it, or has said no.
  var NOT_IN_TOP = { watching: 1, waiting_for_next_episode: 1, waiting_for_next_season: 1, completed: 1, abandoned: 1, not_interested: 1 };
  var TOP_STALE_MS = 7 * 24 * 3600 * 1000;

  /** The Top 10 tray: the chart without what's on those lists, whoever is watching it. */
  store.topTen = function () { return ranked(store.topShows, store.shows); };

  /** Riley's tray of shows from outside the US. Only her lists and the shared ones count: one Alex has turned down is
   *  still news to her. */
  store.topTenAbroad = function () {
    return ranked(store.topAbroad, store.shows.filter(function (s) { return WT.effectiveWatcher(s) !== 'alex'; }));
  };

  /** The first ten of a chart that aren't on those lists, as [{ tile, show, upNext }]. `show` is its row in `rows`, if
   *  it has one. */
  function ranked(top, rows) {
    var out = [];
    // Without his lists there is no telling what he already watches.
    if (!top || !store.shows.length || Date.now() - top.checkedAt > TOP_STALE_MS) return out;
    var mine = rows.map(function (s) { return { show: s, key: WT.normalizeTitle(s.title), status: WT.effectiveStatus(s) }; });
    top.shows.forEach(function (t) {
      if (out.length >= 10) return;
      var keys = [WT.normalizeTitle(t.title), WT.normalizeTitle(t.otherTitle || t.title)];
      var rows = mine.filter(function (m) {
        // His lists name a season where the chart names the series: "Monster: The Lizzie Borden Story".
        return keys.indexOf(m.key) >= 0 || (m.show.service === t.service && m.show.title.indexOf(t.title + ': ') === 0);
      });
      var decided = rows.length ? null : store.decisions[keys[0]];   // just added from this tray
      if (NOT_IN_TOP[decided] || rows.some(function (m) { return NOT_IN_TOP[m.status]; })) return;
      var queued = rows.filter(function (m) { return m.status === 'up_next'; })[0];
      var row = queued || rows[0];
      out.push({ tile: t, show: row ? row.show : null, upNext: !!queued || decided === 'up_next' });
    });
    return out;
  }

  // ---------------------------------------------------------------- mutations

  function patch(show, fields, optimistic, summary) {
    var body = { title: show.title, service: show.service };
    for (var k in fields) body[k] = fields[k];
    var before = {};
    for (var key in optimistic) { before[key] = show[key]; show[key] = optimistic[key]; }
    changed('shows');
    return request('POST', API + '/update-shows', { patches: [body] }).then(function () {
      WT.notice(summary);
      return store.refreshShows();
    }).catch(function (e) {
      for (var key in before) show[key] = before[key];
      changed('shows');
      WT.notice('Couldn\u2019t update ' + show.title + ': ' + e.message, true);
    });
  }

  store.setStatus = function (show, status) {
    var fields = { status: status };
    var optimistic = { status: status, statusChangedAt: Date.now() };
    if (show.isStarred && !WT.STAR_ELIGIBLE[status]) { fields.isStarred = false; optimistic.isStarred = false; }
    return patch(show, fields, optimistic, 'Moved ' + show.title + ' to ' + WT.STATUS[status]);
  };

  store.setWatcher_ = function (show, watcher) {
    var name = WT.WATCHERS.filter(function (w) { return w.id === watcher; })[0].name;
    return patch(show, { watcher: watcher }, { watcher: watcher }, show.title + ' is now ' + name + '\u2019s');
  };

  store.setStarred = function (show, starred) {
    return patch(show, { isStarred: starred }, { isStarred: starred, starredAt: starred ? Date.now() : show.starredAt },
      (starred ? 'Starred ' : 'Unstarred ') + show.title);
  };

  /** Star: a show that can't hold a star moves to Up Next first (ShowStore.star). */
  store.star = function (show) {
    if (WT.STAR_ELIGIBLE[WT.effectiveStatus(show)]) return store.setStarred(show, true);
    return store.setStatus(show, 'up_next').then(function () {
      var current = store.showByID(show._id);
      if (current && WT.STAR_ELIGIBLE[WT.effectiveStatus(current)]) return store.setStarred(current, true);
    });
  };

  /** Adds a tile that isn't on any list yet (POST /add-show). */
  store.addTile = function (tile, status, starred) {
    var key = WT.normalizeTitle(tile.title);
    store.decisions[key] = status;
    changed('shows');
    var body = {
      title: tile.title,
      service: tile.service,
      progress: status === 'completed' ? 'Watched' : 'Not started',
      status: status
    };
    if (tile.thumbnailUrl) body.thumbnailUrl = tile.thumbnailUrl;
    if (tile.appUrl) body.appUrl = tile.appUrl;
    if (tile.trailerUrl) body.trailerUrl = tile.trailerUrl;
    if (tile.watcher) body.watcher = tile.watcher;
    if (starred && WT.STAR_ELIGIBLE[status]) body.isStarred = true;
    return request('POST', API + '/add-show', body).then(function () {
      WT.notice('Added ' + tile.title + ' to ' + WT.STATUS[status]);
      return store.refreshShows();
    }).catch(function (e) {
      delete store.decisions[key];
      changed('shows');
      WT.notice('Couldn\u2019t add ' + tile.title + ': ' + e.message, true);
    });
  };

  store.dismissMovie = function (movie) {
    return request('POST', API + '/movies/dismiss', { jwId: movie.jwId, dismissed: true }).then(function () {
      WT.notice('Hid ' + movie.title);
      return store.refreshMovies();
    }).catch(function (e) { WT.notice('Couldn\u2019t hide ' + movie.title + ': ' + e.message, true); });
  };
})();
