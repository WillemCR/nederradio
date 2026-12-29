#!/bin/bash
# Media keys: the player on a private D-Bus, through the mpv-mpris plugin.
#   NEDERRADIO_MPRIS=<mpris.so>   use this one instead of the installed one

plugin=${NEDERRADIO_MPRIS:-/usr/lib/mpv-mpris/mpris.so}
[[ -f $plugin ]] || { echo "skipped: no $plugin"; exit; }

source "$(dirname "$0")/lib.sh"
export NEDERRADIO_MPRIS=$plugin

# A bus without any services to start, so nothing of the desktop comes along.
cat >"$WORK/bus.conf" <<EOF
<busconfig>
  <type>session</type>
  <listen>$DBUS_SESSION_BUS_ADDRESS</listen>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
EOF
dbus-daemon --nofork --config-file="$WORK/bus.conf" &
SERVERS+=($!)
until [[ -S $WORK/bus ]]; do sleep 0.05; done

bus() { busctl --address="$DBUS_SESSION_BUS_ADDRESS" "$@"; }
names() { bus list --no-legend | grep -o '^org\.mpris\.MediaPlayer2\.[^ ]*'; }
media() { bus call "$(names)" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player "$1"; }
shows() { # property, text it must have; waits for it
  local value deadline=$((SECONDS + 5))
  while value=$(bus get-property "$(names)" /org/mpris/MediaPlayer2 "org.mpris.MediaPlayer2${3-.Player}" "$1") &&
    [[ $value != *"$2"* ]] && ((SECONDS < deadline)); do sleep 0.1; done
  [[ $value == *"$2"* ]] && echo "$2" || echo "$value"
}

"$RADIO" play song
wait_for .state playing 5 >/dev/null
is 'one player on the bus' 1 "$(names | wc -l)"
is 'its name' '"NederRadio"' "$(shows Identity '"NederRadio"' '')"
is 'playing' Playing "$(shows PlaybackStatus Playing)"
is 'the song' '"Artist - Song"' "$(shows Metadata '"Artist - Song"')"
"$RADIO" play empty
wait_for .state playing 5 >/dev/null
is 'the station when there is no song' '"Test FM empty"' "$(shows Metadata '"Test FM empty"')"
is 'still one player on the bus' 1 "$(names | wc -l)"

"$RADIO" play song
wait_for .state playing 5 >/dev/null
sleep 3 # some buffer to skip
media PlayPause
is 'paused' 'stopped null' "$(wait_for .state stopped 3) $(get .station)"
is 'and still there for the play key' Paused "$(shows PlaybackStatus Paused)"
before=$(asked song)
media PlayPause
is 'the play key resumes' 'playing song' "$(wait_for .state playing 5) $(get .station)"
is 'live: asks the server again' $((before + 1)) "$(asked song)"
is 'the bus agrees' Playing "$(shows PlaybackStatus Playing)"
is 'the song again' '"Artist - Song"' "$(shows Metadata '"Artist - Song"')"
is 'the same player' 1 "$(count_players)"

media Pause
wait_for .state stopped 3 >/dev/null
"$RADIO" toggle
is 'toggle resumes after a pause' playing "$(wait_for .state playing 5)"
is 'with one player' '1 1' "$(count_players) $(names | wc -l)"

media Stop
is 'stop is not an error' 'stopped null' "$(wait_for .state stopped 3) $(get .station)"
is 'no player left' '0 0' "$(count_players) $(names | wc -l)"
"$RADIO" play missing
is 'a failing stream still is one' error "$(wait_for .state error 5)"

mkdir -p "$OWN/Mine/Album"
for i in 1 2; do
  ffmpeg -loglevel error -f lavfi -i sine=duration=600 -b:a 32k -metadata artist=Me -metadata title="Track $i" "$OWN/Mine/Album/$i.mp3"
done
"$RADIO" play "$(own_id Mine)"
wait_for .state playing 5 >/dev/null
is 'an own station: the track' '"Track ' "$(shows Metadata '"Track ')"
is 'an own station: no next' 'b false' "$(shows CanGoNext 'b false')"
file=$(mpv_property path)
media Next
media Previous
sleep 0.5
is 'an own station: the next key skips nothing' "$file" "$(mpv_property path)"
media PlayPause
is 'an own station: paused' stopped "$(wait_for .state stopped 3)"
media PlayPause
is 'an own station: goes on' "playing $file" "$(wait_for .state playing 3) $(mpv_property path)"
media Stop
is 'an own station: stop is not an error' 'stopped null 0' "$(wait_for .state stopped 3) $(get .station) $(count_players)"

echo "$BASE/song" >"$OWN/Web.txt"
"$RADIO" play "$(own_id Web)"
wait_for .state playing 5 >/dev/null
is 'an own stream: the song' '"Artist - Song"' "$(shows Metadata '"Artist - Song"')"
before=$(asked song)
media PlayPause
is 'an own stream: paused' stopped "$(wait_for .state stopped 3)"
media PlayPause
is 'an own stream: goes on live' "playing $((before + 1))" "$(wait_for .state playing 5) $(asked song)"

finish
