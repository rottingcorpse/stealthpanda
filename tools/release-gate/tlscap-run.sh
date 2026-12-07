#!/usr/bin/env bash
# usage: tlscap-run.sh <label> <binary> ; captures one ClientHello from one navigation
#
# Writes tls-<label>.jsonl into $SP_GATE_WORK (or the current directory).
# The TLS 1.3 echo needs a certificate; it is generated per run into
# $SP_GATE_WORK and never committed (a private key has no business in a
# repository, and the reference ClientHello shape does not depend on it).
set -u
label="$1"; target="$2"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${SP_GATE_WORK:-$PWD}"
out="$WORK/tls-$label.jsonl"
rm -f "$out"

cert="$WORK/tls-cert.pem"
key="$WORK/tls-key.pem"
if [ ! -s "$cert" ] || [ ! -s "$key" ]; then
  command -v openssl >/dev/null 2>&1 || { echo "FATAL: openssl not installed (needed for the TLS echo)"; exit 2; }
  openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
    -subj "/CN=127.0.0.1" -addext "subjectAltName=IP:127.0.0.1" \
    -keyout "$key" -out "$cert" >/dev/null 2>&1 \
    || { echo "FATAL: could not generate the local TLS certificate"; exit 2; }
  chmod 600 "$key"
fi

python3 "$HERE/tlscap.py" 8448 "$out" 25 "$cert" "$key" >/dev/null 2>&1 &
sleep 0.8

if [ "$target" = chrome ]; then
  "${CHROME_BIN:-/opt/google/chrome/chrome}" --headless=new \
    --user-data-dir="$WORK/chrome-tls-$label" --no-first-run \
    --ignore-certificate-errors --dump-dom https://127.0.0.1:8448/ \
    > "$WORK/tls-$label.body" 2>/dev/null
else
  timeout 25 "$target" fetch https://127.0.0.1:8448/ \
    --ca-cert "$cert" \
    > "$WORK/tls-$label.body" 2>"$WORK/tls-$label.err"
  echo "fetch rc=$?" >> "$WORK/tls-$label.err"
fi

# wait for the record (tlscap exits as soon as one ClientHello is captured)
for _ in $(seq 1 60); do
  [ -s "$out" ] && break
  sleep 0.5
done
wait 2>/dev/null || true
