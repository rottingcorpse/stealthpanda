#!/usr/bin/env python3
"""Classify BladeBro differential-oracle battery captures with BladeBro's own
oracle.py (EXPECTED table + classify(), imported unmodified from the clone).

usage: oraclecmp.py stock.json pre.json post.json [post2.json ...]
"""
import json, sys, os

sys.path.insert(0, os.environ.get('BLADEBRO_DIR', '/tmp/opencode/bladebro-upstream') + '/tools/diff_oracle')
import oracle  # noqa: E402  (BladeBro tools/diff_oracle/oracle.py, unmodified)

def load(p):
    with open(p) as f:
        d = json.load(f)
    return d['map'], d

def compare(stock, subject):
    # verbatim logic of oracle.py main() for the agent lane
    keys = sorted(set(stock) | set(subject))
    ok, expected, divergent = [], [], []
    for k in keys:
        a, b = stock.get(k, '<missing>'), subject.get(k, '<missing>')
        if a == b:
            ok.append(k)
        else:
            reason = oracle.classify(k)
            if reason:
                expected.append((k, a, b, reason))
            else:
                divergent.append((k, a, b))
    return ok, expected, divergent

def main():
    red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'
    stock, sd = load(sys.argv[1])
    subjects = [load(p) for p in sys.argv[2:]]
    print(f"== BladeBro differential oracle (battery.js + native_behavior.js, unmodified) ==")
    print(f"stock: {sd['label']} ua={stock.get('ua')}")
    print(f"       inner={stock.get('innerW')}x{stock.get('innerH')} outer={stock.get('outerW')}x{stock.get('outerH')} avail={stock.get('availW')}x{stock.get('availH')} gl={stock.get('glUnmaskedRenderer')}")
    results = []
    for sub, d in subjects:
        ok, expected, divergent = compare(stock, sub)
        results.append((sub, d, ok, expected, divergent))
        print(f"subject [{d['label']}]: keys={len(set(stock) | set(sub))}  ok/identical={len(ok)}  expected={len(expected)}  divergent={len(divergent)}")
        for k, a, b in divergent:
            print(f"    {red}DIVERGENT{off} {k}\n        stock  : {str(a)[:150]}\n        subject: {str(b)[:150]}")
        exp_keys = [k for k, _, _, _ in expected]
        print(f"    expected (BladeBro EXPECTED table): {exp_keys}")
    ok = True
    base_sub, _, _, base_div = results[0][0], results[0][1], results[0][2], results[0][4]
    # 1.2.0 changes exactly these two probes, and only towards the stock answer
    INTENDED = {'gl1MaxSamples', 'gl1UnenabledRenderer'}
    for sub, d, _, _, div in results[1:]:
        changed = [k for k in sorted(set(base_sub) | set(sub)) if base_sub.get(k) != sub.get(k)]
        unintended = [k for k in changed if k not in INTENDED or sub.get(k) != stock.get(k)]
        cond = not unintended
        ok &= cond
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} oracle: only the two intended probes changed {results[0][1]['label']} -> {d['label']} (and each now equals stock): {changed if changed else 'none changed'}")
        for k in unintended[:40]:
            print(f"       UNINTENDED [{k}]\n         {results[0][1]['label']}: {str(base_sub.get(k))[:150]}\n         {d['label']}: {str(sub.get(k))[:150]}\n         stock: {str(stock.get(k))[:150]}")
        new_div = [k for k, _, _ in div if k not in {x for x, _, _ in base_div}]
        cond = not new_div
        ok &= cond
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} oracle: no new divergent probe vs stock ({d['label']}): {new_div or 'none new'}")
    # The reference stock baseline differs from the fork's pinned identity and
    # geometry by construction: Chrome 158 vs the claimed 157, BladeBro's
    # default 1600x900 stock window vs the pinned 1920x1080 framed window,
    # and the environment's RAM for deviceMemory. Any other divergent probe is
    # a real one.
    BASELINE = {'ua', 'uadFull', 'innerW', 'innerH', 'outerH', 'docClientH', 'visualH', 'dm'}
    for sub, d, _, _, div in results:
        real = [k for k, _, _ in div if k not in BASELINE]
        cond = not real
        if d is not results[0][1]:
            ok &= cond
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} oracle: no divergent probe outside the stock-baseline set for {d['label']}: {real or 'none'}  ({len(div) - len(real)} baseline: {[k for k, _, _ in div if k in BASELINE]})")
    print()
    print(f"{grn}ORACLE GATES PASSED{off}" if ok else f"{red}ORACLE GATE FAILURE(S){off}")
    sys.exit(0 if ok else 1)

main()
