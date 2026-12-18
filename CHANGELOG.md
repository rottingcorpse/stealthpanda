# Changelog

StealthPanda carries its own semantic version, independent of upstream
lightpanda. The fork's versioning starts at 1.0.0 (2026-12-06); before
that, merges from upstream were tracked without a version number of our
own.

Every commit bumps `.version` in `build.zig.zon` and adds an entry here:

- **patch** (1.0.x) — fixes, stealth hardening, internal changes
- **minor** (1.x.0) — new features or widened browser-API surface
- **major** (x.0.0) — breaking changes

## 1.6.0 — 2026-12-19
- Merged upstream lightpanda `main` through ade493fe7 (147 commits since
  1.5.0's base 38adfc2e2; 88 non-merge). Highlights:
  - **New / widened surface**: CDP browser-level `Fetch` (intercepts every
    target's requests), bidi `lp.getStructuredData` / `lp.getNodeDetails` /
    `browsingContext.userPromptClosed` / `Page.javascriptDialogClosed`,
    `<base target>` applied to links and forms, `window.fetch`/`matchMedia`/`open`
    resolved on the correct frame, form owner on `fieldset`/`legend`/`object`/
    `output`/`option`/`label`, `NodeList.item` takes an unsigned long, `style[0]`
    index access, `:focus`/`:target`/`:focus-within` selectors, `videoWidth`/
    `videoHeight` from the file's headers, markdown nested tables, and musl
    builds (mimalloc on musl, `MI_DEFAULT_ALLOW_THP=1`).
  - **Fixes**: flex row cross-axis alignment, hit test in paint order, `display:
    contents` children laid out in their parent's flow, shrink-to-fit capped to
    the available width, clipped aspect-ratio boxes, out-of-flow box height, every
    JavaScript MIME type runs (and the `language` attribute is checked), ids
    registered before an inserted script runs, live Range document fragments, proxy
    HTTPS-auth passthrough (`detectAuthChallenge`), `ignoreMethod` honored during
    cache checks, fragment `goto` stays in the page, `Browser.getVersion` reports
    the host platform, orderfile regenerated.
  - **Deps**: `zig-v8-fork` upgraded to v0.6.7 (V8 stays 15.5.35.13); the
    prebuilt cache is keyed on the tag, so `make download-v8` refreshes it. The
    prebuilt V8 archive name now encodes the ABI (musl gets a `_musl` suffix), so
    a musl target no longer picks up the glibc archive at link time.
- BladeBro **v4.9.2** (released 2026-12-16, the day after 1.5.0) checked and
    adopted as the gate's instrument checkout: it changes only BladeBro's own
    Rust wrapper (realbrowser/MCP/state), while the three things this fork's
    release gate reads — `tests/vectors.html`, `tests/fixtures/native_behavior.js`
    and `tools/diff_oracle` — are byte-identical to v4.9.1, so the baseline in
    `tools/release-gate/baseline/` stays valid. The gate was re-run against a
    v4.9.2 checkout (this release's transcript) and the CI pin moved v4.9.1 →
    v4.9.2. No BladeBro code is vendored.
- Conflict resolutions: six textual conflicts. `README.md` — the fork keeps its
  own StealthPanda readme. `.github/workflows/release.yml` — the fork's
  `stealthpanda` artifact naming combined with upstream's musl suffix and
  glibc-only docs step. `Window.zig` — upstream's frame-less
  `getInnerWidth`/`getInnerHeight`/`getOuterWidth` signatures (callers now pass
  no frame) with the fork's WM-side-border and browser-UI-frame stealth math
  kept inside. `http.zig` — upstream's named `sslCtxCallback` with the fork's
  ClientHello stealth hooks (GREASE sigalgs, permutation, SCT/OCSP, ECH GREASE,
  ticket clear, ML-DSA sigalgs, trust anchors) moved into it. `browser.zig` (CDP)
  — self-identification keeps deriving from `stealth/identity.zig` rather than
  upstream's host-platform reduced UA, so the CDP server's UA can never drift
  from the claimed JS UA. `input.zig` — the fork's stealth imports kept alongside
  upstream's `lp` import. Two auto-merged files also needed de-duplication:
  `libcrypto.zig` (both sides had added overlapping boringssl externs) and
  `tls_hooks.zig` (below).
- TLS integration: upstream now ships its own brotli cert-compression
  (`decompressCertBrotli`, registered in `sslCtxCallback`), which is what makes
  boringssl advertise `compress_certificate` (001b). The fork's `tls_hooks.zig`
  carried its own brotli decompressor for the same extension; registering brotli
  twice would advertise the extension twice and diverge from Chrome's
  single-entry payload (`02 00 02`), so the fork's decompressor is removed and
  `applySslCtxHooks` now adds only `trust_anchors` (0xca34). The ClientHello wire
  surface is unchanged — the gate's TLS diff confirms it is identical to Chrome
  with 001b present exactly once.
- Stealth Bench V1 (BladeBro's 80-site methodology, `tools/stealth-bench.mjs`,
  visit-only) was not run for this release. The release gate above is the hard
  gate and passed; the 80-site figure is a lower-bound measurement whose absolute
  value is a property of the residential exit IP, not the browser, so skipping it
  does not change what this release claims. It will be measured and recorded
  (README bench table) in a later entry.
- Release gate **PASS** (transcript
  `docs/stealthpanda/captures/20261219-002431-release-gate-1.6.0.log`): vectors
  107/107 (no vector lost, none newly failing), audit self-check identical,
  consistency stamp stable (audio bit-identical to Chrome), window-shape family
  gap not grown, differential oracle with no newly-divergent probe (only the
  identity + frame-model keys moved, toward the reference), WebGL prototype
  constants identical and no answer that matched Chrome before differs now
  (REGRESSION=0), TLS ClientHello identical to Chrome (ciphers / groups /
  sigalgs / ALPN / versions; `fe0d` ECH GREASE still off by default), sannysoft
  rows identical. The "UA milestone 157 -> 158" note is the fixed r2 baseline's,
  unchanged since 1.3.0 — the fork's claimed identity (Chrome 158.0.8127.107)
  did not move in this merge. Window-shape keys differing from Chrome: 11 (was
  16 at the r2 baseline).

## 1.5.0 — 2026-12-15
- Merged upstream lightpanda `main` through 38adfc2e2 (107 commits since
  1.4.4's base 7fb792dac; 69 non-merge). Highlights:
  - **New / widened surface**: CDP `DOMStorage` domain, `Network.emulateNetworkConditions` offline (+ emulated-offline state moved into `Session`, applied to WebSockets, new contexts start online), popups reported as CDP targets, `calc(...)` sizes, SVG `viewBox` / `SVGRect` `getBBox()`/`createSVGRect()`, async `document.write`, `FontFaceSet` tracking from `PageGroup`, WebCodecs transfer-buffer handling, user-preference CSS media features, `text/yaml` + `application/*+json` rendered as text, percent-decoded download filenames.
  - **Fixes**: CSS `@media` re-evaluated on viewport change, closed-`<details>` summary/computed-display and restyle-on-move, `getComputedStyle` `%` padding reported as px, XHR `loadstart` fired from `send()` (and a listener that ends `send()` stops the next `loadstart`), `<br>` ends its line, file-input default size, SVG/AVIF natural sizes, `srcset` width descriptors measured against `sizes`, dialog focus management (autofocus descendant, reentrant/nested transitions, focus-on-open), `VideoFrame`/`AudioData` overflow guards, i32-negation overflow guard, cache + URL blocklist reset on context disposal, stylesheet append/replace perf, orderfile regenerated.
  - **Deps**: `zig-v8-fork` upgraded to v0.6.6 (V8 stays 15.5.35.13); the prebuilt cache is keyed on the tag, so `make download-v8` refreshes it.
- Conflict resolutions: the only textual conflict was `README.md`, where the
  fork keeps its own StealthPanda readme (upstream's edits apply to the
  upstream readme this fork no longer carries). The 22 other files touched on
  both sides — `Session.zig`, `user_input.zig`, `bridge.zig`, `Navigator.zig`,
  `Window.zig`, `HttpClient.zig`, `http.zig`, `CDP.zig`, `Server.zig`,
  `protocol.json`, the webapi `Blob`/`Document`/`Element`/`DOMMatrix`/
  `WorkerNavigator`/`WebSocket`/`storage` files, `tools.zig`, `build.zig.zon`,
  the release workflow, `README`/`SECURITY` — auto-merged with the fork's
  `// STEALTHPANDA` hooks intact; the full test suite (2795 tests) and the
  release gate re-verified the stealth surface afterwards.
- Stealth Bench V1 (BladeBro's 80-site methodology, `tools/stealth-bench.mjs`,
  visit-only) re-run on 2026-12-15 through the same Evomi US-residential egress
  (timezone aligned to the exit): **61/80 (76.3%)**, vs **57/80** for the latest
  1.4.4 run — net **+4**, and no stealth regression. The release gate passed
  every gate (vectors 107/107, oracle with no newly-divergent probe, WebGL
  constants identical, TLS ClientHello identical to Chrome, sannysoft rows
  identical); the window-shape key set differing from Chrome shrank 16 → 11.
  The two sites that flipped versus 1.4.4 are egress variance, not a regression:
  anntaylor.com passed on re-test, and anthropologie.com returns `blank(200)`
  identically on 1.4.4 and 1.5.0 on the same egress in a 3-pair A/B.

## 1.4.4 — 2026-12-12
- ClientHello wire surface, tier 3 of the netweir gap analysis: ships the
  ECH GREASE (`fe0d`) machinery — the in-graph boringssl patch and the
  `-Dech_grease` toggle — but keeps it **off by default**. The encoding is
  Chrome-exact; enabling it is opt-in until real ECH client handling lands
  (rationale below).
  - The CTX-level ECH GREASE patch (`SSL_CTX_set_ech_grease_enabled`) now
    applies in-graph: the fork vendors lightpanda's `boringssl-zig` wrapper
    (`patches/boringssl-zig/` — upstream 5b5ad66f plus a cached
    copy+patch step mirroring `patchedCurlSource`), so a stock `make build`
    links the patched boringssl. `-Dech_grease` (default **false**) decides
    only whether the CTX hook turns the extension on. The manual `.path` flow
    and `patches/boringssl-zig-ech-grease.patch` are gone.
  - Measured, not assumed: Chrome 158's `fe0d` was captured against a local
    TLS echo (8 hellos) and compared with ours (6). The stock encoding is
    already identical — framing (outer marker, KDF `0001` HKDF-SHA256,
    AEAD `0001` AES-128-GCM), random 1-byte config id, payload length
    uniform over {144,176,208,240}, canonical X25519 `enc` (bit 255 clear,
    as RFC 9849 §6.2 asks), uniformly random payload. Extension *order*
    matches too: both sides randomly permute the same 16 extensions.
    netweir's btls `0013` policy callback (random AEAD, NSS-style length,
    `random_enc`) matches *Firefox/NSS*, not Chrome — its `random_enc` would
    move away from the reference — so no policy port was made.
  - **Why off by default:** advertising ECH GREASE without the ECH handling a
    real browser provides is a net negative. Measured 2026-12-12: with fe0d
    on, producthunt and glassdoor take a Cloudflare JS challenge on two
    independent egresses (Evomi US residential, and a second US IP), while the
    same build with fe0d off passes both — and real Chrome 159, which sends
    fe0d, passes both as well. Only strict-security CF sites are affected
    (pexels, stackexchange, genius pass with fe0d on). The ClientHello is
    otherwise byte-identical to Chrome's, so the trigger is the fe0d ×
    StealthPanda combination, not the encoding. Re-enable (`-Dech_grease=true`)
    once real ECH client handling lands.
  - The `client.px-cloud.net` `SslConnectError` measured with the opt-in
    patch in 1.3.1 does not reproduce with the same patch: direct fetches
    to px-cloud, Zillow and Fastly complete the handshake with the
    extension on (2026-12-12) — transient, not an encoding defect.
- Fix: `--help`, `help`, `<cmd> --help` and `completion <shell>` no longer
  SEGV in release builds. The proxy-without-timezone warning added in 1.3.6
  calls `Config.httpProxy()` for every mode, and its `else => unreachable`
  compiled to a jump table that read out of bounds for the `.help` and
  `.completion` tags; it now answers null for every non-HTTP mode.
  Regression test: "parseArgs help and completion modes answer httpProxy
  with null".
  - Full suite 2757/2757; release gate 8/8; `baseline/tls-pre.jsonl`
    re-recorded from this build — the third intentional hello shape change
    (after 1.4.2, 1.4.3), so the pre→post guard regresses against the new
    shape. The gate's TLS comparator also learned the new shape: the ECH
    GREASE payload length is drawn per hello from {144,176,208,240}, so
    `tlscap.py` records it and `tlscmp.py` normalizes it out of `ext_len`
    before the pre→post identity check.

## 1.4.3 — 2026-12-12
- ClientHello wire surface, tier 2 of the netweir gap analysis: the ALPS
  extension (`44cd`, `TLSEXT_TYPE_application_settings`) now advertised for
  `h2` with an empty settings value and the new codepoint — the same value
  Chrome sends. BoringSSL exposes ALPS only at the SSL level
  (`SSL_add_application_settings` / `SSL_set_alps_use_new_codepoint`), and
  curl owns the SSL object, so this lands as a second build-time curl patch,
  `patches/curl-8.23.0-chrome-alps.patch`, wired into
  `ossl_init_session_and_alpns` right after ALPN is set (boringssl offers ALPS
  only when an ALPN list is present and TLS 1.3 is available; failure is
  non-fatal). Guarded by `HAVE_BORINGSSL_LIKE`, which curl derives from
  boringssl's `OPENSSL_IS_BORINGSSL`. `patchedCurlSource` now applies both
  fingerprint patches.
- Verification: `44cd` appears in the ClientHello with the handshake still
  completing; the raw extension payload is byte-for-byte Chrome's
  (`00 03 02 68 32`). The Chrome-facing TLS deficit drops from
  `['44cd','fe0d']` to `['fe0d']` (ECH GREASE, tier 3) with nothing
  advertised that Chrome doesn't. Full suite 2757/2757. `baseline/tls-pre.jsonl`
  re-recorded from this build — the second intentional hello shape change
  after 1.4.2, so the pre->post guard regresses against the new shape.

## 1.4.2 — 2026-12-12
- ClientHello wire surface, tier 1 of the netweir gap analysis (see
  `docs/stealthpanda/NETWEIR-GAP-ANALYSIS.md`): three deltas between the
  stock hello and the Chrome 158 reference closed through boringssl's
  public API only — no patch, no new dependency.
  - ML-DSA signature schemes `0904/0905/0906` now lead the sigalgs list
    (boringssl knows `mldsa44/65/87` by name), making `sig_algs`
    identical to the reference for the first time.
  - `001b` compress_certificate advertised (brotli, IANA alg 2 — the same
    single-algorithm set Chrome sends, payload `02 00 02` verified
    byte-for-byte). Registered decompress-only: we never send client
    certificates, and a non-NULL decompress hook is all
    `cert_compression_add_clienthello` needs. New module
    `src/stealth/tls_hooks.zig` carries the hook (brotli streaming
    decoder, exact-length verified) and its tests.
  - `ca34` trust_anchors: Chrome's fixed 28-anchor list (184-byte wire
    body, byte-for-byte identical to netweir's chrome-158 profile capture
    and to a recording from local Chrome 159), sent via
    `SSL_CTX_set1_requested_trust_anchors`. Does not affect certificate
    verification.
- Release gate: the Chrome-facing TLS deficit drops from
  `['001b','44cd','ca34','fe0d']` to `['44cd','fe0d']` (ALPS and ECH
  GREASE remain — tiers 2/3 of the analysis), with nothing advertised
  that Chrome doesn't. `baseline/tls-pre.jsonl` re-recorded from this
  build: the first *intentional* hello shape change since 1.3.0, so the
  pre→post regression guard now regresses against the new shape. The
  full BladeBro bench passes 8/8 on this binary (vectors 107/107,
  sannysoft 56/56 rows).

## 1.4.1 — 2026-12-12
- Docs-only. Recorded the 1.4.0 BladeBro bench result in the README and the
  SUPPORT-MATRIX: **62/80** on 2026-12-12 US residential (Evomi sticky session,
  browser timezone aligned to the exit), within run-to-run variance of the
  63–64/80 band. A paired 1.3.7 control on the same egress scored 64/80, and
  re-testing every site that flipped between the two runs passed clean on
  1.4.0 — the ~2-site gap is intermittent anti-bot variance, not a regression.
  No code change; the release gate is unaffected.

## 1.4.0 — 2026-12-12
- Merged upstream lightpanda `main` through 7fb792dac (243 commits since
  1.3.7's base): CSS `column-rule-width`/length-validity fixes, `white-space:
  pre-line` in `innerText`, disabled-`select` option selection, `noscript` and
  closed-`details` layout, popups are now full Pages, `Page.getLayoutMetrics`
  scroll reporting, `DOM.getNodeForLocation`, `configureLoading`'s `media`
  resource type, MCP in-band tool error codes, and the CI/orderfile refreshes.
- Conflict resolutions kept the fork's behaviour: the V8-context drain in
  `Session.replaceRootImmediate` sits next to upstream's popup-inheritance
  rewrite; the pointer-path tracking (1.3.7) rides on upstream's new
  `routeMouse` gesture plumbing; `io.stealthpanda/errorCode` joins
  `io.stealthpanda/searchEngine` under the fork's MCP meta namespace; the
  docs CI step takes upstream's `-Ddev_fast` shared-V8 build under the fork's
  artifact name.
- Dropped the fork's presence-grade `CSSLayerBlockRule` window stub: upstream
  now ships the real class (PR #5077), and a later-registered stub shadowed
  it, breaking `instanceof CSSLayerBlockRule` for real layer rules. The
  grouping-rule family comment in `bridge.zig` now names it too.

## 1.3.7 — 2026-12-12
- CDP `Input.dispatchMouseEvent` with `mouseMoved` no longer teleports the
  pointer when a client jumps more than 100 px: the jump is expanded into a
  human-like path (`stealth_behavior.mousePath`) and every step is dispatched
  as trusted input at an 8 ms cadence before the jittered final position.
  Small moves keep the existing micro-tremor; stood-down builds still move to
  the exact coordinates. The last pointer position is tracked per page
  (`PointerButtons.last_x`/`last_y`).
- `tools/stealth-bench.mjs` performs a fixed browse gesture (a 10-step eased
  mouse curve, a wheel scroll and settle waits) after the document settles and
  before content sampling, so behavioural sensors see input telemetry on both
  measured browsers instead of a pure-load visit.

## 1.3.6 — 2026-12-09

- `navigator.connection` is a real `EventTarget`, as in Chrome:
  `instanceof EventTarget` is true, `addEventListener`/`removeEventListener`/
  `dispatchEvent` are present, and `onchange` is a writable handler backed by
  the page's listener list. The 1.3.2 object had the writable property but
  not the prototype chain.
- `navigator.presentation` and `navigator.scheduling` exist with Chrome's
  shape (`defaultRequest`/`receiver` null, `isInputPending()` false). Missing
  objects were a one-line feature check.
- Service workers are enabled in stealth builds. On secure pages
  `'serviceWorker' in navigator` is true and registration/activation works;
  the stood-down internal-test build keeps the upstream default (off). This
  removes a feature check that Incapsula/reese84 and Cloudflare challenge
  scripts read.
- `document.fonts.size` no longer adds the four bundled faces. Chrome's
  FontFaceSet is document-scoped: it lists the page's `@font-face` entries,
  not installed fonts, so a page with none reports 0. The 1.3.1 change was
  based on the opposite reading and made every page differ from Chrome.
- A proxy without `--timezone` now logs a warning at startup: the browser
  would present the host zone against a foreign exit IP, which a page reads
  from `Intl`/`Date`. The 2026-12-09 US-proxy bench ran in that state.
- Stealth Bench V1 on 1.3.6 through a sticky US residential IP, timezone
  aligned to the exit (`tools/stealth-bench.mjs`, visit-only): **63/80
  (78.8%)**. 1.3.5 on a different US exit scored 64/80. The coherence fixes
  moved one site each way (science.org now passes; lululemon.com and
  seatgeek.com newly block), inside run-to-run variance, so the aggregate is
  unchanged; the local non-US score stayed at 48/80.

## 1.3.5 — 2026-12-09

- HTTP/2 fingerprint now matches Chrome 158 exactly: the initial SETTINGS
  (HEADER_TABLE_SIZE 65536, ENABLE_PUSH 0, INITIAL_WINDOW_SIZE 6291456,
  MAX_HEADER_LIST_SIZE 262144), the connection WINDOW_UPDATE of 15663105, and
  the pseudo-header order `:method, :authority, :scheme, :path` (curl sent
  `:method, :scheme, :authority, :path`). The curl patch is applied to a
  build-time copy of the dependency, so a stock `make build` ships it instead
  of requiring a hand-patched dependency tree. Measured against tls.peet.ws:
  the Akamai HTTP/2 fingerprint is byte-identical to Chrome 158's.
- `WEBGL_debug_renderer_info` answers `"Google Inc. (Intel)"` for
  UNMASKED_VENDOR_WEBGL instead of a bare `"Intel"`: Chrome reports the ANGLE
  form `Google Inc. (<GL vendor>)`. The bare form was a browser that cannot
  exist next to the ANGLE-shaped renderer string.
- The curl patch header now uses `a/` and `b/` labels rather than paths from
  the tree it was developed in, so it applies with `-p1` anywhere.
- `tools/stealth-bench.mjs`: a navigation that outlives the CDP command
  timeout (lightpanda answers `Page.navigate` at load, Chrome at commit) now
  falls through to DOM sampling instead of recording a blank page. Proxy
  latency made this visible; two sites were scored blank purely on the
  command timeout.
- Stealth Bench V1 on 1.3.5 through a single sticky US residential IP:
  **64/80 (80.0%)** with `tools/stealth-bench.mjs` (visit-only). The same
  runner scores 47/80 and 48/80 on the non-US residential egress used
  earlier, where stock Chrome 158 scores 57/80 and 61/80 in paired runs. The
  2026-11-10 figure of 72/80 used an agent-driven runner and a different
  judge; the visit-only runner does not click or scroll and counts a page
  with no rendered text as blocked, so 64/80 is a lower bound for the same
  IP class, not a regression against 72. The 16 blocks: zoro.com,
  science.org, nestle.com, wayfair.com, pacsun.com, ralphlauren.com,
  anthropologie.com, kohls.com, wsj.com, g2.com, hermes.com, boots.com,
  davidjones.com, smythstoys.com, ray-ban.com, macys.com.

## 1.3.4 — 2026-12-09

- Documentation: bench and instrument conditions are now described by their
  egress, environment and measurement pairs instead of by the computer that
  produced them. No release document refers to a specific machine. No
  browser-behaviour change.

## 1.3.3 — 2026-12-09

- Documentation: the Stealth Bench re-check row now states the measured facts
  precisely — the same 12 sites pass stock Chrome in both pairs and fail on
  StealthPanda in both, and one site goes the other way — instead of
  implying a fixed per-run total gap. No browser-behaviour change.

## 1.3.2 — 2026-12-09

- `navigator.connection.onchange` is a writable event-handler property, as in
  Chrome. A getter-only accessor made `connection.onchange = fn` throw
  `TypeError: Cannot assign to read only property 'onchange'`; douyin.com hit
  it during bootstrap and aborted its initialisation. The handler is stored as
  a page-tracked v8 global (the getter returns the same function, a
  non-callable assignment clears it), and the object is allocated lazily
  instead of inline, so its address can no longer alias the Navigator's.
- A long-lived CDP session no longer wedges after a dozen navigations. A Page
  keeps every iframe's V8 context until `Page.deinit`, and a client that only
  drives `Page.navigate` never reached a destruction-queue drain, so retired
  pages accumulated contexts until `MAX_CONTEXTS` (128) made every later
  navigation fail with `TooManyContexts` — permanently, because the live page
  held the contexts. Root navigations now drain retired pages first, the cap
  is 1024, and the check runs before any allocation. Reproduced on 1.3.1
  (genius.com, then every navigation failed) and fixed in 1.3.2.
- Privacy: the release-gate baselines stored the real IANA timezone of a
  capture run. The gate only needs both sides to agree, so the capture layer
  now writes a placeholder for it (and `tzOffset: 0`) and the committed
  baselines were scrubbed to match. Nothing in the repository now names the
  environment, place or network a capture came from.
- `tools/stealth-bench.mjs`: the Stealth Bench V1 runner used for the 1.3.1
  check is committed, so the 80-site number can be reproduced. It visits each
  task's site in one persistent session and classifies block vs. pass from
  page signatures plus a content floor.
- Bench re-check on 1.3.2 (2026-12-09), 80 sites, one persistent profile,
  `tools/stealth-bench.mjs`: **47/80 and 48/80** on a non-US
  residential egress, against **57/80 and 61/80 for stock Chrome 158**
  measured in the same two pairs with the same egress, runner and classifier.
  The runner is visit-only (navigate, wait up to 30s for the best render) and
  counts a page as blocked on an anti-bot wall signature or when nothing
  rendered; it is stricter than an agent that clicks and scrolls. Run-to-run
  movement is a few sites on both sides; the consistent gap is 12 sites.
- The 1.3.1 figure of 46/80 recorded earlier today is not a valid reference:
  that run hit the context-exhaustion bug above at the eleventh site, so
  every later navigation failed. The 1.3.0 figure of 44/80 came from the same
  broken runner and has the same defect. The 2026-11-10 figure of 72/80 was
  measured through a US residential proxy with an agent-driven runner and a
  different judge; stock Chrome itself reaches only 57–63/80 on that egress,
  so 72 is not reachable in that environment by any browser, and the
  controlled comparison above is the one to hold this build to.
- Sites stock Chrome passes in both runs and this build does not (12):
  anntaylor.com, boots.com, davidjones.com, doordash.com, expedia.com (429),
  macys.com, mckinsey.com, ralphlauren.com, smythstoys.com, temu.com (400),
  wayfair.com, zillow.com. One site goes the other way in both runs
  (priceline.com). Three of the twelve return nothing at all to this build
  (boots.com, davidjones.com, smythstoys.com) while Chrome renders them —
  grounds for the next investigation.

## 1.3.1 — 2026-12-08

- Canvas 2D honours `fillStyle`/`strokeStyle`. `rasterFillText` wrote only
  the alpha channel, so every glyph was black; `currentFillColor()` returned
  a hardcoded black anyway. Filling the same rect in red and then blue
  produced byte-identical PNGs — a one-line detector catch.
- The root cause was deeper than the constant: `RGBA.parse` understood only
  hex and named colours, so `rgb()`, `rgba()`, `hsl()` and `hwb()` all fell
  through to black. Canvas now resolves colours through the CSS colour
  parser (`parseCss`), so a page gets the colour it asked for.
- Collapsed the duplicated glyph loop: the context and the raster each had
  their own copy, so a fix in one could miss the other.
- `document.fonts.size` reports the four TrueType faces compiled into the
  binary (DejaVu Sans/Sans Mono, roman+bold) instead of 0. A browser that
  claims to have no fonts at all is a headless tell. The stood-down test
  surface still reports only page-registered faces, which is what upstream's
  `document_fonts_size` test asserts.
- Investigated the two protected sites that deny 1.3.0 (Zillow via
  PerimeterX, DoorDash via Cloudflare) and measured the network-level cause
  rather than guessing. Against Chrome 158.0.8127.107 on the same egress,
  **real Chrome is never challenged at all** (three runs, zero challenge
  requests), while the fork is. The remaining measured deltas are:
  - HTTP/2 SETTINGS: stock sends curl's defaults
    (`MAX_CONCURRENT_STREAMS=100, INITIAL_WINDOW_SIZE=65536, ENABLE_PUSH=0`);
    the optional curl patch makes it byte-identical to Chrome
    (`HEADER_TABLE_SIZE=65536, ENABLE_PUSH=0, INITIAL_WINDOW_SIZE=6291456,
    MAX_HEADER_LIST_SIZE=262144`). Verified in `patches/`.
  - TLS ClientHello: 13 of Chrome's 16 extensions with the ECH GREASE patch
    applied (12 without); `001b` compress_certificate, `44cd`
    delegated_credentials and `ca34` remain absent.
  - Neither closing the HTTP/2 gap nor enabling ECH GREASE opens the sites:
    Zillow's challenge then fails at `client.px-cloud.net` with
    `SslConnectError`, and DoorDash's needs
    `brunhild.challenges.cloudflare.com`, which is IPv6-only while the test
    environment has no global IPv6 address (measured: `curl -6` fails, `-4`
    returns 200).
  - This is recorded, not fixed. The patch sets remain optional and opt-in,
    and 1.3.1 ships the stock build.
- The gate ran again on 1.3.1 and passes.

## 1.3.0 — 2026-12-07

- Claimed identity moved from Chrome `157.0.8103.38` to `158.0.8127.107`,
  the Linux stable at the time of the capture. The capture is now committed
  (`tools/sp-profile/`) instead of a gitignored instrument that no checkout
  had, so the claim is re-derivable rather than inherited.
- Fixed a self-contradiction that predated the milestone bump: the UA claimed
  `Google Chrome` while `navigator.userAgentData.brands` and `Sec-Ch-Ua`
  carried a Chromium-only two-brand list. Chrome 158 sends three
  (`Chromium`;v=158, `Not.A/Brand`;v=24, `Google Chrome`;v=158), so the
  fork does too. The Client Hints list is not masked by UA reduction, so
  this pairing was readable from any fingerprinting script.
- One source of truth for every version stamp: the UA, the brands, the CDP
  `Browser.getVersion` `jsVersion`/`revision`, `/json/version`'s
  `V8-Version`/`WebKit-Version`, and the per-destination Accept strings now
  all derive from `src/stealth/profile_data.zig`. Previously the V8 version
  and WebKit revision were hardcoded twice, and `Browser.getVersion.revision`
  (`@9e6ded5a…`) disagreed with the hash `/json/version` advertised
  (`@a733b5af…`) — a pairing no real Chrome produces, since Chrome reports
  the same revision in both. Both now report `@03768130…` as Chrome 158 does.
- `src/stealth/identity.zig` gains two coherence tests: the UA's
  `Chrome/X.0.0.0` token must match the captured full version, a product
  brand must be present, and the real (non-GREASE) brands must spell the
  UA's milestone. The GREASE brand is deliberately exempt — its version is
  unrelated to the milestone by construction.
- WebGL extension lists re-derived against Chrome 158 and split into
  version-gated and GPU-gated sets. `WEBGL_polygon_mode` is SwiftShader-only
  on 158 and was being claimed by an Intel/ANGLE profile; it is gone, and
  `WEBGL_shader_pixel_local_storage` (version-gated, was missing) is in.
  WebGL1's list was already exactly Chrome 158's version-gated set.
  `profile_data.zig` carried a second, dead copy of both lists (35/29 vs the
  33/28 the contexts actually served); it is removed, so the module the
  contexts answer from is the only one.
- Window shape: added `HTMLInstallElement`, which Chrome 158 exposes on
  desktop builds. The measured shape is now **259 of Chrome's 260**
  `CSS*`/`SVG*`/`HTML*`/`WebGL*` globals, 0 extra; `HTMLFencedFrameElement`
  is the one remaining gap and is listed as such in the support matrix.
- Fixed the claimed window frame, which had been assumed rather than
  measured. Chrome 158 reports `outerHeight - innerHeight == 87` (tabs +
  omnibox) while the fork subtracted 144 px, so `outerHeight - innerHeight`
  gave 144 where a real Chrome gives 87 — readable from any page.
  `innerHeight`, `innerWidth`, `visualViewport.height` and
  `documentElement.clientHeight` now derive from one pair of constants in
  `src/stealth/identity.zig` and cannot drift apart. The 1px-per-side WM
  border (`outerWidth - innerWidth == 2`) is kept deliberately: BladeBro's
  `vectors.html` requires that delta to be non-zero and `<= 40`
  ("outer-inner-width", "outerwidth-plausible"), and dropping it failed two
  vectors outright.
- The release gate drives the subject's window to the same 1600×900 BladeBro
  pins for its stock reference (`Emulation.setDeviceMetricsOverride`), so
  geometry is compared like-for-like instead of "maximized 1080p" against a
  1600×900 window. The one remaining oracle divergence is `innerW` (1598 vs
  1600): the two BladeBro instruments disagree by construction — `vectors.html`
  demands a non-zero width delta, its oracle's WM-less Xvfb baseline reports
  zero — and the audit suite is the one that scores.
- `navigator.appVersion` now returns the UA minus its `Mozilla/` prefix, as
  Chrome does, instead of a hardcoded platform token (`"5.0 (X11)"`). The old
  value contradicted `navigator.userAgent` on the same object — a pairing no
  real browser produces, and one the release gate surfaced. A unit test pins
  the relationship so a future milestone bump cannot desync it.
- `navigator.deviceMemory` now reports a 32 GB desktop tier instead
  of a stale 16. BladeBro's oracle flagged it as `dm` (stock 32, subject 16).
- Verified after the change, against
  `Chrome 158.0.8127.107`: `/json/version` and `Browser.getVersion` are
  byte-identical to the reference's; navigation, XHR and image `Accept` and
  `Sec-Ch-Ua` headers are byte-identical; `navigator.userAgentData.brands`,
  the window shape and the WebGL1/2 extension lists match; 2633/2633 tests
  pass.
- Added `tools/release-gate.sh` (`make release-gate`) — full verification for
  every released binary: BladeBro's 107-check vectors suite and differential
  oracle, the audit boot self-check and consistency stamp, the window
  interface inventory, WebGL prototype constants, TLS ClientHello shape, and
  bot.sannysoft.com. `tools/stealth-check.sh` could not run from a clean
  checkout because it depends on the private `instruments/` directory; this
  gate reconstructs the same measurements from BladeBro v4.9.1 (used
  unmodified, never vendored) so every release is verifiable.

## 1.2.0 — 2026-12-07

- Merged upstream lightpanda `main` (`a7e2699e5`, 21 commits / 8 pull
  requests since `9d543a733`). Engine changes, none touching a stealth hook:
  - CSSOM grouping rules are real (#4999): `MediaList`, `CSSGroupingRule`,
    `CSSConditionRule`, `CSSMediaRule` and `CSSSupportsRule` are implemented,
    so an `@media` block surfaces as a `CSSMediaRule` with `media`,
    `conditionText` and nested `cssRules`/`insertRule`/`deleteRule`; style
    rules (CSS nesting) get `insertRule`/`deleteRule`.
  - HTML: a `<meta>` charset past the first 1024 bytes is honored, and the
    late scan stops at the first non-head tag (#4961).
  - Input: popover invokers activate on dispatched mouse clicks, and click
    activation targets survive listener mutations (#4974).
  - Layout: two float-related crashes fixed (#5001); CSS default `display`
    fixed (#5000).
  - MCP/agent `click` and `press` follow delayed popups by default and take
    `waitForPopup: false` to skip the watch (#4987).
  - `orderfile` hot profile regenerated (#5003); zenai bumped so gateway
    quota refusals are not retried (#5011).
- Merge resolution: upstream's five new CSSOM classes collided with this
  fork's presence-grade stubs of the same names. Two interfaces with one
  `Meta.name` both install on `window` and the later one wins, so the stubs
  would have shadowed the real classes (and failed upstream's new
  `css/media_rule` test). The stubs are removed from `src/stealth/webapi/`;
  pages now get upstream's implementations, and `media instanceof
  CSSMediaRule`, the prototype chain and `MediaList` behave as in Chrome.
- BladeBro: no new release — `v4.9.1` (2026-12-03) is still the newest tag
  and npm version, the one this fork is verified against. Re-running its
  instruments did surface one update not yet incorporated: the v4.9.1
  differential-oracle battery gained three probes on 2026-11-17 (after this
  fork's last oracle stamp), two of which flagged the fork's WebGL answers.
  WebGL `getParameter` now has the native semantics those probes pin:
  - a pname the context generation does not answer is `null`, as in Chrome —
    it was 0. Which pnames are answered was measured on stock Chrome 158 by
    scanning the GL enum ranges (82 for WebGL1, 132 for WebGL2) rather than
    typed from memory; a WebGL2 context reports the `INVALID_ENUM` once from
    `getError()`.
  - `UNMASKED_VENDOR_WEBGL` / `UNMASKED_RENDERER_WEBGL` answer `null` until
    `WEBGL_debug_renderer_info` is enabled on that context; the GPU identity
    used to be readable without the extension.
  - Extension objects are one per context (`[SameObject]`), carry Chrome's
    interface names (`WebGLDebugRendererInfo`, `WebGLLoseContext`), and are no
    longer installed as `window` or worker globals — Chrome exposes none of
    them there.
- Fixes found by the same Chrome side-by-side, all older than this release:
  - mis-transcribed GL constants. `SUBPIXEL_BITS` was 3402 (Chrome: 3408);
    the buffer-bit and viewport answers were keyed one to three hex digits
    off, so `RED_BITS` read 0, `DEPTH_BITS` and `STENCIL_BITS` read 8 and
    `MAX_VIEWPORT_DIMS` read 0; five of six WebGL2 limits were keyed to the
    wrong enums and read 0 (`MAX_DRAW_BUFFERS`, `MAX_COLOR_ATTACHMENTS`,
    `MAX_3D_TEXTURE_SIZE`, `MAX_ARRAY_TEXTURE_LAYERS`,
    `MAX_TRANSFORM_FEEDBACK_SEPARATE_ATTRIBS`).
  - A WebGL2 context reported `WebGL 1.0 (OpenGL ES 2.0 Chromium)` in
    `VERSION` and the ES 1.0 string in `SHADING_LANGUAGE_VERSION`; it now
    names the ES 3.0 backend.
  - `MAX_VIEWPORT_DIMS`, the `ALIASED_*` ranges, `BLEND_COLOR`,
    `COLOR_CLEAR_VALUE` and `DEPTH_RANGE` answer with `Int32Array` /
    `Float32Array` as Chrome does (they were 0, or a four-element plain
    array); `COLOR_WRITEMASK` with its boolean array.
  - a fresh context answers its GL state as Chrome does: the state booleans
    (`BLEND`, `DEPTH_TEST`, …) as booleans, and the non-zero defaults
    (`FRONT_FACE` 2305, `DEPTH_FUNC` 513, `ACTIVE_TEXTURE` 33984,
    `PACK_ALIGNMENT` 4, the stencil masks, …) instead of 0 — 33 values,
    measured on stock Chrome and the same on every backend.
  - `MAX_RENDERBUFFER_SIZE`, `SAMPLES`, `SAMPLE_BUFFERS` and the WebGL2
    uniform/varying component limits have profile values.
  - every GL enum constant Chrome 158 has on `WebGLRenderingContext.prototype`
    (298) and on `WebGL2RenderingContext.prototype` (559) is on the fork's
    prototypes, in Chrome's order and with its values and property
    attributes — read off the reference implementation (data, not code).
    The fork had 31 and 19; a missing one left `gl.MAX_…` undefined and sent
    the probe into `getParameter(0)`.
- Tests: three unit tests on the `getParameter` semantics and the measured
  pname tables run with the suite (2627 → 2630).
- Build: a failed V8 snapshot build no longer reports "Build OK (snapshot
  cached)". The Makefile's cached-snapshot recipe ran `exit 1` inside a
  `( … )` subshell, so a compile error still cached the previous
  `src/snapshot.bin` under the new source hash, and every later `make build`
  reused that stale blob — the binary's runtime code was current while its
  snapshot-baked class names and prototype constants were not. The failure
  now leaves the recipe shell, and `src/snapshot.bin` is removed before the
  build so nothing stale can be cached.
- `tools/ci-local.sh` (the fork's pre-push CI): the V8 prebuilt tag and
  version are read from `.github/actions/install/action.yml`, as the Makefile
  does — the script had stayed on zig-v8 `v0.6.2` while the tree builds
  against `v0.6.4`, which links a snapshot made for another V8 build. It also
  fetches with `curl` when `wget` is absent, reuses the archive
  `make download-v8` already cached, and no longer reports "no chrome binary"
  when the V8 fetch is what failed.

## 1.1.3 — 2026-12-06

- Merged upstream/main (`9d543a733`, 2 commits: #4979 "deb: declare the
  arm64 binary's glibc 2.38 requirement"). The Debian packaging workflow
  now declares `libc6 (>= 2.35)` on amd64 and `libc6 (>= 2.38)` on arm64
  via a `min_glibc` matrix variable; the fork's rebranded package
  metadata (maintainer, homepage, description) is kept. No engine,
  stealth, or build-code changes — packaging metadata only.

## 1.1.2 — 2026-12-06

- The MCP/agent `extract` schema walker no longer crashes on a malformed
  schema. Per spec and Chrome, `textContent` is `null` on Document and
  Doctype nodes; the walker roots at `document`, so a schema entry missing
  `fields`/`attr`/`selector` (e.g. a JSON-Schema-shaped object) reached
  `document.textContent.trim()` and threw a raw TypeError. It now returns
  null there, so the call ends in the walker's friendly "no schema selector
  matched" error instead. Engine behavior is unchanged — the null getter is
  spec-correct (verified against dom.spec.whatwg.org and MDN).

## 1.1.1 — 2026-12-06

- `version --check` no longer phones home: the upstream update endpoint
  (telemetry.lightpanda.io) is never contacted and no version information
  leaves the device; the command prints that update checks are disabled.
  The flag itself stays so existing invocations keep working. Privacy
  hardening; opt-in telemetry remains a separate, off-by-default system.

## 1.1.0 — 2026-12-06
Product rebrand: the browser is now **StealthPanda**.
- The binary is `stealthpanda` (was `lightpanda`). The build banner, CLI
  usage hints, crash-report message (now pointing at this repo's issue
  tracker), Debian package metadata, nix package, shell-completion test
  harness, and the fork's CI artifact/binary names all carry the new name.
- Identity-stood-down surfaces (internal test builds only — production
  still presents the claimed Chrome identity) now say StealthPanda:
  internal User-Agent `StealthPanda/1.0`, stock CDP `/json/version` body
  (`StealthPanda` browser + `StealthPanda-Version` field), BiDi
  `browserName` capability, and the JS test-harness runner detection
  (`testing.js` UA-prefix gate moved with them).
- Opt-in telemetry env var renamed `LIGHTPANDA_ENABLE_TELEMETRY` →
  `STEALTHPANDA_ENABLE_TELEMETRY`; telemetry stays OFF by default.
- MCP surface: `serverInfo.name` is `stealthpanda`, tool descriptions
  reference `stealthpanda mcp`, and the search-result `_meta` key is
  `io.stealthpanda/searchEngine` (was `io.lightpanda/…`).
- Agent and app surfaces: welcome banner, LLM prompt text, Codex-auth
  User-Agent and authorization message, per-user app-data directory
  (`…/stealthpanda`), Prometheus `build_info` HELP text, and the
  keenable search client title.
- Build: the Makefile now caches the V8 snapshot by a hash of its inputs
  (browser sources, prebuilt V8 archive, Zig version, flags), so
  unchanged rebuilds skip the ~10-minute snapshot step.
- Kept deliberately: AGPL copyright notices and upstream author emails
  (legally required), the internal `@import("lightpanda")` module path and
  file names (renaming them would destroy upstream mergeability — the
  fork's core value), upstream attribution in README/CHANGELOG/SECURITY,
  V8 prebuilt download URLs, the dormant Cloud gateway subsystem
  (`LIGHTPANDA_TOKEN`), and the disabled-by-default telemetry/crash
  endpoints.

## 1.0.1 — 2026-12-06

Stealth hardening.

- `navigator.languages` is now a frozen array, matching Chrome: the same
  instance is returned on every read, `Object.isFrozen()` is true, and it
  is not extensible. Previously each read built a fresh unfrozen array —
  flagged by BladeBro's `languages-frozen` vector (the one failure of the
  v4.9.1 suite after the 1.0.0 merge; 106/107 → 107/107).
- The frozen array is cached per Navigator/WorkerNavigator and keyed by an
  epoch bumped whenever `Accept-Language` override is set or cleared
  (CDP `Emulation.setAcceptLanguageOverride` / clear), so cached values
  stay correct across emulation changes.
- `navigator.language` now reads the effective override directly instead
  of the first element of a freshly built array (same value, one less
  allocation per read).
- Internal: the navigator fixture derives its expected UA-CH brand version
  from the build version (injected by the test runner) instead of
  hardcoding it, so the suite stays green across version bumps.

## 1.0.0 — 2026-12-06

First StealthPanda release under the fork's own versioning.

- Merged upstream lightpanda `main` (`fb8330e8a`, 478 commits since the
  previous merge point `240f6b81a`; releases 1.0.6/1.0.7 era).
- Kept the fork's fingerprint-grade stealth WebGL stack (WebGL1 in
  `canvas/WebGLRenderingContext.zig`, WebGL2 in `src/stealth/webapi/WebGL.zig`)
  and dropped upstream's no-op WebGL (`--experimental-features webgl`),
  which would have answered fingerprint probes with stub values.
- Adopted upstream structural improvements that don't conflict: context
  cache-match via `Canvas.webglVersion`, `noteUnsupported(.webgl)` status
  notes on refused GL contexts, lazy interface installation in Snapshot,
  CDP input `modifiers`.
- Dependency bumps: zig-v8-fork a5ee18a1 → e06bef51 (prebuilt v0.6.4),
  zenai cf858440 → ab58cbf0.