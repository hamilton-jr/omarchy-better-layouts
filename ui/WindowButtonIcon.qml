import QtQuick

// One icon of WindowButtons.qml, drawn in thin strokes like the shapes on
// Omarchy's title bar: close (×), maximize (□) and minimize (−), float
// (⧉, two overlapping squares: a tiled window let go), and move (✥, a cross
// with an arrowhead at each end).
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

    // move: a cross with an arrowhead at each end
    Canvas {
        id: moveIcon
        visible: icon.kind === "move"
        anchors.fill: parent
        onPaint: {
            var ctx = getContext("2d");
            var w = width, h = height, c = w / 2, m = h / 2, a = 2.5, e = 0.75;
            ctx.reset();
            ctx.strokeStyle = icon.color;
            ctx.lineWidth = icon.stroke;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.beginPath();
            ctx.moveTo(c, e); ctx.lineTo(c, h - e);
            ctx.moveTo(e, m); ctx.lineTo(w - e, m);
            ctx.moveTo(c - a, e + a); ctx.lineTo(c, e); ctx.lineTo(c + a, e + a);
            ctx.moveTo(c - a, h - e - a); ctx.lineTo(c, h - e); ctx.lineTo(c + a, h - e - a);
            ctx.moveTo(e + a, m - a); ctx.lineTo(e, m); ctx.lineTo(e + a, m + a);
            ctx.moveTo(w - e - a, m - a); ctx.lineTo(w - e, m); ctx.lineTo(w - e - a, m + a);
            ctx.stroke();
        }
        Connections {
            target: icon
            function onColorChanged() { moveIcon.requestPaint(); }
            function onKindChanged() { moveIcon.requestPaint(); }
        }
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
