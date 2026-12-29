#!/bin/bash
# The real widget with the real player, on streams from tests/server.py.

set -uo pipefail
here=$(realpath "$(dirname "$0")")
work=$(mktemp -d)
python3 -I "$here/server.py" >"$work/port" &
server=$!
trap 'kill $server; rm -rf "$work"' EXIT
until [[ -s $work/port ]]; do
  kill -0 "$server" || exit 1
  sleep 0.05
done

export NEDERRADIO_STATIONS=$work/stations.json NEDERRADIO_TEST_SERVER=http://127.0.0.1:$(<"$work/port")
jq -n --arg base "$NEDERRADIO_TEST_SERVER" '
  [["markup", "Markup", "popular"], ["song", "Song", "rock"], ["missing", "Missing", "techno"]]
  | map({id: .[0], name: .[1], group: .[2], url: "\($base)/\(.[0])"})' >"$NEDERRADIO_STATIONS"
"$here/offscreen.sh" e2e.qml
