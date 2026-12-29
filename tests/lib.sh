# Sourced by cli.sh, streams.sh, own.sh, address.sh, more.sh, limits.sh and mpris.sh: bin/nederradio on local streams. Silent
# (--ao=null), off the session bus, and with its own state and runtime
# directories, so a radio that is already playing is left alone.
# Needs ffmpeg and python3 on top of what nederradio itself needs.

set -uo pipefail

RADIO=$(realpath "$(dirname "${BASH_SOURCE[0]}")/../bin/nederradio")
WORK=$(mktemp -d /tmp/nederradio-test.XXXXXX) # short: a socket path has a limit of 108 bytes
export XDG_STATE_HOME=$WORK/state XDG_RUNTIME_DIR=$WORK/run
export NEDERRADIO_STATIONS=$WORK/stations.json NEDERRADIO_MPV_OPTS=--ao=null
export NEDERRADIO_MPRIS=$WORK/none DBUS_SESSION_BUS_ADDRESS=unix:path=$WORK/bus
mkdir "$XDG_RUNTIME_DIR"
# Own stations are looked for in the music folder of the desktop, so that moves too.
export XDG_CONFIG_HOME=$WORK/config
OWN=$WORK/Music/NederRadio
mkdir "$XDG_CONFIG_HOME"
echo "XDG_MUSIC_DIR=\"$WORK/Music\"" >"$XDG_CONFIG_HOME/user-dirs.dirs"

STATE_FILE=$XDG_STATE_HOME/nederradio/state.json
SERVERS=()

cleanup() {
  "$RADIO" stop 2>/dev/null
  # shellcheck disable=SC2046
  kill $(players) "${SERVERS[@]}" 2>/dev/null
  rm -rf "$WORK"
}
trap cleanup EXIT

# --- Fixtures

python3 -I "$(dirname "${BASH_SOURCE[0]}")/server.py" >"$WORK/port" &
SERVERS+=($!)
until [[ -s $WORK/port ]]; do
  kill -0 "${SERVERS[0]}" || exit 1
  sleep 0.05
done
BASE=http://127.0.0.1:$(<"$WORK/port")

jq -n --arg base "$BASE" '
  ["song", "markup", "control", "long", "latin", "same", "empty", "break", "slogan", "advert", "promo", "dashes", "show", "later", "die", "drop", "missing", "hang", "refuse", "crumbs", "stall", "sdp"]
  | map({id: ., name: "Test FM \(.)", group: "popular", url: "\($base)/\(.)"})
  + [{id: "refused", name: "Refused", group: "popular", url: "http://127.0.0.1:1/x"}]' >"$NEDERRADIO_STATIONS"

# --- Helpers

asked() { # station: how often its stream was requested
  python3 -I -c 'import sys, urllib.request as u; print(u.urlopen(sys.argv[1]).read().decode())' "$BASE/count/$1"
}

failed=0

is() { # what, expected, actual
  if [[ $2 == "$3" ]]; then
    echo "ok    $1"
  else
    echo "FAIL  $1: expected '$2', got '$3'"
    failed=1
  fi
}

own_id() { # name: the id of an own station
  "$RADIO" list | jq -r --arg name "$1" '.[] | select(.group == "own" and .name == $name) | .id'
}

get() { "$RADIO" status | jq -r "$1"; }

# Waits until a status field has a value, and tells what it was in the end.
wait_for() { # jq path, value, seconds
  local value deadline=$((SECONDS + $3))
  while value=$(get "$1") && [[ $value != "$2" ]] && ((SECONDS < deadline)); do sleep 0.1; done
  echo "$value"
}

players() { # pids of our own mpv processes only
  local dir
  for dir in /proc/[0-9]*; do
    [[ $(tr '\0' '\n' 2>/dev/null <"$dir/cmdline") == mpv$'\n'*"--input-ipc-server=$XDG_RUNTIME_DIR/"* ]] && echo "${dir#/proc/}"
  done 2>/dev/null
}

count_players() { players | wc -l; }

mpv_property() { # name, or name and new value
  jq -nc '{command: (["\(if $ARGS.positional[1] then "set" else "get" end)_property", $ARGS.positional[0]]
    + ($ARGS.positional[1:] | map(fromjson)))}' --args "$@" |
    socat -t 1 - "UNIX-CONNECT:$XDG_RUNTIME_DIR/nederradio/mpv.sock" | jq -c 'select(has("error")) | .data'
}

finish() {
  ((failed)) && echo 'FAILED' || echo 'All passed'
  exit "$failed"
}
