/* Dog mode: calm sound and something slow to look at for the dogs while everyone is out, in place of the YouTube
 * "music for dogs" videos. Version 2 (2026-12-30) follows the research doc Alex approved:
 *
 *  - Street cover. Buddy barks at street sounds, and voices, barks and car doors sit around 250 Hz-4 kHz. Under every
 *    style runs a bed of slow ocean surf (pink noise, swelling every 8-13 s) that fills that band; "Ocean" is the
 *    same surf at full strength. Version 1's bed was brown noise below 420 Hz, which left that band open.
 *  - Variety. Kennel dogs habituate to one kind of music within days (Bowman 2015/2017), so there are six styles, and
 *    every start is a new shuffle of them, 25 minutes each, never opening with the style it opened with last time.
 *  - No sharp sounds. Sudden noises frighten dogs most, so the groove lost its kick and rim clicks and every note
 *    starts softly.
 *  - A familiar voice. An owner's recorded voice calmed dogs where a stranger's audiobook didn't (Shin & Shin 2016;
 *    Kinnaird & Wells 2022). Recordings live on the website (public/dog/voice.json + mp3s, see public/dog/README.md),
 *    so adding one needs no TV reinstall. One plays every 30-50 min with the music turned down under it.
 *  - Picture: real, slow animal footage (geese, swans, cows, grazing deer, fish; Coverr, free licence) streamed from
 *    the website, or a black screen.
 * Music is generated with Web Audio, so it runs for hours with no ads and nothing else starts playing.
 *
 * The screen (version 3: "I just want it to start playing"): opening the tab starts it and leaving
 * the tab stops it. Along the bottom are the settings; Left/Right pick one, Up/Down change it while it plays. After a
 * few seconds the menu and the settings fade out and only the picture is left; the next key just brings them back.
 */
