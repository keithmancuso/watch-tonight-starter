const test = require('node:test');
const assert = require('node:assert/strict');
const create = require('../service/policy.js');

function covered() {
  const watcher = create();
  watcher.signal('shown', 0);
  watcher.panel('5', 100);
  watcher.signal('covered', 200);
  return watcher;
}

function poll(w, time, visible) {
  const scan = w.scan(time);
  return !!scan && w.observe({...scan, started: time}, visible, time + 10);
}

test('an old TV mode, missing data or an early broadcast cannot authorize a return', () => {
  const w = covered();
  w.panel('5', 1000);
  assert.equal(poll(w, 3100, false), false);
  w.panel('5', 3200);
  assert.equal(poll(w, 3300, undefined), false);
  assert.equal(poll(w, 7500, false), false);
  w.panel('5', 8000);
  assert.equal(poll(w, 8100, false), true);
  assert.equal(poll(w, 8200, false), false);
});

test('Power into Art cancels even a scan in flight; leaving Art rechecks visibility', () => {
  const w = covered();
  w.panel('5', 3000);
  const scan = w.scan(3100);
  w.panel('3', 3200);
  assert.equal(w.observe({...scan, started:3100}, false, 3300), false);
  assert.equal(poll(w, 50000, false), false);
  w.panel('5', 60000);
  assert.equal(poll(w, 61100, false), false);
  assert.equal(poll(w, 62800, false), true);
});

test('watch an opened app until two consecutive misses and a fresh display event', () => {
  const w = covered();
  w.signal('app', 300);
  assert.equal(poll(w, 1000, false), false);
  assert.equal(poll(w, 2000, 'youtube'), false);
  w.panel('5', 4000);
  for (const [i,v] of [false,undefined,false,'youtube',false,false].entries())
    assert.equal(poll(w, 5000+i*1000, v), false);
  assert.equal(w.status().phase,'pending');
  assert.equal(poll(w, 13000, false), false);
  w.panel('5', 14500);
  assert.equal(poll(w, 15100, false), true);
});

test('deliberate departure, off switch, foreground and other streams veto launch', () => {
  for (const act of ['aside', 'off', 'shown', 'app']) {
    const w = covered();
    w.panel('5', 3000);
    const probe = w.scan(3050);
    w.signal(act, 3100);
    assert.equal(w.observe({...probe, started:3050}, false, 3200), false);
    assert.equal(poll(w, 3400, false), false);
  }
  const w = covered();
  w.panel('5', 3000);
  assert.equal(poll(w, 3400, 'netflix'), false);
  assert.equal(w.status().phase,'watching');
});

test('missing mode, disconnect and expired Home events fail closed', () => {
  for (const mode of [null,'unknown','3']) {
    const w = covered();
    w.panel('5', 3000);
    w.panel(mode, 3250);
    assert.equal(poll(w, 3300, false), false);
  }
  const w = covered();
  w.panel('5',28000);
  assert.equal(poll(w, 28200, false), false);
});

test('Frame replay uses the 1236 ms broadcast without waiting for the next one at 10484 ms', () => {
  const w = covered();
  w.panel('5', 200 + 1236);
  assert.equal(poll(w, 1500, false), false);
  assert.equal(w.delay(1510, 1500), 190);
  assert.equal(poll(w, 1700, false), true);
  assert.equal(poll(w, 3400, false), false);
});

test('Art can still cancel an early TV report during the settling interval', () => {
  const w = covered();
  w.panel('5', 1300);
  w.panel('3', 1436);
  assert.equal(poll(w, 1700, false), false);
  assert.equal(w.status().phase, 'art');
});

test('new panel update wakes a pending scan, incomplete results back off', () => {
  const w = covered();
  const probe = w.scan(3000);
  w.panel('5', 3100);
  assert.equal(w.observe({...probe, started:3000}, false, 3200), false);
  assert.equal(w.delay(3200, 3000), 0);
  assert.equal(poll(w, 3200, undefined), false);
  assert.equal(w.delay(3210, 3200), 800);
});

test('stream exit counts from the first of two confirmed misses', () => {
  const w = covered();
  poll(w, 1100, 'youtube');
  poll(w, 2000, false);
  poll(w, 2850, false);
  w.panel('5', 3250);
  assert.equal(poll(w, 3499, false), false);
  assert.equal(poll(w, 3500, false), true);
});

test('a slow second poll can retain a live sample only across consecutive misses', () => {
  for (const result of [false, 'youtube', undefined]) {
    const w = covered();
    poll(w, 1100, 'youtube');
    poll(w, 2000, false);
    const slow = w.scan(2820);
    w.panel('5', 3250);
    assert.equal(w.observe({...slow, started:2820}, result, 3400), false);
    assert.equal(poll(w, 4500, false), result === false);
    poll(w, 5400, false);
    assert.equal(poll(w, 6990, false), false);
  }
});

test('Art arriving one millisecond before the 1500 ms deadline vetoes an in-flight scan', () => {
  const w = covered();
  w.panel('5', 1436);
  const probe = w.scan(1690);
  w.panel('3', 1699);
  assert.equal(w.observe({...probe, started:1690}, false, 1710), false);
  assert.equal(poll(w, 30200, false), false);
});

test('Goodnight: an art departure never brings the app back while the panel still reads TV, only after Art ends', () => {
  const w = create();
  w.signal('shown', 0);
  w.panel('5', 100);
  w.signal('art', 200);
  // The panel may keep reporting TV (5) before or instead of Art: no return either way.
  w.panel('5', 1500);
  assert.equal(poll(w, 2000, false), false);
  w.panel('5', 3000);
  assert.equal(poll(w, 3500, false), false);
  assert.equal(w.status().phase, 'art');
  // Art, then out of Art later: the usual return applies.
  w.panel('3', 4000);
  w.panel('5', 600000);
  assert.equal(poll(w, 601600, false), true);
});
