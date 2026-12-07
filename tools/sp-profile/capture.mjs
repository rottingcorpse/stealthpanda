#!/usr/bin/env node
// STEALTHPANDA: Chrome identity capture.
//
// Samples a real Chrome/Chromium over CDP and emits the Zig capture that
// src/stealth/profile_data.zig is generated from. This is the missing piece
// that made "is our claimed identity current?" unanswerable from a clean
// checkout: the file's own header named instruments/sp_profile_dump.py, which
// was never committed, and the WebGL/TLS reference JSON were gitignored.
//
// Usage:
//   tools/sp-profile/capture.mjs --chrome /opt/google/chrome/chrome
//   tools/sp-profile/capture.mjs --chrome <bin> --write
//
//   --chrome <path>   browser binary (default: $CHROME_PATH, then well-known
//                     names on PATH, then /opt/google/chrome/chrome)
//   --write           rewrite src/stealth/profile_data.zig
//   --display         pass DISPLAY through (headful; gives the real UA and
//                     the real GPU). Without it we relaunch with
//                     --headless=new, which reports HeadlessChrome and
//                     SwiftShader.
//   --json <path>     also dump the raw capture
//
// Why headful matters: a headless sample tells you the *version-gated*
// surface but lies about two things — the UA brand ("HeadlessChrome") and
// the GPU. The extension lists differ per driver (SwiftShader exposes
// OVR_multiview2, Mesa/ANGLE does not, and vice versa), so a capture taken
// headless yields an extension list no real desktop Chrome ever ships.
//
// What it records: UA, userAgentData (brands, full version list, platform,
// architecture, bitness), the CDP Browser.getVersion stamps (V8 version and
// WebKit revision — Chrome reports the same revision in /json/version), and
// the navigation/image Accept values, all from one instance so they cannot
// disagree.

import http from 'node:http';
import net from 'node:net';
import { spawn } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, '..', '..');
const PROFILE_PATH = join(REPO, 'src', 'stealth', 'profile_data.zig');

// ---------------------------------------------------------------- arguments

function arg(name, fallback = null) {
  const i = process.argv.indexOf('--' + name);
  if (i === -1) return fallback;
  const next = process.argv[i + 1];
  return next && !next.startsWith('--') ? next : true;
}

const has = (name) => process.argv.includes('--' + name);

function findChrome() {
  const explicit = arg('chrome');
  if (explicit && explicit !== true) return explicit;
  if (process.env.CHROME_PATH) return process.env.CHROME_PATH;
  const candidates = [
    '/opt/google/chrome/chrome',
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
  ];
  for (const c of candidates) if (existsSync(c)) return c;
  throw new Error('no Chrome/Chromium found; pass --chrome <path> or set CHROME_PATH');
}

// ------------------------------------------------------------------ echoing

// A local origin that answers every subresource so the capture can record the
// Accept header for each destination type.
const PORT = await new Promise((resolve) => {
  const s = net.createServer();
  s.listen(0, '127.0.0.1', () => {
    const p = s.address().port;
    s.close(() => resolve(p));
  });
});

