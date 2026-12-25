#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --product sharepath
bin="$(swift build --show-bin-path)/sharepath"
"$bin" --demo | grep '4 active'
"$bin" --demo --json | /usr/bin/python3 -c '
import json, sys
doc = json.load(sys.stdin)
assert len(doc["shares"]) == 3 and len(doc["sessions"]) == 1
assert all(x["session"] == 1 for x in doc["shares"])
assert all(word not in str(doc) for word in ("/Volumes/", "storage.example", "editor", "Media"))
'
for args in '--demo --remember' '--json --paths' '--expect relative' '--demo --forget' '--bad-option'; do
  read -ra flags <<< "$args"
  code=0
  "$bin" "${flags[@]}" >/dev/null 2>&1 || code=$?
  test "$code" = 2
done
