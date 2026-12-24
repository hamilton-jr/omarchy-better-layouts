import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A question row for the welcome card (Welcome.qml): the look of Omarchy's
// Toggle (qs.Ui), a one-line question centred in the room left of the
// answer, and the answer on the right, three ways at once: the switch
// filled with the accent colour (or only outlined), YES or NO beside it, and
// the question bright or dimmed. A small ? box at the end shows the hint
// while it's open (a click on it, or the ? key, opens and closes it). labelSize lets the card give every row the
// size its longest question needs; textRoom is the room a question has.
BorderSurface {
  id: root

  property string label: ""
  property real labelSize: Style.font.subtitle
  // More about the question, shown under the row while hintOpen.
  property string hint: ""
  property bool hintOpen: false
  // The width the hint may take, centred on it from the row's left edge:
  // wider than the row when the card has room beside it.
  property real hintRoom: width
  // The scale the card draws the row at, so the hint matches it.
  property real hintScale: 1
  property bool checked: false
  property bool hasCursor: false
  property bool rounded: Style.cornerRadius > 0
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent

  signal clicked()
  signal hintClicked()
  signal hovered(bool isHovered)

  readonly property bool _hot: hasCursor || mouse.containsMouse
  readonly property real _helpRoom: hint !== "" ? help.width + Style.space(12) : 0
  readonly property real _side: stateLabel.width + track.width + _helpRoom + Style.space(10) + Style.spacing.rowPaddingX * 2
  readonly property color _dim: Qt.darker(foreground, 1.5)
  readonly property color _dimmer: Qt.darker(foreground, 2.2)
  readonly property real textRoom: width - borderLeft - borderRight - Style.spacing.rowPaddingX - _side

  implicitHeight: Math.max(46, content.implicitHeight + Style.spacing.huge)
  implicitWidth: Style.space(240)
  radius: Style.cornerRadius
  color: Style.controlFill(false, _hot, foreground, accent)
  borderSpec: Border.controlSpec(_hot ? "hover-cursor" : "normal", foreground, accent)

  Behavior on color { ColorAnimation { duration: Style.duration(100) } }

  Item {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.borderLeft + Style.spacing.rowPaddingX
    anchors.rightMargin: root.borderRight + root._side
    anchors.verticalCenter: parent.verticalCenter
    implicitHeight: question.implicitHeight

    Text {
      id: question
      width: parent.width
      textFormat: Text.PlainText
      text: root.label
      color: root.checked ? root.foreground : root._dim
      font.family: Style.font.family
      font.pixelSize: root.labelSize
      elide: Text.ElideRight
      horizontalAlignment: Text.AlignHCenter
    }
  }

  // YES or NO, in the accent colour for YES.
  Text {
    id: stateLabel
    anchors.right: track.left
    anchors.rightMargin: Style.space(10)
    anchors.verticalCenter: parent.verticalCenter
    width: offMetrics.advanceWidth > onMetrics.advanceWidth ? Math.ceil(offMetrics.advanceWidth) : Math.ceil(onMetrics.advanceWidth)
    horizontalAlignment: Text.AlignRight
    textFormat: Text.PlainText
    text: root.checked ? "YES" : "NO"
    color: root.checked ? root.accent : root._dimmer
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    font.bold: true
  }
  TextMetrics { id: onMetrics; font: stateLabel.font; text: "YES" }
  TextMetrics { id: offMetrics; font: stateLabel.font; text: "NO" }

  // The switch, drawn here: filled with the accent and the knob on the
  // right when on; only outlined, knob on the left, when off. The row owns
  // the click, so this only shows the state.
  Rectangle {
    id: track
    anchors.right: parent.right
    anchors.rightMargin: root.borderRight + Style.spacing.rowPaddingX + root._helpRoom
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

  // The ? box, square like the switch is tall: outlined, in the accent
  // colour on hover, filled with it while its hint is open. Above the row's
  // own MouseArea, so a click here doesn't flip the answer.
  Rectangle {
    id: help
    visible: root.hint !== ""
    anchors.right: parent.right
    anchors.rightMargin: root.borderRight + Style.spacing.rowPaddingX
    anchors.verticalCenter: parent.verticalCenter
    width: track.height
    height: width
    radius: root.rounded ? Style.space(4) : 0
    color: root.hintOpen ? root.accent : "transparent"
    border.width: Math.max(1, Style.normalBorderWidth)
    border.color: root.hintOpen || helpMouse.containsMouse ? root.accent : root._dimmer

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "?"
      color: root.hintOpen ? Commons.Color.popups.background : (helpMouse.containsMouse ? root.accent : root._dim)
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      font.bold: true
    }

    MouseArea {
      id: helpMouse
      // A little more than the box, easier to hit.
      anchors.fill: parent
      anchors.margins: -Style.space(4)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.hintClicked()
    }
  }

  PanelToolTip {
    visible: root.hint !== "" && root.hintOpen
    text: root.hint
    fontSize: Style.font.bodySmall * root.hintScale
    // The tooltip is drawn unscaled, its place in the row's (scaled) units.
    width: Math.min(implicitWidth, root.hintRoom * 0.94 * root.hintScale)
    // Opened by a click, so at once.
    delay: 0
    // Solid, so the row under it doesn't show through.
    panelBackground: Commons.Color.popups.background
    panelBorder: root.accent
    x: Math.round((root.hintRoom - width / root.hintScale) / 2)
    y: root.height + Style.space(4)
  }

  HoverHandler {
    onHoveredChanged: root.hovered(hovered)
  }
}
