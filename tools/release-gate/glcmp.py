#!/usr/bin/env python3
"""WebGL surface comparison: glprobe2 JSON from stock Chrome, the pre-merge
binary and the candidate. usage: glcmp.py glprobe2-chrome.json glprobe2-pre.json glprobe2-new.json

Every key is classified:
  ==chrome   candidate now answers exactly what Chrome answers
  identity   differs from Chrome only in the claimed GPU/values the profile pins
  gap        pre-existing divergence that is NOT fixed by this change (disclosed)
  REGRESSION answered like Chrome before, differently now  -> fails the gate
"""
import json, sys

def load(p):
    t = open(p).read()
    return json.loads(t[t.index('{'):])

c, p, n = (load(a) for a in sys.argv[1:4])
red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'
ok = True
# keys whose *value* is the claimed GPU / pinned profile rather than a shape fact
IDENTITY = {'unmasked_after', 'vendor_after'}
# keys where the reference stock Chrome answers with another GPU's numbers
IDENTITY_SUB = {'maxTex', 'maxCube', 'maxRB', 'samples', 'sampleBuffers', 'maxSamples', 'maxFragUni', 'gl2only', 'viewport', 'point', 'line'}
# pre-existing gaps disclosed in SUPPORT-MATRIX.md: [unchanged pre->new] is the gate
GAP_SUB = {'errors', 'extInfo', 'state', 'maxCombined', 'maxVertexAttribs', 'maxVertUni', 'maxVary'}

def cmp_section(sec, csec, psec, nsec, path):
    global ok
    stats = {'==chrome': 0, 'identity': 0, 'gap': 0, 'REGRESSION': 0, 'fixed': 0}
    print(f"--- {path}")
    keys = list(csec.keys()) if isinstance(csec, dict) else []
    for k in keys:
        a, b, d = csec.get(k), psec.get(k), nsec.get(k)
        A, B, D = json.dumps(a), json.dumps(b), json.dumps(d)
        if D == A:
            cls = '==chrome'; stats[cls] += 1
            tag = grn + '==chrome' + off
        elif k in IDENTITY or (path == 'gl2' and k == 'gl2only' and False):
            cls = 'identity'; stats[cls] += 1; tag = yel + 'identity' + off
        elif isinstance(a, dict) and isinstance(d, dict):
            # partial: per-subkey
            subs = [(sk, json.dumps(a.get(sk)), json.dumps(b.get(sk)) if isinstance(b, dict) else None, json.dumps(d.get(sk))) for sk in a]
            eq = sum(1 for s in subs if s[3] == s[1])
            worse = [s[0] for s in subs if (b is None or s[2] == s[1]) and s[3] != s[1]]   # was == chrome, no longer
            better = [s[0] for s in subs if s[3] == s[1] and s[2] != s[1]]
            if worse:
                cls = 'REGRESSION'; tag = red + 'REGRESSION' + off
            elif better:
                cls = 'fixed'; tag = grn + f'fixed ({len(better)} sub-key(s) now == chrome: {better})' + off
            elif k in IDENTITY_SUB:
                cls = 'identity'; tag = yel + f'identity ({eq}/{len(subs)} sub-keys == chrome; other GPU)' + off
            elif k in GAP_SUB:
                cls = 'gap'; tag = yel + f'gap ({eq}/{len(subs)} sub-keys == chrome; disclosed)' + off
            else:
                cls = 'gap'; tag = yel + f'gap ({eq}/{len(subs)} sub-keys == chrome)' + off
            stats[cls] += 1
        else:
            if b is not None and B == A:
                cls = 'REGRESSION'; tag = red + 'REGRESSION' + off
            elif k in IDENTITY_SUB:
                cls = 'identity'; tag = yel + 'identity' + off
            else:
                cls = 'gap'; tag = yel + 'gap' + off
            stats[cls] += 1
        ok &= cls != 'REGRESSION'
        if cls not in ('==chrome',):
            print(f"  [{tag}] {k}\n       chrome: {A[:300]}\n       pre   : {B[:300]}\n       new   : {D[:300]}")
        elif B != A:
            stats['fixed'] += 1
            print(f"  [{grn}==chrome{off}] {k}  (pre-merge differed: {B[:110]})")
    print(f"  {path}: " + ', '.join(f'{k}={v}' for k, v in stats.items()))
    return stats

total = {}
for sec in ['gl1', 'gl2']:
    if isinstance(c[sec], str):
        print(sec, c[sec]); continue
    for k, v in cmp_section(sec, c[sec], p[sec], n[sec], sec).items():
        total[k] = total.get(k, 0) + v
print('--- window globals / prototype surface')
for k in ['globals', 'protoMembers']:
    A, B, D = json.dumps(c[k]), json.dumps(p[k]), json.dumps(n[k])
    print(f"  chrome: {A}\n  pre   : {B}\n  new   : {D}")
    if D == A:
        total['==chrome'] += 1; print(f"  [{grn}==chrome{off}] {k}")
    elif B == A:
        total['REGRESSION'] += 1; ok = False; print(f"  [{red}REGRESSION{off}] {k}")
    else:
        total['gap'] += 1; print(f"  [{yel}gap{off}] {k} (disclosed)")
print()
print('TOTAL: ' + ', '.join(f'{k}={v}' for k, v in sorted(total.items())))
print(f"{grn}WEBGL GATE PASSED (no answer that matched Chrome before differs now){off}" if ok else f"{red}WEBGL REGRESSION{off}")
sys.exit(0 if ok else 1)
