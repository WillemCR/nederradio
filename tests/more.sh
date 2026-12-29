#!/bin/bash
# nederradio more: the stations that are looked up in a public directory.

source "$(dirname "$0")/lib.sh"
more=$(dirname "$0")/../more-stations.json
names=$(jq -r '.[].name + ".txt"' "$more" | LC_ALL=C sort)
uuid() { jq -r --arg name "$1" '.[] | select(.name == $name) | .uuid' "$more"; }
add() { NEDERRADIO_DIRECTORY=$BASE/directory/$1 "$RADIO" more; } # what the directory does
files() { LC_ALL=C ls -A "$OWN"; }

echo '# directory that fails'
for kind in junk empty away; do
  [[ $kind == away ]] && directory=$BASE/missing || directory=$BASE/directory/$kind
  out=$(NEDERRADIO_DIRECTORY=$directory "$RADIO" more 2>&1)
  is "$kind: exit code" 1 $?
  is "$kind: tells so" 'nederradio: cannot look up the stations at radio-browser.info, try again later' "$(tail -n 1 <<<"$out")"
  is "$kind: nothing made" 1 "$([[ -e $OWN ]]; echo $?)"
done

echo '# a disk that is full'
out=$(trap '' XFSZ; ulimit -f 0; add good 2>/dev/null)
is 'exit code' 1 $?
is 'adds none' "stations added to $OWN: 0" "$(tail -n 1 <<<"$out")"
is 'and leaves nothing that counts as there next time' '' "$(files)"

echo '# all stations'
out=$(add good)
is 'exit code' 0 $?
is 'tells how many and where' "stations added to $OWN: 22" "$out"
is 'a file for each' "$names" "$(files)"
is 'each with its own address' "$(jq -r 'sort_by(.name)[] | "\(.name) https://example.com/\(.uuid)"' "$more")" \
  "$("$RADIO" list | jq -r '[.[] | select(.group == "own")] | sort_by(.name)[] | "\(.name) \(.url)"')"

echo '# again'
rm "$OWN/NPO Radio 1.txt" "$OWN/Radio 10.txt"
echo mine >"$OWN/NPO Radio 2.txt"
ln -s "$WORK/elsewhere" "$OWN/Radio 10.txt"
out=$(add good 2>/dev/null)
is 'a link to nowhere counts as failed' 1 $?
is 'only the missing one is added' "stations added to $OWN: 1" "$(tail -n 1 <<<"$out")"
is 'which is' "https://example.com/$(uuid 'NPO Radio 1')" "$(<"$OWN/NPO Radio 1.txt")"
is 'a file is left alone' mine "$(<"$OWN/NPO Radio 2.txt")"
is 'nothing written through a link' 1 "$([[ -e $WORK/elsewhere ]]; echo $?)"
rm -r "$OWN"

echo '# a file where the folder should be'
touch "$OWN"
is 'is named' "nederradio: cannot write in $OWN" "$(add good 2>&1 | tail -n 1)"
rm "$OWN"

echo '# a directory with odd answers'
out=$(add bad)
is 'exit code' 1 $?
is 'the good ones are added' "stations added to $OWN: 14" "$(tail -n 1 <<<"$out")"
is 'the others are named' "$(jq -r '.[-8:][] | "not found: \(.name)"' "$more")" "$(grep '^not found' <<<"$out")"
is 'and have no file' "$(jq -r '.[:-8][].name + ".txt"' "$more" | LC_ALL=C sort)" "$(files)"
is 'nothing outside the folder' nederradio "$(ls -A "$XDG_CONFIG_HOME")"

"$RADIO" more extra 2>/dev/null
is 'takes no arguments' 2 $?
finish
