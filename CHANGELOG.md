# Changelog

StealthPanda carries its own semantic version, independent of upstream
lightpanda. The fork's versioning starts at 1.0.0 (2026-12-06); before
that, merges from upstream were tracked without a version number of our
own.

Every commit bumps `.version` in `build.zig.zon` and adds an entry here:

- **patch** (1.0.x) — fixes, stealth hardening, internal changes
- **minor** (1.x.0) — new features or widened browser-API surface
- **major** (x.0.0) — breaking changes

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
  leaves the machine; the command prints that update checks are disabled.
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