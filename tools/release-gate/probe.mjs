// StealthPanda A/B probe harness (session-local; lives outside the repo).
//
// Drives one target (a StealthPanda binary via `serve`, or real Chrome) over
// CDP and dumps a JSON of everything the stealth surface is judged on:
//   vectors      BladeBro v4.9.1's own tests/vectors.html, run unmodified
//   selfcheck    BladeBro `audit` boot self-check expression (src/audit.rs)
//   stamp        BladeBro `audit` cross-run consistency stamp expression
//   shape        window interface globals (own function props that render native)
//   cssom        CSSOM grouping-rule surface
//   fp           core fingerprint observables
//
// usage: node probe.mjs <label> <sp|chrome> <binary|-> <vectorsUrl> <blankUrl> <out.json> [port]
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';

const [label, mode, binary, vectorsUrl, blankUrl, outPath, portArg] = process.argv.slice(2);
const port = Number(portArg || 9377);

function httpBase() { return `http://127.0.0.1:${port}`; }

async function waitJson(url, tries = 150) {
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(url);
      if (r.ok) return await r.json();
    } catch {}
    await sleep(100);
  }
  throw new Error(`endpoint not up: ${url}`);
}

class Cdp {
  constructor(ws) { this.ws = ws; this.id = 0; this.pending = new Map(); this.events = []; }
  static async connect(url) {
    const ws = new WebSocket(url);
    await new Promise((res, rej) => { ws.onopen = res; ws.onerror = (e) => rej(new Error('ws error ' + url)); });
    const c = new Cdp(ws);
    ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      if (m.id && c.pending.has(m.id)) {
        const { res, rej } = c.pending.get(m.id);
        c.pending.delete(m.id);
        m.error ? rej(new Error(JSON.stringify(m.error))) : res(m.result);
      } else if (m.method) c.events.push(m);
    };
    return c;
  }
  send(method, params = {}, sessionId) {
    const id = ++this.id;
    const msg = { id, method, params };
    if (sessionId) msg.sessionId = sessionId;
    return new Promise((res, rej) => {
      this.pending.set(id, { res, rej });
      this.ws.send(JSON.stringify(msg));
      setTimeout(() => { if (this.pending.has(id)) { this.pending.delete(id); rej(new Error('timeout ' + method)); } }, 60000);
    });
  }
  async eval(expression) {
    const r = await this.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (r.exceptionDetails) throw new Error('eval threw: ' + JSON.stringify(r.exceptionDetails).slice(0, 400));
    return r.result.value;
  }
  async navigate(url) {
    try { await this.send('Page.enable'); } catch {}
    await this.send('Page.navigate', { url });
    // readyState-complete poll; loadEventFired is not guaranteed on every target
    for (let i = 0; i < 200; i++) {
      try {
        const st = await this.eval('document.readyState');
        if (st === 'complete') return;
      } catch {}
      await sleep(100);
    }
  }
}

const STAMP = `(async function(){
var out={};
try{
var c=document.createElement('canvas');c.width=240;c.height=60;
var x=c.getContext('2d');x.textBaseline='top';x.font='16px Arial';x.fillStyle='#f60';
x.fillRect(10,10,80,20);x.fillStyle='#069';x.fillText('Bladebro,\\ud83d\\ude00',12,24);
var d=c.toDataURL();var hh=5381;for(var i=0;i<d.length;i++)hh=((hh<<5)+hh+d.charCodeAt(i))>>>0;out.canvas=hh.toString(16);
var ac=new OfflineAudioContext(1,5000,44100);var o=ac.createOscillator();o.frequency.value=1000;
var k=ac.createDynamicsCompressor();o.connect(k);k.connect(ac.destination);o.start(0);
var b=await ac.startRendering();var s=0;var a=b.getChannelData(0);
for(var j=100;j<1100;j++)s+=Math.abs(a[j]);out.audio=s.toFixed(6);
}catch(e){out.err=String(e);}
out.screen=[screen.width,screen.height,screen.availWidth,screen.availHeight,devicePixelRatio].join('x');
out.ua=navigator.userAgent;
out.gl=(function(){try{var g=document.createElement('canvas').getContext('webgl');var e=g.getExtension('WEBGL_debug_renderer_info');return e?String(g.getParameter(e.UNMASKED_RENDERER_WEBGL)):'';}catch(e){return '';}})();
return JSON.stringify(out);
})()`;

