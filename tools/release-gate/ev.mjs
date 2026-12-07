// ad-hoc CDP evaluate against a StealthPanda binary (session-local).
// usage: node ev.mjs <binary> <url> <expressionFile> [port]
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { readFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';

const [binary, url, exprFile, portArg] = process.argv.slice(2);
const port = Number(portArg || 9383);
async function waitJson(u, tries = 160) {
  for (let i = 0; i < tries; i++) { try { const r = await fetch(u); if (r.ok) return await r.json(); } catch {} await sleep(100); }
  throw new Error('endpoint not up: ' + u);
}
let wsUrl = `ws://127.0.0.1:${port}/`;
let child;
if (binary === 'chrome') {
  const chrome = process.env.CHROME_BIN ?? '/opt/google/chrome/chrome';
  const dir = mkdtempSync(`${tmpdir()}/sp-gate-chrome-`);
  child = spawn(chrome, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, '--no-first-run', '--no-default-browser-check', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', 'about:blank'], { stdio: ['ignore', 'ignore', 'ignore'] });
  const list = await waitJson(`http://127.0.0.1:${port}/json/list`);
  wsUrl = list.find((t) => t.type === 'page').webSocketDebuggerUrl;
} else {
  child = spawn(binary, ['serve', '--port', String(port)], { stdio: ['ignore', 'ignore', 'ignore'] });
  await waitJson(`http://127.0.0.1:${port}/json/version`);
}
try {
  const ws = new WebSocket(wsUrl);
  await new Promise((res, rej) => { ws.onopen = res; ws.onerror = () => rej(new Error('ws error')); });
  let id = 0; const pending = new Map();
  ws.onmessage = (ev) => { const m = JSON.parse(ev.data); if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); p(m); } };
  const send = (method, params = {}, sessionId) => new Promise((res) => { const i = ++id; pending.set(i, res); const msg = { id: i, method, params }; if (sessionId) msg.sessionId = sessionId; ws.send(JSON.stringify(msg)); });
  let sid;
  if (binary !== 'chrome') {
    const created = await send('Target.createTarget', { url: 'about:blank' });
    const attached = await send('Target.attachToTarget', { targetId: created.result.targetId, flatten: true });
    sid = attached.result.sessionId;
  }
  await send('Page.navigate', { url }, sid);
  for (let i = 0; i < 100; i++) {
    const r = await send('Runtime.evaluate', { expression: 'document.readyState', returnByValue: true }, sid);
    if (r.result && r.result.result && r.result.result.value === 'complete') break;
    await sleep(100);
  }
  const r = await send('Runtime.evaluate', { expression: readFileSync(exprFile, 'utf8'), returnByValue: true, awaitPromise: true }, sid);
  if (r.result.exceptionDetails) console.log('EXCEPTION', JSON.stringify(r.result.exceptionDetails).slice(0, 600));
  else console.log(typeof r.result.result.value === 'string' ? r.result.result.value : JSON.stringify(r.result.result.value, null, 1));
  ws.close();
} finally {
  if (child) child.kill('SIGTERM'); await sleep(200); try { child.kill('SIGKILL'); } catch {}
}
process.exit(0);
