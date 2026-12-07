(() => {
  const out = {};
  const g1 = document.createElement('canvas').getContext('webgl'), g2 = document.createElement('canvas').getContext('webgl2');
  const p = (g, e) => { try { const v = g.getParameter(e); return v === null ? 'null' : (typeof v === 'object' ? Object.prototype.toString.call(v) + ':' + JSON.stringify(Array.from(v || [])) : (typeof v === 'boolean' ? 'bool:' + v : String(v))); } catch (e) { return 'throw:' + e.name; } };
  const err = (g) => { if (typeof g.getError !== 'function') return 'no-getError'; const e = g.getError(); return e + ' then ' + g.getError(); };
  for (const [n, g] of [['gl1', g1], ['gl2', g2]]) {
    if (!g) { out[n] = 'null'; continue; }
    const e0 = err(g);
    const before = [p(g, 0x9246), p(g, 0x9245)]; const errBefore = err(g);
    const exts = ['WEBGL_debug_renderer_info', 'WEBGL_lose_context', 'EXT_texture_filter_anisotropic', 'WEBGL_debug_shaders'];
    const extInfo = {};
    for (const x of exts) { const a = g.getExtension(x), b = g.getExtension(x); extInfo[x] = [typeof a, a === b, Object.prototype.toString.call(a), a && a.constructor && a.constructor.name].join(' '); }
    const after = [p(g, 0x9246), p(g, 0x9245)]; const errAfter = err(g);
    const bogus = [p(g, 0x1234), p(g, 0xDEADBEEF), p(g, 0)]; const errBogus = err(g);
    out[n] = {
      cls: g.constructor.name,
      version: p(g, g.VERSION), sl: p(g, g.SHADING_LANGUAGE_VERSION),
      unmasked_before: before, unmasked_after: after, vendor_after: p(g, 0x9245),
      errors: { initial: e0, beforeExt: errBefore, afterExt: errAfter, afterBogus: errBogus, afterBinding: (() => { const v = p(g, 0x8894); return v + ' err ' + err(g); })() },
      maxSamples: p(g, 36183),
      bogus,
      bits: { sub: p(g, g.SUBPIXEL_BITS), red: p(g, g.RED_BITS), green: p(g, g.GREEN_BITS), blue: p(g, g.BLUE_BITS), alpha: p(g, g.ALPHA_BITS), depth: p(g, g.DEPTH_BITS), stencil: p(g, g.STENCIL_BITS) },
      viewport: p(g, g.MAX_VIEWPORT_DIMS), point: p(g, g.ALIASED_POINT_SIZE_RANGE), line: p(g, g.ALIASED_LINE_WIDTH_RANGE),
      maxTex: p(g, g.MAX_TEXTURE_SIZE), maxCube: p(g, g.MAX_CUBE_MAP_TEXTURE_SIZE), maxRB: p(g, g.MAX_RENDERBUFFER_SIZE), samples: p(g, g.SAMPLES), sampleBuffers: p(g, g.SAMPLE_BUFFERS),
      state: { blend: p(g, g.BLEND), depthTest: p(g, g.DEPTH_TEST), depthWritemask: p(g, g.DEPTH_WRITEMASK), dither: p(g, g.DITHER), scissorTest: p(g, g.SCISSOR_TEST), cullFace: p(g, g.CULL_FACE), stencilTest: p(g, g.STENCIL_TEST), activeTexture: p(g, g.ACTIVE_TEXTURE) },
      consts: { sub: g.SUBPIXEL_BITS, stencil: g.STENCIL_BITS, maxRB: typeof g.MAX_RENDERBUFFER_SIZE, samples: typeof g.SAMPLES },
      extInfo,
      maxCombined: p(g, g.MAX_COMBINED_TEXTURE_IMAGE_UNITS), maxVertexAttribs: p(g, g.MAX_VERTEX_ATTRIBS), maxVertUni: p(g, g.MAX_VERTEX_UNIFORM_VECTORS), maxVary: p(g, g.MAX_VARYING_VECTORS), maxFragUni: p(g, g.MAX_FRAGMENT_UNIFORM_VECTORS),
    };
    if (g2 && n === 'gl2') out[n].gl2only = { maxSamples: p(g, g.MAX_SAMPLES), maxDrawBuffers: p(g, g.MAX_DRAW_BUFFERS), maxColorAttachments: p(g, g.MAX_COLOR_ATTACHMENTS), max3D: p(g, g.MAX_3D_TEXTURE_SIZE), maxArrayLayers: p(g, g.MAX_ARRAY_TEXTURE_LAYERS), maxTFAttribs: p(g, g.MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS), rasterizerDiscard: p(g, g.RASTERIZER_DISCARD), tfActive: p(g, g.TRANSFORM_FEEDBACK_ACTIVE), tfPaused: p(g, g.TRANSFORM_FEEDBACK_PAUSED) };
  }
  out.globals = ['WebGLDebugRendererInfo', 'WebGLLoseContext', 'WEBGLDebugRendererInfo', 'WEBGL_debug_renderer_info', 'WEBGL_lose_context'].map((k) => k + ':' + typeof window[k]).join(' ');
  out.protoMembers = { gl1: Object.getOwnPropertyNames(WebGLRenderingContext.prototype).length, gl2: Object.getOwnPropertyNames(WebGL2RenderingContext.prototype).length };
  out.worker = (() => { try {
    return 'pending';
  } catch (e) { return 'err:' + e.name; } })();
  return JSON.stringify(out, null, 1);
})()
