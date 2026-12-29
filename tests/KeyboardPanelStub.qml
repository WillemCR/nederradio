import QtQuick
import qs.Commons
import qs.Commons as Commons

// Stands in for Ui.KeyboardPanel in the tests. The real one is a layer
// surface, which needs the compositor and takes the keyboard from the user.
// This one draws the same card inside the test's offscreen window.
Item {
  id: root
  property Item anchorItem: null
  property var owner: null
  property var bar: null
  property bool open: false
  property Item focusTarget: null
  property Component content: null
  property real contentWidth: 0
  property real contentHeight: 0
  readonly property Item loadedContent: loader.item
  function fittedContentWidth(width) { return width }
  function fittedContentHeight(height) { return height + card.contentTopInset + card.contentBottomInset }

  parent: anchorItem ? anchorItem.Window.contentItem : null
  x: 20
  y: 60
  visible: open
  onOpenChanged: if (open) Qt.callLater(function() { if (root.focusTarget) root.focusTarget.forceActiveFocus() })

  BorderSurface {
    id: card
    objectName: "card"
    width: root.contentWidth
    height: root.contentHeight
    color: Commons.Color.popups.background
    // Flat: offscreen, a theme's gradient border paints over the content.
    borderSpec: Border.flat(Commons.Color.popups.border, Math.max(1, Style.space(2)))
    padding: Style.spacing.popupPadding
    radius: Style.cornerRadius

    Loader {
      id: loader
      x: card.contentLeftInset
      y: card.contentTopInset
      width: card.width - card.contentLeftInset - card.contentRightInset
      height: card.height - card.contentTopInset - card.contentBottomInset
      focus: true
      active: root.open || item !== null
      sourceComponent: root.content
    }
  }
}
