#!/usr/bin/env bash
# Plays every automatic route at once, each in its own profile: two runs in one profile spoil each other's saves.
# GAME is the program with its arguments up to "--". By default the project runs from source.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
[ -n "${GAME:-}" ] || GAME="$GODOT --headless --path ."
export GAME
home=$(mktemp -d)
export home
play() {
  dir="$home/${1//[^a-z]/_}"
  mkdir -p "$dir"
  # shellcheck disable=SC2086
  APPDATA="$(cygpath -w "$dir" 2>/dev/null || echo "$dir")" XDG_DATA_HOME="$dir" timeout 110 $GAME -- $1 >"$dir/log" 2>&1
  status=$?
  grep -aE '^(playthrough:|well route|depth route|Lars:)|ERROR|mode:|list:|fight:' "$dir/log"
  if [ $status -ne 0 ] || grep -qa 'SCRIPT ERROR' "$dir/log"; then
    echo "FAILED ($status): $1"
    exit 1
  fi
}
export -f play
printf '%s\n' "--well=ignored --lang=ru" "--playthrough --lang=ru" "--playthrough --lang=en" "--well=killed --lang=en" \
  "--well=together --lang=ru" "--well=exposed --lang=en" "--well=silent --lang=ru" \
  "--depths --lang=ru" | xargs -P "${JOBS:-4}" -I{} bash -c 'play "{}"'
status=$?
rm -r "$home"
exit $status
