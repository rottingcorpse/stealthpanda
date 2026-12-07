# sp-profile — Chrome identity capture

Samples a real Chrome/Chromium over CDP and writes the Zig capture that
`src/stealth/profile_data.zig` is generated from.

This exists because the claim in the READMEs ("matches Chrome X") is only
worth anything if it can be re-derived. The previous generation path named
`instruments/sp_profile_dump.py`, which was gitignored and never committed,
so a clean checkout could not answer "is the claimed identity current?".
The TLS/WebGL reference JSON was gitignored too.

## Usage

```sh
# Capture the real UA + real GPU. DISPLAY must point at a live X display.
DISPLAY=:99 node tools/sp-profile/capture.mjs --chrome /opt/google/chrome/chrome --display --write && make build

# Inspect without touching the tree
node tools/sp-profile/capture.mjs --chrome /usr/bin/chromium

# Keep the raw sample alongside the data
node tools/sp-profile/capture.mjs --chrome <bin> --display --json /tmp/capture.json
```

| Flag | Meaning |
|---|---|
| `--chrome <path>` | browser binary; defaults to `$CHROME_PATH`, then well-known install paths |
| `--display` | headful launch on `$DISPLAY`; gives the real UA and real GPU |
| `--write` | rewrite `src/stealth/profile_data.zig` |
| `--json <path>` | also write the raw capture |

## Always capture headful when it will land

A `--headless=new` sample reports two lies:

- the UA says `HeadlessChrome/…`, which is not what any desktop Chrome sends;
- WebGL runs on SwiftShader, whose extension list is **not** what an Intel,
  AMD or NVIDIA desktop exposes. `OVR_multiview2`, `WEBGL_polygon_mode` and
  `EXT_shader_texture_lod` appear on SwiftShader and are absent on Mesa;
  `KHR_parallel_shader_compile`, `WEBGL_blend_func_extended`,
  `EXT_disjoint_timer_query*` and `EXT_texture_norm16` do the reverse.

So a headless capture is fine for reading the milestone and the CDP stamps,
and misleading for anything GPU-shaped. The tool warns when it runs headless.

## What one capture yields

- `navigator.userAgent` and `uaFullVersion`
- `userAgentData.brands` / `fullVersionList` — desktop Chrome ships **three**
  brands (Chromium, the GREASE `Not.A/Brand` entry, the product brand). A
  two-entry list that omits the product brand pairs a `Google Chrome` UA with
  a Chromium-only hint list; no real Chrome does that.
- `Browser.getVersion.jsVersion` (V8) and `.revision` (WebKit hash) — Chrome
  reports the same revision hash in `/json/version`'s `WebKit-Version`, so
  the fork derives both from this one value.
- the `Accept` header per destination (document, image, style, script, fetch)

Deliberately **not** captured here: WebGL extension lists. Those live in
`src/stealth/gl_profile.zig`, which is the module the live contexts answer
from. A second copy in generated data is exactly how this fork ended up
shipping two disagreeing lists (35/29 in `profile_data.zig` vs the 33/28
that `gl_profile.zig` actually served).

## After a capture

1. `make test F="identity"` — the coherence tests in `src/stealth/identity.zig`
   assert UA major == brand majors == full version, that the product brand is
   present, and that the UA's `Chrome/X.0.0.0` token matches the captured
   full version.
2. Re-measure the GL surface if the milestone moved; `gl_profile.zig` carries
   the version-gated extension lists and is not generated.
3. Bump `.version` and add a CHANGELOG entry (see `AGENTS.md`).
4. Restamp `docs/stealthpanda/SUPPORT-MATRIX.md` for whatever was re-run.
