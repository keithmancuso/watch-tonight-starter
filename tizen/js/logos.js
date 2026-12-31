/* Title art for the heroes on Home and Movies: a show's own lettering instead of our bold type.
 *
 * Two public, keyless services (the ones Stremio runs on): Cinemeta turns a title into its IMDb id, and Metahub serves
 * the logo for that id. Only titles are sent. Each answer is kept, with where the ink sits in the picture (many have wide
 * empty margins) and whether it is too dark to read, in which case it is drawn white. A title with no exact match or
 * no logo keeps the text, and is looked up again after two weeks.
 */
(function () {
  var SEARCH = 'https://v3-cinemeta.strem.io/catalog/', ART = 'https://images.metahub.space/logo/medium/';
  var KEEP = 400, RETRY_MS = 14 * 86400000;
  var known = WT.storage.get('logos', {});     // key -> {id, x, y, w, h (ink, in px), W, H (picture), white} or {none: when}
  var waiting = {}, queue = [], busy = 0, pictures = {};
  var logos = {};
  WT.logos = logos;

  function keyOf(kind, title, year) { return kind[0] + ':' + WT.normalizeTitle(title) + (year ? ':' + year : ''); }
  function remember(key, value) {
    var keys = Object.keys(known);
    if (keys.length >= KEEP) keys.slice(0, 100).forEach(function (k) { delete known[k]; });
    known[key] = value;
    WT.storage.set('logos', known);
  }
  function src(info) { return ART + info.id + '/img'; }

  function getJSON(url) {
    return new Promise(function (resolve, reject) {
      var xhr = new XMLHttpRequest();
      xhr.open('GET', url); xhr.timeout = 8000;
      xhr.onload = function () { try { if (xhr.status !== 200) throw new Error('HTTP ' + xhr.status); resolve(JSON.parse(xhr.responseText)); } catch (e) { reject(e); } };
      xhr.onerror = xhr.ontimeout = function () { reject(new Error('network')); };
      xhr.send();
    });
  }

  /** The IMDb id of the one with exactly this title (and nearest year, for a movie), or null. */
  function find(kind, title, year) {
    return getJSON(SEARCH + kind + '/top/search=' + encodeURIComponent(title) + '.json').then(function (r) {
      var want = WT.normalizeTitle(title);
      var same = (r.metas || []).filter(function (m) { return WT.normalizeTitle(m.name) === want && /^tt\d+$/.test(m.id); });
      if (year) {
        var off = function (m) { return Math.abs((parseInt(m.releaseInfo, 10) || 0) - year); };
        same = same.filter(function (m) { return off(m) <= 1; }).sort(function (a, b) { return off(a) - off(b); });
      }
      return same.length ? same[0].id : null;
    });
  }

  /** Loads a logo. Resolves with the picture, or null when there isn't one (a real answer, unlike a dead network). */
  function picture(id) {
    if (pictures[id]) return pictures[id];
    return (pictures[id] = new Promise(function (resolve) {
      var pic = new Image();
      pic.crossOrigin = 'anonymous';
      pic.onload = function () { resolve(pic); };
      pic.onerror = function () { delete pictures[id]; resolve(null); };
      pic.src = src({ id: id });
    }));
  }

  /** Where the ink is and how bright it is. */
  function measure(pic) {
    var W = 200, H = Math.max(1, Math.round(W * pic.naturalHeight / pic.naturalWidth)), scale = pic.naturalWidth / W;
    var canvas = document.createElement('canvas');
    canvas.width = W; canvas.height = H;
    var g = canvas.getContext('2d');
    g.drawImage(pic, 0, 0, W, H);
    var d = g.getImageData(0, 0, W, H).data, x0 = W, y0 = H, x1 = -1, y1 = -1, ink = 0, light = 0;
    for (var y = 0; y < H; y++) for (var x = 0; x < W; x++) {
      var i = (y * W + x) * 4, a = d[i + 3];
      if (a < 40) continue;
      if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y;
      ink += a; light += Math.max(d[i], d[i + 1], d[i + 2]) * a;
    }
    // Next to no ink is a broken file; ink nearly everywhere is a picture with a background, not a logo.
    if (x1 < 0 || ink / 255 < W * H * 0.01 || ink / 255 > W * H * 0.93) return null;
    return { x: Math.round(x0 * scale), y: Math.round(y0 * scale), w: Math.round((x1 - x0 + 1) * scale), h: Math.round((y1 - y0 + 1) * scale),
      W: pic.naturalWidth, H: pic.naturalHeight, white: light / ink < 70 };
  }

  /** What is known already: the logo, or null (none, or not looked up yet). */
  logos.now = function (kind, title, year) {
    var k = known[keyOf(kind, title, year)];
    return k && k.id ? k : null;
  };

  function look(kind, title, year) {
    var key = keyOf(kind, title, year), have = known[key];
    if (have && have.id) return picture(have.id).then(function () { return have; });
    if (have && Date.now() - have.none < RETRY_MS) return Promise.resolve(null);
    return find(kind, title, year).then(function (id) {
      if (!id) { remember(key, { none: Date.now() }); return null; }
      return picture(id).then(function (pic) {
        var info = pic && measure(pic);
        if (!info) { remember(key, { none: Date.now() }); return null; }
        info.id = id;
        remember(key, info);
        return info;
      });
    }).catch(function (e) { WT.log('logo', title, e.message); return null; });
  }

  function next() {
    while (busy < 2 && queue.length) {
      busy++;
      (function (job) {
        look(job.kind, job.title, job.year).then(function (info) {
          busy--; delete waiting[job.key];
          job.done(info);
          next();
        });
      })(queue.shift());
    }
  }

  /** Looks a title up and fetches its logo, so drawing it next is instant. Two at a time; `first` jumps the queue. */
  logos.load = function (kind, title, year, first) {
    var key = keyOf(kind, title, year);
    if (waiting[key]) {
      if (first) queue.sort(function (a, b) { return (b.key === key) - (a.key === key); });
      return waiting[key];
    }
    waiting[key] = new Promise(function (resolve) {
      var job = { kind: kind, title: title, year: year, key: key, done: resolve };
      if (first) queue.unshift(job); else queue.push(job);
    });
    next();
    return waiting[key];
  };

  /** The hero's headline: the logo when it's known, else the title in type. Every logo gets about the same area, so
   *  a long thin one and a stacked one carry the same weight. */
  logos.headline = function (kind, title, year) {
    var i = logos.now(kind, title, year);
    if (!i) return '<h1>' + WT.esc(title) + '</h1>';
    var shape = i.w / i.h, h = Math.sqrt(82000 / shape), w = h * shape;
    var fit = Math.min(1, 680 / w, 150 / h);      // taller would reach the who's-watching row
    var s = h * fit / i.h;
    function px(n) { return (n * s).toFixed(1) + 'px'; }
    return '<h1 class="logo-title" aria-label="' + WT.esc(title) + '" style="width:' + px(i.w) + ';height:' + px(i.h) + '">' +
      '<img class="' + (i.white ? 'white' : '') + '" src="' + src(i) + '" crossorigin="anonymous" alt="" style="left:' + px(-i.x) + ';top:' + px(-i.y) + ';width:' + px(i.W) + ';height:' + px(i.H) + '" onerror="WT.logos.failed(this)"></h1>';
  };
  /** The picture didn't come: back to the title in type. */
  logos.failed = function (img) {
    var h1 = img.parentNode;
    if (!h1) return;
    h1.className = ''; h1.removeAttribute('style');
    h1.textContent = h1.getAttribute('aria-label');
  };
})();
