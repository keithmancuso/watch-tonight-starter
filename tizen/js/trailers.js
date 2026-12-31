/* Trailers and the TV tab's YouTube videos play inside the app: the picked tile grows into a big
 * player over the tab, with the rest of that tray in a strip below it, and when one ends the next starts. A YouTube
 * video left partway picks up there next time.
 *
 * OK or Play/Pause pauses · Left/Right previous/next (held: back/on 10 s at a time) · Up full screen, Down back ·
 * holding OK opens it in the TV's YouTube app · Back closes. YouTube's own player is a page on the website
 * (public/tv/trailer.html), because YouTube won't play in a page without a web address. Nothing may be drawn over it
 * (YouTube's rules), so the title and strip sit below. Settings' YouTube videos row goes back to the YouTube app. The
 * player isn't signed in to YouTube and has no way to be; the YouTube app is.
 */
(function () {
  var esc = WT.esc, nav = WT.nav;
  var PAGE = 'https://tv.example.com/tv/trailer.html';
  var HOLD_MS = 550, START_MS = 15000;
  var playerEl = document.getElementById('player');
  var trailers = { log: [] };       // what happened, for looking at from the TV's inspector
  WT.trailers = trailers;

  var list = [], at = 0, frame = null, from = null;       // from: the tile or button it was opened from
  var paused = false, failed = false, full = false, slow = null, arrow = null, okTimer = null, okHeld = false;

  function note(what) { trailers.log.push([Date.now()].concat(what)); if (trailers.log.length > 300) trailers.log.shift(); }
  function open() { return !!list.length; }
  function send(message) {
    message.to = 'trailer';
    if (frame && frame.contentWindow) frame.contentWindow.postMessage(message, '*');
  }
  function $(sel) { return playerEl.querySelector(sel); }
  function clock(s) { s = Math.max(0, Math.round(s)); var h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
    return (h ? h + ':' + ('0' + m).slice(-2) : m) + ':' + ('0' + s % 60).slice(-2); }

  trailers.isOpen = open;
  trailers.inApp = function () { return WT.storage.get('trailers.inApp', true); };
  trailers.setInApp = function (on) { WT.storage.set('trailers.inApp', on); };

  function idOf(item) { return WT.launch.youtubeID(item.trailerUrl || item.url) || item.videoId || null; }
  function art(item) { return item.backdropUrl || item.posterUrl || item.thumbnailUrl; }

  // Where a YouTube video was left, by id (the newest 40). Trailers always start over.
  function leftAt(item) { return item.trailerUrl ? 0 : (WT.storage.get('trailers.left', {})[idOf(item)] || 0); }
  function keepPlace() {
    var d = trailers.last, item = list[at];
    if (!d || !item || item.trailerUrl || d.id !== idOf(item) || !d.length) return;
    var left = WT.storage.get('trailers.left', {});
    delete left[d.id];
    if (d.at > 15 && d.at < d.length - 20) left[d.id] = Math.floor(d.at);
    Object.keys(left).slice(0, -40).forEach(function (id) { delete left[id]; });
    WT.storage.set('trailers.left', left);
  }

  /** Everything playable in the tray `el` is in, or only this one (the hero, a menu). */
  function trayOf(item, el) {
    var tray = el && el.closest && el.closest('.tray');
    var all = !tray ? [] : [].map.call(tray.querySelectorAll('.tile.f'), function (t) {
      var v = nav.registry[t.getAttribute('data-k')];
      return v && (v.trailer || v.movie || v.video);
    }).filter(function (m) { return m && idOf(m); });
    return all.indexOf(item) >= 0 ? all : [item];
  }

  /** Plays a movie's or show's trailer (trailerUrl), or a YouTube video. `el` is the tile or button it came from. */
  trailers.play = function (item, el) {
    if (!trailers.inApp() || !idOf(item)) return openApp(item);
    list = trayOf(item, el);
    at = list.indexOf(item);
    from = el || nav.current;
    full = false;
    playerEl.className = 'trailers';
    playerEl.innerHTML = '<div class="tr-stage"><img class="tr-poster" alt=""></div>' +
      '<div class="tr-line"><i></i></div>' +
      '<div class="tr-info"><b></b><span class="tr-facts"></span><span class="tr-state"></span></div>' +
      (list.length > 1 ? '<div class="tr-strip"><div class="tr-row">' + list.map(function (m) {
        return '<div class="tr-thumb"><img src="' + esc(WT.art(art(m), 384)) + '" data-orig="' + esc(art(m)) +
          '" onerror="WT.artFailed(this)" alt=""></div>';
      }).join('') + '</div></div>' : '');
    grow(from);
    window.addEventListener('keydown', onKey, true);
    window.addEventListener('keyup', onKey, true);
    WT.screenSaver(false);
    show();
    return Promise.resolve(true);
  };

  /** The player starts at the tile's place and size and grows from there. */
  function grow(el) {
    var stage = $('.tr-stage'), tile = el && el.closest && el.closest('.tile');
    if (!tile) return;
    var a = tile.getBoundingClientRect(), b = stage.getBoundingClientRect();
    stage.style.transition = 'none';
    stage.style.transform = 'translate(' + (a.left - b.left) + 'px,' + (a.top - b.top) + 'px) scale(' + a.width / b.width + ')';
    stage.getBoundingClientRect();
    stage.style.transition = '';
    stage.style.transform = '';
  }

  function show() {
    var m = list[at], id = idOf(m), start = leftAt(m);
    paused = failed = false;
    var poster = $('.tr-poster');
    poster.src = WT.art(art(m) || 'https://i.ytimg.com/vi/' + id + '/hq720.jpg', 1920);
    $('.tr-info b').textContent = m.title;
    $('.tr-facts').innerHTML = WT.tomato(m.rottenTomatoesScore) + (m.channelTitle ? '<span>' + esc(m.channelTitle) + '</span>' : '') + (list.length > 1 ? '<span>' + (at + 1) + ' of ' + list.length + '</span>' : '');
    $('.tr-line i').style.transform = 'scaleX(0)';
    state('Loading\u2026');
    [].forEach.call(playerEl.querySelectorAll('.tr-thumb'), function (t, i) { t.classList.toggle('on', i === at); });
    var row = $('.tr-row');
    if (row) row.style.transform = 'translateX(' + -Math.max(0, Math.min(at - 2, list.length - 7)) * 236 + 'px)';
    note(['load', id, m.title]);
    if (frame) send({ cmd: 'load', id: id, start: start });
    else {
      frame = document.createElement('iframe');
      frame.setAttribute('allow', 'autoplay; encrypted-media');
      frame.setAttribute('tabindex', '-1');
      frame.src = PAGE + '?v=' + id + (start ? '&t=' + start : '');
      $('.tr-stage').appendChild(frame);
    }
    clearTimeout(slow);
    slow = setTimeout(function () { fail('no answer'); }, START_MS);
  }

  function state(text) { $('.tr-state').textContent = text; }

  function fail(why) {
    clearTimeout(slow);
    failed = true;
    note(['failed', why]);
    WT.log('trailer', list[at].title, 'failed', why);
    setFull(false);
    state('Won\u2019t play here. OK opens it in YouTube.');
  }

  function setFull(on) {
    full = on;
    playerEl.classList.toggle('full', on);
  }

  function step(by) {
    if (!list[at + by]) return false;
    keepPlace();
    at += by;
    show();
    return true;
  }

  function toggle() {
    if (failed) return inYouTube();
    paused = !paused;
    send({ cmd: paused ? 'pause' : 'play' });
    if (paused) state('Paused');
  }

  function openApp(item) { return item.trailerUrl ? WT.launch.trailerInYouTube(item) : WT.launch.video(item); }
  function inYouTube() {
    var m = list[at];
    trailers.close();
    openApp(m);
  }

  trailers.close = function () {
    if (!open()) return;
    var m = list[at];
    keepPlace();
    WT.screenSaver(true);
    clearTimeout(slow); clearTimeout(okTimer);
    window.removeEventListener('keydown', onKey, true);
    window.removeEventListener('keyup', onKey, true);
    list = []; frame = null; arrow = null; okTimer = null;
    playerEl.className = 'hidden';
    playerEl.innerHTML = '';            // takes the YouTube page with it, so the TV's video decoder is free again
    note(['closed']);
    // Back on the tile of the last trailer played, which the tab may have redrawn meanwhile.
    var tray = from && from.closest && from.closest('.tray'), to = from;
    if (tray || !from || !document.body.contains(from)) {
      var tiles = [].slice.call((tray && document.body.contains(tray) ? tray : document.getElementById('screen')).querySelectorAll('.tile.f'));
      to = tiles.filter(function (t) { var v = nav.registry[t.getAttribute('data-k')]; var x = v && (v.trailer || v.movie || v.video); return x && x.title === m.title; })[0] || from;
    }
    if (to && document.body.contains(to)) nav.focus(to, { instant: true }); else WT.app.focusContent();
    if (WT.app.pendingRender) { WT.app.pendingRender = false; WT.app.render(true); }   // news that came in while it was up
  };

  window.addEventListener('message', function (e) {
    var d = e.data || {};
    if (!open() || !frame || e.source !== frame.contentWindow || d.wt !== 'trailer') return;
    if (d.event !== 'time') note([d.event, d.id, d.state == null ? d.code : d.state, d.after]);
    if (d.event === 'ready') { frame.classList.add('up'); return; }
    if (d.id !== idOf(list[at])) return;     // the one before it, still winding down
    if (d.event === 'error') return fail(d.code);
    if (d.event === 'muted') return WT.notice('The TV started this one without sound.', true);
    if (d.event === 'time') {
      trailers.last = d;
      if (d.length) $('.tr-line i').style.transform = 'scaleX(' + Math.min(d.at / d.length, 1) + ')';
      if (!paused && !failed && d.length) state(clock(d.at) + ' / ' + clock(d.length));
    }
    if (d.event === 'state') {
      if (d.state === 1) { clearTimeout(slow); failed = false; if (paused) send({ cmd: 'pause' }); }
      if (d.state === 0 && !step(1)) trailers.close();
    }
  });

  // The remote belongs to the app: YouTube's page never keeps the focus, or the keys would go there.
  window.addEventListener('blur', function () {
    if (open()) setTimeout(function () { if (frame) frame.blur(); window.focus(); }, 0);
  });

  /** Letting go of a held OK isn't another OK on the tile underneath. */
  function swallow(e) {
    if (e.keyCode !== 13) return;
    window.removeEventListener('keyup', swallow, true);
    e.preventDefault(); e.stopImmediatePropagation();
  }

  function onKey(e) {
    var key = e.keyCode, down = e.type === 'keydown';
    e.preventDefault();
    e.stopImmediatePropagation();
    if (key === 13) {
      if (down) {
        if (okTimer) return;
        okHeld = false;
        okTimer = setTimeout(function () { okHeld = true; window.addEventListener('keyup', swallow, true); inYouTube(); }, HOLD_MS);
      } else if (okTimer) {        // no timer: this is the end of the press that opened the player
        clearTimeout(okTimer); okTimer = null;
        if (!okHeld) toggle();
      }
      return;
    }
    if (key === 37 || key === 39) {
      var way = key === 37 ? -1 : 1;
      if (down) {
        if (!arrow || arrow.key !== key) { arrow = { key: key, last: Date.now(), held: false }; return; }
        if (Date.now() - arrow.last < (arrow.held ? 350 : HOLD_MS)) return;
        arrow.held = true; arrow.last = Date.now();
        send({ cmd: 'seek', by: way * 10 });
      } else if (arrow) {
        if (!arrow.held && !step(way) && list.length > 1) WT.notice(way < 0 ? 'That\u2019s the first one.' : 'That\u2019s the last one.');
        arrow = null;
      }
      return;
    }
    if (!down) return;
    if (key === 38 && !failed) setFull(true);
    else if (key === 40) setFull(false);
    else if (key === 417 || key === 412) send({ cmd: 'seek', by: key === 417 ? 10 : -10 });
    else if (key === 415 || key === 19 || key === 10252) { if (key === 10252 || (key === 19) !== paused || failed) toggle(); }
    else if (key === 413) trailers.close();
    else if (key === 10009 || key === 27 || key === 8) { if (full) setFull(false); else trailers.close(); }
  }

  // Another app in front, or the TV off: it waits, paused.
  document.addEventListener('visibilitychange', function () {
    if (open() && document.hidden && !paused && !failed) { paused = true; keepPlace(); send({ cmd: 'pause' }); state('Paused'); }
  });
})();
