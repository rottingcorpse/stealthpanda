# AGENTS.md

See [CONTRIBUTING.md](CONTRIBUTING.md) for how to open a pull request (CLA, dev setup, pre-PR checks).

## Build and tests

Run `make download-v8` once first: it fetches the prebuilt V8 archive into `.lp-cache/`, which `build.zig` picks up automatically. Without it every build compiles V8 from source (10+ minutes).

The C and Rust dependencies are built with `-Doptimize=fast` whatever `-Doptimize` is, so debug and release builds share them. Pass `ZIGFLAGS=-Ddebug_deps` to step into a dependency with a debugger.

```bash
make test                                       # Run all tests
make test F="server"                            # Filter by substring
TEST_FILTER="WebApi: #selector_all" make test   # Filter main + subtest (separator: #)
TEST_VERBOSE=true make test
TEST_FAIL_FIRST=true make test
METRICS=true make test                          # Capture allocation/duration metrics as JSON
TEST_JOBS=1 make test                           # Run in one process (default: one per CPU up to 16, or 1 when filtered)
```

The custom test runner (`src/test_runner.zig`) detects memory leaks in debug builds. **A test that allocates without freeing fails** — not just lints.

The suite is split across processes that run at the same time, each claiming the next test not yet taken. So a test can't rely on an earlier one having run, and files it writes go in `std.testing.tmpDir`, never a fixed path. Each process binds its test servers to ephemeral ports; fixtures keep addressing `127.0.0.1:9582` / `localhost:9582` (HTTP) and `:9584` (WebSocket), which libcurl routes to the real ones.

## Formatting

```bash
make fmt    # Exact command CI runs
```

`zig build` depends on the fmt step, so a local build catches drift too.

## Releasing

**Every version runs the full release gate before it ships.** Not just the
test suite:

```bash
make build                    # the release build (-Doptimize=fast + snapshot)
make release-gate             # or: ./tools/release-gate.sh zig-out/bin/stealthpanda <version>
```

`tools/release-gate.sh` is the fork's release verification: BladeBro's
107-check `vectors.html` audit and its differential oracle against the
reference stock Chrome, the audit boot self-check and consistency stamp, the
window interface inventory, WebGL prototype constants and fresh-context
answers, the TLS ClientHello shape, and bot.sannysoft.com. It needs a
BladeBro v4.9.1 checkout (`$BLADEBRO_DIR`), a local Chrome and Xvfb; it is
also wired into `tools/ci-local.sh` and into the `build-linux` job in
`.github/workflows/release.yml`, so a tag cannot publish a binary that has
not passed it.

`docs/stealthpanda/captures/<timestamp>-release-gate-<version>.log` keeps the
transcript for each release (`tools/release-evidence.sh` writes it).

The gate compares against `tools/release-gate/baseline/` and is aware that a
milestone bump *should* move the claimed identity: identity keys are required
to match the reference Chrome, every other observable must be identical to
the previous release. That is the difference between `analyze.py` /
`oraclecmp.py` (merge mode: nothing may change) and `verify-release.py` /
`oracle-release.py` (release mode: only the identity may move, and only
toward the reference).

## Versioning

Every commit bumps `.version` in `build.zig.zon` and adds a brief entry to
[CHANGELOG.md](CHANGELOG.md), sized by semantic versioning: patch for fixes
and stealth hardening, minor for new features or a widened browser-API
surface, major for breaking changes. The fork's own versioning starts at
1.0.0; upstream lightpanda versions are tracked in the entries, not in
`.version`. Tag releases (`vX.Y.Z`) on the merge/commit that carries them.

## Conventions

Mirror the patterns in neighboring files. In particular:

- `@import` alias case follows the imported file's basename (`const Frame = @import("Frame.zig")`, `const ast = @import("ast.zig")`).
- Prefer struct-init type inference (`.{ ... }`) where the expected type is known from the function signature or variable annotation.
- An object that outlives the call that created it doesn't store a `*Frame`, a `*Execution` or a `*js.Context`. It stores a handle (`src/browser/js/handle.zig`): `_frame: js.FrameHandle` from `frame.handle()`, or `_exec: js.ExecutionHandle` from `exec.handle()`.
- Decide what each use does when the handle resolves to null (throw, ignore, leave a promise pending), check it against Chrome, and add the case to `src/browser/tests/frames/navigated_realm_*.html`.