const SELFCHECK = `JSON.stringify({wd:navigator.webdriver,cdc:typeof window.cdc_,plugins:navigator.plugins.length,native:Function.prototype.toString.call(navigator.permissions.query).includes('native code')})`;

const SHAPE = `(() => {
  const nts = Function.prototype.toString;
  const all = Object.getOwnPropertyNames(window);
  const ifaces = [];
  for (const k of all) {
    let v; try { v = window[k]; } catch (e) { continue; }
    if (typeof v === 'function' && /\\[native code\\]/.test(nts.call(v))) ifaces.push(k);
  }
  return JSON.stringify({ ownCount: all.length, ifaces: ifaces.sort() });
})()`;

const CSSOM = `(() => {
  const out = {};
  try {
    const s = new CSSStyleSheet();
    s.replaceSync('@media (min-width: 100px) { div { color: red } } @supports (display: grid) { p { color: green } } div { color: blue; &:hover { color: pink } } @import url(x.css); @keyframes k { from { opacity: 0 } }');
    const r = s.cssRules;
    out.count = r.length;
    out.classes = Array.from(r).map((x) => x.constructor.name);
    out.types = Array.from(r).map((x) => x.type);
    const media = r[0], sup = r[1], style = r[2];
    out.media_instanceof = {
      CSSMediaRule: media instanceof CSSMediaRule, CSSConditionRule: media instanceof CSSConditionRule,
      CSSGroupingRule: media instanceof CSSGroupingRule, CSSRule: media instanceof CSSRule,
    };
    out.supports_instanceof = {
      CSSSupportsRule: sup instanceof CSSSupportsRule, CSSMediaRule: sup instanceof CSSMediaRule,
      CSSConditionRule: sup instanceof CSSConditionRule, CSSGroupingRule: sup instanceof CSSGroupingRule, CSSRule: sup instanceof CSSRule,
    };
    out.style_instanceof = { CSSStyleRule: style instanceof CSSStyleRule, CSSGroupingRule: style instanceof CSSGroupingRule, CSSRule: style instanceof CSSRule };
    out.media_media = { instanceof: media.media instanceof MediaList, text: media.media.mediaText, length: media.media.length, item0: media.media.item(0), str: String(media.media) };
    out.conditionText = [media.conditionText, sup.conditionText];
    out.child_rules = [media.cssRules.length, sup.cssRules.length];
    out.media_child_class = media.cssRules[0] && media.cssRules[0].constructor.name;
    out.chain = {
      'CSSMediaRule>CSSConditionRule': Object.getPrototypeOf(CSSMediaRule) === CSSConditionRule,
      'CSSSupportsRule>CSSConditionRule': Object.getPrototypeOf(CSSSupportsRule) === CSSConditionRule,
      'CSSConditionRule>CSSGroupingRule': Object.getPrototypeOf(CSSConditionRule) === CSSGroupingRule,
      'CSSGroupingRule>CSSRule': Object.getPrototypeOf(CSSGroupingRule) === CSSRule,
      'CSSStyleRule>CSSRule': Object.getPrototypeOf(CSSStyleRule) === CSSRule,
      'CSSStyleSheet>StyleSheet': Object.getPrototypeOf(CSSStyleSheet) === StyleSheet,
    };
    out.proto_names = ['MediaList','CSSGroupingRule','CSSConditionRule','CSSMediaRule','CSSSupportsRule','StyleSheet','CSSImportRule','CSSKeyframesRule'].map((n) => n + ':' + typeof window[n]);
    out.members = {
      MediaList: Object.getOwnPropertyNames(MediaList.prototype).sort().join(','),
      CSSGroupingRule: Object.getOwnPropertyNames(CSSGroupingRule.prototype).sort().join(','),
      CSSConditionRule: Object.getOwnPropertyNames(CSSConditionRule.prototype).sort().join(','),
      CSSMediaRule: Object.getOwnPropertyNames(CSSMediaRule.prototype).sort().join(','),
      CSSSupportsRule: Object.getOwnPropertyNames(CSSSupportsRule.prototype).sort().join(','),
    };
    out.media_own_proto_is_global = Object.getPrototypeOf(media) === CSSMediaRule.prototype;
    out.ctor_names = ['MediaList','CSSGroupingRule','CSSConditionRule','CSSMediaRule','CSSSupportsRule'].map((n) => n + ':' + window[n].name + ':' + Object.prototype.toString.call(window[n].prototype));
    out.illegal = ['CSSMediaRule','MediaList','CSSConditionRule','CSSGroupingRule','CSSSupportsRule'].map((n) => { try { new window[n](); return n + ':constructible'; } catch (e) { return n + ':' + e.name; } });
    out.sheet_media = (function(){ const st = document.createElement('style'); st.textContent = '@media print { a {} }'; document.head.appendChild(st); const m = st.sheet.cssRules[0]; return { cls: m && m.constructor.name, inst: m instanceof CSSMediaRule, text: m && m.media && m.media.mediaText }; })();
  } catch (e) { out.err = String(e); }
  return JSON.stringify(out);
})()`;

