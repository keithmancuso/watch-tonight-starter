/* The app knows what day it is. A daily run (.claude/skills/day-theme)
 * writes public/day/days.json on the website, keyed by Pacific date, a couple of days ahead; nothing here is about a
 * particular day, so a new one never needs a TV reinstall. A date that isn't in the file leaves the app plain.
 *
 * Every day can have a mark beside the date and a slide in the TV tab's hero. A day with level 'theme' (a holiday, a
 * season) also gets an accent color and a sprinkling along the top edge of every tab. Shape of a day: see the skill. */
(function () {
  var esc = WT.esc, store = WT.store;
  var WEB = 'https://tv.example.com';
  var day = {};
  WT.day = day;

  var days = WT.storage.get('days', {});
  var shown = null, shownKey = '', band = null;

  function url(path) { return /^\/day\/[\w./-]+$/.test(path || '') ? WEB + path : ''; }
  function today() { var d = days[WT.heroDay()]; return d && d.slide && d.slide.title ? d : null; }
  day.today = function () { return shown; };

  day.refresh = function () {
    return fetch(WEB + '/day/days.json?t=' + Math.floor(Date.now() / 300000)).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.json();
    }).then(function (j) {
      if (!j || !j.days) throw new Error('no days');
      days = j.days;
      WT.storage.set('days', days);
      apply();
    }).catch(function (e) { WT.log('day', e.message); });
  };

  // ---------------------------------------------------------------- the look

  function rgb(hex) { return [1, 3, 5].map(function (i) { return parseInt(hex.substr(i, 2), 16); }).join(', '); }

  function apply() {
    var d = today(), key = WT.heroDay() + JSON.stringify(d);
    if (key === shownKey) return;
    var first = !shownKey;
    shown = d; shownKey = key;
    var root = document.documentElement.style;
    var accent = d && d.level === 'theme' && /^#[0-9a-f]{6}$/i.test(d.accent || '') ? d.accent : null;
    ['--day', '--day-dot'].forEach(function (v) { if (accent) root.setProperty(v, accent); else root.removeProperty(v); });
    if (accent) root.setProperty('--glow', rgb(accent)); else root.removeProperty('--glow');
    drawBand();
    drawMark();
    if (!first) store.emit('dayTheme');
  }

  function drawMark() {
    var el = document.getElementById('day-mark');
    if (!el) return;
    var src = shown && url(shown.mark);
    el.className = src ? 'on' : '';
    el.style.backgroundImage = src ? 'url("' + src + '")' : '';
  }

  function drawBand() {
    if (!band) return;
    band.innerHTML = !shown || shown.level !== 'theme' ? '' : (shown.band || []).slice(0, 3).map(url).filter(Boolean).map(function (src) {
      return '<img src="' + esc(src) + '" alt="" onerror="this.remove()">';
    }).join('');
  }

  /** Puts the sprinkling into the menu bar, which is built once (js/app.js buildTabs). */
  day.hang = function (tabsEl) {
    band = document.createElement('div');
    band.id = 'day-band';
    tabsEl.insertBefore(band, tabsEl.firstChild);
    drawBand();
  };

  // ---------------------------------------------------------------- the hero slide

  day.slide = function () {
    if (!shown) return null;
    return { day: shown, subject: { kind: 'day', day: shown }, item: { title: shown.slide.title }, kicker: shown.slide.kicker };
  };
  /** The day's picture. With `live` it moves: layers and particles (js/motion.js), or fireworks between two stills (js/fireworks.js). */
  day.backdrop = function (d) {
    var live = d.slide.live;
    if (live && Array.isArray(live.layers) && live.layers.length && url(live.layers[0].src)) return WT.motion.html(live.layers, url);
    if (live && live.motion === 'fireworks' && url(live.back)) return scene([live.back, live.front]);
    return url(d.slide.art) ? '<img src="' + esc(url(d.slide.art)) + '" decoding="async" alt="" onerror="this.remove()">' : '';
  };
  function scene(layers) {
    var pics = layers.map(url).map(function (src) { return src ? '<img src="' + esc(src) + '" decoding="async" alt="" onerror="this.remove()">' : ''; });
    return '<div class="day-live fire">' + (pics[0] || '') + '<canvas></canvas>' + (pics[1] || '') + '</div>';
  }
  /** Keeps the moving layer going only while it can be seen. Called every second, and when the hero turns. */
  day.look = function () {
    var root = open ? open.el : WT.coveredUp && !WT.coveredUp() && document.querySelector('#screen .hero:not(.paused)');
    var all = root && !document.hidden ? root.querySelectorAll('.day-live') : [];
    var el = all[all.length - 1] || null, fire = el && el.classList.contains('fire');
    // A countdown page keeps an empty sky on top of its picture, for the fireworks at zero.
    if (fire && !el.querySelector('img') && !open.finale) { el = all.length > 1 ? all[0] : null; fire = false; }
    WT.motion.on(fire ? null : el);
    WT.fireworks.on(fire ? el.querySelector('canvas') : null);
  };
  day.button = function (d) { return d.slide.button || (d.video ? '\u25B6 Watch' : d.countdown ? 'Count it down' : 'Tell me more'); };
  day.words = function (d) {
    return '<div class="hero-kicker">' + esc(d.slide.kicker || '') + '</div><h1>' + esc(d.slide.title) + '</h1>' +
      (d.countdown ? '<p class="hero-line day-count">' + esc(left(d)) + '</p>' : '') +
      (d.slide.line ? '<p class="hero-line">' + esc(d.slide.line) + '</p>' : '');
  };

  // ---------------------------------------------------------------- counting down

  function secondsTo(d) { return Math.ceil((new Date(d.countdown.to).getTime() - Date.now()) / 1000); }
  function many(n, word) { return n + ' ' + word + (n === 1 ? '' : 's'); }
  /** "11 hours, 12 minutes left of 2026"; seconds only in the last minute. */
  function left(d) {
    var s = secondsTo(d);
    if (s <= 0) return d.countdown.done;
    var m = Math.ceil(s / 60), h = Math.floor(m / 60);
    var text = s <= 60 ? many(s, 'second') : [h ? many(h, 'hour') : '', m % 60 ? many(m % 60, 'minute') : ''].filter(Boolean).join(', ');
    return text + ' ' + d.countdown.label;
  }
  function digits(s) {
    var h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
    return (h ? h + ':' + ('0' + m).slice(-2) : m) + ':' + ('0' + s % 60).slice(-2);
  }

  /** Called every second by the clock. */
  day.tick = function () {
    apply();
    day.look();
    if (shown && shown.countdown) {
      var text = left(shown);
      [].forEach.call(document.querySelectorAll('#screen .day-count'), function (el) { if (el.textContent !== text) el.textContent = text; });
    }
    if (!open || !open.day.countdown || open.done) return;
    var s = secondsTo(open.day), big = open.el.querySelector('.day-big');
    if (s > 0) { big.textContent = digits(s); return; }
    open.done = true;
    open.el.querySelector('.day-words').innerHTML = doneWords(open.day);
    // Only when it really turns over in front of him, not when opened after the fact.
    if (s > -5) { open.finale = true; WT.fireworks.finale(); day.look(); }
  };

  // ---------------------------------------------------------------- full screen

  var open = null;
  function doneWords(d) { return '<h1>' + esc(d.countdown.done) + '</h1>' + (d.countdown.doneLine ? '<p>' + esc(d.countdown.doneLine) + '</p>' : ''); }
  day.page = function (d) {
    var counting = d.countdown && secondsTo(d) > 0;
    var words = d.countdown && !counting ? doneWords(d) :
      '<div class="hero-kicker">' + esc(d.slide.kicker || '') + '</div>' +
      (counting ? '<div class="day-big">' + digits(secondsTo(d)) + '</div>' : '<h1>' + esc(d.slide.title) + '</h1>') +
      '<p>' + esc(d.story || d.slide.line || '') + '</p>' + (d.source ? '<small>' + esc(d.source) + '</small>' : '');
    var pic = day.backdrop(d);
    return '<div class="day-page">' + pic + (d.countdown && !/day-live fire/.test(pic) ? scene([]) : '') + '<div class="day-words">' + words + '</div></div>';
  };
  day.isOpen = function () { return !!open; };
  day.opened = function (playerEl, d) {
    open = { day: d, el: playerEl, done: !d.countdown || secondsTo(d) <= 0 };
    WT.screenSaver(false);     // it may be left up for midnight
    day.look();
  };
  day.closed = function () {
    if (!open) return;
    open = null;
    WT.screenSaver(true);
  };

  apply();
})();
