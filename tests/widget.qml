import QtQuick
import QtTest
import Quickshell
import qs.Commons

// Every state and control of the widget, against tests/fake-nederradio.
ShellRoot {
  Harness {
    cli: dir + "/fake-nederradio"

    readonly property string longTitle: "The Incredible Orchestra of Somewhere Far Away feat. A Very Special Guest - A Song Title That Keeps Going (Remastered 2011 Deluxe Edition)"

    WatchedFile { id: calls; path: Quickshell.env("NEDERRADIO_TEST_LOG") }

    // What `nederradio` in a terminal does to the state.
    function outside(change) {
      wait(200) // for a command that is still writing
      Quickshell.execDetached([cli, "test-set", JSON.stringify(change)])
      wait(200)
    }
    function called(line) { return calls.text.split("\n").filter(function(c) { return c === line }).length }

    function check() {
      var radio = widget.radio
      is("status is read at start", function() { return radio.status.volume === 60 && radio.stations.length === 30 })
      compare(button.labelText, "", "no name while stopped")
      shot(strip, "bar-stopped")

      // Stopped and closed: nothing runs.
      wait(300)
      var before = calls.text
      wait(3500)
      compare(calls.text, before, "no polling while stopped and closed")

      // Changes made outside, more than once, so the watch survives a replaced file.
      outside({ state: "connecting", station: "test-radio-2", last: "test-radio-2" })
      is("an outside start shows", function() { return button.labelText === "Test Radio 2" })
      is("on the other monitor too", function() { return other.radio.connecting })
      shot(strip, "bar-connecting")
      outside({ state: "playing", title: "<b>Queen</b> - Bohemian Rhapsody" })
      is("playing", function() { return other.radio.playing && radio.status.title !== "" })
      shot(strip, "bar-playing")
      mouseMove(button, button.width / 2, button.height / 2)
      is("tooltip has the raw text", function() { return tooltip === "Test Radio 2\n<b>Queen</b> - Bohemian Rhapsody" })

      // Wheel: many notches, few commands, right end value.
      for (var i = 0; i < 4; i++) mouseWheel(button, 5, 5, 0, -120)
      compare(radio.status.volume, 40, "the wheel shows at once")
      is("the volume tooltip", function() { return /40/.test(tooltip) })
      is("and lands", function() { return called("volume 40") === 1 })
      verify(called("volume 50") === 0, "steps in between are skipped")
      wait(500)
      compare(radio.status.volume, 40, "a late status does not undo it")
      compare(other.radio.status.volume, 40, "the other monitor follows")
      mouseMove(strip, 200, 5)

      outside({ station: "radio-noord-holland-het-nieuws-en-de-muz", last: "radio-noord-holland-het-nieuws-en-de-muz", title: longTitle })
      is("a long name", function() { return /^Radio Noord/.test(button.labelText) })
      verify(button.labelText.slice(-1) === "…" && button.width < 190, "is elided")
      shot(strip, "bar-playing-long")
      verify(widget.tooltip().length < 130, "the tooltip is bounded")

      // Right click stops, and starts the last station again.
      mouseClick(button, 5, 5, Qt.RightButton)
      compare(radio.status.state, "stopped", "right click stops at once")
      is("stop ran", function() { return called("stop") === 1 })
      wait(300)
      mouseClick(button, 5, 5, Qt.RightButton)
      is("right click starts again", function() { return called("toggle radio-noord-holland-het-nieuws-en-de-muz") === 1 && radio.status.station === "radio-noord-holland-het-nieuws-en-de-muz" })
      outside({ state: "playing", title: longTitle })

      // The popup.
      mouseClick(button, 5, 5)
      verify(widget.opened, "left click opens")
      is("popup is built", function() { return findChild(popup, "searchField") && findChild(popup, "searchField").activeFocus })
      var card = findChild(popup, "card"), search = findChild(popup, "searchField"), list = findChild(popup, "stationList")
      is("song", function() { return findChild(popup, "stateText").text === longTitle })
      compare(findChild(popup, "stateText").textFormat, Text.PlainText)
      compare(widget.rows[0].id, "qmusic", "favourites come first")
      compare(widget.rows.length, 30, "and are not listed twice")
      shot(popup, "popup-playing-long-title")

      outside({ station: "qmusic", last: "qmusic", title: "Queen - Bohemian Rhapsody" })
      is("current row", function() { return findChild(popup, "station-qmusic").current })
      shot(popup, "popup-playing")

      // Rows stay put while the status is polled.
      var row = findChild(popup, "station-test-radio-5")
      row.objectName = "kept"
      wait(3500)
      verify(findChild(popup, "kept") === row, "polling does not rebuild the list")

      // Keyboard.
      keyClick(Qt.Key_Down); keyClick(Qt.Key_Down); keyClick(Qt.Key_Down)
      compare(widget.selectedIndex, 2)
      shot(popup, "popup-cursor")
      keyClick(Qt.Key_Return)
      is("Enter plays", function() { return called("play test-radio-1") === 1 })
      compare(radio.status.station, "test-radio-1")
      is("connecting text", function() { return findChild(popup, "stateText").text === widget.stateText && radio.connecting })
      shot(popup, "popup-connecting")
      keyClick(Qt.Key_Up); keyClick(Qt.Key_Up); keyClick(Qt.Key_Up)
      compare(widget.selectedIndex, 0, "the cursor stops at the top")
      for (i = 0; i < 29; i++) keyClick(Qt.Key_Down)
      compare(widget.selectedIndex, 29)
      compare(list.contentY, list.contentHeight - list.height, "the cursor scrolls the list")
      shot(popup, "popup-bottom")
      for (i = 0; i < 29; i++) keyClick(Qt.Key_Up)
      compare(list.contentY, 0, "and back with the first title")

      keyClick(Qt.Key_Right)
      is("Right raises the volume", function() { return called("volume 45") === 1 })
      keyClick(Qt.Key_Space)
      is("Space stops", function() { return called("stop") === 2 && search.text === "" })
      before = calls.text
      ;[Qt.Key_Space, Qt.Key_Return].forEach(function(key) { widget.handleKey({ key: key, modifiers: Qt.NoModifier, isAutoRepeat: true }) })
      wait(300)
      compare(calls.text.indexOf("play", before.length), -1, "a key held down does it once")
      shot(popup, "popup-stopped")

      keyClick(Qt.Key_R); keyClick(Qt.Key_A); keyClick(Qt.Key_D); keyClick(Qt.Key_I); keyClick(Qt.Key_O); keyClick(Qt.Key_1)
      compare(search.text, "radio1")
      compare(widget.rows.map(function(r) { return r.id }).join(), "test-radio-1,radio-10")
      compare(widget.selectedIndex, 0, "typing selects the first match")
      shot(popup, "popup-search")
      keyClick(Qt.Key_Down)
      keyClick(Qt.Key_D, Qt.ControlModifier)
      compare(widget.rows[0].id + widget.selectedIndex, "radio-100", "Ctrl+D moves a station to the top at once, and the cursor with it")
      is("as a favourite", function() { return called("favorite radio-10") === 1 && !radio.statusOutdated && radio.status.favorites.indexOf("radio-10") === 2 })
      compare(search.text, "radio1", "without typing")
      keyClick(Qt.Key_D, Qt.ControlModifier)
      compare(widget.rows[1].id + widget.selectedIndex, "radio-101", "and back")
      is("no favourite", function() { return called("favorite radio-10") === 2 && !radio.statusOutdated && radio.status.favorites.length === 2 })
      search.text = "omrop fryslan"
      compare(widget.rows.length, 1, "accents do not matter")
      search.text = "tech"
      compare(widget.rows.length, 5, "a genre finds its stations")
      search.text = "sky techno"
      compare(widget.rows.map(function(r) { return r.id }).join(), "sky-radio-christmas", "also together with a name")
      search.text = "pop"
      compare(widget.rows.length, 0, "popular is not a genre")
      search.text = "zzz"
      compare(widget.rows.length, 0)
      keyClick(Qt.Key_Return); keyClick(Qt.Key_Down); keyClick(Qt.Key_D, Qt.ControlModifier)
      shot(popup, "popup-no-match")
      search.text = ""
      wait(100)

      // Twice Ctrl+D while something else runs: the highlight stays on its station.
      widget.select(0)
      radio.changeVolume(radio.status.volume + 5)
      for (i = 0; i < 2; i++) widget.handleKey({ key: Qt.Key_D, modifiers: Qt.ControlModifier, isAutoRepeat: false })
      is("nothing changed", function() { return !radio.statusOutdated && radio.queue.length === 0 && radio.status.favorites.join() === "qmusic,test-klassiek" })
      compare(widget.rows[widget.selectedIndex].id, "qmusic", "the same station is highlighted")
      radio.changeVolume(radio.status.volume - 5)

      // Mouse: with a click on a star far down the list the station goes to the top,
      // and the others in sight stay where they are.
      function top(id) { return findChild(popup, "station-" + id).mapToItem(list, 0, 0).y }
      list.contentY = 300
      wait(100)
      var next = widget.rows[widget.rows.findIndex(function(r) { return r.id === "omroep-brabant" }) - 1].id, was = top(next)
      mouseClick(findChild(popup, "star-omroep-brabant"))
      compare(widget.rows[2].id, "omroep-brabant", "a click on the star shows at once")
      is("and lands", function() { return called("favorite omroep-brabant") === 1 && !radio.statusOutdated && radio.status.favorites.length === 3 })
      wait(100)
      compare(top(next), was, "the row above it did not move")
      verify(list.contentY > 300 && called("play omroep-brabant") === 0, "and nothing plays")
      shot(popup, "popup-new-favourite")
      is("the other monitor has it too", function() { return other.rows[2].id === "omroep-brabant" })
      outside({ favorites: ["qmusic"] })
      is("a favourite removed outside goes at once", function() { return widget.rows[1].section !== "" && radio.status.favorites.length === 1 })
      outside({ favorites: ["qmusic", "test-klassiek", "omroep-brabant"] })
      is("and is back", function() { return widget.rows[2].id === "omroep-brabant" })
      list.contentY = 0
      wait(100)
      mouseClick(findChild(popup, "star-omroep-brabant"))
      wait(100)
      verify(widget.rows[2].section !== "" && list.contentY === 0, "a click on a star at the top removes it there")
      mouseClick(findChild(popup, "star-omroep-brabant"))
      is("twice changes nothing", function() { return !radio.statusOutdated && radio.queue.length === 0 && radio.status.favorites.length >= 2 })
      outside({ favorites: ["qmusic", "test-klassiek", "omroep-brabant"] })
      is("three again", function() { return radio.status.favorites.length === 3 })
      var slider = findChild(popup, "volumeSlider")
      mousePress(slider, slider.width / 4, slider.height / 2)
      for (i = 0; i < 20; i++) mouseMove(slider, slider.width / 4 + i * 5, slider.height / 2)
      mouseRelease(slider, slider.width * 3 / 4, slider.height / 2)
      is("a drag lands on its last value", function() { return calls.text.match(/volume \d+/g).pop() === "volume " + radio.status.volume })
      verify(radio.status.volume > 40)

      // Errors.
      outside({ state: "error", station: "sky-radio", last: "sky-radio", title: null })
      is("a failed stream", function() { return radio.failed })
      verify(widget.stateText !== "" && button.active, "is told")
      shot(popup, "popup-error")
      outside({ state: "stopped", station: null })
      is("stopped", function() { return radio.status.state === "stopped" })
      radio.play("broken")
      is("a failed command", function() { return radio.commandFailed && widget.troubled })
      wait(3500)
      verify(radio.commandFailed, "stays visible while polling")
      shot(popup, "popup-command-error")
      radio.stop()
      is("until the next command", function() { return !radio.commandFailed })
      radio.play("broken")
      is("another failed command", function() { return radio.commandFailed })
      outside({ state: "playing", station: "joe", last: "joe" })
      is("or until something else plays", function() { return radio.playing && !radio.commandFailed })
      outside({ state: "stopped", station: null })

      // Fast clicks: the first one runs, and then only the last.
      var plays = calls.text.split("\nplay ").length
      var ids = ["test-radio-1", "test-radio-2", "test-3fm", "test-klassiek", "slam"]
      ids.forEach(function(id) { radio.play(id) })
      is("the last click wins", function() { return called("play slam") === 1 && !radio.statusOutdated && radio.status.station === "slam" })
      compare(calls.text.split("\nplay ").length, plays + 2, "stations in between are skipped")

      // Everything at once, while a command runs: what waits stays short, and what was
      // asked for last is what happens.
      var all = radio.stations.map(function(s) { return s.id }), starred = radio.status.favorites
      function playCount() { return calls.text.split("\nplay ").length }
      function settled() { return !radio.statusOutdated && radio.queue.length === 0 }
      before = playCount()
      var from = all.indexOf("slam")
      for (i = 0; i < 100; i++) other.radio.next()
      for (i = 0; i < 53; i++) radio.prev()
      verify(radio.queue.length <= 1, "many times next is one command")
      is("and lands on the right station", function() { return settled() && radio.status.station === all[(from + 47) % all.length] })
      compare(playCount(), before + 2, "without starting those in between")
      radio.changeVolume(41)
      for (i = 0; i < 51; i++) radio.favorite("joe")
      verify(radio.queue.length === 1, "a star clicked again and again is one command or none")
      radio.favorite("joe")
      is("and an even number changes nothing", function() { return settled() && called("favorite joe") === 0 && radio.status.favorites.join() === starred.join() })
      radio.changeVolume(42)
      radio.changeVolume(43)
      radio.play("sky-radio")
      var most = 0
      // Not more: the rows that go away stay in memory until this function waits.
      for (var clicks = 0; clicks < 5; clicks++) all.forEach(function(id) { radio.favorite(id); most = Math.max(most, radio.queue.length) })
      var shown = radio.status.favorites.slice().sort().join()
      radio.stop()
      verify(most <= 3 && radio.queue.length <= 3, "150 clicks do not pile up")
      is("the volume, stop and every star are as asked last", function() {
        return settled() && called("volume 43") === 1 && called("play sky-radio") === 0 && radio.status.state === "stopped"
          && radio.status.favorites.slice().sort().join() === shown
      })
      compare(shown, all.filter(function(id) { return starred.indexOf(id) < 0 }).sort().join(), "an odd number of clicks turns each around")
      outside({ favorites: starred })
      is("back to before", function() { return radio.status.favorites.length === starred.length })

      radio.changeVolume(39)
      radio.play("slam"); radio.stop(); radio.toggle()
      is("play, stop and on again: that station", function() { return settled() && radio.status.state === "connecting" && radio.status.station === "slam" })
      outside({ state: "stopped", station: null, last: null })
      is("nothing played yet", function() { return radio.currentId === "" && !radio.statusOutdated })
      before = called("toggle")
      radio.changeVolume(44)
      radio.toggle(); radio.toggle()
      is("play and stop again: stopped", function() { return settled() && radio.status.state === "stopped" && called("toggle") === before })

      radio.stop()
      var cli = radio.cli
      radio.cli = cli + "-missing"
      radio.changedOutside()
      is("a missing command", function() { return radio.commandFailed })
      radio.cli = cli
      is("recovers", function() { return !radio.commandFailed })
      radio.patience = 1
      radio.send(["hang"])
      radio.changeVolume(35)
      is("a command that hangs is ended, and the next one runs", function() { return called("volume 35") === 1 && radio.status.volume === 35 })
      is("and it is told", function() { return radio.commandFailed })
      radio.patience = 15
      radio.send(["flood", String(3 * 1024 * 1024)])
      radio.changeVolume(34)
      is("3 MB of output is fine", function() { return called("volume 34") === 1 && !radio.commandFailed })
      radio.send(["flood", String(3 * 1024 * 1024 + 1)])
      is("one byte more is refused", function() { return called("flood 3145729") === 1 && radio.commandFailed && !radio.statusOutdated })
      radio.changeVolume(36)
      is("and the next command runs", function() { return called("volume 36") === 1 && !radio.commandFailed })

      keyClick(Qt.Key_Escape)
      verify(!widget.opened, "Escape closes")
      outside({ state: "error", station: "sky-radio" })
      is("error in the bar", function() { return button.active })
      shot(strip, "bar-error")

      // Reopening starts fresh.
      widget.toggle()
      compare(widget.rows[2].id, "omroep-brabant", "favourites are on top")
      is("reopened", function() { return search.activeFocus && search.text === "" && widget.selectedIndex === -1 && list.contentY === 0 })
      widget.close()

      // Keys bound to the IPC target reach one widget only.
      var following = radio.stations[radio.stations.findIndex(function(s) { return s.id === radio.currentId }) + 1].id
      before = called("play " + following)
      radio.next()
      is("next", function() { return called("play " + following) === before + 1 && other.radio.status.station === following })

      widget.bar = verticalBar
      other.bar = verticalBar
      is("a vertical bar shows only the icon", function() { return button.labelText === "" && widget.implicitWidth <= Style.bar.sizeVertical })
    }
  }
}
