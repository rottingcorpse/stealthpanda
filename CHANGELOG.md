# Changelog

StealthPanda carries its own semantic version, independent of upstream
lightpanda. The fork's versioning starts at 1.0.0 (2026-12-06); before
that, merges from upstream were tracked without a version number of our
own.

Every commit bumps `.version` in `build.zig.zon` and adds an entry here:

- **patch** (1.0.x) — fixes, stealth hardening, internal changes
- **minor** (1.x.0) — new features or widened browser-API surface
- **major** (x.0.0) — breaking changes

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