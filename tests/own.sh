#!/bin/bash
# Own stations: folders and text files in ~/Music/NederRadio, with generated tones.

source "$(dirname "$0")/lib.sh"
here=$(realpath "$(dirname "$0")")
export HOME=$WORK/home
mkdir -p "$HOME" "$OWN"

# --- Fixtures

ffmpeg -loglevel error -f lavfi -i sine=duration=2 "$WORK/tone.wav" -b:a 64k "$WORK/tone.mp3"

song() { # file, ffmpeg options such as -metadata track=2
  mkdir -p "$(dirname "$1")"
  if (($# == 1)) && [[ $1 == *.mp3 ]]; then
    cp "$WORK/tone.mp3" "$1"
  else
    ffmpeg -nostdin -loglevel error -i "$WORK/tone.wav" "${@:2}" "file:$1"
  fi
}

# Each on_its_own runs beside the others, with a player and a state of its own.
on_its_own() ( # name for the results, function, arguments...
  export XDG_RUNTIME_DIR=$WORK/$1 XDG_STATE_HOME=$WORK/$1 NEDERRADIO_TEST_LOG=$WORK/$1.log
  STATE_FILE=$XDG_STATE_HOME/nederradio/state.json
  mkdir "$XDG_RUNTIME_DIR"
  : >"$NEDERRADIO_TEST_LOG"
  "${@:2}" >"$WORK/$1.out" 2>&1
  "$RADIO" stop
)
jobs=()
beside() {
  on_its_own "$@" &
  jobs+=($!)
}
result() { cat "$WORK/$1.out"; }

# Plays a station as fast as it goes, until so many files have been played.
fast() { # station name, files
  local deadline=$((SECONDS + 40))
  NEDERRADIO_MPV_OPTS="--ao=null --ao-null-untimed=yes --script=$here/log.lua" "$RADIO" play "$(own_id "$1")"
  while (($(wc -l <"$NEDERRADIO_TEST_LOG") < $2 && SECONDS < deadline)) && [[ -n $(players) ]]; do sleep 0.3; done
}
order() { python3 -I "$here/order.py" "$WORK/$1.log" "${@:2}"; }

echo '# nothing there'
is 'no folder' "$(jq -c . "$NEDERRADIO_STATIONS")" "$("$RADIO" list | jq -c .)"

# A station with everything: an album by tag, one by file name, one on two discs
# without disc tags, loose files and jingles.
mixed=$OWN/Mixed
for i in 1 2 3; do song "$mixed/Tagged/$((4 - i)) tag$i.mp3" -metadata track="$i/3" -metadata title="T$i" -metadata artist=Artist; done
for i in 1 2 10; do song "$mixed/Artist/Named/Track $i.mp3"; done
for i in 1 2; do
  song "$mixed/Discs/CD1/one$i.mp3" -metadata track=$i
  song "$mixed/Discs/CD2/two$i.mp3" -metadata track=$i
done
song "$mixed/loose1.mp3"
song "$mixed/loose2.flac" -metadata title='Only a title'
song "$mixed/jingles/jingle1.mp3"
song "$mixed/jingles/more/jingle2.mp3"
mixed_units=('3 tag1,2 tag2,1 tag3' 'Track 1,Track 2,Track 10' one1,one2,two1,two2 loose1 loose2)

# The same music through text files.
mkdir -p "$HOME/Music lib" "$WORK/nas"
ln -s "$mixed/Artist" "$HOME/Music lib/Way in"
for i in 1 2; do song "$WORK/nas/Van 't Hek #1/hek$i.mp3"; done
for i in 1 2; do song "$WORK/nas/Box (Disc $i)/box$i.mp3"; done
song "$WORK/nas/jingles/jingle3.mp3"
printf '\xef\xbb\xbf# My list\r\n\r\n  ~/Music lib/Way in/  \r\n%s\r\n../../nas/Box (Disc 1)\r\n../../nas/Box (Disc 2)\r\nMixed/Artist/Named\r\n%s\r\n/not/there\r\n../../nas/jingles' \
  "$WORK/nas/Van 't Hek #1" "$mixed/Artist" >"$OWN/Listed.txt"
list_units=('Track 1,Track 2,Track 10' hek1,hek2 box1,box2)
printf 'Shuffle: Tracks\n%s\n' "$WORK/nas/Van 't Hek #1" "$mixed/Discs" >"$OWN/Tracks.TXT"
printf '/not/there\n%s\n' "$WORK/nas/Nothing" >"$OWN/Gone.txt"
printf '# only a comment\n' >"$OWN/Blank.txt"
printf 'Mixed\n%s\n' "$WORK/nas/Van 't Hek #1" >"$OWN/Mixed too.txt"

# A folder and a text file with one name.
song "$OWN/Both/folder.mp3"
printf '../../nas/Box (Disc 1)\n' >"$OWN/Both.txt"

# One album; its files say nothing about the order but the numbers in their names.
for i in 1 2 3 11; do song "$OWN/One album/Show/$i.mp3" -metadata track=1; done

# Discs in folders that sort the wrong way round, and nothing in the tags.
for i in 1 2; do
  song "$OWN/Discs/Show/show$i.mp3"
  song "$OWN/Discs/Show/CD 2/encore$i.mp3"
  song "$OWN/Discs/Youp/youp$i.mp3"
  song "$OWN/Discs/Youp CD2/more$i.mp3"
  song "$OWN/Discs/Hans CD1/hans$i.mp3"
  song "$OWN/Discs/Hans CD 2/last$i.mp3"
done
disc_units=(show1,show2,encore1,encore2 youp1,youp2,more1,more2 hans1,hans2,last1,last2)

# Jingles deep in a folder that is listed itself, and tags as other programs write them.
for i in 1 2 3; do song "$WORK/nas/cab/Ape/$((4 - i)) ape$i.wv" -metadata Track=$i; done
song "$WORK/nas/cab/other.mp3"
song "$WORK/nas/cab/extra/jingles/jingle4.mp3"
printf '../../nas/cab\n../../nas/cab/extra/jingles\n' >"$OWN/Deep.txt"

# Far too many files to be an album.
mkdir "$WORK/crowd"
for i in {1..4000}; do echo "$WORK/crowd/$i.mp3"; done | xargs -n 1000 bash -c 'for file; do ln "$0" "$file"; done' "$WORK/tone.mp3"
echo ../../crowd >"$OWN/Crowd.txt"

# Long files, to tune in to.
mkdir -p "$OWN/Hours/Album"
ffmpeg -loglevel error -f lavfi -i sine=duration=3600:sample_rate=8000 -c:a pcm_u8 "$OWN/Hours/loose.wav"
for i in 1 2 3; do ln "$OWN/Hours/loose.wav" "$OWN/Hours/Album/part$i.wav"; done

# Broken and hostile files.
bad=$OWN/Broken
song "$bad/Album/a1.mp3" -metadata track=1
song "$bad/Album/a3.mp3" -metadata track=3
head -c 30000 /dev/urandom >"$bad/Album/a2.mp3"
: >"$bad/Album/a0.mp3"
song "$bad/good.ogg"
song "$bad/noise.wma" -c:a wmav2
python3 -I - "$bad/noise.wma" <<'PY'
import struct, sys, uuid
# Adds the header object that says: encrypted.
data = open(sys.argv[1], "rb").read()
drm = uuid.UUID("298ae614-2622-4c17-b935-dae07ee9289c").bytes_le + struct.pack("<Q", 32) + bytes(8)
size, count = struct.unpack("<QI", data[16:28])
open(sys.argv[1], "wb").write(data[:16] + struct.pack("<QI", size + 32, count + 1) + data[28:30] + drm + data[30:])
PY
song "$bad/secret.mp3"
chmod 000 "$bad/secret.mp3"
printf '#EXTM3U\n#EXTINF:5,x\n%s\n' "$BASE/disguise" >"$bad/m3u.mp3"
printf '#EXTM3U\n#EXT-X-TARGETDURATION:5\n#EXTINF:5,\n%s\n#EXT-X-ENDLIST\n' "$BASE/disguise" >"$bad/hls.mp3"
printf '# mpv EDL v0\n%s\n' "$BASE/disguise" >"$bad/edl.mp3"
printf 'ffconcat version 1.0\nfile %s\n' "$BASE/disguise" >"$bad/concat.mp3"
printf 'not audio' >"$bad/cover.jpg"
song "$WORK/outside/outside.mp3"
ln -s "$WORK/outside" "$bad/link"
ln -s "$WORK/outside/outside.mp3" "$bad/link.mp3"
ln -s / "$bad/root"
mkdir -p "$OWN/Only broken" "$OWN/Empty/jingles" "$OWN/.hidden"
head -c 30000 /dev/urandom >"$OWN/Only broken/x.mp3"
printf 'text' >"$OWN/Only broken/y.flac"
song "$OWN/Only broken/jingles/jingle.mp3"
ln -s "$WORK/outside" "$OWN/Linked"
printf 'x' >"$OWN/notes.md"

evil=$'-rf $(touch pwned) `touch pwned` ${path} "q" \'s\' ; % \\ * \e[31m\n\u202eEvil\xe9'
for name in '--ao=pulse' $'new\nline' '$(touch pwned)' '%41 ${path} %n' ' space ' 'a;b|c&d' '*' '"' "'" '日本語' 'http:' $'latin-\xe9'; do
  song "$OWN/$evil/$name.mp3"
done
before=$(find "$WORK/Music" "$WORK/nas" -type f -not -name secret.mp3 -exec sha256sum {} + -exec stat -c '%n %Y %a' {} + | sha256sum)

before_play=${EPOCHREALTIME/./}
"$RADIO" play "$(own_id Mixed)"
is 'play returns quickly' 1 $(((${EPOCHREALTIME/./} - before_play) < 2000000))
"$RADIO" stop
mv "$XDG_STATE_HOME" "$WORK/state-of-first-play" # the toggle below has to find nothing saved

# --- The slow ones, all at the same time

beside mixed fast Mixed 110
beside listed fast Listed 70
beside tracks fast Tracks 45
beside too fast 'Mixed too' 90
beside both fast Both 6
beside album fast 'One album' 30
beside broken fast Broken 40
beside discs fast Discs 60
beside deep fast Deep 30
beside evil fast "$("$RADIO" list | jq -r '.[].name | select(startswith("-rf"))')" 60

only_broken() {
  "$RADIO" play "$(own_id 'Only broken')"
  echo "$(wait_for .state error 20) $(get .station) $(count_players)"
}
beside only-broken only_broken

crowd() {
  "$RADIO" play "$(own_id Crowd)"
  wait_for .state playing 5
}
beside crowd crowd

tune_in() {
  "$RADIO" play "$(own_id Hours)"
  wait_for .state playing 10 >/dev/null
  echo "$(get .title) $(mpv_property time-pos | jq floor)"
}
for i in {1..10}; do beside "tune-$i" tune_in; done

# A disk that is mounted but never answers: a FUSE mount nobody serves, in a
# namespace of its own.
dead_mount() {
  mkdir "$WORK/disk"
  printf '%s\n' "$WORK/disk" "$WORK/disk/deeper" "$WORK/nas/Van 't Hek #1" >"$OWN/Dead.txt"
  export -f get wait_for own_id
  export RADIO
  unshare -rm python3 -I -c '
import ctypes, os, sys
fuse = os.open("/dev/fuse", os.O_RDWR)
os.set_inheritable(fuse, True)
if ctypes.CDLL(None).mount(b"dead", sys.argv[1].encode(), b"fuse", 0, f"fd={fuse},rootmode=40000,user_id=0,group_id=0".encode()):
    sys.exit("cannot mount")
os.execvp("bash", ["bash", "-c", sys.argv[2]])' "$WORK/disk" '
    start=$SECONDS
    id=$(own_id Dead)
    echo "list $((SECONDS - start < 2))"
    "$RADIO" play "$id"
    echo "play $((SECONDS - start < 15)) $(wait_for .state playing 5) $(get .title)"
    "$RADIO" stop'
}
beside dead dead_mount

# --- The commands

echo '# list'
sleep 1 # for Dead.txt
is 'own stations come first, by name' 'Blank,Both,Broken,Crowd,Dead,Deep,Discs,Empty,Gone,Hours,Listed,Mixed,Mixed too,One album,Only broken,Tracks,Test FM song' \
  "$("$RADIO" list | jq -r '[.[] | .name] | map(select(test("Evil") | not))[:17] | join(",")')"
is 'ids are safe and unique' true "$("$RADIO" list | jq 'all(.[].id; test("^[a-z0-9-]{1,40}$")) and (map(.id) | length == (unique | length))')"
is 'names are clean' true "$("$RADIO" list | jq 'all(.[].name; test("[\\p{Cc}\\p{Cf}]") | not)')"
is 'nothing internal in the list' '["group","id","name"]' "$("$RADIO" list | jq -c '.[0] | keys')"
own_ids() { "$RADIO" list | jq -c '[.[] | select(.name | test("^(-rf|Mixed)")) | .id]'; }
is 'an id does not depend on the other stations' "$(own_ids)" "$(mkdir "$OWN/AAA" "$OWN/zzz"; own_ids; rmdir "$OWN/AAA" "$OWN/zzz")"
is 'the first toggle still takes the first stream' song "$("$RADIO" toggle; get .station)"

echo '# play'
id=$(own_id Mixed)
"$RADIO" play "$id"
is 'plays' "playing $id" "$(wait_for .state playing 5) $(get .station)"
"$RADIO" play "$(own_id 'One album')"
is 'the title is the file name without tags' true "$(wait_for '.title // "" | test("^(1|2|3|11)$")' true 5)"
"$RADIO" volume 35
is 'volume' 35 "$(mpv_property volume | jq floor)"
"$RADIO" prev
is 'prev' "$(own_id 'Mixed too')" "$(get .station)"
"$RADIO" play "$(own_id Tracks)"
"$RADIO" next
is 'next goes on to the streams' song "$(get .station)"
"$RADIO" prev
is 'and back' "$(own_id Tracks)" "$(get .station)"
wait_for .state playing 5 >/dev/null
is 'one player' 1 "$(count_players)"
"$RADIO" stop
is 'stop is not an error' "stopped null $(own_id Tracks)" "$(get .state) $(get .station) $(get .last)"
"$RADIO" toggle
is 'toggle plays it again' "playing $(own_id Tracks)" "$(wait_for .state playing 5) $(get .station)"
kill "$(players)"
is 'asked to quit: no error' 'stopped null' "$(wait_for .state stopped 3) $(get .station)"

echo '# titles'
mkdir "$OWN/Titled"
song "$OWN/Titled/x.m4a" -metadata artist=$'<b>Youp</b>\e[31m' -metadata title='Een - Twee'
"$RADIO" play "$(own_id Titled)"
is 'artist and title from the tags' '<b>Youp</b>[31m - Een - Twee' "$(wait_for .title '<b>Youp</b>[31m - Een - Twee' 5)"
is 'media players get them apart' '"Een - Twee"' "$(mpv_property media-title)"
song "$OWN/Titled/long.mp3" -metadata artist=A -metadata title="$(printf 'x%.0s' {1..900})"
rm "$OWN/Titled/x.m4a"
"$RADIO" play "$(own_id Titled)"
is 'at most 200 characters' 200 "$(wait_for '.title // "" | length' 200 5)"

echo '# paused from outside'
"$RADIO" play "$(own_id Hours)"
wait_for .state playing 5 >/dev/null
is 'there is nothing to skip to' 1 "$(mpv_property playlist-count)"
mpv_property pause true >/dev/null
is 'paused counts as stopped' 'stopped null' "$(wait_for .state stopped 2) $(get .station)"
at=$(mpv_property time-pos)
mpv_property pause false >/dev/null
is 'plays again' playing "$(wait_for .state playing 3)"
is 'from the same place' 1 "$(jq -n "$(mpv_property time-pos) - $at | if . >= 0 and . < 3 then 1 else . end")"

echo '# nothing to play'
"$RADIO" play song
for name in Empty Gone Blank; do
  message=$("$RADIO" play "$(own_id $name)" 2>&1)
  is "$name: refused" 1 $?
  is "$name: tells which" "nederradio: no music found for $name, see $OWN" "$message"
  is "$name: is an error" "error $(own_id $name)" "$(get .state) $(get .station)"
done
is 'and no player' 0 "$(count_players)"
"$RADIO" play "$(own_id Empty)" 2>/dev/null
song "$OWN/Empty/new.mp3"
"$RADIO" toggle
is 'music added later plays' "playing $(own_id Empty)" "$(wait_for .state playing 5) $(get .station)"
"$RADIO" stop
rm "$OWN/Empty/new.mp3"

wait "${jobs[@]}"

echo '# order'
is 'albums in order, all shuffled, no repeats, jingles between' ok "$(order mixed jingle1,jingle2 "${mixed_units[@]}")"
is 'folders from a text file' ok "$(order listed jingle3 "${list_units[@]}")"
is 'shuffle: tracks' ok "$(order tracks '' hek1 hek2 one1 one2 two1 two2)"
is 'a station folder in a text file' ok "$(order too jingle1,jingle2 "${mixed_units[@]}" hek1,hek2)"
is 'of a folder and a text file with one name, the text file' ok "$(order both '' box1)"
is 'discs in order, whatever their folders are called' ok "$(order discs '' "${disc_units[@]}")"
is 'a listed jingles folder below another one, and tags in capitals' ok "$(order deep jingle4 '3 ape1,2 ape2,1 ape3' other)"
is 'thousands of files in one folder start at once' playing "$(result crowd)"
is 'one album goes round' ok "$(order album '' 1,2,3,11)"
is 'broken files, and links to elsewhere, are skipped' ok "$(order broken '' a1,a3 good)"
is 'no playlist in disguise reaches the network' 0 "$(asked disguise)"
is 'only broken files' "error $(own_id 'Only broken') 0" "$(result only-broken)"
is 'hostile names: all 12 play' 12 "$(sort -u "$WORK/evil.log" | wc -l)"
is 'hostile names: none runs' '' "$(find "$WORK" -name pwned; ls "$here/.." | grep pwned)"

echo '# tuning in'
starts=$(cat "$WORK"/tune-*.out)
echo "      $(paste -sd, <<<"$starts")"
is 'on different files' 1 $(($(cut -d' ' -f1 <<<"$starts" | sort -u | wc -l) >= 2))
is 'at different moments' 1 $(($(cut -d' ' -f2 <<<"$starts" | sort -u | wc -l) >= 6))
is 'anywhere in the file' 1 $(($(cut -d' ' -f2 <<<"$starts" | sort -n | tail -n 1) > 600))

echo '# a disk that does not answer'
is 'the list comes at once' 'list 1' "$(result dead | grep '^list')"
is 'the rest plays' 'play 1 playing hek' "$(result dead | grep '^play' | tr -d 12 | sed 's/^play /play 1/')"

echo '# favourites'
"$RADIO" favorite "$id"
is 'added' "[\"$id\"]" "$(get '.favorites | tojson')"
"$RADIO" play "$id"
"$RADIO" stop
mv "$OWN" "$OWN.away"
is 'the folder is away: nothing to go back to' null "$(get .last)"
"$RADIO" play "$id" 2>/dev/null
is 'and unknown' 1 $?
"$RADIO" volume 40
"$RADIO" toggle
is 'toggle then takes the first stream' song "$(get .station)"
"$RADIO" stop
mv "$OWN.away" "$OWN"
is 'the folder is back, and still a favourite' "[\"$id\"]" "$(get '.favorites | tojson')"

echo '# leaves the music alone'
is 'nothing changed' "$before" "$(rm -rf "$OWN"/{Titled,Dead.txt}
  find "$WORK/Music" "$WORK/nas" -type f -not -name secret.mp3 -exec sha256sum {} + -exec stat -c '%n %Y %a' {} + | sha256sum)"
is 'no scans left' '' "$(find "$WORK" -name 'scan.*')"

finish
