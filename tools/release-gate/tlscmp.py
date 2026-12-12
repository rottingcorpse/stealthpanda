#!/usr/bin/env python3
"""Compare captured ClientHello shapes (tlscap.py JSON lines).
usage: tlscmp.py pre.jsonl post.jsonl [chrome.jsonl]
Gates (pre -> post): identical normalized shape. Chrome is informational
(reference; the fork aims to match all 16 of Chrome's extensions).
"""
import json, sys

def load(p):
    recs = [json.loads(l) for l in open(p) if l.strip()]
    hs = [r for r in recs if r.get('handshake') == 'complete']
    return recs, hs

GREASE = {0x0a0a, 0x1a1a, 0x2a2a, 0x3a3a, 0x4a4a, 0x5a5a, 0x6a6a, 0x7a7a, 0x8a8a, 0x9a9a, 0xaaaa, 0xbaba, 0xcaca, 0xdada, 0xeaea, 0xfafa}

def norm(r):
    n = dict(r)
    n['ext_ids'] = sorted(n['ext_ids'])          # per-connection permutation
    # the GREASE key share's group value is drawn per connection
    n['key_shares'] = [k for k in n.get('key_shares', []) if int(k.split(':')[0], 16) not in GREASE]
    # the ECH GREASE payload length is drawn per connection from
    # {144,176,208,240}, so ext_len varies by design; normalize it out
    if 'ech_payload_len' in n:
        n['ext_len'] -= n.pop('ech_payload_len')
    return n

red, grn, yel, off = '\033[31m', '\033[32m', '\033[33m', '\033[0m'
pre_recs, pre = load(sys.argv[1])
post_recs, post = load(sys.argv[2])
chrome = load(sys.argv[3])[1] if len(sys.argv) > 3 else None
ok = True
print("== TLS ClientHello shape (local TLS 1.3 echo, ALPN h2+http/1.1) ==")
print(f"  pre : {len(pre_recs)} ClientHello(s), handshakes completed: {len(pre)}")
print(f"  post: {len(post_recs)} ClientHello(s), handshakes completed: {len(post)}")
cond = len(pre) > 0 and len(post) > 0
ok &= cond
print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} both captured a full handshake")
if cond:
    a, b = norm(pre[0]), norm(post[0])
    diff = [k for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)]
    cond = not diff
    ok &= cond
    print(f"  {grn if cond else red}{'PASS' if cond else 'FAIL'}{off} normalized ClientHello identical pre->post: {diff or 'all %d fields identical' % len(a)}")
    for k in diff:
        print(f"       [{k}] pre={a.get(k)} post={b.get(k)}")
    # every post capture agrees with the first (per-connection settings are stable)
    if len(post) > 1:
        unstable = [k for k in a if any(norm(r).get(k) != b.get(k) for r in post[1:])]
        print(f"  {'note' if not unstable else yel + 'drift' + off}: fields varying across {len(post)} post connections: {unstable or 'none'}")
    print("  shape: ciphers=%d ext=%d groups=%s key_shares=%s alpn=%s negotiated=%s grease_ext=%s ech_grease=%s" % (
        len(b['cipher_suites']), len(b['ext_ids']), ','.join(b.get('groups', [])), ','.join(b.get('key_shares', [])),
        ','.join(b.get('alpn', [])), b.get('alpn_negotiated'), b.get('grease_ext'), b.get('ech_grease', False)))
    print("  ext ids: " + ' '.join(b['ext_ids']))
    print("  cipher suites: " + ' '.join(b['cipher_suites']))
    print("  signature algorithms: " + ' '.join(b.get('sig_algs', [])))
if chrome:
    c = norm(chrome[0])
    b = norm(post[0]) if post else {}
    print(f"  chrome {chrome[0].get('legacy_version')} reference: ciphers={len(c['cipher_suites'])} ext={len(c['ext_ids'])}")
    print("     ciphers identical to chrome     :", c['cipher_suites'] == b.get('cipher_suites'))
    print("     groups identical to chrome      :", c.get('groups') == b.get('groups'))
    print("     sig_algs identical to chrome    :", c.get('sig_algs') == b.get('sig_algs'))
    print("     alpn identical to chrome        :", c.get('alpn') == b.get('alpn'))
    print("     versions identical to chrome    :", c.get('versions') == b.get('versions'))
    print("     extensions chrome has, post lacks:", sorted(set(c['ext_ids']) - set(b.get('ext_ids', []))))
    print("     extensions post has, chrome lacks:", sorted(set(b.get('ext_ids', [])) - set(c['ext_ids'])))
print()
print(f"{grn}TLS GATES PASSED{off}" if ok else f"{red}TLS GATE FAILURE(S){off}")
sys.exit(0 if ok else 1)
