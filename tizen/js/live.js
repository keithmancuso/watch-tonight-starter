/* Live news channels for the News tab: San Francisco local stations, national 24/7 news, and international news in English.
 *
 * Most of these stream live on YouTube. A channel's `youtube.com/@handle/live` page is the watch page of whatever it
 * is streaming right now (or its channel page when nothing is live), so the app reads the current video id from that
 * page and opens it in the TV's YouTube app the same way the YouTube tray does. Checked 2026-12-29 from the cloud:
 * KTVU, NBC News NOW, ABC News, LiveNOW from FOX and PBS NewsHour were live; NBC Bay Area, CBS News and KRON 4 weren't.
 * The international ones were all live from the cloud that day.
 * Stations that don't stream on YouTube open Samsung TV Plus (free, installed on the Frame) or Paramount+.
 */
(function () {
  var CHANNELS = [
    // Local, San Francisco
    { id: 'ktvu', group: 'local', name: 'KTVU FOX 2', note: 'FOX Local 24/7', color: '#003f87', youtube: 'KTVUFOX2' },
    { id: 'abc7', group: 'local', name: 'ABC7 Bay Area', note: 'On Samsung TV Plus', color: '#1a1a1a', app: 'tvplus' },
    { id: 'nbcba', group: 'local', name: 'NBC Bay Area News', note: 'Samsung TV Plus ch. 1035', color: '#5b2c86', app: 'tvplus' },
    { id: 'kpix', group: 'local', name: 'CBS News Bay Area', note: 'Live TV in Paramount+', color: '#0a5bd8', app: 'paramount',
      url: 'https://www.paramountplus.com/live-tv/' },
    { id: 'kron', group: 'local', name: 'KRON 4', note: 'Live during newscasts', color: '#b3001b', youtube: 'kron4tv' },
    // National
    { id: 'nbcnow', group: 'national', name: 'NBC News NOW', note: '24/7', color: '#2a2a2a', youtube: 'NBCNews' },
    { id: 'abclive', group: 'national', name: 'ABC News Live', note: '24/7', color: '#111', youtube: 'ABCNews' },
    { id: 'cbs247', group: 'national', name: 'CBS News 24/7', note: 'On Samsung TV Plus', color: '#0a5bd8', app: 'tvplus' },
    { id: 'livenow', group: 'national', name: 'LiveNOW from FOX', note: 'Live events', color: '#003f87', youtube: 'LiveNOWFOX' },
    { id: 'pbs', group: 'national', name: 'PBS NewsHour', note: 'Live at 3 PM, and big events', color: '#2638c4', youtube: 'PBSNewsHour' },
    // International, all in English
    { id: 'aljazeera', group: 'international', name: 'Al Jazeera English', note: 'Doha, 24/7', color: '#b8741a', youtube: 'aljazeeraenglish' },
    { id: 'bbc', group: 'international', name: 'BBC News', note: 'London, live for big stories', color: '#a80000', youtube: 'BBCNews' },
    { id: 'sky', group: 'international', name: 'Sky News', note: 'London, 24/7', color: '#8a0f1c', youtube: 'SkyNews' },
    { id: 'france24', group: 'international', name: 'France 24', note: 'Paris, 24/7', color: '#0077a8', youtube: 'France24_en' },
    { id: 'dw', group: 'international', name: 'DW News', note: 'Berlin, 24/7', color: '#05295e', youtube: 'dwnews' },
    { id: 'euronews', group: 'international', name: 'Euronews', note: 'Lyon, 24/7', color: '#1b2a6b', youtube: 'euronews' },
    { id: 'nhk', group: 'international', name: 'NHK World-Japan', note: 'Tokyo, 24/7', color: '#23508f', youtube: 'NHKWORLDJAPAN' },
    { id: 'abcau', group: 'international', name: 'ABC News Australia', note: 'Sydney, 24/7', color: '#1c1c1c', youtube: 'abcnewsaustralia' },
    { id: 'cbc', group: 'international', name: 'CBC News', note: 'Toronto', color: '#b3150f', youtube: 'cbcnews' }
  ];

  var TTL = 10 * 60 * 1000;
  var state = {};          // id -> { videoId, title, at } (videoId null = not live)
  var inflight = {};

  function get(url) {
    return new Promise(function (resolve, reject) {
      var xhr = new XMLHttpRequest();
      xhr.open('GET', url);
      xhr.timeout = 12000;
      xhr.onload = function () { if (xhr.status >= 200 && xhr.status < 400) resolve(xhr.responseText); else reject(new Error('HTTP ' + xhr.status)); };
      xhr.onerror = function () { reject(new Error('network')); };
      xhr.ontimeout = function () { reject(new Error('timeout')); };
      xhr.send();
    });
  }

  /** The live video on a channel's /live page, or null when the page is the channel page (nothing live). */
  function parse(html) {
    var m = /"currentVideoEndpoint".{0,600}?"watchEndpoint":\{"videoId":"([\w-]{11})"/.exec(html);
    if (!m || html.indexOf('is_viewed_live","value":"True"') < 0) return null;
    var t = /"videoPrimaryInfoRenderer":\{"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)*)"/.exec(html) ||
      /<meta name="title" content="([^"]+)"/.exec(html);
    var title = t ? t[1] : '';
    try { title = JSON.parse('"' + title + '"'); } catch (e) { /* keep raw */ }
    title = title.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;/g, '\u2019');
    return { videoId: m[1], title: title };
  }

  function resolve(channel, force) {
    if (!channel.youtube) return Promise.resolve(null);
    var s = state[channel.id];
    if (!force && s && Date.now() - s.at < TTL) return Promise.resolve(s);
    if (inflight[channel.id]) return inflight[channel.id];
    var p = get('https://www.youtube.com/@' + channel.youtube + '/live').then(function (html) {
      var r = parse(html) || { videoId: null, title: '' };
      r.at = Date.now();
      state[channel.id] = r;
      return r;
    }).catch(function (e) {
      WT.log('live', channel.id, 'lookup failed', e.message);
      return s || null;          // keep the last answer; null = unknown
    }).then(function (r) { delete inflight[channel.id]; return r; });
    inflight[channel.id] = p;
    return p;
  }

  /** Looks up every YouTube channel one after another (each page is ~1.3 MB), calling `onEach(channel, state)`. */
  function refreshAll(onEach) {
    var list = CHANNELS.filter(function (c) { return c.youtube; });
    var chain = Promise.resolve();
    list.forEach(function (c) {
      chain = chain.then(function () { return resolve(c).then(function (r) { if (onEach) onEach(c, r); }); });
    });
    return chain;
  }

  /** OK on a channel tile. */
  function open(channel) {
    if (channel.youtube) {
      WT.notice('Opening ' + channel.name + '\u2026');
      return resolve(channel, true).then(function (r) {
        if (r && r.videoId) return WT.launch.video({ videoId: r.videoId, url: 'https://www.youtube.com/watch?v=' + r.videoId });
        if (r) return WT.notice(channel.name + ' isn\u2019t live on YouTube right now.', true);
        WT.notice('Couldn\u2019t reach YouTube to find ' + channel.name + '\u2019s live stream.', true);
      });
    }
    var svc = WT.service(channel.app);
    if (channel.app === 'tvplus') WT.notice('Opening Samsung TV Plus. Look for ' + channel.name + ' in its guide.');
    return WT.launch.url(channel.url || '', channel.app).then(function (worked) {
      if (!worked) WT.notice('Couldn\u2019t open ' + svc.app + ' on this TV.', true);
    });
  }

  WT.live = { CHANNELS: CHANNELS, state: state, resolve: resolve, refreshAll: refreshAll, open: open, parse: parse };
})();
