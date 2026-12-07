# Support matrix

What is verified, by which instrument, and what is a known gap. Every
claim points at a re-runnable instrument; everything not verified is
listed as a gap. No perfect claims. Format follows BladeBro's
SUPPORT-MATRIX.md. Local verification: 2026-11-10, Chrome 157.0.8103.38
reference (Linux x86_64), StealthPanda built from this repository.
Re-verified 2026-12-06 after merging upstream lightpanda fb8330e8a and
the StealthPanda rebrand (1.0.0 -> 1.1.0): BladeBro v4.9.1 audit suite
(107 checks) and the full internal test suite re-run; the other
instruments keep their 2026-11-10 stamps (not re-run post-merge).

Re-verified 2026-12-07 after merging upstream a7e2699e5 (1.2.0), each
instrument run against the 1.1.3 binary and against the stock Chrome
158.0.8127.107 of the same machine: BladeBro v4.9.1's audit suite, boot
self-check and consistency stamp; its v4.9.1 differential-oracle battery
(102 probes); a window-shape diff; a WebGL surface probe (prototype
constants and fresh-context `getParameter` answers, every one read by
name); bot.sannysoft.com; a TLS ClientHello capture against a local TLS
1.3 echo; and the internal test suite (2630 checks). Not re-run: Stealth
Bench, the subresource-header and HTTP/2 captures, the performance
benchmark.

## Instruments

| Instrument | Origin | What it measures | Result |
|---|---|---|---|
| Audit suite (`tests/vectors.html`) | BladeBro, run unmodified | webdriver/workers/WebGL/UA/geometry/console-trap/native-toString checks | **107/107** on BladeBro v4.9.1, re-run 2026-12-06 after the upstream merge + rebrand (StealthPanda 1.1.0) and 2026-12-07 after the 1.2.0 merge, every PASS row unchanged. Earlier: 103/103 on the 111-check suite of its day (real Chrome on the same host: 92/100 — 8 checks pin a different GPU profile) |
| 99-probe differential oracle | BladeBro design | probe-by-probe diff vs. real Chrome on the same machine | **80 identical / 19 expected / 0 divergent** (2026-11-10). The v4.9.1 battery has 102 probes — `winSyms`, `gl1UnenabledRenderer` and `gl1MaxSamples` joined on 2026-11-17; 1.1.3 failed the two WebGL1 ones. 2026-12-07 re-run, against that machine's stock Chrome 158 under BladeBro's default stock window: **77 identical / 17 expected / 8 divergent**, the 8 all being the stock baseline's identity and geometry (Chrome 158 against the claimed 157, a 1600×900 window against the pinned 1920×1080 frame, that host's RAM for `deviceMemory`) |
| Stealth Bench V1 | BladeBro, run unmodified | 80 production sites, 11 anti-bot vendors, visit-plus-browse | **72/80 (90%)**; BladeBro's published score: 68/80 |
| bot.sannysoft.com | public detector | UA/WebDriver/plugins/WebGL battery | **57/57 all pass** |
| Window-shape diff | this fork | every `SVG*`/`HTML*`/`CSS*`/`WebGL*` window class vs. Chrome | **259/259, 0 missing / 0 extra** (2026-11-10). 2026-12-07, own-property filter, against Chrome 158: 258 of its 260, 0 extra — `HTMLFencedFrameElement` and `HTMLInstallElement` are absent; unchanged by the 1.2.0 merge |
| WebGL surface | this fork, Chrome side-by-side (2026-12-07) | prototype constants (name, value, order, attributes); fresh-context `getParameter` for every constant; null returns | **constants 298/298 (WebGL1) and 559/559 (WebGL2) identical to Chrome 158** (names, values, order, attributes); every fresh-context answer identical except GPU-dependent limits and the canvas-dependent `VIEWPORT` / `SCISSOR_BOX`; the two v4.9.1 oracle probes answered as Chrome |
| bot.sannysoft.com (2026-12-07) | public detector | row diff of the result table, 1.1.3 against 1.2.0 | **57 rows, identical** |
| TLS ClientHello (2026-12-07) | local TLS 1.3 echo, 1.1.3 against 1.2.0 | ciphers, extensions, groups, key shares, signature algorithms, ALPN | **identical**; ciphers, groups, versions and ALPN equal to Chrome 158's |
| Subresource header capture | this fork | per-destination request headers (main/iframe/script/css/img/fetch/xhr) | **all destinations Chrome-exact** |
| Audio decomposition | this fork | oscillator/compressor offline-render sums vs. Chrome | **bit-exact** (oscSum/oscMin/oscMax/compSum identical) |
| Performance benchmark | this fork | startup/nav/JS/DOM/RSS vs. pristine upstream | **cost-neutral** (+0.3%/−0.2%/−6.5%/−1.8%/+0.1%) |

