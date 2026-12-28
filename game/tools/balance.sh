#!/usr/bin/env bash
# Runs the balance report for every enemy in parallel. Usage: GODOT=path game/tools/balance.sh
set -u
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
status=0
pids=()
for id in $(node -p "Object.keys(require('./content/enemies/enemies.json')).join(' ')"); do
  "$GODOT" --headless --path . -s tools/balance_report.gd -- --enemy="$id" --check > "$out/$id.txt" 2>&1 &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
grep -hvE '^(Godot|enemy |$)' "$out"/*.txt
rm -r "$out"
exit $status
