// Builds the 2026-11-20 "Over the Line" news video composition (1920x1080, seekable).
import { readFileSync, writeFileSync } from "node:fs";
import { buildGeo } from "../geo.mjs";

const [, , timedPath, outPath] = process.argv;
const spec = JSON.parse(readFileSync(timedPath, "utf8"));
const fontsCss = readFileSync(new URL("../.cache/fonts.css", import.meta.url), "utf8");

// ---- timeline: lines play back to back; scenes separated by a beat --------
const LEAD = 1.2, LINE_GAP = 0.32, SCENE_GAP = 0.9, END_HOLD = 6; // whole video must stay ≤ 60 s (the 2026-11-20 example ran 94 s, before that rule)
let t = LEAD; const TL = { scenes: {}, lines: [] };
for (const sc of spec.scenes) {
  const s = { start: t - (t === LEAD ? LEAD : 0.45), lines: [] };
  for (const l of sc.lines) { s.lines.push({ start: +t.toFixed(3), end: +(t + l.dur).toFixed(3) }); TL.lines.push({ start: +t.toFixed(3), dur: l.dur, text: l.text, audio: l.audio }); t += l.dur + LINE_GAP; }
  if (sc.lines.length) t += SCENE_GAP - LINE_GAP;
  s.end = sc.lines.length ? +(t - 0.45).toFixed(3) : +(t + END_HOLD).toFixed(3);
  s.start = +s.start.toFixed(3);
  TL.scenes[sc.id] = s;
}
TL.duration = TL.scenes.end.end;

// ---- geography ------------------------------------------------------------
const G = buildGeo({ countries: {}, borders: [["Poland", "Ukraine"], ["Poland", "Belarus"]] });
const P = {
  lipowiec: G.pt(22.8375, 50.4403), rudnik: G.pt(22.2440, 50.4448), molodycz: G.pt(22.8318, 50.1585),
  deba: G.pt(21.7541, 50.4135), warsaw: G.pt(21.0122, 52.2297), kyiv: G.pt(30.5234, 50.4501),
  lviv: G.pt(24.0297, 49.8397), lublin: G.pt(22.5684, 51.2465), rzeszow: G.pt(22.0047, 50.0412),
  // launch area east of the frame for the opening streaks
  east: G.pt(39.5, 50.5),
};
const CAM = {
  wide: [0, 0, 1920, 1080],
  region: G.box(13.5, 45.2, 40.5, 55.4),
  se: G.box(20.6, 49.45, 25.0, 51.55),
  drills: G.box(20.3, 49.45, 24.7, 51.55),
  flank: G.box(13.0, 47.0, 31.0, 55.5),
};
const fit169 = ([x0, y0, x1, y1]) => { const w = x1 - x0, h = y1 - y0, cx = (x0 + x1) / 2, cy = (y0 + y1) / 2; const W = Math.max(w, h * 16 / 9), H = W * 9 / 16; return [cx - W / 2, cy - H / 2, W, H].map(v => +v.toFixed(1)); };
for (const k in CAM) CAM[k] = k === "wide" ? [0, 0, 1920, 1080] : fit169(CAM[k]);

const highlight = { Poland: "pl", Ukraine: "ua", Belarus: "by", Russia: "ru" };
const shapesSvg = G.shapes.map(s => `<path class="land ${highlight[s.name] || ""}" d="${s.d}"/>`).join("");
const meshSvg = G.meshes.map((m, i) => `<path id="mesh${i}" class="border" d="${m.d}"/>`).join("");

const data = { TL, P, CAM, sources: spec.sources, title: spec.title };

