#!/usr/bin/env bash
# Checks upload, review, tracing and comparison on a running copy.
# Usage: deploy/smoke-test.sh http://localhost:10000
set -euo pipefail
base=${1:?Give the base URL}
base=${base%/}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

post() { curl -fsS -m 60 -X POST -H 'Content-Type: application/json' "$@"; }
expect() {
  if [[ "$2" != *"$3"* ]]; then
    echo "FAIL: $1 (expected $3)" >&2
    echo "${2:0:600}" >&2
    exit 1
  fi
  echo "ok: $1"
}
upload() {
  curl -fsS -m 60 -X POST -H 'Content-Type: application/octet-stream' \
    --data-binary "@$work/$1" "$base/api/circuits?filename=$1" |
    grep -oE '"circuit_id":"[0-9a-f]{32}"' | cut -d'"' -f4
}

expect "database connected" "$(curl -fsS -m 60 "$base/api/status")" '"graph_storage":"connected"'
expect "website loads" "$(curl -fsS -m 60 "$base/")" '<title>'

curl -fsS -m 60 -o "$work/circuits.zip" "$base/downloads/circuitdoctor-test-circuits.zip"
unzip -qo "$work/circuits.zip" -d "$work"
faulty=$(upload 01-wiring-issue.net)
fixed=$(upload 02-corrected-wiring.net)

expect "short is found" "$(post "$base/api/circuits/$faulty/review")" '"rule":"power_ground_short"'
expect "route is traced" "$(post -d '{"from_ref":"A1","from_pin":"5","to_ref":"D1","to_pin":"2"}' \
  "$base/api/circuits/$fixed/path")" '"hops":5'
expect "fix is confirmed" "$(post -d "{\"corrected_id\":\"$fixed\"}" \
  "$base/api/circuits/$faulty/compare")" '"resolved":1'
echo "All checks passed."
