# Can netweir close StealthPanda's remaining detection gaps?

Question under test: does [netweir](https://github.com/netweir/netweir)
("An ultra-fast, self-healing, undetectable web scraper. Rust does the work;
you write Python.", AGPL-3.0, v0.12.2 on PyPI, last push 2026-12-11) close
the gaps StealthPanda still fails to hide?

Verified 2026-12-12 against:

- StealthPanda 1.4.x — `docs/stealthpanda/SUPPORT-MATRIX.md`, the 1.4.0
  release-gate log (`captures/20261212-133424-release-gate-1.4.0.log`),
  `CHANGELOG.md`, `tools/release-gate/baseline/`.
- netweir `main` (2026-12-11): `docs/browser.md`, `docs/environment.md`,
  `docs/fetching.md`, `profiles/*.toml`, `crates/netweir-fingerprint/`,
  `crates/netweir-browser/tests/stealth*.rs`, and the forks it pins
  (`netweir/wreq`, `netweir/btls`) via `Cargo.toml`.

## The architectural difference that decides most of it

StealthPanda is an embedded browser engine: it reimplements the browser
surface itself (no Chrome, no rendering engine), which is why its gaps are
*surface* gaps (canvas content, WebGL method surface, CSSOM).

Netweir is a crawler that **drives a real browser**: its browser mode runs
actual Chrome (Chrome for Testing installed by `netweir install chrome`) over
CDP, so anything the real engine does — Skia canvas rasterization, WebGL,
CSSOM, rendering-based challenges — is the real thing. Its fast path is a
Rust HTTP client whose wire shape is matched to a recorded browser via
per-version profiles.

So netweir closes StealthPanda's browser-surface gaps *by architecture*
rather than by patching, and closes wire-level gaps with a mechanism
StealthPanda does not have yet: **capture-and-replay fingerprint profiles**.

## netweir's wire-fingerprint mechanism (evidence)

`profiles/chrome-158-macos.toml` (and 154–157, Firefox 156–161, Safari 27)
records, per browser version, the exact shape captured from that browser:

- `[tls]`: ciphers, groups (`X25519MLKEM768, X25519, P-256, P-384`), key
  shares, `signature_algorithms` **including `mldsa44/65/87`**, ALPN
  `h2,http/1.1`, ALPS (`alps = ["h2"]`, new codepoint), certificate
  compression (`brotli`), GREASE + GREASE sigalgs, `permute_extensions`,
  **`ech_grease = true`**, OCSP stapling, SCT, session ticket, PSK, and the
  `trust_anchors` extension body.
- `[http2]`: `settings = [[1,65536],[2,0],[4,6291456],[6,262144]]`,
  `window_update = 15663105`, pseudo-header order `:method,:authority,:scheme,:path`,
  priority frame — the same Chrome 158 values StealthPanda's 1.3.5 curl patch
  converged on independently.
- Per-destination header order (document/redirect/form/fetch/image/link),
  recorded from real navigations.

`crates/netweir-fingerprint/` is a dedicated crate that records the TLS,
HTTP/2, QUIC and HTTP/3 fingerprint of incoming connections (incl. JA4), and
`crates/netweir-core/tests/fingerprint.rs` replays every shipped profile
against its browser capture: "A request made with a profile must be
indistinguishable, on the wire, from the browser the profile was captured
from."

The TLS knobs are real, not aspirational: netweir pins forks of `wreq` and
`btls` (BoringSSL). `netweir/wreq`'s `src/tls.rs` exposes `enable_ech_grease`,
`ech_inner_like_nss` ("the ClientHelloInner ... with the same cipher suites
as the ClientHelloOuter" — the NSS/Chrome shape), `permute_extensions`,
`grease_enabled`, `grease_sigalgs_enabled`, ALPS codepoints, certificate
compression and `trust_anchors`; `netweir/btls` carries an
`ech-grease-payload-policy` patch and an `ech_grease` module.

## Gap-by-gap verdict

| # | StealthPanda gap (source) | netweir | Verdict |
|---|---|---|---|
| 1 | TLS ClientHello missing `001b` (compress_certificate), `44cd` (ALPS), `ca34` (trust anchors), `fe0d` (ECH GREASE); `sig_algs` lacks ML-DSA `0904/0905/0906` vs the Chrome 158 reference (1.4.0 gate log lines 218–229) | Profile ships all of it: `certificate_compression=["brotli"]`, `alps=["h2"]`, `trust_anchors`, `ech_grease=true`, ML-DSA sigalgs; ciphers/groups/key shares match StealthPanda's own Chrome 158 reference capture exactly | **Closed on the wire** (see empirical check below); captures are macOS |
| 2 | ECH GREASE absent in stock; the optional patch breaks `client.px-cloud.net` with `SslConnectError` (CHANGELOG 1.3.1) | `ech_grease=true` + `ech_inner_like_nss` in the btls/wreq forks — the ECH-inner format Chrome/NSS uses, i.e. aimed at exactly this class of breakage | **Likely closed**; px admission unverified |
| 3 | HTTP/2 SETTINGS = curl defaults in stock (fixed in 1.3.5 via build-time curl patch) | Profile carries Chrome-exact SETTINGS/WINDOW_UPDATE/pseudo-header order for the HTTP client; browser mode uses Chrome's own stack | **Closed by both** (StealthPanda already ships it) |
| 4 | PerimeterX/Cloudflare edge admission denied where real Chrome is admitted (SUPPORT-MATRIX "Known gaps") | Wire causes #1–#3 addressed; the IPv6-only `brunhild.challenges.cloudflare.com` asset is an environment issue netweir also can't fix; netweir publishes no vendor bench | **Partially — unproven** |
| 5 | Canvas image content ≠ Chrome's Skia raster (architectural) | Browser mode renders in real Chrome | **Closed** (browser mode) |
| 6 | Rendering-dependent challenge interstitials (need a rendering engine) | Real Chrome renders; real input events; popup blocker and dialog timing kept human | **Closed**, modulo the IPv6 asset above |
| 7 | WebGL method surface (no drawing calls, no `canvas`/`drawingBuffer*`, no `getError`) | Real Chrome's WebGL | **Closed** |
| 8 | WebGL extension objects incomplete | Real Chrome's WebGL | **Closed** |
| 9 | WebGL `VIEWPORT`/`SCISSOR_BOX`/uniform-block answers = 0 (canvas-dependent) | Real context answers from its real canvas | **Closed** |
| 10 | CSSOM beyond grouping rules (generic `CSSRule`, etc.) | Real Chrome | **Closed** |
| 11 | `HTMLFencedFrameElement` missing (259/260 window classes) | Real Chrome | **Closed** |
| 12 | localStorage/IndexedDB/HSTS persistence (serve mode stateless) | Real Chrome profile; `user_data_dir` persists cookies + storage | **Closed** |
| 13 | Trusted input timing not independently audited | Real CDP input events (clicks/keys/hover/scroll are `isTrusted`); documented exception: `select_option` and file-input clearing are script-driven (`isTrusted=false`) | **Mostly closed**, with a documented exception |
| 14 | reese84 (Imperva) / Akamai edge denials — verdicts tie with real Chrome on every exit tested (IP/device reputation) | Nothing a fingerprint can fix; netweir offers proxy pools, same as everyone | **Not closable by either** |
| 15 | GeeTest smythstoys timeout on residential egress | Bench artifact (proxy latency), not a fingerprint gap | **N/A** |
| 16 | sannysoft `Broken Image Dimensions = 0x0` | Present in real Chrome's baseline too | **Not a gap** |

## What netweir cannot close, and its own tells

From netweir's own docs (`docs/browser.md` "Not looking automated",
`docs/environment.md` "What it can't hide"):

- **Profiles are macOS captures** (`chrome-*-macos`, `firefox-*-macos`,
  `safari-27-macos`). On Linux the HTTP client's default `chrome` profile
  presents a macOS identity; a Linux deployment must record its own profile
  (the `capture` tool in `netweir-fingerprint` exists for that). The wire
  *shape* (ciphers, extensions, h2 settings) is what matters and is
  platform-independent within a Chrome version.
- **Headless Linux without a GPU reports a software renderer to WebGL** —
  netweir's docs say so explicitly and recommend `headless=False`. That is a
  different tell than StealthPanda's pinned-GPU approach, not a removal of
  the GPU question.
- Worker `navigator.platform` is the system's; phone presets leak hardware
  (fonts, desktop APIs, `screen.isExtended`); a per-page language override
  moves `Accept-Language` early in header order (fixable with
  `worker_header_order=True`, at a measured cost); service workers keep the
  browser's UA; permission prompts are refused instantly.
- High-entropy client hints come back empty inside service workers.
- No published score against production anti-bot vendors anywhere in the
  repo or docs; its detection tests (`stealth.rs`, `stealth_firefox.rs`) are
  self-hosted (webdriver flag, UA/brand headers, DevTools-domain side
  effects, header order).

StealthPanda, being an engine rather than a DevTools driver, does not carry
the DevTools-override tells (language header order, worker UA) — but it pays
for that with the surface gaps #5–#11 above.

## Empirical check (run 2026-12-12)

`netweir==0.12.2` (manylinux x86_64 wheel) installed; its default
`profile="chrome"` (= `chrome-158-macos`) HTTP client pointed at this
repo's own `tools/release-gate/tlscap.py` TLS 1.3 echo on 127.0.0.1,
handshake completed, ClientHello captured, and diffed against
`tools/release-gate/baseline/tls-chrome.jsonl` (Chrome 158.0.8127.107)
and `tls-pre.jsonl` (StealthPanda 1.4.0 stock):

```
=== netweir (profile=chrome) vs Chrome 158 reference ===
ext set equal            : True
  chrome has, nw lacks   : []
  nw has, chrome lacks   : []
sig_algs identical       : True
cipher_suites identical  : True
groups identical         : True
alpn identical           : True
versions identical       : True
grease_ext               : True True
ech_grease               : True True
key_shares (GREASE randomizes the grease share):
  chrome: ['caca:1', '11ec:1216', '001d:32']
  nw    : ['fafa:1', '11ec:1216', '001d:32']

=== stealthpanda 1.4.0 stock vs Chrome 158 reference ===
ext set equal            : False
  chrome has, stock lacks: ['001b', '44cd', 'ca34', 'fe0d']
sig_algs identical       : False
  stock lacks            : ['0904', '0905', '0906']
ech_grease               : None
```

Read: netweir's HTTP client sent **all 16 of Chrome 158's extensions** —
including the four StealthPanda stock is missing (`001b`
compress_certificate, `44cd` ALPS, `ca34` trust anchors, `fe0d` ECH GREASE) —
plus the ML-DSA signature algorithms (`0904/0905/0906`), ECH GREASE and
GREASE, with ciphers/groups/ALPN/versions field-identical to the reference.
The only key-share difference is the randomized GREASE entry, which Chrome
also randomizes per connection. The captured hello's extension *order*
differs from the baseline's, which is expected: Chrome shuffles extension
order per connection and netweir's profile sets `permute_extensions = true`.

Caveat on scope: this exercised the HTTP-client path with a macOS-recorded
profile on Linux. The browser path (real Chrome) was not exercised here —
it needs a Chrome download and would present the host Chrome's own shape.

## Bottom line

**Yes for most of it, with caveats.** Netweir closes every browser-surface
gap StealthPanda still has (#5–#13) structurally, by driving real Chrome
instead of reimplementing the surface, and its wire-fingerprint system covers
all four ClientHello extensions StealthPanda is missing plus the ML-DSA
sigalgs and ECH GREASE (#1–#2) — **verified empirically above**: netweir's
HTTP client produced a ClientHello whose extension set, sigalgs, ciphers,
groups, ALPN and versions are field-identical to StealthPanda's own Chrome
158 reference capture, where stock 1.4.0 differs on exactly those fields.
These are the measured causes of the PerimeterX/Cloudflare admission
failures. It does not close, and cannot close, the IP-reputation verdicts
(#14) or IPv6-environment blocks, and it trades StealthPanda's single-binary,
cost-neutral engine for a Chrome dependency, macOS-recorded HTTP profiles,
and its own documented DevTools tells. Whether the wire fixes actually open
PerimeterX/Cloudflare is unverified — netweir publishes no vendor bench, so
the honest claim is "addresses the measured deltas", not "passes the bench".

For StealthPanda specifically, the actionable transfer is at the BoringSSL
layer: netweir's `btls` fork (AGPL, like this project) is a working
reference for compress_certificate, ALPS, trust-anchors, ECH GREASE with
NSS-style inner, and ML-DSA sigalgs — the five deltas between stock 1.4.0's
ClientHello and the Chrome 158 reference.

## Wiring plan (what to port, and where it lands)

> **Status 2026-12-12: Tier 1 + Tier 2 are WIRED and VERIFIED.**
> Tier 1 (1.4.2): `src/stealth/tls_hooks.zig` (new) + the
> `CURLOPT_SSL_CTX_FUNCTION` hook in `src/network/http.zig` + extern
> declarations in `src/sys/libcrypto.zig` — ML-DSA sigalgs, `001b`
> compress_certificate, `ca34` trust_anchors. Tier 2 (1.4.3):
> `patches/curl-8.23.0-chrome-alps.patch` wired into
> `ossl_init_session_and_alpns` — ALPS `44cd` for `h2` (empty settings,
> new codepoint). Gate TLS diff after the change (`tlscap-run.sh` vs
> `baseline/tls-chrome.jsonl`): `chrome has, post lacks: ['fe0d']` (was
> `['001b','44cd','ca34','fe0d']`), `post has, chrome lacks: []`,
> `sig_algs identical: True`. Raw payload check: `001b` = `02 00 02`, the
> `ca34` body, and the `44cd` body = `00 03 02 68 32` are byte-for-byte the
> Chrome captures. Full suite 2757/2757 (pass). Remaining: Tier 3 (ECH
> GREASE `fe0d`) below.

> **Status 2026-12-12 (later): Tier 3 is CLOSED on the wire — but shipped OFF
> by default.** Measured Chrome 158 `fe0d` against the stock-patched build on
> a local TLS echo (8 Chrome hellos, 6 ours): the encoding is already
> identical — framing, KDF `0001`, AEAD `0001` (AES hardware), random
> config id, payload length uniform over {144,176,208,240}, canonical
> X25519 `enc`, random payload — and extension order permutes like Chrome's.
> The `client.px-cloud.net` `SslConnectError` of 1.3.1 does not reproduce with
> the same patch (direct fetches to px-cloud, Zillow and Fastly complete with
> the extension on) — transient, not an encoding defect. netweir's `0013`
> policy callback (random AEAD, NSS-style length, `random_enc`) matches
> *Firefox/NSS*, not Chrome: Chrome's `enc` is a canonical key, so `random_enc`
> would move us *away* from the reference. No policy port was needed.
>
> **Shipping correction (later same day):** advertising fe0d without the ECH
> handling a real browser provides is a net negative, so it is **off by
> default** (`-Dech_grease`, default false; `-Dech_grease=true` opts in).
> Measured 2026-12-12: with fe0d on, producthunt/glassdoor take a Cloudflare
> JS challenge on two independent egresses (Evomi US residential and a second
> US IP) while the same build with fe0d off passes both, and real Chrome 159
> (which sends fe0d) passes both; only strict-security CF sites are affected
> (pexels/stackexchange/genius pass either way). The ClientHello is otherwise
> byte-identical to Chrome's, so the trigger is fe0d × StealthPanda, not the
> encoding. The CTX toggle patch applies in-graph via the vendored
> `patches/boringssl-zig/` wrapper (the curl-patch pattern). Re-enable once
> real ECH client handling lands. See CHANGELOG 1.4.4.

Checked against the vendored BoringSSL itself — `google/boringssl @
7c1efd8d` (the `.ssl` dep in `build.zig.zon`), unpacked at
`/tmp/opencode/sp-137/zig-pkg/N-V-__8AAEhRag6gHL85MNqOxGFtJs5Lu9fK22BDYLMwOJs6/`.
**Most of the deltas need no C patch at all** — 7c1efd8d already exposes
public APIs for every one of them; the wiring goes into the existing
`CURLOPT_SSL_CTX_FUNCTION` hook in `src/network/http.zig` (`wrap()`, lines
586–630), where GREASE/permutation/SCT/OCSP/sigalgs are already set.

### Tier 1 — runtime-only, no patch, no new dependency

1. **ML-DSA sigalgs (`0904/0905/0906`)** — one line. BoringSSL has
   `SSL_SIGN_ML_DSA_44/65/87` (`ssl.h:1174-1176`) and the sigalgs-list
   parser knows the names `mldsa44/mldsa65/mldsa87` (`ssl_privkey.cc:521-523`
   — the same names netweir's profile uses). Prepend them to the
   `SSL_CTX_set1_sigalgs_list` string in `http.zig:623-626`; Chrome sends
   them first, before `ECDSA+SHA256`. Closes the `sig_algs identical:
   False` gate diff.
2. **compress_certificate (`001b`, brotli)** — `SSL_CTX_add_cert_compression_alg`
   is public (`ssl.h:3600`); registration alone makes the client advertise
   the extension (`cert_compression_add_clienthello`, `extensions.cc:3333`),
   but only for algs with a non-NULL decompress hook, so both hooks are
   needed. Brotli is **already built and linked** (`build.zig:637-639`), so
   the hooks wrap existing code; needs a small C shim for the
   `ssl_cert_compression_func_t` (CBB) signatures next to `src/sys/libcrypto.zig`.
3. **trust anchors (`ca34`)** — `SSL_CTX_set1_requested_trust_anchors` is
   public and CTX-level (`ssl.h:3290`); it takes exactly the wire-format
   body netweir's profile stores (`trust_anchors = "0582df13..."`,
   length-prefixed strings; "does not directly impact certificate
   verification, only the list ... sent to the peer"). Data step: record the
   body from the reference Chrome — extend `tools/release-gate/tlscap.py`
   to dump ext `ca34`'s bytes (it already detects the ext), embed the IDs
   in `src/stealth/profile_data.zig`.

### Tier 2 — small curl patch (same pattern as the existing h2 patch)

4. **ALPS (`44cd`)** — BoringSSL has it (`TLSEXT_TYPE_application_settings
   17613` = 0x44cd, `ssl.h` ALPS section) with `SSL_add_application_settings`
   + `SSL_set_alps_use_new_codepoint` (new codepoint is the default — which
   is why the reference shows `44cd` and netweir's profile sets
   `alps_new_codepoint = true`). But these are **SSL-level**, and curl owns
   the SSL object, so this needs a few lines at curl's SSL setup — the same
   treatment as `patches/curl-8.23.0-chrome-h2-settings.patch`. Chrome's
   value: ALPS `h2` (per the profile and the reference ext list).

### Tier 3 — the hard one; netweir is the reference

> **Superseded 2026-12-12 — kept for the record.** The measurement below
> (status blockquote above) showed the stock GREASE encoding already matches
> Chrome 158 and that netweir's policy targets Firefox/NSS, so the
> policy-callback port described here was not done; the patch ships in-graph
> with ECH GREASE on by default instead (1.4.4).

5. **ECH GREASE (`fe0d`)** — the mechanism half-exists: stock 7c1efd8d has
   `SSL_set_enable_ech_grease` + `setup_ech_grease`
   (`encrypted_client_hello.cc:741`), and `patches/boringssl-ech-grease.patch`
   only adds the CTX-level wrapper (`SSL_CTX_set_ech_grease_enabled`) that
   `http.zig:617-619` calls under `-Dech_grease=true`. What's broken is the
   **GREASE payload encoding**: `patches/README.md` says it breaks
   Fastly-fronted hosts, and CHANGELOG 1.3.1 measured the break at
   `client.px-cloud.net`. netweir's `btls-sys/patches/0013-ech-grease-payload-policy.patch`
   ("add ECH GREASE parameter callback", ~1200 lines across
   `encrypted_client_hello.cc`/`extensions.cc`/`ssl.h`) plus
   `btls/src/ssl/ech_grease.rs` and wreq's `ech_inner_like_nss` are a
   working implementation of the policy-callback design against a newer
   BoringSSL (0.20260929.0) — port the approach, not the bytes. Their
   patches are Apache-2.0 (compatible with this AGPL tree). This is the
   highest-value and highest-risk item: it is the measured blocker for
   PerimeterX admission.

### Verification after each step

The existing gate already measures exactly these deltas: `tlscap.py` +
`tlscmp.py` against `baseline/tls-chrome.jsonl` currently reports
`extensions chrome has, post lacks: ['001b', '44cd', 'ca34', 'fe0d']` and
`sig_algs identical: False` (1.4.0 gate log, lines 218–229). Each tier
moves that list toward empty; tier 1+2 get the ClientHello to 16/16
extensions and identical sigalgs with netweir's capture as the cross-check
(`captures/20261212-netweir-0.12.2-clienthello.jsonl`).

### Not portable (and why)

- **Browser-surface gaps** (canvas raster, WebGL method surface/extensions/
  canvas-dependent answers, CSSOM, `HTMLFencedFrameElement`, persistence):
  netweir closes these by driving real Chrome; StealthPanda would need a
  rendering engine — an architectural change, not a wiring job.
- **HTTP/2 SETTINGS/WINDOW_UPDATE/pseudo-header order**: already shipped in
  1.3.5 via the build-time curl patch; netweir's profile carries the same
  Chrome 158 values (convergent, nothing to port).
- **netweir's fingerprint tooling** (JA4/h2/h3 capture-compare crate): Rust,
  and the repo's own `tlscap`/`tlscmp` + h2 peet.ws checks are equivalent
  gates; porting would be rework.
- **Their macOS-recorded profiles**: StealthPanda's reference captures are
  Linux Chrome 158 already — the right data for this fork.