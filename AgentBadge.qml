import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// One AI agent badge. The same file is in More Layouts (badges on windows) and
// in the Workspace Control edits (badges on workspace numbers), so both look
// alike: a circle in the theme's colours with a Nerd Font icon, ringed in the
// theme's background.
//   done     the theme's green (colors.toml), a check
//   blocked  the theme's warning colour (its yellow), an exclamation mark
//   working  a small plain dot in the theme's text colour
Rectangle {
    id: badge

    property string kind: ""
    property int size: 14

    readonly property bool dot: kind === "working"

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

    width: dot ? Math.max(6, Math.round(size * 0.55)) : size
    height: width
    radius: width / 2
    color: kind === "blocked" ? Commons.Color.warning : kind === "done" ? green : Commons.Color.foreground
    border.width: Math.max(1, Math.round(size / 12))
    border.color: Commons.Color.background

    Text {
        anchors.centerIn: parent
        visible: !badge.dot
        textFormat: Text.PlainText
        // md-exclamation_thick, md-check_bold
        text: badge.kind === "blocked" ? "\u{F1238}" : "\u{F0E1E}"
        color: Commons.Color.background
        font.family: Style.font.family
        font.pixelSize: Math.round(badge.size * 0.64)
    }
}