## Surface to verification

| Surface | Verified by | Status |
|---|---|---|
| Claimed identity (UA, client hints, sec-ch-ua, CDP /json/version) | oracle, sannysoft, audit | ✅ Chrome 157 coherent on every surface |
| WebIDL arity/receiver error messages | oracle (behavior.control pins) | ✅ Chrome-exact messages |
| Permission query microtask ordering | oracle | ✅ deferred, spec-order |
| Window geometry | audit | ✅ framed-window model |
| Window class inventory (CSSOM/SVG/HTML/WebGL) | window-shape diff | ✅ 259/259 |
| WebGL `getParameter` native shape (null returns, extension gating, one extension object per context, GL state defaults, prototype constants) | v4.9.1 oracle battery, unit tests, Chrome side-by-side | ✅ since 1.2.0 |
| Canvas 2D fingerprint | audit (canvas-stable, per-drawing-unique) | ✅ stable and unique; ⚠️ content differs from Chrome's Skia raster (no rendering engine) |
| WebGL1/WebGL2 profile | audit, sannysoft, worker/iframe propagation | ✅ coherent Intel UHD 770 in window+worker+iframe |
| WebAudio fingerprint | audio decomposition | ✅ bit-exact |
| Workers (blob:/data:) | audit (worker alive/UA/tostring) | ✅ execute and answer |
| Subresource loading (css/img/iframe/worker) | header capture + behavioral | ✅ Chrome-shaped loads and headers |
| TLS ClientHello (ciphers, curves, GREASE, permutation, sigalgs, SCT/OCSP) | TLS echo instrument | ✅ Chrome-exact (stock build) |
| TLS ECH GREASE | TLS echo | ✅ with patches/ (boringssl); ❌ absent in stock build |
| HTTP/2 SETTINGS + WINDOW_UPDATE | H2 echo | ✅ with patches/ (curl); ❌ curl defaults in stock build |
| Trusted input behavior (bezier, overshoot, tremor) | bench driver wiring | ✅ implemented and wired; timing naturalness not independently audited |
| Residue (no JS patches, no phone-home) | audit (stealth:0%), http-debug log | ✅ native bindings only; telemetry disabled |
| Seasoning (returning visitor) | cookie round-trip instrument | ✅ --cookie-jar persists across restarts |

## Known gaps (disclosed, not fixed)

| Gap | Evidence | Notes |
|---|---|---|
| Canvas image content ≠ Chrome's rasterization | architectural | a software raster, not Skia; hash-comparing detectors can tell |
| Rendering-dependent challenge interstitials | bench traces (nestle) | requires a rendering engine; also needs IPv6 for the turnstile asset |
| reese84 (Imperva) sites | bench + Chrome control | verdicts tie with real Chrome on every proxy tier tested — IP/device reputation |
| Akamai edge denials (kohls, ray-ban, macys) | bench + Chrome control | identical verdicts for real Chrome on the same exits |
| localStorage/IndexedDB/HSTS persistence | code inspection | serve mode is stateless; cookies round-trip only |
| GeeTest smythstoys on residential IP | bench run-8 | passes on direct IP (run-7); proxy-latency timeout |
| WebGL method surface | Chrome side-by-side (2026-12-07) | the prototypes have 304 / 566 own members — Chrome's 298 / 559 constants and 5 / 6 methods — against Chrome's 444 / 793: no drawing calls, no `canvas` / `drawingBufferWidth` / `drawingBufferHeight`, WebGL1 has no `getError`, no lost-context semantics |
| WebGL extension objects | Chrome side-by-side (2026-12-07) | WebGL1 resolves only the extension names upstream's enum lists — the others answer `undefined` although `getSupportedExtensions()` lists them; WebGL2 resolves only `WEBGL_debug_renderer_info`; the objects carry no members beyond the two typed ones |
| WebGL GPU- and canvas-dependent answers | profile | `MAX_TEXTURE_SIZE` and the other limits are the pinned Intel UHD 770 values; `VIEWPORT`, `SCISSOR_BOX` and the uniform-block limits answer 0 (the context does not know its canvas) |
| CSSOM beyond the grouping rules | CSSOM probe (2026-12-07) | `@import` / `@keyframes` rules surface as a generic `CSSRule`; `CSSStyleSheet` does not inherit the `StyleSheet` global's prototype; `MediaList` has no `appendMedium` / `deleteMedium` (upstream) |

## Bench conditions of record

72/80 measured 2026-11-10 through a clean US residential proxy (sticky
session, TZ coherent with exit geo), methodology otherwise BladeBro's
published one. The same binary scores 65/80 from a datacenter-range
IP — the strictest vendors verdict on IP reputation before any
fingerprint is read, verified with real Chrome as the control at every
exit tier (pool-default and Scamalytics-pristine) tested.
