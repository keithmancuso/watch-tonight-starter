/* Moving pictures for a day's slide.
 * Nothing here is about a particular day: a day describes its own motion in public/day/days.json, so a new one never needs
 * a TV reinstall. `slide.live.layers` is a stack, back to front, of
 *   - pictures: { src, box: [x, y, w, h], frames: [{ at, x, y, rotate, scale, opacity }], secs, repeat, ease, start, origin }
 *   - one layer of particles, on a canvas: { sparks: [{ area, angle, spread, speed, life, count, size, colors, shape, ... }] }
 * all in pixels of the 1920x1080 picture; .claude/skills/day-theme/SKILL.md explains every field. Pictures only ever move
 * by transform and opacity, which the TV's graphics chip does by itself. A particle's place is worked out from the time,
 * so the picture is full from its first frame. js/day.js says what is on screen, and nothing runs when it isn't.
 * Fireworks are their own thing: js/fireworks.js. */
(function () {
  var esc = WT.esc;
  var LEFT = 860, TOP = 140, W = 530, H = 400;            // the canvas: the picture's right side at half resolution (.day-live canvas)
  var MOST = 240;
  var root = null, anims = [], groups = [], g = null, frame = 0, last = 0, now = 0, slow = 0, skip = false;
  var motion = WT.motion = { fps: 60 };

  function num(v, or) { return typeof v === 'number' && isFinite(v) ? v : or; }
  function pair(v, a, b) { return Array.isArray(v) ? [num(v[0], a), num(v[1], b)] : [num(v, a), num(v, b)]; }
  function mix(r, u) { return r[0] + (r[1] - r[0]) * u; }

  motion.html = function (layers, url) {
    var canvas = false;
    return '<div class="day-live" data-live="' + esc(JSON.stringify(layers)) + '">' + layers.map(function (l, i) {
      if (l.sparks) { if (canvas) return ''; canvas = true; return '<canvas></canvas>'; }
      var b = l.box || [0, 0, 1920, 1080], o = l.origin || [b[0] + b[2] / 2, b[1] + b[3] / 2];
      return url(l.src) ? '<img src="' + esc(url(l.src)) + '" data-l="' + i + '" decoding="async" alt="" onerror="this.remove()" style="left:' + num(b[0], 0) + 'px;top:' + num(b[1], 0) +
        'px;width:' + num(b[2], 1920) + 'px;height:' + num(b[3], 1080) + 'px;transform-origin:' + num(o[0] - b[0], 0) + 'px ' + num(o[1] - b[1], 0) + 'px' + (l.frames ? ';will-change:transform,opacity' : '') + '">' : '';
    }).join('') + '</div>';
  };

  function animate(img, l) {
    var frames = l.frames.map(function (f) {
      var k = { transform: 'translate(' + num(f.x, 0) + 'px,' + num(f.y, 0) + 'px) rotate(' + num(f.rotate, 0) + 'deg) scale(' + num(f.scale, 1) + ')', opacity: num(f.opacity, 1) };
      if (typeof f.at === 'number') k.offset = f.at;
      return k;
    });
    var secs = num(l.secs, 10) * 1000;
    return img.animate(frames, { duration: secs, delay: -num(l.start, 0) * secs, fill: 'both', iterations: l.repeat === 'once' ? 1 : Infinity,
      direction: l.repeat === 'swing' ? 'alternate' : 'normal', easing: l.ease || (l.repeat === 'loop' ? 'linear' : 'ease-in-out') });
  }

  // ---------------------------------------------------------------- particles

  function group(s) {
    var life = pair(s.life, 3, 5), list = [];
    for (var i = 0; i < Math.min(num(s.count, 40), MOST); i++) list.push({ life: Math.max(0.2, mix(life, Math.random())), at: Math.random(), turn: -1 });
    return { list: list, area: s.area || [1000, 260, 800, 440], angle: num(s.angle, 90), spread: num(s.spread, 0), speed: pair(s.speed, 0, 0), size: pair(s.size, 2, 4),
      length: pair(s.length, 20, 50), colors: s.colors || ['#ffffff'], shape: s.shape || 'dot', sway: num(s.sway, 0), gravity: num(s.gravity, 0), alpha: num(s.alpha, 0.9), twinkle: !!s.twinkle };
  }
  /** Where a particle starts this time round, and which way it goes. */
  function born(p, s) {
    var a = (s.angle + (Math.random() - 0.5) * s.spread) * Math.PI / 180, v = mix(s.speed, Math.random());
    p.x = s.area[0] + Math.random() * s.area[2]; p.y = s.area[1] + Math.random() * s.area[3];
    p.dx = Math.cos(a); p.dy = Math.sin(a); p.v = v;
    p.size = mix(s.size, Math.random()); p.len = mix(s.length, Math.random()); p.spin = Math.random() * 6.28;
    p.color = s.colors[Math.floor(Math.random() * s.colors.length)];
  }
  function draw(s) {
    s.list.forEach(function (p) {
      var run = now / p.life + p.at, turn = Math.floor(run), u = run - turn, t = u * p.life;
      if (turn !== p.turn) { p.turn = turn; born(p, s); }
      var x = (p.x + p.dx * p.v * t + (s.sway ? Math.sin(t * 1.3 + p.spin) * s.sway : 0) - LEFT) / 2;
      var y = (p.y + p.dy * p.v * t + s.gravity * t * t / 2 - TOP) / 2;
      if (x < 0 || x > W || y < 0 || y > H) return;
      // Fades in and out, and toward the canvas's edges, so that nothing is ever cut off in mid-air.
      var a = s.alpha * (s.twinkle ? Math.sin(u * Math.PI) : Math.min(1, u * 6, (1 - u) * 3)) * Math.min(1, x / 70, y / 25, (H - y) / 25);
      if (a < 0.02) return;
      g.globalAlpha = a;
      var r = p.size / 2;
      if (s.shape === 'glow') { g.drawImage(WT.fireworks.glow(p.color), x - r, y - r, r * 2, r * 2); return; }
      if (s.shape === 'dash' || s.shape === 'streak') {
        var l = p.len / 4, ex = s.shape === 'dash' ? l : p.dx * l, ey = s.shape === 'dash' ? 0 : p.dy * l;
        g.strokeStyle = p.color; g.lineWidth = r;
        g.beginPath(); g.moveTo(x - ex, y - ey); g.lineTo(x + ex, y + ey); g.stroke();
        return;
      }
      g.fillStyle = p.color;
      g.beginPath();
      if (s.shape === 'petal') g.ellipse(x, y, r, r * (0.25 + 0.35 * Math.abs(Math.cos(t * 1.7 + p.spin))), p.spin + t * 0.8, 0, 6.2832);
      else g.arc(x, y, r / 2, 0, 6.2832);
      g.fill();
    });
  }

  function step(at) {
    frame = requestAnimationFrame(step);
    var gap = last ? at - last : 34;
    if (skip && gap < 30) return;                          // a TV that can't keep up draws every other frame instead
    last = at;
    slow = slow * 0.95 + (gap > 28 ? 0.05 : 0);
    if (!skip && slow > 0.4) skip = true;
    motion.fps = Math.round(motion.fps * 0.95 + 1000 / gap * 0.05);
    now += Math.min(gap, 60) / 1000;
    g.clearRect(0, 0, W, H);
    g.lineCap = 'round';
    groups.forEach(draw);
  }

  // ---------------------------------------------------------------- on and off

  var seen = null, began = 0, played = 0;                 // how long this picture has been moving, pauses left out
  function start(el, fresh) {
    var layers = JSON.parse(el.getAttribute('data-live'));
    anims = [];
    [].forEach.call(el.querySelectorAll('img'), function (img) {
      var l = layers[img.getAttribute('data-l')];
      if (!l.frames || l.frames.length < 2 || !img.animate) return;
      var it = animate(img, l);
      it.currentTime = played;
      anims.push(it);
    });
    var canvas = el.querySelector('canvas'), sparks = layers.filter(function (l) { return l.sparks; })[0];
    g = null;
    if (!canvas || !sparks) return;
    canvas.width = W; canvas.height = H;
    g = canvas.getContext('2d');
    if (fresh || !groups.length) groups = sparks.sparks.map(group);
  }
  /** The .day-live on screen, or null to hold still. Safe to call again with the same one. */
  motion.on = function (el) {
    if (el === root) return;
    var swapped = root && el;
    if (root) played += performance.now() - began;
    anims.forEach(function (a) { a.pause(); });
    cancelAnimationFrame(frame);
    root = el;
    if (!el) return;
    if (el === seen) anims.forEach(function (a) { if (a.playState === 'paused') a.play(); });
    else {
      // The same picture somewhere else (opened full screen, or the page redrawn) goes on from where it was.
      if (!swapped) played = 0;
      seen = el;
      try { start(el, !swapped); } catch (e) { g = null; WT.log('motion', e.message); }     // a bad entry is a still picture
    }
    began = performance.now();
    last = 0; slow = 0; skip = false;
    if (g) frame = requestAnimationFrame(step);
  };
})();
