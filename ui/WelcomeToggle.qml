import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A question row for the welcome card (Welcome.qml), without a frame, all
// of it from the left and close together: a small ? box that shows the hint
// while it's open (a click on it, or the ? key, opens and closes it), the
// question, then the answer, three ways at once (the switch filled with the
// accent colour or only outlined, YES or NO after it, the question bright or
// dimmed), or radio boxes for a choice of three. The card gives every row
// the same rowWidth, so their fills match. Under the mouse or the keyboard's
// cursor, a faint fill marks the row.
//
// With chipText, the question shows a small picture of the bar button in
// it: label, then the button as the bar draws it (its text and its icon
// turned half round), then labelAfter.
Item {
  id: root

  property string label: ""
  property real labelSize: Style.font.subtitle
  readonly property real naturalLabelWidth: chipText !== "" ? withChip.implicitWidth : question.implicitWidth
  // The bar button's picture in the question (see above).
  property string chipText: ""
  property string chipIcon: ""
  property string labelAfter: ""
  // More about the question, shown under the row while hintOpen.
  property string hint: ""
  property bool hintOpen: false
  // The width the hint may take, and where it starts left of the row: the
  // hint is centred on it.
  property real hintRoom: width
  property real hintLeft: 0
  // The scale the card draws the row at, so the hint matches it.
  property real hintScale: 1
  property bool checked: false
  // The answer's word, when not YES or NO (a third answer), and every word
  // the row can show, so the column is as wide as the widest.
  property string stateText: ""
  property var stateTexts: ["YES", "NO"]
  // A choice of more than two (radio buttons) in place of the switch: the
  // options' words, and which one is chosen. optionClicked says which was
  // clicked.
  property var options: []
  property int selected: 0
  // The answer's room (the widest word, so a flip doesn't change it).
  readonly property real naturalAnswerWidth: options.length > 0 ? radio.implicitWidth
    : track.width + Style.space(10) + Math.ceil(stateMetrics.widest)
  // The row's own width, and the one the card gives it (the widest row's).
  readonly property real naturalRowWidth: _answerX + naturalAnswerWidth + _pad
  property real rowWidth: naturalRowWidth
  property bool hasCursor: false
  property bool rounded: Style.cornerRadius > 0
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property color background: Commons.Color.popups.background

  signal clicked()
  signal hintClicked()
  signal optionClicked(int index)
  signal hovered(bool isHovered)

  readonly property bool _hot: hasCursor || mouse.containsMouse
  readonly property real _pad: Style.space(10)
  readonly property color _dim: mix(foreground, background, 0.35)
  readonly property color _dimmer: mix(foreground, background, 0.55)
  // a toward b by t (0 to 1): to dim a colour toward the theme's background,
  // so it dims on a light theme as on a dark one (Qt.darker would make dark
  // text darker still).
  function mix(a, b, t) {
    return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
  }

  readonly property real _helpRoom: hint !== "" ? Style.space(12) + help.width : 0
  // Where the question starts, for a line under the row to line up with it.
  readonly property real labelX: _pad + _helpRoom
  // Where the answer starts: a little after the question.
  readonly property real _answerX: _pad + _helpRoom + naturalLabelWidth + Style.space(20)
  implicitWidth: rowWidth
  implicitHeight: Math.max(Style.space(38), question.implicitHeight + Style.space(14))

  // The faint fill under the mouse or the cursor, the row's only outline.
  Rectangle {
    anchors.fill: parent
    radius: Style.cornerRadius
    color: root.foreground
    opacity: root._hot ? 0.07 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(100) } }
  }

  Text {
    id: question
    visible: root.chipText === ""
    anchors.left: parent.left
    anchors.leftMargin: root._pad + root._helpRoom
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: root.label
    color: root.checked ? root.foreground : root._dim
    font.family: Style.font.family
    font.pixelSize: root.labelSize
  }

  // The question with the bar button's picture in it.
  Row {
    id: withChip
    visible: root.chipText !== ""
    x: root._pad + root._helpRoom
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(8)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.label
      color: question.color
      font.family: Style.font.family
      font.pixelSize: root.labelSize
    }

    // The button, framed like a key cap so it reads as a picture of one.
    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: chipRow.implicitWidth + Style.space(16)
      height: chipRow.implicitHeight + Style.space(8)
      radius: Style.cornerRadius > 0 ? Style.space(4) : 0
      color: Commons.Color.popups.background
      border.width: Math.max(1, Style.normalBorderWidth)
      border.color: root.checked ? root._dim : root._dimmer

      Row {
        id: chipRow
        anchors.centerIn: parent
        spacing: Style.space(6)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.chipText
          color: question.color
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.chipIcon
          rotation: 180
          color: question.color
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.labelAfter
      color: question.color
      font.family: Style.font.family
      font.pixelSize: root.labelSize
    }
  }

  // YES or NO after the switch, in the accent colour for YES.
  Text {
    id: stateLabel
    visible: root.options.length === 0
    anchors.left: track.right
    anchors.leftMargin: Style.space(10)
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: root.stateText !== "" ? root.stateText : (root.checked ? "YES" : "NO")
    color: root.checked ? root.accent : root._dimmer
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    font.bold: true
  }
  Item {
    id: stateMetrics
    readonly property real widest: {
      var w = 0;
      for (var i = 0; i < stateMeasure.count; i++) {
        var item = stateMeasure.itemAt(i);
        if (item)
          w = Math.max(w, item.implicitWidth);
      }
      return w;
    }
    Repeater {
      id: stateMeasure
      model: root.stateTexts
      delegate: Text {
        required property var modelData
        visible: false
        textFormat: Text.PlainText
        text: modelData
        font: stateLabel.font
      }
    }
  }

  // The switch, drawn here: filled with the accent and the knob on the
  // right when on; only outlined, knob on the left, when off. The row owns
  // the click, so this only shows the state.
  Rectangle {
    id: track
    visible: root.options.length === 0
    x: root._answerX
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(40)
    height: Style.space(20)
    radius: root.rounded ? height / 2 : 0
    color: root.checked ? root.accent : "transparent"
    border.width: Math.max(1, Style.normalBorderWidth)
    border.color: root.checked ? root.accent : root._dimmer

    Behavior on color { ColorAnimation { duration: Style.duration(120) } }

    Rectangle {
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

  // The options, each a small square and its word: the chosen one filled
  // with the accent colour and its word in it, the others outlined and dim.
  // Above the row's own MouseArea, so a click picks that option.
  Row {
    id: radio
    visible: root.options.length > 0
    x: root._answerX
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(16)

    Repeater {
      model: root.options

      Item {
        id: option
        required property var modelData
        required property int index
        readonly property bool chosen: index === root.selected
        implicitWidth: box.width + Style.space(7) + word.implicitWidth
        implicitHeight: Math.max(box.height, word.implicitHeight)

        Rectangle {
          id: box
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(14)
          height: width
          radius: root.rounded ? Style.space(3) : 0
          color: option.chosen ? root.accent : "transparent"
          border.width: Math.max(1, Style.normalBorderWidth)
          border.color: option.chosen ? root.accent : (optionMouse.containsMouse ? root._dim : root._dimmer)
          Behavior on color { ColorAnimation { duration: Style.duration(100) } }
        }
        Text {
          id: word
          anchors.left: box.right
          anchors.leftMargin: Style.space(7)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: option.modelData
          color: option.chosen ? root.accent : (optionMouse.containsMouse ? root._dim : root._dimmer)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }
        MouseArea {
          id: optionMouse
          anchors.fill: parent
          anchors.margins: -Style.space(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.optionClicked(option.index)
        }
      }
    }
  }

  // The ? box, square like the switch is tall: outlined, in the accent
  // colour on hover, filled with it while its hint is open. Above the row's
  // own MouseArea, so a click here doesn't flip the answer.
  Rectangle {
    id: help
    visible: root.hint !== ""
    anchors.left: parent.left
    anchors.leftMargin: root._pad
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
    width: Math.min(implicitWidth, root.hintRoom * 0.98 * root.hintScale)
    // Opened by a click, so at once.
    delay: 0
    // Solid, so the row under it doesn't show through.
    panelBackground: Commons.Color.popups.background
    panelBorder: root.accent
    x: Math.round((root.hintRoom - width / root.hintScale) / 2 - root.hintLeft)
    y: root.height + Style.space(4)
  }

  HoverHandler {
    onHoveredChanged: root.hovered(hovered)
  }
}
