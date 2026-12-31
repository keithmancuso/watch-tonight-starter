/* Watch Tonight for Samsung TV — shared helpers. Plain scripts (no build step) so the .wgt runs as-is on Tizen. */
var WT = window.WT || {};
window.WT = WT;

WT.esc = function (value) {
  return String(value == null ? '' : value)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
};

/** Mirrors `ShowTitle.normalize` in WatchTonightKit: lowercased, accents and a leading "the " dropped, & → and. */
WT.normalizeTitle = function (title) {
  var s = String(title || '').toLowerCase();
  if (s.normalize) s = s.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  s = s.replace(/&/g, ' and ');
  if (s.indexOf('the ') === 0) s = s.slice(4);
  return s.replace(/[^a-z0-9]/g, '');
};

/** Today's date in Pacific time (yyyy-mm-dd): the Watching hero changes its picks when this does (`WatchingHeroSlide.day`). */
WT.heroDay = function (now) {
  var d = now || new Date();
  try {
    var parts = {};
    new Intl.DateTimeFormat('en-US', { timeZone: 'America/Los_Angeles', year: 'numeric', month: '2-digit', day: '2-digit' })
      .formatToParts(d).forEach(function (p) { parts[p.type] = p.value; });
    if (parts.year && parts.month && parts.day) return parts.year + '-' + parts.month + '-' + parts.day;
  } catch (e) { /* no time zone data: fall back to the TV's own date */ }
  var m = d.getMonth() + 1, day = d.getDate();
  return d.getFullYear() + '-' + (m < 10 ? '0' : '') + m + '-' + (day < 10 ? '0' : '') + day;
};

/** Stable per-day shuffle key for a title: FNV-1a (32-bit) of "day|normalized title". Same in Swift (`WatchingHeroSlide.rank`). */
WT.dailyRank = function (day, title) {
  var s = day + '|' + WT.normalizeTitle(title), h = 0x811c9dc5;
  for (var i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 0x01000193) >>> 0; }
  return h >>> 0;
};

WT.SERVICES = {
  netflix: { name: 'Netflix', app: 'Netflix', color: '#FB2C36' },
  max: { name: 'Max', app: 'HBO Max', color: '#2B7FFF' },
  disney: { name: 'Disney+', app: 'Disney+', color: '#2B7FFF' },
  hulu: { name: 'Hulu', app: 'Hulu', color: '#1CE783' },
  peacock: { name: 'Peacock', app: 'Peacock', color: '#B45309' },
  paramount: { name: 'Paramount+', app: 'Paramount+', color: '#51A2FF' },
  prime: { name: 'Prime Video', app: 'Prime Video', color: '#0E7490' },
  appletv: { name: 'Apple TV+', app: 'Apple TV', color: '#525252' },
  starz: { name: 'Starz', app: 'STARZ', color: '#B98CEA' },
  youtube: { name: 'YouTube', app: 'YouTube', color: '#FF0033' },
  spotify: { name: 'Spotify', app: 'Spotify', color: '#1ED760' },
  tvplus: { name: 'Samsung TV Plus', app: 'Samsung TV Plus', color: '#1428A0' },
  recommendations: { name: 'Recommended', app: 'Recommended', color: '#737373' }
};

WT.service = function (id) {
  return WT.SERVICES[id] || { name: id ? id.charAt(0).toUpperCase() + id.slice(1) : 'Unknown', app: id || 'the app', color: '#737373' };
};

/** For a chart show that none of the services here has: who does have it in the US, if anyone. */
WT.whereElse = function (tile) { return tile.elsewhere ? 'On ' + tile.elsewhere : 'Not in the US'; };

WT.STATUS = {
  watching: 'Watching',
  up_next: 'Up Next',
  waiting_for_next_episode: 'Waiting for Next Episode',
  completed: 'Completed',
  waiting_for_next_season: 'Waiting for Next Season',
  abandoned: 'Abandoned',
  not_interested: 'Not Interested',
  recommended: 'Recommended'
};

/** Order of the Move to list in every show menu (`ShowStatus.actionMenuOrder`). */
WT.MENU_STATUSES = ['watching', 'up_next', 'waiting_for_next_episode', 'waiting_for_next_season', 'completed', 'abandoned', 'not_interested'];
WT.STAR_ELIGIBLE = { watching: true, up_next: true, waiting_for_next_episode: true };
WT.QUEUED = { up_next: true, waiting_for_next_season: true, recommended: true };

WT.WATCHERS = [
  { id: 'together', name: 'Together' },
  { id: 'alex', name: 'Alex' },
  { id: 'riley', name: 'Riley' }
];

WT.menuStatusName = function (status) {
  return status === 'completed' ? 'Completed (Already Watched)' : WT.STATUS[status];
};

WT.effectiveStatus = function (show) { return WT.STATUS[show.status] ? show.status : (show.status ? null : 'watching'); };
WT.effectiveWatcher = function (show) { return show.watcher || 'together'; };

