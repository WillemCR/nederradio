#!/bin/bash
# Song titles, streams that fail or drop, and a player that is paused or killed.

source "$(dirname "$0")/lib.sh"

# Each of these takes about half a minute, so they have a player of their own and run beside the rest.
endless() ( # station
  export XDG_RUNTIME_DIR=$WORK/$1 XDG_STATE_HOME=$WORK/$1
  mkdir "$XDG_RUNTIME_DIR"
  "$RADIO" play "$1"
  wait_for .state error 45
  count_players
)
jobs=()
for id in hang refuse crumbs stall; do
  endless $id >"$WORK/endless-$id" &
  jobs+=($!)
done

echo '# titles'
title_of() { # station, expected
  "$RADIO" play "$1"
  wait_for .state playing 5 >/dev/null
  wait_for .title "$2" 5
}
is 'markup stays plain text' "<b>Bold</b> - <img src='http://evil/x'> & Co" "$(title_of markup "<b>Bold</b> - <img src='http://evil/x'> & Co")"
is 'control and direction characters go' '[31mRed Tab Line - flip' "$(title_of control '[31mRed Tab Line - flip')"
is 'latin-1' 'Beyoncé - Déjà Vu' "$(title_of latin 'Beyoncé - Déjà Vu')"
is 'a title that comes later' 'Later - Song' "$(title_of later 'Later - Song')"
is 'a programme: only its name' 'Breakfast Show' "$(title_of show 'Breakfast Show')"
is 'for media players too' '"Breakfast Show"' "$(mpv_property media-title)"
"$RADIO" play long
is 'at most 200 characters' 200 "$(wait_for '.title // "" | length' 200 5)"
for quiet in same empty break slogan advert promo dashes; do
  "$RADIO" play $quiet
  wait_for .state playing 5 >/dev/null
  sleep 0.5
  is "no title: $quiet" null "$(get '.title | tojson')"
done
is 'media players get the station' '"Test FM dashes"' "$(mpv_property media-title)"
"$RADIO" play same
wait_for .state playing 5 >/dev/null
is 'the repeated name did arrive' true "$(mpv_property metadata/by-key/icy-title | jq 'test("Test FM")')"

echo '# errors'
for dead in missing refused sdp; do
  "$RADIO" play $dead
  is "dead url: $dead" "error $dead" "$(wait_for .state error 5) $(get .station)"
done
"$RADIO" play hang
is 'silent server: connecting first' connecting "$(get .state)"
before=${EPOCHREALTIME/./}
"$RADIO" stop
is 'stop while connecting is quick' 1 $(((${EPOCHREALTIME/./} - before) < 2000000))
is 'stop while connecting' stopped "$(get .state)"
"$RADIO" play die
is 'dying stream plays first' playing "$(wait_for .state playing 5)"
is 'dying stream becomes an error' 'error die' "$(wait_for .state error 30) $(get .station)"
"$RADIO" toggle
is 'toggle after an error tries again' die "$(get .station)"
"$RADIO" stop
is 'stop clears an error' 'stopped null' "$(get .state) $(get .station)"
"$RADIO" play drop
wait_for .state playing 5 >/dev/null
sleep 6
is 'short drop: reconnected' 2 "$(asked drop)"
is 'short drop: still playing' playing "$(wait_for .state playing 3)"

echo '# paused from outside'
"$RADIO" play song
wait_for .state playing 5 >/dev/null
old=$(players)
mpv_property pause true >/dev/null
is 'paused counts as stopped' 'stopped null' "$(wait_for .state stopped 2) $(get .station)"
"$RADIO" toggle
is 'toggle resumes' playing "$(wait_for .state playing 5)"
is 'live, in a new player' 1 "$([[ $(count_players) == 1 && $(players) != "$old" ]] && echo 1)"

"$RADIO" play song
wait_for .state playing 5 >/dev/null
sleep 3 # some buffer to skip
mpv_property pause true >/dev/null
was=$(stat -c %Z "$STATE_FILE")
sleep 1.1
before=$(asked song)
mpv_property pause false >/dev/null
is 'resumed from outside' 'playing song' "$(wait_for .state playing 5) $(get .station)"
is 'live: asks the server again' $((before + 1)) "$(asked song)"
is 'the widget is told' 1 $(($(stat -c %Z "$STATE_FILE") > was))

echo '# killed player'
"$RADIO" play song
wait_for .state playing 5 >/dev/null
kill "$(players)"
is 'asked to quit, as at logout: no error' 'stopped null' "$(wait_for .state stopped 3) $(get .station)"
"$RADIO" play song
wait_for .state playing 5 >/dev/null
kill -KILL "$(players)"
is 'killed is an error' 'error song' "$(wait_for .state error 3) $(get .station)"
"$RADIO" play song
is 'plays again' playing "$(wait_for .state playing 5)"
is 'one player' 1 "$(count_players)"

echo '# servers that never get going'
wait "${jobs[@]}"
for id in hang refuse crumbs stall; do
  is "gives up in the end: $id" 'error 0' "$(xargs <"$WORK/endless-$id")"
done

finish
