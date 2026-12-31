/* The News tab's main video. It fills the screen and plays with sound as soon as the tab opens, and the menu and controls
 * fade away after a few seconds, the same way as Dog mode. Down goes to the other stories: the video
 * waits while it is out of sight and carries on when he comes back up. It plays once, then stays on its last picture.
 */
(function () {
  var news = {};
  WT.news = news;

  var root = null, video = null;      // the tab on screen and its <video>; null when the tab is closed
  var want = false, at = 0, ended = false;   // meant to be playing · where it was when it last let go of the decoder
  var startTimer = null, openedAt = 0, hiddenAt = 0;

  function inView() { return !!root && !document.hidden && !WT.coveredUp() && !WT.screens.newsHeroHidden(); }
  function button() { return root && root.querySelector('.stage .hero-btn'); }

  var fade = WT.fadeChrome({
    after: 5000,      // sooner than Dog mode: the video is under a minute
    ready: function () { return want && inView() && !(root.querySelector('.scroll-y') || root).scrollTop; },
    faded: function () {
      if (WT.nav.current !== button()) WT.nav.focus(button(), { instant: true });
    },
    back: function () { WT.nav.focus(document.getElementById('tab-news'), { instant: true }); },
    // One press of Down goes to the stories even with the controls away, and Play/Pause pauses.
    pass: function (key) { return key === 40 || key === 415 || key === 19 || key === 10252; }
  });

  function drawButton() {
    var el = button();
    if (el) el.textContent = want ? '\u275A\u275A Pause' : ended ? '\u25B6 Play again' : '\u25B6 Play';
  }
  function drawLine() {
    var line = root && root.querySelector('.stage-line i');
    if (line && video.duration) line.style.transform = 'scaleX(' + Math.min(video.currentTime / video.duration, 1) + ')';
  }

  function load() {
    if (video.getAttribute('src')) return;
    video.setAttribute('src', root.querySelector('.stage').getAttribute('data-src'));
    video.load();
  }
  /** Lets go of the TV's video decoder, remembering the place. */
  function rest() {
    if (!video || !video.getAttribute('src')) return;
    if (!ended && video.readyState > 0) at = video.currentTime;
    video.pause(); video.removeAttribute('src'); video.load();
  }

  /** Plays or rests to match what's on screen: scrolled away, another app in front, or the full-screen player open. */
  news.look = function () {
    if (!video) return;
    if (!inView()) { fade.hold(); rest(); return; }
    if (!want) { if (at) load(); return; }
    load();
    if (!video.paused) return;
    var el = video, p = el.play();
    if (p && p.catch) p.catch(function (e) {
      if (!e || e.name !== 'NotAllowedError' || el.muted) return;   // let go of on purpose, or no internet
      WT.log('news', 'sound refused, playing muted');
      el.muted = true;
      var again = el.play();
      if (again && again.catch) again.catch(function () {});
    });
    fade.wake();
  };

  function mount(pane) {
    root = pane;
    video = pane.querySelector('#news-stage');
    want = ended = false; at = 0;
    if (!video) return;
    var el = video;
    el.muted = false;
    el.onloadedmetadata = function () {
      for (var i = 0; el.textTracks && i < el.textTracks.length; i++) el.textTracks[i].mode = 'disabled';   // no captions
      if (at) el.currentTime = at;
    };
    el.ontimeupdate = drawLine;
    el.onended = function () {
      want = false; ended = true; at = 0;
      drawButton(); fade.hold();
    };
    el.onerror = function () {
      if (!el.getAttribute('src')) return;
      WT.log('news', 'video failed', el.error && el.error.code);
      if (want) WT.notice('The news video didn\u2019t load.', true);
      rest();
      want = false;
      drawButton(); fade.hold();
    };
    pane.querySelector('.stage-line i').style.transform = '';
    drawButton();
  }

  /** The tab came up: play in a moment, so passing over it on the way to Dog mode or Settings says nothing. */
  news.enter = function (pane) {
    mount(pane);
    openedAt = Date.now();
    hiddenAt = 0;
    fade.listen();
    startSoon();
  };
  function startSoon() {
    clearTimeout(startTimer);
    startTimer = setTimeout(function () {
      if (!root || want || ended) return;
      if (document.hidden) return startSoon();
      if (video) news.play();
    }, 600);
  }

  news.leave = function () {
    clearTimeout(startTimer);
    fade.unlisten();
    want = false;
    rest();
    drawButton();
    root = video = null;
  };

  /** New stories came in while the tab is up. The same day's video stays where it is and only the page under it changes;
   *  returns the pane to show. A new day's video waits for Play, unless the tab has only just opened and had none yet. */
  news.redrawn = function (old, fresh) {
    if (!root) return fresh;
    var was = old && old.querySelector('.stage'), now = fresh.querySelector('.stage');
    if (was && now && was.getAttribute('data-date') === now.getAttribute('data-date') && was.getAttribute('data-src') === now.getAttribute('data-src')) {
      while (old.lastChild !== was) old.removeChild(old.lastChild);
      was.querySelector('.stage-more').textContent = now.querySelector('.stage-more').textContent;
      while (now.nextSibling) old.appendChild(now.nextSibling);
      return old;
    }
    fade.hold();
    clearTimeout(startTimer);
    rest();
    mount(fresh);
    if (!was && Date.now() - openedAt < 30000) startSoon();
    return fresh;
  };

  news.play = function () {
    clearTimeout(startTimer);
    if (!video || want) return;
    want = true; ended = false;
    drawButton();
    news.look();
  };
  news.toggle = function () {
    if (!want) return news.play();
    clearTimeout(startTimer);
    want = false;
    video.pause();
    at = video.currentTime;
    drawButton();
    fade.hold();
  };
  /** Left/Right on the button: 10 s back or on. */
  news.skip = function (step) {
    if (!video || !video.duration) return;
    video.currentTime = Math.max(0, Math.min(video.currentTime + step * 10, video.duration - 0.5));
    if (!want) { at = video.currentTime; ended = false; drawButton(); }
    drawLine();
  };

  // Away (TV off, another app): it waits, and carries on if he's back within 10 min. After that the TV was turned on for
  // something else, so it stays paused.
  document.addEventListener('visibilitychange', function () {
    if (!root) return;
    if (document.hidden) hiddenAt = Date.now();
    else if (hiddenAt && Date.now() - hiddenAt > 10 * 60000) { want = false; drawButton(); }
    news.look();
  });
})();
