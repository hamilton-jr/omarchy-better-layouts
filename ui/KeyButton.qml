import QtQuick
import qs.Commons
import qs.Commons as Commons

// A button for the welcome card (Welcome.qml), shaped like a key you press:
// a face over a darker edge below it and to its right, as if lit from the
// top left, that it sinks into when pressed, lighter under the
// mouse, a ring while the keyboard's cursor is on it. Primary: filled with
// the accent (Let's Go, Apply Changes); otherwise only outlined (Quit). An
// optional icon, in its own font, goes before the text.
Item {
  id: root

  property string text: ""
  property string icon: ""
  property string iconFont: ""
  property bool primary: true
  property bool hasCursor: false
  // The width it's given; the text decides it otherwise.
  property real minWidth: 0
  property color accent: Commons.Color.accent
  property color foreground: Commons.Color.popups.text

  signal clicked()
  signal hovered()

  // a toward b by t (0 to 1): to dim a colour toward the theme's background,
  // so it dims on a light theme as on a dark one (Qt.darker would make dark
  // text darker still).
  function mix(a, b, t) {
    return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
  }

  readonly property bool hot: hasCursor || mouse.containsMouse
  readonly property real depth: Style.space(4)
  readonly property real radius: Style.cornerRadius > 0 ? Style.space(10) : 0
  readonly property color ink: primary ? Commons.Color.popups.background : (hot ? root.accent : root.foreground)

  // Its width for its own text, to size a column of them alike.
  readonly property real naturalWidth: label.implicitWidth + Style.space(44)
  implicitWidth: Math.max(minWidth, naturalWidth + depth)
  implicitHeight: label.implicitHeight + Style.space(26) + depth

  // The edge under the key and on its right.
  Rectangle {
    anchors.fill: parent
    anchors.topMargin: root.depth
    anchors.leftMargin: root.depth
    radius: root.radius
    color: root.primary ? Qt.darker(root.accent, 1.8) : root.mix(root.foreground, Commons.Color.popups.background, 0.62)
  }

  Rectangle {
    width: parent.width - root.depth
    height: parent.height - root.depth
    x: mouse.pressed ? root.depth : 0
    y: mouse.pressed ? root.depth : 0
    radius: root.radius
    color: root.primary ? (root.hot ? Qt.lighter(root.accent, 1.12) : root.accent) : Commons.Color.popups.background
    border.width: root.primary ? (root.hasCursor ? Math.max(2, Style.normalBorderWidth * 2) : 0) : (root.hasCursor ? Math.max(2, Style.normalBorderWidth * 2) : Math.max(1, Style.normalBorderWidth))
    border.color: root.primary ? root.foreground : (root.hot ? root.accent : root.mix(root.foreground, Commons.Color.popups.background, 0.45))

    Behavior on color { ColorAnimation { duration: Style.duration(100) } }
    Behavior on x { NumberAnimation { duration: Style.duration(60) } }
    Behavior on y { NumberAnimation { duration: Style.duration(60) } }

    Row {
      id: label
      anchors.centerIn: parent
      spacing: Style.space(12)

      Text {
        visible: root.icon !== ""
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.icon
        color: root.ink
        font.family: root.iconFont
        font.pixelSize: Style.font.title * 1.3
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.text
        color: root.ink
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.bold: true
      }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
    onContainsMouseChanged: {
      if (containsMouse)
        root.hovered()
    }
  }
}
