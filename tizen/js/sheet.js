/* The one show menu (Kit `ShowActionsMenu`): a panel on the right with the show's art and
 * facts, then Watch on {App} · Watch Trailer · Star → Move to every status → Watcher. Also the movie and game menus. */
(function () {
  var esc = WT.esc, store = WT.store, nav = WT.nav;
  var sheetEl = document.getElementById('sheet');
  var returnFocus = null;

  var sheet = {};
  WT.sheet = sheet;

  sheet.isOpen = function () { return !sheetEl.classList.contains('hidden'); };

  function button(label, handler, value, extra) {
    var k = nav.register(value);
    return '<div class="sheet-btn f' + (extra || '') + '" data-on="' + handler + '" data-k="' + k + '">' + label + '</div>';
  }

  function open(html, extra) {
    returnFocus = nav.current;
    sheetEl.innerHTML = '<div class="sheet-scrim"></div><div class="sheet-panel scroll-y' + (extra || '') + '" data-top="136">' + html + '</div>';
    sheetEl.classList.remove('hidden');
    requestAnimationFrame(function () { sheetEl.classList.add('shown'); });
    nav.focusFirst('.sheet-btn');
  }

  /** Lets the panel slide off on its own once focus has already gone back: a leftover with nothing in it to focus. */
  function slideOut() {
    var ghost = document.createElement('div');
    ghost.className = 'sheet-out';
    ghost.setAttribute('aria-hidden', 'true');
    var panel = sheetEl.querySelector('.sheet-panel'), at = panel ? panel.scrollTop : 0;
    while (sheetEl.firstChild) ghost.appendChild(sheetEl.firstChild);
    [].forEach.call(ghost.querySelectorAll('.f'), function (el) { el.classList.remove('f', 'focused'); });
    [].forEach.call(ghost.querySelectorAll('[id]'), function (el) { el.removeAttribute('id'); });
    sheetEl.parentNode.insertBefore(ghost, sheetEl);
    if (panel) panel.scrollTop = at;
    requestAnimationFrame(function () { requestAnimationFrame(function () { ghost.classList.add('gone'); }); });
    setTimeout(function () { ghost.parentNode.removeChild(ghost); }, 320);
  }

  sheet.close = function () {
    if (!sheet.isOpen()) return;
    slideOut();
    sheetEl.classList.remove('shown');
    sheetEl.classList.add('hidden');
    sheetEl.innerHTML = '';
    if (returnFocus && document.body.contains(returnFocus)) nav.focus(returnFocus, { instant: true });
    else WT.app.focusContent();
  };

  /** `subject` is {kind:'show', show} or {kind:'tile', tile}. A tile already on a list acts on that row. */
  sheet.show = function (subject) {
    var show = subject.kind === 'show' ? (store.showByID(subject.show._id) || subject.show) : store.libraryShow(subject.tile.title);
    var tile = subject.tile || null;
    var item = show || tile;
    var status = show ? WT.effectiveStatus(show) : null;
    var here = !!item.service;       // false: a show from outside the US that none of the services here has
    var svc = here && WT.service(WT.launch.serviceFor(item.appUrl, item.service));
    var thumb = item.thumbnailUrl || (tile && tile.thumbnailUrl);
    var rt = show ? WT.ratingPercent(show) : (tile.rottenTomatoesScore != null ? Math.round(tile.rottenTomatoesScore) : null);
    if (rt == null && tile && tile.rottenTomatoesScore != null) rt = Math.round(tile.rottenTomatoesScore);

    var facts = [];
    if (status) facts.push(esc(WT.STATUS[status]));
    if (show && WT.displayProgress(show)) facts.push(esc(WT.displayProgress(show)));
    if (show && WT.nextEpisodeLine(show)) facts.push(esc(WT.nextEpisodeLine(show)));
    if (show && show.metacriticScore != null) facts.push('MC ' + Math.round(show.metacriticScore));
    var blurb = tile ? (tile.tagline || tile.note || '') : '';

    var target = show || tile;
    var html = '<div class="sheet-head">' + (thumb ? '<img src="' + esc(WT.art(thumb, 750)) + '" data-orig="' + esc(thumb) + '" onerror="WT.artFailed(this)" alt="">' : '') +
      '<div class="sheet-title"><h2>' + esc(item.title) + '</h2>' +
      '<div class="sheet-meta"><span class="svc">' + (here ? '<i style="background:' + WT.service(item.service).color + '"></i>' + esc(WT.service(item.service).name) : esc(WT.whereElse(item))) + '</span>' +
      WT.tomato(rt) + '</div>' +
      (facts.length ? '<div class="sheet-facts">' + facts.join(' · ') + '</div>' : '') +
      (blurb ? '<p class="sheet-blurb">' + esc(blurb) + '</p>' : '') + '</div></div>';

    html += '<div class="sheet-group">';
    if (here) html += button('\u25B6 Watch on ' + esc(svc.app), 'sWatch', target, ' primary');
    var trailer = [target, tile].filter(function (t) { return t && t.trailerUrl; })[0];
    if (trailer) html += button('Watch Trailer', 'sTrailer', trailer, here ? '' : ' primary');
    if (!here && !trailer) html += button('Close', 'sClose', null);
    html += '</div>';
    if (!here) return open(html);    // the lists only hold shows with a service to open

    var starred = show && show.isStarred;
    var starLabel = starred ? 'Unstar' : (status && WT.STAR_ELIGIBLE[status] ? 'Star' : 'Star in Up Next');
    html += '<div class="sheet-group">' + button((starred ? '\u2606 ' : '\u2605 ') + starLabel, 'sStar', { show: show, tile: tile }) + '</div>';

    var verb = show ? 'Move to' : 'Add to';
    html += '<div class="sheet-label">' + verb + '</div><div class="sheet-group">';
    var statuses = WT.MENU_STATUSES.slice();
    if (status === 'recommended') statuses.push('recommended');
    statuses.forEach(function (s) {
      var current = s === status;
      html += button(esc(WT.menuStatusName(s)) + (current ? '<span class="check">\u2713</span>' : ''), 'sStatus',
        { show: show, tile: tile, status: s }, current ? ' current' : '');
    });
    html += '</div>';

    if (show) {
      html += '<div class="sheet-label">Watcher</div><div class="sheet-group">';
      WT.WATCHERS.forEach(function (w) {
        var current = WT.effectiveWatcher(show) === w.id;
        html += button(esc(w.name) + (current ? '<span class="check">\u2713</span>' : ''), 'sWatcher', { show: show, watcher: w.id }, current ? ' current' : '');
      });
      html += '</div>';
    }
    open(html);
  };

  sheet.movie = function (movie) {
    var facts = [(movie.releaseDate || '').slice(0, 4) || movie.year, movie.runtime && Math.floor(movie.runtime / 60) + 'h ' + (movie.runtime % 60) + 'm'].filter(Boolean);
    var html = '<div class="sheet-head poster">' + (movie.posterUrl ? '<img src="' + esc(WT.art(movie.posterUrl, 384)) + '" data-orig="' + esc(movie.posterUrl) + '" onerror="WT.artFailed(this)" alt="">' : '') +
      '<div class="sheet-title"><h2>' + esc(movie.title) + '</h2><div class="sheet-meta">' + WT.tomato(movie.rottenTomatoesScore) +
      (movie.imdbScore ? '<span>IMDb ' + movie.imdbScore + '</span>' : '') + '</div>' +
      (facts.length ? '<div class="sheet-facts">' + esc(facts.join(' \u00B7 ')) + '</div>' : '') +
      '<p class="sheet-blurb">' + esc(movie.synopsis || '') + '</p></div></div><div class="sheet-group">';
    if (movie.streamingService && movie.streamingUrl) {
      html += button('\u25B6 Watch on ' + esc(WT.service(WT.launch.serviceFor(movie.streamingUrl, movie.streamingService)).app), 'sURL',
        { url: movie.streamingUrl, service: movie.streamingService }, ' primary');
    }
    if (movie.appleUrl) {
      var label = movie.rentPrice != null ? 'Rent on Apple TV · ' + WT.money(movie.rentPrice) : 'Open in Apple TV';
      html += button(esc(label), 'sURL', { url: movie.appleUrl, service: 'appletv' }, movie.streamingService ? '' : ' primary');
    }
    if (movie.trailerUrl) html += button('Watch Trailer', 'sTrailer', movie, movie.appleUrl || (movie.streamingService && movie.streamingUrl) ? '' : ' primary');
    html += '</div><div class="sheet-group">' + button('Not for me', 'sDismiss', movie) + '</div>';
    open(html);
  };

  /** The two starting fives side by side, matched by position: away left, home right, as in the title. */
  function lineups(game) {
    var l = store.lineups[game.id];
    if (!l) return '';
    function head(team, side) {
      return '<div class="lu-team">' + (team.logo ? '<img src="' + esc(team.logo) + '" alt="">' : '') + '<div><b>' + esc(team.shortName) + '</b>' +
        (side.confirmed ? '' : '<span>' + (side.players.length ? 'Expected, not announced yet' : 'Not announced yet') + '</span>') + '</div></div>';
    }
    function player(p) {
      if (!p) return '<div class="lu-player"></div>';
      return '<div class="lu-player"><img src="' + esc(WT.art(p.photo, 256)) + '" data-orig="' + esc(p.photo) + '" onerror="WT.artFailed(this)" alt=""><div><span>' + esc(p.firstName) + '</span><b>' + esc(p.lastName) + '</b></div></div>';
    }
    var rows = (l.away.players.length ? l.away : l.home).players.map(function (p, i) {
      return '<div class="lu-row">' + player(l.away.players[i]) + '<i>' + esc(p.position) + '</i>' + player(l.home.players[i]) + '</div>';
    }).join('');
    return '<div class="lineups"><div class="lu-row">' + head(game.away, l.away) + '<i></i>' + head(game.home, l.home) + '</div>' + rows + '</div>';
  }

  sheet.game = function (game) {
    var lineup = lineups(game);
    var html = '<div class="sheet-head"><div class="sheet-title"><h2>' + esc(game.title) + '</h2>' +
      '<div class="sheet-facts">' + esc(WT.dayLabel(new Date(game.startTime)) + ' · ' + (game.timeTBD ? 'TBD' : WT.clock(new Date(game.startTime)))) +
      (game.broadcasts && game.broadcasts.length ? ' · ' + esc(game.broadcasts.join(', ')) : '') + '</div></div></div>' + lineup + '<div class="sheet-group">';
    (game.watch || []).forEach(function (w, i) {
      html += button('\u25B6 Watch on ' + esc(WT.service(w.service).app), 'sURL', { url: w.url, service: w.service }, i === 0 ? ' primary' : '');
    });
    if (!(game.watch || []).length) html += '<p class="sheet-blurb">Not on any of your services.</p>' + button('Close', 'sClose', null);
    if (WT.app.tab === 'watching') html += button('See all games', 'sGames', null);
    html += '</div>';
    open(html, lineup ? ' wide' : '');
  };

  sheet.raw = function (html) { open(html); };

  /** A full-screen page over the tab, closed with Back like any sheet. Returns a function that replaces what's on it,
   *  if it's still up, and moves focus to its first tile. Until then nothing has focus, so OK can't reach the tab. */
  sheet.page = function (html) {
    open(html, ' page');
    var panel = sheetEl.querySelector('.sheet-panel');
    if (!panel.contains(nav.current)) nav.blur();
    return function (next) {
      if (!sheet.isOpen() || !sheetEl.contains(panel)) return;
      panel.innerHTML = next;
      nav.focusFirst('.tile.f');
    };
  };

  // ---------------------------------------------------------------- handlers

  nav.handlers.sClose = function () { sheet.close(); };
  nav.handlers.sGames = function () { sheet.close(); WT.app.select('sports'); WT.app.focusContent(); };
  nav.handlers.sWatch = function (target) { sheet.close(); WT.launch.show(target); };
  nav.handlers.sTrailer = function (target) { sheet.close(); WT.launch.trailer(target); };
  nav.handlers.sURL = function (v) { sheet.close(); WT.launch.url(v.url, v.service).then(function (ok) {
    if (!ok) WT.notice('Couldn\u2019t open ' + WT.service(v.service).app + '.', true);
  }); };
  nav.handlers.sDismiss = function (movie) { sheet.close(); store.dismissMovie(movie); };
  nav.handlers.sStar = function (v) {
    sheet.close();
    if (v.show) return v.show.isStarred ? store.setStarred(v.show, false) : store.star(v.show);
    store.addTile(v.tile, 'up_next', true);
  };
  nav.handlers.sStatus = function (v) {
    sheet.close();
    if (v.show) { if (WT.effectiveStatus(v.show) !== v.status) store.setStatus(v.show, v.status); return; }
    store.addTile(v.tile, v.status, false);
  };
  nav.handlers.sWatcher = function (v) {
    sheet.close();
    if (WT.effectiveWatcher(v.show) !== v.watcher) store.setWatcher_(v.show, v.watcher);
  };
})();
