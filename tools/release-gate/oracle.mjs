// BladeBro differential-oracle battery runner (session-local).
// Runs BladeBro's own battery (tools/diff_oracle/battery.js wrapped with
// tests/fixtures/native_behavior.js exactly as tools/diff_oracle/oracle.py
// does it) in one target and dumps the flat JSON map.
//
// usage: node oracle.mjs <label> <sp|chrome> <binary|-> <url> <out.json> [port] [chromeArgsJson]
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { writeFileSync, mkdtempSync, readFileSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [label, mode, binary, url, outPath, portArg, chromeArgsJson] = process.argv.slice(2);
const port = Number(portArg || 9379);
const BB = process.env.BLADEBRO_DIR ?? '/tmp/opencode/bladebro-upstream';
const battery = '(async()=>{' + readFileSync(join(BB, 'tests/fixtures/native_behavior.js'), 'utf8') + readFileSync(join(BB, 'tools/diff_oracle/battery.js'), 'utf8') + '})()';

async function waitJson(u, tries = 160) {
  for (let i = 0; i < tries; i++) {
    try { const r = await fetch(u); if (r.ok) return await r.json(); } catch {}
    await sleep(100);
  }
  throw new Error(`endpoint not up: ${u}`);
}

class Cdp {
  constructor(ws) { this.ws = ws; this.id = 0; this.pending = new Map(); }
  static async connect(u) {
    const ws = new WebSocket(u);
    await new Promise((res, rej) => { ws.onopen = res; ws.onerror = () => rej(new Error('ws error ' + u)); });
    const c = new Cdp(ws);
    ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      if (m.id && c.pending.has(m.id)) { const { res, rej } = c.pending.get(m.id); c.pending.delete(m.id); m.error ? rej(new Error(JSON.stringify(m.error))) : res(m.result); }
    };
    return c;
  }
  send(method, params = {}, sessionId) {
    const id = ++this.id; const msg = { id, method, params }; if (sessionId) msg.sessionId = sessionId;
    return new Promise((res, rej) => { this.pending.set(id, { res, rej }); this.ws.send(JSON.stringify(msg)); setTimeout(() => { if (this.pending.has(id)) { this.pending.delete(id); rej(new Error('timeout ' + method)); } }, 120000); });
  }
  async eval(expression) {
    const r = await this.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true, timeout: 90000 });
    if (r.exceptionDetails) throw new Error('eval threw: ' + JSON.stringify(r.exceptionDetails).slice(0, 400));
    return r.result.value;
  }
}

async function main() {
  let child = null, cdp;
  try {
    if (mode === 'sp') {
      child = spawn(binary, ['serve', '--port', String(port)], { stdio: ['ignore', 'ignore', 'ignore'] });
      await waitJson(`http://127.0.0.1:${port}/json/version`);
      cdp = await Cdp.connect(`ws://127.0.0.1:${port}/`);
      const created = await cdp.send('Target.createTarget', { url: 'about:blank' });
      const attached = await cdp.send('Target.attachToTarget', { targetId: created.targetId, flatten: true });
      cdp.sessionId = attached.sessionId;
      // BladeBro's oracle pins BOTH sides to a 1600x900 window so geometry is
      // comparable (`--window-size=1600,900` in its agent lane, mirrored in
      // the chrome branch below). Ask the subject for the same window, while
      // keeping the claimed 1920x1080 screen: without this the comparison
      // measures "maximized 1080p" against "1600x900 window" and calls the
      // difference a divergence.
      await cdp.send('Emulation.setDeviceMetricsOverride', {
        width: 1600, height: 900, deviceScaleFactor: 1, mobile: false,
        screenWidth: 1920, screenHeight: 1080,
      }, cdp.sessionId);
    } else {
      // mirrors oracle.py pristine_probe (agent lane): seeded profile, X11, GL enablers
      const tmp = mkdtempSync(`${tmpdir()}/sp-oracle-chrome-`);
      mkdirSync(join(tmp, 'Default'), { mode: 0o700 });
      writeFileSync(join(tmp, 'Default', 'Preferences'), JSON.stringify({ browser: { custom_chrome_frame: false } }));
      const extra = chromeArgsJson ? JSON.parse(chromeArgsJson) : [];
      const args = ['--no-first-run', '--no-default-browser-check', `--user-data-dir=${tmp}`, `--remote-debugging-port=${port}`,
        '--window-size=1600,900', '--window-position=0,0', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--use-angle=gl', '--ozone-platform=x11', ...extra];
      child = spawn(binary, args, { stdio: ['ignore', 'ignore', 'pipe'] });
      let err = ''; child.stderr.on('data', (d) => { err += d; });
      const list = await waitJson(`http://127.0.0.1:${port}/json`);
      const page = list.find((t) => t.type === 'page');
      if (!page) throw new Error('no page target; chrome stderr tail: ' + err.slice(-400));
      cdp = await Cdp.connect(page.webSocketDebuggerUrl);
    }
    await cdp.send('Page.enable');
    await cdp.send('Page.navigate', { url });
    for (let i = 0; i < 200; i++) {
      try { if ((await cdp.eval('document.readyState')) === 'complete') break; } catch {}
      await sleep(150);
    }
    await sleep(1500);
    const v = await cdp.eval(battery);
    if (typeof v !== 'string') throw new Error('battery did not return JSON');
    const map = JSON.parse(v);
    // BladeBro's battery reports `tz`. Replace it with a placeholder before
    // anything is written: these captures are committed as fixtures, and a
    // real IANA zone would pin the machine that produced them.
    if ('tz' in map) map.tz = '<host-tz>';
    writeFileSync(outPath, JSON.stringify({ label, mode, url, map }, null, 1));
    console.log(`[${label}] wrote ${outPath}: ${Object.keys(map).length} keys; ua=${map.ua}; inner=${map.innerW}x${map.innerH} outer=${map.outerW}x${map.outerH} gl=${map.glUnmaskedRenderer}`);
  } finally {
    try { cdp.ws.close(); } catch {}
    if (child) { child.kill('SIGTERM'); await sleep(300); try { child.kill('SIGKILL'); } catch {} }
  }
}
// The spawned browser's pipes keep the event loop alive; exit explicitly so
// the release gate cannot hang after a successful capture.
main().then(() => process.exit(0)).catch((e) => { console.error(`[${label}] FAILED: ${e && e.stack || e}`); process.exit(1); });