(function () {
  var dog = { running: false, voiceClips: [] };
  WT.dog = dog;

  var WEB = 'https://tv.example.com';

  dog.SOUNDS = [
    { id: 'mix', name: 'Shuffle' },
    { id: 'ocean', name: 'Ocean' },
    { id: 'piano', name: 'Slow piano' },
    { id: 'guitar', name: 'Soft guitar' },
    { id: 'strings', name: 'Slow strings' },
    { id: 'groove', name: 'Easy groove' },
    { id: 'rain', name: 'Rain' }
  ];
  /** Short, calm clips, each played through once before the next. Served by the website (public/dog/). */
  dog.PICTURES = [
    { id: 'mix', name: 'Shuffle', clips: ['geese', 'swans', 'cows-hills', 'fish', 'grazing', 'lake', 'cows-dusk', 'goose'] },
    { id: 'geese', name: 'Geese', clips: ['geese', 'goose'] },
    { id: 'swans', name: 'Swans', clips: ['swans', 'lake'] },
    { id: 'cows', name: 'Cows', clips: ['cows-hills', 'cows-dusk'] },
    { id: 'antelope', name: 'Antelope', clips: ['grazing'] },
    { id: 'fish', name: 'Fish', clips: ['fish'] },
    { id: 'dark', name: 'Black screen', clips: [] }
  ];
  dog.VOICE = [{ id: 'on', name: 'On' }, { id: 'off', name: 'Off' }];
  dog.HOURS = [{ id: 2, name: '2 hours' }, { id: 4, name: '4 hours' }, { id: 8, name: '8 hours' }, { id: 0, name: 'Never' }];

  var MIX_STATIONS = ['ocean', 'piano', 'guitar', 'strings', 'groove', 'rain'];
  var MIX_MINUTES = 25;

  // What's picked. Sound and picture go back to Shuffle each time the tab is opened; the rest is remembered.
  var choice = {};
  function freshChoice() {
    choice = { sound: 'mix', picture: 'mix', voice: WT.storage.get('dog.voice', 'on'), hours: WT.storage.get('dog.hours', 8) };
  }

  function nameOf(list, id) { return (list.filter(function (o) { return o.id === id; })[0] || {}).name || ''; }

  /** Today in Pacific time as YYYY-MM-DD (fixed UTC-8 is close enough for picking the day's order). */
  function pacificDay() { return new Date(Date.now() - 8 * 3600000).toISOString().slice(0, 10); }

  function shuffled(list) {
    var a = list.slice();
    for (var i = a.length - 1; i > 0; i--) { var j = Math.floor(Math.random() * (i + 1)), t = a[i]; a[i] = a[j]; a[j] = t; }
    return a;
  }
  /** The items in a random order that doesn't open with `last`. */
  function shuffledAfter(list, last) {
    var a = shuffled(list);
    if (a.length > 1 && a[0] === last) a.push(a.shift());
    return a;
  }

  // ================================================================ voice recordings

  var voiceLoaded = false;
  /** Reads the list of voice recordings from the website once; calls back when it changed what's known. */
  dog.loadVoice = function (done) {
    if (voiceLoaded) return;
    voiceLoaded = true;
    var xhr = new XMLHttpRequest();
    xhr.open('GET', WEB + '/dog/voice.json?d=' + pacificDay());
    xhr.timeout = 12000;
    xhr.onload = function () {
      try {
        var clips = (JSON.parse(xhr.responseText).clips || []).filter(function (c) { return c && c.file; });
        dog.voiceClips = clips.map(function (c) {
          return { url: /^https?:/.test(c.file) ? c.file : WEB + '/dog/voice/' + c.file, who: c.who || '', title: c.title || '' };
        });
        if (dog.voiceClips.length && done) done();
      } catch (e) { WT.log('dog', 'voice list', e.message); }
    };
    xhr.onerror = xhr.ontimeout = function () { voiceLoaded = false; };
    xhr.send();
  };
  /** "Riley" (or whoever recorded). */
  dog.voiceWho = function () {
    var names = [];
    dog.voiceClips.forEach(function (c) { if (c.who && names.indexOf(c.who) < 0) names.push(c.who); });
    return names.join(' & ');
  };

  // ================================================================ sound

  var ctx = null, master = null, duck = null, room = null, surfGain = null, surf = null, station = null, schedTimer = null;
  var buffers = {};

  function midiHz(m) { return 440 * Math.pow(2, (m - 69) / 12); }
  var MAJOR = [0, 2, 4, 5, 7, 9, 11];
  /** Scale degree (0-based, may run past 7) → semitones above the key's root. */
  function degree(d) { var o = Math.floor(d / 7); return MAJOR[((d % 7) + 7) % 7] + 12 * o; }
  function chordTones(root, d) { return [root + degree(d), root + degree(d + 2), root + degree(d + 4)]; }
  function pick(list) { return list[Math.floor(Math.random() * list.length)]; }
  var KEYS = [60, 65, 67, 62, 58, 63];   // C, F, G, D, B♭, E♭ (middle-octave roots)

  /** One soft note. Attacks are never shorter than 20 ms, so nothing clicks or snaps. */
  function tone(dest, freq, t, dur, vol, type, attack) {
    var o = ctx.createOscillator();
    o.type = type || 'triangle';
    o.frequency.setValueAtTime(freq, t);
    var g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(vol, t + Math.max(attack || 0, 0.02));
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g); g.connect(dest);
    o.start(t); o.stop(t + dur + 0.05);
  }

  /** kind: 'white', 'pink' or 'brown'. Stereo, with the ends crossfaded so it loops without a click. */
  function noiseBuffer(seconds, kind) {
    var key = kind + seconds;
    if (buffers[key]) return buffers[key];
    var rate = ctx.sampleRate, len = Math.floor(rate * seconds);
    var buf = ctx.createBuffer(2, len, rate);
    for (var ch = 0; ch < 2; ch++) {
      var data = buf.getChannelData(ch), last = 0, b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
      for (var i = 0; i < len; i++) {
        var white = Math.random() * 2 - 1;
        if (kind === 'brown') { last = (last + 0.02 * white) / 1.02; data[i] = last * 3.5; }
        else if (kind === 'pink') {   // Paul Kellet's filter
          b0 = 0.99886 * b0 + white * 0.0555179; b1 = 0.99332 * b1 + white * 0.0750759; b2 = 0.969 * b2 + white * 0.153852;
          b3 = 0.8665 * b3 + white * 0.3104856; b4 = 0.55 * b4 + white * 0.5329522; b5 = -0.7616 * b5 - white * 0.016898;
          data[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.11; b6 = white * 0.115926;
        } else data[i] = white;
      }
      var fade = Math.floor(rate * 0.25);
      for (var j = 0; j < fade; j++) {
        var a = j / fade;
        data[j] = data[j] * a + data[len - fade + j] * (1 - a);
      }
    }
    buffers[key] = buf;
    return buf;
  }

  function loop(buffer, dest) {
    var src = ctx.createBufferSource();
    src.buffer = buffer; src.loop = true;
    src.loopEnd = buffer.duration - 0.25;
    src.connect(dest); src.start(ctx.currentTime, Math.random() * buffer.duration * 0.8);
    return src;
  }

  function filter(type, freq, q) {
    var f = ctx.createBiquadFilter(); f.type = type; f.frequency.value = freq;
    if (q != null) f.Q.value = q;
    return f;
  }

  function reverbImpulse(seconds) {
    var rate = ctx.sampleRate, len = Math.floor(rate * seconds), buf = ctx.createBuffer(2, len, rate);
    for (var ch = 0; ch < 2; ch++) {
      var data = buf.getChannelData(ch);
      for (var i = 0; i < len; i++) data[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 3);
    }
    return buf;
  }

  /** A station's bus: dry to the master, plus a send into the shared room reverb. */
  function bus(send) {
    var g = ctx.createGain();
    g.gain.value = 0.0001;
    g.connect(master);
    var s = ctx.createGain(); s.gain.value = send; g.connect(s); s.connect(room);
    return g;
  }

  // ---------------------------------------------------------------- street cover: ocean surf

  /** Three layers: a pink-noise swell whose brightness rises with each wave (the 250 Hz-4 kHz cover), a softer
   *  hiss of foam that peaks just after it, and a steady low rumble. Waves never drop below about half strength,
   *  so the cover has no gaps. */
  function makeSurf(dest) {
    var s = { next: ctx.currentTime + 0.5 };
    var swell = ctx.createGain(); swell.gain.value = 0.5;
    var lp = filter('lowpass', 1000, 0.4), hp = filter('highpass', 90);
    loop(noiseBuffer(17, 'pink'), hp); hp.connect(lp); lp.connect(swell); swell.connect(dest);
    var foam = ctx.createGain(); foam.gain.value = 0.05;
    var bp = filter('bandpass', 2600, 0.6);
    loop(noiseBuffer(11, 'white'), bp); bp.connect(foam);
    var foamLevel = ctx.createGain(); foamLevel.gain.value = 0.16; foam.connect(foamLevel); foamLevel.connect(dest);
    var rumble = ctx.createGain(); rumble.gain.value = 0.55;
    var rlp = filter('lowpass', 220);
    loop(noiseBuffer(19, 'brown'), rlp); rlp.connect(rumble); rumble.connect(dest);
    s.tick = function (t) {
      var period = 8 + Math.random() * 5, rise = period * (0.35 + Math.random() * 0.15);
      var peak = 0.85 + Math.random() * 0.3, floor = 0.45 + Math.random() * 0.1;
      swell.gain.setValueAtTime(floor, t);
      swell.gain.linearRampToValueAtTime(peak, t + rise);
      swell.gain.exponentialRampToValueAtTime(floor, t + period);
      lp.frequency.setValueAtTime(900, t);
      lp.frequency.exponentialRampToValueAtTime(2600 + Math.random() * 1400, t + rise);
      lp.frequency.exponentialRampToValueAtTime(900, t + period);
      foam.gain.setValueAtTime(0.05, t + rise * 0.8);
      foam.gain.linearRampToValueAtTime(0.6 + Math.random() * 0.4, t + rise + 0.7);
      foam.gain.exponentialRampToValueAtTime(0.05, t + rise + 3.5);
      s.next = t + period;
    };
    return s;
  }

  // ---------------------------------------------------------------- stations

  /** Slow piano, 56 bpm: a bass note and soft chord each bar, a sparse wandering melody on top. */
  function pianoStation() {
    var st = { id: 'piano', step: 60 / 56, surf: 0.35, level: 1.6, out: bus(0.45), n: 0 };
    var lp = filter('lowpass', 2400); lp.connect(st.out);
    var progressions = [[0, 5, 3, 4], [0, 3, 5, 4], [0, 4, 5, 3], [5, 3, 0, 4]];
    var prog = pick(progressions), key = pick(KEYS), melody = 9;
    st.tick = function (t) {
      var beat = st.n % 4, bar = Math.floor(st.n / 4);
      if (beat === 0 && bar % 16 === 0 && bar) { key = pick(KEYS); prog = pick(progressions); }   // new key every ~70 s
      var chord = chordTones(key, prog[bar % 4]);
      if (beat === 0) {
        tone(lp, midiHz(chord[0] - 24), t, 4.5, 0.24, 'triangle');
        if (Math.random() < 0.6) chord.forEach(function (m, i) { tone(lp, midiHz(m - 12), t + i * 0.09, 3.6, 0.08, 'triangle'); });
      }
      if (Math.random() < (beat === 0 ? 0.85 : 0.5)) {
        // Random walk on the scale, pulled toward the chord's tones.
        melody += pick([-2, -1, -1, 0, 1, 1, 2]);
        melody = Math.max(7, Math.min(16, melody));
        var m = key + degree(melody);
        if (beat === 0 && chord.indexOf(m - 12) < 0 && chord.indexOf(m - 24) < 0 && chord.indexOf(m) < 0) m = chord[1] + 12;
        tone(lp, midiHz(m), t + (Math.random() < 0.2 ? st.step / 2 : 0), 2.8, 0.13, 'triangle', 0.03);
        tone(lp, midiHz(m + 12), t, 1.2, 0.025, 'sine', 0.03);
      }
      st.n++;
    };
    return st;
  }

  /** A plucked string (Karplus-Strong), worked out once per note. The pluck is pre-softened so it doesn't snap. */
  function pluck(m) {
    var key = 'pluck' + m;
    if (buffers[key]) return buffers[key];
    var rate = ctx.sampleRate, len = Math.floor(rate * 3), period = Math.round(rate / midiHz(m));
    var buf = ctx.createBuffer(1, len, rate), y = buf.getChannelData(0);
    var prev = 0;
    for (var i = 0; i < period; i++) { prev = prev * 0.6 + (Math.random() * 2 - 1) * 0.4; y[i] = prev; }
    for (i = period; i < len; i++) y[i] = 0.4985 * (y[i - period] + y[i - period - 1 >= 0 ? i - period - 1 : 0]);
    var ramp = Math.floor(rate * 0.012);
    for (i = 0; i < ramp; i++) y[i] *= i / ramp;
    buffers[key] = buf;
    return buf;
  }

  /** Soft guitar, 66 bpm fingerpicking in eighths: alternating bass, chord tones rolling up and down. */
  function guitarStation() {
    var st = { id: 'guitar', step: 60 / 66 / 2, surf: 0.35, level: 0.92, out: bus(0.35), n: 0 };
    var lp = filter('lowpass', 2200); lp.connect(st.out);
    var progs = [[0, 4, 5, 3], [0, 5, 3, 4], [5, 3, 0, 4], [0, 3, 0, 4]];
    var prog = pick(progs), key = pick(KEYS);
    function play(m, t, vol) {
      var s = ctx.createBufferSource(); s.buffer = pluck(m);
      var g = ctx.createGain(); g.gain.value = vol;
      s.connect(g); g.connect(lp); s.start(t);
    }
    st.tick = function (t) {
      var pos = st.n % 8, bar = Math.floor(st.n / 8);
      if (pos === 0 && bar % 16 === 0 && bar) { key = pick(KEYS); prog = pick(progs); }
      var c = chordTones(key - 12, prog[bar % 4]);
      var swing = pos % 2 ? 0.03 : 0;
      if (pos === 0) play(c[0] - 12, t, 0.5);
      else if (pos === 4) play(c[2] - 12, t, 0.42);
      var upper = [null, c[1], c[2], c[0] + 12, null, c[1] + 12, c[2], c[1]][pos];
      if (upper != null && Math.random() < 0.9) play(upper, t + swing, 0.24);
      st.n++;
    };
    return st;
  }

  /** Slow strings, 50 bpm: long swelling chords with a cello line under them and an occasional held top note. */
  function stringsStation() {
    var st = { id: 'strings', step: 60 / 50, surf: 0.35, level: 1.45, out: bus(0.6), n: 0 };
    var lp = filter('lowpass', 1300, 0.5); lp.connect(st.out);
    var progs = [[0, 5, 3, 4], [0, 3, 4, 0], [5, 3, 0, 4], [0, 4, 5, 3]];
    var prog = pick(progs), key = pick(KEYS);
    function voice(m, t, dur, vol) {
      [-7, 7].forEach(function (cents) {
        var o = ctx.createOscillator(); o.type = 'sawtooth';
        o.frequency.setValueAtTime(midiHz(m), t); o.detune.setValueAtTime(cents, t);
        var g = ctx.createGain();
        g.gain.setValueAtTime(0.0001, t);
        g.gain.linearRampToValueAtTime(vol, t + 2.5);
        g.gain.setValueAtTime(vol, t + dur - 3);
        g.gain.linearRampToValueAtTime(0.0001, t + dur);
        o.connect(g); g.connect(lp); o.start(t); o.stop(t + dur + 0.1);
      });
    }
    st.tick = function (t) {
      var beat = st.n % 8, chordN = Math.floor(st.n / 8);
      if (beat === 0) {
        if (chordN % 8 === 0 && chordN) { key = pick(KEYS); prog = pick(progs); }
        var c = chordTones(key, prog[chordN % 4]), dur = st.step * 8 + 2.5;
        voice(c[0] - 24, t, dur, 0.05);
        c.forEach(function (m) { voice(m - 12, t, dur, 0.028); });
        if (Math.random() < 0.6) voice(pick(c), t + st.step * 2, st.step * 6 + 2, 0.02);
      }
      st.n++;
    };
    return st;
  }

  /** Easy groove, 72 bpm: a round bass line and gentle off-beat chords with a dub echo. No drums. */
  function grooveStation() {
    var st = { id: 'groove', step: 60 / 72 / 2, surf: 0.35, level: 3, out: bus(0.2), n: 0 };
    var bassLP = filter('lowpass', 520); bassLP.connect(st.out);
    var skank = filter('bandpass', 1300, 0.7);
    var soft = filter('lowpass', 2000); skank.connect(soft);
    var echo = ctx.createDelay(1); echo.delayTime.value = st.step * 3;
    var fb = ctx.createGain(); fb.gain.value = 0.32;
    soft.connect(st.out); soft.connect(echo); echo.connect(fb); fb.connect(echo);
    var echoOut = ctx.createGain(); echoOut.gain.value = 0.5; echo.connect(echoOut); echoOut.connect(st.out);
    var progs = [[0, 3, 4, 3], [0, 5, 3, 4], [0, 3, 0, 4]];
    var prog = pick(progs), key = pick(KEYS);
    st.tick = function (t) {
      var pos = st.n % 8, bar = Math.floor(st.n / 8);
      if (pos === 0 && bar % 16 === 0 && bar) { key = pick(KEYS); prog = pick(progs); }
      var chord = chordTones(key, prog[bar % 4]);
      var root = chord[0] - 24;
      if (pos === 0) tone(bassLP, midiHz(root), t, 0.55, 0.2, 'sine', 0.03);
      if (pos === 3) tone(bassLP, midiHz(root + 7), t, 0.3, 0.14, 'sine', 0.03);
      if (pos === 4) tone(bassLP, midiHz(root), t, 0.45, 0.18, 'sine', 0.03);
      if (pos === 6) tone(bassLP, midiHz(chord[1] - 24 + (Math.random() < 0.5 ? 0 : 12)), t, 0.3, 0.13, 'sine', 0.03);
      if (pos === 2 || pos === 6) chord.forEach(function (m) { tone(skank, midiHz(m), t, 0.28, 0.08, 'sawtooth', 0.03); });
      st.n++;
    };
    return st;
  }

  /** Rain: a hiss of rain that swells and eases, and a slow soft pad every few seconds. */
  function rainStation() {
    var st = { id: 'rain', step: 1, surf: 0.3, level: 3, out: bus(0.6), n: 0 };
    var hp = filter('highpass', 500), lp = filter('lowpass', 5000);
    var rainGain = ctx.createGain(); rainGain.gain.value = 0.05;
    st.src = loop(noiseBuffer(9, 'white'), hp); hp.connect(lp); lp.connect(rainGain); rainGain.connect(st.out);
    var key = pick(KEYS), next = 2;
    st.tick = function (t) {
      rainGain.gain.setTargetAtTime(0.035 + 0.03 * Math.random(), t, 8);
      if (st.n >= next) {
        if (Math.random() < 0.3) key = pick(KEYS);
        chordTones(key, pick([0, 3, 5, 4])).forEach(function (m, i) {
          tone(st.out, midiHz(m - 12), t + i * 0.4, 9, 0.022, 'sine', 3);
          tone(st.out, midiHz(m - 12) * 1.003, t + i * 0.4, 9, 0.012, 'sine', 3);
        });
        next = st.n + 8 + Math.floor(Math.random() * 10);
      }
      st.n++;
    };
    return st;
  }

  /** Ocean: the surf at full strength, with a very quiet low pad now and then. */
  function oceanStation() {
    var st = { id: 'ocean', step: 1, surf: 1, level: 1, out: bus(0.5), n: 0 };
    var key = pick(KEYS), next = 6;
    st.tick = function (t) {
      if (st.n >= next) {
        if (Math.random() < 0.4) key = pick(KEYS);
        chordTones(key, pick([0, 5, 3])).forEach(function (m, i) {
          tone(st.out, midiHz(m - 12), t + i * 0.6, 12, 0.014, 'sine', 4);
        });
        next = st.n + 20 + Math.floor(Math.random() * 20);
      }
      st.n++;
    };
    return st;
  }

  var MAKERS = { piano: pianoStation, guitar: guitarStation, strings: stringsStation, groove: grooveStation, rain: rainStation, ocean: oceanStation };

  /** Crossfades to a style: slowly when the shuffle moves on, quickly when it was picked with the remote. */
  function switchTo(id, quick) {
    if (station && station.id === id) return;
    var now = ctx.currentTime, old = station;
    if (old) {
      old.out.gain.setTargetAtTime(0.0001, now, quick ? 0.4 : 2);
      setTimeout(function () {
        try { old.out.disconnect(); if (old.src) old.src.stop(); } catch (e) { /* already gone */ }
      }, 12000);
    }
    station = MAKERS[id]();
    // Levels even the styles out to within a couple of dB (measured in LUFS).
    station.out.gain.setTargetAtTime(station.level, now + (old && !quick ? 1.5 : 0), quick ? 0.5 : old ? 2 : 0.3);
    surfGain.gain.setTargetAtTime(station.surf * SURF_LEVEL, now, quick ? 1 : old ? 3 : 0.3);
    station.next = now + 0.2;
    session.stationName = nameOf(dog.SOUNDS, id);
    drawStatus();
  }
  var SURF_LEVEL = 0.9;

  function schedule() {
    if (!ctx || !station) return;
    var horizon = ctx.currentTime + 0.6;
    // After the app was hidden the clock jumps ahead: skip the missed steps instead of playing them all at once.
    if (station.next < ctx.currentTime - 1) station.next = ctx.currentTime + 0.05;
    while (station.next < horizon) { station.tick(station.next); station.next += station.step; }
    if (surf.next < ctx.currentTime - 1) surf.next = ctx.currentTime + 0.05;
    if (surf.next < ctx.currentTime + 1) surf.tick(surf.next);
  }

  function startSound(soundID) {
    var AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) { WT.notice('This TV can\u2019t play generated sound.', true); return false; }
    ctx = new AC();
    buffers = {};
    if (ctx.resume) ctx.resume();
    var comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -18; comp.ratio.value = 3;
    comp.connect(ctx.destination);
    duck = ctx.createGain(); duck.gain.value = 1; duck.connect(comp);
    master = ctx.createGain();
    master.gain.setValueAtTime(0.0001, ctx.currentTime);
    master.gain.setTargetAtTime(0.8, ctx.currentTime, 1.5);   // comes up over about 4 s, no sudden start
    master.connect(duck);
    room = ctx.createConvolver(); room.buffer = reverbImpulse(2.8);
    var wet = ctx.createGain(); wet.gain.value = 0.5; room.connect(wet); wet.connect(master);
    surfGain = ctx.createGain(); surfGain.gain.value = 0.0001; surfGain.connect(master);
    surf = makeSurf(surfGain);
    switchTo(soundID === 'mix' ? nextStyle() : soundID);
    schedTimer = setInterval(schedule, 100);
    schedule();
    return true;
  }

  function stopSound(fadeSeconds) {
    clearInterval(schedTimer); schedTimer = null;
    if (!ctx) return;
    var c = ctx, m = master;
    ctx = null; station = null; surf = null;
    try {
      m.gain.cancelScheduledValues(c.currentTime);
      m.gain.setValueAtTime(m.gain.value, c.currentTime);
      m.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + fadeSeconds);
    } catch (e) { /* closing anyway */ }
    setTimeout(function () { try { c.close(); } catch (e) { /* gone */ } }, fadeSeconds * 1000 + 200);
  }

  // ---------------------------------------------------------------- voice

  var voiceEl = null;

  /** Plays the next recording with the music turned down about 8 dB under it, then lifts the music back. */
  function playVoice() {
    var clips = dog.voiceClips;
    if (!clips.length || !ctx) return;
    var i = WT.storage.get('dog.voiceNext', 0) % clips.length;
    WT.storage.set('dog.voiceNext', i + 1);
    var clip = clips[i];
    duck.gain.setTargetAtTime(0.4, ctx.currentTime, 1.5);
    voiceEl = new Audio(clip.url);
    voiceEl.volume = 1;
    var el = voiceEl;
    function done() { if (voiceEl === el) endVoice(); }
    voiceEl.onended = done;
    voiceEl.onerror = function () { WT.log('dog', 'voice failed', clip.url); done(); };
    var p = voiceEl.play();
    if (p && p.catch) p.catch(function (e) { WT.log('dog', 'voice play', e && e.message); done(); });
    session.voiceName = clip.who;
    drawStatus();
  }

  /** Finished, failed or switched off: lifts the music back and plans the next one. */
  function endVoice() {
    stopVoice();
    session.voiceAt = Date.now() + (30 + Math.random() * 20) * 60000;
    if (ctx) duck.gain.setTargetAtTime(1, ctx.currentTime, 2);
    drawStatus();
  }

  function stopVoice() {
    if (!voiceEl) return;
    var el = voiceEl; voiceEl = null;
    try { el.pause(); el.removeAttribute('src'); el.load(); } catch (e) { /* gone */ }
  }

  // ================================================================ picture

  var video = null, still = null, clipOrder = [], lastClip = null, clipFails = 0, clipTimer = null;

  function clipURL(name, ext) { return WEB + '/dog/clips/' + name + ext; }
  function clipsFor(id) { return (dog.PICTURES.filter(function (p) { return p.id === id; })[0] || dog.PICTURES[0]).clips; }

  /** Fades the picture out and the next clip in. */
  function nextClip(wait) {
    clearTimeout(clipTimer);
    if (!video || !dog.running) return;
    video.classList.add('out');
    if (choice.picture === 'dark') { clipTimer = setTimeout(restPicture, 1200); return; }
    if (!clipOrder.length) clipOrder = shuffledAfter(clipsFor(choice.picture), lastClip);
    var name = lastClip = clipOrder.shift();
    clipTimer = setTimeout(function () {
      if (!video || !dog.running) return;
      video.src = clipURL(name, '.mp4');
      var p = video.play();
      if (p && p.catch) p.catch(function () { /* onerror handles it */ });
    }, wait == null ? 1200 : wait);
  }

  /** Lets go of the TV's video decoder. */
  function restPicture() {
    clearTimeout(clipTimer);
    if (!video) return;
    video.classList.add('out');
    if (video.getAttribute('src')) { video.pause(); video.removeAttribute('src'); video.load(); }
  }

  function dropStill() { if (still && still.parentNode) still.parentNode.removeChild(still); still = null; }

  /** Takes over the video in a freshly drawn screen. A still of the first clip is up until the clip itself plays. */
  function mountPicture(root) {
    video = root.querySelector('video');
    still = root.querySelector('.dog-still');
    clipOrder = shuffledAfter(clipsFor(choice.picture), WT.storage.get('dog.lastClip', null));
    clipFails = 0;
    WT.storage.set('dog.lastClip', clipOrder[0]);
    still.onerror = dropStill;
    still.src = clipURL(clipOrder[0], '.jpg');
    video.addEventListener('playing', function () { clipFails = 0; video.classList.remove('out'); setTimeout(dropStill, 1300); });
    video.addEventListener('ended', function () { nextClip(); });
    video.addEventListener('error', function () {
      if (!dog.running || choice.picture === 'dark') return;
      // No internet or the site is down: after a few misses in a row, stay black and keep the sound going.
      clearTimeout(clipTimer);
      if (++clipFails < 8) clipTimer = setTimeout(nextClip, 3000);
      else clipTimer = setTimeout(function () { clipFails = 0; nextClip(); }, 10 * 60000);
    });
  }

  // ================================================================ session

  var session = {};
  var tickTimer = null;

  // ---------------------------------------------------------------- settings along the bottom

  function settings() {
    var list = [
      { id: 'sound', title: 'Sound', options: dog.SOUNDS },
      { id: 'picture', title: 'Picture', options: dog.PICTURES },
      { id: 'hours', title: 'Stop after', options: dog.HOURS }
    ];
    var who = dog.voiceWho();
    if (dog.voiceClips.length) list.push({ id: 'voice', title: who ? who + '\u2019s voice' : 'Voice recordings', options: dog.VOICE });
    return list;
  }
  function settingFor(id) { return settings().filter(function (s) { return s.id === id; })[0]; }

  /** One setting as a small wheel: what Up and Down would bring sits above and below what's picked. */
  function wheel(s) {
    var n = s.options.length, at = 0;
    s.options.forEach(function (o, i) { if (o.id === choice[s.id]) at = i; });
    function name(i) { return i < 0 || i >= n ? '' : WT.esc(s.options[i].name); }
    return '<h3>' + WT.esc(s.title) + '</h3><i>' + name(at - 1) + '</i><b>' + name(at) + '</b><i>' + name(at + 1) + '</i>';
  }

  dog.screen = function () {
    if (!choice.sound) freshChoice();
    return '<div class="screen dog-screen">' +
      '<img class="dog-still" alt=""><video class="out" muted playsinline preload="auto"></video>' +
      '<div class="dog-bar"><div class="dog-status"></div><div class="dog-wheels">' + wheels() + '</div></div></div>';
  };
  function wheels() {
    return settings().map(function (s) {
      return '<div class="dog-wheel f" data-on="dogOK" data-play="dogPause" data-spin="dogSpin" data-set="' + s.id + '">' + wheel(s) + '</div>';
    }).join('');
  }

  function drawStatus() {
    var el = root && root.querySelector('.dog-status');
    if (!el) return;
    if (!dog.running) {
      el.textContent = session.stoppedAt ? 'Stopped at ' + WT.clock(new Date(session.stoppedAt)) + '. Press OK to start again.' : '';
      return;
    }
    var now = voiceEl ? (session.voiceName ? session.voiceName + '\u2019s voice' : 'Voice recording') : session.stationName;
    el.textContent = (now || '') + (session.endAt ? ' \u00B7 until ' + WT.clock(new Date(session.endAt)) : '');
  }

  /** Up/Down on a setting. The wheel turns at once; the sound or picture follows when the remote rests a moment. */
  dog.spin = function (step, el) {
    var id = el.getAttribute('data-set'), s = settingFor(id), at = 0;
    s.options.forEach(function (o, i) { if (o.id === choice[id]) at = i; });
    var next = at + step;
    if (next < 0 || next >= s.options.length) return;
    choice[id] = s.options[next].id;
    el.innerHTML = wheel(s);
    if (id === 'hours' || id === 'voice') WT.storage.set('dog.' + id, choice[id]);
    if (!dog.running) return dog.start();
    if (id === 'hours') { session.endAt = choice.hours ? Date.now() + choice.hours * 3600000 : 0; drawStatus(); return; }
    if (id === 'voice') { if (choice.voice === 'off' && voiceEl) endVoice(); return; }
    clearTimeout(spinTimers[id]);
    spinTimers[id] = setTimeout(function () {
      if (!dog.running) return;
      if (id === 'picture') { clipOrder = []; clipFails = 0; dropStill(); nextClip(); return; }
      if (choice.sound === 'mix') session.mixAt = Date.now();
      switchTo(choice.sound === 'mix' ? nextStyle() : choice.sound, true);
    }, 350);
  };

  // ---------------------------------------------------------------- fading the menu and settings away

  // Shared with the News tab (WT.fadeChrome in util.js), so the two behave the same.
  var fade = WT.fadeChrome({
    ready: function () { return !!root && dog.running && !WT.coveredUp(); },
    faded: function () {
      // The next key brings the settings back ready to change, not the menu, where Left would leave the tab.
      if (root && !root.contains(WT.nav.current)) WT.nav.focus(root.querySelector('.dog-wheel'), { instant: true });
    },
    // Back twice still stops it: the first shows the menu, the second leaves the tab.
    back: function () { WT.nav.focus(document.getElementById('tab-dog'), { instant: true }); }
  });

  // The app was away (TV off, another app). Back within 10 min the sound carries on; after that whoever turned the TV on
  // is home, so the app opens on its first tab instead of playing dog music at them.
  var hiddenAt = 0;
  function onVisible() {
    if (document.hidden) { hiddenAt = Date.now(); return; }
    if (hiddenAt && Date.now() - hiddenAt > 10 * 60000) { WT.app.select('watching'); return; }
    if (dog.running && ctx && ctx.resume) ctx.resume();
    if (dog.running && video && video.paused && video.getAttribute('src')) { var p = video.play(); if (p && p.catch) p.catch(function () {}); }
  }

  // ---------------------------------------------------------------- the tab

  var root = null, startTimer = null, spinTimers = {};

  /** The tab came up: start in a moment, so passing over it on the way to Settings doesn't make a sound. */
  dog.enter = function (el) {
    root = el;
    session = {};
    hiddenAt = 0;
    mountPicture(root);
    dog.loadVoice(function () {
      if (!root) return;
      var at = root.contains(WT.nav.current) ? WT.nav.current.getAttribute('data-set') : null;
      root.querySelector('.dog-wheels').innerHTML = wheels();
      if (at) WT.nav.focus(root.querySelector('[data-set="' + at + '"]'), { instant: true });
    });
    fade.listen();
    document.addEventListener('visibilitychange', onVisible);
    clearTimeout(startTimer);
    startTimer = setTimeout(startSoon, 600);
  };

  function startSoon() {
    if (document.hidden) startTimer = setTimeout(startSoon, 600);
    else dog.start();
  }

  /** Left the tab: stop, and forget what was picked so the next visit is a fresh shuffle. */
  dog.leave = function () {
    clearTimeout(startTimer);
    fade.unlisten();
    document.removeEventListener('visibilitychange', onVisible);
    dog.stop();
    restPicture();
    root = video = still = null;
    choice = {};
  };

  /** Next style of the shuffle; a new order each time round, and never the same one twice running. */
  function nextStyle() {
    if (!session.order || !session.order.length) {
      session.order = shuffledAfter(MIX_STATIONS, station ? station.id : WT.storage.get('dog.lastStyle', null));
      WT.storage.set('dog.lastStyle', session.order[0]);
    }
    return session.order.shift();
  }

  /** Starts with what's picked. Needs the tab up (WT.app.select('dog')). */
  dog.start = function () {
    clearTimeout(startTimer);
    if (dog.running || !root) return;
    session = {
      endAt: choice.hours ? Date.now() + choice.hours * 3600000 : 0, mixAt: Date.now(), voiceAt: Date.now() + 8 * 60000
    };
    dog.running = true;
    if (!startSound(choice.sound)) { dog.running = false; return; }
    nextClip(0);
    WT.screenSaver(false);
    tickTimer = setInterval(tick, 10000);
    drawStatus();
    fade.wake();
  };

  function tick() {
    if (!dog.running) return;
    if (session.endAt && Date.now() >= session.endAt) { dog.stop(20); return; }
    if (choice.sound === 'mix' && Date.now() - session.mixAt >= MIX_MINUTES * 60000) {
      session.mixAt = Date.now();
      switchTo(nextStyle());
    }
    if (choice.voice !== 'off' && !voiceEl && dog.voiceClips.length && Date.now() >= session.voiceAt) playVoice();
  }

  /** Stops but stays on the tab (the timer ran out, or Pause): the settings come back with when it stopped. */
  dog.stop = function (fadeSeconds) {
    if (!dog.running) return;
    dog.running = false;
    session.stoppedAt = Date.now();
    stopVoice();
    stopSound(fadeSeconds || 1.5);
    clearInterval(tickTimer); tickTimer = null;
    clearTimeout(spinTimers.sound); clearTimeout(spinTimers.picture); clearTimeout(clipTimer);
    if (video) { video.classList.add('out'); clipTimer = setTimeout(restPicture, 1300); }
    WT.screenSaver(true);
    fade.hold();
    drawStatus();
    if (dog.onStop) dog.onStop();
  };

  /** OK: puts the settings away while it plays, starts it again when it has stopped. */
  dog.ok = function () {
    if (!dog.running) return dog.start();
    fade.sleep();
  };
  dog.pause = function () { if (dog.running) dog.stop(); else dog.start(); };

  // For checking by hand (and the test page): play the next voice recording now.
  dog.playVoiceNow = function () { if (dog.running) playVoice(); };
})();
