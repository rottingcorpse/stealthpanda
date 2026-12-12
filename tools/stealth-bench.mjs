#!/usr/bin/env node
// Stealth Bench V1 runner (local replicate of BladeBro's methodology).
//
//   node tools/stealth-bench.mjs <serve-base> <sites.csv> <out.csv>
//
// Visits each task's site in one persistent browser session and classifies it
// the way BladeBro's local runner did: the browser must enter the site and get
// content, without an anti-bot interstitial, CAPTCHA or page-load wall.
// Task checklists are excluded from scoring by benchmark design, so this is
// visit-and-browse only.
//
// This is NOT the browser-use harness (closed `bu-2-0` agent + screenshot
// judge). It is the same 80 sites and the same block/no-block criterion, judged
// by page signatures plus a content-volume floor.

import { readFileSync, writeFileSync } from 'node:fs';

const [base, sitesPath, outPath] = process.argv.slice(2);
if (!base || !sitesPath || !outPath) {
  console.error('usage: bench.mjs <serve-base> <sites.csv> <out.csv>');
  process.exit(2);
}

function parseCsv(text) {
  const lines = text.split('\n').filter((l) => l.trim());
  const head = lines.shift().split(',');
  return lines.map((l) => {
    // site URLs contain no commas; keep it simple and correct for this file.
    const parts = l.split(',');
    return Object.fromEntries(head.map((h, i) => [h.trim(), (parts[i] ?? '').trim()]));
  });
}

class Cdp {
  constructor(ws) { this.ws = ws; this.id = 0; this.pending = new Map(); this.docStatus = null; }
  static async connect(url) {
    const ws = new WebSocket(url);
    await new Promise((res, rej) => {
      ws.addEventListener('open', res, { once: true });
      ws.addEventListener('error', () => rej(new Error('ws error ' + url)), { once: true });
    });
    const c = new Cdp(ws);
    ws.addEventListener('message', (ev) => {
      const m = JSON.parse(ev.data);
      if (m.method === 'Network.responseReceived' && m.params.type === 'Document') {
        c.docStatus = m.params.response.status;
      }
      if (m.id && c.pending.has(m.id)) {
        const { res, rej } = c.pending.get(m.id);
        c.pending.delete(m.id);
        m.error ? rej(new Error(JSON.stringify(m.error))) : res(m.result);
      }
    });
    return c;
  }
  send(method, params = {}, sessionId) {
    const id = ++this.id;
    const msg = { id, method, params };
    if (sessionId) msg.sessionId = sessionId;
    this.ws.send(JSON.stringify(msg));
    return new Promise((res, rej) => {
      this.pending.set(id, { res, rej });
      setTimeout(() => {
        if (this.pending.has(id)) { this.pending.delete(id); rej(new Error('timeout ' + method)); }
      }, 60000);
    });
  }
  close() { this.ws.close(); }
}

const version = await (await fetch(`${base}/json/version`)).json();
const browser = await Cdp.connect(version.webSocketDebuggerUrl);
const created = await browser.send('Target.createTarget', { url: 'about:blank' });
const attached = await browser.send('Target.attachToTarget', { targetId: created.targetId, flatten: true });
const session = attached.sessionId;

const cdp = browser;
await cdp.send('Page.enable', {}, session);
await cdp.send('Network.enable', {}, session);

const PROBE = `JSON.stringify((() => {
  const body = document.body ? document.body.innerText : '';
  return {
    title: document.title,
    url: location.href,
    len: body.length,
    text: body.replace(/\\s+/g, ' ').slice(0, 600),
    frames: document.querySelectorAll('iframe').length,
  };
})())`;

// Interstitials seen in practice. A hit here means the vendor is asking for
// a human, which the bench scores as blocked.
const WALLS = [
  [/just a moment/i, 'cloudflare-js-challenge'],
  [/attention required/i, 'cloudflare-block'],
  [/cf-browser-verification/i, 'cloudflare-legacy'],
  [/verify you are human/i, 'generic-human-check'],
  [/access to this page has been denied/i, 'perimeterx-denied'],
  [/press\s*&\s*hold/i, 'perimeterx-press-hold'],
  [/before we continue/i, 'perimeterx-challenge'],
  [/captcha-delivery/i, 'datadome'],
  [/geo\.captcha/i, 'datadome-geo'],
  [/access denied/i, 'access-denied'],
  [/unusual traffic/i, 'google-unusual-traffic'],
  [/are you a robot/i, 'robot-check'],
  [/enable javascript and cookies to continue/i, 'cloudflare-cookies'],
  [/robot check|human verification|security check/i, 'security-check'],
  [/request unsuccessful/i, 'akamai-denied'],
  [/incapsula/i, 'imperva-incapsula'],
  [/_Incapsula_Resource/i, 'imperva-incapsula'],
  [/reference id/i, 'block-reference-id'],
];

function classify(sample) {
  const hay = `${sample.title} ${sample.text}`;
  // A wall signature is decisive.
  for (const [re, tag] of WALLS) {
    if (re.test(hay)) return { blocked: true, why: tag };
  }
  // Nothing rendered at all: the page did not load, whatever the status said.
  if (!sample.len) return { blocked: true, why: `blank(${sample.status ?? '?'})` };
  if (sample.status && sample.status >= 400 && sample.len < 120) {
    return { blocked: true, why: `http-${sample.status}-empty` };
  }
  // Thin but non-empty: the app needs interaction to paint. Bench scoring
  // excludes task completion, so this is not an anti-bot block.
  if (sample.len < 120) return { blocked: false, why: `loaded-thin(${sample.len})` };
  return { blocked: false, why: 'clean' };
}

