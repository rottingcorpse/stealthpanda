#!/usr/bin/env python3
"""Detector gate for a RELEASE: bot.sannysoft.com rows, identity-aware.

`sannycmp.py` requires every row to be identical to the baseline, which is
right for an upstream merge. A milestone bump legitimately changes the UA row
(the claimed version is the thing being bumped), so this comparator:

  * normalizes the UA string in every row to a token, so version churn does
    not read as a detector regression;
  * requires every non-UA row to be identical to the baseline;
  * requires the same set of non-passing result cells — no new failure;
  * requires the UA row to actually carry the new claimed UA.

usage: sanny-release.py <baseline.json> <subject.json>
exit 0 only if the detector surface did not regress.
"""
import json, re, sys

red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'

UA_RE = re.compile(r'Mozilla/5\.0 \([^)]*\)[^<"]*Safari/537\.36')
HASH_RE = re.compile(r'Hash: -?\d+')
# V8 stack-depth counters jitter between runs (the fork's own note); compare
# presence, not value.
COUNTER_RE = re.compile(r'"(errorStacklength)": \d+')

# Rows this release deliberately moves, with the value it must move to.
# 1.3.5 reports the ANGLE form of UNMASKED_VENDOR_WEBGL ("Google Inc.
# (Intel)") instead of a bare "Intel"; the detector's row shows the change.
INTENDED_ROWS = {
    'WebGL Vendor': re.compile(r'WebGL Vendor = Google Inc\. \(Intel\)'),
}

def norm_row(r):
    r = UA_RE.sub('<UA>', r)
    r = HASH_RE.sub('Hash: #', r)
    r = COUNTER_RE.sub(r'"\1": #', r)
    r = re.sub(r'\s+', ' ', r).strip()
    # strip the harness's own class annotation: class churn is compared below
    return re.sub(r' \[[^]]*\]$', '', r)

def key(r):
    return norm_row(r).split(' = ')[0]

def main():
    base = json.load(open(sys.argv[1]))
    subj = json.load(open(sys.argv[2]))
    ok = True

    def gate(name, cond, detail):
        nonlocal ok
        ok &= bool(cond)
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} {name}: {detail}")

    b = {key(r): norm_row(r) for r in base.get('rows', [])}
    s = {key(r): norm_row(r) for r in subj.get('rows', [])}

    print("== bot.sannysoft.com (public detector) ==")
    print(f"  rows: baseline={len(b)} subject={len(s)}")

    missing = sorted(set(b) - set(s))
    added = sorted(set(s) - set(b))
    gate('same row set', not missing and not added,
         f"missing={missing or 'none'} added={added or 'none'}")

    diff = [k for k in sorted(set(b) & set(s)) if b[k] != s[k]]
    intended = [k for k in diff if k in INTENDED_ROWS]
    unintended = [k for k in diff if k not in INTENDED_ROWS]
    gate('every row identical (UA normalized)', not unintended, unintended or 'identical')
    for k in intended:
        gate(f'{k} moved to the intended value', INTENDED_ROWS[k].search(s[k]) is not None, s[k][:120])
    for k in unintended[:12]:
        print(f"       [{k}]\n         base   : {b[k][:170]}\n         subject: {s[k][:170]}")

    # No new failing/undefined/absent cells.
    bad_base = {k: v for k, v in base.get('classes', {}).items()
                if k not in ('result passed', 'passed')}
    bad_subj = {k: v for k, v in subj.get('classes', {}).items()
                if k not in ('result passed', 'passed')}
    gate('no new non-passing cell class', bad_subj == bad_base,
         f"baseline={bad_base} subject={bad_subj}")
    gate('no cell marked fail/undefined/missing/absent',
         not subj.get('bad'), subj.get('bad') or 'none')

    # The UA row must name the new claimed version, not silently keep the old.
    ua_rows = [r for r in subj.get('rows', []) if r.startswith('User Agent')]
    if ua_rows:
        m = UA_RE.search(ua_rows[0])
        claimed = m.group(0) if m else '<no UA>'
        ver = re.search(r'Chrome/(\d+)', claimed)
        prev_ua = [r for r in base.get('rows', []) if r.startswith('User Agent')]
        prev_ver = re.search(r'Chrome/(\d+)', prev_ua[0]) if prev_ua else None
        print(f"  {yel}note{off}: detector saw UA milestone "
              f"{prev_ver.group(1) if prev_ver else '?'} -> {ver.group(1) if ver else '?'}")
        if prev_ver and ver:
            gate('detector UA row moved to the new milestone',
                 ver.group(1) != prev_ver.group(1), claimed[:110])

    print()
    print(f"{grn}DETECTOR RELEASE GATES PASSED{off}" if ok else f"{red}DETECTOR RELEASE GATE FAILURE(S){off}")
    return 0 if ok else 1

sys.exit(main())
