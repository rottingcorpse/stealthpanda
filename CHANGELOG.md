# Changelog

StealthPanda carries its own semantic version, independent of upstream
lightpanda. The fork's versioning starts at 1.0.0 (2026-12-06); before
that, merges from upstream were tracked without a version number of our
own.

Every commit bumps `.version` in `build.zig.zon` and adds an entry here:

- **patch** (1.0.x) — fixes, stealth hardening, internal changes
- **minor** (1.x.0) — new features or widened browser-API surface
- **major** (x.0.0) — breaking changes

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