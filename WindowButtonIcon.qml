import QtQuick

// One icon of WindowButtons.qml, drawn in thin strokes like the shapes on
// Omarchy's title bar: close (×), maximize (□) and minimize (−), and float
// (⧉, two overlapping squares: a tiled window let go).
Item {
    id: icon

    property string kind: "close"
    property color color: "white"
    property color background: "black" // the button's, to hide the back square
    readonly property real stroke: 1.5
    readonly property int box: 10

    width: box + 2
    height: box + 2

    // close: a thin cross
    Repeater {
        model: icon.kind === "close" ? [45, -45] : []
        Rectangle {
            required property var modelData
            anchors.centerIn: parent
            width: icon.box + 2
            height: icon.stroke
            antialiasing: true
            color: icon.color
            rotation: modelData
        }
    }

    // minimize: a bar
    Rectangle {
        visible: icon.kind === "minimize"
        anchors.centerIn: parent
        width: icon.box
        height: icon.stroke
        color: icon.color
    }

    // maximize: a square
    Rectangle {
        visible: icon.kind === "maximize"
        anchors.centerIn: parent
        width: icon.box
        height: icon.box
        color: "transparent"
        border.width: icon.stroke
        border.color: icon.color
    }

    // float: a square in front of another
    Item {
        visible: icon.kind === "float"
        anchors.fill: parent

        Rectangle {
            x: 3
            y: 0
            width: icon.box - 2
            height: icon.box - 2
            color: "transparent"
            border.width: icon.stroke
            border.color: icon.color
        }
        Rectangle {
            x: 0
            y: 3
            width: icon.box - 2
            height: icon.box - 2
            color: icon.background
            border.width: icon.stroke
            border.color: icon.color
        }
    }
}