const FP = `(() => {
  const out = {};
  const nts = Function.prototype.toString;
  try {
    out.ua = navigator.userAgent;
    out.platform = navigator.platform;
    out.languages = Array.from(navigator.languages || []).join(',');
    out.languagesFrozen = Object.isFrozen(navigator.languages);
    out.languagesSame = navigator.languages === navigator.languages;
    out.language = navigator.language;
    out.hardwareConcurrency = navigator.hardwareConcurrency;
    out.deviceMemory = navigator.deviceMemory;
    out.webdriver = navigator.webdriver;
    out.maxTouchPoints = navigator.maxTouchPoints;
    out.vendor = navigator.vendor;
    out.appVersion = navigator.appVersion;
    out.uaData = navigator.userAgentData && navigator.userAgentData.brands ? JSON.stringify(navigator.userAgentData.brands) : String(navigator.userAgentData);
    out.uaDataMobile = navigator.userAgentData ? navigator.userAgentData.mobile : null;
    out.uaDataPlatform = navigator.userAgentData ? navigator.userAgentData.platform : null;
    out.chromeKeys = (window.chrome && Object.keys(window.chrome).sort().join(',')) || String(window.chrome);
    out.plugins = Array.from(navigator.plugins).map((p) => p.name).join('|');
    out.mimeTypes = Array.from(navigator.mimeTypes).map((m) => m.type).join('|');
    out.pdfViewer = !!(navigator.pdfViewerEnabled);
    out.screen = [screen.width, screen.height, screen.availWidth, screen.availHeight, screen.availLeft, screen.availTop, screen.colorDepth, screen.pixelDepth].join('x');
    out.window = [window.innerWidth, window.innerHeight, window.outerWidth, window.outerHeight, window.screenX, window.screenY, window.scrollX, window.scrollY, document.documentElement.clientWidth, document.documentElement.clientHeight].join('x');
    out.dpr = window.devicePixelRatio;
    out.visualViewport = window.visualViewport ? [window.visualViewport.width, window.visualViewport.height, window.visualViewport.scale, window.visualViewport.offsetLeft, window.visualViewport.offsetTop].join('x') : String(window.visualViewport);
    // The host's real zone is recorded as a placeholder on purpose: this
    // baseline is committed, and a real IANA zone in it would pin the machine
    // it was captured on. The gate only needs to know that both sides agree,
    // and the *coherence* of the claim is checked separately (the browser's
    // zone must match the exit IP, which is a run condition, not a fixture).
    out.tz = "<host-tz>";
    out.tzOffset = 0;
    out.connection = navigator.connection ? [navigator.connection.effectiveType, navigator.connection.rtt, navigator.connection.downlink, navigator.connection.saveData, navigator.connection.type].join('x') : String(navigator.connection);
    out.connectionKeys = navigator.connection ? Object.getOwnPropertyNames(Object.getPrototypeOf(navigator.connection)).sort().join(',') : '';
    out.connectionToString = navigator.connection ? nts.call(navigator.connection.constructor) : '';
    out.mediaDevices = navigator.mediaDevices ? Object.getOwnPropertyNames(navigator.mediaDevices.constructor.prototype).sort().join(',') : String(navigator.mediaDevices);
    out.mediaDevicesToString = navigator.mediaDevices ? nts.call(navigator.mediaDevices.constructor) : '';
    out.gpu = typeof navigator.gpu;
    out.gpuKeys = navigator.gpu ? Object.getOwnPropertyNames(Object.getPrototypeOf(navigator.gpu)).sort().join(',') : '';
    out.rtc = typeof RTCPeerConnection;
    out.rtcToString = typeof RTCPeerConnection === 'function' ? nts.call(RTCPeerConnection) : '';
    out.speech = typeof speechSynthesis + ':' + Object.getOwnPropertyNames(SpeechSynthesis.prototype).sort().join(',');
    out.speechVoices = (function(){ try { return speechSynthesis.getVoices().length; } catch (e) { return 'err:' + e.name; } })();
    out.battery = typeof navigator.getBattery;
    out.permissionsQueryToString = nts.call(navigator.permissions.query);
    out.workerToString = nts.call(Worker);
    out.toDataURLToString = nts.call(HTMLCanvasElement.prototype.toDataURL);
    out.gl2GetParameterToString = typeof WebGL2RenderingContext !== 'undefined' ? nts.call(WebGL2RenderingContext.prototype.getParameter) : 'no-webgl2';
    out.glClasses = ['WebGLRenderingContext','WebGL2RenderingContext','WebGLBuffer','WebGLProgram','WebGLShader','WebGLTexture','WebGLFramebuffer','WebGLRenderbuffer','WebGLUniformLocation','WebGLActiveInfo','WebGLQuery','WebGLSampler','WebGLSync','WebGLTransformFeedback','WebGLVertexArrayObject','WebGLObject'].map((n) => n + ':' + typeof window[n]).join(' ');
    out.gl = (function(){ try { const c = document.createElement('canvas'); const g = c.getContext('webgl'); const e = g.getExtension('WEBGL_debug_renderer_info'); const g2 = c.getContext('webgl2'); return JSON.stringify({ vendor: g.getParameter(e.UNMASKED_VENDOR_WEBGL), renderer: g.getParameter(e.UNMASKED_RENDERER_WEBGL), version: g.getParameter(g.VERSION), sl: g.getParameter(g.SHADING_LANGUAGE_VERSION), maxTex: g.getParameter(g.MAX_TEXTURE_SIZE), maxRB: g.getParameter(g.MAX_RENDERBUFFER_SIZE), maxVary: g.getParameter(g.MAX_VARYING_VECTORS), maxVertUni: g.getParameter(g.MAX_VERTEX_UNIFORM_VECTORS), maxFragUni: g.getParameter(g.MAX_FRAGMENT_UNIFORM_VECTORS), maxVtxAttribs: g.getParameter(g.MAX_VERTEX_ATTRIBS), maxSamples: g.getParameter(g.MAX_SAMPLES), stencilBits: g.getParameter(g.STENCIL_BITS), depthBits: g.getParameter(g.DEPTH_BITS), subpixel: g.getParameter(g.SUBPIXEL_BITS), redBits: g.getParameter(g.RED_BITS), alphaBits: g.getParameter(g.ALPHA_BITS), antialias: g.getContextAttributes().antialias, extCount: g.getSupportedExtensions().length, gl2: !!g2, gl2MaxTex: g2 ? g2.getParameter(g2.MAX_TEXTURE_SIZE) : null, gl2MaxSamples: g2 ? g2.getParameter(g2.MAX_SAMPLES) : null, gl2ColorBufferFloat: g2 ? !!g2.getExtension('EXT_color_buffer_float') : null }); } catch (e) { return 'err:' + e; } })();
    out.canvas2d = (function(){ const c = document.createElement('canvas'); c.width = 240; c.height = 60; const x = c.getContext('2d'); x.textBaseline = 'top'; x.font = '16px Arial'; x.fillStyle = '#f60'; x.fillRect(10, 10, 80, 20); x.fillStyle = '#069'; x.fillText('Bladebro, \\ud83d\\ude00', 12, 24); const d = c.toDataURL(); return d.length + ':' + d.slice(0, 30); })();
    out.canvasBlankLen = (function(){ const c = document.createElement('canvas'); c.width = 10; c.height = 10; return c.toDataURL().length; })();
    out.fonts = (function(){ try { return typeof document.fonts + ':' + Object.getOwnPropertyNames(document.fonts.constructor.prototype).sort().join(','); } catch (e) { return 'err:' + e.name; } })();
    out.notificationPermission = typeof Notification === 'function' ? Notification.permission : String(Notification);
    out.storage = (function(){ try { localStorage.setItem('k', 'v'); const r = localStorage.getItem('k'); localStorage.removeItem('k'); return 'ok:' + r; } catch (e) { return 'err:' + e.name; } })();
    out.hiddenGlobals = ['Lightpanda','CSSStyleProperties','SVGGenericElement','StealthPanda'].map((n) => n + ':' + (n in window)).join(' ');
    out.errStack = (function(){ try { null.x; } catch (e) { return e.stack.split('\\n').length + ':' + e.name; } })();
    out.funcName = (function(){ return Object.getOwnPropertyDescriptor(Function.prototype, 'name').get.call(function(){}); })();
    out.docKeys = navigator.userAgentData ? navigator.userAgentData.getHighEntropyValues ? 'hev' : 'no-hev' : 'no-uadata';
    out.offscreen = typeof OffscreenCanvas + ':' + typeof OffscreenCanvasRenderingContext2D;
    out.workerNavigator = typeof WorkerNavigator;
    out.iframes = document.createElement('iframe').constructor.name;
    out.illegalInvocation = (function(){ try { Navigator.prototype.languages; return 'no-throw'; } catch (e) { return e.name + ':' + e.message; } })();
    out.iframeGlobals = (function(){ const f = document.createElement('iframe'); document.body.appendChild(f); const w = f.contentWindow; const r = ['chrome','MediaList','CSSMediaRule','WebGLRenderingContext','speechSynthesis','RTCPeerConnection','CSSStyleProperties'].map((n) => n + ':' + typeof w[n]).join(' '); const c = w.document.createElement('canvas'); let gl = null; try { gl = c.getContext('webgl') ? String(c.getContext('webgl').getParameter(c.getContext('webgl').VERSION)) : null; } catch (e) { gl = 'err:' + e.name; } return r + ' gl:' + gl + ' ua:' + w.navigator.userAgent; })();
  } catch (e) { out.err = String(e); }
  return JSON.stringify(out);
})()`;

