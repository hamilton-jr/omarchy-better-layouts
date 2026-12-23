import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A switch row for the welcome card (Welcome.qml): the look of Omarchy's
// Toggle (qs.Ui), with the title and description centred on the row. The
// switch sits on the right, and as much room is kept free on the left, so
// the text is centred on the card like the title above it. On or off shows
// three ways: the switch filled with the accent colour (or only outlined),
// the word ON or OFF beside it, and the row's text bright or dimmed.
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
  readonly property real _side: stateLabel.width + track.width + Style.space(10) + Style.spacing.rowPaddingX * 2
  readonly property color _dim: Qt.darker(foreground, 1.5)
  readonly property color _dimmer: Qt.darker(foreground, 2.2)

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
      color: root.checked ? root.foreground : root._dim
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
      color: root.checked ? root._dim : root._dimmer
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      horizontalAlignment: Text.AlignHCenter
      width: parent.width
    }
  }

  // ON or OFF, in the accent colour when on.
  Text {
    id: stateLabel
    anchors.right: track.left
    anchors.rightMargin: Style.space(10)
    anchors.verticalCenter: parent.verticalCenter
    width: offMetrics.advanceWidth > onMetrics.advanceWidth ? Math.ceil(offMetrics.advanceWidth) : Math.ceil(onMetrics.advanceWidth)
    horizontalAlignment: Text.AlignRight
    textFormat: Text.PlainText
    text: root.checked ? "ON" : "OFF"
    color: root.checked ? root.accent : root._dimmer
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    font.bold: true
  }
  TextMetrics { id: onMetrics; font: stateLabel.font; text: "ON" }
  TextMetrics { id: offMetrics; font: stateLabel.font; text: "OFF" }

  // The switch, drawn here: filled with the accent and the knob on the
  // right when on; only outlined, knob on the left, when off. The row owns
  // the click, so this only shows the state.
  Rectangle {
    id: track
    anchors.right: parent.right
    anchors.rightMargin: root.borderRight + Style.spacing.rowPaddingX
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(40)
    height: Style.space(20)
    radius: root.rounded ? height / 2 : 0
    color: root.checked ? root.accent : "transparent"
    border.width: Math.max(1, Style.normalBorderWidth)
    border.color: root.checked ? root.accent : root._dimmer

    Behavior on color { ColorAnimation { duration: Style.duration(120) } }

    Rectangle {
      id: knob
      readonly property real inset: Style.space(3)
      width: parent.height - 2 * inset
      height: width
      radius: root.rounded ? width / 2 : 0
      anchors.verticalCenter: parent.verticalCenter
      x: root.checked ? parent.width - width - inset : inset
      color: root.checked ? Commons.Color.popups.background : root._dimmer

      Behavior on x { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }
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
