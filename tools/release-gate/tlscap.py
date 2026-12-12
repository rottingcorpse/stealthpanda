#!/usr/bin/env python3
"""Local TLS echo (session-local instrument, same idea as the fork's
sp_tls.py): speaks TLS 1.3 with ALPN h2 + http/1.1 on 127.0.0.1:<port>,
records every ClientHello's shape as one JSON line.

usage: tlscap.py <port> <out.jsonl> <seconds> <cert.pem> <key.pem>
"""
import json, os, socket, ssl, sys, threading, time

port, out_path, seconds, cert, key = int(sys.argv[1]), sys.argv[2], float(sys.argv[3]), sys.argv[4], sys.argv[5]
GREASE = {0x0a0a, 0x1a1a, 0x2a2a, 0x3a3a, 0x4a4a, 0x5a5a, 0x6a6a, 0x7a7a, 0x8a8a, 0x9a9a, 0xaaaa, 0xbaba, 0xcaca, 0xdada, 0xeaea, 0xfafa}
lock = threading.Lock()


def u16s(b):
    return [int.from_bytes(b[i:i + 2], 'big') for i in range(0, len(b) - 1, 2)]


def parse_client_hello(data):
    assert data[0] == 0x16, 'not a handshake record'
    rec_ver = int.from_bytes(data[1:3], 'big')
    body = data[5:5 + int.from_bytes(data[3:5], 'big')]
    assert body[0] == 0x01, 'not a ClientHello'
    hs = body[4:4 + int.from_bytes(body[1:4], 'big')]
    p = 34  # legacy_version + random
    sid_len = hs[p]; p += 1 + sid_len
    cs_len = int.from_bytes(hs[p:p + 2], 'big'); p += 2
    ciphers = u16s(hs[p:p + cs_len]); p += cs_len
    comp_len = hs[p]; comp = list(hs[p + 1:p + 1 + comp_len]); p += 1 + comp_len
    ext_len = int.from_bytes(hs[p:p + 2], 'big'); p += 2
    exts, end = [], p + ext_len
    while p + 4 <= end:
        et = int.from_bytes(hs[p:p + 2], 'big'); el = int.from_bytes(hs[p + 2:p + 4], 'big')
        exts.append((et, hs[p + 4:p + 4 + el])); p += 4 + el
    d = {t: v for t, v in exts}
    out = {
        'record_version': f'{rec_ver:04x}',
        'legacy_version': f'{int.from_bytes(hs[0:2], "big"):04x}',
        'session_id_len': sid_len,
        'cipher_suites': [f'{c:04x}' for c in ciphers if c not in GREASE],
        'compression': comp,
        'ext_ids': [f'{t:04x}' for t, _ in exts if t not in GREASE],
        'grease_ext': any(t in GREASE for t, _ in exts),
        'ext_len': ext_len,
    }
    if 43 in d:  # supported_versions
        out['versions'] = [f'{v:04x}' for v in u16s(d[43][1:]) if v not in GREASE]
    if 10 in d:  # supported_groups
        out['groups'] = [f'{g:04x}' for g in u16s(d[10][2:]) if g not in GREASE]
    if 51 in d:  # key_share
        ks = d[51]; n = int.from_bytes(ks[0:2], 'big'); q = 2; groups = []
        while q + 4 <= len(ks):
            g = int.from_bytes(ks[q:q + 2], 'big'); l = int.from_bytes(ks[q + 2:q + 4], 'big'); groups.append(f'{g:04x}:{l}'); q += 4 + l
        out['key_shares'] = [x for x in groups if not x.startswith('0000:')]
        out['key_share_count'] = n
        out['key_share_ext_len'] = len(ks)
    if 13 in d:  # signature_algorithms
        out['sig_algs'] = [f'{s:04x}' for s in u16s(d[13][2:]) if s not in GREASE]
    if 50 in d:  # signature_algorithms_cert
        out['sig_algs_cert'] = [f'{s:04x}' for s in u16s(d[50][2:]) if s not in GREASE]
    if 11 in d:  # ec_point_formats
        out['ec_point_formats'] = [f'{x:02x}' for x in d[11][1:]]
    if 16 in d:  # ALPN
        out['alpn'] = alpn_list(d[16])
    if 35 in d:  # session_ticket (len only)
        out['session_ticket_len'] = len(d[35])
    if 41 in d:  # pre_shared_key (must be last)
        out['psk_last'] = exts[-1][0] == 41
    if 0xfe0d in d:  # ECH GREASE
        out['ech_grease'] = True
        # The payload length is drawn uniformly from {144,176,208,240} per
        # hello, so ext_len varies by design; record it so the comparator
        # can normalize it out. Wire: marker(1) kdf(2) aead(2) cid(1, no
        # length prefix) enc_len(2) enc pay_len(2) payload.
        b = d[0xfe0d]
        enc_len = int.from_bytes(b[6:8], 'big')
        out['ech_payload_len'] = int.from_bytes(b[8 + enc_len: 10 + enc_len], 'big')
    return out


def alpn_list(b):
    names, q = [], 2
    while q < len(b):
        l = b[q]; names.append(b[q + 1:q + 1 + l].decode()); q += 1 + l
    return names


def handle(conn):
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(cert, key)
    ctx.set_alpn_protocols(['h2', 'http/1.1'])
    inb, outb = ssl.MemoryBIO(), ssl.MemoryBIO()
    obj = ctx.wrap_bio(inb, outb, server_side=True)
    first = None
    conn.settimeout(8)
    rec = None
    try:
        while True:
            data = conn.recv(16384)
            if not data:
                break
            if first is None:
                first = data
            inb.write(data)
            try:
                obj.do_handshake()
                break
            except (ssl.SSLWantReadError, ssl.SSLWantWriteError):
                pass
            out = outb.read()
            if out:
                conn.sendall(out)
        if first is None:
            return
        rec = parse_client_hello(first)
        rec['alpn_negotiated'] = obj.selected_alpn_protocol()
        rec['handshake'] = 'complete'
    except Exception as e:
        if first is not None:
            try:
                rec = parse_client_hello(first)
            except Exception as e2:
                rec = {'error': f'parse: {e2}'}
            rec['handshake'] = f'aborted: {type(e).__name__}: {e}'[:120]
    finally:
        if rec is not None:
            with lock:
                with open(out_path, 'a') as f:
                    f.write(json.dumps(rec) + '\n')
        try:
            conn.close()
        except Exception:
            pass


srv = socket.socket()
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', port))
srv.listen(16)
srv.settimeout(0.25)
end = time.time() + seconds
while time.time() < end:
    try:
        c, _ = srv.accept()
    except socket.timeout:
        # Exit as soon as one ClientHello has been recorded and its handshake
        # finished, so the release gate does not sit in a fixed sleep.
        try:
            if os.path.exists(out_path) and os.path.getsize(out_path) > 0:
                break
        except OSError:
            pass
        continue
    threading.Thread(target=handle, args=(c,), daemon=True).start()
srv.close()
