#!/bin/bash
# Every command of bin/nederradio, its saved state, and many commands at once.

source "$(dirname "$0")/lib.sh"

echo '# start'
is 'nothing saved yet' '{"state":"stopped","station":null,"last":null,"volume":70,"title":null,"favorites":[]}' "$("$RADIO" status)"
is 'list' "$(jq -c . "$NEDERRADIO_STATIONS")" "$("$RADIO" list | jq -c .)"
"$RADIO" stop
is 'stop when stopped' stopped "$(get .state)"
"$RADIO" toggle
is 'first toggle takes the first station' song "$(get .station)"

echo '# play, switch, stop, toggle'
before=${EPOCHREALTIME/./}
"$RADIO" play song
is 'play returns within a second' 1 $(((${EPOCHREALTIME/./} - before) < 1000000))
is 'plays' playing "$(wait_for .state playing 5)"
is 'title' 'Artist - Song' "$(wait_for .title 'Artist - Song' 3)"
"$RADIO" play markup
is 'named after the station in the volume mixer' '"Test FM markup"' "$(mpv_property options/title)"
is 'switched' markup "$(get .station)"
is 'plays after the switch' playing "$(wait_for .state playing 5)"
is 'one player after the switch' 1 "$(count_players)"
"$RADIO" stop
is 'stopped, not an error' '{"state":"stopped","station":null,"last":"markup","title":null}' "$("$RADIO" status | jq -c '{state, station, last, title}')"
is 'no player after stop' 0 "$(count_players)"
"$RADIO" toggle
is 'toggle plays the last station' markup "$(get .station)"
"$RADIO" toggle
is 'toggle stops' stopped "$(get .state)"
"$RADIO" toggle song
is 'toggle with a station plays that one' song "$(get .station)"
"$RADIO" stop
"$RADIO" toggle gone
is 'or the last one when it is gone' song "$(get .station)"
"$RADIO" stop
rm "$STATE_FILE"
"$RADIO" favorite gone 2>/dev/null
is 'an unknown favourite, whatever it looks like' 'nederradio: unknown station: --gone' "$("$RADIO" favorite --gone 2>&1)"
is 'saves nothing' 1 "$([[ -e $STATE_FILE ]]; echo $?)"
"$RADIO" play markup
"$RADIO" stop
"$RADIO" play nonsense 2>/dev/null
is 'unknown station is refused' 1 $?
"$RADIO" play '../x"; id' 2>/dev/null
is 'strange station is refused' 1 $?
"$RADIO" play 2>/dev/null
is 'missing argument' 2 $?
is 'and none of those saved anything' markup "$(get .last)"
is 'nothing started by those' 0 "$(count_players)"

echo '# next and prev'
"$RADIO" play song
"$RADIO" prev
is 'prev wraps to the end' refused "$(get .station)"
"$RADIO" next
is 'next wraps to the start' song "$(get .station)"
"$RADIO" next
is 'next' markup "$(get .station)"
"$RADIO" stop
"$RADIO" prev
is 'prev from stopped starts at the last station' song "$(get .station)"

echo '# volume'
"$RADIO" volume 30
is 'set' 30 "$(get .volume)"
is 'applied live' 30 "$(mpv_property volume | jq floor)"
"$RADIO" volume +5
is 'up' 35 "$(get .volume)"
"$RADIO" volume -10
is 'down' 25 "$(get .volume)"
"$RADIO" volume -100
is 'not below 0' 0 "$(get .volume)"
"$RADIO" volume +999
is 'not above 100' 100 "$(get .volume)"
"$RADIO" volume 08
is 'leading zero' 8 "$(get .volume)"
for bad in abc 1.5 '' -- '5;id' 1000; do
  "$RADIO" volume "$bad" 2>/dev/null
  is "refused: '$bad'" 2 $?
done
"$RADIO" stop
"$RADIO" volume 42
"$RADIO" play song
is 'kept for the next player' 42 "$(mpv_property volume | jq floor)"

echo '# favourites'
"$RADIO" favorite song
"$RADIO" favorite latin
is 'added' '["song","latin"]' "$(get '.favorites | tojson')"
"$RADIO" favorite song
is 'removed' '["latin"]' "$(get '.favorites | tojson')"
"$RADIO" favorite nonsense 2>/dev/null
is 'unknown station is refused' 1 $?

echo '# damaged state file'
"$RADIO" stop
for damage in '' '{"last":' 'null' '[]' '{"last":7,"volume":"loud","favorites":"song"}' '{"last":"nonsense","volume":-3,"favorites":[1,null,"nonsense",{}]}'; do
  printf '%s' "$damage" >"$STATE_FILE"
  is "defaults: $damage" '[null,70,[]]' "$("$RADIO" status | jq -c '[.last, .volume, .favorites]')"
done
echo '{"last":"song","volume":500,"favorites":["song","x","song","latin"]}' >"$STATE_FILE"
is 'the good parts are kept' '["song",70,["song","latin"]]' "$("$RADIO" status | jq -c '[.last, .volume, .favorites]')"
"$RADIO" volume 50
is 'repaired by the next write' '{"last":"song","volume":50,"favorites":["song","latin"]}' "$(<"$STATE_FILE")"
is 'no temporary files left' 'state.json state.json.damaged' "$(ls -A "$XDG_STATE_HOME/nederradio" | paste -sd' ')"

echo '# many commands at once'
jobs=()
for id in song markup control long latin song markup control long latin; do
  "$RADIO" play $id &
  jobs+=($!)
done
wait "${jobs[@]}"
is '10 plays, one player' 1 "$(count_players)"
is '10 plays, playing' playing "$(wait_for .state playing 5)"
is 'the player is the reported station' "$BASE/$(get .station)" "$(mpv_property path | jq -r .)"
"$RADIO" play song # five further on is a stream that plays
jobs=()
for _ in {1..5}; do
  "$RADIO" next &
  jobs+=($!)
  "$RADIO" volume +1 &
  jobs+=($!)
done
wait "${jobs[@]}"
is '5 nexts, one player' 1 "$(count_players)"
is '5 nexts all count' same "$(get .station)"
is '5 volume steps all count' 55 "$(get .volume)"
is 'mpv does not hold the lock' '' "$(readlink "/proc/$(players)/fd/"* | grep -F "$WORK/run/nederradio/lock")"
is 'the lock is free' 0 "$(flock -n "$XDG_RUNTIME_DIR/nederradio/lock" true; echo $?)"
is 'mpv has its own session' "$(players)" "$(ps -o sid= -p "$(players)" | tr -d ' ')"
"$RADIO" stop
is 'all gone' 0 "$(count_players)"

echo '# check'
jq '[.[] | select(.id == "song" or .id == "latin")]' "$NEDERRADIO_STATIONS" >"$WORK/good.json"
is 'good stations' ' 0' "$(NEDERRADIO_STATIONS=$WORK/good.json "$RADIO" check) $?"
jq '[.[] | select(.id == "song" or .id == "missing" or .id == "sdp" or .id == "die")]' "$NEDERRADIO_STATIONS" >"$WORK/bad.json"
out=$(NEDERRADIO_STATIONS=$WORK/bad.json "$RADIO" check)
is 'bad stations: exit code' 1 $?
is 'bad stations: listed' 2 "$(grep -cE '^(missing|sdp: .*open_input.* failed)' <<<"$out")"
is 'bad stations: good one is not' 0 "$(grep -c '^song: ' <<<"$out")"
echo "      $out"

finish
