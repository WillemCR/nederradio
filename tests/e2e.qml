import QtQuick
import QtTest
import Quickshell

// The real widget with the real bin/nederradio, mpv and a local radio server.
ShellRoot {
  Harness {
    cli: dir + "/../bin/nederradio"

    function terminal(args) { Quickshell.execDetached([cli].concat(args)) }
    function ipc(method) { Quickshell.execDetached(["qs", "ipc", "-p", Quickshell.shellDir + "/shell.qml", "call", "nederradio", method]) }

    // As a media key does, through mpv-mpris.
    function pause(value) {
      Quickshell.execDetached(["sh", "-c", 'echo "set pause $1" | socat - "UNIX-CONNECT:$XDG_RUNTIME_DIR/nederradio/mpv.sock"', "sh", value])
    }

    function check() {
      var radio = widget.radio
      is("the station list and the saved volume", function() { return radio.stations.length === 3 && radio.status.volume === 70 })
      compare(radio.status.state, "stopped")

      terminal(["play", "markup"])
      is("started in a terminal", function() { return radio.playing && button.labelText === "Markup" })
      is("on both monitors", function() { return other.radio.playing })
      is("with its title as plain text", function() { return radio.status.title === "<b>Bold</b> - <img src='http://evil/x'> & Co" })

      pause("yes")
      is("paused by a media key", function() { return radio.status.state === "stopped" && other.radio.status.state === "stopped" })
      wait(500)
      pause("no")
      is("and resumed by one, while nothing polls", function() { return radio.playing && radio.status.station === "markup" })

      ipc("toggle")
      is("the popup opens over IPC", function() { return widget.opened })
      clickRow("song")
      compare(radio.status.station, "song", "a click switches at once")
      is("and really plays", function() { return radio.playing && radio.status.station === "song" && radio.status.title === "Artist - Song" })
      compare(findChild(popup, "stateText").text, "Artist - Song")
      shot(popup, "e2e-playing")

      radio.changeVolume(35)
      mouseClick(findChild(popup, "star-song"))
      is("favourite and volume are saved", function() {
        return !radio.statusOutdated && radio.status.favorites.join() === "song" && radio.status.volume === 35
      })

      ipc("next")
      is("next over IPC, to a station that is down", function() { return radio.failed && radio.currentName === "Missing" })
      shot(popup, "e2e-error")
      ipc("next")
      is("next wraps", function() { return radio.playing && radio.status.station === "markup" })
      ipc("prev")
      is("prev", function() { return radio.failed })
      terminal(["play", "song"])
      is("plays again", function() { return radio.playing })

      ipc("playPause")
      is("playPause stops", function() { return radio.status.state === "stopped" && button.labelText === "" })
      wait(500)
      ipc("playPause")
      is("and starts the last station", function() { return radio.playing && radio.status.station === "song" })

      // Own stations: folders that come and go while the popup is closed.
      ipc("toggle")
      is("the popup closes over IPC", function() { return !widget.opened })
      Quickshell.execDetached(["sh", "-c", 'mkdir -p "$HOME/Music/NederRadio/Empty" && cp -r "$NEDERRADIO_TEST_ALBUM" "$HOME/Music/NederRadio/My <b>own"'])
      wait(500)
      compare(radio.stations.length, 3, "nobody watches the folder")
      ipc("toggle")
      is("a new folder shows when the popup opens", function() { return radio.stations.length === 5 && widget.rows[1].section === "own" })
      compare(widget.rows[0].id, "song", "below the favourites")
      compare(widget.rows[2].name, "My <b>own")
      var own = widget.rows[2].id
      clickRow(own)
      is("a click plays it", function() { return radio.playing && radio.status.station === own && button.labelText === "My <b>own" })
      is("with the title from the tags", function() { return findChild(popup, "stateText").text === "Me - Myself" })
      is("on the other monitor by name too", function() { return other.radio.currentName === "My <b>own" })
      shot(popup, "e2e-own-playing")
      Quickshell.execDetached(["sh", "-c", 'mv "$HOME/Music/NederRadio/My <b>own" "$HOME/Music/NederRadio/Renamed"'])
      wait(300)
      widget.close()
      widget.toggle()
      is("its folder is renamed", function() { return widget.rows.some(function(row) { return row.name === "Renamed" }) })
      wait(500)
      compare(button.labelText, "My <b>own", "what plays keeps its name")
      clickRow(widget.rows[1].id)
      is("an empty folder says so", function() { return radio.failed && widget.stateText === "Nothing to play: check the folder or text file of this station" })
      wait(3500)
      compare(widget.stateText, "Nothing to play: check the folder or text file of this station")
      shot(popup, "e2e-own-empty")

      // An own station from an address.
      function address(path) {
        Quickshell.execDetached(["sh", "-c", 'echo "$NEDERRADIO_TEST_SERVER/$1" >"$HOME/Music/NederRadio/<i>Web.txt"', "sh", path])
        wait(300)
        widget.close()
        widget.toggle()
      }
      address("markup")
      is("a text file with an address shows", function() { return widget.rows[1].name === "<i>Web" })
      compare(widget.rows[1].section, "own")
      clickRow(widget.rows[1].id)
      is("and plays, with its title", function() { return radio.playing && button.labelText === "<i>Web" && /^<b>Bold/.test(findChild(popup, "stateText").text) })
      shot(popup, "e2e-address-playing")
      address("missing")
      is("another address", function() { return /missing$/.test(radio.current.url) })
      radio.play(widget.rows[1].id)
      is("that is down: the same text as for the other streams", function() { return radio.failed && widget.stateText === "This station is unavailable" })
      Quickshell.execDetached(["sh", "-c", 'mv "$HOME/Music/NederRadio/<i>Web.txt" "$HOME/Music/NederRadio/Corrected.txt"'])
      wait(300)
      ipc("playPause")
      is("renamed after it failed: play takes the first station", function() { return radio.playing && radio.status.station === "markup" })
      clickRow("song")
      is("back to a stream", function() { return radio.playing && radio.status.station === "song" })

      ipc("stop")
      is("stop", function() { return radio.status.state === "stopped" && other.radio.status.state === "stopped" })
    }
  }
}
