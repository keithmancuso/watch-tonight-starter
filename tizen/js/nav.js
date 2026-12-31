/* Remote control: spatial focus between `.f` elements, select vs long-press on OK, Back, Play/Pause.
 *
 * Every focusable element has class `f`. `data-on` names the handler for OK, `data-hold` the long-press handler
 * (defaults to `data-on`), `data-play` the Play/Pause handler, `data-step` the Left/Right one (-1 or 1), `data-spin` the Up/Down one; `data-k` is the registry key passed to the handler.
 * While the sheet or the tab switcher is open, focus stays inside it.
 */
(function () {
  var KEY = { LEFT: 37, UP: 38, RIGHT: 39, DOWN: 40, ENTER: 13, BACK: 10009, ESC: 27, BACKSPACE: 8,
    PLAY: 415, PAUSE: 19, PLAYPAUSE: 10252, STOP: 413 };
  var HOLD_MS = 550;

  var nav = { current: null, handlers: {}, registry: {}, seq: 0, onBack: null, onFocus: null };
  WT.nav = nav;

  // Keys belong to whatever is being drawn (a tab, the tab bar), so a tab kept ready in the background still has its
  // own when another one is redrawn.
  var owner = 'app', owned = {};
  nav.register = function (value) {
    var key = 'k' + (++nav.seq);
    nav.registry[key] = value;
    (owned[owner] = owned[owner] || []).push(key);
    return key;
  };

  /** Draws `who` afresh: forgets its old keys, and files the ones `draw` registers under its name. */
  nav.drawFor = function (who, draw) {
    var before = owner;
    (owned[who] || []).forEach(function (key) { delete nav.registry[key]; });
    owned[who] = [];
    owner = who;
    try { return draw(); } finally { owner = before; }
  };
  /** Keys registered outside a full draw (the hero moving on, a sheet) go to this tab. */
  nav.setOwner = function (who) { owner = who; };

  function scope() {
    var sheet = document.getElementById('sheet');
    if (!sheet.classList.contains('hidden')) return sheet;
    var switcher = document.getElementById('switcher');
    if (!switcher.classList.contains('hidden')) return switcher;
    var player = document.getElementById('player');
    if (!player.classList.contains('hidden')) return player;
    return document.getElementById('app');
  }

  function focusables() {
    var root = scope();
    return [].slice.call(root.querySelectorAll('.f')).filter(function (el) {
      if (el.offsetParent === null && el.style.position !== 'fixed') return false;
      if (root.id === 'app' && (el.closest('#sheet') || el.closest('#player') || el.closest('#screen-out'))) return false;
      return !el.classList.contains('disabled');
    });
  }

  nav.focus = function (el, options) {
    if (!el) return;
    if (nav.current) {
      nav.current.classList.remove('focused');
      var oldCard = nav.current.parentNode;
      if (oldCard && oldCard.classList) oldCard.classList.remove('has-focus');
    }
    nav.current = el;
    el.classList.add('focused');
    // Lights up the title under a focused tile (a class on the card instead of a `:has()` rule, which made every
    // focus move restyle the whole screen on the TV).
    if (el.parentNode && el.parentNode.classList) el.parentNode.classList.add('has-focus');
    reveal(el, options && options.instant);
    if (nav.onFocus) nav.onFocus(el);
  };

  /** Nothing has focus until the next `focus` (a page that is still loading). */
  nav.blur = function () {
    if (!nav.current) return;
    nav.current.classList.remove('focused');
    if (nav.current.parentNode && nav.current.parentNode.classList) nav.current.parentNode.classList.remove('has-focus');
    nav.current = null;
  };

  /** Scrolls the nearest horizontal row and the screen so `el` is comfortably in view. */
  function reveal(el, instant) {
    var behavior = instant ? 'auto' : 'smooth';
    var row = el.closest('.row-scroll');
    if (row) {
      var r = el.getBoundingClientRect(), rr = row.getBoundingClientRect();
      var pad = 96;
      if (r.left < rr.left + pad) row.scrollBy({ left: r.left - rr.left - pad, behavior: behavior });
      else if (r.right > rr.right - pad) row.scrollBy({ left: r.right - rr.right + pad, behavior: behavior });
    }
    var pane = el.closest('.scroll-y');
    if (pane) {
      var e = el.closest('.reveal-unit') || el;
      var b = e.getBoundingClientRect(), pb = pane.getBoundingClientRect();
      var top = Number(e.getAttribute('data-reveal-top') || pane.getAttribute('data-top') || 160);
      if (e.hasAttribute('data-scroll-top')) {
        pane.scrollTo({ top: 0, behavior: behavior });
      } else if (b.top < pb.top + top) {
        pane.scrollBy({ top: b.top - pb.top - top, behavior: behavior });
      } else if (b.bottom > pb.bottom - 60) {
        // Never scroll the top past its margin: a unit taller than the space left (a Movies shelf with a two-line
        // title) would otherwise flip between the two margins on every Left/Right and make the row jump.
        var down = Math.min(b.bottom - pb.bottom + 60, b.top - pb.top - top);
        if (down > 0) pane.scrollBy({ top: down, behavior: behavior });
      }
    }
  }

  nav.focusFirst = function (selector) {
    var root = scope();
    var el = selector ? root.querySelector(selector) : null;
    if (!el || !el.classList.contains('f')) el = focusables()[0];
    nav.focus(el, { instant: true });
  };

  /** Geometric nearest neighbour in a direction, preferring elements that overlap on the other axis. */
  function move(dir, repeat) {
    if (nav.beforeMove) nav.beforeMove(dir);
    var cur = nav.current;
    var list = focusables();
    if (!cur || list.indexOf(cur) < 0) { nav.focus(list[0]); return; }
    // Something that pages in place (the Home hero) takes Left/Right itself.
    var step = (dir === 'left' || dir === 'right') && cur.getAttribute('data-step');
    if (step && nav.handlers[step]) { nav.handlers[step](dir === 'left' ? -1 : 1, cur); return; }
    // Dog mode's settings turn with Up/Down.
    var spin = (dir === 'up' || dir === 'down') && cur.getAttribute('data-spin');
    if (spin && nav.handlers[spin]) { nav.handlers[spin](dir === 'up' ? -1 : 1, cur); return; }
    // Rows can pin a target for Up/Down (e.g. the tab bar always lands on the selected tab).
    // A pin can list fallbacks separated by `||`; the first one that matches a visible element wins.
    var pinned = cur.getAttribute('data-' + dir);
    if (pinned) {
      var target = null;
      pinned.split('||').some(function (sel) {
        var el = scope().querySelector(sel.trim());
        if (el && list.indexOf(el) >= 0) target = el;
        return !!target;
      });
      if (target) { nav.focus(target, { instant: repeat }); return; }
    }
    var c = cur.getBoundingClientRect();
    var cx = (c.left + c.right) / 2, cy = (c.top + c.bottom) / 2;
    var best = null, bestScore = Infinity;
    // The menu bar floats over the page, so by position alone an icon can be the nearest thing to a page element. Left
    // and Right never cross between the two, and Up from the page reaches the menu only when nothing on the page is
    // above, landing on the current tab. (Right in the Sports filter went Home, Up from the Weather chart to Dog mode.)
    var inBar = !!cur.closest('#tabs');
    // Left/Right stay in their row: past the end of one, a longer row above or below used to be the nearest thing.
    var row = (dir === 'left' || dir === 'right') && cur.closest('.row-scroll');
    list.forEach(function (el) {
      if (el === cur || (row && !row.contains(el))) return;
      var crosses = !!el.closest('#tabs') !== inBar;
      if (crosses && (dir === 'left' || dir === 'right')) return;
      if (inBar && !crosses && (dir === 'up' || dir === 'down')) return;   // Down on a page with nothing to focus stays put
      var r = el.getBoundingClientRect();
      var x = (r.left + r.right) / 2, y = (r.top + r.bottom) / 2;
      var primary, cross, overlap;
      if (dir === 'left' || dir === 'right') {
        primary = dir === 'left' ? c.left - r.right : r.left - c.right;
        if ((dir === 'left' ? x >= cx : x <= cx)) return;
        overlap = Math.min(c.bottom, r.bottom) - Math.max(c.top, r.top);
        cross = Math.abs(y - cy);
      } else {
        primary = dir === 'up' ? c.top - r.bottom : r.top - c.bottom;
        if ((dir === 'up' ? y >= cy : y <= cy)) return;
        overlap = Math.min(c.right, r.right) - Math.max(c.left, r.left);
        cross = Math.abs(x - cx);
        // Moving between rows: favour the element nearest the left edge of what's on screen, like tvOS.
        if (el.closest('.row-scroll')) {
          var rowRect = el.closest('.row-scroll').getBoundingClientRect();
          if (r.right < rowRect.left || r.left > rowRect.right) return;
        }
      }
      var score = Math.max(primary, 0) + (overlap > 0 ? 0 : 1000) + cross * (dir === 'up' || dir === 'down' ? 0.3 : 2) +
        (crosses && !inBar ? 1e6 : 0);
      if (score < bestScore) { bestScore = score; best = el; }
    });
    if (best && !inBar && best.closest('#tabs')) {
      best = document.querySelector('#tabs .tab.selected') || best;
      // A hero without a button (a game hours away) takes no focus, so nothing else brings the page back to its top.
      var pane = cur.closest('.scroll-y');
      if (pane) pane.scrollTo({ top: 0, behavior: repeat ? 'auto' : 'smooth' });
    }
    // A held arrow key jumps instead of gliding: stacked smooth scrolls lag behind the focus on the TV.
    if (best) nav.focus(best, { instant: repeat });
  }

  function run(attr, el) {
    if (!el) return;
    var name = el.getAttribute(attr) || (attr === 'data-hold' ? el.getAttribute('data-on') : null);
    if (!name || !nav.handlers[name]) return;
    nav.handlers[name](nav.registry[el.getAttribute('data-k')], el);
  }

  var holdTimer = null, holding = false, held = false;

  document.addEventListener('keydown', function (e) {
    switch (e.keyCode) {
      case KEY.LEFT: move('left', e.repeat); break;
      case KEY.RIGHT: move('right', e.repeat); break;
      case KEY.UP: move('up', e.repeat); break;
      case KEY.DOWN: move('down', e.repeat); break;
      case KEY.ENTER:
        if (!holding) {
          holding = true; held = false;
          var el = nav.current;
          holdTimer = setTimeout(function () { held = true; run('data-hold', el); }, HOLD_MS);
        }
        break;
      case KEY.BACK: case KEY.ESC: case KEY.BACKSPACE:
        if (nav.onBack) nav.onBack();
        break;
      case KEY.PLAY: case KEY.PAUSE: case KEY.PLAYPAUSE:
        if (nav.onMedia && nav.onMedia(e.keyCode)) break;
        run('data-play', nav.current);
        break;
      default: return;
    }
    e.preventDefault();
  });

  document.addEventListener('keyup', function (e) {
    if (e.keyCode !== KEY.ENTER) return;
    clearTimeout(holdTimer);
    var wasHeld = held;
    holding = false; held = false;
    if (!wasHeld) run('data-on', nav.current);
    e.preventDefault();
  });

  nav.registerKeys = function () {
    if (typeof tizen === 'undefined' || !tizen.tvinputdevice) return;
    ['MediaPlay', 'MediaPause', 'MediaPlayPause', 'MediaStop', 'MediaFastForward', 'MediaRewind'].forEach(function (k) {
      try { tizen.tvinputdevice.registerKey(k); } catch (e) { /* key not on this remote */ }
    });
  };
})();
