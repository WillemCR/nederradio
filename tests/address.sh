#!/bin/bash
# Own stations from a stream address: a text file with one http(s) address in it.

source "$(dirname "$0")/lib.sh"
mkdir -p "$OWN" "$WORK/album"
ffmpeg -loglevel error -f lavfi -i sine=duration=60 -b:a 64k "$WORK/album/tone.mp3"

text() { printf -- "$2" "${@:3}" >"$OWN/$1.txt"; } # name, format, arguments
url_of() { "$RADIO" list | jq -r --arg name "$1" '.[] | select(.group == "own" and .name == $name) | .url'; }
plays() { # name, title
  "$RADIO" play "$(own_id "$1")"
  is "$1: plays" "playing $(own_id "$1")" "$(wait_for .state playing 5) $(get .station)"
  is "$1: its title" "$2" "$(wait_for .title "$2" 5)"
}
refused() { # name, start of the message
  local message
  message=$("$RADIO" play "$(own_id "$1")" 2>&1)
  is "$1: refused" 1 $?
  is "$1: tells why" "nederradio: $2 for $1, see $OWN" "$message"
  is "$1: is an error, without a player" "error $(own_id "$1") 0" "$(get .state) $(get .station) $(count_players)"
  is "$1: no address in the list" null "$(url_of "$1")"
}
one_address='an http(s) address has to be the only line in the text file'
no_music='no music found'

echo '# list and status'
text Plain '%s\n' "$BASE/later"
text Silent '%s\n' "$BASE/hang"
is 'a station like the others' "{\"id\":\"$(own_id Plain)\",\"name\":\"Plain\",\"group\":\"own\",\"url\":\"$BASE/later\"}" \
  "$("$RADIO" list | jq -c '.[0]')"
is 'the list is the same without a network' "$("$RADIO" list)" "$(unshare -rn "$RADIO" list)"
is 'the status too' "$("$RADIO" status)" "$(unshare -rn "$RADIO" status)"
is 'and neither asks the server' '0 0' "$(asked later) $(asked hang)"

echo '# good addresses'
plays Plain 'Later - Song'
is 'exactly that address' "$BASE/later" "$(mpv_property path | jq -r .)"
text Windows '\xef\xbb\xbf%s\r\n' "$BASE/song"
plays Windows 'Artist - Song'
text Comments '# My station\r\n\r\n  # %s\n \t%s \t\r\n\n# the end' "$BASE/latin" "$BASE/markup"
plays Comments "<b>Bold</b> - <img src='http://evil/x'> & Co"
text 'No newline' '%s' "$BASE/song?a=1&b=%20;\$(touch\${IFS}$WORK/pwned)\`x\`'\"#x"
is 'odd characters stay as they are' "$BASE/song?a=1&b=%20;\$(touch\${IFS}$WORK/pwned)\`x\`'\"#x" "$(url_of 'No newline')"
"$RADIO" play "$(own_id 'No newline')"
wait_for .state connecting 1 >/dev/null
is 'and reach the player as one argument' "$(url_of 'No newline')" "$(tr '\0' '\n' <"/proc/$(players)/cmdline" | tail -n 1)"
is 'and run nothing' 1 "$([[ -e $WORK/pwned ]]; echo $?)"
text Longest '%s' "https://example.com/$(printf 'x%.0s' {1..1988})"
is '2000 characters after https://' 2008 "$(url_of Longest | tr -d '\n' | wc -c)"
text https 'https://example.com/stream.mp3'
is 'https' https://example.com/stream.mp3 "$(url_of https)"
rm "$OWN"/{Longest,https,'No newline'}.txt

echo '# titles'
text Artist '%s\n' "$BASE/song"
plays Artist 'Artist - Song'
text 'Any name' '%s\n' "$BASE/slogan"
"$RADIO" play "$(own_id 'Any name')"
wait_for .state playing 5 >/dev/null
sleep 0.5
is 'a slogan with the name the station gives itself' null "$(get '.title | tojson')"
rm "$OWN"/{Artist,'Any name'}.txt

