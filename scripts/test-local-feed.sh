#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
web=$(mktemp -d)
cp dist/appcast.xml "$web/"
python3 -u -m http.server 0 --bind 127.0.0.1 --directory "$web" > "$web/server.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; rm -rf "$web"' EXIT
for i in {1..50}; do
  port="$(sed -n 's/^Serving HTTP on 127.0.0.1 port \([0-9]*\) .*/\1/p' "$web/server.log")"
  [[ -z "$port" ]] || break
  sleep 0.1
done
test -n "$port"
scripts/check-update.sh "http://127.0.0.1:$port/appcast.xml"
