/* App shell: tab bar, rendering, handlers, notices, the news player, refresh cadence. */
(function () {
  var esc = WT.esc, store = WT.store, nav = WT.nav, screens = WT.screens, sheet = WT.sheet;
  WT.VERSION = '1.1.51';   // same as config.xml

  // Tab bar icons: a basketball for Sports, an old film projector for Movies. The first tab is
  // TV and the house tab is Home; their ids stay 'watching' and 'house'.
  function icon(body) {
    return '<svg class="tab-icon" viewBox="0 0 32 32" width="40" height="40" aria-hidden="true" fill="none" stroke="currentColor" ' +
      'stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
  }
  var CLAWD = 'M331 456h244v61h61v71h-61v122h-37v-61h-34v61h-37v-61h-28v61h-37v-61h-34v61h-37V588h-60v-71h60zM362 486v44h36v-44zM508 486v44h36v-44z';
  var ICONS = {
    // The TV off the app's own icon (lib/icon-art.tsx), antennas, knobs, Clawd and all.
    watching: '<svg class="tab-icon" viewBox="84 72 856 856" width="40" height="40" aria-hidden="true" fill="none" stroke="currentColor" ' +
      'stroke-width="56" stroke-linecap="round" stroke-linejoin="round"><path d="M512 297L352 127M512 297L672 127"/>' +
      '<rect x="125" y="309" width="775" height="529" rx="84"/><path d="M280 846v40M744 846v40"/>' +
      '<g fill="currentColor" stroke="none"><circle cx="348" cy="123" r="42"/><circle cx="676" cy="123" r="42"/><circle cx="784" cy="452" r="40"/><circle cx="784" cy="572" r="40"/>' +
      '<rect x="748" y="664" width="72" height="34"/><path d="' + CLAWD + '"/></g></svg>',
    sports: icon('<circle cx="16" cy="16" r="12.5"/><path d="M3.5 16h25M16 3.5v25"/>' +
      '<path d="M7.2 7.2c3.6 3.6 3.6 14 0 17.6M24.8 7.2c-3.6 3.6-3.6 14 0 17.6"/>'),
    movies: icon('<circle cx="9" cy="8" r="5"/><circle cx="20" cy="7" r="4"/><circle cx="9" cy="8" r="1" fill="currentColor"/>' +
      '<circle cx="20" cy="7" r="0.9" fill="currentColor"/><rect x="4" y="15" width="19" height="11" rx="2"/>' +
      '<path d="M23 18.5l6-3v10l-6-3"/><path d="M9 26v3M18 26v3"/>'),
    // A folded newspaper for News (2026-12-29).
    news: icon('<path d="M6 6h17v19a2 2 0 0 0 2 2H8a2 2 0 0 1-2-2z"/><path d="M23 11h4v14a2 2 0 0 1-4 0"/>' +
      '<path d="M10 11h9M10 15.5h9M10 20h5"/>'),
    // A sun half behind a cloud for Weather (2026-12-31).
    weather: icon('<circle cx="12" cy="12" r="4.6"/><path d="M12 3v2M4.6 5.6l1.4 1.4M3 12.5h2M19.4 5.6L18 7"/>' +
      '<path d="M10.5 27.5h13a5 5 0 0 0 .4-10 7 7 0 0 0-13.2-1.6 5.8 5.8 0 0 0-.2 11.6z"/>'),
    // A paw print for Dog mode (2026-12-29).
    // Home is his actual home, cameras, locks and heat.
    house: icon('<path d="M3.5 15.5L16 4.5l12.5 11"/><path d="M7.5 12.5V27.5h17V12.5"/><path d="M13 27.5v-8h6v8"/>'),
    dog: icon('<ellipse cx="7" cy="13.5" rx="2.6" ry="3.4" transform="rotate(-18 7 13.5)"/><ellipse cx="12.6" cy="7.5" rx="2.6" ry="3.5"/>' +
      '<ellipse cx="19.4" cy="7.5" rx="2.6" ry="3.5"/><ellipse cx="25" cy="13.5" rx="2.6" ry="3.4" transform="rotate(18 25 13.5)"/>' +
      '<path d="M16 15.5c-3.6 0-8 5.6-8 9.2 0 2.3 1.8 3.6 4 3.6 1.7 0 2.6-.9 4-.9s2.3.9 4 .9c2.2 0 4-1.3 4-3.6 0-3.6-4.4-9.2-8-9.2z"/>'),
    settings: '<svg class="tab-icon" viewBox="1 1 22 22" width="40" height="40" aria-hidden="true"><path fill="currentColor" d="M19.4 13a7.5 7.5 0 0 0 0-2l2.1-1.6-2-3.5-2.5 1a7.4 7.4 0 0 0-1.7-1L15 3.3h-4l-.4 2.6a7.4 7.4 0 0 0-1.7 1l-2.5-1-2 3.5L6.6 11a7.5 7.5 0 0 0 0 2l-2.1 1.6 2 3.5 2.5-1c.5.4 1.1.7 1.7 1l.4 2.6h4l.4-2.6c.6-.3 1.2-.6 1.7-1l2.5 1 2-3.5zM13 15.5a3.5 3.5 0 1 1 0-7 3.5 3.5 0 0 1 0 7z" transform="translate(-1 0)"/></svg>'
  };

  // The current tab's icon in full color: the same shapes, filled with two or three colors each.
  // Each one's darkest color is currentColor, set in app.css: lighter on the outlined pill, which is dark inside, than on the white one.
  function color(body) {
    return '<svg class="tab-icon tab-color" viewBox="0 0 32 32" width="40" height="40" aria-hidden="true" fill="none" ' +
      'stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
  }
  var COLOR = {
    watching: '<svg class="tab-icon tab-color" viewBox="84 72 856 856" width="40" height="40" aria-hidden="true">' +
      '<path d="M512 310L348 123M512 310L676 123" stroke="currentColor" stroke-width="40"/><g fill="currentColor"><circle cx="348" cy="123" r="38"/><circle cx="676" cy="123" r="38"/>' +
      '<rect x="240" y="840" width="90" height="70"/><rect x="694" y="840" width="90" height="70"/><rect x="105" y="289" width="815" height="569" rx="84"/></g>' +
      '<rect x="163" y="347" width="581" height="453" rx="46" fill="#f3ece0"/><g fill="#f3ece0"><circle cx="832" cy="420" r="38"/><circle cx="832" cy="534" r="38"/>' +
      '<rect x="794" y="628" width="76" height="24"/><rect x="794" y="680" width="76" height="24"/><rect x="794" y="732" width="76" height="24"/></g>' +
      '<path d="' + CLAWD + '" transform="translate(453 583) scale(1.18) translate(-453 -583)" fill="#d9683f"/></svg>',
    weather: color('<circle cx="12" cy="12" r="5.2" fill="#ffb01f"/><path d="M12 2.6v2M4.6 5.2l1.4 1.4M2.6 12.5h2M19.6 5.2l-1.4 1.4" stroke="#ff8a1f" stroke-width="2.4"/>' +
      '<path d="M10.5 28h13a5.3 5.3 0 0 0 .4-10.6 7.3 7.3 0 0 0-13.7-1.6A6.1 6.1 0 0 0 10.5 28z" fill="#3d9bff"/>'),
    sports: color('<circle cx="16" cy="16" r="13" fill="#f5822a"/><path d="M3.5 16h25M16 3.5v25M7.2 7.2c3.6 3.6 3.6 14 0 17.6M24.8 7.2c-3.6 3.6-3.6 14 0 17.6" stroke="#5b2408" stroke-width="1.8"/>'),
    movies: color('<circle cx="9" cy="8" r="5.6" fill="#7a5cff"/><circle cx="20" cy="7.4" r="4.6" fill="#ff4f8b"/><circle cx="9" cy="8" r="1.7" fill="#fff"/>' +
      '<circle cx="20" cy="7.4" r="1.4" fill="#fff"/><path d="M9 26v3M18 26v3" stroke="currentColor" stroke-width="2.6"/><path d="M23 18.5l6.4-3.2v10.4L23 22.5z" fill="#ffb01f"/>' +
      '<rect x="3.4" y="14.6" width="20" height="12" rx="2.4" fill="currentColor"/>'),
    news: color('<path d="M22 11h5.4v14a2.7 2.7 0 0 1-5.4 0z" fill="#9dbcf5"/><path d="M5.4 5.4h18v19.4a2.6 2.6 0 0 0 2 2.6H8a2.6 2.6 0 0 1-2.6-2.6z" fill="#2f6ff0"/>' +
      '<rect x="9" y="9.4" width="10.8" height="5.4" rx="1" fill="#ff5a4e"/><path d="M9.8 18.6h9.2M9.8 22.6h5.4" stroke="#fff" stroke-width="2"/>'),
    house: color('<path d="M7 13v14.5h18V13L16 5.5z" fill="#ffc247"/><path d="M12.8 27.5v-8.2h6.4v8.2z" fill="#2f7cf6"/>' +
      '<path d="M3.5 15.5L16 4.5l12.5 11" stroke="#f0473e" stroke-width="3.4"/>'),
    dog: color('<g fill="#ff8d6b"><ellipse cx="7" cy="13.5" rx="3" ry="3.800" transform="rotate(-18 7 13.5)"/><ellipse cx="12.600" cy="7.500" rx="3" ry="3.900"/>' +
      '<ellipse cx="19.400" cy="7.500" rx="3" ry="3.900"/><ellipse cx="25" cy="13.500" rx="3" ry="3.800" transform="rotate(18 25 13.5)"/></g>' +
      '<path d="M16 15c-3.800 0-8.500 5.800-8.500 9.600 0 2.500 2 4 4.300 4 1.700 0 2.700-.9 4.200-.9s2.500.9 4.200.9c2.300 0 4.300-1.500 4.300-4 0-3.800-4.700-9.600-8.500-9.600z" fill="currentColor"/>'),
    settings: '<svg class="tab-icon tab-color" viewBox="1 1 22 22" width="40" height="40" aria-hidden="true"><path fill="currentColor" d="M19.4 13a7.5 7.5 0 0 0 0-2l2.1-1.6-2-3.5-2.5 1a7.4 7.4 0 0 0-1.7-1L15 3.3h-4l-.4 2.6a7.4 7.4 0 0 0-1.7 1l-2.5-1-2 3.5L6.6 11a7.5 7.5 0 0 0 0 2l-2.1 1.6 2 3.5 2.5-1c.5.4 1.1.7 1.7 1l.4 2.6h4l.4-2.6c.6-.3 1.2-.6 1.7-1l2.5 1 2-3.5zM13 15.5a3.5 3.5 0 1 1 0-7 3.5 3.5 0 0 1 0 7z" transform="translate(-1 0)"/>' +
      '<circle cx="12" cy="12" r="2.3" fill="#ffb01f"/></svg>'
  };

  var TABS = [   // Alex's order (2026-12-31)
    { id: 'watching', title: 'TV' },
    { id: 'sports', title: 'Sports' },
    { id: 'movies', title: 'Movies' },
    { id: 'weather', title: 'Weather' },
    { id: 'news', title: 'News' },
    { id: 'dog', title: 'Dog mode' },
    { id: 'settings', title: 'Settings' }
  ];
  // Profile left the tab bar on 2026-12-31 (Alex): who's watching is now a switch on TV. Settings
  // is a full screen like the others; before that it was a
  // panel dropping from the gear.

  var app = { tab: 'watching', pendingRender: false };
  WT.app = app;

  var tabsEl = document.getElementById('tabs');
  var screenEl = document.getElementById('screen');

  var shownTab = null;   // the tab the bar marks: moves with focus at once, a moment before its screen is up
  function markTab(id) {
    if (id === shownTab) return;
    shownTab = id;
    [].forEach.call(tabsEl.querySelectorAll('.tab'), function (el) { el.classList.toggle('selected', el.id === 'tab-' + id); });
    placeTabs();
  }

  // The current tab is a wider pill with a word beside its icon: what's picked where there is a
  // choice ("Together", with a caret, since OK opens the list), otherwise the tab's name. The icons are built once and
  // changed in place after that, so the pill can grow, shrink and roll to a new word instead of being redrawn.
  var CARET = '<span class="tab-caret"><svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" fill="none" stroke="currentColor" ' +
    'stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M3 5.8l5 5 5-5"/></svg></span>';
  var CARET_ROOM = 28;
  // Everything that moves in the bar moves by transform and opacity alone, all with one timing (css/app.css), so the TV
  // slides finished pictures around and never lays out or repaints the bar mid-way (it was choppy when the pill's width
  // was animated, 2026-12-31). So nothing here is in the page's flow: placeTabs works out where each piece goes.
  var TAB_W = 92, TAB_GAP = 6, MENU_X = 96, MID = 100, PILL_CAP = 33;
  var wordW = {}, spots = {}, widest = 0;   // widest: the pill's extra width while its list is open
  function moveTo(el, x, scale) { el.style.transform = 'translateX(' + x + 'px)' + (scale == null ? '' : ' scaleX(' + scale + ')'); }
  function placeTabs() {
    if (!tabsEl.firstChild) return;
    var extra = Math.max(wordW[shownTab] || 0, widest);
    var x = MENU_X;
    TABS.forEach(function (t) {
      var el = document.getElementById('tab-' + t.id), more = t.id === shownTab ? extra : 0;
      spots[t.id] = { x: x, w: TAB_W + more };
      moveTo(el.parentNode, x);
      el.style.width = TAB_W + more + 'px';
      var body = TAB_W + more - PILL_CAP * 2;
      moveTo(el.querySelector('.pill-glow'), PILL_CAP, body / MID);
      moveTo(el.querySelector('.pill-body'), PILL_CAP - 1, (body + 2) / MID);
      moveTo(el.querySelector('.pill-r'), PILL_CAP + body);
      var caret = el.querySelector('.tab-caret');
      if (caret) moveTo(caret, Math.max(more, CARET_ROOM) - 16);
      x += TAB_W + more + TAB_GAP;
    });
  }
  function drawWord(t) {
    var el = document.getElementById('tab-' + t.id), label = el.querySelector('.tab-label');
    var old = label.querySelector('.tab-word:not(.out)'), text = screens.switchLabel(t.id) || t.title;
    if (old && old.textContent === text) return;
    [].forEach.call(label.querySelectorAll('.tab-word.out'), function (w) { label.removeChild(w); });
    var word = document.createElement('span');
    word.className = 'tab-word' + (old ? ' in' : '');
    word.textContent = text;
    label.appendChild(word);
    if (old) {
      old.className = 'tab-word out';
      setTimeout(function () { if (old.parentNode) old.parentNode.removeChild(old); }, 400);
    }
    el.setAttribute('aria-label', t.title + (text === t.title ? '' : ', ' + text));
    wordW[t.id] = word.offsetWidth + (screens.SWITCH[t.id] ? CARET_ROOM : 0);
  }
  function buildTabs() {
    tabsEl.innerHTML = TABS.map(function (t, i) {
      return '<div class="tab-slot"><div class="tab f' + (t.id === shownTab ? ' selected' : '') + '" id="tab-' + t.id + '" data-on="tab"' +
        (screens.SWITCH[t.id] ? ' data-hold="switcher" data-play="switcher"' : '') + ' data-k="' +
        nav.register(t.id) + '" data-down="#screen .hero-btn||#screen .f"' +
        // Pinned by order, since a pill still on its way is not where it will be.
        (i ? ' data-left="#tab-' + TABS[i - 1].id + '"' : '') + (TABS[i + 1] ? ' data-right="#tab-' + TABS[i + 1].id + '"' : '') + '>' +
        '<div class="tab-pill"><i class="pill-glow"></i><i class="pill-l"></i><i class="pill-r"></i><i class="pill-body"></i></div>' +
        ICONS[t.id] + COLOR[t.id] + '<span class="tab-label">' + (screens.SWITCH[t.id] ? CARET : '') + '</span></div></div>';
    }).join('');
    WT.day.hang(tabsEl);
    setTimeout(function () { tabsEl.classList.add('live'); }, 100);   // the first placing doesn't slide in from the corner
  }
  function renderTabs() {
    if (!shownTab) shownTab = app.tab;
    if (!tabsEl.firstChild) nav.drawFor('tabs', buildTabs);
    TABS.forEach(drawWord);
    placeTabs();
  }

  function fingerprint(el) {
    if (!el) return null;
    // Most tiles are only a picture, so what they show tells them apart, not their text.
    var v = nav.registry[el.getAttribute('data-k')] || {}, item = v.video || v.movie || v.show || v.tile || v.channel || {};
    return (el.getAttribute('data-on') || '') + '|' + (el.getAttribute('data-pick') || '') + '|' + (item.title || '') + '|' +
      (el.textContent || '').slice(0, 60);
  }

  // ---------------------------------------------------------------- tab screens, kept ready

  // Every tab but House and Dog mode is drawn ahead of time and kept, off the page, so moving along the tab bar swaps
  // in a finished screen instead of building one. New data drops a tab's copy
  // and it is drawn again in the background; so is one that has sat too long (its times and "Starts in" would be old).
  var KEEP_MS = { watching: 5 * 60000, weather: 5 * 60000, sports: 60000, movies: 30 * 60000, news: 30 * 60000 };
  var panes = {}, warmTimer = null, warmList = [];
  var outEl = document.getElementById('screen-out');

  function draw(tab) {
    return nav.drawFor(tab, function () {
      var box = document.createElement('div');
      box.innerHTML = screens[tab]();
      return box.firstElementChild;
    });
  }
  function stamp(tab) { return tab === 'weather' ? WT.weather.stamp() : ''; }
  function keep(tab, node) { if (KEEP_MS[tab]) panes[tab] = { node: node, at: Date.now(), stamp: stamp(tab) }; }
  function paneFor(tab) {
    var p = panes[tab];
    if (p && Date.now() - p.at < KEEP_MS[tab] && p.stamp === stamp(tab)) return p.node;
    var node = draw(tab);
    keep(tab, node);
    return node;
  }
  /** Forgets a tab's kept copy; it is drawn again soon if it isn't the one on screen. */
  app.drop = function (tab) {
    delete panes[tab];
    if (tab !== app.tab) app.warm(tab);
  };
  /** Draws a tab in the background and fetches the pictures at its top. One at a time, only while the remote rests. */
  app.warm = function (tab) {
    if (!KEEP_MS[tab]) return;
    if (warmList.indexOf(tab) < 0) warmList.push(tab);
    if (!warmTimer) warmTimer = setTimeout(warmNext, 900);
  };
  var lastMove = 0;
  function warmNext() {
    warmTimer = null;
    if (!warmList.length) return;
    if (!document.hidden && Date.now() - lastMove > 700) {
      var tab = warmList.shift();
      if (tab !== app.tab && !panes[tab]) {
        var node = paneFor(tab);
        [].slice.call(node.querySelectorAll('img'), 0, 7).forEach(function (pic) { pic.loading = 'eager'; });
      }
    }
    if (warmList.length) warmTimer = setTimeout(warmNext, 500);
  }

  /** Puts a tab's screen up. The old one stays underneath while the new one fades in, so it never blinks to black. */
  function show(node, fade) {
    outEl.textContent = '';
    var old = screenEl.firstElementChild;
    if (old === node) return;
    screenEl.textContent = '';
    node.classList.remove('pane-in');
    if (fade && old) {
      outEl.appendChild(old);
      node.classList.add('pane-in');
      setTimeout(function () {
        node.classList.remove('pane-in');
        if (old.parentNode === outEl) outEl.removeChild(old);
      }, 200);
    }
    screenEl.appendChild(node);
    screenEl.className = 'tab-' + app.tab;
    WT.day.look();
  }

  /** Re-renders the current tab, keeping focus on the same element (by fingerprint, else by position). */
  app.render = function (keepFocus) {
    if (sheet.isOpen() || switcherOpen() || WT.trailers.isOpen() || WT.day.isOpen()) { app.pendingRender = true; return; }
    if (app.tab === 'dog') { renderTabs(); return; }     // it keeps itself up to date; a redraw would cut the picture
    var focusedInTabs = nav.current && tabsEl.contains(nav.current);
    var fp = fingerprint(nav.current);
    var oldList = [].slice.call(screenEl.querySelectorAll('.f'));
    var oldIndex = oldList.indexOf(nav.current);
    var pane = screenEl.querySelector('.scroll-y');
    var scrollTop = pane ? pane.scrollTop : 0;
    var rows = [].slice.call(screenEl.querySelectorAll('.row-scroll')).map(function (r) { return r.scrollLeft; });

    renderTabs();
    var node = draw(app.tab);
    if (app.tab === 'news') node = WT.news.redrawn(screenEl.firstElementChild, node);   // new stories don't cut the video
    keep(app.tab, node);
    show(node, false);
    if (app.tab === 'house') WT.house.mounted();
    if (app.tab === 'weather') WT.weather.mounted();

    if (keepFocus) {
      var newPane = screenEl.querySelector('.scroll-y');
      if (newPane) newPane.scrollTop = scrollTop;
      [].slice.call(screenEl.querySelectorAll('.row-scroll')).forEach(function (r, i) { if (rows[i] != null) r.scrollLeft = rows[i]; });
    }
    if (!app.userMoved && app.tab === 'watching' && screenEl.querySelector('.f')) {
      // The first data load lands focus on the first show (not the tab bar or the app links above it).
      nav.focus(screenEl.querySelector('.hero .f') || screenEl.querySelector('.tile.f') || screenEl.querySelector('.f'), { instant: true });
      return;
    }
    // A redraw while focus is in the tab bar leaves it where it was;
    // it may be on a tab whose screen isn't up yet.
    if (focusedInTabs && keepFocus && nav.current && tabsEl.contains(nav.current)) {
      nav.focus(nav.current, { instant: true });
      return;
    }
    if (focusedInTabs || !keepFocus) {
      nav.focus(document.getElementById('tab-' + app.tab), { instant: true });
      return;
    }
    var list = [].slice.call(screenEl.querySelectorAll('.f'));
    var match = list.filter(function (el) { return fingerprint(el) === fp; })[0] || list[Math.min(Math.max(oldIndex, 0), list.length - 1)];
    if (match) nav.focus(match, { instant: true });
    else nav.focus(document.getElementById('tab-' + app.tab), { instant: true });
  };

  app.select = function (tab) {
    clearTimeout(tabTimer); pendingTab = null;
    markTab(tab);
    if (tab === app.tab) return;
    if (app.tab === 'news') WT.news.leave();
    if (app.tab === 'house') WT.house.left();
    if (app.tab === 'dog') WT.dog.leave();
    if (app.tab === 'weather') WT.weather.focusHour(null);
    app.tab = tab;
    WT.storage.set('tab', tab);
    nav.setOwner(tab);
    show(paneFor(tab), true);
    var tabEl = document.getElementById('tab-' + tab);
    if (nav.current !== tabEl) nav.focus(tabEl, { instant: true });
    if (tab === 'news') { WT.news.enter(screenEl.firstElementChild); app.loadLive(); }
    if (tab === 'house') { WT.house.mounted(); WT.house.entered(); }
    if (tab === 'dog') WT.dog.enter(screenEl.firstElementChild);
    if (tab === 'weather') WT.weather.entered();
    if (tab === 'settings') app.loadHome();
    placeMenu();
  };

  /** Looks up which channels are live on YouTube (cached 10 min), updating each tile as its answer comes in. */
  app.loadLive = function () {
    WT.live.refreshAll(function (c) { if (app.tab === 'news') screens.updateLive(c); });
  };

  /** The TV watcher's switch and the HDMI inputs can change while the app is away, so Settings asks again each time it
   *  opens. */
  app.loadHome = function () {
    Promise.all([WT.home.status(), WT.home.inputs()]).then(function (r) {
      var changed = JSON.stringify([screens.homeOn, screens.inputList]) !== JSON.stringify([r[0], r[1]]);
      screens.homeOn = r[0]; screens.inputList = r[1];
      if (changed && app.tab === 'settings') app.render(true);
    });
  };

  app.focusContent = function () {
    var first = screenEl.querySelector('.hero .f') || screenEl.querySelector('.f');
    nav.focus(first || document.getElementById('tab-' + app.tab), { instant: true });
  };

  // ---------------------------------------------------------------- focus side effects

  var tabTimer = null, pendingTab = null;
  /** Down (or Up) before the tab under focus has come up: bring it up first, so focus lands on its screen. */
  nav.beforeMove = function (dir) {
    if (pendingTab && (dir === 'down' || dir === 'up')) app.select(pendingTab);
  };
  nav.onFocus = function (el) {
    if (app.booted) app.userMoved = true;
    var sinceMove = Date.now() - lastMove;
    lastMove = Date.now();
    if (pendingTab && !el.classList.contains('tab')) { clearTimeout(tabTimer); pendingTab = null; markTab(app.tab); }
    if (el.classList.contains('tab')) {
      clearTimeout(tabTimer);
      var tab = nav.registry[el.getAttribute('data-k')];
      // Focusing a tab shows it, as on tvOS. The bar answers in the same frame and the screen right after it; a quick
      // run along the bar waits for the remote to settle instead of bringing up every tab it passes.
      markTab(tab);
      if (app.tab === 'weather') WT.weather.focusHour(null);
      if (app.tab === 'house') WT.house.focused(null);
      if (tab === app.tab) { pendingTab = null; return; }
      pendingTab = tab;
      if (sinceMove < 220) tabTimer = setTimeout(function () { app.select(tab); }, 120);
      else requestAnimationFrame(function () {
        if (pendingTab !== tab) return;
        clearTimeout(tabTimer);
        tabTimer = setTimeout(function () { app.select(tab); }, 0);
      });
      return;
    }
    if (app.tab === 'house') WT.house.focused(el);
    if (app.tab === 'weather') WT.weather.focusHour(el.hasAttribute('data-hour') ? Number(el.getAttribute('data-hour')) : null);
  };

  // ---------------------------------------------------------------- handlers

  var h = nav.handlers;
  // OK on a tab with a list opens it; on the others it goes into the page.
  h.tab = function (tab) {
    if (screens.SWITCH[tab]) return h.switcher(tab);
    app.select(tab); app.focusContent();
    if (tab === 'dog') WT.dog.start();     // already playing, unless it had stopped
    if (tab === 'news') WT.news.play();
  };
  h.menu = function (subject) { sheet.show(subject); };

  /** OK on a show: straight to its app. Holding OK opens the menu. */
  h.watch = function (subject) { WT.launch.show(subject.show || subject.tile); };

  /** OK on a Top 10 show that isn't on Up Next yet. */
  h.topTrailer = function (subject, el) { WT.launch.trailer(subject.trailer, el); };

  /** Play/Pause: open in the service; Up Next shows prefer the trailer when there is one (UI-SPEC §12). */
  h.play = function (subject, el) {
    if (subject.kind === 'tile') return WT.launch.show(subject.tile);
    var show = subject.show;
    var status = WT.effectiveStatus(show);
    if ((status === 'up_next' || status === 'recommended') && show.trailerUrl) return WT.launch.trailer(show, el);
    WT.launch.show(show);
  };

  /** OK on a game: its starting lineups once they're out and until it starts, otherwise straight to the app. */
  h.game = function (v) {
    if (screens.lineupFirst(v.game)) return sheet.game(v.game);
    h.gameWatch(v);
  };
  h.gameWatch = function (v) {
    var game = v.game;
    if ((game.watch || []).length === 1) {
      return WT.launch.url(game.watch[0].url, game.watch[0].service).then(function (ok) {
        if (!ok) WT.notice('Couldn\u2019t open ' + WT.service(game.watch[0].service).app + '.', true);
      });
    }
    sheet.game(game);
  };

  h.movieOpen = function (v) {
    var movie = v.movie;
    var url = movie.streamingService && movie.streamingUrl ? movie.streamingUrl : movie.appleUrl;
    var service = movie.streamingService && movie.streamingUrl ? movie.streamingService : 'appletv';
    if (!url) return sheet.movie(movie);
    WT.launch.url(url, service).then(function (ok) { if (!ok) sheet.movie(movie); });
  };
  h.movieTrailer = function (v, el) { if (v.movie.trailerUrl) WT.launch.trailer(v.movie, el); else sheet.movie(v.movie); };
  h.gameMenu = function (v) { sheet.game(v.game); };
  h.movieMenu = function (v) { sheet.movie(v.movie); };
  h.openApp = function (service) { WT.launch.app(service); };

  // ---------------------------------------------------------------- dog mode

  h.newsPlay = WT.news.toggle;
  h.newsSkip = WT.news.skip;
  h.dogOK = WT.dog.ok;
  h.dogPause = WT.dog.pause;
  h.dogSpin = WT.dog.spin;
  WT.dog.onStop = function () {
    if (WT.scenes) WT.scenes.dogStopped();
  };
  h.liveOpen = function (v) { WT.live.open(v.channel); };
  h.openInput = function (input) { WT.home.openInput(input); };
  h.games = function () { WT.home.openHDMI(1); };
  h.trailersToggle = function () { WT.trailers.setInApp(!WT.trailers.inApp()); app.render(true); };
  h.homeToggle = function () {
    if (screens.homeOn == null) return WT.notice('The TV watcher isn\u2019t answering, so Home stays on Samsung\u2019s screen.', true);
    WT.home.setEnabled(!screens.homeOn).then(function (on) {
      screens.homeOn = on;
      if (app.tab === 'settings') app.render(true);
    });
  };

  /** The TV's own settings menu. */
  h.systemSettings = function () {
    WT.launch.settings().then(function (ok) { if (!ok) WT.notice('The TV didn\u2019t open its settings menu.', true); });
  };

  // The hero on Home and Movies moves to the next suggestion every 9 s. With focus on its button it waits until the remote has
  // been still for 20 s, so it doesn't change under his thumb. Left/Right on the button page it by hand.
  // It also holds while the hero is scrolled out of sight, and its slow zoom stops there, so the TV isn't
  // redrawing a full-screen picture nobody can see while the trays scroll.
  var lastKey = Date.now();
  document.addEventListener('keydown', function () { lastKey = Date.now(); }, true);
  h.heroStep = function (step) { screens.advanceHero(step, true); };
  setInterval(function () {
    if (!screens.hasHero(app.tab) || WT.coveredUp() || document.hidden || screens.heroHidden()) return;
    if (nav.current && nav.current.closest && nav.current.closest('.hero') && Date.now() - lastKey < 20000) return;
    if (Date.now() - lastKey < 3000) return;
    screens.advanceHero(1);
  }, 9000);

  /** The menu never leaves. Once a page has scrolled under it,
   *  the shade behind it turns solid, so rows pass beneath it instead of showing through. */
  function placeMenu() {
    var pane = screenEl.querySelector('.scroll-y');
    tabsEl.classList.toggle('over', !!pane && pane.scrollTop > 40);
  }

  var heroCheck = 0;
  document.addEventListener('scroll', function () {
    if (heroCheck) return;
    heroCheck = requestAnimationFrame(function () {
      heroCheck = 0;
      placeMenu();
      var hero = screenEl.querySelector('.hero');
      var pane = screenEl.querySelector('.scroll-y');
      if (hero) hero.classList.toggle('paused', !!pane && pane.scrollTop > 500);
      WT.news.look();
      WT.day.look();
    });
  }, true);

  function setSportsFilter(value) {
    screens.sportsFilter = value;
    // Standings are a look, not a setting: the app starts on the games again.
    if (value !== 'standings') WT.storage.set('sportsFilter', value); else store.refreshStandings();
    if (app.tab === 'sports') app.render(true); else app.drop('sports');
  }

  // ---------------------------------------------------------------- tab switcher

  // OK on TV, Weather or Sports (a press or a hold) drops a short list from its icon. The list holds only the other choices: the pill already says the current one. Up/Down move, OK picks, Back leaves it as it was. Focus is back on the icon afterwards either way.
  var switcherEl = document.getElementById('switcher'), switcherTab = null;
  function switcherOpen() { return switcherTab !== null; }
  h.switcher = function (tab, el) {
    var s = screens.SWITCH[tab];
    if (!s || switcherOpen()) return;
    if (tab !== app.tab) app.select(tab);
    var now = s.value();
    switcherTab = tab;
    nav.drawFor('switcher', function () {
      switcherEl.innerHTML = '<div class="switch-scrim"></div><div class="switch-panel" aria-label="' + esc(s.title) + '">' + s.options.filter(function (o) { return o[0] !== now; }).map(function (o) {
          return '<div class="switch-row f" data-on="switchPick" data-k="' + nav.register(o[0]) + '">' +
            esc(o[1]) + '</div>';
        }).join('') + '</div>';
    });
    switcherEl.classList.remove('hidden');
    tabsEl.classList.add('switching');
    widest = widestWord(tab, s);
    placeTabs();
    nav.focusFirst('.switch-row');
    placeSwitcher();
  };
  function placeSwitcher() {
    var panel = switcherEl.querySelector('.switch-panel');
    if (!panel) return;
    var at = spots[switcherTab];   // where the pill ends up, even if it is still growing
    panel.style.left = at.x + 'px';
    panel.style.width = at.w + 'px';
  }
  /** The room the longest choice needs, so the pill can widen to fit its list while that is open. */
  function widestWord(tab, s) {
    var label = document.querySelector('#tab-' + tab + ' .tab-label'), probe = document.createElement('span');
    probe.className = 'tab-word';
    probe.style.visibility = 'hidden';
    label.appendChild(probe);
    var most = Math.max.apply(null, s.options.map(function (o) { probe.textContent = o[1]; return probe.offsetWidth; }));
    label.removeChild(probe);
    return most + CARET_ROOM;
  }
  function closeSwitcher() {
    var tab = switcherTab;
    switcherTab = null;
    widest = 0;
    placeTabs();
    switcherEl.classList.add('hidden');
    switcherEl.innerHTML = '';
    tabsEl.classList.remove('switching');
    nav.focus(document.getElementById('tab-' + tab), { instant: true });
    if (app.pendingRender) { app.pendingRender = false; app.render(true); }
  }
  h.switchPick = function (value) {
    var tab = switcherTab, changed = value !== screens.SWITCH[tab].value();
    closeSwitcher();
    if (!changed) return;
    if (tab === 'sports') setSportsFilter(value);
    else if (tab === 'weather') WT.weather.setView(value);
    else store.setWatcher(value);
  };

  h.refresh = function () { WT.notice('Refreshing\u2026'); store.refreshAll().then(function () { WT.notice('Up to date'); }); };

  h.lab = function () {
    WT.launch.installed().then(function (list) { sheet.raw(screens.lab(list)); });
  };
  // A test launch waits for Alex to come back (Home reopens Watch Tonight, maybe as a fresh start) and asks him.
  h.labTry = function (v) {
    WT.launch.appIDs(v.service).then(function (ids) {
      if (!ids.length) return WT.notice(WT.service(v.service).app + ' isn\u2019t installed.', true);
      var test = { service: v.service, key: v.form.key, label: v.form.label, title: v.title, at: Date.now() };
      WT.storage.set('launch.pending', test);
      WT.launch.tryLaunch(ids[0], v.form.data, 'app', v.form.op).then(function (ok) {
        if (!ok) { WT.storage.set('launch.pending', null); WT.notice('The TV refused that launch.', true); }
      });
    });
  };
  function askVerdict() {
    var t = WT.storage.get('launch.pending', null);
    if (!t || Date.now() - t.at > 15 * 60 * 1000) return;
    if (Date.now() - t.at < 1500) return;   // the launch itself can flicker visibility
    WT.storage.set('launch.pending', null);
    setTimeout(function () { sheet.raw(screens.labVerdict(t)); }, 400);
  }
  document.addEventListener('visibilitychange', function () { if (!document.hidden) askVerdict(); });
  setTimeout(askVerdict, 2500);
  h.labVerdict = function (v) {
    var t = v.test, results = WT.storage.get('launch.results', {});
    results[t.service + ':' + t.key] = { verdict: v.verdict, title: t.title, at: Date.now() };
    WT.storage.set('launch.results', results);
    var RANK = { episode: 2, show: 1 };
    if (RANK[v.verdict]) {
      var prev = WT.storage.get('launch.ok.' + t.service, null);
      var prevSaid = prev && results[t.service + ':' + prev];
      // Keep an earlier form that got closer (episode over show).
      if (!(prevSaid && RANK[prevSaid.verdict] > RANK[v.verdict])) WT.storage.set('launch.ok.' + t.service, t.key);
    }
    WT.log('lab verdict', t.service, t.key, v.verdict);
    WT.launch.installed().then(function (list) {
      sheet.raw(screens.lab(list));
      // The row just tested has moved down to Already tested, so the next untested one is at the top.
      nav.focusFirst('[data-on="labTry"]');
    });
  };
  h.labReset = function () {
    WT.storage.set('launch.results', {});
    ['netflix', 'prime', 'disney', 'max', 'peacock', 'paramount', 'appletv'].forEach(function (s) { WT.storage.set('launch.ok.' + s, null); });
    WT.notice('Link results cleared');
    h.lab();
  };

  h.labDial = function (v) {
    WT.launch.dial(v.video).then(function (ok) {
      WT.storage.set('launch.youtube.dial', ok);
      if (!ok) WT.notice('The TV\u2019s cast server didn\u2019t answer.', true);
    });
  };

  // ---------------------------------------------------------------- YouTube row

  h.ytOpen = function (v, el) { WT.trailers.play(v.video, el); };
  h.ytApp = function (v) { WT.launch.video(v.video); };

  /** A channel's recent videos on a page of their own. If YouTube won't list them, the new ones already here have to do. */
  h.ytChannel = function (v) {
    var channel = v.channel;
    var fill = sheet.page(screens.channelPage(channel, null));
    store.youtubeChannel(channel.channelId).then(function (page) {
      fill(screens.channelPage(channel, page.videos));
    }).catch(function (e) {
      WT.log('channel', channel.title, e.message);
      fill(screens.channelPage(channel, channel.videos, 'Only the newest: YouTube didn\u2019t answer with the rest. Try again in a bit.'));
    });
  };

  /** Google's device sign-in: show the code, poll until its owner finishes on a phone, then load the row. */
  var ytPoll = null;
  h.ytConnect = function (v) {
    var riley = v.account === 'riley';
    store.startYouTubeConnect(v.account).then(function (r) {
      if (!r || r.status !== 'pending') {
        return WT.notice(r && r.status === 'not_configured' ? 'YouTube isn\u2019t set up on the server yet.' :
          'Couldn\u2019t start the YouTube sign-in' + (r && r.error ? ': ' + r.error : '.'), true);
      }
      var where = (r.verificationUrl || 'https://www.google.com/device').replace(/^https?:\/\/(www\.)?/, '');
      sheet.raw('<div class="sheet-head"><div class="sheet-title"><h2>Connect ' + (riley ? 'Riley\u2019s ' : '') + 'YouTube</h2>' +
        '<p class="sheet-blurb">On ' + (riley ? 'Riley\u2019s' : 'your') + ' phone, go to <b>' + esc(where) + '</b> and enter this code. ' + (riley ? 'Pick Riley\u2019s own Google account.' : 'Pick the Google account your TV\u2019s YouTube app uses.') + '</p></div></div>' +
        '<div class="yt-code">' + esc(r.userCode) + '</div>' +
        '<p class="sheet-blurb" id="yt-status">Waiting for you to finish on ' + (riley ? 'Riley\u2019s' : 'your') + ' phone\u2026</p>' +
        '<div class="sheet-group"><div class="sheet-btn f" data-on="sClose">Cancel</div></div>');
      clearInterval(ytPoll);
      var every = Math.max(r.interval || 5, 5) * 1000;
      ytPoll = setInterval(function () {
        if (!sheet.isOpen()) { clearInterval(ytPoll); return; }
        store.pollYouTubeConnect(v.account).then(function (p) {
          if (!p || p.status === 'pending') return;
          clearInterval(ytPoll);
          var statusEl = document.getElementById('yt-status');
          if (p.status === 'connected') {
            sheet.close();
            WT.notice((riley ? 'Riley\u2019s ' : '') + 'YouTube connected. The new videos will show up in a minute.');
            store.refreshYouTube();
            setTimeout(store.refreshYouTube, 30000);
            setTimeout(store.refreshYouTube, 90000);
            return;
          }
          var why = { expired: 'The code expired. Close this and try again.', denied: 'Sign-in was declined.' }[p.status] ||
            'Sign-in didn\u2019t finish' + (p.error ? ' (' + p.error + ')' : '') + '.';
          if (statusEl) statusEl.textContent = why;
        }).catch(function () { /* keep polling */ });
      }, every);
    }).catch(function (e) { WT.notice('Couldn\u2019t start the YouTube sign-in: ' + e.message, true); });
  };

  // ---------------------------------------------------------------- news player

  var playerEl = document.getElementById('player');
  var playerVideo = null;
  /** Plays a Top Story video full screen. Left/Right step to the older/newer story, Back returns. */
  h.news = function (v) {
    var returnTo = playerEl.classList.contains('hidden') ? nav.current : playerEl._return;
    playStory(v.video, returnTo);
  };
  function playStory(video, returnTo) {
    playerVideo = video;
    frontIndex = -1;
    var older = video.weather ? null : screens.newsNeighbor(video, -1), newer = video.weather ? null : screens.newsNeighbor(video, 1);
    playerEl.innerHTML = '<video id="news-video" autoplay playsinline src="' + esc(video.videoUrl) + '" poster="' + esc(video.posterUrl || '') + '">' +
      '</video><div class="f player-focus" data-on="newsToggle"></div>' +
      '<div class="player-hint" id="player-hint"><b>' + esc(video.title) + '</b><span>' +
        (older ? '\u25C0 Older' : '') + (older && newer ? '\u2003' : '') + (newer ? 'Newer \u25B6' : '') + '</span></div>';
    playerEl.classList.remove('hidden');
    WT.news.look();
    nav.focusFirst('.player-focus');
    var el = document.getElementById('news-video');
    el.addEventListener('ended', function () { closePlayer(returnTo); });
    el.addEventListener('loadedmetadata', function () { captionsOff(el); });   // captions stay off
    playerEl._return = returnTo;
    var hint = document.getElementById('player-hint');
    setTimeout(function () { if (hint) hint.classList.add('gone'); }, 4000);
  }
  // ---------------------------------------------------------------- today, full screen (js/day.js)
  h.dayOpen = function (v) {
    if (v.day.video) return WT.trailers.play(v.day.video);
    playerEl._return = nav.current;
    playerVideo = null; frontIndex = -1;
    playerEl.innerHTML = WT.day.page(v.day) + '<div class="f player-focus" data-on="dayClose"></div>';
    playerEl.classList.remove('hidden');
    WT.day.opened(playerEl, v.day);
    nav.focusFirst('.player-focus');
  };
  h.dayClose = function () { closePlayer(playerEl._return); };
  // ---------------------------------------------------------------- front page story, full screen
  var frontIndex = -1, lastFront = 0;
  /** Shows one front-page story full screen (its graphic, headline and gist). Left/Right flip, OK goes on, Back returns. */
  h.frontOpen = function (v) {
    if (!store.front) return;
    if (playerEl.classList.contains('hidden')) playerEl._return = nav.current;
    showFront(v.index);
  };
  function showFront(i) {
    var list = store.front.stories, s = list[i];
    if (!s) return;
    frontIndex = lastFront = i;
    playerVideo = null;
    var src = esc(s.imageUrl || '');
    playerEl.innerHTML = '<div class="fp-view" style="--sec:' + esc(screens.sectionColor(s)) + '"><img class="fp-bg" src="' + src + '" alt="">' +
      '<img class="fp-pic" src="' + src + '" alt=""><div class="fp-words"><div class="fp-sec">' + esc(s.section) + '</div><div class="fp-head">' + esc(s.headline) + '</div>' +
      (s.gist ? '<div class="fp-gist">' + esc(s.gist) + '</div>' : '') + '</div>' +
      '<div class="fp-foot"><span>' + esc(s.source && s.source.name ? s.source.name : '') + '</span><span>' +
        (i > 0 ? '\u25C0\u2002' : '') + (i + 1) + ' of ' + list.length + (i < list.length - 1 ? '\u2002\u25B6' : '') + '</span></div></div>' +
      '<div class="f player-focus" data-on="frontNext"></div>';
    playerEl.classList.remove('hidden');
    nav.focusFirst('.player-focus');
  }
  h.frontNext = function () {
    if (store.front && frontIndex < store.front.stories.length - 1) showFront(frontIndex + 1);
    else closePlayer(playerEl._return);
  };
  document.addEventListener('keydown', function (e) {
    if (playerEl.classList.contains('hidden') || frontIndex < 0 || !store.front || (e.keyCode !== 37 && e.keyCode !== 39)) return;
    var next = frontIndex + (e.keyCode === 37 ? -1 : 1);
    if (next < 0 || next >= store.front.stories.length) return;
    showFront(next);
  });

  function captionsOff(el) {
    for (var i = 0; el.textTracks && i < el.textTracks.length; i++) el.textTracks[i].mode = 'disabled';
  }
  h.newsToggle = function () {
    var el = document.getElementById('news-video');
    if (el) { if (el.paused) el.play(); else el.pause(); }
  };
  document.addEventListener('keydown', function (e) {
    if (playerEl.classList.contains('hidden') || !playerVideo || playerVideo.weather || (e.keyCode !== 37 && e.keyCode !== 39)) return;
    var next = screens.newsNeighbor(playerVideo, e.keyCode === 37 ? -1 : 1);
    if (!next) return WT.notice(e.keyCode === 37 ? 'That\u2019s the oldest story.' : 'That\u2019s today\u2019s story.');
    var el = document.getElementById('news-video');
    if (el) { el.pause(); el.removeAttribute('src'); el.load(); }
    playStory(next, playerEl._return);
  });
  function closePlayer(returnTo) {
    WT.day.closed();
    var el = document.getElementById('news-video');
    if (el) { el.pause(); el.removeAttribute('src'); el.load(); }
    playerEl.classList.add('hidden');
    playerEl.innerHTML = '';
    playerVideo = null;
    var fromFront = frontIndex >= 0;
    frontIndex = -1;
    if (fromFront && store.front && returnTo && document.body.contains(returnTo)) {
      // Back from a flipped-to story lands on that story's card.
      var cards = document.querySelectorAll('#front .fp-art');
      returnTo = cards[Math.min(lastFront, cards.length - 1)] || returnTo;
    }
    WT.news.look();
    if (returnTo && document.body.contains(returnTo)) nav.focus(returnTo, { instant: true }); else app.focusContent();
    if (app.pendingRender) { app.pendingRender = false; app.render(true); }   // midnight, or new data, while today's page was up
  }
  nav.onMedia = function () {
    if (playerEl.classList.contains('hidden')) return false;
    h.newsToggle();
    return true;
  };

  // ---------------------------------------------------------------- back

  nav.onBack = function () {
    if (!playerEl.classList.contains('hidden')) return closePlayer(playerEl._return);
    if (sheet.isOpen()) {
      sheet.close();
      if (app.pendingRender) { app.pendingRender = false; app.render(true); }
      return;
    }
    if (switcherOpen()) return closeSwitcher();
    if (app.tab === 'house' && WT.house.back()) return;
    if (nav.current && !tabsEl.contains(nav.current)) {
      var pane = screenEl.querySelector('.scroll-y');
      if (pane) pane.scrollTo({ top: 0, behavior: 'smooth' });
      nav.focus(document.getElementById('tab-' + app.tab));
      return;
    }
    if (app.tab !== 'watching') { app.select('watching'); return; }
    WT.home.stepAside();     // Samsung's own screen, without the TV watcher bringing this app straight back
  };

  // ---------------------------------------------------------------- notices

  var noticeEl = document.getElementById('notice');
  var noticeTimer = null;
  WT.notice = function (text, isError) {
    noticeEl.textContent = text;
    noticeEl.className = isError ? 'error' : '';
    clearTimeout(noticeTimer);
    noticeTimer = setTimeout(function () { noticeEl.className = 'hidden'; }, isError ? 6000 : 3000);
  };

  // ---------------------------------------------------------------- data cadence

  var renderTimer = null;
  var DRAWN_FROM = {
    watching: ['shows', 'topShows', 'topAbroad', 'youtube', 'day', 'heroGame', 'dayTheme'],
    weather: ['weatherVideo'],
    sports: ['sports', 'standings', 'lineupKey', 'heroGame'], movies: ['movies', 'day'], news: ['news'],
    settings: ['shows']      // its "Updated" time
  };
  store.onChange(function (what) {
    Object.keys(DRAWN_FROM).forEach(function (tab) { if (tab !== app.tab && DRAWN_FROM[tab].indexOf(what) >= 0) app.drop(tab); });
    var relevant = DRAWN_FROM[app.tab] || [];
    if (relevant.indexOf(what) < 0) return;
    clearTimeout(renderTimer);
    renderTimer = setTimeout(function () { app.render(true); }, 60);
  });

  function refreshSoon() {
    if (Date.now() - store.lastRefresh > 30000) store.refreshAll();
  }
  document.addEventListener('visibilitychange', function () { if (!document.hidden) refreshSoon(); });
  setInterval(function () { if (!document.hidden) store.refreshShows(); }, 2 * 60 * 1000);
  // Home's and Movies' heroes pick a new set each day (WT.heroDay); redraw them when the date turns over.
  var heroDay = WT.heroDay();
  setInterval(function () {
    var day = WT.heroDay();
    if (day === heroDay) return;
    heroDay = day;
    screens.resetHero('watching'); screens.resetHero('movies');
    store.emit('day');
  }, 5 * 60 * 1000);
  // Tonight's game takes the first hero slide 90 min before it starts and drops off when it ends. Check each minute and
  // after every schedule refresh; redraw Home only when that changes, starting the hero on the game.
  var heroGame = screens.heroGameKey();
  function checkHeroGame() {
    var key = screens.heroGameKey();
    if (key === heroGame) return;
    heroGame = key;
    screens.resetHero('watching');
    store.emit('heroGame');
  }
  // Lineups come out about half an hour before tip-off: ask every minute from three hours before a game until it starts.
  // Game buttons say what OK does, so Sports is redrawn when that changes (announced, or tip-off).
  var lineupKey = screens.lineupKey();
  function checkLineups() {
    var key = screens.lineupKey();
    if (key === lineupKey) return;
    lineupKey = key;
    store.emit('lineupKey');
  }
  setInterval(function () {
    checkHeroGame();
    checkLineups();
    var now = Date.now();
    var soon = ((store.sports && store.sports.games) || []).some(function (g) {
      var wait = new Date(g.startTime).getTime() - now;
      return g.league === 'nba' && wait > 0 && wait < 3 * 3600 * 1000;
    });
    if (soon && !document.hidden) store.refreshLineups();
  }, 60 * 1000);
  store.onChange(function (what) { if (what === 'dayTheme') screens.resetHero('watching'); });
  store.onChange(function (what) { if (what === 'sports' || what === 'lineups') { checkHeroGame(); checkLineups(); } });
  setInterval(function () { if (!document.hidden) { store.refreshSports(); store.refreshStandings(); store.refreshMovies(); store.refreshNews(); store.refreshYouTube(); store.refreshTopShows(); WT.day.refresh(); } }, 15 * 60 * 1000);

  // ---------------------------------------------------------------- clock

  // The time, in line with the menu at its right end. Its own element, so it's still there when a sheet
  // covers the menu or the menu fades in Dog mode and News. Checked every second so that it turns over on the minute; the
  // page is touched once a minute.
  // The date sits before it, quieter, with the day's own little mark when it has one.
  var clockEl = document.getElementById('clock');
  clockEl.innerHTML = '<span id="day-mark"></span><span id="date"></span><span id="time"></span>';
  var dateEl = document.getElementById('date'), timeEl = document.getElementById('time');
  var DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  var MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  function tick() {
    var now = new Date(), m = now.getMinutes();
    var text = (now.getHours() % 12 || 12) + ':' + (m < 10 ? '0' : '') + m;
    var date = DAYS[now.getDay()] + ', ' + MONTHS[now.getMonth()] + ' ' + now.getDate();
    if (timeEl.textContent !== text) timeEl.textContent = text;
    if (dateEl.textContent !== date) dateEl.textContent = date;
    WT.day.tick();
  }
  tick();
  setInterval(tick, 1000);
  document.addEventListener('visibilitychange', tick);

  // ---------------------------------------------------------------- boot

  nav.registerKeys();
  app.tab = 'watching';               // Watching is the default tab at launch, as on Apple TV
  nav.setOwner(app.tab);
  renderTabs();
  show(paneFor(app.tab), false);
  app.focusContent();
  app.booted = true;
  store.refreshAll();
  WT.day.refresh();
  setTimeout(function () { ['sports', 'movies', 'weather', 'news'].forEach(app.warm); }, 4000);
  // Hide quick links for apps this TV doesn't have once the app list is in.
  WT.launch.installed().then(function () {
    if (app.tab !== 'watching') return;
    var moved = app.userMoved;         // this re-render isn't the user moving; keep first-load focus on the hero
    app.render(true);
    app.userMoved = moved;
  });
})();
