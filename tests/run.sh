#!/bin/bash
# Runs the tests at the same time; prints the output of the ones that fail. limits.sh
# goes last and alone, because it measures how long things take.

cd "$(dirname "$0")" || exit 1
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

declare -A jobs=()
./files.sh >"$logs/files" 2>&1 &
jobs[files]=$!
for name in cli streams address more mpris; do
  ./$name.sh >"$logs/$name" 2>&1 &
  jobs[$name]=$!
done
./offscreen.sh widget.qml >"$logs/widget" 2>&1 &
jobs[widget]=$!
./e2e.sh >"$logs/e2e" 2>&1 &
jobs[e2e]=$!

failed=0
for name in "${!jobs[@]}" limits; do
  if [[ $name == limits ]]; then ./limits.sh >"$logs/limits" 2>&1; else wait "${jobs[$name]}"; fi
  if (($? == 0)); then
    echo "passed  $name$(grep -h '^skipped' "$logs/$name" | sed 's/^/  /')"
  else
    echo "FAILED  $name"
    grep -v '^ok ' "$logs/$name"
    failed=1
  fi
done
exit $failed