const html = `<!doctype html><html lang="en"><head><meta charset="utf-8">
<title>${spec.title}</title><meta name="viewport" content="width=device-width,initial-scale=1">
<style>${fontsCss}
:root{--ink:#070a12;--paper:#eef0f4;--mute:#8f9aae;--red:#ff4d4d;--amber:#ffb84a;--blue:#5aa0ff;--green:#46d39a;
--serif:"Source Serif 4",Georgia,serif;--sans:Inter,system-ui,sans-serif;--mono:"IBM Plex Mono",monospace}
html,body{margin:0;background:#000;overflow:hidden;height:100%}
#wrap{position:fixed;inset:0;display:grid;place-items:center}
#stage{position:relative;width:1920px;height:1080px;overflow:hidden;background:radial-gradient(120% 90% at 60% 40%,#111a2c 0%,#070a12 70%);transform-origin:center;font-family:var(--sans);color:var(--paper)}
.abs{position:absolute}
svg#map{position:absolute;inset:0;width:1920px;height:1080px}
.land{fill:#141c2b;stroke:#2a3650;stroke-width:1;vector-effect:non-scaling-stroke}
.land.pl{fill:#16243d;stroke:#3d5f99}.land.ua{fill:#2a2216;stroke:#6b5732}
.border{fill:none;stroke:var(--paper);stroke-width:2.2;stroke-dasharray:7 6;vector-effect:non-scaling-stroke;opacity:0}
.mlabel{font:700 30px var(--sans);letter-spacing:.32em;fill:#7f8aa3;text-anchor:middle;paint-order:stroke;stroke:#070a12;stroke-width:6}
.city{fill:#c9cfdb}.clabel{font:500 22px var(--sans);fill:#aab3c5;paint-order:stroke;stroke:#070a12;stroke-width:5}
.pinlabel{font:700 28px var(--sans);fill:var(--paper);paint-order:stroke;stroke:#070a12;stroke-width:7}
.pinsub{font:600 21px var(--mono);letter-spacing:.06em;paint-order:stroke;stroke:#070a12;stroke-width:6}
#grain{position:absolute;inset:0;pointer-events:none;opacity:.07;mix-blend-mode:overlay;background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='160' height='160'%3E%3Cfilter id='n'%3E%3CfeTurbulence baseFrequency='.9' numOctaves='2'/%3E%3C/filter%3E%3Crect width='160' height='160' filter='url(%23n)'/%3E%3C/svg%3E")}
#vign{position:absolute;inset:0;pointer-events:none;background:radial-gradient(120% 100% at 50% 50%,transparent 55%,rgba(0,0,0,.65) 100%)}
.kicker{font:600 26px var(--mono);letter-spacing:.18em;text-transform:uppercase;color:var(--amber)}
.h1{font:700 150px/0.95 var(--serif);letter-spacing:-.01em}
.panel{background:rgba(10,14,24,.78);border:1px solid #26314a;border-radius:22px;backdrop-filter:blur(6px)}
.big{font:800 148px/1 var(--sans);letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.lbl{font:600 26px var(--mono);letter-spacing:.16em;text-transform:uppercase;color:var(--mute)}
.qcard{width:760px;padding:54px 58px;box-sizing:border-box}
.q{font:700 74px/1.05 var(--serif);margin:26px 0 30px}
.who{font:600 28px var(--sans);color:var(--mute)}.who b{color:var(--paper)}
.stamp{font:800 34px var(--mono);letter-spacing:.12em;padding:18px 28px;border-radius:12px;border:4px solid}
.chip{display:inline-flex;align-items:center;gap:14px;font:600 30px var(--sans);padding:16px 26px;border-radius:999px;background:rgba(10,14,24,.85);border:1px solid #2f3b57}
</style></head><body>
<div id="wrap"><div id="stage">
<svg id="map" viewBox="0 0 1920 1080" preserveAspectRatio="xMidYMid slice">
  <defs>
    <radialGradient id="glow"><stop offset="0" stop-color="#ff4d4d" stop-opacity=".9"/><stop offset="1" stop-color="#ff4d4d" stop-opacity="0"/></radialGradient>
    <linearGradient id="tailR" x1="0" x2="1"><stop offset="0" stop-color="#ff4d4d" stop-opacity="0"/><stop offset="1" stop-color="#ff6a5a"/></linearGradient>
    <filter id="blur6"><feGaussianBlur stdDeviation="6"/></filter>
  </defs>
  <g id="world">
    <g id="lands">${shapesSvg}</g>
    <g id="meshes">${meshSvg}</g>
    <g id="flankg" opacity="0"></g>
    <g id="labels">
      <text class="mlabel" id="lPL" x="${P.warsaw[0] - 40}" y="${P.warsaw[1] - 70}">POLAND</text>
      <text class="mlabel" id="lUA" x="${P.kyiv[0] - 120}" y="${P.kyiv[1] + 120}">UKRAINE</text>
    </g>
    <g id="cities"></g>
    <g id="streaks"></g>
    <g id="traj"></g>
    <g id="pins"></g>
    <g id="drillg" opacity="0"></g>
  </g>
</svg>
<div id="grain"></div><div id="vign"></div>
<div id="titleBlock" class="abs" style="left:72px;bottom:120px">
  <div class="kicker">${spec.kicker}</div><div class="h1" style="margin-top:18px">${spec.title}</div>
</div>
<div id="layer"></div>
</div></div>
<script>
const D=${JSON.stringify(data)};
window.__video={duration:D.TL.duration,timeline:D.TL};
const $=id=>document.getElementById(id), NS="http://www.w3.org/2000/svg";
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), seg=(t,a,b)=>clamp((t-a)/(b-a),0,1), lerp=(a,b,f)=>a+(b-a)*f;
const eout=f=>1-Math.pow(1-f,3), eio=f=>f<.5?4*f*f*f:1-Math.pow(-2*f+2,3)/2, back=f=>{const c=1.7;return 1+(c+1)*Math.pow(f-1,3)+c*Math.pow(f-1,2)};
const S=D.TL.scenes, L=(id,i)=>S[id].lines[i];
const win=(t,id,inD=.6,outD=.6)=>Math.min(seg(t,S[id].start,S[id].start+inD),1-seg(t,S[id].end-outD,S[id].end));
const svg=(tag,attrs,parent)=>{const n=document.createElementNS(NS,tag);for(const k in attrs)n.setAttribute(k,attrs[k]);parent&&parent.appendChild(n);return n};
const html=(s)=>{const d=document.createElement('div');d.innerHTML=s.trim();const n=d.firstChild;$('layer').appendChild(n);return n};
const op=(el,v)=>{el.style.opacity=(+v).toFixed(3)}; const sop=(el,v)=>el.setAttribute('opacity',(+v).toFixed(3));
let seed=11; const rnd=()=>(seed=(seed*16807)%2147483647)/2147483647;

// ---------- cities ----------
const cities=[["Warsaw",D.P.warsaw,1],["Kyiv",D.P.kyiv,1],["Lviv",D.P.lviv,1],["Lublin",D.P.lublin,2],["Rzeszów",D.P.rzeszow,2]];
const cityEls=cities.map(([n,p,tier])=>{const g=svg('g',{},$('cities'));svg('circle',{cx:p[0],cy:p[1],r:tier===1?5:3.5,class:'city'},g);const tx=svg('text',{x:p[0]+10,y:p[1]-10,class:'clabel'},g);tx.textContent=n;return {g,tier,tx}});

// ---------- opening streaks: many attacks into Ukraine; three continue into Poland ----------
const targets=[];for(let i=0;i<70;i++){targets.push([D.P.kyiv[0]-260+rnd()*620+ (rnd()<.35?-380:0), D.P.kyiv[1]-200+rnd()*420])}
const streaks=targets.map((tg,i)=>{const sx=D.P.east[0]+rnd()*260,sy=D.P.east[1]-260+rnd()*520;const l=svg('line',{stroke:i%5===0?'#ff4d4d':'#ffb84a','stroke-width':2.2,'stroke-linecap':'round',opacity:0},$('streaks'));const h=svg('circle',{r:3.2,fill:i%5===0?'#ff6a5a':'#ffc566',opacity:0},$('streaks'));return {l,h,sx,sy,tx:tg[0],ty:tg[1],t0:i/70}});
const crossers=[D.P.lipowiec,D.P.rudnik,D.P.molodycz].map((p,k)=>{const sx=D.P.east[0]+40,sy=D.P.east[1]-40+k*40;const l=svg('path',{fill:'none',stroke:k===2?'#ffb84a':'#ff4d4d','stroke-width':3.2,'stroke-linecap':'round'},$('traj'));const h=svg('circle',{r:6,fill:k===2?'#ffc566':'#ff6a5a'},$('traj'));
  const mx=(sx+p[0])/2, my=Math.min(sy,p[1])-140-k*30; return {l,h,sx,sy,ex:p[0],ey:p[1],mx,my}});
const qb=(c,f)=>{const u=1-f;return [u*u*c.sx+2*u*f*c.mx+f*f*c.ex,u*u*c.sy+2*u*f*c.my+f*f*c.ey]};

// ---------- impact pins ----------
const pinDefs=[["Nowy Lipowiec","KH-101 CRUISE MISSILE",D.P.lipowiec,'#ff4d4d',[22,-26],'start'],["Rudnik nad Sanem","MISSILE",D.P.rudnik,'#ff4d4d',[0,-58],'middle'],["Mołodycz","JET-POWERED DRONE",D.P.molodycz,'#ffb84a',[22,40],'start']];
const pins=pinDefs.map(([n,sub,p,c,off,anchor])=>{const g=svg('g',{opacity:0},$('pins'));const ring=svg('circle',{cx:p[0],cy:p[1],fill:'none',stroke:c,'stroke-width':3,'vector-effect':'non-scaling-stroke'},g);
  svg('circle',{cx:p[0],cy:p[1],r:7,fill:c},g);const lab=svg('g',{},g);const a=svg('text',{x:p[0]+off[0],y:p[1]+off[1],class:'pinlabel','text-anchor':anchor},lab);a.textContent=n;const b=svg('text',{x:p[0]+off[0],y:p[1]+off[1]+30,class:'pinsub',fill:c,'text-anchor':anchor},lab);b.textContent=sub;return {g,ring,lab,p}});

// ---------- drills marker: 11 nations ----------
const dg=$('drillg');const dp=D.P.deba;const dcols=['#5aa0ff','#ffb84a','#46d39a','#e86fff','#ff8a5c','#9ad1ff','#ffd45c','#7ef0d0','#c9a2ff','#ff6f91','#eef0f4'];
const ddots=dcols.map((c,i)=>{const a=-Math.PI/2+i*2*Math.PI/11;return svg('circle',{cx:dp[0]+Math.cos(a)*34,cy:dp[1]+Math.sin(a)*34,r:7,fill:c},dg)});
svg('circle',{cx:dp[0],cy:dp[1],r:9,fill:'#eef0f4'},dg);
const dl=svg('text',{x:dp[0]-52,y:dp[1]+8,class:'pinlabel','text-anchor':'end'},dg);dl.textContent='Nowa Dęba';
const dl2=svg('text',{x:dp[0]-52,y:dp[1]+40,class:'pinsub',fill:'#5aa0ff','text-anchor':'end'},dg);dl2.textContent='ALLIED DRILLS';

// ---------- eastern flank shield ----------
const fg=$('flankg');const shield=svg('use',{href:'#mesh0',style:'stroke:#5aa0ff;stroke-width:9;stroke-dasharray:none;opacity:.9;filter:url(#blur6)'},fg);
const shield2=svg('use',{href:'#mesh1',style:'stroke:#5aa0ff;stroke-width:9;stroke-dasharray:none;opacity:.9;filter:url(#blur6)'},fg);
const jets=[0,1,2,3].map(i=>{const g=svg('g',{},fg);svg('path',{d:'M0 -14 L4 -4 L16 2 L16 6 L4 3 L3 11 L7 15 L7 17 L0 15 L-7 17 L-7 15 L-3 11 L-4 3 L-16 6 L-16 2 L-4 -4 Z',fill:'#cfe2ff'},g);return g});

// ---------- HTML overlay elements ----------
const scaleP=html('<div class="abs panel" style="left:980px;top:150px;width:860px;height:760px;opacity:0"><svg id="grid" width="860" height="560" viewBox="0 0 860 560" style="position:absolute;left:0;top:30px"></svg><div class="abs" style="left:48px;bottom:44px;display:flex;gap:34px;align-items:center;font:600 24px var(--mono);letter-spacing:.12em;color:var(--mute)"><span><b style="color:#ffb84a">●</b> DRONE</span><span><b style="color:#ff4d4d">▬</b> MISSILE</span><span><b style="color:#fff">▲</b> BALLISTIC</span></div></div>');
const nums=html('<div class="abs" style="left:96px;top:250px;opacity:0"><div class="big" id="nD" style="color:#ffb84a">0</div><div class="lbl">drones</div><div class="big" id="nM" style="color:#ff4d4d;margin-top:40px">0</div><div class="lbl">missiles <span id="nB" style="color:#fff"></span></div></div>');
const grid=$('grid');const marks=[];
for(let i=0;i<510;i++){const col=i%34,row=Math.floor(i/34);const x=52+col*22.6,y=34+row*32;const isM=i>=400, isB=i>=483;
  let n; if(!isM) n=svg('circle',{cx:x,cy:y,r:6.4,fill:'#ffb84a'},grid); else if(!isB) n=svg('rect',{x:x-9,y:y-3.5,width:18,height:7,rx:3.5,fill:'#ff4d4d'},grid); else n=svg('path',{d:\`M\${x} \${y-8} L\${x+8} \${y+6} L\${x-8} \${y+6} Z\`,fill:'#fff'},grid);
  n.setAttribute('opacity',0);marks.push(n)}
const hits=html('<div class="abs" style="left:96px;top:250px;width:820px;opacity:0"><div style="display:flex;gap:40px;align-items:flex-end" id="icons"></div><div class="big" style="margin-top:56px;font-size:128px">8<span style="color:var(--mute);font-size:80px">+</span></div><div class="lbl">civilians killed in Ukraine</div><div id="figs" style="display:flex;gap:16px;margin-top:22px"></div></div>');
const ICON={plant:'<svg width="120" height="120" viewBox="0 0 60 60"><path d="M6 54V30l12 7V30l12 7V18h8v-8h6v8h6v36z" fill="none" stroke="#ffb84a" stroke-width="3" stroke-linejoin="round"/><path d="M36 40l-5 8h5l-3 7" fill="none" stroke="#ff4d4d" stroke-width="3"/></svg>',
 home:'<svg width="120" height="120" viewBox="0 0 60 60"><rect x="12" y="10" width="36" height="44" fill="none" stroke="#ffb84a" stroke-width="3"/><g fill="#ffb84a">'+[0,1,2,3].map(r=>[0,1,2].map(c=>\`<rect x="\${18+c*9}" y="\${16+r*9}" width="5" height="5"/>\`).join('')).join('')+'</g></svg>',
 bridge:'<svg width="120" height="120" viewBox="0 0 60 60"><path d="M4 38h52M8 38V30c6-12 38-12 44 0v8M16 38V27M30 38V24M44 38V27" fill="none" stroke="#ffb84a" stroke-width="3" stroke-linecap="round"/><path d="M4 46c6-3 10 3 16 0s10 3 16 0 10 3 16 0" fill="none" stroke="#5aa0ff" stroke-width="2.5"/></svg>'};
const iconEls=[['plant','Power plants'],['home','Apartments'],['bridge','3 bridges']].map(([k,l])=>{const d=document.createElement('div');d.style.cssText='text-align:center;opacity:0';d.innerHTML=ICON[k]+\`<div class="lbl" style="margin-top:10px;font-size:22px">\${l}</div>\`;$('icons').appendChild(d);return d});
const figEls=[...Array(8)].map(()=>{const d=document.createElement('div');d.innerHTML='<svg width="44" height="64" viewBox="0 0 22 32"><circle cx="11" cy="6" r="5" fill="#d8dce6"/><path d="M2 32V19c0-5 4-8 9-8s9 3 9 8v13z" fill="#d8dce6"/></svg>';d.style.opacity=0;$('figs').appendChild(d);return d});

const noInj=html('<div class="abs chip" style="right:96px;top:150px;opacity:0;font-size:34px"><span style="color:var(--green);font-size:40px">✓</span>No one hurt in Poland</div>');
const sinceChip=html('<div class="abs chip" style="left:96px;top:150px;opacity:0">Since <b>Nov 9</b> · <b>11</b> countries</div>');
const missionChip=html('<div class="abs chip" style="left:96px;top:236px;opacity:0;color:#cfe2ff">Rehearsing a possible post-war mission in Ukraine</div>');
const accQuote=html('<div class="abs panel" style="left:96px;bottom:110px;padding:34px 44px;opacity:0;max-width:880px"><div class="q" style="font-size:64px;margin:0 0 16px">“Not chosen by accident”</div><div class="who"><b>Władysław Kosiniak-Kamysz</b> · Poland’s defense minister, on the timing</div></div>');

const plFlag='<svg width="84" height="56" viewBox="0 0 3 2"><rect width="3" height="1" fill="#f2f2f2"/><rect y="1" width="3" height="1" fill="#dc143c"/></svg>';
const natoMark='<svg width="64" height="64" viewBox="0 0 40 40"><circle cx="20" cy="20" r="18" fill="none" stroke="#5aa0ff" stroke-width="2"/><path d="M20 4 L23 17 L36 20 L23 23 L20 36 L17 23 L4 20 L17 17 Z" fill="#5aa0ff"/></svg>';
const qTusk=html(\`<div class="abs panel qcard" style="left:150px;top:170px;opacity:0">\${plFlag}<div class="q">“An intentional provocation”</div><div class="who"><b>Donald Tusk</b> · Prime Minister of Poland</div></div>\`);
const qRutte=html(\`<div class="abs panel qcard" style="left:1010px;top:170px;opacity:0">\${natoMark}<div class="q" style="color:#cfe2ff">“A grave violation” of Polish airspace</div><div class="who"><b>Mark Rutte</b> · NATO Secretary General</div></div>\`);
const qMoscow=html('<div class="abs chip" style="left:50%;top:820px;transform:translateX(-50%);opacity:0;font-size:36px;padding:22px 36px"><span style="font:700 26px var(--mono);letter-spacing:.16em;color:var(--mute)">MOSCOW</span><span style="font:700 40px var(--serif);color:var(--mute)">…</span>No immediate comment</div>');

const art4=html('<div class="abs" style="left:96px;top:190px;opacity:0"><div class="lbl" style="margin-bottom:26px">NATO Article 4 · emergency consultations</div><div style="display:flex;gap:34px;align-items:center"><div class="stamp" id="st1" style="color:#5aa0ff;border-color:#5aa0ff">SEP 2025<br><span style="font-size:46px">INVOKED</span></div><div class="stamp" id="st2" style="color:var(--mute);border-color:#3a4560;border-style:dashed;position:relative">NOV 2026<br><span style="font-size:46px">NOT INVOKED</span></div></div></div>');
const sentry=html('<div class="abs chip" style="left:96px;top:190px;opacity:0;font-size:34px;color:#cfe2ff"><span style="font-size:36px">🛡</span><b>Eastern Sentry</b> · asking for more help</div>');
const rutteTrip=html('<div class="abs chip" style="left:96px;top:280px;opacity:0;font-size:32px">Rutte due in <b>&nbsp;Warsaw&nbsp;</b> · Saturday, Nov 21</div>');

const endCard=html(\`<div class="abs" style="inset:0;display:flex;flex-direction:column;justify-content:center;padding:0 140px;opacity:0;background:linear-gradient(90deg,rgba(7,10,18,.96) 0%,rgba(7,10,18,.86) 60%,rgba(7,10,18,.5) 100%)">
<div class="kicker">The Top Story · Nov 20, 2026</div><div class="h1" style="font-size:130px;margin:18px 0 44px">\${D.title}</div>
<div style="display:flex;gap:28px;margin-bottom:56px"><div class="panel" style="padding:26px 36px"><div class="big" style="font-size:84px;color:#ffb84a">400+<span style="color:#ff4d4d"> / 110+</span></div><div class="lbl">drones / missiles at Ukraine</div></div><div class="panel" style="padding:26px 36px"><div class="big" style="font-size:84px">3</div><div class="lbl">came down in Poland</div></div></div>
<div class="lbl" style="font-size:22px;margin-bottom:12px">Sources</div><div style="font:500 28px/1.5 var(--sans);color:#c6ccd8;max-width:1400px">\${D.sources.join(' · ')}</div>
<div style="font:500 22px var(--mono);color:var(--mute);margin-top:40px;letter-spacing:.08em">Written, animated and narrated by Claude · synthetic voice · map: Natural Earth</div></div>\`);

// ---------- camera ----------
const camKeys=[[0,'region',1],[S.open.end-1.4,'region',1],[S.scale.end-0.4,'region',1],[S.map.start+1.6,'se',1],[S.map.end,'se',1],[S.drills.start+1.4,'drills',1],[S.drills.end,'drills',1],[S.next.lines[1].start-0.3,'flank',1]];
function cam(t){let a=camKeys[0],b=camKeys[0];for(let i=0;i<camKeys.length;i++){if(camKeys[i][0]<=t){a=camKeys[i];b=camKeys[i+1]||a}}
  const f=b===a?0:eio(seg(t,a[0],b[0]));const A=D.CAM[a[1]],B=D.CAM[b[1]];
  // slow push-in drift for life
  const drift=1-0.04*((t%30)/30);
  const v=A.map((x,i)=>lerp(x,B[i],f));const cx=v[0]+v[2]/2,cy=v[1]+v[3]/2,w=v[2]*drift,h=v[3]*drift;return [cx-w/2,cy-h/2,w,h]}

function render(t){
  const v=cam(t);const k=1920/v[2];
  $('world').setAttribute('transform',\`scale(\${k.toFixed(5)}) translate(\${(-v[0]).toFixed(2)},\${(-v[1]).toFixed(2)})\`);
  const inv=1/k; // keep labels/marks constant on screen
  document.querySelectorAll('#labels text,#cities text').forEach(e=>e.style.fontSize='');
  $('labels').querySelectorAll('text').forEach(e=>{e.setAttribute('transform',\`translate(\${e.getAttribute('x')} \${e.getAttribute('y')}) scale(\${inv}) translate(\${-e.getAttribute('x')} \${-e.getAttribute('y')})\`)});
  const scaleAt=(g,p)=>g.setAttribute('transform',\`translate(\${p[0]} \${p[1]}) scale(\${inv}) translate(\${-p[0]} \${-p[1]})\`);
  cityEls.forEach((c,i)=>{scaleAt(c.g,cities[i][1]);sop(c.g,(c.tier===1?.9:0)+(c.tier===2?seg(t,S.map.start+1,S.map.start+2)*(1-seg(t,S.drills.end-.5,S.drills.end)):0))});
  // map dim during data/quote scenes
  const dim=Math.max(seg(t,S.scale.start,S.scale.start+.8)*(1-seg(t,S.scale.end-.6,S.scale.end)), seg(t,S.quotes.start,S.quotes.start+.6)*(1-seg(t,S.quotes.end-.6,S.quotes.end)), seg(t,S.end.start,S.end.start+1), seg(t,S.next.start,S.next.start+.5)*(1-seg(t,S.next.lines[1].start-.4,S.next.lines[1].start)));
  $('world').style.opacity=(1-0.78*dim).toFixed(3);
  op($('titleBlock'),Math.min(seg(t,.3,1.2),1-seg(t,S.open.lines[1].start+.6,S.open.lines[1].start+1.2)));
  // opening streaks
  const o0=S.open.start+.5,o1=S.open.end;
  streaks.forEach(s=>{const st=lerp(o0,o1-4,s.t0),f=eio(seg(t,st,st+2.6));const x=lerp(s.sx,s.tx,f),y=lerp(s.sy,s.ty,f);const fx=lerp(s.sx,s.tx,Math.max(0,f-.22)),fy=lerp(s.sy,s.ty,Math.max(0,f-.22));
    s.l.setAttribute('x1',fx);s.l.setAttribute('y1',fy);s.l.setAttribute('x2',x);s.l.setAttribute('y2',y);s.l.setAttribute('stroke-width',2.2*inv);s.h.setAttribute('cx',x);s.h.setAttribute('cy',y);s.h.setAttribute('r',3.2*inv);
    const vis=(f>0&&f<1?1:f>=1?Math.max(0,1-(t-st-2.6)/1.2)*.6:0)*(1-seg(t,S.scale.start,S.scale.start+.6));sop(s.l,vis);sop(s.h,f>=1?vis*0.8:vis)});
  // the three crossers (open line 1) then persist as trajectories on the zoomed map
  const c0=L('open',1).start;
  crossers.forEach((c,k)=>{const f=eio(seg(t,c0+k*.35,c0+3+k*.35));const pts=[];for(let i=0;i<=40;i++){const p=qb(c,Math.min(f,i/40)*1);pts.push(p)}
    const tail=pts.slice(Math.max(0,Math.floor(f*40)-14),Math.floor(f*40)+1);const head=qb(c,f);
    const show=f>0?1:0, keep=1-seg(t,S.drills.end-.6,S.drills.end);
    const all=pts.slice(0,Math.floor(f*40)+1);
    const inMap=t>S.scale.end;c.l.setAttribute('d','M'+(inMap?all:tail).map(p=>p.map(v=>v.toFixed(1)).join(' ')).join(' L'));
    c.l.setAttribute('stroke-width',3.2*inv);c.l.setAttribute('stroke-dasharray',inMap?\`\${10*inv} \${8*inv}\`:'none');
    c.h.setAttribute('cx',head[0]);c.h.setAttribute('cy',head[1]);c.h.setAttribute('r',6*inv);
    const sc=1-seg(t,S.scale.start,S.scale.start+.5)*(1-seg(t,S.scale.end,S.scale.end+.5));
    sop(c.l,show*sc*keep*(inMap?.8:1));sop(c.h,show*sc*keep*(f<1?1:.0))});
  // borders
  const bOn=Math.max(seg(t,c0+.4,c0+1.2)*(1-seg(t,S.scale.start,S.scale.start+.5)),seg(t,S.map.start+.6,S.map.start+1.4)*(1-seg(t,S.next.end-.6,S.next.end)));
  $('meshes').querySelectorAll('path').forEach(p=>{p.style.opacity=bOn.toFixed(3);p.style.strokeDasharray=\`\${7*inv} \${6*inv}\`});
  op($('lPL'),1);
  // ---- scale scene
  const sw=win(t,'scale',.6,.5);op(nums,Math.min(sw,1-seg(t,L('scale',1).start-.2,L('scale',1).start+.3)));op(scaleP,Math.min(sw,1-seg(t,L('scale',1).start-.2,L('scale',1).start+.3)));
  const l0=L('scale',0);const fillF=seg(t,l0.start+.2,l0.start+5.2);
  marks.forEach((m,i)=>{const fi=seg(fillF*510-i,0,6);m.setAttribute('opacity',fi.toFixed(2))});
  $('nD').textContent=Math.round(400*eout(seg(t,l0.start+.2,l0.start+3.6)))+(t>l0.start+3.6?'+':'');
  $('nM').textContent=Math.round(110*eout(seg(t,l0.start+3.4,l0.start+5.2)))+(t>l0.start+5.2?'+':'');
  $('nB').textContent=t>l0.start+6.2?'· 27 ballistic':'';
  const l1=L('scale',1);op(hits,Math.min(seg(t,l1.start-.2,l1.start+.3),1-seg(t,S.scale.end-.5,S.scale.end)));
  iconEls.forEach((e,i)=>{const f=back(seg(t,l1.start+.15+i*.55,l1.start+.65+i*.55));e.style.opacity=seg(t,l1.start+.15+i*.55,l1.start+.4+i*.55);e.style.transform=\`translateY(\${(1-f)*30}px)\`});
  figEls.forEach((e,i)=>{e.style.opacity=seg(t,l1.start+3.0+i*.18,l1.start+3.3+i*.18)});
  // ---- map scene: pins
  pins.forEach((p,i)=>{const at=i===0?L('map',1).start+.6:L('map',2).start+(i===1?.5:2.8);const f=seg(t,at,at+.5);const keep=1-seg(t,S.quotes.start,S.quotes.start+.5);
    sop(p.g,f*keep);scaleAt(p.lab,p.p);const rf=t>at?((t-at)%1.8)/1.8:0;p.ring.setAttribute('r',(8+rf*46)*inv);p.ring.setAttribute('opacity',(t>at?(1-rf)*.9:0).toFixed(2));
    p.g.querySelectorAll(':scope>circle:not(:first-child)').forEach(c=>c.setAttribute('r',7*inv))});
  op(noInj,Math.min(seg(t,L('map',3).start,L('map',3).start+.4),1-seg(t,S.map.end-.4,S.map.end)));
  // ---- drills
  const dw=Math.min(seg(t,S.drills.start+.8,S.drills.start+1.6),1-seg(t,S.drills.end-.5,S.drills.end));sop(dg,dw);scaleAt(dg,D.P.deba);
  ddots.forEach((d,i)=>{const a=-Math.PI/2+i*2*Math.PI/11+t*.25;d.setAttribute('cx',dp[0]+Math.cos(a)*34);d.setAttribute('cy',dp[1]+Math.sin(a)*34);d.setAttribute('opacity',seg(t,S.drills.start+1+i*.12,S.drills.start+1.3+i*.12))});
  op(sinceChip,Math.min(seg(t,L('drills',0).start+.3,L('drills',0).start+.8),1-seg(t,S.drills.end-.5,S.drills.end)));
  op(missionChip,Math.min(seg(t,L('drills',1).start,L('drills',1).start+.5),1-seg(t,S.drills.end-.5,S.drills.end)));
  op(accQuote,Math.min(seg(t,L('drills',2).start,L('drills',2).start+.5),1-seg(t,S.drills.end-.5,S.drills.end)));
  // ---- quotes
  const qq=(el,at,dx)=>{const f=eout(seg(t,at,at+.7));el.style.opacity=Math.min(seg(t,at,at+.5),1-seg(t,S.quotes.end-.5,S.quotes.end));el.style.transform=\`translateX(\${(1-f)*dx}px)\`};
  qq(qTusk,L('quotes',0).start,-80);qq(qRutte,L('quotes',1).start,80);op(qMoscow,Math.min(seg(t,L('quotes',2).start,L('quotes',2).start+.4),1-seg(t,S.quotes.end-.5,S.quotes.end)));
  // ---- next
  const n0=L('next',0),n1=L('next',1),n2=L('next',2);
  op(art4,Math.min(seg(t,n0.start-.1,n0.start+.4),1-seg(t,n1.start-.4,n1.start)));
  $('st1').style.opacity=seg(t,n0.start+.2,n0.start+.6);$('st2').style.opacity=seg(t,n0.start+1.6,n0.start+2.0);
  $('st2').style.transform=\`scale(\${lerp(1.25,1,eout(seg(t,n0.start+1.6,n0.start+2.1)))})\`;
  op(sentry,Math.min(seg(t,n1.start+.6,n1.start+1),1-seg(t,S.next.end-.5,S.next.end)));
  sop(fg,Math.min(seg(t,n1.start+.4,n1.start+1.2),1-seg(t,S.next.end-.5,S.next.end)));
  jets.forEach((j,i)=>{const ph=(t*0.07+i/4)%1;const path=$('mesh'+(i%2?1:0));const len=path.getTotalLength();const p=path.getPointAtLength(ph*len),q=path.getPointAtLength(Math.min(len,ph*len+3));const ang=Math.atan2(q.y-p.y,q.x-p.x)*180/Math.PI+90;
    j.setAttribute('transform',\`translate(\${p.x-30*inv} \${p.y}) rotate(\${ang}) scale(\${1.3*inv})\`)});
  op(rutteTrip,Math.min(seg(t,n2.start,n2.start+.4),1-seg(t,S.next.end-.5,S.next.end)));
  // ---- end
  op(endCard,seg(t,S.end.start,S.end.start+.9));
}
window.__video.seek=t=>{render(Math.max(0,Math.min(t,D.TL.duration)))};
function fitStage(){const s=Math.min(innerWidth/1920,innerHeight/1080);$('stage').style.transform=\`scale(\${s})\`}
addEventListener('resize',fitStage);fitStage();
if(!/render=1/.test(location.search)){const t0=performance.now();(function loop(){render(((performance.now()-t0)/1000)%D.TL.duration);requestAnimationFrame(loop)})()}else render(0);
</script></body></html>`;
writeFileSync(outPath, html);
writeFileSync(outPath.replace(/\.html$/, ".timeline.json"), JSON.stringify(TL, null, 1));
console.log("duration", TL.duration.toFixed(2), "bytes", html.length);
