// usage: node sannyrun.mjs <label> <binary|chrome> <out.json> [port]
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { writeFileSync, readFileSync } from 'node:fs';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
const [label, binary, outPath, portArg] = process.argv.slice(2);
const port = Number(portArg || 9395);
async function waitJson(u, tries = 160) { for (let i = 0; i < tries; i++) { try { const r = await fetch(u); if (r.ok) return await r.json(); } catch {} await sleep(100); } throw new Error('endpoint not up: ' + u); }
let wsUrl = `ws://127.0.0.1:${port}/`, child, sid;
if (binary === 'chrome') {
  const dir = mkdtempSync(`${tmpdir()}/sp-sanny-`);
  child = spawn('/usr/bin/google-chrome-stable', ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, '--no-first-run', '--no-default-browser-check', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', 'about:blank'], { stdio: ['ignore', 'ignore', 'ignore'] });
  wsUrl = (await waitJson(`http://127.0.0.1:${port}/json/list`)).find((t) => t.type === 'page').webSocketDebuggerUrl;
} else {
  child = spawn(binary, ['serve', '--port', String(port)], { stdio: ['ignore', 'ignore', 'ignore'] });
  await waitJson(`http://127.0.0.1:${port}/json/version`);
}
try {
  const ws = new WebSocket(wsUrl);
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = () => rej(new Error('ws error')); });
  let id = 0; const pending = new Map();
  ws.onmessage = (ev) => { const m = JSON.parse(ev.data); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } };
  const send = (method, params = {}, s = sid) => new Promise((res) => { const i = ++id; pending.set(i, res); const msg = { id: i, method, params }; if (s) msg.sessionId = s; ws.send(JSON.stringify(msg)); });
  if (binary !== 'chrome') {
    const created = await send('Target.createTarget', { url: 'about:blank' }, null);
    sid = (await send('Target.attachToTarget', { targetId: created.result.targetId, flatten: true }, null)).result.sessionId;
  }
  await send('Page.enable');
  const t0 = Date.now();
  await send('Page.navigate', { url: 'https://bot.sannysoft.com/' });
  for (let i = 0; i < 200; i++) {
    const r = await send('Runtime.evaluate', { expression: 'document.readyState', returnByValue: true });
    if (r.result && r.result.result && r.result.result.value === 'complete') break;
    await sleep(150);
  }
  await sleep(9000);
  const r = await send('Runtime.evaluate', { expression: readFileSync(new URL('./sanny.js', import.meta.url), 'utf8'), returnByValue: true });
  const v = r.result.exceptionDetails ? { error: JSON.stringify(r.result.exceptionDetails).slice(0, 500) } : JSON.parse(r.result.result.value);
  writeFileSync(outPath, JSON.stringify({ label, ms: Date.now() - t0, url: (await send('Runtime.evaluate', { expression: 'location.href', returnByValue: true })).result.result.value, ...v }, null, 1));
  console.log(`[${label}] rows=${(v.rows || []).length} bad=${JSON.stringify(v.bad)} classes=${JSON.stringify(v.classes)} url-written=${outPath}`);
  ws.close();
} finally { if (child) { child.kill('SIGTERM'); await sleep(300); try { child.kill('SIGKILL'); } catch {} } }
process.exit(0);
