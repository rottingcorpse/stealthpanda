# Changelog

StealthPanda carries its own semantic version, independent of upstream
lightpanda. The fork's versioning starts at 1.0.0 (2026-12-06); before
that, merges from upstream were tracked without a version number of our
own.

Every commit bumps `.version` in `build.zig.zon` and adds an entry here:

- **patch** (1.0.x) — fixes, stealth hardening, internal changes
- **minor** (1.x.0) — new features or widened browser-API surface
- **major** (x.0.0) — breaking changes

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