/** Rotten Tomatoes score: the dedicated field, else a legacy "RT: 89%" progress. */
WT.ratingPercent = function (show) {
  if (show.rottenTomatoesScore != null) return Math.round(show.rottenTomatoesScore);
  var m = /^RT: (\d+)%/.exec(show.progress || '');
  return m ? Number(m[1]) : null;
};

WT.tomato = function (percent) {
  if (percent == null) return '';
  var fresh = percent >= 60;
  return '<span class="rt ' + (fresh ? 'fresh' : 'rotten') + '"><i></i>' + percent + '%</span>';
};

WT.displayProgress = function (show) {
  var p = (show.progress || '').trim();
  if (!p || /^not started$/i.test(p) || /^RT: /.test(p)) return null;
  return p;
};

var MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
var DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
var LONG_DAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/** yyyy-MM-dd → "Today" / "Tomorrow" / "Thu" (this week) / "Sep 4". */
WT.relativeDay = function (ymd) {
  if (!ymd) return null;
  var parts = ymd.split('-').map(Number);
  if (parts.length !== 3) return null;
  var date = new Date(parts[0], parts[1] - 1, parts[2]);
  var today = new Date(); today.setHours(0, 0, 0, 0);
  var days = Math.round((date - today) / 86400000);
  if (days === 0) return 'Today';
  if (days === 1) return 'Tomorrow';
  if (days > 1 && days < 7) return DAYS[date.getDay()];
  var label = MONTHS[date.getMonth()] + ' ' + date.getDate();
  if (date.getFullYear() !== today.getFullYear()) label += ', ' + date.getFullYear();
  return label;
};

/** Season number from nextEpisodeCode: "S6 E1" / "S5 · Confirmed" → 6 / 5; "Unknown" → null. */
WT.returnSeason = function (code) {
  var m = /^\s*S(\d+)/i.exec(code || '');
  return m ? Number(m[1]) : null;
};

/**
 * Waiting for Next Season always gets a line: "Returns Mar 17, 2027 · Season 2",
 * "Season 5 confirmed · No date yet", or "No return news yet". Most of these shows
 * carry only the season in nextEpisodeCode ("S5 · Confirmed"), with no air date.
 */
WT.returnLine = function (show) {
  var day = WT.relativeDay(show.nextEpisodeAirDate);
  var season = WT.returnSeason(show.nextEpisodeCode);
  if (day) return 'Returns ' + day + (season ? ' · Season ' + season : '');
  if (season) return 'Season ' + season + ' confirmed · No date yet';
  return 'No return news yet';
};

WT.nextEpisodeLine = function (show) {
  if (show.status === 'waiting_for_next_season') return WT.returnLine(show);
  var day = WT.relativeDay(show.nextEpisodeAirDate);
  if (!day) return null;
  return (show.nextEpisodeCode ? 'Next: ' + show.nextEpisodeCode + ' · ' : 'Next episode ') + day;
};

WT.dayKey = function (date) {
  return date.getFullYear() + '-' + (date.getMonth() + 1) + '-' + date.getDate();
};

WT.dayLabel = function (date) {
  var today = new Date(); today.setHours(0, 0, 0, 0);
  var d = new Date(date); d.setHours(0, 0, 0, 0);
  var days = Math.round((d - today) / 86400000);
  if (days === 0) return 'Today';
  if (days === 1) return 'Tomorrow';
  return LONG_DAYS[d.getDay()] + ', ' + MONTHS[d.getMonth()] + ' ' + d.getDate();
};

WT.clock = function (date) {
  var h = date.getHours(), m = date.getMinutes();
  var suffix = h >= 12 ? 'PM' : 'AM';
  h = h % 12 || 12;
  return h + (m ? ':' + (m < 10 ? '0' : '') + m : '') + ' ' + suffix;
};

WT.money = function (value) { return value == null ? '' : '$' + Number(value).toFixed(2); };

WT.storage = {
  get: function (key, fallback) {
    try { var v = localStorage.getItem('wt.' + key); return v == null ? fallback : JSON.parse(v); } catch (e) { return fallback; }
  },
  set: function (key, value) {
    try { localStorage.setItem('wt.' + key, JSON.stringify(value)); } catch (e) { /* storage full or disabled */ }
  }
};

WT.log = function () {
  if (window.console) console.log.apply(console, ['[WT]'].concat([].slice.call(arguments)));
};

/**
 * Tiles are 16:9. Art that isn't roughly that shape (a portrait poster, a thin
 * banner) is shown whole over a blurred copy of itself instead of being
 * cropped through heads and titles. The backend swaps such art for wide art
 * where TVMaze has some (convex/thumbnails.ts); this covers the rest.
 */
