/* The Weather tab's picture: the view
 * west from Berkeley, with the Campanile in front, the Golden Gate behind it and the city on the left. It is not a loop: the sun and
 * moon, the light, clouds, fog, rain, snow and lightning are drawn from the forecast for whichever hour is on screen,
 * and moving to another hour runs the sky there. The Campanile's clock tells that hour.
 *
 * One WebGL canvas, two passes: the sky and its clouds small (they are soft anyway), then everything else at screen
 * size with the land from a texture painted once. It draws only while it is on screen, about 30 times a second, and
 * drops its resolution if the TV can't keep up. Without WebGL the page's own gradient shows instead.
 *
 *   WT.bay.mount(el)          puts the picture in `el`
 *   WT.bay.go(view, ms)       runs to a view: { t, rise, set, cloud, rain, snow, fog, storm, wind } (t, rise, set in ms)
 */
(function () {
  var W = 1920, H = 1080, HORIZON = 438;
  var bay = { fps: 0, scale: 1 };
  WT.bay = bay;

  // ---------------------------------------------------------------- shaders

  var VERT = 'attribute vec2 p; void main(){ gl_Position = vec4(p, 0., 1.); }';

  // Sky and clouds, from the zenith (top) to the horizon (bottom). Alpha is how much cloud is in the way.
  var SKY = [
    'precision highp float;',
    'uniform vec2 res; uniform float time, cloud, wind, storm; uniform vec2 sun; uniform vec3 top, mid, low, lit, dark, glow; uniform float glowAmt;',
    'uniform sampler2D noise;',
    'void main(){',
    '  vec2 uv = gl_FragCoord.xy / res; vec2 px = vec2(uv.x * 1920., (1. - uv.y) * 438.);',
    '  float h = uv.y;',
    '  vec3 c = mix(low, mid, smoothstep(0., .42, h)); c = mix(c, top, smoothstep(.3, 1., h));',
    // The sun's glow, in soft steps like a printed poster.
    '  float d = length((px - sun) * vec2(1., 1.15));',
    '  float r = d / 95.; float ring = floor(r) + smoothstep(.0, .16, fract(r));',
    '  float g = exp(-ring * .36) * .62 + exp(-d / 420.) * .3;',
    '  c += glow * g * glowAmt;',
    // Clouds lie on a flat ceiling, so they bunch up toward the horizon.
    '  float z = 1. / (h * .9 + .16);',
    '  vec2 q = vec2((px.x - 960.) / 1920. * z * .78, z * .30);',
    '  float drift = time * (.0022 + wind * .00022);',
    '  vec2 a = q + vec2(drift, drift * .12), b = q * 2.7 + vec2(drift * 1.5, -drift * .2);',
    '  float n = texture2D(noise, a).r * .68 + texture2D(noise, b).g * .32;',
    '  float edge = mix(.80, .20, cloud);',
    '  float m = smoothstep(edge, edge + mix(.13, .34, cloud), n) * smoothstep(.0, .07, cloud);',
    '  vec2 toSun = normalize(vec2(sun.x - px.x, px.y - sun.y) + .001) * vec2(.022, .03);',
    '  float n2 = texture2D(noise, a + toSun).r * .68 + texture2D(noise, b + toSun * 2.).g * .32;',
    '  float shade = clamp(.52 + (n2 - n) * 4.2 + (n - edge) * .75, 0., 1.);',
    '  vec3 cc = mix(lit, dark, shade);',
    '  cc += glow * exp(-d / 260.) * glowAmt * .55 * (1. - cloud * .7);',
    '  cc = mix(cc, low, smoothstep(.22, 0., h) * .55);',
    '  gl_FragColor = vec4(mix(c, cc, m * .96), m);',
    '}'
  ].join('\n');

  var SCENE = [
    'precision highp float;',
    'uniform float scale, time, night, rain, snow, fog, wind, flash, dry; uniform vec2 sun, moon, clock; uniform float sunUp, moonUp, phase, bolt;',
    'uniform vec3 far, bridge, near, fogc, low, glow, sunc; uniform sampler2D sky, land, lights, noise;',
    'float hash(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }',
    'float seg(vec2 p, vec2 b){ float h = clamp(dot(p, b) / dot(b, b), 0., 1.); return length(p - b * h); }',
    'float fall(vec2 px, float cell, float speed, float slant, float len, float thick, float amt){',
    '  px.x += px.y * slant; vec2 g = vec2(cell, cell * 5.); float col = floor(px.x / g.x);',
    '  px.y -= time * speed * (.85 + .3 * hash(vec2(col, 7.))) + hash(vec2(col, 3.)) * 900.;',
    '  float row = floor(px.y / g.y); float r = hash(vec2(col, row)); if (r > amt) return 0.;',
    '  vec2 f = vec2(fract(px.x / g.x) - .15 - .7 * hash(vec2(row, col)), fract(px.y / g.y));',
    '  float y = f.y / len; return smoothstep(thick / cell, 0., abs(f.x)) * step(y, 1.) * y * (.45 + .55 * fract(r * 57.));',
    '}',
    'float flakes(vec2 px, float cell, float speed, float size, float amt){',
    '  px.x += sin(time * .6 + px.y * .006) * 22. - time * wind * 3.; px.y -= time * speed; vec2 id = floor(px / cell); float r = hash(id); if (r > amt) return 0.;',
    '  vec2 f = (fract(px / cell) - .2 - .6 * vec2(fract(r * 91.), fract(r * 37.))) * cell; return smoothstep(size, size * .25, length(f));',
    '}',
    'float boat(vec2 p, float s){ p /= s; float hull = step(abs(p.x), 9. - p.y * 1.2) * step(0., p.y) * step(p.y, 3.);',
    '  float sail = step(0., p.x - .6) * step(p.x, 8. + p.y * .38) * step(-22., p.y) * step(p.y, -1.5) + step(p.x, -.6) * step(-6.5 - p.y * .38, p.x) * step(-17., p.y) * step(p.y, -1.5); return max(hull, min(sail, 1.)); }',
    'void main(){',
    '  vec2 px = vec2(gl_FragCoord.x / scale, 1080. - gl_FragCoord.y / scale);',
    '  vec3 c = near; float H = 438.;',
    '  if (px.y < 620.) {',
    '  if (px.y < H) {',
    '    vec4 s = texture2D(sky, vec2(px.x / 1920., 1. - px.y / H)); c = s.rgb; float open = 1. - s.a;',
    // stars
    '    if (night > .02) { vec2 g = floor(px / 26.); float r = hash(g); if (r > .72) { vec2 f = fract(px / 26.) - .15 - .7 * vec2(hash(g + 3.), hash(g + 9.));',
    '      float tw = .65 + .35 * sin(time * (1. + r * 3.) + r * 90.); c += vec3(.9, .94, 1.) * smoothstep(.075 * (r - .5) * 2., 0., length(f)) * tw * night * open * open * smoothstep(H, 200., px.y) * (.35 + (r - .72) * 2.6); } }',
    // moon, lit for its real phase
    '    if (moonUp > .01) { vec2 q = (px - moon) / 46.; float d = length(q); if (d < 1.02) { float zz = sqrt(max(0., 1. - d * d)); float a = phase * 6.28318;',
    '        float l = smoothstep(-.08, .22, dot(vec3(q.x, q.y, zz), vec3(sin(a), 0., -cos(a)))); float crater = texture2D(noise, q * .16 + .3).r;',
    '        vec3 mc = mix(vec3(.80, .82, .93), vec3(1., .98, .92), smoothstep(.35, .6, crater)); c = mix(c, mix(c * 1.12, mc, l), smoothstep(1.02, .97, d) * moonUp * (1. - smoothstep(.1, .8, s.a))); }',
    '      c += vec3(.55, .6, .85) * exp(-max(0., d - 1.) * 1.3) * .22 * moonUp * (.12 + .88 * open) * step(1., d); }',
    // sun
    '    if (sunUp > .01) { float d = length(px - sun); c = mix(c, sunc, smoothstep(47., 45., d) * sunUp * clamp(1.15 - s.a, .0, 1.)); }',
    '    c += vec3(.8, .84, 1.) * flash * (.35 + .5 * s.a);',
    '    if (bolt > 0.) { float x = bolt + (texture2D(noise, vec2(px.y * .0011, bolt)).r - .5) * 260. + (texture2D(noise, vec2(px.y * .006, bolt)).g - .5) * 60.; float d = abs(px.x - x); c += vec3(.9, .92, 1.) * (smoothstep(4., 0., d) * 1.5 + exp(-d / 26.) * .5) * flash; }',
    '  } else {',
    // the bay: the sky upside down, broken up by chop
    '    float dp = px.y - H, k = 1. / (dp * .02 + .35);',
    '    float w1 = texture2D(noise, vec2(px.x * .0011 * k + time * .008, dp * .011 - time * .012)).r - .5, w2 = texture2D(noise, vec2(px.x * .004 * k - time * .012, dp * .05 + time * .02)).g - .5;',
    '    vec2 m = vec2(px.x + (w1 * 90. + w2 * 40.) * (.25 + dp * .012), H - dp * 1.5 - 6. + (w1 + w2) * dp * 1.2);',
    '    c = texture2D(sky, vec2(m.x / 1920., 1. - clamp(m.y, 0., H - 2.) / H)).rgb * vec3(.70, .78, .84) * (1. - dp * .0012);',
    '    float sp = smoothstep(.50, .66, w2 + .5 + w1 * .25);',
    '    float lane = exp(-abs(px.x - sun.x) / (26. + dp * .8)); c += sunc * lane * (sp * .95 + .12) * sunUp * dry;',
    '    lane = exp(-abs(px.x - moon.x) / (20. + dp * .7)); c += vec3(.75, .8, .98) * lane * (sp * .6 + .05) * moonUp * dry;',
    '    c += vec3(1.) * sp * .05 * (1. - night);',
    '  }',
    '  vec4 L = texture2D(land, px / vec2(1920., 1080.)); vec3 li = texture2D(lights, px / vec2(1920., 1080.)).rgb;',
    '  float haze = smoothstep(210., H, px.y);',
    '  c = mix(c, mix(far, low, haze * .42), L.r); c += li * night * (1. - L.b) * (.8 + .2 * sin(time * 2. + px.x)) * (1. - fog * .75);',
    // reflections of the lights on the water
    '  if (px.y > H && px.y < H + 90. && night > .02) { float dp = px.y - H; vec3 rl = texture2D(lights, vec2(px.x + (texture2D(noise, vec2(px.x * .01, dp * .06 - time * .03)).g - .5) * 26., H - 5. - dp * .28) / vec2(1920., 1080.)).rgb; c += rl * night * .5 * (1. - dp / 90.); }',
    // fog pours through the Gate: some behind the bridge, some in front
    '  float fx = time * (.004 + wind * .0004); float fn = texture2D(noise, vec2(px.x * .00042 - fx, px.y * .0011 + fx * .15)).r * .62 + texture2D(noise, vec2(px.x * .0012 - fx * 1.7, px.y * .0028)).g * .38;',
    '  float crest = mix(H + 26., 196., fog) + (fn - .5) * mix(60., 330., fog); float bank = smoothstep(crest - 8., crest + mix(40., 150., fog), px.y) * smoothstep(H + 210., H + 20., px.y);',
    '  float f1 = bank * smoothstep(.0, .12, fog) * mix(.55, .92, fog); c = mix(c, fogc * (.93 + .16 * fn), f1 * .8);',
    '  c = mix(c, bridge * (1. - .25 * smoothstep(300., H, px.y)), L.g * (1. - L.r * .0));',
    // traffic on the deck
    '  if (px.x > 1010. && px.x < 1640. && abs(px.y - 392.) < 4.) { float lane = step(392., px.y); float dir = lane * 2. - 1.; float u = (px.x + dir * time * 34.) / 21.; float r = hash(vec2(floor(u), lane)); float on = step(r, .5) * smoothstep(.16, .04, abs(fract(u) - .5)) * smoothstep(3., 1., abs(abs(px.y - 392.) - 2.)); c += mix(vec3(1., .93, .75), vec3(1., .22, .14), lane) * on * night * 1.1; }',
    // boats when it's a day for it
    '  if (dry * (1. - night) > .4 && px.y > 440. && px.y < 520.) { float x1 = mod(time * (3. + wind * .35) + 300., 2300.) - 200., x2 = 2050. - mod(time * (2. + wind * .25) + 1250., 2300.); float b = boat(px - vec2(x1, 484. + sin(time * 1.1)), 1.15) + boat(px - vec2(x2, 463. + sin(time * .9)), .75); c = mix(c, mix(vec3(1.), low, .15), min(b, 1.) * dry * (1. - fog * .8)); }',
    '  float f2 = smoothstep(crest + 24., crest + 150., px.y + (fn - .5) * 90.) * smoothstep(H + 190., H + 10., px.y) * smoothstep(.0, .12, fog) * mix(.6, .9, fog); c = mix(c, fogc * (.97 + .14 * fn), f2);',
    '  c = mix(c, near, L.b); c += li * night * L.b;',
    // the Campanile's clock
    '  vec2 q = px - vec2(1720., 283.); float d = length(q); if (d < 21.) { vec3 face = mix(mix(vec3(.96, .94, .86), near, .22), vec3(1., .87, .56), night); face = mix(face, near * .5, smoothstep(17.6, 18.4, d));',
    '    float hand = min(seg(q, vec2(sin(clock.x), -cos(clock.x)) * 9.) - .7, seg(q, vec2(sin(clock.y), -cos(clock.y)) * 14.5)); face = mix(face, vec3(.08, .07, .1), smoothstep(1.9, .9, hand)); c = mix(c, face, smoothstep(21., 20., d)); }',
    '  }',
    '  c += vec3(.5, .55, .7) * flash * .12;',
    '  if (rain > .01) { float s = .10 + wind * .008; float a = .25 + rain * .6; float r = fall(px, 17., 1500., s, .55, .9, a * .8) * .4 + fall(px + 300., 31., 2000., s, .62, 1.4, a * .75) * .55 + fall(px + 700., 67., 2700., s, .7, 2.1, a * .6) * .5; c = mix(c, c * .93 + low * .06, rain * .6); c += vec3(.74, .84, .98) * r * (.32 + .3 * rain) * smoothstep(0., .15, rain); }',
    '  if (snow > .01) { float r = flakes(px, 46., 60., 2.2, .55 * snow) * .6 + flakes(px + 90., 84., 95., 3.8, .55 * snow) * .8 + flakes(px + 400., 170., 150., 7., .5 * snow); c = mix(c, vec3(1.), min(r, 1.) * .9); }',
    '  c += (hash(gl_FragCoord.xy + fract(time)) - .5) / 160.;',
    '  gl_FragColor = vec4(c, 1.);',
    '}'
  ].join('\n');

  // ---------------------------------------------------------------- textures, painted once

  function sheet(w, h) { var c = document.createElement('canvas'); c.width = w; c.height = h; return c; }
  function random(seed) { return function () { seed = (seed * 16807) % 2147483647; return seed / 2147483647; }; }

  /** Seamless cloud noise, two kinds (red and green), so each shader look-up is already a whole cloud field. */
  function noisePixels(n) {
    var out = new Uint8Array(n * n * 4);
    [11, 97].forEach(function (seed, ch) {
      var rnd = random(seed), sum = new Float32Array(n * n), min = 9, max = -9, i;
      for (var cells = 4, amp = 1; cells <= 128; cells *= 2, amp *= 0.52) {
        var g = new Float32Array(cells * cells), step = cells / n;
        for (i = 0; i < g.length; i++) g[i] = rnd();
        for (var y = 0; y < n; y++) {
          var fy = y * step, y0 = Math.floor(fy), ty = fy - y0; ty = ty * ty * (3 - 2 * ty);
          var r0 = y0 * cells, r1 = ((y0 + 1) % cells) * cells;
          for (var x = 0; x < n; x++) {
            var fx = x * step, x0 = Math.floor(fx), x1 = (x0 + 1) % cells, tx = fx - x0; tx = tx * tx * (3 - 2 * tx);
            var a = g[r0 + x0] + (g[r0 + x1] - g[r0 + x0]) * tx, b = g[r1 + x0] + (g[r1 + x1] - g[r1 + x0]) * tx;
            sum[y * n + x] += (a + (b - a) * ty) * amp;
          }
        }
      }
      for (i = 0; i < sum.length; i++) { if (sum[i] < min) min = sum[i]; if (sum[i] > max) max = sum[i]; }
      for (i = 0; i < sum.length; i++) out[i * 4 + ch] = 255 * (sum[i] - min) / (max - min);
    });
    return out;
  }

  /** The land as masks: red far (the city, the headlands, Mt Tam), green the bridge, blue near (campus and trees). */
  function landCanvas() {
    var c = sheet(W, H), g = c.getContext('2d'), rnd = random(5), x;
    g.fillStyle = '#000'; g.fillRect(0, 0, W, H);
    g.globalCompositeOperation = 'lighter';
    g.fillStyle = '#f00';
    // Marin: headlands down to the north tower, Mt Tam behind
    g.fill(new Path2D('M1470 446L1500 418C1530 400 1548 372 1590 356S1650 340 1688 312 1740 262 1772 250 1816 268 1848 290 1900 316 1920 318V446z'));
    // the city: hills, then its towers
    var city = new Path2D('M0 446V404C120 396 220 372 330 380S470 350 560 362 700 392 800 396 930 402 990 398 1050 412 1090 446z');
    [[596, 330, 15], [616, 344, 20], [640, 318, 16], [660, 336, 22], [686, 300, 20], [710, 332, 18], [732, 322, 16], [752, 346, 24], [780, 334, 14], [798, 352, 20], [824, 360, 18], [848, 368, 22], [570, 350, 18], [540, 352, 14], [876, 376, 18]]
      .forEach(function (b) { city.rect(b[0], b[1], b[2], 446 - b[1]); });
    city.moveTo(766, 446); city.lineTo(776, 272); city.lineTo(786, 446);                            // the Pyramid
    city.moveTo(684, 446); city.lineTo(684, 292); city.quadraticCurveTo(696, 262, 708, 292); city.lineTo(708, 446);   // Salesforce
    g.fill(city);
    // the bridge
    g.strokeStyle = g.fillStyle = '#0f0';
    var A = 1180, B = 1480, TOP = 206, DECK = 392;
    [A, B].forEach(function (t) {
      g.fillRect(t - 13, TOP, 8, 246); g.fillRect(t + 5, TOP, 8, 246);
      [TOP + 4, 248, 292, 338, DECK + 14].forEach(function (y, i) { g.fillRect(t - 12, y, 24, i ? 8 : 10); });
      g.fillRect(t - 18, 440, 36, 12);
    });
    g.fillRect(1010, DECK - 3, 630, 9);
    g.lineWidth = 1.4;
    for (x = 1012; x < 1640; x += 14) { g.beginPath(); g.moveTo(x, DECK + 6); g.lineTo(x + 7, DECK + 13); g.lineTo(x + 14, DECK + 6); g.stroke(); }
    function cable(at) { return at < A ? TOP + 4 + (DECK - 8 - TOP) * Math.pow((A - at) / (A - 1010), 1.15) : at > B ? TOP + 4 + (DECK - 8 - TOP) * Math.pow((at - B) / (1640 - B), 1.15) :
      DECK - 14 - (DECK - 18 - TOP) * Math.pow((at - (A + B) / 2) / ((B - A) / 2), 2); }
    g.lineWidth = 4; g.beginPath(); g.moveTo(1010, cable(1010));
    for (x = 1012; x <= 1640; x += 2) g.lineTo(x, cable(x));
    g.stroke();
    g.lineWidth = 1.1;
    for (x = 1022; x < 1636; x += 12) { g.beginPath(); g.moveTo(x, cable(x)); g.lineTo(x, DECK); g.stroke(); }
    // campus: trees, a few roofs, the Campanile
    g.globalCompositeOperation = 'source-over';
    g.fillStyle = '#00f';
    g.beginPath(); g.moveTo(0, H);
    for (x = 0; x <= W; x += 40) g.lineTo(x, 548 - 26 * Math.sin(x / 260) - x * 0.008);
    g.lineTo(W, H); g.fill();
    for (x = -20; x < W + 30; x += 15) {
      var base = 552 - 26 * Math.sin(x / 260) - x * 0.008, r = 14 + rnd() * 22;
      g.beginPath(); g.arc(x, base - rnd() * 14, r, 0, 7); g.fill();
      if (rnd() > 0.86) { g.beginPath(); g.moveTo(x - 13, base); g.lineTo(x, base - 52 - rnd() * 34); g.lineTo(x + 13, base); g.fill(); }
    }
    var T = 1720;
    g.fillRect(T - 31, 252, 62, 340); g.fillRect(T - 36, 312, 72, 6); g.fillRect(T - 37, 246, 74, 7);
    g.fillRect(T - 33, 194, 66, 54); g.fillRect(T - 37, 188, 74, 7);
    g.beginPath(); g.moveTo(T - 29, 189); g.lineTo(T, 108); g.lineTo(T + 29, 189); g.fill();
    g.fillRect(T - 4, 100, 8, 20); g.fillRect(T - 1, 86, 2, 18);
    [-37, 29].forEach(function (dx) { g.fillRect(T + dx, 170, 8, 20); });
    // the belfry's arches are open to the sky
    g.globalCompositeOperation = 'destination-out';
    [-20, 0, 20].forEach(function (dx) { g.fillRect(T + dx - 6, 212, 12, 34); g.beginPath(); g.arc(T + dx, 212, 6, 0, 7); g.fill(); });
    g.globalCompositeOperation = 'destination-over'; g.fillStyle = '#000'; g.fillRect(0, 0, W, H);
    return c;
  }

  /** Lights that come on after dark. */
  function lightsCanvas() {
    var c = sheet(W, H), g = c.getContext('2d'), rnd = random(23), i, x;
    g.fillStyle = '#000'; g.fillRect(0, 0, W, H); g.globalCompositeOperation = 'lighter';
    var warm = ['#ffd38a', '#ffbf6b', '#ffe9c4', '#bcd4ff', '#ffb067'];
    function dot(px, py, s, color, a) { g.globalAlpha = a; g.fillStyle = color; g.fillRect(px - s / 2, py - s / 2, s, s); }
    [[596, 330, 15], [616, 344, 20], [640, 318, 16], [660, 336, 22], [686, 296, 20], [710, 332, 18], [732, 322, 16], [752, 346, 24], [780, 340, 14], [798, 352, 20], [824, 360, 18], [848, 368, 22], [570, 350, 18]].forEach(function (b) {
      for (var y = b[1] + 5; y < 436; y += 6) for (x = b[0] + 3; x < b[0] + b[2] - 1; x += 5) if (rnd() > 0.52) dot(x, y, 2.4, warm[Math.floor(rnd() * 5)], 0.35 + rnd() * 0.6);
    });
    for (i = 0; i < 620; i++) { x = Math.pow(rnd(), 0.8) * 1040; dot(x, 408 + rnd() * 27, 2, warm[Math.floor(rnd() * 5)], 0.25 + rnd() * 0.55); }
    for (i = 0; i < 70; i++) { x = 1640 + rnd() * 280; dot(x, 418 + rnd() * 18, 2, warm[Math.floor(rnd() * 5)], 0.2 + rnd() * 0.5); }
    function glowAt(px, py, r, color, a) {
      var gr = g.createRadialGradient(px, py, 0, px, py, r); gr.addColorStop(0, color); gr.addColorStop(1, 'rgba(0,0,0,0)');
      g.globalAlpha = a; g.fillStyle = gr; g.fillRect(px - r, py - r, r * 2, r * 2);
    }
    // the bridge: lamps along the deck, its towers washed in light, red beacons on top
    for (x = 1022; x < 1640; x += 24) { dot(x, 385, 2.6, '#ffd9a0', 0.9); glowAt(x, 386, 11, '#ff9c4a', 0.28); }
    [1180, 1480].forEach(function (t) { for (var y = 215; y < 385; y += 17) glowAt(t, y, 24, '#c2502c', 0.16 + (y - 215) / 1000); dot(t - 9, 203, 4, '#ff3b2a', 1); dot(t + 9, 203, 4, '#ff3b2a', 1); glowAt(t, 203, 24, '#ff3b2a', 0.5); });
    // campus windows, the belfry
    for (i = 0; i < 90; i++) dot(rnd() * W, 556 + rnd() * 60, 3, warm[Math.floor(rnd() * 3)], 0.25 + rnd() * 0.5);
    [-20, 0, 20].forEach(function (dx) { glowAt(1720 + dx, 232, 20, '#ffb45c', 0.75); });
    glowAt(1720, 283, 60, '#ffb45c', 0.3);
    for (var ty = 330; ty < 540; ty += 34) dot(1720, ty, 5, '#ffd38a', 0.5);
    g.globalAlpha = 1;
    return c;
  }

  // ---------------------------------------------------------------- light

  // Colors by the sun's height: -1 the middle of the night, 0 the horizon, 1 the top of its arc.
  var KEYS = [
    // height, zenith, middle, horizon, cloud lit, cloud shadow, far land, near land, bridge, fog, glow
    [-0.45, '#050a22', '#0e1a44', '#26305f', '#3a4470', '#151c3b', '#0a1130', '#04060f', '#4a2028', '#39456c', '#1a2350'],
    [-0.16, '#0f1744', '#33336f', '#8a4a72', '#6d5486', '#25244f', '#171a42', '#070917', '#5c2630', '#5a5480', '#c04a5a'],
    [0.02, '#2b3f86', '#a5587f', '#ff8f4f', '#ffa878', '#6b4674', '#3a2d58', '#0f0e1f', '#96362c', '#c98d92', '#ff7a35'],
    [0.2, '#2f74bd', '#86b4d6', '#ffd9a0', '#fff0d6', '#8d93ae', '#4b6485', '#152030', '#c5452c', '#e6dcd6', '#ffb45a'],
    [0.6, '#1763b8', '#5aa7e0', '#cfe8f4', '#ffffff', '#a9bccf', '#4d7793', '#14323a', '#d14a2c', '#eef3f6', '#ffe39a']
  ];
  var GREY_DAY = ['#5b6c80', '#8697a8', '#b9c5cf', '#d3dbe2', '#74859a', '#556a7e', '#1c2f3a', '#b04a32', '#d2dae1', '#ffffff'];
  var GREY_NIGHT = ['#141c30', '#2a3854', '#51607f', '#5d6c8a', '#232e47', '#1b2740', '#090e19', '#8a3a34', '#5d6a86', '#27324a'];
  function rgb(hex) { return [1, 3, 5].map(function (i) { return parseInt(hex.slice(i, i + 2), 16) / 255; }); }
  KEYS = KEYS.map(function (k) { return [k[0]].concat(k.slice(1).map(rgb)); });
  GREY_DAY = GREY_DAY.map(rgb); GREY_NIGHT = GREY_NIGHT.map(rgb);
  function mix(a, b, t) { return a + (b - a) * t; }
  function mix3(a, b, t) { return [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)]; }
  function clamp(v) { return Math.max(0, Math.min(1, v)); }
  function ease(a, b, v) { v = clamp((v - a) / (b - a)); return v * v * (3 - 2 * v); }

  function palette(height, grey, dim) {
    var i = 1;
    while (i < KEYS.length - 1 && height > KEYS[i][0]) i++;
    var a = KEYS[i - 1], b = KEYS[i], f = clamp((height - a[0]) / (b[0] - a[0])), day = ease(-0.12, 0.18, height), out = [];
    for (var j = 1; j < a.length; j++) {
      var c = mix3(mix3(a[j], b[j], f), mix3(GREY_NIGHT[j - 1], GREY_DAY[j - 1], day), grey);
      out.push([c[0] * dim, c[1] * dim, c[2] * dim]);
    }
    return out;
  }

  var DAY = 86400000;
  /** Where the sun and moon are: each crosses from the city side and goes down in the Gate. */
  function arc(f) { return [mix(860, 1330, f) - 70 * Math.sin(Math.PI * f * 2) * 0.4, HORIZON + 34 - Math.sin(Math.PI * f) * 300]; }

  // ---------------------------------------------------------------- drawing

  var canvas = null, gl = null, sky = null, scene = null, fbo = null, tex = {}, failed = false;
  var SW = 640, SH = 180;

  function program(frag) {
    var p = gl.createProgram();
    [[gl.VERTEX_SHADER, VERT], [gl.FRAGMENT_SHADER, frag]].forEach(function (s) {
      var sh = gl.createShader(s[0]);
      gl.shaderSource(sh, s[1]); gl.compileShader(sh);
      if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(sh));
      gl.attachShader(p, sh);
    });
    gl.bindAttribLocation(p, 0, 'p');
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    var at = {}, n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS);
    for (var i = 0; i < n; i++) { var name = gl.getActiveUniform(p, i).name; at[name] = gl.getUniformLocation(p, name); }
    return { p: p, at: at };
  }
  function texture(unit, repeat, upload) {
    var t = gl.createTexture();
    gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t);
    upload();
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    var wrap = repeat ? gl.REPEAT : gl.CLAMP_TO_EDGE;
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrap); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
    return t;
  }
  function picture(c) { return function () { gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c); }; }

  function setup() {
    sky = program(SKY); scene = program(SCENE);
    var buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    tex.sky = texture(0, false, function () { gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, SW, SH, 0, gl.RGBA, gl.UNSIGNED_BYTE, null); });
    texture(1, true, function () { gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 256, 256, 0, gl.RGBA, gl.UNSIGNED_BYTE, noisePixels(256)); });
    texture(2, false, picture(landCanvas()));
    texture(3, false, picture(lightsCanvas()));
    fbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex.sky, 0);
  }

  function start() {
    if (canvas || failed) return;
    canvas = sheet(W, H);
    canvas.className = 'wx-bay';
    try {
      gl = canvas.getContext('webgl', { alpha: false, antialias: false, depth: false, stencil: false });
      if (!gl) throw new Error('no WebGL');
      setup();
    } catch (e) { WT.log('bay', e && e.message); failed = true; canvas = gl = null; return; }
    canvas.addEventListener('webglcontextlost', function (e) { e.preventDefault(); gl = null; });
    canvas.addEventListener('webglcontextrestored', function () { gl = canvas.getContext('webgl'); setup(); });
  }

  function set(prog, values) {
    for (var name in values) {
      var v = values[name], at = prog.at[name];
      if (!at) continue;
      if (typeof v === 'number') gl.uniform1f(at, v);
      else if (v.length === 2) gl.uniform2f(at, v[0], v[1]);
      else gl.uniform3f(at, v[0], v[1], v[2]);
    }
  }

  var cur = null, from = null, to = null, runAt = 0, runMs = 1;
  var FIELDS = ['t', 'cloud', 'rain', 'snow', 'fog', 'storm', 'wind'];
  var clockStart = performance.now(), strike = 0, strikeX = 1200;

  function paint(now) {
    var v = cur, time = (now - clockStart) / 1000;
    // How far through the day or the night, and so how high the sun is.
    var len = v.set - v.rise, since = ((v.t - v.rise) % DAY + DAY) % DAY, up = since < len;
    var f = up ? since / len : (since - len) / (DAY - len), height = up ? Math.sin(Math.PI * f) : -Math.sin(Math.PI * f);
    var grey = ease(0.45, 1, v.cloud) * 0.92, wet = Math.max(v.rain, v.storm);
    var c = palette(height, Math.max(grey, v.fog * 0.75), 1 - (0.12 + 0.18 * ease(-0.1, 0.2, height)) * wet - 0.14 * v.storm);
    var night = ease(0.1, -0.2, height), sun = arc(up ? f : height > -0.2 && f > 0.5 ? 0 : 1), moon = arc(up ? 0 : f);
    if (!up) sun[1] += -height * 420;
    var sunUp = ease(-0.16, 0.02, height), moonUp = up ? 0 : ease(0, 0.06, Math.min(f, 1 - f));
    // Lightning: a flicker every few seconds.
    if (v.storm > 0.3 && time > strike + 0.7) { if (Math.random() < 0.012) { strike = time; strikeX = 900 + Math.random() * 900; } }
    var s = time - strike, flash = v.storm > 0.3 && s < 0.6 ? Math.max(0, 1 - s / 0.12) + 0.8 * Math.max(0, 1 - Math.abs(s - 0.24) / 0.1) + Math.max(0, 0.2 - s * 0.3) : 0;
    var hour = v.t / 3600000;

    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.viewport(0, 0, SW, SH);
    gl.useProgram(sky.p);
    gl.uniform1i(sky.at.noise, 1);
    set(sky, { res: [SW, SH], time: time, cloud: v.cloud, wind: v.wind, storm: v.storm, sun: sun, top: c[0], mid: c[1], low: c[2], lit: c[3], dark: c[4],
      glow: c[9], glowAmt: 0.62 * ease(-0.32, 0.03, height) * (1 - 0.85 * grey) * (1 - 0.35 * ease(0.2, 0.7, height)) });
    gl.drawArrays(gl.TRIANGLES, 0, 3);

    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.useProgram(scene.p);
    gl.uniform1i(scene.at.sky, 0); gl.uniform1i(scene.at.noise, 1); gl.uniform1i(scene.at.land, 2); gl.uniform1i(scene.at.lights, 3);
    set(scene, { scale: canvas.width / W, time: time, night: night, rain: v.rain, snow: v.snow, fog: v.fog, wind: v.wind, flash: flash, bolt: flash > 0.02 ? strikeX : 0,
      dry: (1 - clamp(wet * 1.6)) * (1 - 0.7 * grey), sun: sun, moon: moon, sunUp: sunUp * (1 - 0.8 * grey), moonUp: moonUp * (1 - grey), phase: moonPhase(v.t),
      clock: [hour % 12 / 12 * 6.28318, hour % 1 * 6.28318], far: c[5], near: c[6], bridge: c[7], fogc: c[8], low: c[2], glow: c[9],
      sunc: mix3([1, 0.80, 0.50], [1, 0.97, 0.84], ease(0.02, 0.4, height)) });
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
  /** 0 new, 0.5 full. */
  function moonPhase(t) { var p = (t - Date.UTC(2000, 0, 6, 18, 14)) / (29.530588 * DAY); return p - Math.floor(p); }

  // ---------------------------------------------------------------- running

  var frame = 0, last = 0, slow = [];
  function visible() { return canvas && canvas.isConnected && !document.hidden && WT.app && WT.app.tab === 'weather'; }
  function tick(now) {
    frame = 0;
    if (!visible() || !cur) { last = 0; return; }
    frame = requestAnimationFrame(tick);
    if (last && now - last < 30) return;                  // every other frame: 30 a second
    if (last) pace(now - last);
    last = now;
    if (to) {
      var p = clamp((now - runAt) / runMs), q = to.linear ? p : 1 - Math.pow(1 - p, 3);
      FIELDS.forEach(function (k) { cur[k] = mix(from[k], to[k], q); });
      if (p === 1) to = null;
    }
    if (gl) paint(now);
  }
  /** Falls back to a smaller picture when frames keep coming late. */
  function pace(ms) {
    if (ms > 400) return;                                 // away or busy, not slow
    slow.push(ms);
    if (slow.length < 45) return;
    var avg = slow.reduce(function (a, b) { return a + b; }) / slow.length;
    slow = [];
    bay.fps = Math.round(1000 / avg);
    if (avg > 46 && bay.scale > 0.5 && gl) {
      bay.scale = bay.scale > 0.7 ? 0.667 : 0.5;
      canvas.width = Math.round(W * bay.scale); canvas.height = Math.round(H * bay.scale);
      WT.log('bay', 'scale ' + bay.scale + ' at ' + bay.fps + ' fps');
    }
  }
  function wake() { if (!frame && visible() && cur) { last = 0; slow = []; frame = requestAnimationFrame(tick); } }

  bay.mount = function (el) {
    start();
    if (canvas && el && canvas.parentNode !== el) el.appendChild(canvas);
    wake();
  };
  bay.go = function (view, ms) {
    var next = {};
    for (var k in view) next[k] = view[k];
    if (!cur) { cur = next; to = null; }
    else {
      from = {}; FIELDS.forEach(function (f) { from[f] = cur[f]; });
      cur.rise = view.rise; cur.set = view.set;
      to = next; runAt = performance.now(); runMs = Math.max(1, ms || 0);
    }
    wake();
  };
  /** Starts from here without a run (the tab opens a few hours back and the sky catches up). */
  bay.from = function (view) { cur = null; bay.go(view); };
  document.addEventListener('visibilitychange', wake);
})();
