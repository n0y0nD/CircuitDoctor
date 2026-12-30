#!/usr/bin/env bash
# Runs FalkorDB and the app together. If either one stops, the container exits
# so the host restarts it.
set -euo pipefail

# Sized for 512 MB of RAM. When the database is full, the least recently used
# circuits are removed. Nothing is saved to disk.
redis-server \
  --bind 127.0.0.1 \
  --port "$FALKORDB_PORT" \
  --dir /data \
  --save "" \
  --appendonly no \
  --maxmemory "${FALKORDB_MAXMEMORY:-200mb}" \
  --maxmemory-policy allkeys-lru \
  --loadmodule /opt/falkordb/falkordb.so \
  THREAD_COUNT 2 OMP_THREAD_COUNT 1 NODE_CREATION_BUFFER 512 \
  MAX_QUEUED_QUERIES 25 TIMEOUT 10000 RESULTSET_SIZE 10000 &

ready=
for _ in $(seq 120); do
  if [ "$(redis-cli -h 127.0.0.1 -p "$FALKORDB_PORT" ping 2>/dev/null || true)" = PONG ]; then
    ready=1
    break
  fi
  sleep 0.5
done
if [ -z "$ready" ]; then
  echo "FalkorDB did not start within 60 seconds." >&2
  exit 1
fi
echo "FalkorDB is ready."

python -m uvicorn circuitdoctor.api:app --host 0.0.0.0 --port "$PORT" &

trap 'kill $(jobs -p) 2>/dev/null || true' TERM INT
wait -n
echo "FalkorDB or the app stopped; exiting." >&2
kill $(jobs -p) 2>/dev/null || true
exit 1