echo '# not one address'
text Mix '%s\n%s\n' "$BASE/song" "$WORK/album"
text 'Mix turned' '%s\n%s\n' "$WORK/album" "$BASE/song"
text Two '%s\n%s\n' "$BASE/song" "$BASE/latin"
text Shuffled '%s\nshuffle: tracks\n' "$BASE/song"
text File 'file://%s/album/tone.mp3\n' "$WORK"
text 'File and folder' 'file://%s/album\n%s\n' "$WORK" "$WORK/album"
text Lavfi 'lavfi://sine\n'
text Edl 'edl://%s/album/tone.mp3\n' "$WORK"
text Rtmp 'rtmp://127.0.0.1/x\n'
text Upper 'HTTP%s\n' "${BASE#http}"
text Words '%s and more\n' "$BASE/song"
text Escape '%s\e[31m\n' "$BASE/song"
text Zero '%s\0\n' "$BASE/song"
text 'Zero last' '%s\n#\0\n' "$BASE/song"
text Return '%s\r%s\n' "$BASE/song" "$BASE/latin"
text Unicode '%s\xe2\x80\xae\n' "$BASE/song"
text Bytes '%s\xe9\n' "$BASE/song"
text Bare 'https://\n'
text Long '%s/%s\n' "$BASE/song" "$(printf 'x%.0s' {1..2000})"
text 'Very long' '%s/%s\n' "$BASE/song" "$(head -c 300000 /dev/zero | tr '\0' x)"
before="$(asked song) $(asked latin)"
for name in Mix 'Mix turned' Two Shuffled File 'File and folder' Lavfi Edl Rtmp Upper Words Escape Zero 'Zero last' Return Unicode Bytes Bare Long 'Very long'; do
  refused "$name" "$one_address"
done
text Dash '--script=%s\n' "$BASE/song"
text "Dash first" '-%s\n' "$BASE/song"
text Control '\1%s\n' "$BASE/song"
text Host 'example.com/stream\n'
for name in Dash 'Dash first' Control Host; do
  refused "$name" "$no_music"
done
is 'the server was not asked' "$before" "$(asked song) $(asked latin)"
{ head -c 60000 /dev/zero | tr '\0' ' '; echo x; } >"$OWN/Spaces.txt"
start=$SECONDS
"$RADIO" list >/dev/null
is 'a long line of spaces does not hold up the list' 1 $((SECONDS - start < 2))
rm "$OWN"/*.txt

echo '# errors'
text Away '%s\n' "$BASE/missing"
"$RADIO" play "$(own_id Away)"
is 'an address that fails' "error $(own_id Away)" "$(wait_for .state error 5) $(get .station)"
text Away '%s\n' "$BASE/song"
"$RADIO" toggle
is 'corrected: toggle plays it' "playing $(own_id Away)" "$(wait_for .state playing 5) $(get .station)"
text Drop '%s\n' "$BASE/drop"
"$RADIO" play "$(own_id Drop)"
wait_for .state playing 5 >/dev/null
sleep 6
is 'short drop: reconnected' '2 playing' "$(asked drop) $(wait_for .state playing 3)"
rm "$OWN"/*.txt

echo '# favourites, next and prev'
mkdir "$OWN/B folder"
cp "$WORK/album/tone.mp3" "$OWN/B folder"
text 'A stream' '%s\n' "$BASE/song"
text 'C stream' '%s\n' "$BASE/latin"
a=$(own_id 'A stream') b=$(own_id 'B folder') c=$(own_id 'C stream')
is 'sorted by name among the folders' "$a $b $c song" "$("$RADIO" list | jq -r '[.[:4][].id] | join(" ")')"
"$RADIO" favorite "$c"
"$RADIO" favorite song
is 'favourite' "[\"$c\",\"song\"]" "$(get '.favorites | tojson')"
"$RADIO" play "$a"
for expected in "$b" "$c" song; do
  "$RADIO" next
  is 'next' "$expected" "$(get .station)"
done
for expected in "$c" "$b" "$a" refused; do
  "$RADIO" prev
  is 'prev' "$expected" "$(get .station)"
done
"$RADIO" play "$c"
is 'plays, one player' 'playing 1' "$(wait_for .state playing 5) $(count_players)"
"$RADIO" stop
is 'stop is not an error' "stopped null $c" "$(get .state) $(get .station) $(get .last)"
"$RADIO" toggle
is 'toggle plays it again' "playing $c" "$(wait_for .state playing 5) $(get .station)"
"$RADIO" favorite "$c"
is 'no favourite any more' '["song"]' "$(get '.favorites | tojson')"

echo '# paused from outside'
before=$(asked latin)
mpv_property pause true >/dev/null
is 'paused counts as stopped' stopped "$(wait_for .state stopped 2)"
mpv_property pause false >/dev/null
is 'resumed' 'playing' "$(wait_for .state playing 5)"
is 'live: asks the server again' $((before + 1)) "$(asked latin)"

echo '# with other stations'
text 'B folder' '%s\n' "$BASE/song"
is 'of a folder and a text file with one name, the text file' "$b $BASE/song" "$(own_id 'B folder') $(url_of 'B folder')"
text Folders '%s\n' "$WORK/album"
"$RADIO" play "$(own_id Folders)"
is 'folders in a text file still play' 'playing tone' "$(wait_for .state playing 5) $(wait_for .title tone 3)"
jq '[.[] | select(.id == "song")]' "$NEDERRADIO_STATIONS" >"$WORK/good.json"
text 'A stream' '%s\n' "$BASE/missing"
is 'check leaves own stations alone' ' 0' "$(NEDERRADIO_STATIONS=$WORK/good.json "$RADIO" check) $?"

finish
