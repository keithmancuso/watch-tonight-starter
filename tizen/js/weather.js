/* Weather tab: today's weather at a glance, "as much rich information as possible and as few words
 * as possible". Between Movies and News.
 *
 * Data comes live from Open-Meteo (no key): the forecast API for now, today's hours and today's totals, and the
 * air-quality API for the US AQI. The last answer is kept in storage so the tab draws at once after a restart.
 * Berkeley only.
 *
 * One screen, nothing to scroll: the reading for
 * now over a living view of the Bay (js/bay.js), the hours, then six tiles. The chart is a row of focusable hours:
 * moving along it swaps the reading, the tiles that have an hourly value and the whole sky to that hour, and leaving it
 * puts "now" back. The Play the day button runs the sky and the readings through all of them.
 */
(function () {
  var esc = WT.esc, nav = WT.nav;
  var FORECAST = 'https://api.open-meteo.com/v1/forecast';
  var AIR = 'https://air-quality-api.open-meteo.com/v1/air-quality';
  var STALE_MS = 10 * 60 * 1000;
  var HOURS = 24;

  // Berkeley only: "Just about Berkeley, we don't need to generate any weather about anywhere else."
  var PLACE = { id: 'berkeley', name: 'Berkeley', lat: 37.8715, lon: -122.273 };

  var wx = {
    data: WT.storage.get('weather.data', null),
    error: null,
    loading: false,
    focusIndex: null
  };
  WT.weather = wx;

  wx.place = function () { return PLACE; };

  // ---------------------------------------------------------------- time (in the place's own time zone)

  /** "2026-12-30T16:00" read as a wall-clock time: milliseconds on a UTC clock that shows the place's local time. */
  function wall(s) {
    var m = /^(\d+)-(\d+)-(\d+)T(\d+):(\d+)/.exec(s || '');
    return m ? Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5]) : NaN;
  }
  function nowWall(d) { return Date.now() + (d.offset || 0) * 1000; }
  function hourLabel(ms, long) {
    var h = new Date(ms).getUTCHours(), m = new Date(ms).getUTCMinutes();
    var hh = h % 12 || 12, ap = h < 12 ? 'AM' : 'PM';
    if (long) return hh + (m ? ':' + (m < 10 ? '0' : '') + m : '') + ' ' + ap;
    if (h === 12) return 'Noon';
    return hh + (h < 12 ? 'a' : 'p');
  }
  function clock(ms) { return hourLabel(ms, true); }
  function dayLabel(ms) {
    var d = new Date(ms);
    return ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][d.getUTCDay()] + ' ' +
      ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.getUTCMonth()] + ' ' + d.getUTCDate();
  }

  // ---------------------------------------------------------------- fetching

  function getJSON(url, headers) {
    return new Promise(function (resolve, reject) {
      var timer = setTimeout(function () { reject(new Error('timeout')); }, 12000);
      fetch(url, { headers: headers || {} }).then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.json();
      }).then(function (j) { clearTimeout(timer); resolve(j); }, function (e) { clearTimeout(timer); reject(e); });
    });
  }

  function parse(f, air, place) {
    var c = f.current, hr = f.hourly, dy = f.daily;
    var hours = hr.time.map(function (t, i) {
      return {
        t: wall(t), temp: hr.temperature_2m[i], feels: hr.apparent_temperature[i], pop: hr.precipitation_probability[i] || 0,
        rain: hr.precipitation[i] || 0, code: hr.weather_code[i], day: hr.is_day[i] === 1, wind: hr.wind_speed_10m[i],
        uv: hr.uv_index[i] || 0,
        cloud: hr.cloud_cover ? hr.cloud_cover[i] : null, gust: hr.wind_gusts_10m ? hr.wind_gusts_10m[i] : null,
        windDir: hr.wind_direction_10m ? hr.wind_direction_10m[i] : null, humidity: hr.relative_humidity_2m ? hr.relative_humidity_2m[i] : null,
        dew: hr.dew_point_2m ? hr.dew_point_2m[i] : null
      };
    });
    function day(i) {
      return {
        date: wall(dy.time[i] + 'T00:00'), hi: dy.temperature_2m_max[i], lo: dy.temperature_2m_min[i],
        sunrise: wall(dy.sunrise[i]), sunset: wall(dy.sunset[i]), uvMax: dy.uv_index_max[i] || 0,
        popMax: dy.precipitation_probability_max[i] || 0, rain: dy.precipitation_sum[i] || 0, code: dy.weather_code[i]
      };
    }
    return {
      place: place.id, placeName: place.name, fetched: Date.now(), offset: f.utc_offset_seconds || 0,
      current: {
        t: wall(c.time), temp: c.temperature_2m, feels: c.apparent_temperature, humidity: c.relative_humidity_2m,
        dew: c.dew_point_2m, day: c.is_day === 1, code: c.weather_code, wind: c.wind_speed_10m, windDir: c.wind_direction_10m,
        gust: c.wind_gusts_10m, cloud: c.cloud_cover, pressure: c.pressure_msl, uv: c.uv_index || 0
      },
      hours: hours,
      today: day(0),
      tomorrow: dy.time.length > 1 ? day(1) : null,
      aqi: air && air.current ? air.current.us_aqi : null
    };
  }

  wx.refresh = function (force) {
    if (wx.loading) return wx.loading;
    var place = wx.place();
    if (!force && wx.data && wx.data.place === place.id && Date.now() - wx.data.fetched < STALE_MS) return Promise.resolve(wx.data);
    var q = '?latitude=' + place.lat + '&longitude=' + place.lon + '&timezone=auto';
    var url = FORECAST + q + '&temperature_unit=fahrenheit&wind_speed_unit=mph&precipitation_unit=inch&forecast_days=2' +
      '&current=temperature_2m,apparent_temperature,relative_humidity_2m,dew_point_2m,is_day,weather_code,wind_speed_10m,' +
        'wind_direction_10m,wind_gusts_10m,cloud_cover,pressure_msl,uv_index' +
      '&hourly=temperature_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,is_day,wind_speed_10m,uv_index,' +
        'cloud_cover,wind_gusts_10m,wind_direction_10m,relative_humidity_2m,dew_point_2m' +
      '&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_probability_max,precipitation_sum';
    var air = getJSON(AIR + q + '&current=us_aqi').catch(function () { return null; });   // the AQI tile is a bonus
    wx.loading = Promise.all([getJSON(url), air]).then(function (r) {
      wx.data = parse(r[0], r[1], place);
      wx.error = null;
      WT.storage.set('weather.data', wx.data);
    }).catch(function (e) {
      WT.log('weather', e && e.message);
      wx.error = 'Weather isn\u2019t answering.';
    }).then(function () {
      wx.loading = false;
      if (WT.app) { if (WT.app.tab === 'weather') WT.app.render(true); else WT.app.drop('weather'); }
      return wx.data;
    });
    return wx.loading;
  };

  // ---------------------------------------------------------------- conditions

  /** WMO weather code to a kind of picture and a one- or two-word name. */
  function kind(code) {
    if (code === 0) return { k: 'clear', name: 'Clear' };
    if (code === 1) return { k: 'clear', name: 'Mostly clear' };
    if (code === 2) return { k: 'partly', name: 'Partly cloudy' };
    if (code === 3) return { k: 'cloudy', name: 'Cloudy' };
    if (code === 45 || code === 48) return { k: 'fog', name: 'Fog' };
    if (code >= 51 && code <= 57) return { k: 'drizzle', name: 'Drizzle' };
    if (code === 65 || code === 67 || code === 82) return { k: 'rain', name: 'Heavy rain', heavy: true };
    if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82)) return { k: 'rain', name: code >= 80 ? 'Showers' : 'Rain' };
    if ((code >= 71 && code <= 77) || code === 85 || code === 86) return { k: 'snow', name: 'Snow' };
    if (code >= 95) return { k: 'storm', name: 'Thunderstorms' };
    return { k: 'cloudy', name: 'Cloudy' };
  }

  // Filled, coloured pictures on a 64×64 grid. `live` adds the slow motion used on the big readout.
  var CLOUD = 'M17 50h30a10 10 0 0 0 1.2-19.9A15 15 0 0 0 19.4 27 11.5 11.5 0 0 0 17 50z';
  function sun(cx, cy, r, live) {
    var rays = '';
    for (var i = 0; i < 8; i++) {
      var a = i * Math.PI / 4, r1 = r + 5, r2 = r + 10;
      rays += '<line x1="' + (cx + Math.cos(a) * r1).toFixed(1) + '" y1="' + (cy + Math.sin(a) * r1).toFixed(1) + '" x2="' +
        (cx + Math.cos(a) * r2).toFixed(1) + '" y2="' + (cy + Math.sin(a) * r2).toFixed(1) + '"/>';
    }
    return '<g class="' + (live ? 'wx-spin' : '') + '" style="transform-origin:' + cx + 'px ' + cy + 'px" stroke="#ffc93c" stroke-width="3.6" ' +
      'stroke-linecap="round">' + rays + '</g><circle cx="' + cx + '" cy="' + cy + '" r="' + r + '" fill="url(#wx-sun)"/>';
  }
  function moon(cx, cy, r) {
    return '<path fill="#e9e6ff" d="M' + (cx + r * 0.35) + ' ' + (cy - r) + 'A' + r + ' ' + r + ' 0 1 0 ' + (cx + r) + ' ' + (cy + r * 0.35) +
      'A' + (r * 0.78) + ' ' + (r * 0.78) + ' 0 0 1 ' + (cx + r * 0.35) + ' ' + (cy - r) + 'z"/>';
  }
  function cloud(dx, dy, s, fill, live) {
    return '<g class="' + (live ? 'wx-drift' : '') + '"><path transform="translate(' + dx + ' ' + dy + ') scale(' + s + ')" fill="' + fill + '" d="' + CLOUD + '"/></g>';
  }
  function drops(n, color, live, snow) {
    var out = '', xs = n === 3 ? [22, 32, 42] : [20, 28, 36, 44];
    xs.forEach(function (x, i) {
      var y = 48 + (i % 2) * 5;
      out += snow ? '<circle class="' + (live ? 'wx-fall' : '') + '" style="animation-delay:' + (i * 0.35) + 's" cx="' + x + '" cy="' + (y + 4) + '" r="2.8" fill="#fff"/>'
        : '<line class="' + (live ? 'wx-fall' : '') + '" style="animation-delay:' + (i * 0.3) + 's" x1="' + (x + 2) + '" y1="' + y + '" x2="' + (x - 2) + '" y2="' + (y + 9) +
          '" stroke="' + color + '" stroke-width="3.6" stroke-linecap="round"/>';
    });
    return out;
  }
  var DEFS = '<defs><radialGradient id="wx-sun" cx="40%" cy="38%" r="70%"><stop offset="0" stop-color="#ffe58a"/>' +
    '<stop offset="1" stop-color="#ffb21e"/></radialGradient></defs>';

  function picture(code, isDay, live) {
    var k = kind(code).k, body = '';
    var light = live ? '#f4f7fb' : '#eef2f8', grey = '#b9c3d3', dark = '#8d98ab';
    if (k === 'clear') body = isDay ? sun(32, 32, 14, live) : moon(30, 32, 17);
    else if (k === 'partly') body = (isDay ? sun(24, 22, 10, live) : moon(24, 22, 11)) + cloud(4, 6, 0.9, light, live);
    else if (k === 'cloudy') body = cloud(-6, -6, 0.8, grey, false) + cloud(4, 4, 0.9, light, live);
    else if (k === 'fog') body = cloud(2, -6, 0.9, grey, live) +
      '<g stroke="#d6dce6" stroke-width="3.6" stroke-linecap="round"><line x1="12" y1="50" x2="52" y2="50"/><line x1="18" y1="57" x2="46" y2="57"/></g>';
    else if (k === 'drizzle') body = cloud(2, -8, 0.9, light, live) + drops(3, '#7cc4ff', live);
    else if (k === 'rain') body = cloud(2, -9, 0.92, kind(code).heavy ? dark : grey, live) + drops(4, '#4aa8ff', live);
    else if (k === 'snow') body = cloud(2, -9, 0.9, light, live) + drops(4, '#fff', live, true);
    else if (k === 'storm') body = cloud(2, -10, 0.92, dark, live) +
      '<path class="' + (live ? 'wx-flash' : '') + '" fill="#ffd43b" d="M33 40l-9 13h7l-3 10 11-15h-7l4-8z"/>';
    return body;
  }
  function icon(code, isDay, size, live, cls) {
    return '<svg class="wx-icon ' + (cls || '') + '" viewBox="0 0 64 64" width="' + size + '" height="' + size + '" aria-hidden="true">' +
      (live ? DEFS : '') + picture(code, isDay, live) + '</svg>';
  }

  /** Background mood for the whole screen. */
  function theme(code, isDay) {
    var k = kind(code).k;
    if (k === 'storm') return 'storm';
    if (k === 'rain' || k === 'drizzle') return 'rain';
    if (k === 'snow') return 'snow';
    if (k === 'fog' || k === 'cloudy') return isDay ? 'grey-day' : 'grey-night';
    return isDay ? 'clear-day' : 'clear-night';
  }

  function aqiBand(a) {
    if (a == null) return { name: '', color: '#666' };
    if (a <= 50) return { name: 'Good', color: '#3ddc84' };
    if (a <= 100) return { name: 'Moderate', color: '#ffd43b' };
    if (a <= 150) return { name: 'Sensitive', color: '#ff9f43' };
    if (a <= 200) return { name: 'Unhealthy', color: '#ff5b5b' };
    if (a <= 300) return { name: 'Very bad', color: '#b061ff' };
    return { name: 'Hazardous', color: '#a0244a' };
  }
  function uvBand(u) {
    if (u < 3) return 'Low';
    if (u < 6) return 'Moderate';
    if (u < 8) return 'High';
    if (u < 11) return 'Very high';
    return 'Extreme';
  }
  function compass(deg) {
    return ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'][Math.round(((deg % 360) + 360) % 360 / 45) % 8];
  }
  var PLAY_DAY = '\u25B6 Play the day';
  function deg(v) { return v == null || isNaN(v) ? '\u2013' : Math.round(v) + '\u00B0'; }

  // ---------------------------------------------------------------- the hours shown

  /** Today and tonight: 24 hours from 6 AM (or the current hour, if that's earlier), so mornings see the whole day
   *  and evenings still see the night ahead. Past hours are dimmed. */
  function windowHours(d) {
    var now = nowWall(d), today = d.today.date, start = today + 6 * 3600000;
    var hourNow = now - now % 3600000;
    if (hourNow < start) start = hourNow;
    return d.hours.filter(function (h) { return h.t >= start && h.t < start + HOURS * 3600000; });
  }

  // ---------------------------------------------------------------- drawing

  function readout(d, h) {
    // h: an hour from the chart, or null for right now.
    var c = d.current, isNow = !h;
    var code = isNow ? c.code : h.code, isDay = isNow ? c.day : h.day;
    var temp = isNow ? c.temp : h.temp, feels = isNow ? c.feels : h.feels;
    var hourPop = isNow ? (hourAt(d, nowWall(d)) || {}).pop : h.pop;
    var old = isNow && Date.now() - d.fetched > 30 * 60000 ? ' \u00B7 as of ' + WT.clock(new Date(d.fetched)) : '';
    return '<div class="wx-when">' + (isNow ? '<span class="wx-live"></span>Now' : esc(hourLabel(h.t, true))) +
        '<span class="wx-place">' + esc(dayLabel(isNow ? nowWall(d) : h.t) + old) + '</span></div>' +
      '<div class="wx-big">' + icon(code, isDay, 150, true, 'wx-hero-icon') +
        '<div class="wx-temp">' + Math.round(temp) + '<sup>\u00B0</sup></div></div>' +
      '<div class="wx-cond">' + esc(kind(code).name) + '</div>' +
      '<div class="wx-facts"><span>' + thermo() + 'Feels ' + deg(feels) + '</span><span>' + dropGlyph() + Math.round(hourPop || 0) + '%</span>' +
        '<span class="wx-hilo"><b class="lo">' + deg(d.today.lo) + '</b>' + rangeBar(d, temp) + '<b class="hi">' + deg(d.today.hi) + '</b></span></div>';
  }

  function hourAt(d, t) {
    var hr = t - t % 3600000;
    return d.hours.filter(function (h) { return h.t === hr; })[0];
  }

  /** Where this temperature sits between today's low and high. */
  function rangeBar(d, temp) {
    var lo = d.today.lo, hi = d.today.hi, p = hi > lo ? Math.max(0, Math.min(1, (temp - lo) / (hi - lo))) : 0.5;
    return '<span class="wx-range"><span class="wx-range-dot" style="left:' + (p * 100).toFixed(1) + '%"></span></span>';
  }

  function thermo() {
    return '<svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">' +
      '<path d="M10 14.5V5a2 2 0 0 1 4 0v9.5a4 4 0 1 1-4 0z"/><path d="M12 9v7" stroke-width="2.6"/></svg>';
  }
  function dropGlyph() {
    return '<svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true"><path fill="#5ab4ff" d="M12 2.5c3.5 4.6 6.5 8.4 6.5 12a6.5 6.5 0 0 1-13 0c0-3.6 3-7.4 6.5-12z"/></svg>';
  }
  function windGlyph() {
    return '<svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">' +
      '<path d="M3 8h11a3 3 0 1 0-3-3M3 12h16a3 3 0 1 1-3 3M3 16h8"/></svg>';
  }

  /** Smooth line through points (Catmull-Rom as cubic Béziers). */
  function smooth(pts) {
    if (!pts.length) return '';
    var dstr = 'M' + pts[0][0].toFixed(1) + ' ' + pts[0][1].toFixed(1);
    for (var i = 0; i < pts.length - 1; i++) {
      var p0 = pts[i - 1] || pts[i], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2] || p2;
      dstr += 'C' + (p1[0] + (p2[0] - p0[0]) / 6).toFixed(1) + ' ' + (p1[1] + (p2[1] - p0[1]) / 6).toFixed(1) + ' ' +
        (p2[0] - (p3[0] - p1[0]) / 6).toFixed(1) + ' ' + (p2[1] - (p3[1] - p1[1]) / 6).toFixed(1) + ' ' +
        p2[0].toFixed(1) + ' ' + p2[1].toFixed(1);
    }
    return dstr;
  }

  var CW = 1728, CH = 292;                // chart size in px
  var TOP = 92, BOT = 166, BAR_TOP = 186, BAR_BOT = 246, AXIS = 284;

  function chart(d, hours) {
    var n = hours.length, col = CW / n, now = nowWall(d);
    var temps = hours.map(function (h) { return h.temp; });
    var lo = Math.min.apply(null, temps), hi = Math.max.apply(null, temps);
    if (hi - lo < 6) { var mid = (hi + lo) / 2; lo = mid - 3; hi = mid + 3; }
    function x(i) { return col * i + col / 2; }
    function y(t) { return BOT - (t - lo) / (hi - lo) * (BOT - TOP); }
    function xAt(t) { return (t - hours[0].t) / 3600000 * col + col / 2; }
    var pts = hours.map(function (h, i) { return [x(i), y(h.temp)]; });
    var line = smooth(pts);
    var area = line + 'L' + x(n - 1).toFixed(1) + ' ' + BAR_TOP + 'L' + x(0).toFixed(1) + ' ' + BAR_TOP + 'z';
    var nowX = Math.max(0, Math.min(CW, xAt(now - 30 * 60000)));
    var svg = '<svg class="wx-chart-svg" viewBox="0 0 ' + CW + ' ' + CH + '" width="' + CW + '" height="' + CH + '" aria-hidden="true">' +
      '<defs><linearGradient id="wx-area" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffb347" stop-opacity="0.55"/>' +
        '<stop offset="1" stop-color="#ffb347" stop-opacity="0"/></linearGradient>' +
        '<linearGradient id="wx-line" x1="0" y1="0" x2="1" y2="0">' + hours.map(function (h, i) {
          var t = (h.temp - lo) / (hi - lo);
          return '<stop offset="' + (i / Math.max(1, n - 1)).toFixed(3) + '" stop-color="' + tempColor(t) + '"/>';
        }).join('') + '</linearGradient></defs>';
    // Night bands behind the curve.
    var runStart = -1;
    hours.concat([{ day: true }]).forEach(function (h, i) {
      if (!h.day && runStart < 0) runStart = i;
      if (h.day && runStart >= 0) {
        svg += '<rect x="' + (col * runStart).toFixed(1) + '" y="0" width="' + (col * (i - runStart)).toFixed(1) + '" height="' + BAR_BOT + '" rx="14" fill="rgba(0,0,20,0.26)"/>';
        runStart = -1;
      }
    });
    // Midnight divider.
    hours.forEach(function (h, i) {
      if (i && new Date(h.t).getUTCHours() === 0) svg += '<line x1="' + (col * i) + '" y1="0" x2="' + (col * i) + '" y2="' + BAR_BOT + '" stroke="rgba(255,255,255,0.18)" stroke-dasharray="4 6"/>';
    });
    svg += '<path d="' + area + '" fill="url(#wx-area)"/>' +
      '<path d="' + line + '" fill="none" stroke="url(#wx-line)" stroke-width="6" stroke-linecap="round"/>';
    // Rain chance bars.
    hours.forEach(function (h, i) {
      var p = Math.max(0, Math.min(100, h.pop)) / 100, bh = Math.max(3, p * (BAR_BOT - BAR_TOP));
      svg += '<rect x="' + (col * i + 5).toFixed(1) + '" y="' + (BAR_BOT - bh).toFixed(1) + '" width="' + (col - 10).toFixed(1) + '" height="' + bh.toFixed(1) +
        '" rx="4" fill="' + (p > 0.05 ? 'rgba(90,180,255,' + (0.35 + p * 0.65).toFixed(2) + ')' : 'rgba(255,255,255,0.12)') + '"/>';
      if (p >= 0.2 && i % 2 === 0 && bh < 48) svg += '<text x="' + x(i).toFixed(1) + '" y="' + (BAR_BOT - bh - 8).toFixed(1) + '" class="wx-bar-label">' + Math.round(h.pop) + '%</text>';
    });
    // Every third hour: picture, temperature and time.
    hours.forEach(function (h, i) {
      if (i % 3) return;
      svg += '<g transform="translate(' + (x(i) - 22).toFixed(1) + ' 4)"><svg width="44" height="44" viewBox="0 0 64 64">' + picture(h.code, h.day) + '</svg></g>' +
        '<circle cx="' + pts[i][0].toFixed(1) + '" cy="' + pts[i][1].toFixed(1) + '" r="6" fill="#fff"/>' +
        '<text x="' + x(i).toFixed(1) + '" y="' + (pts[i][1] - 14).toFixed(1) + '" class="wx-pt">' + Math.round(h.temp) + '\u00B0</text>' +
        '<text x="' + x(i).toFixed(1) + '" y="' + AXIS + '" class="wx-axis">' + hourLabel(h.t) + '</text>';
    });
    // Sunrise and sunset on the time line.
    [d.today, d.tomorrow].forEach(function (day) {
      if (!day) return;
      [[day.sunrise, true], [day.sunset, false]].forEach(function (s) {
        var sx = xAt(s[0]);
        if (sx < 0 || sx > CW) return;
        svg += '<g transform="translate(' + sx.toFixed(1) + ' ' + (BAR_BOT + 6) + ')">' + horizon(s[1]) + '</g>';
      });
    });
    svg += '<rect x="0" y="0" width="' + nowX.toFixed(1) + '" height="' + CH + '" rx="14" fill="rgba(6,10,24,0.42)"/>' +
      '<line x1="' + nowX.toFixed(1) + '" y1="6" x2="' + nowX.toFixed(1) + '" y2="' + BAR_BOT + '" stroke="#fff" stroke-width="2.5" stroke-dasharray="2 7" stroke-linecap="round"/>' +
      '</svg>';
    var cols = hours.map(function (h, i) {
      var k = nav.register(i);
      return '<div class="wx-hour f" style="left:' + (col * i).toFixed(1) + 'px;width:' + col.toFixed(1) + 'px" data-on="wxHour" data-pick="h' + i + '" data-up="#wx-day" data-k="' + k +
        '" data-hour="' + i + '"' + (h.t <= now && now < h.t + 3600000 ? ' data-now="1"' : '') + '></div>';
    }).join('');
    return '<div class="wx-chart" id="wx-chart">' + svg + cols + '<div class="wx-cursor" id="wx-cursor"></div></div>';
  }

  function horizon(rise) {
    return '<g transform="translate(-16 0)"><path d="M4 22a12 12 0 0 1 24 0" fill="#ffc93c"/><line x1="0" y1="23" x2="32" y2="23" stroke="#ffc93c" stroke-width="2.5" stroke-linecap="round"/>' +
      '<path d="' + (rise ? 'M16 2v8M12 6l4-4 4 4' : 'M16 2v8M12 6l4 4 4-4') + '" stroke="#ffc93c" stroke-width="2.5" fill="none" stroke-linecap="round" stroke-linejoin="round"/></g>';
  }

  /** Cold blue through mild green-yellow to warm orange, for 0..1 within the day's range. */
  function tempColor(t) {
    var stops = [[0, [110, 180, 255]], [0.5, [255, 214, 102]], [1, [255, 128, 64]]];
    for (var i = 1; i < stops.length; i++) {
      if (t <= stops[i][0]) {
        var a = stops[i - 1], b = stops[i], f = (t - a[0]) / (b[0] - a[0]);
        return 'rgb(' + [0, 1, 2].map(function (j) { return Math.round(a[1][j] + (b[1][j] - a[1][j]) * f); }).join(',') + ')';
      }
    }
    return 'rgb(255,128,64)';
  }

  // ---------------------------------------------------------------- tiles

  function tile(name, glyph, value, unit, sub, art) {
    return '<div class="wx-tile"><div class="wx-tile-head">' + glyph + '<span>' + esc(name) + '</span></div>' +
      '<div class="wx-tile-body"><div class="wx-tile-value">' + value + (unit ? '<small>' + esc(unit) + '</small>' : '') + '</div>' +
      (art || '') + '</div><div class="wx-tile-sub">' + sub + '</div></div>';
  }

  function arcPath(cx, cy, r, a0, a1) {
    var x0 = cx + r * Math.cos(a0), y0 = cy + r * Math.sin(a0), x1 = cx + r * Math.cos(a1), y1 = cy + r * Math.sin(a1);
    return 'M' + x0.toFixed(1) + ' ' + y0.toFixed(1) + 'A' + r + ' ' + r + ' 0 ' + (Math.abs(a1 - a0) > Math.PI ? 1 : 0) + ' 1 ' + x1.toFixed(1) + ' ' + y1.toFixed(1);
  }

  function windTile(c) {
    var to = (c.windDir + 180) % 360;     // the arrow shows where the wind is going
    var ticks = '';
    for (var i = 0; i < 12; i++) {
      var a = i * Math.PI / 6;
      ticks += '<line x1="' + (50 + Math.sin(a) * 40).toFixed(1) + '" y1="' + (50 - Math.cos(a) * 40).toFixed(1) + '" x2="' + (50 + Math.sin(a) * 45).toFixed(1) +
        '" y2="' + (50 - Math.cos(a) * 45).toFixed(1) + '" stroke="rgba(255,255,255,' + (i % 3 ? 0.25 : 0.6) + ')" stroke-width="2.5"/>';
    }
    var art = '<svg class="wx-tile-art" viewBox="0 0 100 100" width="100" height="100">' + ticks +
      '<text x="50" y="18" class="wx-compass-n">N</text>' +
      '<g transform="rotate(' + to + ' 50 50)"><path d="M50 16l11 26h-7.5v30h-7V42H39z" fill="#fff"/></g></svg>';
    return tile('Wind', windGlyph(), Math.round(c.wind), 'mph', 'Gusts ' + Math.round(c.gust) + ' \u00B7 from ' + compass(c.windDir), art);
  }

  function rainTile(d, h) {
    var p = h ? h.pop : d.today.popMax, art = '<svg class="wx-tile-art" viewBox="0 0 100 100" width="100" height="100">' +
      '<defs><clipPath id="wx-drop"><path d="M50 8c15 20 28 36 28 52a28 28 0 0 1-56 0c0-16 13-32 28-52z"/></clipPath></defs>' +
      '<path d="M50 8c15 20 28 36 28 52a28 28 0 0 1-56 0c0-16 13-32 28-52z" fill="rgba(255,255,255,0.1)"/>' +
      '<rect clip-path="url(#wx-drop)" x="0" y="' + (88 - p * 0.8).toFixed(1) + '" width="100" height="100" fill="#4aa8ff"/></svg>';
    return tile('Rain', dropGlyph(), Math.round(p), '%', h ? (h.rain > 0 ? h.rain.toFixed(2) + ' in this hour' : 'Dry') : d.today.rain > 0 ? d.today.rain.toFixed(2) + ' in today' : 'None expected', art);
  }

  function uvTile(d, h) {
    var u = h ? h.uv : d.today.uvMax, f = Math.min(1, u / 11), a0 = Math.PI * 0.8, a1 = Math.PI * 2.2, a = a0 + (a1 - a0) * f;
    var art = '<svg class="wx-tile-art" viewBox="0 0 100 100" width="100" height="100">' +
      '<defs><linearGradient id="wx-uv" x1="0" x2="1"><stop offset="0" stop-color="#3ddc84"/><stop offset="0.35" stop-color="#ffd43b"/>' +
        '<stop offset="0.65" stop-color="#ff7a3d"/><stop offset="1" stop-color="#b061ff"/></linearGradient></defs>' +
      '<path d="' + arcPath(50, 54, 38, a0, a1) + '" fill="none" stroke="url(#wx-uv)" stroke-width="10" stroke-linecap="round"/>' +
      '<circle cx="' + (50 + 38 * Math.cos(a)).toFixed(1) + '" cy="' + (54 + 38 * Math.sin(a)).toFixed(1) + '" r="9" fill="#fff" stroke="#111" stroke-width="3"/></svg>';
    var glyph = '<svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true"><circle cx="12" cy="12" r="5" fill="#ffc93c"/>' +
      '<g stroke="#ffc93c" stroke-width="2" stroke-linecap="round"><path d="M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M4.9 4.9l1.8 1.8M17.3 17.3l1.8 1.8M4.9 19.1l1.8-1.8M17.3 6.7l1.8-1.8"/></g></svg>';
    return tile('UV', glyph, Math.round(u), '', uvBand(u) + (h ? '' : ' today'), art);
  }

  function humidityTile(c) {
    var h = c.humidity, r = 38, len = 2 * Math.PI * r;
    var art = '<svg class="wx-tile-art" viewBox="0 0 100 100" width="100" height="100"><circle cx="50" cy="50" r="' + r + '" fill="none" stroke="rgba(255,255,255,0.12)" stroke-width="10"/>' +
      '<circle cx="50" cy="50" r="' + r + '" fill="none" stroke="#7fd6ff" stroke-width="10" stroke-linecap="round" stroke-dasharray="' + (len * h / 100).toFixed(1) + ' ' + len.toFixed(1) +
        '" transform="rotate(-90 50 50)"/>' +
      '<path d="M50 34c6 8 11 14 11 20a11 11 0 0 1-22 0c0-6 5-12 11-20z" fill="#7fd6ff"/></svg>';
    var glyph = '<svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true" fill="none" stroke="#7fd6ff" stroke-width="2"><path d="M12 3c3.2 4.2 6 7.7 6 11a6 6 0 0 1-12 0c0-3.3 2.8-6.8 6-11z"/></svg>';
    return tile('Humidity', glyph, Math.round(h), '%', 'Dew point ' + deg(c.dew), art);
  }

  function sunTile(d) {
    var now = nowWall(d), t = d.today, up = now >= t.sunrise && now <= t.sunset;
    var f = Math.max(0, Math.min(1, (now - t.sunrise) / (t.sunset - t.sunrise)));
    var a = Math.PI + Math.PI * f, sx = 50 + 40 * Math.cos(a), sy = 66 + 40 * Math.sin(a);
    var art = '<svg class="wx-tile-art" viewBox="0 0 100 100" width="100" height="100">' +
      '<path d="M10 66a40 40 0 0 1 80 0" fill="none" stroke="rgba(255,255,255,0.25)" stroke-width="3" stroke-dasharray="3 6" stroke-linecap="round"/>' +
      (up ? '<path d="' + arcPath(50, 66, 40, Math.PI, a) + '" fill="none" stroke="#ffc93c" stroke-width="4" stroke-linecap="round"/>' : '') +
      '<line x1="4" y1="66" x2="96" y2="66" stroke="rgba(255,255,255,0.4)" stroke-width="2.5"/>' +
      (up ? '<circle cx="' + sx.toFixed(1) + '" cy="' + sy.toFixed(1) + '" r="9" fill="#ffc93c"/>' :
        '<g transform="translate(36 74) scale(0.45)">' + moon(30, 32, 17) + '</g>') + '</svg>';
    var len = (t.sunset - t.sunrise) / 60000, hrs = Math.floor(len / 60), mins = Math.round(len % 60);
    var glyph = '<svg viewBox="0 0 32 32" width="30" height="30" aria-hidden="true">' + horizon(true).replace('translate(-16 0)', 'translate(0 4)') + '</svg>';
    function hm(ms) { var x = new Date(ms), m = x.getUTCMinutes(); return (x.getUTCHours() % 12 || 12) + ':' + (m < 10 ? '0' : '') + m; }
    return tile('Sun', glyph, '<span class="wx-times"><i>\u2191</i>' + hm(t.sunrise) + '<br><i>\u2193</i>' + hm(t.sunset) + '</span>', '',
      hrs + 'h ' + mins + 'm of daylight', art);
  }

  function airTile(d) {
    var a = d.aqi, band = aqiBand(a), r = 38, len = 2 * Math.PI * r, f = a == null ? 0 : Math.min(1, a / 300);
    var art = '<svg class="wx-tile-art" viewBox="0 0 100 100" width="100" height="100"><circle cx="50" cy="50" r="' + r + '" fill="none" stroke="rgba(255,255,255,0.12)" stroke-width="10"/>' +
      '<circle cx="50" cy="50" r="' + r + '" fill="none" stroke="' + band.color + '" stroke-width="10" stroke-linecap="round" stroke-dasharray="' + Math.max(4, len * f).toFixed(1) + ' ' + len.toFixed(1) +
        '" transform="rotate(-90 50 50)"/><circle cx="50" cy="50" r="18" fill="' + band.color + '" opacity="0.85"/></svg>';
    var glyph = '<svg viewBox="0 0 24 24" width="30" height="30" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">' +
      '<path d="M4 9c3-3 6 3 9 0s5-1 7 0M4 15c3-3 6 3 9 0s5-1 7 0"/></svg>';
    return tile('Air', glyph, a == null ? '\u2013' : Math.round(a), '', band.name ? band.name + ' \u00B7 US AQI' : 'Unavailable', art);
  }

  /** The six tiles, for now or for one hour: the hour's own values where the forecast has them. */
  function tiles(d, h) {
    var w = h && h.windDir != null ? h : d.current;
    return windTile(w) + rainTile(d, h) + uvTile(d, h) + humidityTile(w) + sunTile(d) + airTile(d);
  }

  // ---------------------------------------------------------------- the Bay behind it all (js/bay.js)

  /** What the picture needs for one hour, or for now. The cloud follows the named condition, so they never disagree. */
  function view(d, h) {
    var c = d.current, k = kind(h ? h.code : c.code), cloud = h ? h.cloud : c.cloud;
    var wet = k.k === 'rain' || k.k === 'storm';
    var range = { clear: [0.04, 0.32], partly: [0.4, 0.6], fog: [0.3, 0.6], cloudy: [0.8, 1], drizzle: [0.85, 1], snow: [0.85, 1] }[k.k] || [0.92, 1];
    cloud = cloud == null ? (range[0] + range[1]) / 2 : Math.max(range[0], Math.min(range[1], cloud / 100));
    return { t: h ? h.t : nowWall(d), rise: d.today.sunrise, set: d.today.sunset, cloud: cloud,
      rain: wet ? (k.heavy ? 1 : 0.65) : k.k === 'drizzle' ? 0.32 : 0, snow: k.k === 'snow' ? 1 : 0,
      fog: k.k === 'fog' ? 0.85 : 0, storm: k.k === 'storm' ? 1 : 0, wind: h ? h.wind : c.wind };
  }

  /** After the screen is in the page: the picture moves in, and on a fresh visit the sky runs up to now. */
  var arriving = false;
  wx.mounted = function () {
    var stage = document.getElementById('wx-stage'), d = wx.data;
    if (!stage || !d) return;
    var v = view(d, wx.focusIndex == null ? null : windowHours(d)[wx.focusIndex]);
    if (arriving) {
      var back = {};
      for (var key in v) back[key] = v[key];
      back.t -= 5 * 3600000; back.rain = back.snow = back.storm = 0;
      arriving = false;
      WT.bay.from(back);
      WT.bay.go(v, 2600);
    } else if (!playing) WT.bay.go(v, 600);
    WT.bay.mount(stage);
    if (playing) markPlaying();
  };

  // ---------------------------------------------------------------- play the day

  var HOUR_MS = 850, playing = null;
  function markPlaying() {
    var btn = document.getElementById('wx-day'), root = document.querySelector('#screen .weather');
    if (btn) btn.innerHTML = playing ? '\u25A0 Stop' : PLAY_DAY;
    if (root) root.classList.toggle('playing', !!playing);
  }
  function stopDay() {
    clearTimeout(playing.timer);
    playing = null;
    markPlaying();
  }
  function backToNow() { stopDay(); showHour(null, 1200); }
  nav.handlers.wxDay = function () {
    if (playing) return backToNow();
    playing = { i: 0 };
    WT.bay.from(view(wx.data, windowHours(wx.data)[0]));
    markPlaying();
    (function next() {
      if (!playing) return;
      if (playing.i >= windowHours(wx.data).length || document.hidden || WT.app.tab !== 'weather') return backToNow();
      showHour(playing.i++, HOUR_MS, true);
      playing.timer = setTimeout(next, HOUR_MS);
    })();
  };

  // ---------------------------------------------------------------- historical averages

  /* This month against the 1991-2020 average, and the last twelve months behind it. From ACIS, the
   * NOAA climate centers' public data service (no key). Berkeley's own long-running station has averages but stopped
   * reporting temperatures, and a weather model reads 2-3 degrees colder than it in winter, so each pair is measured:
   *   temperature: Oakland Museum, 5 miles south, against its own averages
   *   rain: a volunteer gauge in Berkeley (CoCoRaHS) against the UC Berkeley station's averages */
  var ACIS = 'https://data.rcc-acis.org/StnData?params=';
  var MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  wx.view = 'now';
  wx.history = WT.storage.get('weather.history', null);
  var historyLoading = false, historyError = false;

  wx.setView = function (view) {
    wx.view = view;
    wx.focusIndex = null;
    if (view === 'history') wx.loadHistory();
    WT.app.render(true);
  };

  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) {
    if (Array.isArray(v)) v = v[0];
    if (v === 'T') return 0;                 // a trace of rain
    var n = parseFloat(v);
    return isNaN(n) ? null : n;
  }
  function localDay() { return new Date(Date.now() + (wx.data ? wx.data.offset || 0 : -8 * 3600) * 1000); }

  wx.loadHistory = function () {
    var now = localDay(), y = now.getUTCFullYear(), m = now.getUTCMonth(), key = y + '-' + pad2(m + 1);
    if (historyLoading || (wx.history && wx.history.month === key && Date.now() - wx.history.fetched < 6 * 3600000)) return;
    historyLoading = true;
    var first = new Date(Date.UTC(y, m - 11, 1)), from = first.getUTCFullYear() + '-' + pad2(first.getUTCMonth() + 1);
    var days = new Date(Date.UTC(y, m + 1, 0)).getUTCDate();
    function monthly(name, how, normal) {
      var e = { name: name, interval: 'mly', duration: 'mly' };
      if (normal) { e.reduce = how; e.normal = '91'; } else { e.reduce = { reduce: how, add: 'mcnt' }; e.maxmissing = 31; }
      return e;
    }
    function ask(sid, sdate, edate, elems) {
      return getJSON(ACIS + encodeURIComponent(JSON.stringify({ sid: sid, sdate: sdate, edate: edate, elems: elems }))).then(function (r) {
        if (!r.data || !r.data.length) throw new Error(r.error || 'no data');
        return r.data;
      });
    }
    Promise.all([
      ask('046336', from, key, [monthly('maxt', 'mean'), monthly('mint', 'mean'), monthly('maxt', 'mean', true), monthly('mint', 'mean', true)]),
      ask('US1CAAL0034', from, key, [monthly('pcpn', 'sum')]),
      ask('040693', from, key, [monthly('pcpn', 'sum', true)]),
      ask('040693', key + '-01', key + '-' + pad2(days), [{ name: 'pcpn', normal: '91' }])
    ]).then(function (r) {
      function reading(cell, i, last) {      // a finished month missing more than 5 days isn't a fair total
        var gone = Array.isArray(cell) ? Number(cell[1]) : 0;
        return !last && gone > 5 ? null : num(cell);
      }
      var months = r[0].map(function (t, i) {
        var last = i === r[0].length - 1;
        return { m: Number(t[0].slice(5)) - 1, hi: reading(t[1], i, last), lo: reading(t[2], i, last), hiAvg: num(t[3]), loAvg: num(t[4]),
          rain: reading(r[1][i][1], i, last), rainAvg: num(r[2][i][1]) };
      });
      var tempDays = days - Number(r[0][months.length - 1][1][1]), rainDays = days - Number(r[1][months.length - 1][1][1]);
      var byNow = r[3].slice(0, rainDays).reduce(function (sum, d) { return sum + (num(d[1]) || 0); }, 0);
      wx.history = { month: key, fetched: Date.now(), months: months, tempDays: tempDays, rainDays: rainDays, rainByNow: byNow };
      historyError = false;
      WT.storage.set('weather.history', wx.history);
    }).catch(function (e) { WT.log('history', e && e.message); historyError = true; }).then(function () {
      historyLoading = false;
      if (wx.view !== 'history' || !WT.app) return;
      if (WT.app.tab === 'weather') WT.app.render(true); else WT.app.drop('weather');
    });
  };

  /** Twelve months, this one last: a wide grey bar for the average with the measured one in color inside it.
   *  `of` gives each month's [from, to] for both; `top`/`base` are the scale's ends. */
  function monthBars(months, of, base, top, color) {
    var W = 760, H = 380, col = W / 12, out = '';
    function y(v) { return 10 + (H - 50) * (1 - (v - base) / (top - base)); }
    function bar(x, w, span, fill) {
      if (!span || span[0] == null || span[1] == null) return '';
      var h = y(span[0]) - y(span[1]);
      if (h < 1) return '';
      return '<rect x="' + (x - w / 2).toFixed(1) + '" y="' + y(span[1]).toFixed(1) + '" width="' + w + '" height="' + h.toFixed(1) + '" rx="' + Math.min(8, h / 2, w / 2) + '" fill="' + fill + '"/>';
    }
    months.forEach(function (mo, i) {
      var x = col * (i + 0.5), last = i === months.length - 1, s = of(mo);
      if (last) out += '<rect x="' + (col * i + 1).toFixed(1) + '" y="0" width="' + (col - 2).toFixed(1) + '" height="' + H + '" rx="12" fill="rgba(255,255,255,0.09)"/>';
      out += bar(x, 40, s[0], 'rgba(255,255,255,0.24)') + bar(x, 18, s[1], color) +
        '<text x="' + x.toFixed(1) + '" y="' + (H - 12) + '"' + (last ? ' class="now"' : '') + '>' + MONTHS[mo.m].slice(0, 3) + '</text>';
    });
    return '<svg viewBox="0 0 ' + W + ' ' + H + '">' + out + '</svg>';
  }

  function historyCard(title, soFar, value, note, average, averageNote, bars, color) {
    return '<section class="wh-card"><h2>' + title + '</h2><div class="wh-nums">' +
      '<div><label>' + soFar + '</label><b>' + value + '</b><p>' + note + '</p></div>' +
      '<div class="avg"><label>Average</label><b>' + average + '</b><p>' + averageNote + '</p></div></div>' + bars +
      '<div class="wh-key"><span><i style="background:' + color + '"></i>Measured</span><span><i style="background:rgba(255,255,255,0.24)"></i>Average, 1991\u20132020</span></div></section>';
  }

  function historyScreen() {
    var h = wx.history, now = localDay(), key = now.getUTCFullYear() + '-' + pad2(now.getUTCMonth() + 1);
    if (!h || h.month !== key) {
      if (!historyError) setTimeout(wx.loadHistory, 0);
      return '<div class="screen weather"><div class="empty"><h2>' + (historyError ? 'The climate records aren\u2019t answering.' : 'Looking up the averages\u2026') + '</h2></div></div>';
    }
    setTimeout(wx.loadHistory, 0);           // only asks when this copy is over 6 hours old
    var t = h.months[h.months.length - 1], name = MONTHS[t.m], none = '\u2013';
    function span(n) { return n > 1 ? name.slice(0, 3) + ' 1\u2013' + n : name.slice(0, 3) + ' 1'; }
    function pair(hi, lo) { return deg(hi) + '<small>/ ' + deg(lo) + '</small>'; }
    var hasTemp = h.tempDays > 0 && t.hi != null && t.lo != null, hasRain = h.rainDays > 0 && t.rain != null;
    var off = hasTemp ? (t.hi + t.lo - t.hiAvg - t.loAvg) / 2 : 0;
    var tempNote = !hasTemp ? 'No days in yet' : Math.abs(off) < 0.5 ? 'About average' : Math.abs(off).toFixed(1) + '\u00B0 ' + (off > 0 ? 'warmer' : 'cooler');
    var pct = hasRain && h.rainByNow > 0.05 ? Math.round((t.rain / h.rainByNow - 1) * 100) : null;
    var rainNote = !hasRain ? 'No days in yet' : pct == null ? span(h.rainDays) : Math.abs(pct) < 5 ? 'About average' : Math.abs(pct) + '% ' + (pct > 0 ? 'wetter' : 'drier') + ' than usual by now';
    var his = [], rains = [1];
    h.months.forEach(function (mo) { [mo.hi, mo.lo, mo.hiAvg, mo.loAvg].forEach(function (v) { if (v != null) his.push(v); }); rains.push(mo.rain || 0, mo.rainAvg || 0); });
    return '<div class="screen weather wx-history">' +
      historyCard('Temperature', name + ' so far', hasTemp ? pair(t.hi, t.lo) : none, tempNote, pair(t.hiAvg, t.loAvg), 'High / low',
        monthBars(h.months, function (mo) { return [[mo.loAvg, mo.hiAvg], [mo.lo, mo.hi]]; }, Math.min.apply(null, his) - 6, Math.max.apply(null, his) + 1, '#ff9f45'), '#ff9f45') +
      historyCard('Rain', name + ' so far', hasRain ? t.rain.toFixed(2) + '<small>in</small>' : none, rainNote, t.rainAvg.toFixed(2) + '<small>in</small>',
        hasRain ? h.rainByNow.toFixed(2) + ' in by ' + name.slice(0, 3) + ' ' + h.rainDays : 'Whole month',
        monthBars(h.months, function (mo) { return [[0, mo.rainAvg], [0, mo.rain]]; }, 0, Math.max.apply(null, rains), '#4aa8ff'), '#4aa8ff') +
      '<div class="wx-source">Temperature: Oakland Museum, 5 miles away, since Berkeley\u2019s station stopped reporting it. Rain: Berkeley.</div></div>';
  }

  wx.screen = function () {
    if (wx.view === 'history') return historyScreen();
    var d = wx.data;
    if (!d || d.place !== wx.place().id) {
      if (!wx.loading && !wx.error) wx.refresh();
      return '<div class="screen weather wx-clear-day"><div class="empty">' +
        (wx.error ? '<h2>' + esc(wx.error) + '</h2><div class="row-btn f" data-on="wxRetry">Try again</div>' : '<h2>Checking the sky\u2026</h2>') + '</div></div>';
    }
    var hours = windowHours(d);
    if (!hours.length) { wx.refresh(true); return '<div class="screen weather wx-clear-day"><div class="empty"><h2>Checking the sky\u2026</h2></div></div>'; }
    if (Date.now() - d.fetched > STALE_MS) setTimeout(function () { wx.refresh(); }, 0);
    var focused = wx.focusIndex != null ? hours[wx.focusIndex] : null;
    var c = d.current, v = todaysVideo();
    // There is always a button above the hours, so Up from them stops here before the menu.
    var k = v && nav.register({ kind: 'weather', video: v }), pins = ' data-up="#tabs .tab.selected" data-down="#wx-chart .wx-hour[data-now]"';
    var buttons = '<div class="wx-buttons"><div class="hero-btn f primary" id="wx-day" data-on="wxDay" data-play="wxDay" data-pick="day"' + pins + '>' + PLAY_DAY + '</div>' +
      (v ? '<div class="hero-btn f" data-on="wxPlay" data-play="wxPlay"' + pins + ' data-k="' + k + '">Forecast video</div>' : '') + '</div>';
    return '<div class="screen weather wx-now wx-' + theme(c.code, c.day) + '"><div class="wx-stage" id="wx-stage"></div><div class="wx-shade"></div>' +
      '<div class="wx-readout" id="wx-readout">' + readout(d, focused) + '</div>' + buttons + chart(d, hours) +
      '<div class="wx-tiles" id="wx-tiles">' + tiles(d, focused) + '</div></div>';
  };

  // ---------------------------------------------------------------- the day's video

  var API = 'https://your-deployment.convex.site';
  wx.video = WT.storage.get('weather.video', null);
  function todaysVideo() { return wx.video && wx.video.videoUrl && wx.video.date === WT.heroDay() ? wx.video : null; }

  wx.loadVideo = function () {
    return getJSON(API + '/weather-video?limit=1', WT.addKey({})).then(function (r) {
      var v = r && r.latest ? r.latest : null;
      var before = JSON.stringify(todaysVideo());
      wx.video = v;
      WT.storage.set('weather.video', v);
      if (JSON.stringify(todaysVideo()) === before || !WT.app) return;
      if (WT.app.tab === 'weather') WT.app.render(true); else WT.app.drop('weather');
    }).catch(function () { /* the live picture stands on its own */ });
  };

  /** Changes when the screen would: new readings, a new video, or a new hour. app.js redraws its kept copy then. */
  wx.stamp = function () {
    var v = todaysVideo();
    return [wx.data && wx.data.fetched, v && v.videoUrl, Math.floor(Date.now() / 3600000), wx.error || '', wx.view, wx.history && wx.history.fetched].join('|');
  };

  nav.handlers.wxPlay = function (v) {
    var video = {};
    for (var key in v.video) video[key] = v.video[key];
    video.weather = true;
    nav.handlers.news({ video: video });
  };

  /** Puts one hour (or now, null) in the reading, the tiles and the sky, and the marker on its column. */
  function showHour(index, ms, linear) {
    wx.focusIndex = index;
    var d = wx.data, el = document.getElementById('wx-readout');
    if (!d || !el) return;
    var hours = windowHours(d), h = index == null ? null : hours[index], v = view(d, h);
    el.innerHTML = readout(d, h);
    document.getElementById('wx-tiles').innerHTML = tiles(d, h);
    if (h) document.getElementById('wx-cursor').style.transform = 'translateX(' + CW / hours.length * index + 'px)';
    v.linear = !!linear;
    WT.bay.go(v, ms);
  }
  /** Focus moved: that hour, or now when focus left the chart. */
  wx.focusHour = function (index) {
    if (playing) stopDay();
    if (wx.focusIndex !== index) showHour(index, 700);
  };

  wx.entered = function () {
    wx.focusIndex = null;
    arriving = true;
    wx.refresh();
    wx.loadVideo();
    wx.mounted();
  };

  // Keep it current while the tab is up (and the TV is on it).
  setInterval(function () {
    if (WT.app && WT.app.tab === 'weather' && !document.hidden) { wx.refresh(); wx.loadVideo(); }
  }, 5 * 60 * 1000);
  document.addEventListener('visibilitychange', function () {
    if (!document.hidden && WT.app && WT.app.tab === 'weather') wx.refresh();
  });

  nav.handlers.wxRetry = function () { wx.error = null; wx.refresh(true); WT.app.render(true); };
  nav.handlers.wxHour = function (i) {
    // OK on an hour goes back to now.
    var nowCol = document.querySelector('#wx-chart .wx-hour[data-now]');
    if (nowCol && String(i) !== nowCol.getAttribute('data-hour')) nav.focus(nowCol);
  };

  // Load early so the tab is ready the first time it's opened.
  setTimeout(function () { wx.refresh(); wx.loadVideo(); }, 1500);
})();
