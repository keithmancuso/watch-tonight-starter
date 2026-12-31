// Watch Tonight's local Frame service. Only the loopback listener owner runs the watcher.
const http = require('http');
const policy = require('./policy.js')();
const subscribe = require('./panel.js');
const host = '127.0.0.1';
const app = 'WTnight001.WatchTonight';
// The TV reports streaming app visibility by Smart Hub ID, not by package ID.
const ids = ['111299001912', '3201907018807', '3201910019365', '3201901017640',
  '3201601007625', '3202006020991', '3202301029760', '3201710014981',
  '3201807016597', '3201707014448', '3201606009684', 'HEPsqFNie0.tvplusstandalone'];
let server, stopPanel, timer, stopped = false;

function request(id) {
  return new Promise(resolve => {
    // Tizen 10 closes connections after replying even when HTTP advertises keep-alive.
    const req = http.request({host, port: 8001, path: '/api/v2/applications/' + id,
      method: 'GET', agent: false, headers: {Connection: 'close'}}, res => {
      let body = '';
      res.on('error', () => resolve(undefined));
      res.on('data', chunk => { body += chunk; });
      res.on('end', () => {
        if (res.statusCode === 404) return resolve(false);
        if (res.statusCode !== 200) return resolve(undefined);
        try {
          const value = JSON.parse(body).visible;
          resolve(typeof value === 'boolean' ? value : undefined);
        } catch (_) { resolve(undefined); }
      });
    });
    req.on('error', () => resolve(undefined));
    const deadline = setTimeout(() => { req.destroy(); resolve(undefined); }, 1800);
    req.on('close', () => clearTimeout(deadline));
    req.end();
  });
}

async function inventory(id) {
  if (id) {
    const seen = await request(id);
    return seen ? id : seen;
  }
  let incomplete = false;
  for (let i = 0; i < ids.length; i += 4) {
    const batch = ids.slice(i, i + 4);
    const values = await Promise.all(batch.map(key => request(key)));
    if (values.includes(true)) return batch[values.indexOf(true)];
    if (values.includes(undefined)) incomplete = true;
  }
  return incomplete ? undefined : false;
}

let busy = false, lastStart = 0;
function schedule() {
  if (stopped || busy) return;
  clearTimeout(timer);
  timer = setTimeout(tick, policy.delay(Date.now(), lastStart));
}

async function tick() {
  if (stopped) return;
  busy = true;
  try {
    const start = Date.now();
    lastStart = start;
    const probe = policy.scan(start);
    if (probe) {
      probe.started = start;
      const visible = await inventory(probe.watched);
      if (!stopped && policy.observe(probe, visible, Date.now())) {
        tizen.application.launch(app, () => {}, () => {});
      }
    }
  } catch (_) { /* Leave Samsung Home visible on a failed request. */ } finally {
    busy = false;
    schedule();
  }
}

module.exports.onStart = function () {
  if (server) return;
  server = http.createServer((req, res) => {
    const origin = req.headers.origin;
    if (origin && origin !== 'null' && origin !== 'file://') {
      res.writeHead(403); res.end(); return;
    }
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Content-Type', 'application/json');
    const action = req.url.slice(1);
    if (req.method === 'POST' && ['shown','off','app','aside','covered','art'].includes(action)) {
      policy.signal(action, Date.now());
    } else if (req.method !== 'GET' || action !== 'status') res.statusCode = 404;
    res.end(JSON.stringify(policy.status()));
  });
  server.on('error', () => { module.exports.onExit(); });
  server.listen(47991, host, () => {
    stopPanel = subscribe(mode => {
      policy.panel(mode, Date.now());
      if (mode === '5' && policy.status().phase === 'pending') schedule();
    });
    tick();
  });
};
module.exports.onRequest = function () {};
module.exports.onExit = function () {
  stopped = true;
  clearTimeout(timer);
  if (stopPanel) stopPanel();
  if (server && server.listening) server.close();
};
