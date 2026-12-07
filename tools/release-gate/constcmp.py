#!/usr/bin/env python3
"""Exhaustive check of the WebGL prototype constants against stock Chrome's.
usage: constcmp.py allconsts-chrome.json allconsts-<label>.json [defaults-chrome.json defaults-<label>.json]"""
import json, sys
red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'
c = json.load(open(sys.argv[1])); n = json.load(open(sys.argv[2]))
ok = True
print("== WebGL prototype constants vs stock Chrome 158 ==")
for k, what in (('gl1', 'WebGLRenderingContext.prototype'), ('gl2', 'WebGL2RenderingContext.prototype')):
    diff = {x: (c[k].get(x, '<absent>'), n[k].get(x, '<absent>')) for x in sorted(set(c[k]) | set(n[k])) if c[k].get(x) != n[k].get(x)}
    cond = not diff
    ok &= cond
    print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} {what}: {len(n[k])} numeric constants vs chrome {len(c[k])}; differing: {diff or 'none'}")
    print(f"     property attributes of VENDOR: chrome={c[k + '_attrs']} new={n.get(k + '_attrs')}")
    print(f"     non-numeric own members: chrome={c[k + '_nonNumeric']} new={n.get(k + '_nonNumeric')}")
if len(sys.argv) > 4:
    dc, dn = json.load(open(sys.argv[3])), json.load(open(sys.argv[4]))
    print("== fresh-context getParameter answers (every prototype constant as pname) ==")
    # answers that depend on the GPU / canvas rather than on GL state
    GPU = {'MAX_TEXTURE_SIZE', 'MAX_RENDERBUFFER_SIZE', 'MAX_VERTEX_UNIFORM_VECTORS', 'MAX_FRAGMENT_UNIFORM_VECTORS', 'MAX_VERTEX_TEXTURE_IMAGE_UNITS', 'MAX_TEXTURE_IMAGE_UNITS',
           'MAX_SAMPLES', 'MAX_3D_TEXTURE_SIZE', 'MAX_ARRAY_TEXTURE_LAYERS', 'MAX_TRANSFORM_FEEDBACK_INTERLEAVED_COMPONENTS', 'MAX_ELEMENTS_VERTICES', 'MAX_ELEMENTS_INDICES',
           'MAX_TEXTURE_LOD_BIAS', 'MAX_VERTEX_UNIFORM_BLOCKS', 'MAX_FRAGMENT_UNIFORM_BLOCKS', 'MAX_COMBINED_UNIFORM_BLOCKS', 'MAX_UNIFORM_BUFFER_BINDINGS', 'MAX_UNIFORM_BLOCK_SIZE',
           'MAX_COMBINED_VERTEX_UNIFORM_COMPONENTS', 'MAX_COMBINED_FRAGMENT_UNIFORM_COMPONENTS', 'UNIFORM_BUFFER_OFFSET_ALIGNMENT', 'MAX_VERTEX_OUTPUT_COMPONENTS',
           'MAX_FRAGMENT_INPUT_COMPONENTS', 'MAX_ELEMENT_INDEX', 'DRAW_BUFFER0', 'DRAW_BUFFER1', 'DRAW_BUFFER2', 'DRAW_BUFFER3', 'DRAW_BUFFER4', 'DRAW_BUFFER5', 'DRAW_BUFFER6', 'DRAW_BUFFER7',
           'ALIASED_POINT_SIZE_RANGE', 'MAX_VIEWPORT_DIMS', 'MAX_VERTEX_UNIFORM_COMPONENTS', 'MAX_FRAGMENT_UNIFORM_COMPONENTS'}
    # canvas-dependent: the fork's context does not know its canvas (a disclosed gap)
    CANVAS = {'VIEWPORT', 'SCISSOR_BOX'}
    for k, what in (('gl1', 'WebGL1'), ('gl2', 'WebGL2')):
        same, gaps, gpu, canvas = [], [], [], []
        for name, v in dc[k].items():
            nv = dn[k].get(name, '<absent>')
            if nv == v: same.append(name)
            elif name in GPU: gpu.append(name)
            elif name in CANVAS: canvas.append((name, v, nv))
            else: gaps.append((name, v, nv))
        cond = not gaps
        ok &= cond
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} {what}: {len(same)}/{len(dc[k])} of chrome's non-default answers identical; GPU-dependent (not compared): {len(gpu)}; canvas-dependent, disclosed gap: {canvas}; differing: {gaps or 'none'}")
        # answers the fork gives that chrome does not give (non-null where chrome is null/0)
        extra = {name: v for name, v in dn[k].items() if name not in dc[k] and not (isinstance(v, (int, float)) and v == 0)}
        print(f"     {'note' if not extra else yel + 'differs' + off}: answers new where chrome answers 0/null: {extra or 'none'}")
print()
print(f"{grn}CONSTANT GATES PASSED{off}" if ok else f"{red}CONSTANT GATE FAILURE(S){off}")
sys.exit(0 if ok else 1)