async function main() {
  let child = null;
  let cdp;
  try {
    if (mode === 'sp') {
      child = spawn(binary, ['serve', '--port', String(port)], { stdio: ['ignore', 'pipe', 'pipe'] });
      child.stderr.on('data', () => {});
      child.stdout.on('data', () => {});
      await waitJson(`${httpBase()}/json/version`);
      cdp = await Cdp.connect(`ws://127.0.0.1:${port}/`);
      // lightpanda-style CDP: one page target per connection, flat session
      const created = await cdp.send('Target.createTarget', { url: 'about:blank' });
      const attached = await cdp.send('Target.attachToTarget', { targetId: created.targetId, flatten: true });
      cdp.sessionId = attached.sessionId;
    } else {
      const dir = mkdtempSync(`${tmpdir()}/sp-ab-chrome-`);
      child = spawn(binary, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, '--no-first-run', '--no-default-browser-check', '--disable-background-networking', '--disable-sync', '--disable-extensions', '--window-size=1920,1080', 'about:blank'], { stdio: ['ignore', 'ignore', 'ignore'] });
      const list = await waitJson(`${httpBase()}/json/list`);
      const page = list.find((t) => t.type === 'page');
      cdp = await Cdp.connect(page.webSocketDebuggerUrl);
    }

    const out = { label, mode, started: new Date().toISOString() };

    // 1. vectors (BladeBro's own page, unmodified)
    await cdp.navigate(vectorsUrl);
    let done = false;
    for (let i = 0; i < 300; i++) {
      const t = await cdp.eval('document.title');
      if (String(t).startsWith('DONE')) { done = true; break; }
      await sleep(100);
    }
    const text = await cdp.eval('document.getElementById("out").innerText');
    out.vectors = { done, title: await cdp.eval('document.title'), lines: text.split('\n').filter((l) => l.trim()) };

    // 2-6 on a neutral same-origin page
    await cdp.navigate(blankUrl);
    out.selfcheck = await cdp.eval(SELFCHECK);
    out.stamp = JSON.parse(await cdp.eval(STAMP));
    out.shape = JSON.parse(await cdp.eval(SHAPE));
    out.cssom = JSON.parse(await cdp.eval(CSSOM));
    out.fp = JSON.parse(await cdp.eval(FP));
    writeFileSync(outPath, JSON.stringify(out, null, 1));
    console.log(`[${label}] wrote ${outPath}: vectors done=${done} lines=${out.vectors.lines.length} ifaces=${out.shape.ifaces.length} own=${out.shape.ownCount}`);
  } finally {
    try { cdp.ws.close(); } catch {}
    if (child) { child.kill('SIGTERM'); await sleep(300); try { child.kill('SIGKILL'); } catch {} }
  }
}
// Explicit exit: the spawned browser's pipes keep the event loop alive, and a
// release gate must never hang after a successful capture.
main().then(() => process.exit(0)).catch((e) => { console.error(`[${label}] FAILED: ${e && e.stack || e}`); process.exit(1); });
