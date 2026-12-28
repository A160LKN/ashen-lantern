#!/usr/bin/env bash
# Runs the unit tests. GUT skips a test file that does not parse, so that is an error here.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
log=$(mktemp)
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd 2>&1 | tee "$log"
status=$?
if grep -qE 'SCRIPT ERROR|Failed to load script' "$log"; then
  echo "tests: script errors found"
  status=1
fi
rm "$log"
exit $status
