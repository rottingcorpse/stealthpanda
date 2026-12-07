(() => {
  const out = {};
  for (const [k, P] of [['gl1', WebGLRenderingContext.prototype], ['gl2', WebGL2RenderingContext.prototype]]) {
    const names = Object.getOwnPropertyNames(P);
    out[k] = {};
    for (const n of names) { const d = Object.getOwnPropertyDescriptor(P, n); if (d && typeof d.value === 'number') out[k][n] = d.value; }
    out[k + '_attrs'] = Object.getOwnPropertyDescriptor(P, 'VENDOR');
    out[k + '_nonNumeric'] = names.filter((n) => { const d = Object.getOwnPropertyDescriptor(P, n); return !(d && typeof d.value === 'number'); }).length;
  }
  out.gl2proto_chain = Object.getPrototypeOf(WebGL2RenderingContext.prototype) === WebGLRenderingContext.prototype;
  return JSON.stringify(out);
})()
