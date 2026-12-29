import QtQuick
import QtTest
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Two real widgets on a bar, one per monitor as the bar builds them, in an
// offscreen window. A test adds its check() and says which nederradio to use.
TestCase {
  id: test
  name: "Widget"
  when: first.status === Loader.Ready && second.status === Loader.Ready && window.visible

  readonly property string dir: Quickshell.env("NEDERRADIO_TEST_DIR")
  readonly property string shots: Quickshell.env("NEDERRADIO_SHOTS")
  property string cli
  property string tooltip: ""
  readonly property alias strip: strip
  readonly property alias verticalBar: verticalBar
  readonly property var widget: first.item
  readonly property var other: second.item
  readonly property var button: widget && widget.children.find(function(c) { return c.labelText !== undefined })
  readonly property var popup: window.contentItem

  // Hyprland's rounding, which the shell would ask hyprctl for.
  Component.onCompleted: Style.cornerRadius = 6

  function test_widget() {
    try { check(); console.log("WIDGET_CHECK_PASSED") }
    catch (e) { console.error("WIDGET_CHECK_FAILED", e.message, e.stack) }
    Qt.quit()
  }

  function shot(item, name) {
    if (!test.shots) return
    wait(400)
    var done = false
    item.grabToImage(function(result) { result.saveToFile(test.shots + "/" + name + ".png"); done = true },
      Qt.size(item.width * 2, item.height * 2))
    tryVerify(function() { return done }, 5000, "picture " + name)
  }

  function is(what, condition) { // within 15 seconds: the machine may be busy
    for (var i = 0; i < 300 && !condition(); i++) wait(50)
    if (!condition()) throw new Error("not reached: " + what)
  }

  // A new row is there before the list has given it its place.
  function clickRow(id) {
    var name = "station-" + id
    is("a row for " + id, function() {
      var row = findChild(popup, name)
      return row && !isPolishScheduled(row.parent) && !isPolishScheduled(row.parent.parent)
    })
    mouseClick(findChild(popup, name))
  }

  component TestBar: PluginBarApi {
    pluginId: "willemcr.nederradio"
    moduleName: "willemcr.nederradio"
    foreground: Commons.Color.foreground
    barForeground: Commons.Color.bar.text
    background: Commons.Color.bar.background
    urgent: Commons.Color.bar.active
    fontFamily: Style.font.family
    barSize: vertical ? Style.bar.sizeVertical : Style.bar.sizeHorizontal
    _showTooltip: function(target, text) { test.tooltip = text }
    _hideTooltip: function() { test.tooltip = "" }
    _moduleWidgets: function() { return [first.item, second.item].filter(Boolean) }
    shell: QtObject { function toggle(id) { first.item.toggle(); return true } }
  }

  component Slot: Loader {
    property var hostBar: null
    source: "file://" + test.dir + "/../BarWidget.qml"
    height: Style.bar.sizeHorizontal
    onLoaded: {
      item.bar = hostBar
      item.radio.cli = test.cli
      item.radio.changedOutside()
      item.radio.refreshStations()
    }
  }

  // One widget per monitor, as the bar builds them.
  Window {
    id: window
    width: 460
    height: 640
    visible: true
    transientParent: null // or it waits for a window around the TestCase
    Rectangle { anchors.fill: parent; color: Qt.darker(Commons.Color.background, 1.3) }
    Rectangle {
      id: strip
      width: parent.width
      height: Style.bar.sizeHorizontal
      color: Commons.Color.bar.background
      TestBar { id: bar }
      TestBar { id: verticalBar; vertical: true }
      Slot { id: first; hostBar: bar; anchors.right: parent.right; anchors.rightMargin: 40 }
      Slot { id: second; hostBar: bar; anchors.left: parent.left; anchors.leftMargin: 40 }
    }
  }
}
