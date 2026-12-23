import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A switch row for the welcome card (Welcome.qml): the look of Omarchy's
// Toggle (qs.Ui), with the title and description centred on the row. The
// switch sits on the right, and as much room is kept free on the left, so
// the text is centred on the card like the title above it.
BorderSurface {
  id: root

  property string label: ""
  property string description: ""
  property bool checked: false
  property bool hasCursor: false
  property bool rounded: Style.cornerRadius > 0
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent

  signal clicked()
  signal hovered(bool isHovered)

  readonly property bool _hot: hasCursor || mouse.containsMouse
  readonly property real _side: track.width + Style.spacing.rowPaddingX * 2

  implicitHeight: Math.max(54, content.implicitHeight + Style.spacing.huge)
  implicitWidth: Style.space(240)
  radius: Style.cornerRadius
  color: Style.controlFill(false, _hot, foreground, accent)
  borderSpec: Border.controlSpec(_hot ? "hover-cursor" : "normal", foreground, accent)

  Behavior on color { ColorAnimation { duration: Style.duration(100) } }

  Column {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.borderLeft + root._side
    anchors.rightMargin: root.borderRight + root._side
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.spacing.xs

    Text {
      textFormat: Text.PlainText
      text: root.label
      color: root.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.subtitle
      font.bold: true
      elide: Text.ElideRight
      horizontalAlignment: Text.AlignHCenter
      width: parent.width
    }

    Text {
      textFormat: Text.PlainText
      visible: root.description !== ""
      text: root.description
      color: Qt.darker(root.foreground, 1.5)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      horizontalAlignment: Text.AlignHCenter
      width: parent.width
    }
  }

  // The row owns the click, so the switch only shows the state.
  ToggleSwitch {
    id: track
    anchors.right: parent.right
    anchors.rightMargin: root.borderRight + Style.spacing.rowPaddingX
    anchors.verticalCenter: parent.verticalCenter
    checked: root.checked
    rounded: root.rounded
    foreground: root.foreground
    accent: root.accent
    interactive: false
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }

  HoverHandler {
    onHoveredChanged: root.hovered(hovered)
  }
}
