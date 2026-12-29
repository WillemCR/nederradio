#!/bin/bash
# What may be too much: own stations and saved state.

source "$(dirname "$0")/lib.sh"
mkdir -p "$OWN"

own_count() { "$RADIO" list | jq '[.[] | select(.group == "own")] | length'; }
quick() { # what, start in EPOCHREALTIME
  is "$1: within 2 seconds" 1 $(((${EPOCHREALTIME/./} - ${2/./}) < 2000000))
}

echo '# own stations'
head -c 100000 /dev/zero | tr '\0' '#' >"$WORK/big"
(cd "$OWN" && tee {1..1000}.txt <"$WORK/big" >/dev/null)
start=$EPOCHREALTIME
is '500 of 1000 text files of 100 kB' 500 "$(own_count)"
quick 'listed' "$start"
rm -r "$OWN" && mkdir "$OWN"
long=https://example.com/$(printf '\\%.0s' {1..1980}) # JSON doubles these
for i in {1..500}; do printf '%s\n' "$long" >"$OWN/$(printf '日%.0s' {1..80})$i.txt"; done
is 'the longest list fits in what the widget reads' 1 $(($("$RADIO" list | wc -c) < 3 * 1024 * 1024))
is 'all of it' 500 "$("$RADIO" list | jq '[.[] | select(.url | length == 2000)] | length')"
rm -r "$OWN" && mkdir "$OWN"
sized() { { echo "$BASE/song"; head -c $(($1 - ${#BASE} - 6)) /dev/zero | tr '\0' '\n'; } >"$OWN/Sized.txt"; }
sized 4096
is 'an address in a file of 4096 bytes' "4096 \"$BASE/song\"" "$(wc -c <"$OWN/Sized.txt") $("$RADIO" list | jq '.[0].url')"
sized 4097
is 'and not in a larger one' '4097 null' "$(wc -c <"$OWN/Sized.txt") $("$RADIO" list | jq '.[0].url')"

echo '# saved state'
mkdir -p "${STATE_FILE%/*}"
jq -nc '{last: "song", volume: 30, favorites: [range(1200) | "own-x-\(.)"]}' >"$STATE_FILE"
is 'the last 500 favourites' '500 own-x-700 own-x-1199' "$(get '.favorites | "\(length) \(.[0]) \(.[-1])"')"
"$RADIO" favorite song
is 'a new one is kept' '500 song' "$(get '.favorites | "\(length) \(.[-1])"')"
is 'also in the file' 500 "$(jq '.favorites | length' "$STATE_FILE")"
jq -nc '{last: "song", volume: 30, favorites: [range(500000) | "own-x-\(.)"]}' >"$STATE_FILE"
start=$EPOCHREALTIME
is 'far too much falls back to the defaults' '[null,70,[]]' "$("$RADIO" status | jq -c '[.last, .volume, .favorites]')"
quick 'read' "$start"
head -c 200000 /dev/zero | tr '\0' 'x' >"$STATE_FILE"
ok=0
for _ in {1..20}; do "$RADIO" status >/dev/null && ((ok += 1)); done
is 'damaged and large: every time' 20 $ok

rm "$STATE_FILE"*
jq -nc '{last: "song", volume: 30, favorites: ["song"]}' >"$STATE_FILE"
"$RADIO" volume 31
is 'a good file: no copy' '31 state.json' "$(get .volume) $(ls -A "${STATE_FILE%/*}")"
echo '{"last": "song", "favorites": ["song",]}' >"$STATE_FILE"
"$RADIO" volume 32
is 'a damaged file is put aside, not lost' '32 ["song",] state.json state.json.damaged' \
  "$(get .volume) $(grep -o '\["song",\]' "$STATE_FILE.damaged") $(ls -A "${STATE_FILE%/*}" | paste -sd' ')"
echo '{' >"$STATE_FILE"
"$RADIO" volume 32
is 'and a second one next to it' 1 "$(grep -l '"song"' "${STATE_FILE%/*}"/state.json.damaged* | wc -l)"

good='{"last":"song","volume":30,"favorites":["song"]}'
spaces=$(printf '%70000s' '')
for damage in "$good$good" "$good"$'\n'"$good" "$good x" "$good$spaces" "$good$spaces$good" "[$good]" \
  '{"last":"song","volume":30}' '{"volume":30,"favorites":["song"]}' '{"last":"song","volume":30,"favorites":"song"}' \
  '{"last":"song","volume":"30","favorites":["song"]}' '{"last":["song"],"volume":30,"favorites":["song"]}' \
  '{"last":"song","volume":30,"favorites":["song",7]}' '{"last":"song","volume":30,"favorites":["gone"]}' \
  '{"last":"song","volume":30,"favorites":["song"],"favorites":["latin"]}' '{"last":"song","volume":NaN,"favorites":["song"]}' \
  '{"last":"song","volume":30,"favorites":["song"],"more":1}' $'{"last":"song","volume":30,"favorites":["song","\xff"]}'; do
  rm "$STATE_FILE"*
  printf '%s\n' "$damage" >"$STATE_FILE"
  "$RADIO" volume 33
  is "something would be lost: kept ${damage:0:70}" "$damage" "$(cat "$STATE_FILE.damaged")"
done
rm "$STATE_FILE"*
jq -nc '{last: "song", volume: 30, favorites: [range(500) | "own-\("x" * 32)-\(100 + .)"]}' >"$STATE_FILE"
"$RADIO" volume 33
is 'the largest state it writes itself: no copy' '500 state.json' "$(get '.favorites | length') $(ls -A "${STATE_FILE%/*}")"
rm "$STATE_FILE"
echo "$good" >"$STATE_FILE"
printf '#!/bin/bash\n[[ $2 == 65537 ]] || exec /usr/bin/head "$@"\n/usr/bin/head "$@"\nexit 1\n' >"$WORK/head"
chmod +x "$WORK/head"
mkdir "$WORK/bad" && mv "$WORK/head" "$WORK/bad/"
PATH=$WORK/bad:$PATH "$RADIO" volume 33
is 'an error while reading: kept' "$good" "$(<"$STATE_FILE.damaged")"
rm "$STATE_FILE"*
echo mine >"$WORK/elsewhere"
ln -s "$WORK/elsewhere" "${STATE_FILE%/*}/.state.new"
"$RADIO" volume 32
is 'nothing written through a link' '32 mine' "$(get .volume) $(<"$WORK/elsewhere")"
rm "${STATE_FILE%/*}/.state.new"
before=$(<"$STATE_FILE")
(trap '' XFSZ; ulimit -f 0; "$RADIO" volume 33 2>/dev/null)
is 'a full disk: exit code' 1 $?
is 'the old state is still there, and nothing else' "$before state.json" "$(<"$STATE_FILE") $(ls -A "${STATE_FILE%/*}")"
rm "$STATE_FILE" && mkfifo "$STATE_FILE"
start=$EPOCHREALTIME
is 'something else than a file' '70' "$(get .volume)"
quick 'read' "$start"
"$RADIO" volume 33
is 'and can be replaced' 33 "$(get .volume)"

echo '# the file about the player'
{ head -c 100M /dev/zero; echo '0 song'; } >"$XDG_RUNTIME_DIR/nederradio/current"
is 'only its start is read' stopped "$(get .state)"

finish
