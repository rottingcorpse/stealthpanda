#!/usr/bin/env bash
# STEALTHPANDA: full release verification for one binary.
#
#   tools/release-gate.sh <binary> <label> [port-base]
#
# Run this for EVERY version before it is released. It is the fork's
# release gate, reconstructed so it works from a clean checkout: the older
# tools/stealth-check.sh depends on the private instruments/ directory
# (sp_vectors.py, sp_oracle.py, sp_tls.py, sp_detectors.py, and a
# Chrome-for-Testing binary), which is not in the repository.
#
# This gate needs, on the host:
#   - a BladeBro v4.9.2 checkout at $BLADEBRO_DIR (default
#     /tmp/opencode/bladebro-upstream). Their scripts are used UNMODIFIED
#     and are never vendored: the fork states no BladeBro code is included.
#     v4.9.2 changes only BladeBro's own Rust wrapper; the instruments this
#     gate reads (tests/vectors.html, tests/fixtures/native_behavior.js,
#     tools/diff_oracle) are byte-identical to v4.9.1, so the baseline in
#     tools/release-gate/baseline/ (captured under v4.9.1) stays valid.
#   - a local Chrome/Chromium (the reference) on PATH or at
#     /opt/google/chrome/chrome
#   - python3 and node (>= 22, for the global WebSocket)
#   - Xvfb for the headful reference window (script starts one if needed)
#
# Gates, in order:
#   1. vectors    BladeBro's 107-check audit suite (tests/vectors.html)
#   2. selfcheck  BladeBro `audit` boot self-check rows
#   3. stamp      canvas/audio/screen/ua/gl stability; audio bit-exact vs Chrome
#   4. shape      window interface inventory vs Chrome (must not grow the gap)
#   5. oracle     differential oracle battery vs the SAME environment's stock Chrome
#   6. gl         WebGL prototype constants + fresh-context getParameter
#   7. tls        ClientHello shape vs the reference capture
#   8. sannysoft  public detector, row diff
#
# Exit 0 only when every gate passes.
#
# Reading the result across a version bump: the claimed identity (UA, client
# hints, deviceMemory) is EXPECTED to change when the milestone moves. The
# gate therefore fails on any *other* drift, and the identity keys are
# checked against the reference Chrome by the oracle gate, not against the
# previous release.
set -u
if [ $# -lt 2 ]; then
  echo "usage: $0 <binary> <label> [port-base]"
  exit 2
fi
# Resolve to an absolute path BEFORE we cd into the harness directory: the
# gate changes cwd, and a relative binary path would break every later step.
B="$(cd "$(dirname "$1")" 2>/dev/null && pwd)/$(basename "$1")"
[ -x "$B" ] || { echo "FATAL: not an executable: $1"; exit 2; }
L="$2"; P="${3:-9400}"

HERE="$(cd "$(dirname "$0")" && pwd)"
GATE="$HERE/release-gate"
BLADEBRO_DIR="${BLADEBRO_DIR:-/tmp/opencode/bladebro-upstream}"
export BLADEBRO_DIR

WORK="${SP_GATE_WORK:-$(mktemp -d /tmp/release-gate-XXXXXX)}"
mkdir -p "$WORK"
export SP_GATE_WORK="$WORK"
cd "$GATE" || exit 2

echo "##### release gate"
echo "##### binary:  $B"
echo "##### version: $("$B" version 2>&1 | tail -1)"
echo "##### label:   $L"
echo "##### chrome:  $(/opt/google/chrome/chrome --version 2>/dev/null || command -v google-chrome-stable || echo '<not found>')"
echo "##### bladebro: $BLADEBRO_DIR ($(cd "$BLADEBRO_DIR" 2>/dev/null && git describe --tags 2>/dev/null || echo '?'))"
echo "##### work:    $WORK"
echo

# The vectors page and native_behavior.js come from the BladeBro checkout, so
# they are served from a temp dir rather than copied into this repository.
mkdir -p "$WORK/www/fixtures"
cp "$GATE/../release-gate/vectors.html" "$WORK/www/" 2>/dev/null || \
  cp "$BLADEBRO_DIR/tests/vectors.html" "$WORK/www/"
cp "$BLADEBRO_DIR/tests/fixtures/native_behavior.js" "$WORK/www/fixtures/"
printf '<!doctype html><html><head><meta charset="utf-8"><title>blank</title></head><body>blank</body></html>\n' > "$WORK/www/blank.html"

# Serve the two origins the harness expects (vectors on 8765, blank on 8766).
# Reuse the port if something is already serving it: a previous gate run, or a
# developer's own server, should not make the gate fail spuriously.
port_ok() { curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$1" 2>/dev/null; }

if [ "$(port_ok http://127.0.0.1:8765/vectors.html)" = "200" ]; then
  echo "note: :8765 already serving vectors.html — reusing"
  SRV1=""
else
  ( cd "$WORK/www" && exec python3 -m http.server 8765 --bind 127.0.0.1 ) >/dev/null 2>&1 &
  SRV1=$!
fi
if [ "$(port_ok http://127.0.0.1:8766/blank.html)" = "200" ]; then
  echo "note: :8766 already serving blank.html — reusing"
  SRV2=""
else
  ( cd "$WORK/www" && exec python3 -m http.server 8766 --bind 127.0.0.1 ) >/dev/null 2>&1 &
  SRV2=$!
fi
cleanup() {
  [ -n "${SRV1:-}" ] && kill "$SRV1" 2>/dev/null
  [ -n "${SRV2:-}" ] && kill "$SRV2" 2>/dev/null
  [ -n "${XVFB_PID:-}" ] && kill "$XVFB_PID" 2>/dev/null
}
trap cleanup EXIT
sleep 1

for u in http://127.0.0.1:8765/vectors.html http://127.0.0.1:8766/blank.html; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$u")
  [ "$code" = "200" ] || { echo "FATAL: $u returned $code"; exit 2; }
done

# Headful reference window for the Chrome capture (vectors page needs a real
# window; the harness launches Chrome itself, so only the display is needed).
if [ ! -e /tmp/.X11-unix/X99 ]; then
  command -v Xvfb >/dev/null 2>&1 || { echo "FATAL: Xvfb not installed"; exit 2; }
  Xvfb :99 -screen 0 1920x1080x24 >/dev/null 2>&1 &
  XVFB_PID=$!
  sleep 2
fi
export DISPLAY="${DISPLAY:-:99}"

rc=0
run() {
  echo "--- $*"
  "$@"
  local r=$?
  [ $r -ne 0 ] && { echo "  ^ gate exited $r"; rc=1; }
  return 0
}

# Same, but capture stdout into a file (the WebGL probes emit their JSON there).
run_to() {
  local out="$1"; shift
  echo "--- $* > $out"
  "$@" > "$out"
  local r=$?
  [ $r -ne 0 ] && { echo "  ^ gate exited $r"; rc=1; }
  return 0
}

need() { [ -e "$1" ] || { echo "FATAL: missing baseline $1"; exit 2; }; }
for f in baseline/pre.json baseline/chrome.json baseline/oracle-stock.json \
         baseline/oracle-pre.json baseline/sanny-pre.json \
         baseline/allconsts-chrome.json baseline/defaults-chrome.json \
         baseline/glprobe2-chrome.json baseline/glprobe2-pre.json \
         baseline/tls-pre.jsonl baseline/tls-chrome.jsonl \
         baseline/glprobe.js baseline/glworker.js baseline/defaults.js \
         baseline/allconsts.js; do
  need "$f"
done
[ -d "$BLADEBRO_DIR/tools/diff_oracle" ] || { echo "FATAL: BLADEBRO_DIR has no tools/diff_oracle"; exit 2; }

# 1-4: one CDP session captures vectors, selfcheck, stamp, shape, fp.
run node probe.mjs "$L" sp "$B" http://127.0.0.1:8765/vectors.html \
    http://127.0.0.1:8766/blank.html "$WORK/$L.json" "$P"
run python3 verify-release.py baseline/pre.json "$WORK/$L.json" baseline/chrome.json

# 5: differential oracle against the reference stock Chrome.
run node oracle.mjs "$L" sp "$B" https://example.com "$WORK/oracle-$L.json" $((P + 1))
run python3 oracle-release.py baseline/oracle-stock.json baseline/oracle-pre.json "$WORK/oracle-$L.json"

# 6: WebGL constants and fresh-context answers. These probes write their JSON
# to stdout, so capture it — reading a stale file would silently pass.
run_to "$WORK/glprobe2-$L.json" node ev.mjs "$B" http://127.0.0.1:8766/blank.html baseline/glprobe.js
run_to "$WORK/glworker-$L.txt"  node ev.mjs "$B" http://127.0.0.1:8766/blank.html baseline/glworker.js
run_to "$WORK/allconsts-$L.json" node ev.mjs "$B" http://127.0.0.1:8766/blank.html baseline/allconsts.js
run_to "$WORK/defaults-$L.json"  node ev.mjs "$B" http://127.0.0.1:8766/blank.html baseline/defaults.js
run python3 glcmp.py baseline/glprobe2-chrome.json baseline/glprobe2-pre.json "$WORK/glprobe2-$L.json"
run python3 constcmp.py baseline/allconsts-chrome.json "$WORK/allconsts-$L.json" baseline/defaults-chrome.json "$WORK/defaults-$L.json"
echo "--- worker realm (OffscreenCanvas WebGL1)"
echo "  chrome: $(cat baseline/glworker-chrome.txt 2>/dev/null)"
echo "  $L: $(cat "$WORK/glworker-$L.txt" 2>/dev/null)"

# 7: TLS ClientHello.
run ./tlscap-run.sh "$L" "$B"
run python3 tlscmp.py baseline/tls-pre.jsonl "$WORK/tls-$L.jsonl" baseline/tls-chrome.jsonl

# 8: public detector.
run node sannyrun.mjs "$L" "$B" "$WORK/sanny-$L.json" $((P + 6))
run python3 sanny-release.py baseline/sanny-pre.json "$WORK/sanny-$L.json"

echo
if [ $rc -eq 0 ]; then
  echo "================ RELEASE GATE: PASS ($L) ================"
else
  echo "================ RELEASE GATE: FAIL ($L) — do not release ================"
fi
exit $rc