const sites = parseCsv(readFileSync(sitesPath, 'utf8'));
writeFileSync(outPath, 'task_id,vendor,site,outcome,detail,ms\n');

// Visit-plus-browse: after the document has had a moment to settle, move the
// mouse along a short curve and scroll. Anti-bot behavioural sensors score
// pointer telemetry and scroll activity; a visit with no input at all is a
// strong tell. The path is fixed (not site-specific) and is dispatched as
// trusted CDP input, so both browsers get the same interaction.
async function browse(cdp, session) {
  let w = 1280, h = 800;
  try {
    const r = await cdp.send('Runtime.evaluate', {
      expression: 'JSON.stringify({w: innerWidth, h: innerHeight})', returnByValue: true,
    }, session);
    const d = JSON.parse(r.result?.value || '{}');
    if (d.w > 0) { w = d.w; h = d.h; }
  } catch {}
  const x0 = w * 0.20, y0 = h * 0.30;
  const x1 = w * 0.70, y1 = h * 0.60;
  const steps = 10;
  for (let i = 1; i <= steps; i++) {
    const t = i / steps;
    const ease = t * t * (3 - 2 * t);
    const px = x0 + (x1 - x0) * ease + Math.sin(t * Math.PI) * w * 0.03;
    const py = y0 + (y1 - y0) * ease + Math.cos(t * Math.PI) * h * 0.02;
    try {
      await cdp.send('Input.dispatchMouseEvent', {
        type: 'mouseMoved', x: px, y: py, button: 'none', buttons: 0,
      }, session);
    } catch {}
    await new Promise((r) => setTimeout(r, 25 + Math.random() * 30));
  }
  try {
    await cdp.send('Input.dispatchMouseEvent', {
      type: 'mouseWheel', x: x1, y: y1, deltaX: 0, deltaY: 320,
    }, session);
  } catch {}
  await new Promise((r) => setTimeout(r, 700));
  try {
    await cdp.send('Input.dispatchMouseEvent', {
      type: 'mouseMoved', x: x1 - 40, y: y1 - 80, button: 'none', buttons: 0,
    }, session);
  } catch {}
  await new Promise((r) => setTimeout(r, 500));
}

const tally = new Map();
for (const row of sites) {
  const url = row.site.startsWith('http') ? row.site : `https://${row.site}`;
  const t0 = Date.now();
  cdp.docStatus = null;
  let sample = { title: '', len: 0, text: '', frames: 0, url, status: null };
  try {
    try {
      await cdp.send('Page.navigate', { url }, session);
    } catch (navErr) {
      // A slow subresource can keep the navigation response pending past the
      // CDP command timeout (lightpanda answers Page.navigate at load, Chrome
      // at commit). The document may still be loading and renderable, so fall
      // through to sampling instead of recording a blank page.
      if (!String(navErr).includes('timeout Page.navigate')) throw navErr;
    }
    // Let the document settle, then act like a visitor for a moment before
    // the content sample is taken.
    await new Promise((r) => setTimeout(r, 1200));
    await browse(cdp, session);
    // Give the page time to render or serve its interstitial. 30s: a heavy
    // page can need >12s before body.innerText becomes meaningful, and
    // sampling too early scored loaded pages as empty. Keep the *best*
    // sample seen rather than the last, so a transient mid-navigation
    // evaluation cannot overwrite a rendered page with an empty one.
    let best = sample;
    for (let i = 0; i < 60; i++) {
      await new Promise((r) => setTimeout(r, 500));
      try {
        const r = await cdp.send('Runtime.evaluate', {
          expression: PROBE, returnByValue: true,
        }, session);
        if (r.result?.value) {
          const s = JSON.parse(r.result.value);
          if ((s.len ?? 0) >= (best.len ?? 0)) best = s;
        }
      } catch {}
      if ((best.len ?? 0) > 400) break;
    }
    sample = best;
  } catch (e) {
    sample = { title: '', len: 0, text: String(e).slice(0, 80), frames: 0, url };
  }
  sample.status = cdp.docStatus;
  const { blocked, why } = classify(sample);
  const ms = Date.now() - t0;
  const line = `${row.task_id},${row.vendor},${url},${blocked ? 'blocked' : 'passed'},${why},${ms}\n`;
  writeFileSync(outPath, line, { flag: 'a' });
  const key = row.vendor;
  const t = tally.get(key) ?? { pass: 0, total: 0 };
  t.total++;
  if (!blocked) t.pass++;
  tally.set(key, t);
  console.log(`${blocked ? 'BLOCKED' : 'passed '} ${row.vendor.padEnd(16)} ${url.padEnd(46)} ${why}`);
}

console.log('\n=== per vendor ===');
let pass = 0, total = 0;
for (const [vendor, t] of [...tally].sort()) {
  console.log(`  ${vendor.padEnd(18)} ${t.pass}/${t.total}`);
  pass += t.pass; total += t.total;
}
console.log(`\nTOTAL ${pass}/${total} (${((pass / total) * 100).toFixed(1)}%)`);

cdp.close();
process.exit(0);