WT.artSeen = {};      // pictures that have loaded once: a redraw shows them at once instead of fading them in again
WT.artIn = function (img) {
  WT.artSeen[img.getAttribute('data-orig') || img.src] = true;
  img.classList.remove('coming');
};
WT.fitArt = function (img) {
  WT.artIn(img);
  var w = img.naturalWidth, h = img.naturalHeight;
  if (!w || !h) return;
  var ratio = w / h;
  if (ratio >= 1.45 && ratio <= 2.1) return;
  var box = img.parentNode;
  if (!box || !/(^|\s)(tile)(\s|$)/.test(box.className)) return;
  if (img.classList.contains('fit')) return;
  var fill = document.createElement('img');
  fill.className = 'art-fill';
  fill.alt = '';
  fill.src = img.src;
  box.insertBefore(fill, img);
  img.classList.add('fit');
};

/**
 * Artwork through the web app's image optimizer (Vercel, `images` in next.config.ts), resized to `width` and
 * served as WebP. Show art is often a 4K original of several MB; decoding dozens of those into 320 px tiles is
 * what made the TV feel slow. Hosts must match `images.remotePatterns` there; anything else loads as-is.
 * `width` must be one of Next's sizes (384, 640, 750, 828, 1080, 1200, 1920).
 */
WT.ART_HOSTS = /(^|\.)(tvmaze\.com|flixster\.com|discomax\.com|pplusstatic\.com|tmdb\.org|themoviedb\.org|bamgrid\.com|mzstatic\.com|peacocktv\.com|nflxso\.net|nflximg\.net|media-amazon\.com|ssl-images-amazon\.com|ytimg\.com|hulu\.com|warnermediacdn\.com|justwatch\.com|cdn\.nba\.com)$/;
WT.art = function (url, width) {
  if (!url || !width) return url;
  var m = /^https:\/\/([^\/?#]+)\//.exec(url);
  if (!m || !WT.ART_HOSTS.test(m[1].toLowerCase())) return url;
  return 'https://tv.example.com/_next/image?url=' + encodeURIComponent(url) + '&w=' + width + '&q=75';
};

/** A resized copy that fails (optimizer down, host not allowed yet) falls back to the original once. */
WT.artFailed = function (img) {
  var orig = img.getAttribute('data-orig');
  if (orig && img.src !== orig) { img.removeAttribute('data-orig'); img.src = orig; return; }
  img.classList.remove('coming');
  img.classList.add('broken');
};

/** Full-screen playing tabs (Dog mode, News): after 8 s (o.after) without a key the menu and the tab's controls fade out and only
 *  the picture is left (`chrome-idle` on the body, css/app.css). The next key just brings them back, and isn't acted on.
 *  o.ready(): false while something else is up, so it asks again later · o.faded(): just faded · o.back(): Back
 *  brought them back · o.pass(keyCode): this key brings them back and does its job too. */
WT.fadeChrome = function (o) {
  var timer = null, idle = false, swallow = null, fade = {};
  function set(on) { idle = on; document.body.classList.toggle('chrome-idle', on); }
  fade.sleep = function () { clearTimeout(timer); set(true); if (o.faded) o.faded(); };
  /** Controls up, and the wait starts over. */
  fade.wake = function () {
    set(false);
    clearTimeout(timer);
    timer = setTimeout(function () { if (o.ready()) fade.sleep(); else fade.wake(); }, o.after || 8000);
  };
  /** Controls up, and they stay. */
  fade.hold = function () { clearTimeout(timer); set(false); };
  function onKey(e) {
    var again = swallow === e.keyCode && (e.repeat || e.type === 'keyup');
    if (idle && e.type === 'keydown' && o.pass && o.pass(e.keyCode)) { swallow = null; fade.wake(); return; }
    if (idle || again) {
      e.preventDefault();
      e.stopImmediatePropagation();
      if (e.type === 'keyup') { swallow = null; return; }
      if (again) return;
      swallow = e.keyCode;
      fade.wake();
      if (o.back && (e.keyCode === 10009 || e.keyCode === 27 || e.keyCode === 8)) o.back();
      return;
    }
    swallow = null;
    if (e.type === 'keydown' && o.ready()) fade.wake();
  }
  fade.listen = function () { window.addEventListener('keydown', onKey, true); window.addEventListener('keyup', onKey, true); };
  fade.unlisten = function () {
    window.removeEventListener('keydown', onKey, true); window.removeEventListener('keyup', onKey, true);
    swallow = null;
    fade.hold();
  };
  return fade;
};

/** The TV's own screensaver: off while something plays, on again after. */
WT.screenSaver = function (on) {
  try {
    var ac = window.webapis && window.webapis.appcommon;
    if (!ac) return;
    ac.setScreenSaver(on ? ac.AppCommonScreenSaverState.SCREEN_SAVER_ON : ac.AppCommonScreenSaverState.SCREEN_SAVER_OFF,
      function () {}, function (e) { WT.log('screensaver', e && e.message); });
  } catch (e) { WT.log('screensaver', e.message); }
};

/** A sheet, a tab's drop-down or the full-screen player is up over the tab. */
WT.coveredUp = function () {
  return ['sheet', 'switcher', 'player'].some(function (id) { return !document.getElementById(id).classList.contains('hidden'); });
};
