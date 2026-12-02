import QtQuick

Item {
  id: root
  property Item anchorItem
  property var bar
  property var owner
  property bool open: false
  property Item focusTarget
  property int contentWidth: 540
  property int contentHeight: 600
  function fittedContentWidth(value, maximum) { return Math.min(value, maximum) }
  function fittedContentHeight(value, maximum) { return Math.min(value + 24, maximum) }
  default property alias contentItem: content.data
  width: contentWidth
  height: contentHeight
  visible: open
  Item { id: content; anchors.fill: parent }
}
