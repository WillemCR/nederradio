# NederRadio

Dutch radio in the [Omarchy](https://omarchy.org) bar. Pick a station, see what is on, set the volume, keep favourites.

*Nederlandse radio in de balk van Omarchy: kies een zender, zie wat er speelt, of maak een eigen zender van je mappen met muziek.*

14 popular Dutch stations, and more for metal, country, rock, pop, hardstyle, techno, rap and R&B, and comedy and talk. [One command](#npo-radio-2-radio-538-and-20-more) adds NPO Radio 2, Radio 538 and 20 others. And your own stations, made from a stream address or from folders with music. No account, no ads of its own, and nothing runs in the background while the radio is off. In English and Dutch, following the language of Omarchy.

![The radio in the bar, with the popup open: Arrow Classic Rock is playing, and two stations of your own are above the popular ones](preview.png)

## Install

```bash
omarchy plugin add https://github.com/WillemCR/nederradio.git --enable
```

It needs an up-to-date Omarchy 4 (tested on 4.6.1 with mpv 0.42), and nothing that Omarchy does not already ship (mpv, ffmpeg, jq, socat, xdg-user-dirs).

For the media keys and Omarchy's media widget, add the MPRIS plugin of mpv:

```bash
omarchy pkg add mpv-mpris
```

It works from the next station you start.

## Update and remove

```bash
omarchy plugin update willemcr.nederradio
omarchy plugin remove willemcr.nederradio
```

Stop the radio before you disable or remove the plugin: the player is a process of its own, so that it survives a restart of the shell. If it is still playing afterwards, `pkill -f nederradio/mpv.sock` ends it.

Removing the plugin leaves your settings in `~/.local/state/nederradio` and your own stations where they are.

## Controls

On the bar icon: left click opens the popup, right click plays or stops, the wheel changes the volume.

In the popup:

| Key | Does |
| --- | --- |
| type | search by name or genre |
| Up, Down, Page Up, Page Down | move through the list |
| Enter | play the selected station |
| Space | play or stop, while the search is empty |
| Left, Right | volume |
| Ctrl+D | add or remove a favourite |
| Tab | next panel of the bar |
| Esc | close |

Radio is live, so there is no pause: stop and play again. The play/pause media key does the same: after a pause you hear what is on now.

Favourites are at the top of the list; a new one goes there the next time you open the popup.

Under the station name is the song, when the station sends one. News, ad breaks and slogans are left out where they can be told apart. Some stations send the name of the programme instead, or nothing.

After a short network drop the stream picks itself up. When it does not get going within half a minute, the popup says that the station is unavailable.

## NPO Radio 2, Radio 538 and 20 more

Some broadcasters want to be asked before their streams are used elsewhere, so their addresses are not included. To add the stations for yourself, run this after installing:

```bash
~/.config/omarchy/plugins/willemcr.nederradio/bin/nederradio more
```

They are under "My stations" the next time you open the popup:

- NPO Radio 1, NPO Radio 2, NPO 3FM, NPO Klassiek, NPO Radio 5, NPO Blend, Sterren NL, FunX, FunX Hip Hop and FunX Slow Jamz
- Radio 538, 538 Top 50, 538 Hitzone, Radio 10, Sky Radio, Sky Radio Hits and Radio Noordzee
- 80s80s HipHop, 90s90s HipHop, 90s90s Techno, sunshine live Hardstyle and sunshine live Techno

NederRadio does not come with their addresses. The command looks them up in [radio-browser.info](https://www.radio-browser.info), a public directory that anyone can edit and many radio players use, and writes a text file for each, as described below. Whether you may use a stream is between you and the broadcaster.

It leaves files that are already there alone. To remove a station, delete its text file. When a station has moved to another address, delete its file and run the command again; that also brings back the others you deleted.

## Add another station

You can add any station when you have the address of its stream:

1. Make a folder `NederRadio` in your music folder. That is `~/Music/NederRadio`, or `~/Muziek/NederRadio` on a Dutch system; `xdg-user-dir MUSIC` prints yours.
2. Put a text file in it with the name of the station, such as `My Station.txt`.
3. Put the address in the file, and nothing else:

```
https://example.com/stream.mp3
```

The station is under "My stations" the next time you open the popup, and works like the others.

You can look up addresses at [radio-browser.info](https://www.radio-browser.info).

- The address starts with `http://` or `https://`, in small letters. It has to be the only line, apart from empty lines and lines that start with `#`. One file is one station, and at most 4 kB.
- It has to be the stream itself. The address of a web page or of a playlist (`.m3u`, `.m3u8`, `.pls`) does not play. A `.m3u` or `.pls` file is text, and often has the address of the stream in it.

## Make your own station from music

Put a folder with music in that same `NederRadio` folder. The folder is the station, and its name is the name:

```
~/Music/NederRadio/Mijn Cabaret/
    Hans Teeuwen - Hard en Zielig/     an album: plays in order
    Herman Finkers - EHBO/CD1, CD2     one album too
    a loose track.mp3                  plays on its own
    jingles/                           optional: one between albums and loose tracks
```

Or list folders from anywhere on your computer in a text file, `~/Music/NederRadio/Mijn Cabaret.txt`, one per line:

```
# Mijn Cabaret
~/Music/Youp van 't Hek
/mnt/nas/cabaret/Hans Teeuwen
~/Music/jingles
```

It works like radio: you tune in somewhere halfway, and it goes on for ever, with everything once before anything comes back. There is no skipping. Stop and play tunes in anew; after a pause with a media key it continues.

- Every folder that holds music is an album, however deep it is. Albums are shuffled and play in order: by the numbers in the tags, or else by file name. A folder with more than 200 files is taken for loose tracks.
- The line `shuffle: tracks` in the text file mixes all tracks instead.
- In the text file, a path can also be relative to the `NederRadio` folder. A folder that is missing is left out, and so is one on a network disk that does not answer within 8 seconds.
- When a folder and a text file have the same name, the text file is the station.
- Up to 500 folders and text files count, and up to about 100,000 tracks in a station.
- Links inside the folders are not followed. Name the folder in a text file instead.
- It plays mp3, flac, ogg, opus, m4a, m4b, aac, wma, wav, aiff, ape and wv. Files that are damaged or copy-protected are skipped. When a disk stops answering, the station goes on with what it can still read, or stops with an error within about a minute. Start it again when the disk is back.

Your files are only read, and nothing about them leaves your computer.

## Keyboard shortcuts

Add these to `~/.config/hypr/bindings.lua`, with keys of your choice:

```lua
o.bind("SUPER + ALT + R", "Radio", { ipc = "nederradio.toggle" })
o.bind("SUPER + ALT + P", "Radio: play or stop", { ipc = "nederradio.playPause" })
o.bind("SUPER + ALT + N", "Radio: next station", { ipc = "nederradio.next" })
```

`nederradio.prev` and `nederradio.stop` exist too. The next and previous media keys do not switch stations.

## Command line

`bin/nederradio` does the playing, and works without the widget. To have it on your PATH:

```bash
ln -s ~/.config/omarchy/plugins/willemcr.nederradio/bin/nederradio ~/.local/bin/
```

```
nederradio list                 the stations as JSON
nederradio status               what is on, as one JSON line
nederradio play <id>            start a station or switch to it
nederradio stop
nederradio toggle               stop, or play the last station
nederradio next | prev          the neighbouring station
nederradio volume <N|+N|-N>     0-100
nederradio favorite <id>        add or remove a favourite
nederradio check                decode a few seconds of every stream, without sound
nederradio more                 look up 22 more stations and add them to My stations
```

## Changing the built-in list

For yourself, a text file as above is easier. To change the list that comes with NederRadio, clone the repository, add a line to `stations.json` and commit it. Then remove the installed one with `omarchy plugin remove willemcr.nederradio`; `omarchy plugin add <path to your clone> --enable` installs your version, and `omarchy plugin update` brings later commits.

```json
{"id": "my-station", "name": "My Station", "group": "rock", "url": "https://example.com/stream.mp3"}
```

`id` is unique and uses a-z, 0-9 and dashes. `group` is one of `popular`, `metal`, `country`, `rock`, `pop`, `hardstyle`, `techno`, `rap-rnb`, `comedy-talk`; keep a group's stations together. Then run `bin/nederradio check`, which lists the streams that do not play.

Not all of the built-in stations are Dutch. German: ROCK ANTENNE Heavy Metal, COUNTRY ANTENNE, HardBase.FM, FluxFM Techno Underground, Evosonic Radio, rm.fm Techno and FluxFM HipHop Classics. British: Comedy UK, BritCom 1 and BritCom 2. American: 181.FM Old School HipHop/RnB, 181.FM The Box, 181.FM 90's RnB, 181.FM Comedy Club and WHYY, the home of the interview programme Fresh Air. New Business Radio has the interviews in Dutch. Comedy UK and 181.FM Comedy Club can be explicit.

## Network use

NederRadio connects to the station you play, and to nothing else. That goes for a station you added by its address too. The one exception is `nederradio more`, which asks radio-browser.info for 22 addresses, only when you run it. Stations made from folders use no network, unless the folders are on a network disk. The broadcaster sees your IP address, as with any web radio. Song titles come with the stream. `nederradio check` connects to every built-in stream once, and only when you run it.

The last station, the volume and the favourites are saved in `~/.local/state/nederradio/state.json`.

## Not affiliated

NederRadio is an independent, non-commercial project. It is not affiliated with or endorsed by any of the stations, by Omarchy, or by the former web station Neder Radio. Station names belong to their owners and only say which stream is which. Streams come straight from the broadcasters; nothing is relayed or recorded. Are you a broadcaster and do you want your station changed or removed? Open an issue.

## Tests

```bash
tests/run.sh
```

Silent, and without touching a radio that is playing. Needs ffmpeg and python3 as well. The media keys are tested when mpv-mpris is installed, or with `NEDERRADIO_MPRIS=<path to mpris.so>`.

## License

MIT
