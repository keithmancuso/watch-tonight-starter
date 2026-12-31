/* Ambient color for the Home hero: the strongest color in the slide's artwork, washed behind the hero and the top of
 * the trays (2026-12-31).
 *
 * The picture is fetched as data and shrunk to a few hundred pixels to read. The app may read any host (config.xml
 * `access origin="*"`), and a copy loaded this way doesn't block canvas reads the way a cross-origin <img> does. If
 * anything fails the hero keeps NEUTRAL, which is the plain dark look it had before. */
(function () {
  var NEUTRAL = { h: 240, s: 0.08 };
  var GAME = { h: 220, s: 0.42 };       // matches the navy behind the team logos
  var W = 32, H = 18, BINS = 24;
  var KEEP = 80;

  var known = WT.storage.get('ambient', {});   // artwork URL -> {h, s}, so a redraw or restart paints right away
  var inflight = {};
  var ambient = {};
  WT.ambient = ambient;

  function hsl(r, g, b) {
    r /= 255; g /= 255; b /= 255;
    var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min, l = (max + min) / 2, h = 0;
    if (d) {
      h = max === r ? ((g - b) / d + 6) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
      h *= 60;
    }
    return { h: h, s: d ? d / (1 - Math.abs(2 * l - 1)) : 0, l: l };
  }

  /** The most present hue in RGBA pixels, each weighted by how colorful it is. Greys, near-blacks and near-whites
   *  count for almost nothing; a picture with no real color gives NEUTRAL. */
  ambient.pick = function (data) {
    var bins = [], total = data.length / 4, i;
    for (i = 0; i < BINS; i++) bins.push({ w: 0, x: 0, y: 0, s: 0 });
    for (i = 0; i < data.length; i += 4) {
      var c = hsl(data[i], data[i + 1], data[i + 2]);
      var chroma = c.s * (1 - Math.abs(2 * c.l - 1));
      if (chroma < 0.08) continue;
      var b = bins[Math.floor(c.h / 360 * BINS) % BINS], a = c.h * Math.PI / 180;
      b.w += chroma; b.x += Math.cos(a) * chroma; b.y += Math.sin(a) * chroma; b.s += c.s * chroma;
    }
    var best = null, bestW = 0;
    for (i = 0; i < BINS; i++) {
      // A hue can straddle two bins, so each is judged with half of its neighbours.
      var w = bins[i].w + (bins[(i + 1) % BINS].w + bins[(i + BINS - 1) % BINS].w) / 2;
      if (w > bestW) { bestW = w; best = bins[i]; }
    }
    if (!best || !best.w || bestW / total < 0.02) return NEUTRAL;
    return { h: Math.round((Math.atan2(best.y, best.x) * 180 / Math.PI + 360) % 360), s: Math.round(best.s / best.w * 100) / 100 };
  };

  function read(url) {
    return new Promise(function (resolve, reject) {
      var xhr = new XMLHttpRequest();
      xhr.open('GET', url);
      xhr.responseType = 'blob';
      xhr.timeout = 8000;
      xhr.onload = function () { if (xhr.status === 200 && xhr.response) resolve(xhr.response); else reject(new Error('HTTP ' + xhr.status)); };
      xhr.onerror = xhr.ontimeout = function () { reject(new Error('network')); };
      xhr.send();
    }).then(function (blob) {
      return new Promise(function (resolve, reject) {
        var src = URL.createObjectURL(blob), pic = new Image();
        pic.onload = function () {
          try {
            var canvas = document.createElement('canvas');
            canvas.width = W; canvas.height = H;
            var g = canvas.getContext('2d');
            g.drawImage(pic, 0, 0, W, H);
            resolve(ambient.pick(g.getImageData(0, 0, W, H).data));
          } catch (e) { reject(e); }
          URL.revokeObjectURL(src);
        };
        pic.onerror = function () { URL.revokeObjectURL(src); reject(new Error('not a picture')); };
        pic.src = src;
      });
    });
  }

  /** A slide's color if it's already known, else null. */
  ambient.now = function (slide) {
    if (slide.game) return GAME;
    if (slide.day) return slide.day.color || NEUTRAL;
    return known[slide.item.thumbnailUrl] || null;
  };

  /** A slide's color, reading the artwork the first time. Never rejects. */
  ambient.load = function (slide) {
    var have = ambient.now(slide), url = slide.item.thumbnailUrl;
    if (have) return Promise.resolve(have);
    if (!url) return Promise.resolve(NEUTRAL);
    if (!inflight[url]) {
      inflight[url] = read(WT.art(url, 640)).then(function (color) {
        if (Object.keys(known).length >= KEEP) known = {};
        known[url] = color;
        WT.storage.set('ambient', known);
        return color;
      }).catch(function (e) {
        WT.log('ambient', e.message, url);
        return NEUTRAL;
      }).then(function (color) { delete inflight[url]; return color; });
    }
    return inflight[url];
  };

  /** CSS variables for a color. Lightness is fixed and saturation capped, so white text reads the same over any show:
   *  --amb is the deep wash, --amb-glow the brighter bloom in it. */
  ambient.style = function (color) {
    var c = color || NEUTRAL, s = Math.min(c.s, 0.6);
    return '--amb:' + c.h + ',' + Math.round(s * 85) + '%,11%;--amb-glow:' + c.h + ',' + Math.round(s * 100) + '%,30%';
  };

  /** Crossfades every `.amb-stack` on the page (over the picture, and behind the trays) to a color. */
  ambient.show = function (color) {
    var style = ambient.style(color);
    [].forEach.call(document.querySelectorAll('.amb-stack'), function (stack) {
      var last = stack.lastElementChild;
      if (last && last.getAttribute('style') === style) return;
      var next = document.createElement('div');
      next.className = 'amb';
      next.setAttribute('style', style);
      stack.appendChild(next);
      requestAnimationFrame(function () { requestAnimationFrame(function () { next.classList.add('in'); }); });
      setTimeout(function () { while (next.parentNode === stack && stack.firstElementChild !== next) stack.removeChild(stack.firstElementChild); }, 900);
    });
  };
})();