const recorded = new Map();
const server = http.createServer((req, res) => {
  const path = req.url.split('?')[0];
  if (!recorded.has(path)) recorded.set(path, { ...req.headers });
  if (path === '/style.css') {
    res.writeHead(200, { 'content-type': 'text/css' });
    res.end('body{color:red}');
  } else if (path === '/app.js') {
    res.writeHead(200, { 'content-type': 'application/javascript' });
    res.end('/* js */');
  } else if (path === '/pic.png') {
    res.writeHead(200, { 'content-type': 'image/png' });
    res.end(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==', 'base64'));
  } else if (path === '/api') {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end('{}');
  } else {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    res.end('<!doctype html><html><head><link rel="stylesheet" href="/style.css">' +
      '<script src="/app.js"></script></head><body><img src="/pic.png"><script>' +
      "fetch('/api');var x=new XMLHttpRequest();x.open('GET','/api?xhr');x.send();" +
      "var f=document.createElement('iframe');f.src='/api?iframe';document.body.appendChild(f);" +
      '</script></body></html>');
  }
});
await new Promise((r) => server.listen(PORT, '127.0.0.1', r));

// ------------------------------------------------------------------ browser

const chrome = findChrome();
const headful = has('display');
const profileDir = mkdtempSync(join(tmpdir(), 'sp-profile-'));
const flags = [
  '--remote-debugging-port=0',
  `--user-data-dir=${profileDir}`,
  '--no-first-run',
  '--no-default-browser-check',
  '--disable-extensions',
  '--no-sandbox',
  'about:blank',
];
if (!headful) flags.unshift('--headless=new');

const child = spawn(chrome, flags, {
  stdio: ['ignore', 'pipe', 'pipe'],
  env: { ...process.env, ...(headful && process.env.DISPLAY ? { DISPLAY: process.env.DISPLAY } : {}) },
});

// Chrome prints the endpoint to stderr as "DevTools listening on ws://…".
const wsUrl = await new Promise((resolve, reject) => {
  let buf = '';
  const timer = setTimeout(() => reject(new Error('timed out waiting for the DevTools endpoint')), 30000);
  const onData = (d) => {
    buf += d.toString();
    const m = buf.match(/DevTools listening on (ws:\/\/\S+)/);
    if (m) {
      clearTimeout(timer);
      resolve(m[1]);
    }
  };
  child.stderr.on('data', onData);
  child.stdout.on('data', onData);
  child.on('exit', (code) => reject(new Error(`browser exited early (${code})`)));
});

const port = new URL(wsUrl).port;
const getJson = (path) =>
  new Promise((resolve, reject) => {
    http.get(`http://127.0.0.1:${port}${path}`, (res) => {
      let b = '';
      res.on('data', (c) => (b += c));
      res.on('end', () => {
        try { resolve(JSON.parse(b)); } catch (e) { reject(new Error(b.slice(0, 200))); }
      });
    }).on('error', reject);
  });

const targets = await getJson('/json/list');
const page = targets.find((t) => t.type === 'page' && t.webSocketDebuggerUrl);
if (!page) throw new Error('no page target: ' + targets.map((t) => t.type).join(','));

class Cdp {
  constructor(url) {
    this.ws = new WebSocket(url);
    this.id = 0;
    this.pending = new Map();
    this.ws.addEventListener('message', (ev) => {
      const m = JSON.parse(ev.data);
      if (m.id && this.pending.has(m.id)) {
        const { resolve, reject } = this.pending.get(m.id);
        this.pending.delete(m.id);
        m.error ? reject(new Error(JSON.stringify(m.error))) : resolve(m.result);
      }
    });
  }
  ready() {
    return new Promise((res, rej) => {
      this.ws.addEventListener('open', res, { once: true });
      this.ws.addEventListener('error', rej, { once: true });
    });
  }
  send(method, params = {}) {
    const id = ++this.id;
    this.ws.send(JSON.stringify({ id, method, params }));
    return new Promise((resolve, reject) => this.pending.set(id, { resolve, reject }));
  }
  close() { this.ws.close(); }
}

const cdp = new Cdp(page.webSocketDebuggerUrl);
await cdp.ready();
await cdp.send('Page.enable');
await cdp.send('Page.navigate', { url: `http://127.0.0.1:${PORT}/` });
await new Promise((r) => setTimeout(r, 2500));

const EXPR = `(async () => {
  const h = await navigator.userAgentData.getHighEntropyValues(
    ['architecture','bitness','brands','fullVersionList','model','mobile','platform','platformVersion','uaFullVersion','wow64']);
  const gl = (type) => {
    const c = document.createElement('canvas');
    const ctx = c.getContext(type);
    if (!ctx) return { extensions: [] };
    const out = { extensions: ctx.getSupportedExtensions() };
    const dbg = ctx.getExtension('WEBGL_debug_renderer_info');
    if (dbg) out.renderer = ctx.getParameter(dbg.UNMASKED_RENDERER_WEBGL);
    return out;
  };
  return JSON.stringify({
    ua: navigator.userAgent,
    uad: h,
    platform: navigator.platform,
    webdriver: navigator.webdriver,
    webgl1: gl('webgl'),
    webgl2: gl('webgl2'),
  });
})()`;

const evaluated = await cdp.send('Runtime.evaluate', { expression: EXPR, awaitPromise: true, returnByValue: true });
if (evaluated.exceptionDetails) throw new Error(JSON.stringify(evaluated.exceptionDetails));
const identity = JSON.parse(evaluated.result.value);

const bg = await (async () => {
  const v = await getJson('/json/version');
  const ws = new WebSocket(v.webSocketDebuggerUrl);
  await new Promise((res, rej) => {
    ws.addEventListener('open', res, { once: true });
    ws.addEventListener('error', rej, { once: true });
  });
  const result = await new Promise((resolve) => {
    ws.addEventListener('message', (ev) => resolve(JSON.parse(ev.data)), { once: true });
    ws.send(JSON.stringify({ id: 1, method: 'Browser.getVersion', params: {} }));
  });
  ws.close();
  return { json: v, getVersion: result.result };
})();

const capture = {
  chrome: bg.json.Browser,
  ua: identity.ua,
  uad: identity.uad,
  platform: identity.platform,
  webdriver: identity.webdriver,
  v8: bg.getVersion.jsVersion,
  revision: bg.getVersion.revision,
  webkit: bg.json['WebKit-Version'],
  accepts: {
    document: recorded.get('/')?.accept ?? null,
    image: recorded.get('/pic.png')?.accept ?? null,
    style: recorded.get('/style.css')?.accept ?? null,
    script: recorded.get('/app.js')?.accept ?? null,
    fetch: recorded.get('/api')?.accept ?? null,
  },
  webgl1: identity.webgl1,
  webgl2: identity.webgl2,
};

child.kill('SIGTERM');
server.close();

// ------------------------------------------------------------------ output

const jsonPath = arg('json');
if (jsonPath && jsonPath !== true) writeFileSync(jsonPath, JSON.stringify(capture, null, 2) + '\n');

function brandRows(list, key) {
  return list.map((b) => `    .{ "${b.brand}", "${b[key]}" },`).join('\n');
}

const zig = `// GENERATED by tools/sp-profile/capture.mjs — DO NOT EDIT BY HAND.
// Regenerate: node tools/sp-profile/capture.mjs --chrome <binary> --write
// (see tools/sp-profile/README.md)
//
// Capture: ${capture.chrome} (${has('display') ? 'headful' : 'headless'}), taken ${new Date().toISOString().slice(0, 10)}.
// Source of truth for every version-bearing value the fork claims: the UA,
// the client-hint brands, the CDP V8/WebKit stamps, and the navigation /
// image Accept strings. The identity coherence tests in
// src/stealth/identity.zig fail the build if a surface drifts from this file.
//
// WebGL extension lists deliberately live in src/stealth/gl_profile.zig, not
// here: that module is what the contexts actually answer, and a second copy
// in generated data is how the fork ended up with two disagreeing lists.

pub const user_agent = "${capture.ua}";
pub const ua_full_version = "${capture.uad.uaFullVersion}";

// Chrome's User-Agent Client Hints brand list, in Chrome's order. Desktop
// Chrome ships three: Chromium, the GREASE entry, and the product brand. A
// list that omits the product brand pairs a \`Google Chrome\` UA with a
// Chromium-only hint list, which no real Chrome does.
pub const brands_major = [_]Brand{
${capture.uad.brands.map((b) => `    .{ .brand = "${b.brand}", .major = "${b.version}" },`).join('\n')}
};
pub const brands_full_versions = [_]BrandFull{
${brandRows(capture.uad.fullVersionList, 'version')}
};

// CDP Browser.getVersion stamps: the V8 version, and the WebKit revision
// Chrome reports as both Browser.getVersion.revision and the hash inside
// /json/version's WebKit-Version.
pub const js_version = "${capture.v8}";
pub const webkit_revision = "${capture.revision}";

// Per-destination Accept values, measured from the same capture.
pub const accept_document: [:0]const u8 = "${capture.accepts.document}";
pub const accept_image: [:0]const u8 = "${capture.accepts.image}";

pub const Brand = struct { brand: [:0]const u8, major: [:0]const u8 };
pub const BrandFull = [2][:0]const u8;
`;

if (has('write')) {
  writeFileSync(PROFILE_PATH, zig);
  console.log(`wrote ${PROFILE_PATH}`);
} else {
  console.log(zig);
}

// A capture that was headless still produces valid version data but the UA
// brand is wrong, so say so loudly rather than letting it land silently.
if (!has('display')) {
  console.error(`warning: headless capture — the UA says "HeadlessChrome" and the GPU is SwiftShader.
  Re-run with DISPLAY set and --display for a headful (real-UA, real-GPU) capture.`);
}
