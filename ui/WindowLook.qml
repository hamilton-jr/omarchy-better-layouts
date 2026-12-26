import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// How a window put away looks, for the bubbles (MinimizedShelf.qml) and the
// tabs of the hidden ones (HiddenList.qml): the title bars' colours from the
// theme, and the rounding and borders Hyprland gives a window. The theme is
// followed by itself; Hyprland's part is asked for with read().
Item {
    id: look

    property color barColor: Commons.Color.background
    property color textColor: Commons.Color.foreground
    readonly property color hoverColor: Qt.tint(barColor, Qt.rgba(textColor.r, textColor.g, textColor.b, 0.14))
    readonly property color pressColor: Qt.tint(barColor, Qt.rgba(textColor.r, textColor.g, textColor.b, 0.26))

    // Hyprland's window rounding and borders (the first colour of each, when it
    // is a gradient), without focus and with it.
    property int rounding: 0
    property int borderSize: 0
    property color borderColor: "transparent"
    property color activeBorder: Commons.Color.accent
    // Omarchy's title bars (hyprbars), drawn above a floating window's box.
    property int titleBarHeight: 30

    // "aa595959 0deg" (AARRGGBB, then more colours and an angle) as a colour.
    function hyprColor(value) {
        var match = String(value || "").match(/^\s*(?:0x)?([0-9a-fA-F]{8})\b/);
        return match ? "#" + match[1] : "transparent";
    }

    Process {
        id: lookProcess
        command: ["bash", "-c", "for o in decoration:rounding general:border_size general:col.inactive_border plugin:hyprbars:bar_height general:col.active_border; do hyprctl getoption \"$o\" -j | tr -d '\\n'; echo; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = String(text || "").split("\n");
                try {
                    look.rounding = Math.max(0, JSON.parse(lines[0]).int || 0);
                } catch (error) {}
                try {
                    look.borderSize = Math.max(0, JSON.parse(lines[1]).int || 0);
                } catch (error) {}
                try {
                    var border = JSON.parse(lines[2]);
                    look.borderColor = look.hyprColor(border.gradient || border.str || "");
                } catch (error) {}
                try {
                    look.titleBarHeight = Math.max(0, JSON.parse(lines[3]).int || 0);
                } catch (error) {}
                try {
                    var active = JSON.parse(lines[4]);
                    look.activeBorder = look.hyprColor(active.gradient || active.str || "");
                } catch (error) {}
            }
        }
    }

    function read() {
        if (!lookProcess.running)
            lookProcess.running = true;
    }

    FileView {
        id: themeColors
        path: Commons.Color.currentThemePath ? Commons.Color.currentThemePath + "/colors.toml" : ""
        printErrors: false
        onLoaded: {
            var colors = {};
            String(text()).split("\n").forEach(function (line) {
                var match = line.match(/^\s*([A-Za-z_]+)\s*=\s*"(#[0-9A-Fa-f]{6})"/);
                if (match)
                    colors[match[1]] = match[2];
            });
            var background = colors.background || String(Commons.Color.background);
            var bar = colors.lighter_background;
            if (!bar || bar.toLowerCase() === background.toLowerCase())
                bar = colors.selection || background;
            look.barColor = bar;
            look.textColor = colors.foreground || Commons.Color.foreground;
        }
    }

    Connections {
        target: Commons.Color
        function onBackgroundChanged() { themeColors.reload(); }
        function onForegroundChanged() { themeColors.reload(); }
    }
}
