#!/bin/bash
# Exercise the packaged app with a private home, socket and fixture.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/dist/Linden.app"
cli="${1:-$app/Contents/Helpers/linden}"
dir=$(mktemp -d /private/tmp/linden.XXXXXX)
cleanup() {
  if [[ -n "${pid:-}" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -rf "$dir"
}
trap cleanup EXIT
# Keep macOS window restoration and launch history separate from an installed copy.
ditto "$app" "$dir/Linden.app"
app="$dir/Linden.app"
plutil -replace CFBundleIdentifier -string "app.woodti.linden.fixture.$(uuidgen)" "$app/Contents/Info.plist"
codesign --force -s - "$app"
export CFFIXED_USER_HOME="$dir" HOME="$dir"
folder="$dir/Library/Application Support/Linden"
mkdir -p "$folder"
"$cli" new "Linden test $(basename "$dir")" | python3 -c '
import json,sys
m=json.load(sys.stdin)
print(json.dumps({"schemaVersion":1,"active":m["root"]["id"],"maps":[m]}))
' >"$folder/Library.json"
"$app/Contents/MacOS/Linden" -AppleLanguages '(en)' -SUEnableAutomaticChecks NO >"$dir/app.log" 2>&1 &
pid=$!
for i in {1..80}; do
  if [[ -S "$folder/live.sock" ]] && "$cli" live read >"$dir/initial.json" 2>/dev/null; then break; fi
  sleep 0.1
done
test -S "$folder/live.sock"
revision=$(python3 - "$dir" <<'PY'
import json,pathlib,sys
dir=pathlib.Path(sys.argv[1])
initial=json.loads((dir/'initial.json').read_text())
assert initial["map"]["root"]["title"]=="Linden test "+dir.name
print(initial["revision"])
PY
)
echo '[{"op":"add","parent":"selected","alias":"a","title":"Plan"},{"op":"add","parent":"a","title":"Train"}]' >"$dir/patch.json"
"$cli" live apply "$dir/patch.json" --if-revision "$revision" >"$dir/next.json"
if "$cli" live apply "$dir/patch.json" --if-revision "$revision" 2>"$dir/error"; then exit 1; fi
grep -q '"code":"conflict"' "$dir/error"
"$cli" read active >"$dir/saved.json"
"$cli" live undo >"$dir/undo.json"
"$cli" live redo >"$dir/redo.json"
python3 - "$dir" <<'PY'
import json,pathlib,sys
def read(name):
    return json.loads((pathlib.Path(sys.argv[1])/(name+'.json')).read_text())
first,second=read('initial'),read('next')
assert second['map']['root']['children'][0]['children'][0]['title']=='Train'
assert second['map']['root']['id']==first['map']['root']['id']
assert read('saved')==second['map']==read('redo')['map']
assert read('undo')['map']==first['map']
assert read('undo')['canRedoLive'] and read('redo')['canUndoLive']
print('Live editor, persistence, conflict protection and undo/redo verified.')
PY
