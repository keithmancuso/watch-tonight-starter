/* Client side of the weather video: builds every scene once, then window.__video.seek(t) poses the frame at t. */
(function () {
  var D = window.DATA, TL = D.TL, wx = D.wx, today = wx.today;
  var NS = 'http://www.w3.org/2000/svg';
  var clamp = function (v, a, b) { return Math.max(a, Math.min(b, v)); };
  var ease = function (x) { x = clamp(x, 0, 1); return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
  var out = function (x) { x = clamp(x, 0, 1); return 1 - Math.pow(1 - x, 3); };
  var lerp = function (a, b, f) { return a + (b - a) * f; };
  var seed = 7; function rnd() { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; }
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return [].slice.call((r || document).querySelectorAll(s)); };
  var hm = function (s) { var p = s.split(':'); return +p[0] + p[1] / 60; };
  var SUNRISE = hm(today.sunrise), SUNSET = hm(today.sunset);
  function clock(h, short) {
    h = ((h % 24) + 24) % 24; var hh = Math.floor(h), m = Math.round((h - hh) * 60); if (m === 60) { hh++; m = 0; }
    var ap = hh % 24 < 12 ? 'AM' : 'PM', d = hh % 12 || 12;
    if (short) return hh % 24 === 12 ? 'Noon' : d + (hh % 24 < 12 ? 'a' : 'p');
    return d + (m ? ':' + (m < 10 ? '0' : '') + m : '') + ' ' + ap;
  }
  var deg = function (v) { return Math.round(v) + '\u00B0'; };
  var DAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  var MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  var dt = new Date(wx.date + 'T12:00:00Z');
  var DATE_LINE = DAYS[dt.getUTCDay()] + ' \u00B7 ' + MONTHS[dt.getUTCMonth()] + ' ' + dt.getUTCDate();

  var HOURS = wx.hours;                         // today 0..23, then tomorrow 0..6
  function hourAt(h) { return HOURS[clamp(Math.round(h), 0, HOURS.length - 1)]; }
  function tempAt(h) { var i = clamp(Math.floor(h), 0, HOURS.length - 2), f = clamp(h - i, 0, 1); return lerp(HOURS[i].temp, HOURS[i + 1].temp, f); }

  // ---------------------------------------------------------------- pictures (same family as the TV tab)

  var CLOUD = 'M17 50h30a10 10 0 0 0 1.2-19.9A15 15 0 0 0 19.4 27 11.5 11.5 0 0 0 17 50z';
  function sun(cx, cy, r) {
    var rays = '';
    for (var i = 0; i < 8; i++) {
      var a = i * Math.PI / 4;
      rays += '<line x1="' + (cx + Math.cos(a) * (r + 5)) + '" y1="' + (cy + Math.sin(a) * (r + 5)) + '" x2="' + (cx + Math.cos(a) * (r + 10)) + '" y2="' + (cy + Math.sin(a) * (r + 10)) + '"/>';
    }
    return '<g class="spin" data-c="' + cx + ',' + cy + '" stroke="#ffc93c" stroke-width="3.6" stroke-linecap="round">' + rays + '</g>' +
      '<circle cx="' + cx + '" cy="' + cy + '" r="' + r + '" fill="url(#g-sun)"/>';
  }
  function moon(cx, cy, r) {
    return '<path fill="#ece9ff" d="M' + (cx + r * 0.35) + ' ' + (cy - r) + 'A' + r + ' ' + r + ' 0 1 0 ' + (cx + r) + ' ' + (cy + r * 0.35) +
      'A' + (r * 0.78) + ' ' + (r * 0.78) + ' 0 0 1 ' + (cx + r * 0.35) + ' ' + (cy - r) + 'z"/>';
  }
  function cloud(dx, dy, s, fill) { return '<g class="drift"><path transform="translate(' + dx + ' ' + dy + ') scale(' + s + ')" fill="' + fill + '" d="' + CLOUD + '"/></g>'; }
  function drops(n, color, snow) {
    var o = '', xs = n === 3 ? [22, 32, 42] : [20, 28, 36, 44];
    xs.forEach(function (x, i) {
      var y = 48 + (i % 2) * 5;
      o += '<g class="fall" data-i="' + i + '">' + (snow ? '<circle cx="' + x + '" cy="' + (y + 4) + '" r="2.8" fill="#fff"/>' :
        '<line x1="' + (x + 2) + '" y1="' + y + '" x2="' + (x - 2) + '" y2="' + (y + 9) + '" stroke="' + color + '" stroke-width="3.6" stroke-linecap="round"/>') + '</g>';
    });
    return o;
  }
  function picture(code, isDay) {
    var light = '#f4f7fb', grey = '#b9c3d3', dark = '#8d98ab';
    if (code <= 1) return isDay ? sun(32, 32, 14) : moon(30, 32, 17);
    if (code === 2) return (isDay ? sun(24, 22, 10) : moon(24, 22, 11)) + cloud(4, 6, 0.9, light);
    if (code === 3) return cloud(-6, -6, 0.8, grey) + cloud(4, 4, 0.9, light);
    if (code === 45 || code === 48) return cloud(2, -6, 0.9, grey) + '<g stroke="#d6dce6" stroke-width="3.6" stroke-linecap="round"><line x1="12" y1="50" x2="52" y2="50"/><line x1="18" y1="57" x2="46" y2="57"/></g>';
    if (code >= 51 && code <= 57) return cloud(2, -8, 0.9, light) + drops(3, '#7cc4ff');
    if ((code >= 71 && code <= 77) || code === 85 || code === 86) return cloud(2, -9, 0.9, light) + drops(4, '#fff', true);
    if (code >= 95) return cloud(2, -10, 0.92, dark) + '<path class="flash" fill="#ffd43b" d="M33 40l-9 13h7l-3 10 11-15h-7l4-8z"/>';
    return cloud(2, -9, 0.92, code === 65 || code === 82 ? dark : grey) + drops(4, '#4aa8ff');
  }
  var DEFS = '<defs><radialGradient id="g-sun" cx="40%" cy="38%" r="70%"><stop offset="0" stop-color="#ffe58a"/><stop offset="1" stop-color="#ffb21e"/></radialGradient></defs>';
  function icon(code, isDay, size, x, y) {
    return '<svg class="abs" style="left:' + x + 'px;top:' + y + 'px" width="' + size + '" height="' + size + '" viewBox="0 0 64 64">' + DEFS + picture(code, isDay) + '</svg>';
  }

  // ---------------------------------------------------------------- scenes

  var cam = $('#cam');
  function inEl(html, d, extra) { return '<div class="in abs" data-d="' + (d || 0) + '"' + (extra || '') + '>' + html + '</div>'; }
  var wetHours = HOURS.slice(0, 24).filter(function (h) { return h.pop >= 40; });
  var peak = HOURS.slice(0, 24).reduce(function (a, h) { return h.pop > a.pop ? h : a; }, HOURS[0]);
  var windy = HOURS.slice(0, 24).reduce(function (a, h) { return h.gust > a.gust ? h : a; }, HOURS[0]);

  var BUILD = {
    title: function () {
      return inEl('<div class="kicker">' + DATE_LINE + '</div>', 0.1, ' style="left:96px;top:250px"') +
        inEl('<div class="place">Berkeley</div>', 0.3, ' style="left:96px;top:318px"') +
        inEl('<div class="h1">' + esc(D.title) + '</div>', 0.5, ' style="left:96px;top:390px"') +
        inEl('<div style="display:flex;gap:20px"><span class="chip" style="color:var(--warm)">\u2191 ' + deg(today.hi) + '</span>' +
          '<span class="chip" style="color:var(--cool)">\u2193 ' + deg(today.lo) + '</span>' +
          (today.popMax >= 20 ? '<span class="chip"><span style="color:var(--rain)">\u25CF</span> ' + Math.round(today.popMax) + '%</span>' : '') + '</div>', 1.1, ' style="left:96px;top:690px"') +
        '<div class="in abs pop" data-d="0.2" style="left:0;top:0">' + icon(D.dayCode, true, 520, 1290, 170) + '</div>';
    },
    curve: function (s) {
      var x0 = 120, x1 = 1800, y0 = 330, y1 = 720, from = 6, to = 24, n = to - from;
      var temps = HOURS.slice(from, to + 1).map(function (h) { return h.temp; });
      var lo = Math.min.apply(null, temps) - 1.5, hi = Math.max.apply(null, temps) + 1.5;
      var X = function (h) { return x0 + (h - from) / n * (x1 - x0); }, Y = function (v) { return y1 - (v - lo) / (hi - lo) * (y1 - y0); };
      var pts = temps.map(function (v, i) { return [X(from + i), Y(v)]; });
      var dstr = 'M' + pts[0][0] + ' ' + pts[0][1];
      for (var i = 0; i < pts.length - 1; i++) {
        var p0 = pts[i - 1] || pts[i], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2] || p2;
        dstr += 'C' + (p1[0] + (p2[0] - p0[0]) / 6) + ' ' + (p1[1] + (p2[1] - p0[1]) / 6) + ' ' + (p2[0] - (p3[0] - p1[0]) / 6) + ' ' + (p2[1] - (p3[1] - p1[1]) / 6) + ' ' + p2[0] + ' ' + p2[1];
      }
      var ticks = '', icons = '';
      for (var h = from; h <= to; h += 3) {
        ticks += '<text x="' + X(h) + '" y="' + (y1 + 70) + '" text-anchor="middle" font-size="30" font-weight="600" fill="rgba(255,255,255,.75)">' + clock(h, true) + '</text>';
        var hr = hourAt(h);
        icons += '<svg x="' + (X(h) - 34) + '" y="' + (y0 - 120) + '" width="68" height="68" viewBox="0 0 64 64">' + picture(hr.code, hr.isDay) + '</svg>';
      }
      s.geo = { X: X, Y: Y, from: from, to: to, y1: y1 };
      return '<div class="in abs" data-d="0" style="left:120px;top:160px"><span class="lbl">Today, hour by hour</span></div>' +
        '<svg class="abs" style="left:0;top:0" width="1920" height="1080">' + DEFS +
          '<defs><linearGradient id="g-line" x1="0" x2="1"><stop offset="0" stop-color="#8fc8ff"/><stop offset=".5" stop-color="#ffd666"/><stop offset="1" stop-color="#ff9a55"/></linearGradient>' +
          '<linearGradient id="g-area" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffc06a" stop-opacity=".45"/><stop offset="1" stop-color="#ffc06a" stop-opacity="0"/></linearGradient>' +
          '<clipPath id="c-reveal"><rect class="reveal" x="0" y="0" width="0" height="1080"/></clipPath></defs>' +
          '<g class="in" data-d="0.2">' + icons + ticks + '</g>' +
          '<g clip-path="url(#c-reveal)"><path d="' + dstr + 'L' + x1 + ' ' + (y1 + 20) + 'L' + x0 + ' ' + (y1 + 20) + 'z" fill="url(#g-area)"/>' +
          '<path d="' + dstr + '" fill="none" stroke="url(#g-line)" stroke-width="9" stroke-linecap="round"/></g>' +
          '<line class="cur-line" x1="0" x2="0" y1="' + (y0 - 30) + '" y2="' + (y1 + 22) + '" stroke="rgba(255,255,255,.6)" stroke-width="3" stroke-dasharray="3 9" stroke-linecap="round"/>' +
          '<circle class="cur-dot" r="16" fill="#fff" stroke="rgba(0,0,0,.25)" stroke-width="6"/>' +
        '</svg>' +
        '<div class="abs cur-read" style="top:0;left:0;text-align:center;width:300px"><div class="mid cur-temp"></div><div class="lbl cur-time" style="margin-top:6px"></div></div>';
    },
    rain: function (s) {
      var x0 = 760, x1 = 1820, y0 = 330, y1 = 760, w = (x1 - x0) / 24, bars = '', labels = '';
      for (var h = 0; h < 24; h++) {
        var p = HOURS[h].pop / 100;
        bars += '<rect class="bar" data-h="' + (p * (y1 - y0)) + '" data-i="' + h + '" x="' + (x0 + h * w + 4) + '" width="' + (w - 8) + '" y="' + y1 + '" height="0" rx="7" fill="rgba(90,180,255,' + (0.35 + p * 0.65) + ')"/>';
        if (h % 3 === 0) labels += '<text x="' + (x0 + h * w + w / 2) + '" y="' + (y1 + 54) + '" text-anchor="middle" font-size="28" font-weight="600" fill="rgba(255,255,255,.75)">' + clock(h, true) + '</text>';
      }
      var ph = s.hour != null ? s.hour : peak.h;
      return '<div class="in abs" data-d="0" style="left:96px;top:250px"><span class="lbl">Rain today</span></div>' +
        '<div class="in abs" data-d="0.2" style="left:96px;top:310px"><span class="big count" data-v="' + today.rain + '" data-dec="2"></span><span style="font:700 60px var(--sans);opacity:.8"> in</span></div>' +
        '<div class="in abs" data-d="0.8" style="left:96px;top:560px;display:flex;flex-direction:column;gap:18px">' +
          '<span class="chip"><span style="color:var(--rain)">\u25CF</span> ' + Math.round(today.popMax) + '% at most</span>' +
          '<span class="chip">Wettest ' + clock(ph) + '</span></div>' +
        '<svg class="abs" style="left:0;top:0" width="1920" height="1080">' +
          '<line x1="' + x0 + '" x2="' + x1 + '" y1="' + y1 + '" y2="' + y1 + '" stroke="rgba(255,255,255,.35)" stroke-width="2"/>' + bars + labels +
          '<rect class="in" data-d="1.4" x="' + (x0 + ph * w) + '" y="' + (y0 - 20) + '" width="' + w + '" height="' + (y1 - y0 + 20) + '" rx="10" fill="none" stroke="#fff" stroke-width="4"/>' +
        '</svg>';
    },
    wind: function (s) {
      var h = s.hour != null ? hourAt(s.hour) : windy, to = (h.windDir + 180) % 360, ticks = '';
      for (var i = 0; i < 24; i++) {
        var a = i * Math.PI / 12, r0 = i % 6 ? 236 : 222;
        ticks += '<line x1="' + (300 + Math.sin(a) * r0) + '" y1="' + (300 - Math.cos(a) * r0) + '" x2="' + (300 + Math.sin(a) * 254) + '" y2="' + (300 - Math.cos(a) * 254) + '" stroke="rgba(255,255,255,' + (i % 6 ? 0.35 : 0.8) + ')" stroke-width="5"/>';
      }
      var NSEW = [['N', 300, 92], ['E', 512, 312], ['S', 300, 532], ['W', 88, 312]].map(function (c) {
        return '<text x="' + c[1] + '" y="' + c[2] + '" text-anchor="middle" font-size="34" font-weight="800" fill="rgba(255,255,255,.75)">' + c[0] + '</text>';
      }).join('');
      s.windTo = to; s.windMph = h.wind; s.gust = h.gust;
      return '<svg class="abs in" data-d="0" style="left:150px;top:200px" width="600" height="640">' + ticks + NSEW +
          '<g class="arrow" transform="rotate(0 300 300)"><path d="M300 110l46 108h-30v170h-32V218h-30z" fill="#fff"/></g></svg>' +
        '<div class="in abs" data-d="0.3" style="left:900px;top:270px"><span class="lbl">Wind \u00B7 ' + clock(h.h) + '</span></div>' +
        '<div class="in abs" data-d="0.4" style="left:900px;top:330px"><span class="big count" data-v="' + h.wind + '"></span><span style="font:700 64px var(--sans);opacity:.8"> mph</span></div>' +
        '<div class="in abs" data-d="1.0" style="left:900px;top:600px"><span class="chip">Gusts ' + Math.round(h.gust) + ' mph</span></div>' +
        '<div class="in abs" data-d="1.3" style="left:900px;top:700px"><span class="chip">From the ' + compassName(h.windDir) + '</span></div>';
    },
    sun: function (s) {
      var cx = 960, cy = 790, r = 600;
      s.arc = { cx: cx, cy: cy, r: r };
      var len = SUNSET - SUNRISE, hh = Math.floor(len), mm = Math.round((len - hh) * 60);
      return '<svg class="abs" style="left:0;top:0" width="1920" height="1080">' +
          '<path d="M' + (cx - r) + ' ' + cy + 'A' + r + ' ' + r + ' 0 0 1 ' + (cx + r) + ' ' + cy + '" fill="none" stroke="rgba(255,255,255,.35)" stroke-width="5" stroke-dasharray="6 14" stroke-linecap="round"/>' +
          '<path class="sun-trail" fill="none" stroke="#ffc93c" stroke-width="8" stroke-linecap="round"/>' +
          '<circle class="sun-dot" r="46" fill="url(#g-sun2)"/>' +
          '<defs><radialGradient id="g-sun2" cx="40%" cy="38%" r="70%"><stop offset="0" stop-color="#ffe58a"/><stop offset="1" stop-color="#ffb21e"/></radialGradient></defs>' +
        '</svg>' +
        inEl('<div class="lbl">Sunrise</div><div class="mid" style="font-size:96px">' + clock(SUNRISE).replace(' AM', '') + '</div>', 0.2, ' style="left:250px;top:850px"') +
        inEl('<div class="lbl" style="text-align:right">Sunset</div><div class="mid" style="font-size:96px">' + clock(SUNSET).replace(' PM', '') + '</div>', 0.5, ' style="right:250px;top:850px;text-align:right"') +
        inEl('<span class="chip">' + hh + 'h ' + mm + 'm of daylight</span>', 0.9, ' style="left:0;right:0;top:560px;text-align:center"') +
        inEl('<span class="chip">UV ' + Math.round(today.uvMax) + ' \u00B7 ' + uvBand(today.uvMax) + '</span>', 1.3, ' style="left:0;right:0;top:660px;text-align:center"');
    },
    fog: function () {
      var c = Math.round(HOURS.slice(6, 12).reduce(function (a, h) { return a + h.cloud; }, 0) / 6);
      return inEl('<div class="lbl">Morning cloud cover</div>', 0, ' style="left:96px;top:280px"') +
        inEl('<span class="big count" data-v="' + c + '"></span><span style="font:700 80px var(--sans);opacity:.8">%</span>', 0.2, ' style="left:96px;top:340px"') +
        '<div class="abs" style="left:0;top:0">' + icon(45, true, 380, 1330, 250) + '</div>';
    },
    compare: function () {
      var y = D.wx.yesterday || today, a = y.hi, b = today.hi, top = Math.max(a, b), base = Math.min(y.lo, today.lo) - 4;
      var H = function (v) { return (v - base) / (top - base) * 460; };
      var diff = Math.round(b) - Math.round(a);
      return inEl('<div class="lbl">High vs yesterday</div>', 0, ' style="left:96px;top:250px"') +
        inEl('<div class="big">' + (diff > 0 ? '+' : diff < 0 ? '\u2212' : '\u00B1') + Math.abs(diff) + '\u00B0</div>', 0.6, ' style="left:96px;top:320px"') +
        '<svg class="abs" style="left:0;top:0" width="1920" height="1080">' +
          '<rect class="bar" data-h="' + H(a) + '" data-i="0" x="1050" y="840" width="260" height="0" rx="18" fill="rgba(255,255,255,.35)"/>' +
          '<rect class="bar" data-h="' + H(b) + '" data-i="3" x="1400" y="840" width="260" height="0" rx="18" fill="#ffbe7a"/>' +
          '<text class="in" data-d="0.8" x="1180" y="' + (820 - H(a)) + '" text-anchor="middle" font-size="64" font-weight="800" fill="#fff">' + deg(a) + '</text>' +
          '<text class="in" data-d="1.0" x="1530" y="' + (820 - H(b)) + '" text-anchor="middle" font-size="64" font-weight="800" fill="#fff">' + deg(b) + '</text>' +
          '<text x="1180" y="900" text-anchor="middle" font-size="32" font-weight="700" fill="rgba(255,255,255,.75)">YESTERDAY</text>' +
          '<text x="1530" y="900" text-anchor="middle" font-size="32" font-weight="700" fill="rgba(255,255,255,.75)">TODAY</text></svg>';
    },
    tonight: function () {
      var night = HOURS.slice(20, 31), lo = Math.min.apply(null, night.map(function (h) { return h.temp; }));
      var pop = Math.max.apply(null, night.map(function (h) { return h.pop; }));
      return '<div class="abs in pop" data-d="0" style="left:0;top:0"><svg class="abs" style="left:1330px;top:210px" width="400" height="400" viewBox="0 0 64 64">' + moon(30, 32, 17) + '</svg></div>' +
        inEl('<div class="lbl">Tonight</div>', 0.1, ' style="left:96px;top:250px"') +
        inEl('<span class="big count" data-v="' + lo + '"></span><span style="font:700 120px var(--sans);opacity:.8;vertical-align:top">\u00B0</span>', 0.3, ' style="left:96px;top:320px"') +
        inEl('<span class="chip"><span style="color:var(--rain)">\u25CF</span> ' + Math.round(pop) + '% rain overnight</span>', 1.0, ' style="left:96px;top:600px"');
    },
    end: function () {
      return inEl('<div class="place" style="margin-bottom:28px">' + DATE_LINE + '</div><div class="h1" style="font-size:96px">' + esc(D.title) + '</div>', 0, ' style="left:96px;top:280px"') +
        inEl('<div class="lbl" style="margin-bottom:14px">Data</div><div style="font:600 34px var(--sans);opacity:.9">' +
          (D.sources.length ? D.sources.map(function (s) { return esc(s.name); }).join(' \u00B7 ') : 'Open-Meteo \u00B7 National Weather Service') + '</div>', 0.4, ' style="left:96px;top:610px"') +
        inEl('<div style="font:500 26px var(--sans);opacity:.65">Written, animated and narrated by Claude \u00B7 synthetic voice</div>', 0.8, ' style="left:96px;top:760px"');
    }
  };
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function compassName(d) { return ['north', 'northeast', 'east', 'southeast', 'south', 'southwest', 'west', 'northwest'][Math.round(((d % 360) + 360) % 360 / 45) % 8]; }
  function uvBand(u) { return u < 3 ? 'Low' : u < 6 ? 'Moderate' : u < 8 ? 'High' : u < 11 ? 'Very high' : 'Extreme'; }

  var SKY_HOUR = { title: 11, rain: 13, wind: 12, fog: 8, compare: 14, tonight: 22, end: 17.2, sun: 12, curve: 12 };
  TL.scenes.forEach(function (s, i) {
    var el = document.createElement('div');
    el.className = 'scene v-' + s.visual;
    el.innerHTML = (BUILD[s.visual] || BUILD.title)(s) +
      (s.callout ? '<div class="in callout" data-d="1.2"' + (s.visual === 'curve' || s.visual === 'rain' ? ' style="bottom:auto;top:150px;left:auto;right:96px;text-align:right;font-size:52px"' : '') + '>' + esc(s.callout) + '</div>' : '');
    cam.appendChild(el);
    s.el = el;
  });

  // ---------------------------------------------------------------- backdrop: sky, stars, hills, weather

  function mix(a, b, f) {
    var pa = [1, 3, 5].map(function (i) { return parseInt(a.substr(i, 2), 16); }), pb = [1, 3, 5].map(function (i) { return parseInt(b.substr(i, 2), 16); });
    return 'rgb(' + pa.map(function (v, i) { return Math.round(lerp(v, pb[i], f)); }).join(',') + ')';
  }
  var GREY = D.dayCode >= 3;
  function sky(h) {
    // 0 = night, 1 = full day, with a warm band at sunrise and sunset.
    var day = clamp(Math.min(h - SUNRISE + 0.6, SUNSET + 0.6 - h) / 1.4, 0, 1);
    var dusk = clamp(1 - Math.min(Math.abs(h - SUNRISE), Math.abs(h - SUNSET)) / 1.1, 0, 1);
    var top = GREY ? mix('#0a0e18', '#3a4658', day) : mix('#05081a', '#0d3f88', day);
    var bot = GREY ? mix('#1a2232', '#7d8a9c', day) : mix('#1b1f4a', '#5a98d8', day);
    bot = mix(bot.replace(/rgb\((\d+),(\d+),(\d+)\)/, function (_, r, g, b) { return '#' + [r, g, b].map(function (v) { return (+v).toString(16).padStart(2, '0'); }).join(''); }), GREY ? '#b98a72' : '#f0956a', dusk * 0.55);
    return { css: 'linear-gradient(175deg,' + top + ' 0%,' + bot + ' 100%)', day: day };
  }
  var skyEl = $('#sky'), glow = $('#glow'), stars = $('#stars'), fx = $('#fx'), hills = $('#hills');
  var starList = [];
  for (var i = 0; i < 90; i++) starList.push({ x: rnd() * 1920, y: rnd() * 640, r: 0.8 + rnd() * 1.8, p: rnd() * 6 });
  stars.innerHTML = starList.map(function (s) { return '<circle cx="' + s.x.toFixed(0) + '" cy="' + s.y.toFixed(0) + '" r="' + s.r.toFixed(1) + '" fill="#fff"/>'; }).join('');
  // The Berkeley hills, with the Campanile on the slope.
  hills.innerHTML =
    '<path class="h1" d="M0 190C220 150 420 120 640 140S1100 70 1380 60 1760 90 1920 70V330H0z"/>' +
    '<g class="h2"><path d="M0 250C260 230 520 210 760 222S1240 190 1500 200 1800 215 1920 205V330H0z"/>' +
      '<path d="M1186 214V120l-4-4V100h-6l-14-28-14 28h-6v16l-4 4v94z"/></g>' +
    '<path class="h3" d="M0 300C300 288 640 280 980 286S1600 276 1920 282V330H0z"/>';
  // Falling rain and wind streaks live in #fx.
  var drops = [], streaks = [], fogs = [];
  for (i = 0; i < 160; i++) drops.push({ x: rnd() * 2100 - 90, y: rnd() * 1180, v: 900 + rnd() * 500, l: 22 + rnd() * 22 });
  for (i = 0; i < 26; i++) streaks.push({ y: rnd() * 900 + 60, x: rnd() * 2400, v: 500 + rnd() * 500, l: 120 + rnd() * 220 });
  for (i = 0; i < 5; i++) fogs.push({ y: 420 + i * 120 + rnd() * 60, x: rnd() * 1920, v: 18 + rnd() * 26, w: 900 + rnd() * 700 });
  fx.innerHTML = '<defs><radialGradient id="g-fog"><stop offset="0" stop-color="#fff" stop-opacity=".55"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient></defs>' +
    '<g id="fx-fog">' + fogs.map(function () { return '<ellipse rx="0" ry="0" fill="url(#g-fog)"/>'; }).join('') + '</g>' +
    '<g id="fx-rain" stroke="rgba(170,210,255,.55)" stroke-width="2.4" stroke-linecap="round">' + drops.map(function () { return '<line/>'; }).join('') + '</g>' +
    '<g id="fx-wind" stroke="rgba(255,255,255,.35)" stroke-width="3" stroke-linecap="round">' + streaks.map(function () { return '<line/>'; }).join('') + '</g>';
  var rainEls = $$('#fx-rain line'), windEls = $$('#fx-wind line'), fogEls = $$('#fx-fog ellipse');

  // ---------------------------------------------------------------- pose a frame

  function sceneAlpha(s, t) {
    var a = clamp((t - s.start) / 0.5, 0, 1) * clamp((s.end + 0.5 - t) / 0.5, 0, 1);
    if (s === TL.scenes[0]) a = clamp((s.end + 0.5 - t) / 0.5, 0, 1);
    if (s === TL.scenes[TL.scenes.length - 1]) a = clamp((t - s.start) / 0.5, 0, 1);
    return a;
  }

  function pose(t) {
    var wsum = 0, hsum = 0, rainAmt = 0, windAmt = 0, fogAmt = 0;
    TL.scenes.forEach(function (s, si) {
      var a = sceneAlpha(s, t), el = s.el, local = t - s.start, len = s.end - s.start, p = clamp(local / Math.max(1, len - 0.6), 0, 1);
      el.style.opacity = a;
      el.style.display = a > 0.001 ? 'block' : 'none';
      if (a <= 0.001) return;
      var hour = SKY_HOUR[s.visual] != null ? SKY_HOUR[s.visual] : 12;
      $$('.in', el).forEach(function (n) {
        var k = out((local - +n.getAttribute('data-d')) / 0.7);
        n.style.opacity = k;
        if (n.tagName !== 'g' && n.tagName !== 'rect' && n.tagName !== 'text') n.style.transform = n.classList.contains('pop') ? 'scale(' + (0.85 + 0.15 * k) + ')' : 'translateY(' + ((1 - k) * 34).toFixed(1) + 'px)';
      });
      $$('.count', el).forEach(function (n) {
        var v = +n.getAttribute('data-v'), dec = +(n.getAttribute('data-dec') || 0);
        n.textContent = (v * out(local / 1.6)).toFixed(dec);
      });
      $$('.bar', el).forEach(function (n) {
        var hgt = +n.getAttribute('data-h') * out((local - 0.3 - +n.getAttribute('data-i') * 0.04) / 0.8);
        n.setAttribute('height', Math.max(0, hgt).toFixed(1));
        var base = n.getAttribute('data-base') || n.getAttribute('y'); if (!n.getAttribute('data-base')) n.setAttribute('data-base', base);
        n.setAttribute('y', (+base - Math.max(0, hgt)).toFixed(1));
      });
      if (s.visual === 'curve') {
        var g = s.geo, r = s.range || [g.from, g.to], ch = lerp(r[0], r[1], ease((local - 0.4) / Math.max(1, len - 1.2)));
        var cx = g.X(ch), cy = g.Y(tempAt(ch));
        $('.reveal', el).setAttribute('width', lerp(0, 1920, out((local - 0.1) / 1.4)));
        $('.cur-line', el).setAttribute('x1', cx); $('.cur-line', el).setAttribute('x2', cx);
        $('.cur-dot', el).setAttribute('cx', cx); $('.cur-dot', el).setAttribute('cy', cy);
        var rd = $('.cur-read', el); var below = cy < 470;      // near the top the reading goes under the dot, clear of the hour pictures
        rd.style.transform = 'translate(' + (cx - 150).toFixed(1) + 'px,' + (below ? cy + 40 : cy - 220).toFixed(1) + 'px)';
        rd.style.opacity = out((local - 0.8) / 0.5);
        $('.cur-temp', el).textContent = deg(tempAt(ch)); $('.cur-time', el).textContent = clock(Math.round(ch * 4) / 4);
        hour = ch;
        var hr = hourAt(ch); rainAmt += a * clamp((hr.pop - 30) / 70, 0, 1) * 0.6;
      }
      if (s.visual === 'rain') rainAmt += a * clamp(today.popMax / 100, 0.3, 1);
      if (s.visual === 'wind') {
        var spin = out((local - 0.2) / 1.6);
        $('.arrow', el).setAttribute('transform', 'rotate(' + (s.windTo * spin + Math.sin(t * 2.3) * 3).toFixed(1) + ' 300 300)');
        windAmt += a;
      }
      if (s.visual === 'fog') fogAmt += a;
      if (s.visual === 'sun') {
        var sh = lerp(SUNRISE, SUNSET, ease((local - 0.3) / Math.max(1, len - 1))), f = (sh - SUNRISE) / (SUNSET - SUNRISE), ang = Math.PI + Math.PI * f, A = s.arc;
        var sx = A.cx + A.r * Math.cos(ang), sy = A.cy + A.r * Math.sin(ang);
        $('.sun-dot', el).setAttribute('cx', sx.toFixed(1)); $('.sun-dot', el).setAttribute('cy', sy.toFixed(1));
        $('.sun-trail', el).setAttribute('d', 'M' + (A.cx - A.r) + ' ' + A.cy + 'A' + A.r + ' ' + A.r + ' 0 0 1 ' + sx.toFixed(1) + ' ' + sy.toFixed(1));
        hour = sh;
      }
      if (s.visual === 'title' && D.dayCode >= 51) rainAmt += a * 0.35;
      wsum += a; hsum += a * hour;
      // icon motion
      $$('.spin', el).forEach(function (n) { var c = n.getAttribute('data-c'); n.setAttribute('transform', 'rotate(' + (t * 8).toFixed(2) + ' ' + c.replace(',', ' ') + ')'); });
      $$('.drift', el).forEach(function (n, j) { n.setAttribute('transform', 'translate(' + (Math.sin(t * 0.6 + j) * 2.5).toFixed(2) + ' 0)'); });
      $$('.fall', el).forEach(function (n) { var k = ((t * 1.1 + +n.getAttribute('data-i') * 0.27) % 1); n.setAttribute('transform', 'translate(0 ' + (k * 8 - 3).toFixed(2) + ')'); n.setAttribute('opacity', (1 - k).toFixed(2)); });
      $$('.flash', el).forEach(function (n) { var k = t % 4; n.setAttribute('opacity', k > 3.5 && k < 3.6 ? 0.2 : 1); });
    });
    var h = wsum ? hsum / wsum : 12, sk = sky(h);
    skyEl.style.background = sk.css;
    glow.style.opacity = (GREY ? 0.35 : 1) * sk.day;
    stars.style.opacity = (1 - sk.day) * (GREY ? 0.25 : 0.9);
    $$('circle', stars).forEach(function (c, i) { c.setAttribute('opacity', (0.55 + 0.45 * Math.sin(t * 1.7 + starList[i].p)).toFixed(2)); });
    var night = 1 - sk.day;
    $('.h1', hills).setAttribute('fill', mix(GREY ? '#3b4a5e' : '#2f5a86', '#141a33', night));
    $('.h2', hills).setAttribute('fill', mix(GREY ? '#263243' : '#1d3f66', '#0c1024', night));
    $('.h3', hills).setAttribute('fill', mix(GREY ? '#182230' : '#122a47', '#070a18', night));
    // camera drift
    cam.style.transform = 'scale(' + (1.0 + 0.012 * Math.sin(t * 0.21)).toFixed(4) + ') translate(' + (Math.sin(t * 0.13) * 6).toFixed(1) + 'px,0)';
    // weather layers
    rainAmt = clamp(rainAmt, 0, 1);
    $('#fx-rain').setAttribute('opacity', rainAmt.toFixed(2));
    if (rainAmt > 0.01) rainEls.forEach(function (n, i) {
      var d = drops[i], y = (d.y + t * d.v) % 1180 - 80, x = d.x - y * 0.18;
      n.setAttribute('x1', x.toFixed(1)); n.setAttribute('y1', y.toFixed(1)); n.setAttribute('x2', (x - d.l * 0.18).toFixed(1)); n.setAttribute('y2', (y + d.l).toFixed(1));
    });
    $('#fx-wind').setAttribute('opacity', clamp(windAmt, 0, 1).toFixed(2));
    if (windAmt > 0.01) windEls.forEach(function (n, i) {
      var s = streaks[i], x = (s.x + t * s.v) % 2600 - 340;
      n.setAttribute('x1', x.toFixed(1)); n.setAttribute('x2', (x + s.l).toFixed(1)); n.setAttribute('y1', s.y.toFixed(1)); n.setAttribute('y2', (s.y + Math.sin(t + i) * 6).toFixed(1));
    });
    $('#fx-fog').setAttribute('opacity', clamp(fogAmt, 0, 1).toFixed(2));
    if (fogAmt > 0.01) fogEls.forEach(function (n, i) {
      var f = fogs[i], x = (f.x + t * f.v) % 2900 - 500;
      n.setAttribute('cx', x.toFixed(1)); n.setAttribute('cy', f.y.toFixed(1)); n.setAttribute('rx', f.w / 2); n.setAttribute('ry', 120);
    });
  }

  // Poster: the title scene once its words are in.
  window.__video = { duration: TL.duration, seek: pose, poster: Math.min(2.6, TL.scenes[0].end - 0.2) };
  if (!/render=1/.test(location.search)) {
    var t0 = performance.now();
    (function loop() { pose(((performance.now() - t0) / 1000) % TL.duration); requestAnimationFrame(loop); })();
  } else pose(0);
})();
