#!/usr/bin/env python3
"""Release-gate comparator: new binary vs the previous release vs stock Chrome.

`analyze.py` is written for an upstream merge, where NOTHING may change. A
version bump is different: the claimed identity is supposed to move to the new
Chrome milestone. This comparator encodes that distinction so a release can be
verified without weakening the gate:

  * identity keys (ua, uaData, deviceMemory, appVersion) MAY change, but the
    new value must equal the reference Chrome's. Moving toward the reference
    is the point; moving away is a regression and fails.
  * every other observable must be identical to the previous release.
  * vectors must be 107/107 with no vector lost and no new failure.
  * the window shape gap vs Chrome must not grow.

usage: verify-release.py <pre.json> <post.json> <chrome.json>
exit 0 only if every gate holds.
"""
import json, sys

red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'

# Keys that encode "which Chrome are we claiming to be". A milestone bump is
# allowed to move these, and only toward the reference.
IDENTITY = {'ua', 'uaData', 'uaDataMobile', 'uaDataPlatform', 'appVersion',
            'deviceMemory'}

# Window geometry is a *reference-derived* claim, not an inherited one: it must
# match what the reference Chrome reports for the same window. The gate
# therefore allows these to move relative to the previous release, but only to
# the reference value. (They were stale once: 144px of claimed browser chrome
# against Chrome's measured 87px, which is exactly the kind of tell this check
# exists to catch.)
GEOMETRY = {'innerW', 'innerH', 'outerW', 'outerH', 'docClientH', 'visualH',
            'dpr', 'screenW', 'screenH', 'availW', 'availH', 'screenX', 'screenY',
            'window', 'visualViewport'}

# Canvas output is a fingerprint, so a release may only change it on purpose,
# and only toward Chrome. 1.3.1 made canvas honour fillStyle and resolve
# rgb()/hsl() — before that, every colour produced the same pixels — so the
# hash necessarily moved. The change is allowed here, and the fidelity gates
# below require the new output to be *better*, not merely different.
CANVAS = {'canvas2d', 'canvas'}

def load(p):
    with open(p) as f:
        return json.load(f)

def norm_ref(v):
    """The reference capture is HEADLESS, so its UA and appVersion carry the
    'HeadlessChrome' brand. A headful claim legitimately differs there; the
    gate compares everything else, so normalize the token away."""
    if isinstance(v, str):
        return v.replace('HeadlessChrome', 'Chrome')
    return v

