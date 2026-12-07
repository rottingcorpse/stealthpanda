(async () => {
  const code = `const oc = new OffscreenCanvas(8, 8); const g = oc.getContext('webgl');
    const out = { globals: ['WebGLDebugRendererInfo','WebGLLoseContext','WEBGLDebugRendererInfo','WEBGL_debug_renderer_info'].map(k => k + ':' + typeof self[k]).join(' ') };
    if (g) { out.cls = g.constructor.name; out.before = String(g.getParameter(0x9246)); const e = g.getExtension('WEBGL_debug_renderer_info'); out.extTag = Object.prototype.toString.call(e); out.same = e === g.getExtension('WEBGL_debug_renderer_info'); out.after = String(g.getParameter(e.UNMASKED_RENDERER_WEBGL)); out.maxSamples = String(g.getParameter(36183)); }
    postMessage(JSON.stringify(out));`;
  return await new Promise((resolve) => { const w = new Worker(URL.createObjectURL(new Blob([code], { type: 'application/javascript' }))); const t = setTimeout(() => resolve('timeout'), 8000); w.onmessage = (ev) => { clearTimeout(t); w.terminate(); resolve(String(ev.data)); }; w.onerror = (e) => { clearTimeout(t); resolve('worker-error:' + (e.message || '')); }; });
})()
