import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Dutch radio in the bar. Left click opens the popup, right click starts or
// stops, the wheel changes the volume.
Panel {
  id: root
  moduleName: "willemcr.nederradio"
  manageIpc: false

  property alias radio: radio
  property string query: ""
  // The highlighted row; -1 until the keyboard or the mouse reaches the list.
  property int selectedIndex: -1
  property string selectedId: ""
  onSelectedIndexChanged: selectedId = selectedIndex >= 0 ? rows[selectedIndex].id : ""
  property real wheelAccumulator: 0

  // Text, because that only counts as changed when it is: every new song title comes
  // with a new list of favourites, and new rows are made from scratch.
  readonly property string favorites: radio.status.favorites.join(" ")
  // Not "popular": that is no genre, and looking for pop would find it.
  readonly property var genres: {
    var titles = {}
    Model.GROUPS.forEach(function(group) { if (group !== "popular") titles[group] = strings.t("group." + group) })
    return titles
  }
  readonly property var rows: Model.rows(radio.stations, favorites.split(" "), query, genres)
  readonly property string stateText: radio.failed ? strings.t(radio.current && !radio.current.url ? "ownError" : "streamError")
    : radio.commandFailed ? strings.t("commandError")
    : radio.connecting ? strings.t("connecting")
    : radio.playing ? (radio.status.title || strings.t("playing"))
    : radio.currentId ? strings.t("stopped") : strings.t("pickStation")
  readonly property bool troubled: radio.failed || radio.commandFailed
  readonly property string volumeText: Commons.I18n.formatNumber(radio.status.volume) + "%"
  // The bar marks an open panel under what the button paints.
  readonly property real openPanelIndicatorWidth: button.labelText !== "" ? button.paintedContentWidth : 0

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Radio {
    id: radio
    watched: root.opened
    peers: function() {
      return root.bar ? root.bar.moduleWidgets(root.moduleName).map(function(widget) { return widget.radio }) : []
    }
  }

  ShellIpc {
    target: "nederradio"
    // Through the shell, which opens the popup on the focused monitor.
    function toggle(): void { root.bar.shell.toggle(root.moduleName, "") }
    function playPause(): void { radio.toggle() }
    function next(): void { radio.next() }
    function prev(): void { radio.prev() }
    function stop(): void { radio.stop() }
  }

  onOpenedChanged: if (opened) {
    query = ""
    selectedIndex = -1
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.reset() })
  }

  function select(index) {
    selectedIndex = index
    panel.loadedContent.reveal(index)
  }

  function moveSelection(step) {
    if (rows.length === 0) return
    if (selectedIndex < 0) select(step > 0 ? 0 : rows.length - 1)
    else select(Math.max(0, Math.min(rows.length - 1, selectedIndex + step)))
  }

  function setQuery(text) {
    query = text
    select(text.trim() !== "" && rows.length > 0 ? 0 : -1)
  }

  // The highlight stays on its station when favourites move, whoever moved them.
  onRowsChanged: {
    var id = selectedId
    if (id !== "") selectedIndex = rows.findIndex(function(row) { return row.id === id })
  }

  // The station moves to or from the top of the list. The keyboard goes along with it,
  // and for the mouse the rest of the list stays where it is.
  function favorite(id, byKey) {
    if (!byKey) selectedIndex = -1
    panel.loadedContent.keepPlace(id, function() { radio.favorite(id) })
    if (byKey) panel.loadedContent.reveal(selectedIndex)
  }

  function handleKey(event) {
    var key = Util.readingKey(event)
    var pressed = !event.isAutoRepeat // not held down
    if (key === Qt.Key_Escape) close()
    else if (key === Qt.Key_Tab) switchPanel(1)
    else if (key === Qt.Key_Backtab) switchPanel(-1)
    else if (key === Qt.Key_Down) moveSelection(1)
    else if (key === Qt.Key_Up) moveSelection(-1)
    else if (key === Qt.Key_PageDown) moveSelection(8)
    else if (key === Qt.Key_PageUp) moveSelection(-8)
    else if (key === Qt.Key_Right) radio.changeVolume(radio.status.volume + 5)
    else if (key === Qt.Key_Left) radio.changeVolume(radio.status.volume - 5)
    else if (key === Qt.Key_Return || key === Qt.Key_Enter) { if (pressed && selectedIndex >= 0) radio.play(rows[selectedIndex].id) }
    else if (key === Qt.Key_Space && query === "") { if (pressed) radio.toggle() }
    else if (key === Qt.Key_D && event.modifiers === Qt.ControlModifier) { if (pressed && selectedIndex >= 0) favorite(rows[selectedIndex].id, true) }
    else return
    event.accepted = true
  }

  function tooltip() {
    if (opened) return ""
    if (!radio.active && !troubled) return strings.t("title")
    // A song title can be 200 characters, and the bar's tooltip is one line.
    var detail = stateText.length > 60 ? stateText.slice(0, 59) + "…" : stateText
    return radio.currentName ? radio.currentName + "\n" + detail : detail
  }

  TextMetrics {
    id: barName
    font.family: button.fontFamily
    font.pixelSize: button.fontSize
    text: radio.active ? radio.currentName : ""
    elide: Text.ElideRight
    elideWidth: Style.space(150)
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0439}"
    labelText: vertical ? "" : barName.elidedText
    active: root.troubled
    dimmed: radio.connecting
    tooltipText: root.tooltip()
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) radio.toggle()
      else if (mouseButton === Qt.LeftButton) root.toggle()
    }
    onWheelMoved: function(delta) {
      var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
      root.wheelAccumulator = wheel.remainder
      if (wheel.steps === 0) return
      radio.changeVolume(radio.status.volume + wheel.steps * 5)
      if (root.bar && !root.opened) root.bar.showTooltip(button, strings.t("volume").arg(root.volumeText))
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: loadedContent ? loadedContent.searchField : null
    contentWidth: fittedContentWidth(Style.space(360))
    contentHeight: fittedContentHeight(Style.space(520))

    content: Item {
      id: content
      readonly property alias searchField: searchField

      function reset() {
        searchField.text = ""
        list.contentY = 0
        pointerGate.reset()
      }

      // Runs `change`, after which the first station in sight is where it was. Not at the
      // top of the list: there a new favourite should show. `moving` is what goes away.
      function keepPlace(moving, change) {
        var from = list.contentY
        var at = from <= 0 ? -1 : root.rows.findIndex(function(row, i) {
          var item = stationRows.itemAt(i)
          return row.id !== moving && item.y + item.rowTop >= from
        })
        var id = at < 0 ? "" : root.rows[at].id
        var offset = at < 0 ? 0 : stationRows.itemAt(at).y + stationRows.itemAt(at).rowTop - from
        change()
        for (var i = 0; i < stationRows.count; i++) stationRows.itemAt(i).forceLayout()
        stationColumn.forceLayout()
        if (at < 0) return
        var item = stationRows.itemAt(root.rows.findIndex(function(row) { return row.id === id }))
        list.contentY = Math.max(0, Math.min(list.contentHeight - list.height, item.y + item.rowTop - offset))
      }

      function reveal(index) {
        pointerGate.reset()
        var row = index >= 0 ? stationRows.itemAt(index) : null
        // The first row brings its section title along.
        var top = !row || index === 0 ? 0 : row.y + row.rowTop
        var bottom = row ? row.y + row.height : 0
        if (top < list.contentY) list.contentY = top
        else if (bottom > list.contentY + list.height) list.contentY = bottom - list.height
      }

      // ---- what is on
      Item {
        id: hero
        anchors.top: parent.top
        width: parent.width
        // Room for two lines of song title, so the list holds still.
        height: heroName.implicitHeight + Style.space(2) + songMetrics.height * 2

        Text {
          id: heroIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "\u{F0439}"
          color: root.bar.foreground
          opacity: radio.active ? 1 : 0.5
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.display
        }

        Column {
          anchors.left: heroIcon.right
          anchors.leftMargin: Style.heroTitleInset(heroIcon.width)
          anchors.right: playButton.left
          anchors.rightMargin: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            id: heroName
            width: parent.width
            textFormat: Text.PlainText
            text: radio.currentName || strings.t("title")
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            objectName: "stateText"
            width: parent.width
            textFormat: Text.PlainText
            text: root.stateText
            color: root.troubled ? root.bar.urgent : Qt.darker(root.bar.foreground, 1.3)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
          }
        }

        FontMetrics {
          id: songMetrics
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        HeroButton {
          id: playButton
          objectName: "playButton"
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          fontFamily: root.bar.fontFamily
          glyph: radio.active ? "\u{F04DB}" : "\u{F040A}"
          tooltip: radio.active ? strings.t("stop") : strings.t("play")
          onClicked: radio.toggle()
        }
      }

      PanelSeparator {
        id: heroLine
        anchors.top: hero.bottom
        anchors.topMargin: Style.space(12)
        foreground: root.bar.foreground
      }

      // ---- volume
      Item {
        id: volumeRow
        anchors.top: heroLine.bottom
        anchors.topMargin: Style.space(8)
        width: parent.width
        height: volumeSlider.implicitHeight

        readonly property int volume: Math.round(volumeSlider.liveValue)

        Text {
          id: volumeIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(22)
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: volumeRow.volume === 0 ? "\u{F075F}" : volumeRow.volume < 34 ? "\u{F057F}" : volumeRow.volume < 67 ? "\u{F0580}" : "\u{F057E}"
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.title
        }

        PanelSlider {
          id: volumeSlider
          objectName: "volumeSlider"
          anchors.left: volumeIcon.right
          anchors.leftMargin: Style.space(4)
          anchors.right: volumePercent.left
          anchors.rightMargin: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          bar: root.bar
          maximum: 100
          step: 5
          integer: true
          value: radio.status.volume
          onMoved: function(value) { radio.changeVolume(value) }
        }

        Text {
          id: volumePercent
          anchors.right: parent.right
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(32)
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(volumeRow.volume) + "%"
          color: Qt.darker(root.bar.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }

      // ---- search
      BorderSurface {
        id: search
        anchors.top: volumeRow.bottom
        anchors.topMargin: Style.space(8)
        width: parent.width
        height: Style.space(30)
        radius: Style.cornerRadius
        color: Style.normalFillFor(root.bar.foreground, Commons.Color.accent)
        borderSpec: Border.controlSpec("normal", root.bar.foreground, Commons.Color.accent)

        Text {
          id: searchIcon
          anchors.left: parent.left
          anchors.leftMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "\u{F0349}"
          color: Qt.darker(root.bar.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.title
        }

        FilterInput {
          id: searchField
          objectName: "searchField"
          anchors.left: searchIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          keyHandler: keys
          maximumLength: 40
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
          onTextChanged: if (text !== root.query) root.setQuery(text)
        }

        Text {
          anchors.fill: searchField
          verticalAlignment: Text.AlignVCenter
          visible: searchField.text === "" && searchField.preeditText === ""
          textFormat: Text.PlainText
          text: strings.t("search")
          color: Util.alpha(root.bar.foreground, 0.58)
          font: searchField.font
          elide: Text.ElideRight
        }
      }

      Item {
        id: keys
        Keys.onPressed: function(event) { root.handleKey(event) }
      }

      // ---- stations
      Flickable {
        id: list
        objectName: "stationList"
        anchors.top: search.bottom
        anchors.topMargin: Style.space(8)
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        contentHeight: stationColumn.height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

        PointerMoveGate { id: pointerGate; referenceItem: list }
        WheelScroll { flickable: list; gate: pointerGate }

        Column {
          id: stationColumn
          width: list.width

          Repeater {
            id: stationRows
            model: root.rows
            StationRow { width: stationColumn.width; gate: pointerGate }
          }
        }
      }

      Text {
        anchors.horizontalCenter: list.horizontalCenter
        anchors.top: list.top
        anchors.topMargin: Style.space(16)
        visible: root.rows.length === 0
        textFormat: Text.PlainText
        text: strings.t("noMatches")
        color: Qt.darker(root.bar.foreground, 1.4)
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  component StationRow: Column {
    id: station
    required property var modelData
    required property int index
    required property PointerMoveGate gate
    readonly property bool current: modelData.id === radio.currentId && radio.active
    readonly property bool selected: root.selectedIndex === index
    readonly property bool favorite: radio.status.favorites.indexOf(modelData.id) >= 0
    readonly property real rowTop: surface.y

    PanelSectionHeader {
      visible: station.modelData.section !== ""
      topPadding: Style.space(station.index === 0 ? 2 : 12)
      bottomPadding: Style.space(4)
      text: visible ? strings.t("group." + station.modelData.section) : ""
      foreground: root.bar.foreground
      fontFamily: root.bar.fontFamily
    }

    CursorSurface {
      id: surface
      objectName: "station-" + station.modelData.id
      width: parent.width
      height: Style.spacing.popupRowHeight
      foreground: root.bar.foreground
      hasCursor: station.selected
      current: station.current

      Text {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(8)
        anchors.right: playingMark.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: station.modelData.name
        color: root.bar.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        font.bold: station.current
        elide: Text.ElideRight
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: function(mouse) { if (station.gate.moved(this, mouse)) root.selectedIndex = station.index }
        onClicked: radio.play(station.modelData.id)
      }

      Text {
        id: playingMark
        anchors.right: star.left
        anchors.rightMargin: Style.space(4)
        anchors.verticalCenter: parent.verticalCenter
        visible: station.current
        textFormat: Text.PlainText
        text: "\u{F057E}"
        color: root.bar.foreground
        opacity: radio.connecting ? 0.45 : 1
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
      }

      PanelActionButton {
        id: star
        objectName: "star-" + station.modelData.id
        anchors.right: parent.right
        anchors.rightMargin: Style.space(3)
        anchors.verticalCenter: parent.verticalCenter
        iconText: station.favorite ? "\u{F04CE}" : "\u{F04D2}"
        tooltipText: station.favorite ? strings.t("favorite.remove") : strings.t("favorite.add")
        foreground: root.bar.foreground
        opacity: station.favorite || station.selected ? 1 : 0.35
        fontFamily: root.bar.fontFamily
        onClicked: root.favorite(station.modelData.id, false)
      }
    }
  }
}
