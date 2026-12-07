#!/usr/bin/env bash
# Run the release gate and keep its transcript as release evidence.
#
#   tools/release-evidence.sh [label]
#
# Writes docs/stealthpanda/captures/<timestamp>-release-gate-<label>.log
# (append-only evidence, matching how the other instruments are recorded)
# and exits with the gate's status.
set -u
cd "$(dirname "$0")/.."

LABEL="${1:-$(grep -oP '(?<=\.version = ")[^"]+' build.zig.zon)}"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="docs/stealthpanda/captures/${STAMP}-release-gate-${LABEL}.log"
mkdir -p "$(dirname "$OUT")"

echo "release evidence for $LABEL -> $OUT"
set -o pipefail
./tools/release-gate.sh ./zig-out/bin/stealthpanda "$LABEL" 2>&1 | tee "$OUT"
rc=${PIPESTATUS[0]}

echo
echo "transcript: $OUT"
if [ "$rc" -eq 0 ]; then
  echo "release gate PASSED for $LABEL"
else
  echo "release gate FAILED for $LABEL — do not release"
fi
exit "$rc"
