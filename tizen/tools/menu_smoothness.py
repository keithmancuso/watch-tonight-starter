#!/usr/bin/env python3
"""How smooth is the Frame app's menu on the real TV? Counts the frames the TV draws while the pill grows.

  python3 menu_smoothness.py http://<tv>:<port>     (the web inspector's address, from
                                                    sdb.py --host <tv> debug WTnight001.WatchTonight)

Runs Right six times and Left six times along the menu by faking the keys inside the page, and reads the browser's own
trace. For each move it prints the frames drawn in the 320 ms the animation takes and the longest wait between two;
at 60 Hz a perfect run is 19 frames and 17 ms. Needs websocket-client (~/Claude/frame-art/.venv on the Mac mini).
"""
import json, sys, time, urllib.request
import websocket

base = sys.argv[1].rstrip('/')
pages = json.load(urllib.request.urlopen(base + '/json', timeout=10))
page = next(p for p in pages if p.get('type', 'page') == 'page')
url = page.get('webSocketDebuggerUrl') or 'ws://%s/devtools/page/%s' % (base.split('//')[1], page['id'])
ws = websocket.create_connection(url, timeout=20, suppress_origin=True)
seq, events, finished = 0, [], False


def pump(until, seconds=20):
    global finished
    end = time.time() + seconds
    while time.time() < end:
        m = json.loads(ws.recv())
        if m.get('method') == 'Tracing.dataCollected':
            events.extend(m['params']['value'])
        if m.get('method') == 'Tracing.tracingComplete':
            finished = True
        if until(m):
            return m
    raise TimeoutError


def call(method, **params):
    global seq
    seq += 1
    ws.send(json.dumps({'id': seq, 'method': method, 'params': params}))
    m = pump(lambda m, n=seq: m.get('id') == n)
    if 'error' in m:
        raise SystemExit('%s: %s' % (method, m['error']))
    return m['result']


def js(code):
    return call('Runtime.evaluate', expression=code, returnByValue=True)['result'].get('value')


KEY = ("(function(){var e=new KeyboardEvent('keydown',{bubbles:true,cancelable:true});"
       "Object.defineProperty(e,'keyCode',{value:%d});performance.mark('menu-move');document.dispatchEvent(e);return WT.nav.current.id})()")
print(js('navigator.userAgent'))
print('app', js('WT.VERSION'), '| screen', js('innerWidth+"x"+innerHeight'), '| hidden', js('document.hidden'))
js("WT.app.select('watching');WT.nav.focus(document.getElementById('tab-watching'))")
time.sleep(2)
call('Tracing.start', categories=','.join(['blink.user_timing', 'devtools.timeline', 'devtools.timeline.frame',
     'disabled-by-default-devtools.timeline.frame']), transferMode='ReportEvents')
moves = []
for code in [39] * 6 + [37] * 6:
    moves.append(js(KEY % code))
    time.sleep(0.9)
call('Tracing.end')
if not finished:
    pump(lambda m: finished, 40)
marks = sorted(e['ts'] for e in events if e['name'] == 'menu-move')
draws = sorted(e['ts'] for e in events if e['name'] == 'DrawFrame')
total = worst = 0
for name, t in zip(moves, marks):
    shown = [d for d in draws if t <= d <= t + 320000]
    points = [t] + shown + [t + 320000]
    gap = max(b - a for a, b in zip(points, points[1:])) / 1000
    work = sum(e.get('dur', 0) for e in events if e['name'] in ('Layout', 'UpdateLayoutTree', 'Paint', 'PrePaint') and t <= e['ts'] <= t + 320000) / 1000
    print('%-14s %2d frames, longest wait %3d ms, layout and paint %3d ms' % (name, len(shown), gap, work))
    total += len(shown); worst = max(worst, gap)
if marks:
    print('average %.1f frames of 19, worst wait %d ms' % (total / len(marks), worst))
