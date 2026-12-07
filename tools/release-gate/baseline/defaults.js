(() => {
  const out = {};
  for (const [kind, k] of [['webgl', 'gl1'], ['webgl2', 'gl2']]) {
    const g = document.createElement('canvas').getContext(kind);
    const o = {};
    for (const n of Object.getOwnPropertyNames(Object.getPrototypeOf(g))) {
      let e; try { e = Object.getPrototypeOf(g)[n]; } catch (x) { continue; }
      if (typeof e !== 'number' || e < 0 || e > 0xFFFF) continue;
      let v; try { v = g.getParameter(e); } catch (x) { continue; }
      if (v === null || v === undefined) continue;
      if (typeof v === 'number' && v !== 0) o[n] = v;
      else if (typeof v === 'boolean' && v !== false) o[n] = v;
      else if (typeof v === 'object') o[n] = Object.prototype.toString.call(v) + ':' + Array.from(v).join(',');
      else if (typeof v === 'string') o[n] = v;
    }
    out[k] = o;
  }
  return JSON.stringify(out, null, 1);
})()
