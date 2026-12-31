/* Live fireworks for a day's picture.
 * One show for the whole app: js/day.js tells it once a second which canvas is on screen, or none, and it draws only then.
 * The canvas is the art's right side (x 860-1920, y 140-940 of 1920x1080) at half resolution, between the sky and
 * whatever stands in front of it. A spark's place is worked out from its shell's age, so nothing is stored per frame, and
 * a shell is a handful of strokes however many sparks it has: that is what keeps it cheap on the TV. */
(function () {
  var W = 530, H = 400, HORIZON = 250, WATER = 312;      // canvas pixels; HORIZON is where shells rise from
  var RISE = 0.8;
  var PALETTES = [['#ffe2a0', '#fff6df'], ['#f7bd5e', '#ffe9bd'], ['#ffe2a0', '#ff9a86'], ['#fff6df', '#9fc0ff'], ['#f7bd5e', '#f7bd5e']];
  var canvas = null, g = null, frame = 0, last = 0, next = 0, now = 0, shells = [], finaleUntil = 0, lastX = 0, slow = 0, skip = false;
  var glows = {};
  function rnd(a, b) { return a + Math.random() * (b - a); }

  /** A soft round light in one color, painted once and stamped from then on. */
  function glow(color) {
    if (glows[color]) return glows[color];
    var c = document.createElement('canvas');
    c.width = c.height = 64;
    var x = c.getContext('2d'), grad = x.createRadialGradient(32, 32, 0, 32, 32, 32);
    grad.addColorStop(0, color); grad.addColorStop(1, 'rgba(0, 0, 0, 0)');
    x.fillStyle = grad; x.fillRect(0, 0, 64, 64);
    return (glows[color] = c);
  }

  function launch(age, big) {
    var willow = Math.random() < 0.22, r = big || Math.random() < 0.4 ? rnd(76, 98) : rnd(42, 66);
    var x, tries = 0;
    do x = rnd(74 + r, 518 - r); while (Math.abs(x - lastX) < 120 && ++tries < 8);      // clear of the words on the left
    lastX = x;
    var s = { x: x, y: rnd(20 + r, 165), r: r, lean: rnd(-22, 22), colors: willow ? ['#f7c878'] : PALETTES[Math.floor(Math.random() * PALETTES.length)],
      life: willow ? 3 : rnd(1.7, 2.2), fall: willow ? 15 : 8, born: now - (age || 0), rings: [] };
    var n = Math.round(r * 0.36) + 12;
    s.colors.forEach(function (color, k) {
      var ring = [];
      for (var i = 0; i < n; i++) {
        var a = (i + k * 0.5 + rnd(-0.15, 0.15)) / n * Math.PI * 2, reach = r * (1 - k * 0.38) * rnd(0.86, 1.04);
        ring.push([Math.cos(a) * reach, Math.sin(a) * reach]);
      }
      s.rings.push(ring);
    });
    shells.push(s);
  }

  function draw(s) {
    var t = now - s.born;
    g.lineCap = 'round';
    if (t < RISE) {
      var u = t / RISE, v = Math.max(0, u - 0.16), up = function (q) { return HORIZON + (s.y - HORIZON) * (1 - (1 - q) * (1 - q)); };
      g.globalAlpha = 0.75 * Math.min(1, u * 4) * (1 - u * 0.4); g.strokeStyle = '#ffe2a0'; g.lineWidth = 1.3;
      g.beginPath(); g.moveTo(s.x + s.lean * (1 - v), up(v)); g.lineTo(s.x + s.lean * (1 - u), up(u)); g.stroke();
      return;
    }
    t -= RISE;
    var k = 2.6, out = 1 - Math.exp(-k * t), tail = 1 - Math.exp(-k * Math.max(0, t - 0.5)), left = 1 - t / s.life;
    var drop = s.fall * t * t, tailDrop = s.fall * Math.max(0, t - 0.5) * Math.max(0, t - 0.5);
    var flash = Math.exp(-2.4 * t), light = glow(s.colors[0]);
    // The sky lights up, and the water under it a little.
    g.globalAlpha = 0.16 * left + 0.55 * flash;
    var gr = s.r * 1.7;
    g.drawImage(light, s.x - gr, s.y - gr, gr * 2, gr * 2);
    g.globalAlpha = 0.1 * left + 0.3 * flash;
    g.drawImage(light, s.x - s.r * 0.6, WATER - 14, s.r * 1.2, 96);
    s.rings.forEach(function (ring, i) {
      var fading = left < 0.45;
      function path(from, fromDrop) {
        g.beginPath();
        ring.forEach(function (d) {
          if (fading && Math.random() < 0.45) return;      // they crackle out
          g.moveTo(s.x + d[0] * from, s.y + d[1] * from + fromDrop);
          g.lineTo(s.x + d[0] * out + 0.01, s.y + d[1] * out + drop);
        });
        g.stroke();
      }
      g.strokeStyle = s.colors[i];
      g.globalAlpha = 0.85 * Math.pow(left, 0.6); g.lineWidth = 1.5; path(tail, tailDrop);
      g.globalAlpha = Math.pow(left, 0.5); g.lineWidth = 2.6; path(out, drop);
    });
  }

  function step(at) {
    frame = requestAnimationFrame(step);
    var gap = last ? at - last : 34;
    if (skip && gap < 30) return;                          // a TV that can't keep up draws every other frame instead
    last = at;
    slow = slow * 0.95 + (gap > 28 ? 0.05 : 0);
    if (!skip && slow > 0.4) skip = true;
    fireworks.fps = Math.round(fireworks.fps * 0.95 + 1000 / gap * 0.05);
    now += Math.min(gap, 60) / 1000;                       // its own clock: it stops with the picture and goes on from there
    var finale = Date.now() < finaleUntil;
    if (now > next) {
      launch(0, finale);
      if (Math.random() < (finale ? 0.5 : 0.25)) launch(-rnd(0.15, 0.4));
      next = now + (finale ? rnd(0.3, 0.7) : rnd(0.6, 1.3));
    }
    g.globalAlpha = 1;
    g.clearRect(0, 0, W, H);
    shells = shells.filter(function (s) { return now - s.born < RISE + s.life; });
    shells.forEach(function (s) { if (now > s.born) draw(s); });
  }

  var fireworks = WT.fireworks = { fps: 60, glow: glow };
  /** The canvas to draw on, or null to stop. Safe to call again with the same one. */
  fireworks.on = function (el) {
    if (el === canvas) return;
    canvas = el;
    cancelAnimationFrame(frame);
    if (!el) return;
    el.width = W; el.height = H;
    g = el.getContext('2d');
    last = 0; slow = 0; skip = false;
    if (!shells.length) { launch(RISE + 0.35, true); launch(RISE + 0.9); launch(0.3); next = now + 0.7; }   // never an empty sky
    frame = requestAnimationFrame(step);
  };
  /** A busy minute, for midnight. */
  fireworks.finale = function () { finaleUntil = Date.now() + 60000; next = 0; };
})();