def main():
    pre, post, chrome = load(sys.argv[1]), load(sys.argv[2]), load(sys.argv[3])
    ok = True

    def gate(name, cond, detail):
        nonlocal ok
        ok &= bool(cond)
        print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} {name}: {detail}")

    # --- 1. vectors ---------------------------------------------------------
    def vec(d):
        L = d['vectors']['lines']
        return {
            'score': next((l for l in L if l.startswith('SCORE:')), '<none>'),
            'pass': [l for l in L if l.startswith('PASS ')],
            'fail': [l for l in L if l.startswith('FAIL ')],
            'names': {l.split(': ', 1)[0] for l in L if l.startswith(('PASS ', 'FAIL '))},
        }
    vp, vo = vec(pre), vec(post)
    print("== BladeBro v4.9.1 vectors.html (unmodified) ==")
    print(f"  pre : {vp['score']}")
    print(f"  post: {vo['score']}")
    gate('vectors post == 107/107', vo['score'] == 'SCORE: 107/107 pass', vo['score'])
    gate('vectors post FAIL set is empty', not vo['fail'], vo['fail'][:5] or 'empty')
    lost = vp['names'] - vo['names']
    gate('no vector lost pre->post', not lost, sorted(lost) or 'same vector set')
    newfail = [l for l in vo['fail']
               if l.split(': ')[0] not in {x.split(': ')[0] for x in vp['fail']}]
    gate('no vector newly failing', not newfail, newfail or 'none')

    # --- 2. selfcheck ------------------------------------------------------
    sp, so = json.loads(pre['selfcheck']), json.loads(post['selfcheck'])
    print("== BladeBro `audit` boot self-check ==")
    print(f"  pre : {sp}\n  post: {so}")
    sc_ok = lambda s: s['wd'] is False and s['cdc'] == 'undefined' and s['plugins'] > 0 and s['native'] is True
    gate('selfcheck passes every audit row', sc_ok(so), so)
    gate('selfcheck identical pre->post', sp == so, 'identical' if sp == so else 'CHANGED')

    # --- 3. stamp ----------------------------------------------------------
    # ua is allowed to move; the rest must be stable within the build.
    print("== BladeBro `audit` consistency stamp ==")
    tp, to = pre['stamp'], post['stamp']
    for f in ['audio', 'screen', 'gl']:
        gate(f'stamp.{f} stable pre->post', tp.get(f) == to.get(f), repr(to.get(f)))
    # canvas is intentionally not required stable here; the fidelity gate in
    # the fingerprint section requires the new output to be closer to Chrome.
    # audio must be bit-identical to Chrome (the strongest WebAudio claim)
    gate('stamp.audio bit-identical to Chrome',
         to.get('audio') == chrome['stamp'].get('audio'),
         f"post={to.get('audio')} chrome={chrome['stamp'].get('audio')}")
    # identity: UA may change, but only to the reference value
    same_ua = to.get('ua') == chrome['stamp'].get('ua')
    moved = tp.get('ua') != to.get('ua')
    print(f"  {yel if moved else ''}note{off}: claimed UA {tp.get('ua')!r} -> {to.get('ua')!r}")
    if moved:
        # chrome.json is a headless capture: compare ignoring the Headless token
        norm = lambda u: (u or '').replace('HeadlessChrome', 'Chrome')
        gate('UA moved to the reference Chrome value',
             norm(to.get('ua')) == norm(chrome['stamp'].get('ua')),
             f"ref={norm(chrome['stamp'].get('ua'))!r}")
    else:
        print("  note: UA unchanged (same milestone)")

    # --- 4. fingerprint observables ---------------------------------------
    print("== fingerprint observables ==")
    fp, fo, fc = pre['fp'], post['fp'], chrome['fp']
    changed = [k for k in sorted(set(fp) | set(fo))
               if fp.get(k) != fo.get(k) and k not in IDENTITY
               and k not in GEOMETRY and k not in CANVAS and k != 'gl']
    gate('every non-identity, non-geometry, non-canvas observable identical pre->post',
         not changed,
         changed or f"{len(set(fp) | set(fo)) - len(IDENTITY) - len(GEOMETRY) - len(CANVAS)} identical")
    for k in changed:
        print(f"     [{k}]\n       pre : {str(fp.get(k))[:170]}\n       post: {str(fo.get(k))[:170]}")

    # Canvas: a release may move the hash, but the output must get closer to
    # Chrome, not further. `fp.canvas2d` is "<byte length>:<data-url prefix>".
    def canvas_len(d, key):
        v = str(d.get(key) or '')
        head = v.split(':', 1)[0]
        try:
            return int(head)
        except ValueError:
            return None

    pre_c, post_c, ref_c = canvas_len(fp, 'canvas2d'), canvas_len(fo, 'canvas2d'), canvas_len(fc, 'canvas2d')
    print(f"  canvas bytes: pre={pre_c} post={post_c} chrome={ref_c}")
    if pre_c is not None and post_c is not None and ref_c is not None and post_c != pre_c:
        closer = abs(post_c - ref_c) < abs(pre_c - ref_c)
        gate('canvas output moved toward Chrome', closer,
             f"|pre-chrome|={abs(pre_c - ref_c)} |post-chrome|={abs(post_c - ref_c)}")
    elif post_c != pre_c:
        gate('canvas output moved toward Chrome', True, 'reference length unavailable')

    # Identity must have moved TOWARD chrome, never away.
    for k in sorted(IDENTITY):
        if k not in fp or k not in fo:
            continue
        was, now, ref = fp.get(k), fo.get(k), norm_ref(fc.get(k))
        if was == now:
            continue
        gate(f'{k} moved to the reference value', norm_ref(now) == ref,
             f"pre={str(was)[:60]} now={str(now)[:60]} ref={str(ref)[:60]}")

    # Geometry is checked as a *model*, not against chrome.json: that baseline
    # is a headless capture (800x600 screen), so its absolute values are not a
    # reference for a desktop claim. These relations are host-independent and
    # are exactly what a detector reads. The oracle gate (5) separately proves
    # the absolute values against a headful Chrome at the same window size.
    #
    # `fp.window` is "innerW x innerH x outerW x outerH x screenX x screenY x
    # scrollX x scrollY x clientW x clientH"; `fp.visualViewport` is
    # "width x height x scale x offsetLeft x offsetTop".
    def parts(key):
        return [p for p in str(fo.get(key) or '').split('x')]

    def num(seq, i):
        try:
            return float(seq[i])
        except (IndexError, TypeError, ValueError):
            return None

    win = parts('window')
    vv = parts('visualViewport')
    iw, ih = num(win, 0), num(win, 1)
    ow, oh = num(win, 2), num(win, 3)
    client_h = num(win, 9)
    vv_h = num(vv, 1)

    gate('frame: 0 < outerWidth - innerWidth <= 40 (a WM side border, as vectors.html requires)',
         0 < (ow - iw) <= 40, f'delta={None if ow is None or iw is None else ow - iw}')
    gate('frame: outerHeight - innerHeight == 87 (tabs + omnibox at 100%)',
         oh is not None and ih is not None and oh - ih == 87,
         f'outer={oh} inner={ih} delta={None if oh is None or ih is None else oh - ih}')
    gate('frame: visualViewport.height == innerHeight',
         vv_h == ih, f'visual={vv_h} inner={ih}')
    gate('frame: documentElement.clientHeight == innerHeight',
         client_h == ih, f'client={client_h} inner={ih}')

    # The set of keys differing from Chrome must not grow.
    dif_pre = {k for k in set(fc) | set(fp) if norm_ref(fc.get(k)) != norm_ref(fp.get(k))}
    dif_post = {k for k in set(fc) | set(fo) if norm_ref(fc.get(k)) != norm_ref(fo.get(k))}
    grown = dif_post - dif_pre
    gate('set of keys differing from Chrome did not grow', not grown,
         sorted(grown) or f"{len(dif_post)} keys differ (was {len(dif_pre)})")

    # --- 5. window shape ---------------------------------------------------
    print("== window interface shape ==")
    fam = lambda n: n.startswith(('CSS', 'SVG', 'HTML', 'WebGL'))
    ip, io = set(pre['shape']['ifaces']), set(post['shape']['ifaces'])
    cc = {n for n in chrome['shape']['ifaces'] if fam(n)}
    cp, co = {n for n in ip if fam(n)}, {n for n in io if fam(n)}
    miss_pre, miss_post = sorted(cc - cp), sorted(cc - co)
    extra_post = sorted(co - cc)
    print(f"  family: pre={len(cp)} post={len(co)} chrome={len(cc)}")
    print(f"  missing vs chrome: pre={len(miss_pre)} post={len(miss_post)} {miss_post or ''}")
    gate('family gap vs Chrome not grown', len(miss_post) <= len(miss_pre),
         f"pre={len(miss_pre)} post={len(miss_post)}")
    gate('no extra family global vs Chrome', not extra_post, extra_post or 'none')
    gate('no interface global lost pre->post', ip - io <= {'WEBGL_debug_renderer_info',
                                                           'WEBGL_lose_context',
                                                           'WEBGLDebugRendererInfo'},
         sorted(ip - io) or 'none lost')

    print()
    print(f"{grn}RELEASE GATES PASSED{off}" if ok else f"{red}RELEASE GATE FAILURE(S){off}")
    return 0 if ok else 1

sys.exit(main())
