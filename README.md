<p align="center">
  <h1 align="center">StealthPanda</h1>
  <p align="center"><strong>Where LightPanda Meets BladeBro</strong></p>
</p>

<p align="center">
<strong>A stealth-hardened fork of the Lightpanda browser: a headless browser written in Zig that presents a stock-Chrome-shaped surface to pages, JavaScript detectors, and network fingerprinting.</strong><br>
Not a Chromium fork. Not a WebKit patch. Lightpanda's lean Zig engine, dressed as the Chrome it isn't.
</p>

## What StealthPanda is

StealthPanda is [Lightpanda](https://github.com/lightpanda-io/browser) —
the headless browser built from scratch in Zig — plus an integrated
anti-detection layer developed in this fork. Every observable a page, a
JS fingerprinting script, or a TLS/HTTP-2 probe can read has been shaped
to match a stock desktop Chrome 158 on Linux: one coherent identity
across `navigator`, client hints, canvas, WebGL, WebAudio, CSSOM,
workers, iframes, subresource headers, the TLS ClientHello, and the
HTTP/2 preface.

> **Chrome reference.** The claimed identity is Chrome `158.0.8127.107`,
> the Linux stable at the 2026-12-07 capture. It is generated from a real
> browser by [`tools/sp-profile/capture.mjs`](tools/sp-profile/README.md),
> so re-deriving it for a new milestone is one command. Full detail and
> what is measured how: [SUPPORT-MATRIX.md](docs/stealthpanda/SUPPORT-MATRIX.md).

The stealth layer was built against
[BladeBro](https://github.com/dondai44423/bladebro)'s published
methodology and verified with BladeBro's own instruments (their
107-check audit, their 102-probe differential oracle vs. real Chrome,
and their 80-site Stealth Bench). No BladeBro code is included — see
[Credits](#credits).

## Quick start

```sh
git clone https://github.com/rottingcorpse/stealthpanda && cd stealthpanda
make download-v8   # fetch the prebuilt V8 archive once (a full V8 build takes 10+ min)
make build
```

That produces a fully working StealthPanda with every JS/DOM/canvas/
audio stealth layer. Two network-level fingerprints (Chrome's exact
HTTP/2 SETTINGS and ECH GREASE in the TLS ClientHello) live in the
vendored dependencies and are enabled with the reviewed patches in
[patches/](patches/) — see
[patches/README.md](patches/README.md).

## Results (BladeBro's instruments, run unmodified)

| Instrument | Result |
|---|---|
| Stealth Bench V1 (80 sites, 11 anti-bot vendors) | **63–64/80 (79–80%)** across the 2026-12-09 US-proxy runs (1.3.5 and 1.3.6, two different US exit IPs; the second run aligned the browser timezone to the exit) with `tools/stealth-bench.mjs`, visit-only. The same runner on a non-US residential egress scores **47–48/80**, against **57–61/80 for stock Chrome 158** in two paired runs on that egress — the controlled gap is 12 sites. The historical **72/80 (90%)** was measured 2026-11-10 through a US residential proxy with an agent-driven runner and a different judge (BladeBro's published stock-Chromium score: 68/80); the visit-only runner does not click or scroll, so 63–64/80 is a lower bound under the same IP class. **1.4.0** measured **62/80** on 2026-12-12 US residential (Evomi sticky session, browser timezone aligned to the exit) — within run-to-run variance of that band; a paired 1.3.7 control on the same egress scored 64/80, and re-testing every site that flipped between the two runs passed clean on 1.4.0, so the gap is intermittent anti-bot variance, not a regression. **1.5.0** (post-upstream-merge, 2026-12-15) measured **61/80 (76.3%)** on the same Evomi US-residential methodology; vs the latest 1.4.4 run's 57/80 that is net **+4**, with the two flipped sites confirmed as egress variance (anntaylor.com passed on re-test; anthropologie.com returns `blank(200)` identically on 1.4.4 and 1.5.0 on the same egress) |
| 102-probe differential oracle vs. real Chrome | **86 identical / 16 expected / 1 divergent** (2026-12-07, Chrome 158.0.8127.107). Both sides pinned to a 1600×900 window. Identity probes (`ua`, `uadFull`, `deviceMemory`) and the height frame now equal stock; the single remaining divergence is `innerW` (1598 vs 1600), where BladeBro's two instruments contradict each other — `vectors.html` requires `outerWidth != innerWidth`, the oracle's WM-less baseline has them equal |
| 107-check local audit | **107/107** on BladeBro v4.9.1 (re-run 2026-12-07 on 1.3.0); the same suite scores real Chrome 92/100 (it pins a different GPU profile) |
| bot.sannysoft.com | **56/57** rows pass. The one failure is `Broken Image Dimensions = 0x0`, present in every recorded run including real Chrome's baseline |
| Performance vs. pristine upstream | cost-neutral (startup +0.3%, nav −0.2%, RSS +0.1%). Measured 2026-11-10; not re-run for 1.3.0 |

Per-site results and methodology conditions:
[docs/stealthpanda/README.md](docs/stealthpanda/README.md). Verified
surfaces and known gaps: [docs/stealthpanda/SUPPORT-MATRIX.md](docs/stealthpanda/SUPPORT-MATRIX.md).

## How it differs from upstream Lightpanda

The short version: upstream Lightpanda deliberately identifies itself
("Lightpanda/1.0" on every surface) and stubs or omits APIs a headless
automation browser doesn't need. StealthPanda adds a complete stealth
layer under `src/stealth/` plus small, marked hooks (`// STEALTHPANDA`)
in ~37 upstream files, changing what the browser *claims to be* and what
it *answers* — never how it's built or run:

- **One claimed identity** — Chrome 158.0.8127.107 across navigator, client
  hints, `Sec-Ch-Ua` headers, and CDP `/json/version`
- **120+ missing web APIs** — speech synthesis, media devices,
  connection, battery, GPU, the full CSSOM and SVG class families,
  WebGL object types — the window shape covers 259 of Chrome's 260
  `CSS*`/`SVG*`/`HTML*`/`WebGL*` globals; `HTMLFencedFrameElement` is the
  one known gap
- **Canvas & WebGL without a GPU** — a software rasterizer, real PNG
  encoding, and one coherent Intel GPU profile across window, worker,
  and iframe realms
- **Bit-exact WebAudio** — the sine oscillator plays Chrome's own
  wavetable; the offline-render fingerprint matches to the last bit
- **Chrome-shaped network stack** — TLS ClientHello via boringssl
  knobs, HTTP/2 SETTINGS via the curl patch, per-destination
  subresource headers, css/img/iframes/workers all load
- **Behavior & residue** — trusted-input bezier mouse paths, no
  function patches, no phone-home (upstream telemetry is disabled)

Full details: [docs/stealthpanda/README.md](docs/stealthpanda/README.md).

Upstream merges stay cheap: new code lives under `src/stealth/`, every
upstream touch-point is marked, and the fork tracks
`lightpanda-io/browser` for periodic merges.

## Credits

- **[Lightpanda](https://github.com/lightpanda-io/browser)** — the
  entire browser engine. Upstream project, AGPL-3.0, © Lightpanda
  (Selecy SAS) and contributors. StealthPanda is a fork and inherits
  the AGPL-3.0 license in full.
- **[BladeBro](https://github.com/dondai44423/bladebro)** (Apache-2.0,
  © its authors) — the inspiration and the measuring stick. The
  six-layer stealth model, the Stealth Bench V1 methodology, the
  107-check audit, and the 102-probe oracle are BladeBro's designs; this
  fork re-implemented the techniques in original Zig and used BladeBro's
  instruments unmodified as the verification bar. No BladeBro source
  code is contained in this repository.
- **Chrome** (Chromium project) — the reference implementation every
  fingerprint is shaped against.

## License

AGPL-3.0 (inherited from Lightpanda). See [LICENSE](LICENSE).
