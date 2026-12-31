/* The UI reports visibility and deliberate departures to its own TV-local service. */
(function () {
  var endpoint = 'http://127.0.0.1:47991/';
  var hasTizen = typeof tizen !== 'undefined' && tizen.application;
  var leftAt = 0, leftTo = '', wasShown = !document.hidden, generation = 0;
  var home = WT.home = { enabled: null };
  var enabled = localStorage.getItem('wt-local-home') !== 'off';

  function tell(action) {
    if (!hasTizen) return Promise.resolve(null);
    return fetch(endpoint + action, {method: action === 'status' ? 'GET' : 'POST', keepalive: true})
      .then(function (res) { return res.ok ? res.json() : null; })
      .catch(function () { return null; });
  }

  function shown() {
    var turn = ++generation;
    leftAt = 0;
    function send(attempt) {
      if (document.hidden || turn !== generation) return;
      tell(enabled ? 'shown' : 'off').then(function (reply) {
        if (turn !== generation || document.hidden) return;
        if (reply) { home.enabled = reply.enabled; return; }
        if (attempt === 0) {
          try {
            var control = new tizen.ApplicationControl('http://tizen.org/appcontrol/operation/service');
            tizen.application.launchAppControl(control, 'WTnight001.Watcher', function () {}, function () {});
          } catch (_) { /* A missing service leaves Samsung Home alone. */ }
        }
        if (attempt < 8) setTimeout(function () { send(attempt + 1); }, 700);
      });
    }
    send(0);
  }

  home.leaving = function (to) {
    generation++;
    leftAt = Date.now();
    leftTo = to === 'app' || to === 'art' ? to : 'aside';
    tell(leftTo);
    // A background camera listener can start without actually covering us.
    var turn = generation;
    setTimeout(function () {
      if (turn === generation && !document.hidden) shown();
    }, 3500);
  };
  home.stayed = shown;
  document.addEventListener('visibilitychange', function () {
    if (!document.hidden) { wasShown = true; shown(); return; }
    if (!wasShown) return;
    generation++;
    tell(Date.now() - leftAt < 10000 ? leftTo : 'covered');
  });
  if (hasTizen && !document.hidden) shown();

  home.status = function () {
    return tell('status').then(function (s) { home.enabled = s ? s.enabled : null; return home.enabled; });
  };
  home.setEnabled = function (on) {
    generation++;
    enabled = on;
    localStorage.setItem('wt-local-home', on ? 'on' : 'off');
    return tell(on ? 'shown' : 'off').then(function (s) { home.enabled = s ? s.enabled : null; return home.enabled; });
  };

  function launch(id) {
    return new Promise(function (resolve) {
      if (!hasTizen) return resolve(false);
      try { tizen.application.launch(id, function () { resolve(true); }, function (e) { WT.log('home', id, e && e.name); resolve(false); }); }
      catch (e) { WT.log('home', id, e.message); resolve(false); }
    });
  }

  function opened(name) {
    return function (ok) {
      if (!ok) { home.stayed(); WT.notice('Couldn\u2019t open ' + name + '.', true); }
      return ok;
    };
  }

  /** Back on Watching: step aside to Samsung's screen without the helper bringing this app straight back. */
  home.stepAside = function () {
    home.leaving('samsung');
    try { tizen.application.getCurrentApplication().hide(); } catch (e) { /* browser preview */ }
  };

  /** HDMI inputs the TV reports: [{number, connected, raw}]. Empty when the TV won't say. */
  home.inputs = function () {
    return new Promise(function (resolve) {
      if (!hasTizen || !tizen.systeminfo || !tizen.tvwindow) return resolve([]);
      var timer = setTimeout(function () { resolve([]); }, 5000);
      function done(list) { clearTimeout(timer); resolve(list); }
      try {
        tizen.systeminfo.getPropertyValue('VIDEOSOURCE', function (info) {
          var byNumber = {};
          function add(list, connected) {
            (list || []).forEach(function (s) {
              if (s.type !== 'HDMI') return;
              if (!byNumber[s.number] || connected) byNumber[s.number] = { number: s.number, connected: connected, raw: s };
            });
          }
          add(info.disconnected, false);
          add(info.connected, true);
          done(Object.keys(byNumber).map(function (n) { return byNumber[n]; }).sort(function (a, b) { return a.number - b.number; }));
        }, function (e) { WT.log('inputs', e && e.name); done([]); });
      } catch (e) { WT.log('inputs', e.message); done([]); }
    });
  };

  home.openInput = function (input) {
    home.leaving('input');
    return new Promise(function (resolve) {
      try {
        tizen.tvwindow.setSource(input.raw, function () { launch('org.tizen.tv-viewer').then(resolve); },
          function (e) { WT.log('setSource', e && e.name); resolve(false); });
      } catch (e) { WT.log('setSource', e.message); resolve(false); }
    }).then(opened('HDMI ' + input.number));
  };

  /** HDMI `number` straight from a menu item (Games = HDMI 1). Uses the TV's own source record when it reports
   *  one, else a bare {type, number}, which setSource accepts too. */
  home.openHDMI = function (number) {
    return home.inputs().then(function (list) {
      var found = list.filter(function (i) { return i.number === number; })[0];
      return home.openInput(found || { number: number, raw: { type: 'HDMI', number: number } });
    });
  };
})();
