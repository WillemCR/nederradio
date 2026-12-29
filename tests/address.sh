#!/bin/bash
# Own stations from a stream address: a text file with one http(s) address in it.

source "$(dirname "$0")/lib.sh"
mkdir -p "$OWN"

text() { printf -- "$2" "${@:3}" >"$OWN/$1.txt"; } # name, format, arguments
url_of() { "$RADIO" list | jq -r --arg name "$1" '.[] | select(.group == "own" and .name == $name) | .url'; }
plays() { # name, title
  "$RADIO" play "$(own_id "$1")"
  is "$1: plays" "playing $(own_id "$1")" "$(wait_for .state playing 5) $(get .station)"
  is "$1: its title" "$2" "$(wait_for .title "$2" 5)"
}
refused() { # name
  local message
  message=$("$RADIO" play "$(own_id "$1")" 2>&1)
  is "$1: refused" 1 $?
  is "$1: tells why" "nederradio: an http(s) address has to be the only line in the text file for $1, see $OWN" "$message"
  is "$1: is an error, without a player" "error $(own_id "$1") 0" "$(get .state) $(get .station) $(count_players)"
  is "$1: no address in the list" null "$(url_of "$1")"
}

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
text Mix '%s\n%s\n' "$BASE/song" "$WORK"
text Folder '%s\n' "$WORK"
text Blank '# only a comment\n'
text Nothing ''
text Two '%s\n%s\n' "$BASE/song" "$BASE/latin"
text File 'file://%s\n' "$NEDERRADIO_STATIONS"
text Lavfi 'lavfi://sine\n'
text Edl 'edl://%s\n' "$NEDERRADIO_STATIONS"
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
text Dash '--script=%s\n' "$BASE/song"
text "Dash first" '-%s\n' "$BASE/song"
text Control '\1%s\n' "$BASE/song"
text Host 'example.com/stream\n'
for name in Mix Folder Blank Nothing Two File Lavfi Edl Rtmp Upper Words Escape Zero 'Zero last' Return Unicode Bytes Bare Long 'Very long' Dash 'Dash first' Control Host; do
  refused "$name"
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
mkdir "$OWN/A folder"
ln -s "$WORK/nowhere" "$OWN/A link.txt"
text .hidden '%s\n' "$BASE/song"
echo "$BASE/song" >"$OWN/notes.md"
echo "$BASE/markup" >"$WORK/elsewhere"
ln -s "$WORK/elsewhere" "$OWN/b stream.TXT" # as dotfiles often are
text 'A stream' '%s\n' "$BASE/song"
text 'C stream' '%s\n' "$BASE/latin"
a=$(own_id 'A stream') b=$(own_id 'b stream') c=$(own_id 'C stream')
is 'text files only, sorted by name' "$a $b $c song" "$("$RADIO" list | jq -r '[.[:4][].id] | join(" ")')"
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

echo '# strange names'
rm -r "$OWN" && mkdir "$OWN"
for name in $'-rf $(touch pwned) `touch pwned` ${path} "q" \'s\' ; % \\ * \e[31m\n\u202eEvil\xe9' '--ao=pulse' $'new\nline' '%41 ${path} %n' ' space ' '*' '"' '日本語' 'http:' $'latin-\xe9'; do
  echo "$BASE/later" >"$OWN/$name.txt"
done
own() { "$RADIO" list | jq -c "[.[] | select(.group == \"own\")] | $1"; }
is 'all there' 10 "$(own length)"
is 'ids are safe and unique' true "$(own 'all(.[].id; test("^[a-z0-9-]{1,40}$")) and (map(.id) | length == (unique | length))')"
is 'names are clean' true "$(own 'all(.[].name; test("[\\p{Cc}\\p{Cf}]") | not)')"
ids=$(own 'map(.id) | sort')
text AAA '%s\n' "$BASE/song"
is 'an id does not depend on the other stations' "$ids" "$(own 'map(select(.name != "AAA").id) | sort')"
wrong=''
for id in $(jq -r '.[]' <<<"$ids"); do
  "$RADIO" play "$id"
  [[ $(wait_for .state playing 5) == playing ]] || wrong+=" $id"
done
is 'each of them plays' '' "$wrong"
is 'and none runs' '' "$(find "$WORK" . -maxdepth 3 -name pwned)"

echo '# the folder is away for a while'
id=$(own_id AAA)
"$RADIO" favorite "$id"
"$RADIO" play "$id"
"$RADIO" stop
mv "$OWN" "$OWN.away"
is 'nothing to go back to' null "$(get .last)"
"$RADIO" play "$id" 2>/dev/null
is 'and unknown' 1 $?
"$RADIO" volume 40
"$RADIO" toggle
is 'toggle then takes the first stream' song "$(get .station)"
"$RADIO" stop
mv "$OWN.away" "$OWN"
is 'back, and still a favourite' true "$("$RADIO" status | jq --arg id "$id" '.favorites | index([$id]) != null')"

echo '# check'
jq '[.[] | select(.id == "song")]' "$NEDERRADIO_STATIONS" >"$WORK/good.json"
text 'A stream' '%s\n' "$BASE/missing"
is 'check leaves own stations alone' ' 0' "$(NEDERRADIO_STATIONS=$WORK/good.json "$RADIO" check) $?"

finish
