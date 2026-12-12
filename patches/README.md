# Dependency patches

A stock `make build` produces a fully working StealthPanda with every
JS/DOM/canvas/audio stealth layer. Three network-level fingerprints live in
the vendored dependencies; all are applied automatically in the build graph.

| Patch | Applies to | Status |
|---|---|---|
| `curl-8.23.0-chrome-h2-settings.patch` | curl 8.23.0 (`lib/http2.c`, `lib/http.c`) | **Built in.** `build.zig` copies the pristine curl tree, applies this patch, and compiles from the copy. It adds Chrome's initial SETTINGS (HEADER_TABLE_SIZE 65536, ENABLE_PUSH 0, INITIAL_WINDOW_SIZE 6291456, MAX_HEADER_LIST_SIZE 262144), the connection WINDOW_UPDATE(15663105) and the pseudo-header order `:method, :authority, :scheme, :path`. |
| `curl-8.23.0-chrome-alps.patch` | curl 8.23.0 (`lib/vtls/openssl.c`) | **Built in.** Same in-graph step as above. Wires ALPS (application_settings, `44cd`) for `h2` — empty settings, new codepoint, Chrome's exact value — after ALPN is set. Guarded by `HAVE_BORINGSSL_LIKE`; failure is non-fatal. |
| `boringssl-zig/ech-grease.patch` | boringssl @ 7c1efd8d | **Built in.** The fork vendors lightpanda's `boringssl-zig` wrapper (`boringssl-zig/build.zig`, pinned at upstream `5b5ad66f` plus the in-graph patch step below); the wrapper's build applies this patch to a cached copy of the pristine tree, the same pattern as the curl patch. It adds `SSL_CTX_set_ech_grease_enabled()`, which `src/network/http.zig` calls on every context when `-Dech_grease` is on (default off — see below). |

The ClientHello therefore *can* carry ECH GREASE (`fe0d`) like Chrome, but it
is **off by default** (`-Dech_grease`, default false; `-Dech_grease=true`
opts in; the patched symbol remains linked but unused when off). Reason: the
encoding is Chrome-exact, but StealthPanda advertises fe0d without the ECH
handling a real browser provides, and strict Cloudflare admission detects the
mismatch (measured 2026-12-12 — see CHANGELOG 1.4.4). Everything else (cipher
list and order, curves, GREASE, extension permutation, sigalgs, SCT/OCSP) is
applied through boringssl's public API at runtime.

## The HTTP/2 patch (automatic)

Nothing to do: `build.zig` runs the patch on a cached copy of the curl
dependency. The fingerprint can be checked against `https://tls.peet.ws/api/all`:
the `akamai` field should be
`1:65536;2:0;4:6291456;6:262144|15663105|0|m,a,s,p`.

## The ALPS patch (automatic)

Nothing to do: the same in-graph curl patch step applies it. BoringSSL only
offers ALPS at the SSL level (`SSL_add_application_settings`), and curl owns
the SSL object, so it cannot be wired from Zig. Verified byte-for-byte
against Chrome 158 on 2026-12-12 (1.4.3): the `44cd` extension body is
`00 03 02 68 32` — empty settings, new codepoint — identical to Chrome's.

## The ECH GREASE patch (built in)

Nothing to do: `build.zig` resolves `.@"boringssl-zig"` to the vendored
wrapper in `patches/boringssl-zig/`, whose `build.zig` copies the pristine
boringssl dependency and applies `ech-grease.patch` to the copy (a cached
build-graph output, like the curl patch). The wrapper's `.ssl` dependency
still points at upstream `google/boringssl @ 7c1efd8d`; only the copy is
patched.

The encoded `fe0d` was verified against Chrome 158 on 2026-12-12 (local TLS
echo, 8 Chrome hellos vs 6 ours): identical framing (outer marker, KDF
`0001` HKDF-SHA256, AEAD `0001` AES-128-GCM with ChaCha20-Poly1305 without
AES hardware), random 1-byte config id, payload length uniformly drawn from
{144, 176, 208, 240} (128/160/192/224 + the 16-byte AEAD tag), canonical
X25519 `enc` (bit 255 clear, as RFC 9849 §6.2 asks), and a uniformly random
payload. netweir's `random_enc`/NSS-style length policy (btls `0013`)
matches *Firefox/NSS*, not Chrome — Chrome's `enc` is a canonical key — so
no policy port was needed; the stock encoding already matches. The
`client.px-cloud.net` `SslConnectError` measured with the opt-in patch in
1.3.1 does not reproduce with the same patch on 2026-12-12 (direct fetches
to `client.px-cloud.net`, Zillow and Fastly all complete the handshake with
the extension on) — it was transient, not an encoding defect.
