import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// One AI agent badge. The same file is in More Layouts (badges on windows) and
// in the Workspace Control edits (badges on workspace numbers), so both look
// alike: a Nerd Font icon in a theme colour, outlined in the theme's
// background so it reads on any window or bar colour underneath.
//   blocked   "!"  waiting for a permission  the theme's warning colour
//   question  "?"  the agent asked something the theme's accent
//   done      ✓    finished                  the theme's green (colors.toml)
//   working   a small dot in the theme's text colour, ringed the same way
Item {
    id: badge

    property string kind: ""
    property int size: 14 // the icon's pixel size

    readonly property bool dot: kind === "working"
    readonly property string glyph: kind === "blocked" ? "\u{F1238}" // md-exclamation_thick
        : kind === "question" ? "\u{F02D6}" // md-help
        : "\u{F0E1E}" // md-check_bold
    readonly property color tint: kind === "blocked" ? Commons.Color.warning
        : kind === "question" ? Commons.Color.accent
        : kind === "done" ? green : Commons.Color.foreground

    // The shell has no green of its own: read it from the theme, again
    // whenever the theme changes.
    property color green: "#75c98b"
    FileView {
        id: themeColors
        path: Commons.Color.currentThemePath + "/colors.toml"
        printErrors: false
        onLoaded: {
            var match = String(text()).match(/^\s*green\s*=\s*"(#[0-9a-fA-F]{6,8})"/m);
            if (match)
                badge.green = match[1];
        }
    }
    Connections {
        target: Commons.Color
        function onBackgroundChanged() {
            themeColors.reload();
        }
        function onAccentChanged() {
            themeColors.reload();
        }
    }

    // The outline: the glyph drawn in the background colour at every offset
    // within this radius, behind the glyph itself.
    readonly property int ring: Math.max(1, Math.round(size * 0.08))
    readonly property var offsets: {
        var list = [];
        for (var dx = -ring; dx <= ring; dx++) {
            for (var dy = -ring; dy <= ring; dy++) {
                if ((dx || dy) && dx * dx + dy * dy <= ring * ring + 1)
                    list.push([dx, dy]);
            }
        }
        return list;
    }

    width: dot ? Math.max(6, Math.round(size * 0.5)) : size
    height: width

    Rectangle {
        visible: badge.dot
        anchors.fill: parent
        radius: width / 2
        color: badge.tint
        border.width: badge.ring
        border.color: Commons.Color.background
    }

    Repeater {
        model: badge.dot ? [] : badge.offsets
        Text {
            required property var modelData
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: modelData[0]
            anchors.verticalCenterOffset: modelData[1]
            textFormat: Text.PlainText
            text: badge.glyph
            color: Commons.Color.background
            font.family: Style.font.family
            font.pixelSize: badge.size
        }
    }

    Text {
        visible: !badge.dot
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: badge.glyph
        color: badge.tint
        font.family: Style.font.family
        font.pixelSize: badge.size
    }
}
