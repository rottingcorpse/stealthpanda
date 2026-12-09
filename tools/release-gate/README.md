# release-gate — full verification for every released binary

Run this for **every** version before it ships:

```sh
make build                                  # the release build (-Doptimize=fast)
./tools/release-gate.sh zig-out/bin/stealthpanda 1.3.0
```

Exit 0 means every gate passed. Exit non-zero means **do not release** —
the failing gate is printed.

## Why this exists

`tools/stealth-check.sh` is the fork's original gate, but it depends on the
private `instruments/` directory (`sp_vectors.py`, `sp_oracle.py`,
`sp_tls.py`, `sp_detectors.py`, and a Chrome-for-Testing binary). That
directory is not in the repository, so from a clean checkout the fork's own
gate cannot run at all. This gate is the same measurement, reconstructed
from sources that are available, so a release is verifiable by anyone.

## What it measures

| # | Gate | Instrument | What it proves |
|---|---|---|---|
| 1 | vectors | BladeBro v4.9.1 `tests/vectors.html`, unmodified | The 107-check audit suite still scores 107/107, and no vector that passed before now fails. |
| 2 | selfcheck | BladeBro `audit` boot self-check expression | `navigator.webdriver` false, no `cdc_*` leak, plugins present, all hooks native. |
| 3 | stamp | BladeBro `audit` consistency stamp | Canvas/audio/screen/GL are stable within the build, and audio is bit-identical to Chrome. Identity keys are allowed to move, but only to the reference value. |
| 4 | shape | Interface inventory walk | The window does not lose interface globals, and the CSS/SVG/HTML/WebGL family gap vs Chrome does not grow. |
| 5 | oracle | BladeBro `tools/diff_oracle` (real `oracle.py` classify + EXPECTED table) | No probe diverges from the reference stock Chrome outside the documented mask surface. |
| 6 | gl | WebGL prototype constants and fresh-context `getParameter` | Every constant name/value/order matches Chrome, and no answer that matched Chrome before differs now. |
| 7 | tls | Local TLS 1.3 echo, ALPN h2+http/1.1 | The ClientHello shape (ciphers, extensions, groups, key shares, sigalgs) has not drifted from the reference capture. |
| 8 | sannysoft | bot.sannysoft.com row diff | The public detector's result rows are unchanged. |

## Requirements

- A BladeBro **v4.9.1** checkout at `$BLADEBRO_DIR`
  (default `/tmp/opencode/bladebro-upstream`). Their scripts are used
  unmodified and are never copied into this repository — the fork states
  that no BladeBro code is included.
- A local Chrome/Chromium as the reference, at `/opt/google/chrome/chrome`
  or on `PATH`.
- `python3`, `node` ≥ 22 (global `WebSocket`), `openssl` and `Xvfb` for the
  reference window.

## Reading the result across a version bump

The claimed identity (UA, client hints, `deviceMemory`) is **expected** to
change when the Chrome milestone moves — that is the point of a version
bump. The gate is built so that:

- identity keys are judged against the **reference Chrome**, by the oracle
  gate (5), not against the previous release;
- every *other* observable is required to be identical to the previous
  baseline, so a bump cannot carry an unrelated regression;
- the vectors audit must still be 107/107, which is what catches a
  fingerprint that became self-contradictory.

That is why a passing run after a milestone bump shows a different `ua` in
gate 3 while gate 5 reports **zero** divergences: the new UA equals the
reference Chrome's, and nothing else moved.

## Baselines

`baseline/` holds the reference captures the gates compare against:

- `pre.json`, `chrome.json` — the previous release and the reference Chrome
  (gates 1–4)
- `oracle-stock.json`, `oracle-pre.json` — oracle battery captures (gate 5)
- `allconsts-chrome.json`, `defaults-chrome.json`, `glprobe2-*` — WebGL
  reference answers (gate 6)
- `baseline/tls-pre.jsonl`, `baseline/tls-chrome.jsonl` — ClientHello shapes
  (gate 7). The gate's own certificate is generated per run, never stored.
- `baseline/sanny-pre.json` — detector rows (gate 8)

Refresh a baseline only when the *reference* changes (a new Chrome
milestone), never to make a failing gate pass.

## Files

`probe.mjs`, `oracle.mjs`, `ev.mjs`, `sannyrun.mjs` and the `*.py`
comparators are this fork's harness. `vectors.html` and
`fixtures/native_behavior.js` are read from `$BLADEBRO_DIR` at run time by
`release-gate.sh`; they are not stored here.

Comparators used by the release gate:

- `verify-release.py` — gates 1–4 (vectors, selfcheck, stamp, shape, fp).
  It knows that a milestone bump is *supposed* to move the identity, so it
  requires identity keys to equal the reference while demanding every other
  observable be identical.
- `oracle-release.py` — gate 5, same idea for the differential battery.
- `glcmp.py`, `constcmp.py` — gate 6 (WebGL answers and constants).
- `tlscmp.py` — gate 7 (ClientHello shape).
- `sannycmp.py` — gate 8 (detector rows).

`analyze.py` and `oraclecmp.py` are the merge-mode comparators: they assert
that *nothing* changed, which is right for an upstream merge and wrong for a
version bump. Kept for that case.
