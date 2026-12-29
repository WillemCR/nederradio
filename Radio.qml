import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "Model.js" as Model

// Everything the widget knows about the radio, and the only place that talks
// to bin/nederradio. The bar builds one widget per monitor; `peers` returns the
// Radio of each. The first one runs every command and hands the result to all,
// so the monitors never poll side by side or disagree.
Item {
  id: radio

  property string cli: Qt.resolvedUrl("bin/nederradio").toString().replace(/^file:\/\//, "")
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/nederradio"
  property var peers: function() { return [radio] }
  // Seconds a command may take; bin/nederradio itself waits up to 10 for another.
  property int patience: 20
  // Someone is looking, so keep the status fresh even when nothing plays.
  property bool watched: false

  property var status: ({ state: "stopped", station: "", last: "", volume: 0, title: "", favorites: [] })
  property bool commandFailed: false

  property var stations: []
  readonly property bool playing: status.state === "playing"
  readonly property bool connecting: status.state === "connecting"
  readonly property bool failed: status.state === "error"
  readonly property bool active: playing || connecting
  readonly property string currentId: status.station || status.last
  // An own station whose text file went away can still be playing, so it keeps its name.
  property var lastKnown: null
  readonly property var current: {
    var id = currentId
    return stations.concat(lastKnown || []).find(function(s) { return s.id === id }) || null
  }
  readonly property string currentName: current ? current.name : ""

  function play(id) { leader().send(["play", id], { state: "connecting", station: id, title: "" }) }
  function stop() { leader().send(["stop"], { state: "stopped", title: "" }) }
  // bin/nederradio takes another station when this one is gone.
  function toggle() { active ? stop() : leader().send(["toggle"].concat(currentId || []), { state: "connecting", station: currentId, title: "" }) }
  function next() { step(1) }
  function prev() { step(-1) }
  // As `play`, so of many fast presses only the last one has to run.
  function step(by) {
    if (stations.length === 0) { refreshStations(); return }
    var id = currentId, at = stations.findIndex(function(s) { return s.id === id })
    play(stations[at < 0 ? (by > 0 ? 0 : stations.length - 1) : (at + by + stations.length) % stations.length].id)
  }
  function favorite(id) {
    var others = status.favorites.filter(function(other) { return other !== id })
    leader().send(["favorite", id], { favorites: others.length < status.favorites.length ? others : others.concat([id]) })
  }
  function changeVolume(value) {
    var volume = Math.max(0, Math.min(100, Math.round(value)))
    if (volume !== status.volume) leader().send(["volume", String(volume)], { volume: volume })
  }

  function leader() { return peers()[0] || radio }

  function publish(status, commandFailed) {
    var all = peers()
    if (all.length === 0) all = [radio]
    all.forEach(function(peer) {
      peer.commandFailed = commandFailed
      if (status && JSON.stringify(status) !== JSON.stringify(peer.status)) peer.status = status
    })
  }

  // ---- commands, one at a time and in order. What the user asked for shows
  // at once as `expected`; the status read after the last command confirms it.
  // What waits is at most a station or stop, a toggle, a volume, and one with favourites.
  property var queue: []
  property bool lastCommandFailed: false

  function send(args, expected) {
    // Of a drag along the slider, or fast clicks on stations, only the last counts.
    var replaces = ({
      volume: ["volume"],
      play: ["play", "stop", "toggle"],
      stop: ["play", "stop", "toggle"],
      toggle: ["toggle"]
    })[args[0]] || []
    var waiting = queue.filter(function(other) { return replaces.indexOf(other[0]) < 0 })
    // Favourites that wait go in one command, and a second click on a star undoes the first.
    var stars = args[0] === "favorite" ? waiting.find(function(other) { return other[0] === "favorite" }) : null
    if (stars) {
      waiting.splice(waiting.indexOf(stars), 1)
      var others = stars.slice(1).filter(function(id) { return id !== args[1] })
      args = ["favorite"].concat(others, others.length < stars.length - 1 ? [] : [args[1]])
    }
    if (!stars || args.length > 1) waiting.push(args)
    queue = waiting
    lastCommandFailed = false
    statusOutdated = true
    if (expected) publish(Object.assign({}, status, expected), false)
    if (!commandProc.busy) runNext()
  }

  function runNext() {
    if (queue.length === 0) { refresh(); return }
    var args = queue[0]
    queue = queue.slice(1)
    commandProc.start([cli].concat(args))
  }

  Command {
    id: commandProc
    onDone: function(code) {
      if (code !== 0) {
        radio.lastCommandFailed = true
        // Maybe the station is gone; then the next press should not end up there again.
        radio.peers().forEach(function(peer) { peer.refreshStations() })
      }
      radio.runNext()
    }
  }

  // ---- status. An answer that was already under way when something changed is
  // dropped and asked for again.
  property bool statusOutdated: false

  function refresh() {
    if (commandProc.busy || statusProc.busy) return
    statusOutdated = false
    statusProc.start([cli, "status"])
  }

  Command {
    id: statusProc
    onDone: function(code, output) {
      if (radio.statusOutdated) { radio.refresh(); return }
      var status = Model.parseStatus(output)
      radio.publish(status, radio.lastCommandFailed || status === null)
    }
  }

  // ---- the stations. Own ones are text files that come and go, so they are read again
  // when the popup opens, and when one plays that is not known yet.
  property bool listOutdated: false

  function refreshStations() {
    if (listProc.busy) { listOutdated = true; return }
    listOutdated = false
    listProc.start([cli, "list"])
  }

  Command {
    id: listProc
    property string last: ""
    onDone: function(code, output) {
      if (radio.listOutdated) { radio.refreshStations(); return }
      if (code !== 0 || output === last) return
      last = output
      radio.lastKnown = radio.current
      radio.stations = Model.parseStations(output)
    }
  }

  onWatchedChanged: if (watched) refreshStations()
  onCurrentIdChanged: Qt.callLater(function() {
    if (radio.stations.length > 0 && radio.currentId && !radio.current) radio.refreshStations()
  })

  // A process that reports once when it is over, with its output only when it
  // succeeded. Exit and end of output arrive in either order. `timeout`
  // ends a command that hangs. `head` keeps output without end out of the shell, and
  // one byte more is a failure. The longest list of own stations is 2.4 MB.
  component Command: Process {
    id: command
    property bool busy: false
    property bool ended: false
    property bool outputRead: false
    property int code: 0
    signal done(int code, string output)

    function start(argv) {
      busy = true
      ended = outputRead = false
      command.command = ["bash", "-c", "set -o pipefail; timeout -k 1 \"$@\" | { head -c 3M; ! read -rd '' -n 1; }", "bash", String(radio.patience)].concat(argv)
      running = true
    }
    // Deferred: the process still counts as running while it signals its exit.
    function settle() {
      if (ended && outputRead) Qt.callLater(function() {
        command.busy = false
        command.done(command.code, command.code === 0 ? collector.text : "")
      })
    }
    // A process that could not start only stops running, without an exit.
    onRunningChanged: if (!running && busy && !ended) { code = 127; ended = outputRead = true; settle() }
    onExited: function(exitCode) { code = exitCode; ended = true; settle() }
    stdout: StdioCollector {
      id: collector
      onStreamFinished: { command.outputRead = true; command.settle() }
    }
  }

  // The stream's state and song change without us; nothing runs while the
  // radio is off and the popup is closed.
  Timer {
    interval: radio.connecting ? 700 : 3000
    running: radio.watched || radio.active
    repeat: true
    triggeredOnStart: true
    onTriggered: if (radio.watched || radio.leader() === radio) radio.leader().refresh()
  }

  // `nederradio play` from a terminal or a key binding: every command writes the
  // state file.
  function changedOutside() {
    if (commandProc.busy) return
    lastCommandFailed = false
    statusOutdated = true
    refresh()
  }

  // The directory has to exist before the file can be watched.
  Command {
    id: makeStateDir
    onDone: stateWatch.path = radio.stateDir + "/state.json"
  }

  FileView {
    id: stateWatch
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: { reload(); radio.leader().changedOutside() }
  }

  Component.onCompleted: {
    makeStateDir.start(["mkdir", "-p", stateDir])
    refresh()
    refreshStations()
  }
}
