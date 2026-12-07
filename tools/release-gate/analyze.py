#!/usr/bin/env python3
"""Compare probe.json captures: pre (pre-merge binary), post (post-merge
binary), chrome (real Chrome, reference).

usage: analyze.py pre.json post.json [chrome.json] [--verbose]
exit 0 when every regression gate holds, 1 otherwise.
"""
import json, sys

def load(p):
    with open(p) as f:
        return json.load(f)

def vectors(d):
    L = d['vectors']['lines']
    score = [l for l in L if l.startswith('SCORE:')]
    pas = [l for l in L if l.startswith('PASS ')]
    fail = [l for l in L if l.startswith('FAIL ')]
    name = lambda l: l.split(': ', 1)[0]
    return {'score': score[0] if score else '<none>', 'title': d['vectors']['title'],
            'pass': pas, 'fail': fail, 'names': {name(l) for l in pas + fail}}

def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    verbose = '--verbose' in sys.argv
    pre, post = load(args[0]), load(args[1])
    chrome = load(args[2]) if len(args) > 2 else None
    ok = True
    red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'

    def gate(name, cond, detail):
        nonlocal ok
        ok &= bool(cond)
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} {name}: {detail}")

    print("== BladeBro v4.9.1 vectors.html (unmodified) ==")
    vp, vo = vectors(pre), vectors(post)
    print(f"  pre : {vp['score']}  (title {vp['title']!r})")
    print(f"  post: {vo['score']}  (title {vo['title']!r})")
    if chrome:
        vc = vectors(chrome)
        print(f"  chr : {vc['score']}  (title {vc['title']!r})  [headless Chrome, informational]")
    gate('vectors post == 107/107', vo['score'] == 'SCORE: 107/107 pass', vo['score'])
    gate('vectors post FAIL set is empty', not vo['fail'], vo['fail'][:5])
    lost = vp['names'] - vo['names']
    gate('vectors: no vector lost pre->post', not lost, sorted(lost) or 'same vector set')
    newly_failing = [l for l in vo['fail'] if l.split(': ')[0] not in {x.split(': ')[0] for x in vp['fail']}]
    gate('vectors: no vector newly failing', not newly_failing, newly_failing or 'none')
    # PASS rows must be identical (details carry measured values)
    dp = {l.split(': ', 1)[0]: l for l in vp['pass']}
    do = {l.split(': ', 1)[0]: l for l in vo['pass']}
    drift = [k for k in dp if k in do and dp[k] != do[k]]
    print(f"  {'note' if not drift else yel + 'drift' + off}: PASS rows whose detail changed pre->post: {len(drift)}")
    for k in drift[:20]:
        print(f"     [{k}]\n       pre : {dp[k][:170]}\n       post: {do[k][:170]}")

    print("== BladeBro `audit` boot self-check ==")
    sp, so = json.loads(pre['selfcheck']), json.loads(post['selfcheck'])
    def sc_ok(s):
        return s['wd'] is False and s['cdc'] == 'undefined' and s['plugins'] > 0 and s['native'] is True
    print(f"  pre : {sp}\n  post: {so}")
    gate('selfcheck post passes every audit row', sc_ok(so), so)
    gate('selfcheck identical pre->post', sp == so, 'identical' if sp == so else 'CHANGED')

    print("== BladeBro `audit` consistency stamp ==")
    tp, to = pre['stamp'], post['stamp']
    for f in ['canvas', 'audio', 'screen', 'ua', 'gl']:
        gate(f'stamp.{f} stable pre->post', tp.get(f) == to.get(f), f"{to.get(f)!r}")
    if chrome:
        tc = chrome['stamp']
        print("  chrome (reference, headless): " + json.dumps(tc))
        for f in ['audio']:
            gate(f'stamp.{f} bit-identical to Chrome', to.get(f) == tc.get(f), f"post={to.get(f)} chrome={tc.get(f)}")

    print("== window interface shape ==")
    ip, io = set(pre['shape']['ifaces']), set(post['shape']['ifaces'])
    print(f"  interface globals: pre={len(ip)} post={len(io)} (own props pre={pre['shape']['ownCount']} post={post['shape']['ownCount']})")
    # 1.2.0 hides the WebGL extension interfaces: Chrome exposes none of them on window
    INTENDED_LOST = {'WEBGL_debug_renderer_info', 'WEBGL_lose_context', 'WEBGLDebugRendererInfo'}
    lost = ip - io
    gate('window: no interface global lost pre->post beyond the hidden WebGL extension interfaces', lost <= INTENDED_LOST, sorted(lost) or 'none lost')
    print(f"  {'note' if not (io - ip) else yel + 'new' + off}: globals added pre->post: {sorted(io - ip) or 'none'}")
    if chrome:
        ic = set(chrome['shape']['ifaces'])
        print(f"  chrome interface globals: {len(ic)}")
        fam = lambda n: n.startswith(('CSS', 'SVG', 'HTML', 'WebGL'))
        cp, co, cc = {n for n in ip if fam(n)}, {n for n in io if fam(n)}, {n for n in ic if fam(n)}
        print(f"  CSS*/SVG*/HTML*/WebGL* family: pre={len(cp)} post={len(co)} chrome={len(cc)}")
        miss = sorted(cc - co); extra = sorted(co - cc)
        print(f"  post vs chrome: missing={len(miss)} extra={len(extra)}")
        if verbose or miss or extra:
            print(f"     missing: {miss}")
            print(f"     extra  : {extra}")
        pm = sorted(cc - cp)
        gate('window: CSS/SVG/HTML/WebGL family missing set not grown', len(miss) <= len(pm), f"pre missing={len(pm)} post missing={len(miss)}")
        gate('window: 0 extra in family', not extra, extra or 'none')
        # pre-existing gaps vs the local Chrome build are reported, not gated:
        # the gate is that the merge does not grow them (row above)
        print(f"  {yel if miss else grn}note{off}: family globals chrome has and post lacks: {miss or 'none'}")
        allmiss = sorted(ic - io); allextra = sorted(io - ic)
        print(f"  all interfaces vs chrome: missing={len(allmiss)} extra={len(allextra)}")
        if verbose:
            print(f"     missing: {allmiss}")
            print(f"     extra  : {allextra}")
        hallmiss = sorted(ic - ip); hallextra = sorted(ip - ic)
        gate('window: missing set vs chrome not grown', len(allmiss) <= len(hallmiss), f"pre={len(hallmiss)} post={len(allmiss)}")
        gate('window: extra set vs chrome not grown', len(allextra) <= len(hallextra), f"pre={len(hallextra)} post={len(allextra)}")

    print("== CSSOM grouping-rule surface ==")
    cp, co = pre['cssom'], post['cssom']
    cc = chrome['cssom'] if chrome else None
    for k in sorted(set(cp) | set(co)):
        if cp.get(k) != co.get(k):
            print(f"  {yel}changed{off} {k}:\n       pre : {json.dumps(cp.get(k))[:230]}\n       post: {json.dumps(co.get(k))[:230]}")
    if cc:
        for k in sorted(set(cc) | set(co)):
            if cc.get(k) != co.get(k):
                print(f"  {yel}differs from chrome{off} {k}:\n       post  : {json.dumps(co.get(k))[:230]}\n       chrome: {json.dumps(cc.get(k))[:230]}")
    same = [k for k in cc or {} if cc.get(k) == co.get(k)]
    if cc:
        print(f"  keys identical post==chrome: {len(same)}/{len(set(cc) | set(co))} -> {same}")

    print("== fingerprint observables (fp) ==")
    fp, fo = pre['fp'], post['fp']
    changed = [k for k in sorted(set(fp) | set(fo)) if fp.get(k) != fo.get(k) and k != 'gl']
    gate('fp: every observable identical pre->post (WebGL judged separately)', not changed, changed or f"{len(fp) - 1} observables identical")
    if fp.get('gl') != fo.get('gl'):
        print(f"  {yel}intended{off} fp.gl changed pre->post (WebGL getParameter semantics, see the WebGL comparison):")
        for k in sorted(set(json.loads(fp['gl'])) | set(json.loads(fo['gl']))):
            a = json.loads(fp['gl']).get(k); b = json.loads(fo['gl']).get(k)
            if a != b:
                print(f"       {k}: pre={json.dumps(a)[:90]}  new={json.dumps(b)[:90]}")
    for k in changed:
        print(f"     [{k}]\n       pre : {str(fp.get(k))[:200]}\n       post: {str(fo.get(k))[:200]}")
    if chrome:
        fc = chrome['fp']
        diff = [k for k in sorted(set(fc) | set(fo)) if fc.get(k) != fo.get(k)]
        print(f"  post vs chrome (headless reference; identity-coinciding keys are expected to differ): {len(diff)} differ")
        if verbose:
            for k in diff:
                print(f"     [{k}]\n       post  : {str(fo.get(k))[:170]}\n       chrome: {str(fc.get(k))[:170]}")
        samec = [k for k in sorted(set(fc) | set(fo)) if fc.get(k) == fo.get(k)]
        print(f"  keys identical post==chrome: {len(samec)}")
        # pre vs chrome diff set must not grow
        difp = {k for k in set(fc) | set(fp) if fc.get(k) != fp.get(k)}
        gate('fp: set of keys differing from chrome not grown', set(diff) <= difp, sorted(set(diff) - difp) or f"{len(difp)} keys differ (unchanged)")

    print()
    print(f"{grn}ALL GATES PASSED{off}" if ok else f"{red}GATE FAILURE(S){off}")
    sys.exit(0 if ok else 1)

main()
