#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cli="${1:-.build/debug/LindenCLI}"
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
"$cli" new "Forest Walk" --out "$dir/one.json"
echo '[{"op":"add","parent":"root","title":"Trail","alias":"t"},{"op":"add","parent":"t","title":"Sunrise"}]' |
  "$cli" apply "$dir/one.json" --out "$dir/two.json"
"$cli" validate "$dir/two.json" | grep '"topics":3'
"$cli" markdown "$dir/two.json" | "$cli" import - | "$cli" validate - | grep '"depth":3'
if "$cli" new Conflict --out "$dir/one.json" 2>"$dir/error"; then exit 1; fi
"$cli" markdown "$dir/one.json" | grep '^# Forest Walk$'
if echo '[{"op":"remove","id":"root"}]' | "$cli" apply "$dir/two.json" --out "$dir/bad.json" 2>"$dir/error"; then exit 1; fi
test ! -e "$dir/bad.json"
"$cli" schema | python3 -c 'import json,sys; assert json.load(sys.stdin)["type"] == "array"'
# Live commands must not fall back to the real library when no editor is connected.
if CFFIXED_USER_HOME="$dir" HOME="$dir" "$cli" live read >"$dir/result" 2>"$dir/error"; then exit 1; fi
grep -q '"code":"unavailable"' "$dir/error"
test ! -s "$dir/result"
