#!/bin/bash
# What may be too much, or never answer: own stations, saved state, tags and disks.

source "$(dirname "$0")/lib.sh"
mkdir -p "$OWN" "$WORK/bin"

own_count() { "$RADIO" list | jq '[.[] | select(.group == "own")] | length'; }
quick() { # what, start in EPOCHREALTIME
  is "$1: within 2 seconds" 1 $(((${EPOCHREALTIME/./} - ${2/./}) < 2000000))
}

# --- Disks: an ffprobe in front of the real one. It hangs while the file "hang" is
# next to the music, or one named after the track. In the worst way: something it
# started keeps its output open, so that killing it does not end it for mpv. With a
# file "slow" next to the music it takes that many seconds.

cat >"$WORK/bin/ffprobe" <<'SH'
#!/bin/bash
file=${!#}
file=${file#file:}
[[ ! -e ${file%/*}/hang && ! -e $file.hang ]] || { sleep 60 & echo $! >>"$HANGING"; wait; }
[[ ! -e ${file%/*}/slow ]] || sleep "$(<"${file%/*}/slow")"
exec /usr/bin/ffprobe "$@"
SH
chmod +x "$WORK/bin/ffprobe"
export HANGING=$WORK/hanging
ffmpeg -loglevel error -f lavfi -i sine=duration=4 -b:a 64k "$WORK/tone.mp3"
tones() { for file; do mkdir -p "$(dirname "$file")" && cp "$WORK/tone.mp3" "$file"; done; }

on_its_own() ( # name for the results, function
  export XDG_RUNTIME_DIR=$WORK/$1 XDG_STATE_HOME=$WORK/$1 PATH=$WORK/bin:$PATH NEDERRADIO_TEST_LOG=$WORK/$1.log
  : >"$NEDERRADIO_TEST_LOG"
  mkdir "$XDG_RUNTIME_DIR"
  "$2" >"$WORK/$1.out" 2>&1
  "$RADIO" stop
)

# The disk goes away while a file plays: a FUSE mount that nobody serves comes over
# the folder, in a namespace of its own. Opening anything there takes for ever.
dies() {
  export -f get wait_for own_id players count_players
  export RADIO OWN
  unshare -rm bash -c '
    "$RADIO" play "$(own_id Dies)"
    wait_for .state playing 5
    python3 -I -c "
import ctypes, os, sys, time
fuse = os.open(\"/dev/fuse\", os.O_RDWR)
if ctypes.CDLL(None).mount(b\"dead\", sys.argv[1].encode(), b\"fuse\", 0, f\"fd={fuse},rootmode=40000,user_id=0,group_id=0\".encode()):
    sys.exit(\"cannot mount\")
print(\"mounted\", flush=True)
time.sleep(70)" "$OWN/Dies" &
    echo "$(wait_for .state error 60) $(count_players)"
    kill $!'
}
never() { # it is away from the start
  "$RADIO" play "$(own_id Never)"
  echo "$(wait_for .state error 35) $(count_players)"
}
wakes() { # it needs a while
  "$RADIO" play "$(own_id Wakes)"
  sleep 10
  rm "$OWN/Wakes/hang"
  wait_for .state playing 15
}
partly() { # one track of an album is on a bad spot
  "$RADIO" play "$(own_id Partly)"
  wait_for .state playing 15
}
fast() { # station name, files: plays without waiting for the sound, until so many were played
  local deadline=$((SECONDS + 45))
  NEDERRADIO_MPV_OPTS="--ao=null --ao-null-untimed=yes --script=$here/log.lua" "$RADIO" play "$(own_id "$1")"
  while (($(wc -l <"$NEDERRADIO_TEST_LOG") < $2 && SECONDS < deadline)) && [[ -n $(players) ]]; do sleep 0.3; done
  sort -u "$NEDERRADIO_TEST_LOG" | wc -l
}
other() { # one of two folders is on it: the other one goes on, for ever
  local deadline=$((SECONDS + 45))
  NEDERRADIO_MPV_OPTS="--ao=null --script=$here/log.lua" "$RADIO" play "$(own_id Other)"
  while (($(wc -l <"$NEDERRADIO_TEST_LOG") < 6 && SECONDS < deadline)) && [[ -n $(players) ]]; do sleep 0.3; done
  echo "$(wc -l <"$NEDERRADIO_TEST_LOG") $(get .state)"
}
last_one() { fast 'Last one' 3; } # nine tracks, and as many as are probed at once hang
slow() { fast Slow 165; }         # a disk that is slow, with nothing wrong
damaged() { fast Damaged 12; }    # most of an album is broken, on a slow disk
undecodable() {                   # what can be read cannot be played, and the rest hangs at first
  "$RADIO" play "$(own_id Undecodable)"
  sleep 6
  rm "$OWN/Undecodable/Album/"*.hang
  echo "$(wait_for .state playing 25) $(get .title)"
}
mixed() {                         # broken files that take long, and one that hangs
  "$RADIO" play "$(own_id Mixed)"
  echo "$(wait_for .state error 75) $(count_players)"
}
here=$(realpath "$(dirname "$0")")
tones "$OWN/Dies/"{a,b}.mp3 "$OWN/Never/"{a,b,c,d,e}.mp3 "$OWN/Wakes/a.mp3" "$OWN/Partly/Album/"{1,2,3}.mp3 \
  "$WORK/away/lost.mp3" "$WORK/near/found.mp3" "$OWN/Last one/Album/"{1..9}.mp3 "$OWN/Slow/Album/"{1..40}.mp3 "$OWN/Damaged/Album/"{25..27}.mp3 "$OWN/Undecodable/Album/"{9..12}.mp3 "$OWN/Mixed/h/hangs.mp3"
for i in {1..8}; do touch "$OWN/Last one/Album/$i.mp3.hang"; done
for i in {1..7}; do echo broken >"$OWN/Mixed/$i.mp3"; done
echo 4.5 >"$OWN/Slow/Album/slow"
echo 4 >"$OWN/Mixed/slow"
for i in {1..24}; do echo broken >"$OWN/Damaged/Album/$i.mp3"; done
echo 3 >"$OWN/Damaged/Album/slow"
ffmpeg -loglevel error -i "$WORK/tone.mp3" "$WORK/tone.wav"
printf '\x99\x99' | dd of="$WORK/tone.wav" bs=1 seek=20 conv=notrunc status=none # a codec that does not exist
for i in {1..4}; do cp "$WORK/tone.wav" "$OWN/Undecodable/Album/$i.wav"; done
for i in {9..12}; do touch "$OWN/Undecodable/Album/$i.mp3.hang"; done
touch "$OWN/Mixed/h/hang"
touch "$OWN/Never/hang" "$OWN/Wakes/hang" "$OWN/Partly/Album/2.mp3.hang" "$WORK/away/hang"
printf '%s\n' "$WORK/away" "$WORK/near" >"$OWN/Other.txt"
jobs=()
for name in dies never wakes partly other last_one slow damaged undecodable mixed; do
  on_its_own $name $name &
  jobs+=($!)
done
sleep 1
wait_jobs() {
  wait "${jobs[@]}"
  # shellcheck disable=SC2046
  kill $(<"$HANGING") 2>/dev/null
}

# --- The rest, in a music folder of its own

echo '# own stations'
export XDG_CONFIG_HOME=$WORK/config2
OWN=$WORK/Many/NederRadio
mkdir -p "$XDG_CONFIG_HOME" "$OWN"
echo "XDG_MUSIC_DIR=\"$WORK/Many\"" >"$XDG_CONFIG_HOME/user-dirs.dirs"
(cd "$OWN" && seq -f 'Folder %g' 3000 | tr '\n' '\0' | xargs -0 mkdir)
start=$EPOCHREALTIME
is '500 of 3000 folders' 500 "$(own_count)"
quick 'listed' "$start"
rm -r "$OWN" && mkdir "$OWN"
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

echo '# tags'
mkdir "$OWN/Tags"
head -c 300000 /dev/zero | tr '\0' 'y' >"$WORK/tag"
printf ';FFMETADATA1\nartist=A\ntitle=%s\n' "$(<"$WORK/tag")" >"$WORK/meta"
ffmpeg -loglevel error -f lavfi -i sine=duration=60 -i "$WORK/meta" -map_metadata 1 -b:a 64k "$OWN/Tags/x.mp3"
"$RADIO" play "$(own_id Tags)"
is 'a title of 300 kB' 'playing 200' "$(wait_for .state playing 5) $(wait_for '.title // "" | length' 200 3)"
"$RADIO" stop

echo '# disks that do not answer'
wait_jobs
result() { paste -sd' ' "$WORK/$1.out"; }
is 'goes away while playing: an error, and no player left' 'playing mounted error 0' "$(result dies)"
is 'away from the start: the same' 'error 0' "$(result never)"
is 'wakes up after 10 seconds: plays' playing "$(result wakes)"
is 'one track of an album: the others play' playing "$(result partly)"
is 'one folder of two: the other goes on' 1 $(($(result other | cut -d' ' -f1) >= 6))
is 'the first eight tracks hang: the ninth plays' 1 "$(result last_one)"
is 'a slow disk: all 40 tracks, in order, nothing twice' '40 ok' \
  "$(result slow) $(python3 -I "$here/order.py" "$WORK/slow.log" '' "$(seq -s, 40)")"
is 'a slow disk and many broken files: the good ones play' 3 "$(result damaged)"
is 'nothing playable at first, and the rest comes late' 'playing' "$(result undecodable | cut -d' ' -f1)"
is 'broken and slow, and one that hangs: an error in the end' 'error 0' "$(result mixed)"

finish
