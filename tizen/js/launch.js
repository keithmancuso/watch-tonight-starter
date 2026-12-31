/* Opening shows in the streaming apps installed on the TV.
 *
 * Tizen apps can start other apps with `tizen.application.launchAppControl`, passing data the target reads on start.
 * Samsung's partner apps read a deep link from the "PAYLOAD" key (the same thing the TV's own remote API calls a
 * metaTag). Which payload each app accepts isn't documented publicly, so every service has an ordered list of
 * strategies (`forms`); Test streaming links on Settings tries each one on a show from Alex's own lists and asks
 * him where it landed, and a form he confirms becomes the one Watch uses on this TV.
 */
(function () {
  var hasTizen = typeof tizen !== 'undefined' && tizen.application;

  // Tizen ids read off Alex's Frame with getAppsInfo (2026-12-31) first, then older Smart Hub ids (2026-12-28) and the names `getAppsInfo` reports, used to find the
  // Tizen application id if the numeric id isn't launchable directly.
  var APPS = {
    netflix: { ids: ['org.tizen.netflix-app', '3201907018807', '11101200001'], names: ['Netflix'] },
    prime: { ids: ['org.tizen.primevideo', '3201910019365', '3201512006785'], names: ['Prime Video', 'Amazon Prime Video'] },
    disney: { ids: ['MCmYXNxgcu.DisneyPlus', '3201901017640'], names: ['Disney+'] },
    hulu: { ids: ['3201601007625'], names: ['Hulu'] },
    peacock: { ids: ['gzcc4LRFBF.Peacock', '3202006020991'], names: ['Peacock', 'Peacock TV'] },
    max: { ids: ['5b8c3eb16b.BeamCTVDev', '3202301029760', '3201601007230'], names: ['HBO Max', 'Max'] },
    paramount: { ids: ['rJyOSqC6Up.CBSAllAccess', '3201710014981'], names: ['Paramount+'] },
    appletv: { ids: ['com.samsung.tv.aria-video', '3201807016597'], names: ['Apple TV'] },
    starz: { ids: ['3201707014448'], names: ['STARZ'] },
    youtube: { ids: ['111299001912'], names: ['YouTube'] },
    spotify: { ids: ['rJeHak5zRg.Spotify', '3201606009684'], names: ['Spotify', 'Spotify - Music and Podcasts'] },
    // Free live channels (News tab). Matched by id only: the TV also has a "Samsung TV Plus" deep-link helper app.
    tvplus: { ids: ['HEPsqFNie0.tvplusstandalone'], names: [] }
  };

  var installed = null;   // [{id, name}] from getAppsInfo

  // Candidate ids for the TV's Settings app (unconfirmed on the Frame; ids matched by name on the TV are tried first).
  // Probed on Alex's 2026 Frame: both launch the TV's Settings; org.tizen.menu is the main menu.
  var SETTINGS_IDS = ['org.tizen.menu', 'com.samsung.tv.coba.setting'];

  function loadInstalled() {
    return new Promise(function (resolve) {
      if (!hasTizen) return resolve([]);
      if (installed) return resolve(installed);
      try {
        tizen.application.getAppsInfo(function (list) {
          installed = list.map(function (a) { return { id: a.id, name: a.name, pkg: a.packageId }; });
          resolve(installed);
        }, function () { installed = []; resolve(installed); });
      } catch (e) { installed = []; resolve(installed); }
    });
  }

  /** Candidate Tizen app ids for a service: ids matched by name on this TV first, then the known Smart Hub ids. */
  function appIDs(service) {
    var spec = APPS[service];
    if (!spec) return Promise.resolve([]);
    return loadInstalled().then(function (list) {
      // The TV also lists "-dummy" stubs under the same names (Apple TV, Prime Video); launching one fails.
      var byName = list.filter(function (a) {
        if (/-dummy$/.test(a.id || '')) return false;
        return spec.names.some(function (n) { return (a.name || '').toLowerCase() === n.toLowerCase(); });
      }).map(function (a) { return a.id; });
      var ids = byName.concat(spec.ids.filter(function (id) { return byName.indexOf(id) < 0; }));
      return ids;
    });
  }

  /** Which app a URL belongs to. Hulu now lives inside Disney+ for Alex (Hulu app removed 2026-12-28), so hulu.com
   *  links open Disney+. */
  function serviceFor(url, fallback) {
    var host = '';
    try { host = new URL(url).host.toLowerCase(); } catch (e) { /* not a URL */ }
    if (host.indexOf('hulu.com') >= 0) return 'disney';
    if (host.indexOf('netflix.com') >= 0) return 'netflix';
    if (/^aiv:/i.test(url || '') || host.indexOf('primevideo.com') >= 0 || host.indexOf('amazon.com') >= 0) return 'prime';
    if (host.indexOf('disneyplus.com') >= 0) return 'disney';
    if (host.indexOf('peacocktv.com') >= 0) return 'peacock';
    if (host.indexOf('max.com') >= 0 || host.indexOf('hbomax.com') >= 0) return 'max';
    if (host.indexOf('paramountplus.com') >= 0) return 'paramount';
    if (host.indexOf('tv.apple.com') >= 0) return 'appletv';
    if (host.indexOf('youtube.com') >= 0 || host.indexOf('youtu.be') >= 0) return 'youtube';
    return fallback === 'hulu' ? 'disney' : fallback;
  }

  function netflixID(url) {
    var m = /netflix\.com\/(?:[a-z-]+\/)?(?:title|watch)\/(\d+)/i.exec(url || '') || /[?&]jbv=(\d+)/.exec(url || '');
    return m ? m[1] : null;
  }

  function youtubeID(url) {
    var m = /(?:v=|youtu\.be\/|\/embed\/|\/shorts\/)([A-Za-z0-9_-]{11})/.exec(url || '');
    return m ? m[1] : null;
  }

  function match(re, url) { var m = re.exec(url || ''); return m ? m[1] : null; }
  var UUID = '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})';

  /** The ids each service's links carry. Links without one (search pages, slugs) only have the URL itself. */
  function ids(service, url) {
    switch (service) {
      case 'netflix': return { title: netflixID(url) };
      case 'prime': return {
        gti: match(/(amzn1\.dv\.gti\.[0-9a-f-]+)/i, url),   // aiv://…?gti= or primevideo.com/detail/<GTI>
        asin: match(/\/(?:detail|dp|product)\/(?:[^\/?]+\/)?([0-9A-Z]{10,})(?:[\/?]|$)/, url)
      };
      case 'disney': return {
        play: match(new RegExp('/play/' + UUID, 'i'), url),
        entity: match(new RegExp('entity-' + UUID, 'i'), url)
      };
      case 'max': return {
        episode: match(new RegExp('/video/watch/[0-9a-f-]+/' + UUID, 'i'), url),
        show: match(new RegExp('/(?:show|shows/[^/]+|mini-series|series|movie)/' + UUID, 'i'), url) ||
          match(new RegExp('/video/watch/' + UUID, 'i'), url)
      };
      case 'peacock': return { asset: match(/\/asset\/tv\/[^\/]+\/(\d+)/, url) };
      case 'appletv': return { umc: match(/(umc\.cmc\.[a-z0-9]+)/i, url) };
      default: return {};
    }
  }

  /**
   * Ways to hand a link to a service's TV app, most likely first. Each is {key, op, data, label}; `op` is 'view'
   * (Tizen's generic open) or 'eden' (Samsung's Smart Hub Preview resume, which apps that put tiles on the Samsung
   * home read as a JSON PAYLOAD {"values": ...}). `data: null` just opens the app.
   *
   * What's known (2026-12-31): no service documents these. Community tests on 2024 Tizen 9 TVs found Prime Video
   * opens the title from {"values": <GTI>}; Netflix, Disney+ and HBO Max only opened their front page with every form
   * tried; nobody had tried Peacock, Paramount+ or Apple TV. A launch the TV accepts can still land on the front page,
   * so a form only counts once Alex confirms it on the Frame (Test streaming links), which saves it as `launch.ok.*`.
   */
  function forms(service, url) {
    var list = [];
    var id = ids(service, url);
    function add(key, op, data, label) { if (data) list.push({ key: key, op: op, data: data, label: label }); }
    function values(v) { return v ? JSON.stringify({ values: v }) : null; }
    if (service === 'netflix' && id.title) {
      add('nf-mdp', 'view', 'm=' + id.title + '&source_type_payload=groupIndex%3D2%26tileIndex%3D6%26action%3Dmdp%26movieId%3D' + id.title, 'title page');
      add('nf-mdp-eden', 'eden', 'm=' + id.title + '&source_type_payload=groupIndex%3D2%26tileIndex%3D6%26action%3Dmdp%26movieId%3D' + id.title, 'title page, preview op');
      add('nf-url', 'eden', 'm=https://www.netflix.com/title/' + id.title + '&source_type=4', 'title URL, preview op');
    } else if (service === 'prime') {
      add('pv-gti', 'eden', values(id.gti), 'GTI, preview op');
      add('pv-gti-view', 'view', values(id.gti), 'GTI');
      add('pv-asin', 'eden', values(id.asin), 'catalog id, preview op');
    } else if (service === 'disney') {
      add('dp-play', 'eden', values(id.play), 'episode id, preview op');
      add('dp-entity', 'eden', values(id.entity), 'series id, preview op');
      add('dp-url', 'view', url, 'web link');
    } else if (service === 'max') {
      add('mx-episode', 'eden', values(id.episode), 'episode id, preview op');
      add('mx-show', 'eden', values(id.show), 'show id, preview op');
      add('mx-url', 'view', url, 'web link');
    } else if (service === 'peacock') {
      add('pc-asset', 'eden', values(id.asset), 'asset id, preview op');
      add('pc-url-eden', 'eden', values(url), 'web link, preview op');
      add('pc-url', 'view', url, 'web link');
    } else if (service === 'appletv') {
      add('at-umc', 'eden', values(id.umc), 'show id, preview op');
      add('at-url', 'view', url, 'web link');
    } else if (service === 'paramount') {
      add('pp-url-eden', 'eden', values(url), 'web link, preview op');
      add('pp-url', 'view', url, 'web link');
    } else if (service === 'youtube') {
      var vid = youtubeID(url);
      add('yt-v', 'view', vid ? 'v=' + vid : null, 'video id');
    } else if (url && /^https?:/.test(url)) {
      add('url', 'view', url, 'web link');
    }
    list.push({ key: 'app', op: 'view', data: null, label: 'open the app' });
    return list;
  }

  // Forms used before anything is confirmed on this TV: the ones community tests found working. Everything else
  // just opens the app, since an ignored payload can't do better and an odd one can land on an error page.
  // Confirmed by Alex on the Frame, 2026-12-31: Prime (GTI, either op) and Paramount+ (web link) land on the show.
  // Netflix, Disney+, HBO Max and Peacock opened their home page with every form, and with their own
  // search address for the show's title too (tried three ways each, v1.1.16), so they just open the app.
  var DEFAULT = { prime: 'pv-gti-view', paramount: 'pp-url', youtube: 'yt-v' };

  /** The form Watch uses for this link: the one confirmed on this TV, else the default, else open the app. */
  function chosen(service, url) {
    var list = forms(service, url);
    var ok = WT.storage.get('launch.ok.' + service, null);
    var pick = null;
    list.forEach(function (f) { if (!pick && f.key === ok) pick = f; });
    if (!pick) list.forEach(function (f) { if (!pick && f.key === DEFAULT[service]) pick = f; });
    var plain = list[list.length - 1];
    return pick && pick !== plain ? [pick, plain] : [plain];
  }

  /** Old callers: the payload strings of every form, plain open last. */
  function payloads(service, url) { return forms(service, url).map(function (f) { return f.data; }); }

  var OPS = {
    view: 'http://tizen.org/appcontrol/operation/view',
    eden: 'http://samsung.com/appcontrol/operation/eden_resume'
  };

  function appControl(payload, op) {
    var data = payload == null ? null : [new tizen.ApplicationControlData('PAYLOAD', [payload])];
    return new tizen.ApplicationControl(OPS[op || 'view'], null, null, null, data);
  }

  /** Resolves true once the TV accepts the launch. `to` tells the home helper what's opening ('app' by default:
   *  Home from there brings Watch Tonight back; 'settings' stays away). */
  function tryLaunch(appID, payload, to, op) {
    return new Promise(function (resolve) {
      if (!hasTizen) return resolve(false);
      if (WT.home) WT.home.leaving(to || 'app');
      var done = false;
      function finish(ok, why) {
        if (done) return; done = true;
        WT.log('launch', appID, op || 'view', payload ? payload.slice(0, 80) : '(no payload)', ok ? 'ok' : 'failed ' + (why || ''));
        resolve(ok);
      }
      try {
        if (payload == null) {
          tizen.application.launch(appID, function () { finish(true); }, function (e) { finish(false, e && e.name); });
        } else {
          tizen.application.launchAppControl(appControl(payload, op), appID,
            function () { finish(true); }, function (e) { finish(false, e && e.name); }, null);
        }
      } catch (e) { finish(false, e.message); }
      setTimeout(function () { finish(false, 'timeout'); }, 5000);
    });
  }

  function sequence(attempts) {
    var i = 0;
    function next() {
      if (i >= attempts.length) return Promise.resolve(null);
      var a = attempts[i++];
      return tryLaunch(a.app, a.payload, a.to, a.op).then(function (ok) { return ok ? a : next(); });
    }
    return next().then(function (a) { if (!a && WT.home) WT.home.stayed(); return a; });
  }

  /**
   * YouTube's TV app also answers DIAL (the protocol phones use to cast): POST `v=<id>` to the TV's own DIAL server
   * starts that video. 201 means it launched with the video, which `launchAppControl` can't confirm (it reports
   * success even if the app ignores the payload). The server answers on the TV's LAN address (port 8080, checked 2026-12-28); a POST from inside the app is untested.
   * Resolves true/false; after a failure it isn't tried again on this TV unless the bench is used.
   */
  function dialTo(host, videoID) {
    return new Promise(function (resolve) {
      var done = false;
      function finish(ok, why) {
        if (done) return; done = true;
        WT.log('dial', host, videoID, ok ? 'ok' : 'failed ' + (why || ''));
        resolve(ok);
      }
      try {
        var xhr = new XMLHttpRequest();
        xhr.open('POST', 'http://' + host + ':8080/ws/apps/YouTube');
        xhr.setRequestHeader('Content-Type', 'text/plain; charset=utf-8');
        xhr.timeout = 2500;
        xhr.onload = function () { finish(xhr.status === 201 || xhr.status === 200, 'HTTP ' + xhr.status); };
        xhr.onerror = function () { finish(false, 'error'); };
        xhr.ontimeout = function () { finish(false, 'timeout'); };
        xhr.send('v=' + videoID);
      } catch (e) { finish(false, e.message); }
      setTimeout(function () { finish(false, 'timeout'); }, 3500);
    });
  }

  /** The TV's own LAN address (the DIAL server answers there; 127.0.0.1 may not be bound). */
  function lanIP() {
    return new Promise(function (resolve) {
      if (!hasTizen || !tizen.systeminfo) return resolve(null);
      var kinds = ['ETHERNET_NETWORK', 'WIFI_NETWORK'];
      (function next() {
        var kind = kinds.shift();
        if (!kind) return resolve(null);
        try {
          tizen.systeminfo.getPropertyValue(kind, function (info) {
            if (info && info.ipAddress && info.ipAddress !== '0.0.0.0') resolve(info.ipAddress); else next();
          }, next);
        } catch (e) { next(); }
      })();
    });
  }

  /** Tries the DIAL host that worked last, then 127.0.0.1, then the TV's LAN address. */
  function dial(videoID) {
    var known = WT.storage.get('launch.youtube.dialHost', null);
    return lanIP().then(function (ip) {
      var hosts = [known, '127.0.0.1', ip].filter(function (h, i, all) { return h && all.indexOf(h) === i; });
      var i = 0;
      function next() {
        if (i >= hosts.length) return Promise.resolve(false);
        var host = hosts[i++];
        return dialTo(host, videoID).then(function (ok) {
          if (ok) { WT.storage.set('launch.youtube.dialHost', host); return true; }
          return next();
        });
      }
      return next();
    });
  }

  /** A YouTube video: DIAL first (unless it failed here before), then the app-control payloads. */
  function openYouTube(url) {
    var vid = youtubeID(url);
    var useDial = vid && hasTizen && WT.storage.get('launch.youtube.dial', null) !== false;
    var first = useDial ? dial(vid) : Promise.resolve(false);
    return first.then(function (ok) {
      if (useDial) WT.storage.set('launch.youtube.dial', ok);
      if (ok) return { app: 'dial', payload: 'v=' + vid, index: -1 };
      return openApp(url, 'youtube');
    });
  }

  /** Opens `url` in its app (or the `service` app). Resolves the attempt that worked, or null. */
  function open(url, service) {
    var target = serviceFor(url, service);
    if (target === 'youtube' && youtubeID(url)) return openYouTube(url);
    return openApp(url, target);
  }

  function openApp(url, target) {
    return appIDs(target).then(function (list) {
      if (!list.length) return null;
      var attempts = [];
      var tries = chosen(target, url);
      list.forEach(function (app) {
        tries.forEach(function (f) { attempts.push({ app: app, payload: f.data, op: f.op, key: f.key }); });
      });
      return sequence(attempts);
    });
  }

  WT.launch = {
    APPS: APPS,
    installed: loadInstalled,
    /** The installed-app list if it has loaded, else null (never triggers a load). */
    installedNow: function () { return installed; },
    appIDs: appIDs,
    payloads: payloads,
    forms: forms,
    ids: ids,
    chosen: chosen,
    tryLaunch: tryLaunch,
    serviceFor: serviceFor,
    dial: dial,
    youtubeID: youtubeID,

    /** A video from the YouTube row. */
    video: function (video) {
      return open(video.url || ('https://www.youtube.com/watch?v=' + video.videoId), 'youtube').then(function (worked) {
        if (!worked) WT.notice('Couldn\u2019t open YouTube on this TV.', true);
        return worked;
      });
    },

    show: function (show) {
      var svc = WT.service(serviceFor(show.appUrl, show.service));
      return open(show.appUrl || '', show.service).then(function (worked) {
        if (!worked) WT.notice('Couldn\u2019t open ' + svc.app + '. It may not be installed on this TV.', true);
        return worked;
      });
    },

    /** Plays inside the app (js/trailers.js), or in the YouTube app if Settings' YouTube videos row says so. */
    trailer: function (show, el) {
      if (!show.trailerUrl) return Promise.resolve(null);
      return WT.trailers.play(show, el);
    },
    trailerInYouTube: function (show) {
      return open(show.trailerUrl, 'youtube').then(function (worked) {
        if (!worked) WT.notice('Couldn\u2019t open YouTube for the trailer.', true);
        return worked;
      });
    },

    url: function (url, service) { return open(url, service); },

    /** Opens a streaming app on its home screen (the Watching quick links). */
    app: function (service) {
      var svc = WT.service(service);
      return appIDs(service).then(function (ids) { return sequence(ids.map(function (id) { return { app: id, payload: null }; })); })
        .then(function (worked) {
          if (!worked) WT.notice('Couldn\u2019t open ' + svc.app + '. It may not be installed on this TV.', true);
          return worked;
        });
    },

    /** Tries to open the TV's own Settings. Resolves true if the TV accepted. */
    settings: function () {
      return loadInstalled().then(function (list) {
        var ids = SETTINGS_IDS.slice();
        list.forEach(function (a) {
          if (/^settings?$/i.test((a.name || '').trim()) && ids.indexOf(a.id) < 0) ids.push(a.id);
        });
        return sequence(ids.map(function (id) { return { app: id, payload: null, to: 'settings' }; }));
      }).then(function (worked) { return !!worked; });
    },

    /** Whether the service's app is on this TV: true/false once the app list loaded, null if unknown. */
    isInstalled: function (service) {
      var spec = APPS[service];
      if (!spec || !installed || !installed.length) return null;
      return installed.some(function (a) {
        return spec.ids.indexOf(a.id) >= 0 || spec.ids.indexOf(a.pkg) >= 0 ||
          spec.names.some(function (n) { return (a.name || '').toLowerCase() === n.toLowerCase(); });
      });
    }
  };
})();
