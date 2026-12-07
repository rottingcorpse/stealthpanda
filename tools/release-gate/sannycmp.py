#!/usr/bin/env python3
"""Row-diff of two bot.sannysoft.com captures (sannyrun.mjs). Gates: same row set, same values, no new non-passing cell."""
import json, re, sys
a, b = (json.load(open(p)) for p in sys.argv[1:3])
red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'
def norm(d):
    # errorStacklength-style counters jitter in V8; compare presence only
    return {re.sub(r'\d{3,}', '#', r.split(' = ')[0]): re.sub(r'Hash: -?\d+', 'Hash: #', r) for r in d.get('rows', [])}
na, nb = norm(a), norm(b)
diff = [k for k in sorted(set(na) | set(nb)) if na.get(k) != nb.get(k)]
ok = True
print("== bot.sannysoft.com (public detector) ==")
print(f"  rows: pre={len(na)} new={len(nb)}  url new={b.get('url')}")
c1 = not diff; ok &= c1
print(f"  {grn if c1 else red}{'PASS' if c1 else 'FAIL'}{off} same rows, same answers pre->new: {diff or 'identical'}")
for k in diff[:10]:
    print(f"       [{k}]\n         pre: {str(na.get(k))[:160]}\n         new : {str(nb.get(k))[:160]}")
bad_classes = {k: v for k, v in b.get('classes', {}).items() if k not in ('result passed', 'passed')}
c2 = set(bad_classes) == set(k for k in a.get('classes', {}) if k not in ('result passed', 'passed')); ok &= c2
print(f"  {grn if c2 else red}{'PASS' if c2 else 'FAIL'}{off} cell classes: pre={a.get('classes')} new={b.get('classes')}")
c3 = not b.get('bad'); ok &= c3
print(f"  {grn if c3 else red}{'PASS' if c3 else 'FAIL'}{off} no cell marked fail/undefined/missing/absent: {b.get('bad') or 'none'}")
print()
print(f"{grn}DETECTOR GATES PASSED{off}" if ok else f"{red}DETECTOR GATE FAILURE(S){off}")
sys.exit(0 if ok else 1)
