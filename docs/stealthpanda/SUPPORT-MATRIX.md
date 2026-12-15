# Support matrix

What is verified, by which instrument, and what is a known gap. Every
claim points at a re-runnable instrument; everything not verified is
listed as a gap. No perfect claims. Format follows BladeBro's
SUPPORT-MATRIX.md. Local verification: 2026-11-10, Chrome 157.0.8103.38
reference (Linux x86_64), StealthPanda built from this repository.
Claimed identity regenerated 2026-12-07 from Chrome 158.0.8127.107, the
Linux stable of that day, via `tools/sp-profile/capture.mjs`; the
2026-12-07 re-run below measures every surface against that same binary.
Re-verified 2026-12-06 after merging upstream lightpanda fb8330e8a and
the StealthPanda rebrand (1.0.0 -> 1.1.0): BladeBro v4.9.1 audit suite
(107 checks) and the full internal test suite re-run; the other
instruments keep their 2026-11-10 stamps (not re-run post-merge).

Re-verified 2026-12-07 after merging upstream a7e2699e5 (1.2.0), each
instrument run against the 1.1.3 binary and against the stock Chrome
158.0.8127.107 in the same environment: BladeBro v4.9.1's audit suite, boot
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
| Audit suite (`tests/vectors.html`) | BladeBro, run unmodified | webdriver/workers/WebGL/UA/geometry/console-trap/native-toString checks | **107/107** on BladeBro v4.9.1; re-run 2026-12-07 on 1.3.0, every PASS row unchanged. Earlier: 107/107 on 1.2.0 and 1.1.0, and 103/103 on the 111-check suite of its day (real Chrome: 92/100 — 8 checks pin a different GPU profile) |
| 102-probe differential oracle | BladeBro design | probe-by-probe diff vs. real Chrome in the same environment | The v4.9.1 battery has **102 probes** (`winSyms`, `gl1UnenabledRenderer` and `gl1MaxSamples` joined on 2026-11-17). **2026-12-07, 1.3.0: 86 identical / 16 expected / 1 divergent** against Chrome 158.0.8127.107, both sides pinned to a 1600×900 window (BladeBro's own geometry control). The single divergence is `innerW` (1598 vs 1600): the claim keeps a 1px-per-side WM border because `vectors.html` requires `outerWidth != innerWidth` (delta 1..40), while BladeBro's oracle baseline is WM-less (delta 0) — the two instruments contradict each other and the audit suite is the one that scores. Earlier: 80 / 19 / 0 on the 99-probe battery (2026-11-10), and 77 / 17 / 8 during the 1.2.0 re-run before the identity was regenerated |
| Stealth Bench V1 | BladeBro, run unmodified | 80 production sites, 11 anti-bot vendors, visit-plus-browse | **63–64/80 (79–80%)** across the 2026-12-09 US-proxy runs (1.3.5 and 1.3.6, two different US exit IPs; the 1.3.6 run aligned the browser timezone to the exit) with `tools/stealth-bench.mjs`, visit-only. Per vendor (1.3.6): Cloudflare 20/22, PerimeterX 12/18, Datadome 10/13, reCaptcha 6/6, Custom 5/5, Akamai 4/6, GeeTest 3/4, hCaptcha 1/3, Kasada/Shape/Temu 1/1. On a non-US residential egress the same runner scores 47/80 and 48/80, against 57/80 and 61/80 for stock Chrome 158 in the same paired runs. The historical 72/80 (2026-11-10) used an agent-driven runner and a different judge (BladeBro's published score: 68/80); visit-only makes this a lower bound under the same IP class. 1.4.0 measured 62/80 on 2026-12-12 US residential (Evomi sticky session, timezone aligned to the exit); a paired 1.3.7 control on the same egress scored 64/80, and re-testing every site that flipped between the two runs passed clean on 1.4.0 — the ~2-site gap is intermittent anti-bot variance, not a regression. **1.5.0** (the post-upstream-merge build, 2026-12-15) measured **61/80 (76.3%)** on the same Evomi US-residential methodology (sticky session, browser timezone aligned to the America/Chicago exit); against the latest 1.4.4 run's 57/80 that is net **+4**, and the two sites that flipped are egress variance, not a regression — anntaylor.com passed on re-test, and anthropologie.com returns `blank(200)` identically on 1.4.4 and 1.5.0 on the same egress in a 3-pair A/B |
| bot.sannysoft.com | public detector | UA/WebDriver/plugins/WebGL battery | **56/57** rows pass (2026-12-07); the one failure is `Broken Image Dimensions = 0x0`, present in every recorded run and in real Chrome's baseline |
| Window-shape diff | this fork | every `SVG*`/`HTML*`/`CSS*`/`WebGL*` window class vs. Chrome | **259 of Chrome's 260** native-code family globals vs headful Chrome 158.0.8127.107 (2026-12-07), 0 extra — `HTMLFencedFrameElement` is the one known gap |
| WebGL surface | this fork, Chrome side-by-side (2026-12-07) | prototype constants (name, value, order, attributes); fresh-context `getParameter` for every constant; null returns | **constants 298/298 (WebGL1) and 559/559 (WebGL2) identical to Chrome 158** (names, values, order, attributes); every fresh-context answer identical except GPU-dependent limits and the canvas-dependent `VIEWPORT` / `SCISSOR_BOX`; the two v4.9.1 oracle probes answered as Chrome |
| bot.sannysoft.com (2026-12-07) | public detector | row diff of the result table, 1.1.3 against 1.2.0 | **57 rows, identical** |
| TLS ClientHello (2026-12-07) | local TLS 1.3 echo, 1.1.3 against 1.2.0 | ciphers, extensions, groups, key shares, signature algorithms, ALPN | **identical**; ciphers, groups, versions and ALPN equal to Chrome 158's |
| Subresource header capture | this fork | per-destination request headers (main/iframe/script/css/img/fetch/xhr) | **all destinations Chrome-exact** |
| Audio decomposition | this fork | oscillator/compressor offline-render sums vs. Chrome | **bit-exact** (oscSum/oscMin/oscMax/compSum identical) |
| Performance benchmark | this fork | startup/nav/JS/DOM/RSS vs. pristine upstream | **cost-neutral** (+0.3%/−0.2%/−6.5%/−1.8%/+0.1%). Measured 2026-11-10; not re-run for 1.3.0 |

## Surface to verification

| Surface | Verified by | Status |
|---|---|---|
| Claimed identity (UA, client hints, sec-ch-ua, CDP /json/version) | oracle, sannysoft, audit, byte-diff vs the reference binary | ✅ Chrome 158.0.8127.107 coherent on every surface, byte-identical headers |
| WebIDL arity/receiver error messages | oracle (behavior.control pins) | ✅ Chrome-exact messages |
| Permission query microtask ordering | oracle | ✅ deferred, spec-order |
| Window geometry | audit | ✅ framed-window model |
| Window class inventory (CSSOM/SVG/HTML/WebGL) | window-shape diff | ✅ 259 of Chrome's 260 globals vs headful Chrome 158 (2026-12-07), 0 extra; `HTMLFencedFrameElement` missing |
| WebGL `getParameter` native shape (null returns, extension gating, one extension object per context, GL state defaults, prototype constants) | v4.9.1 oracle battery, unit tests, Chrome side-by-side | ✅ since 1.2.0 |
| Canvas 2D fingerprint | audit (canvas-stable, per-drawing-unique) | ✅ stable and unique; ⚠️ content differs from Chrome's Skia raster (no rendering engine) |
| WebGL1/WebGL2 profile | audit, sannysoft, worker/iframe propagation | ✅ coherent Intel UHD 770 in window+worker+iframe; extension lists are Chrome 158's version-gated set (33 WebGL1 / 28 WebGL2), re-derived 2026-12-07 |
| WebAudio fingerprint | audio decomposition | ✅ bit-exact |
| Workers (blob:/data:) | audit (worker alive/UA/tostring) | ✅ execute and answer |
| Subresource loading (css/img/iframe/worker) | header capture + behavioral | ✅ Chrome-shaped loads and headers |
| TLS ClientHello (ciphers, curves, GREASE, permutation, sigalgs, SCT/OCSP) | TLS echo instrument | ✅ Chrome-exact for ciphers, groups, sigalgs (incl. ML-DSA `0904-0906`), ALPN, and all 16 of Chrome's extensions — `001b` + `ca34` wired in 1.4.2, `44cd` (ALPS) in 1.4.3, `fe0d` (ECH GREASE) machinery shipped in 1.4.4 but **off by default** (next row) |
| TLS ECH GREASE | TLS echo + real-site A/B | ⚠️ shipped since 1.4.4 (in-graph boringssl patch) but **OFF by default**; `-Dech_grease=true` opts in. Encoding verified against Chrome 158 on 2026-12-12: framing, KDF/AEAD, random config id, payload-length distribution {144,176,208,240}, canonical X25519 `enc`, random payload — identical, and extension order permutes like Chrome's. **Why off:** advertising fe0d without real ECH handling trips strict Cloudflare admission — measured 2026-12-12, producthunt/glassdoor take a CF JS challenge with fe0d on across two egresses while the same build with fe0d off passes, and real Chrome (sends fe0d) passes; only strict-CF sites affected (pexels/stackexchange/genius pass either way). Re-enable once ECH client handling lands. The `client.px-cloud.net` `SslConnectError` of 2026-12-08 did not reproduce with the same patch (transient) |
| HTTP/2 SETTINGS + WINDOW_UPDATE | H2 echo | ✅ with patches/ (curl) — byte-identical to Chrome 158; ❌ stock build sends curl defaults (`MAX_CONCURRENT_STREAMS=100`, `INITIAL_WINDOW_SIZE=65536`) |
| Protected-site admission (PerimeterX, Cloudflare) | real-site probes, 2026-12-08 | ❌ denied where real Chrome on the same egress is admitted unchallenged. Documented, not fixed: see "Known gaps" and CHANGELOG 1.3.1 |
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
| Edge bot admission (PerimeterX, Cloudflare) | real-site probes 2026-12-08 | On the same egress: real Chrome 158 is admitted **unchallenged** (3/3 runs, zero challenge requests) while StealthPanda gets the challenge. Measured causes: stock HTTP/2 SETTINGS are curl's defaults, not Chrome's; 3 ClientHello extensions absent; and the challenge path needs `brunhild.challenges.cloudflare.com`, which is IPv6-only while the test environment has no global IPv6. Applying the patches closed the HTTP/2 and ClientHello extension gaps (1.4.2–1.4.4; the `client.px-cloud.net` TLS break attributed to ECH GREASE did not reproduce on 2026-12-12 — transient), but not the admission, which remains open. Open work, not a claimed capability |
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

The 2026-12-09 re-check ran on a non-US residential egress: 1.3.2 scored
47/80 and 48/80, stock Chrome 158 scored 57/80 and 61/80 in the same two
pairs (egress, `tools/stealth-bench.mjs`, classifier). The runner is
visit-only, so it is stricter than the agent-driven 2026-11-10 run; the
conclusion that matters is that Chrome also cannot reach 72 on this egress,
making the absolute figure a property of the exit IP.

The 2026-12-09 US proxy run on 1.3.5 used one sticky US residential IP and
the same visit-only runner: **64/80 (80.0%)**. The runner does not click,
scroll or dwell and treats a page with no rendered text as blocked, so this
is a lower bound under the same IP class as the 2026-11-10 72/80, which was
agent-driven with a different judge.
