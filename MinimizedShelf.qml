import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The shelf of minimized loose windows: a window that was floating when it was
// minimized (let loose with SUPER + T or the window buttons, or one of Float's)
// waits as a small tab in the bottom-right corner of its workspace's monitor,
// with its app's icon and its title. The tabs stack upwards, the first one
// minimized at the bottom, in a column no wider than 240 px, so however many
// there are they never reach the dock in the middle of the bottom edge (they
// share its layer, and the shell doesn't tell where the dock is). The
// bottom-left corner is left free for what matters more there; with the dock
// on the right edge, they stack in the bottom-left corner instead.
//
// A click brings a window back where SUPER + T lets a window loose (the
// middle, at Float's size), in front and focused (hypr/float.lua, restore).
// The dock still lists it too.
//
// Only the tabs of the workspace in view are shown, and none behind a
// fullscreen window. Tiled windows minimized go back through the dock, as
// before.
//
// Nothing polls: windows are asked of Hyprland after a window event.
Item {
    id: shelf

    readonly property string minimizedWorkspace: "special:minimized"
    readonly property string fromTag: "omarchy-minimized-from-"

    // Omarchy's title bar: 30 high, 10 padding, its colours.
    readonly property int tabHeight: 30
    readonly property int tabPadding: 10
    readonly property int iconSize: 16
    readonly property int tabMaxWidth: 240
    readonly property int edgeGap: 10
    readonly property int tabGap: 6

    // Omarchy's dock position (shell.json), to keep out of its way.
    property string dockPosition: "bottom"
    readonly property bool onRight: dockPosition !== "right"

    FileView {
        id: shellConfig
        path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var value = JSON.parse(String(text() || "{}"));
                shelf.dockPosition = value && value.dock && value.dock.position ? String(value.dock.position) : "bottom";
            } catch (error) {
                shelf.dockPosition = "bottom";
            }
        }
    }

    property color barColor: Commons.Color.background
    property color textColor: Commons.Color.foreground
    readonly property color hoverColor: Qt.tint(barColor, Qt.rgba(textColor.r, textColor.g, textColor.b, 0.14))
    readonly property color pressColor: Qt.tint(barColor, Qt.rgba(textColor.r, textColor.g, textColor.b, 0.26))

    // A tab looks like a window put away: Hyprland's rounding and the border
    // of a window without focus (its first colour, when it is a gradient),
    // read again whenever Hyprland reloads its config or the tabs show up.
    property int rounding: 0
    property int borderSize: 0
    property color borderColor: "transparent"

    // "aa595959 0deg" (AARRGGBB, then more colours and an angle) as a colour.
    function hyprColor(value) {
        var match = String(value || "").match(/^\s*(?:0x)?([0-9a-fA-F]{8})\b/);
        return match ? "#" + match[1] : "transparent";
    }

    Process {
        id: lookProcess
        command: ["bash", "-c", "for o in decoration:rounding general:border_size general:col.inactive_border; do hyprctl getoption \"$o\" -j | tr -d '\\n'; echo; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = String(text || "").split("\n");
                try {
                    shelf.rounding = Math.max(0, JSON.parse(lines[0]).int || 0);
                } catch (error) {}
                try {
                    shelf.borderSize = Math.max(0, JSON.parse(lines[1]).int || 0);
                } catch (error) {}
                try {
                    var border = JSON.parse(lines[2]);
                    shelf.borderColor = shelf.hyprColor(border.gradient || border.str || "");
                } catch (error) {}
            }
        }
    }

    function readLook() {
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
            shelf.barColor = bar;
            shelf.textColor = colors.foreground || Commons.Color.foreground;
        }
    }

    Connections {
        target: Commons.Color
        function onBackgroundChanged() { themeColors.reload(); }
        function onForegroundChanged() { themeColors.reload(); }
    }

    // The workspace a minimized window came from, by Omarchy's tag, or -1.
    function fromWorkspace(info) {
        var tags = info && info.tags ? info.tags : [];
        for (var i = 0; i < tags.length; i++) {
            var match = String(tags[i]).match(/^omarchy-minimized-from-(\d+)\*?$/);
            if (match)
                return parseInt(match[1], 10);
        }
        return -1;
    }

    // Every minimized window that was floating, with where it came from.
    readonly property var minimized: {
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var toplevel = all[i];
            var info = toplevel ? toplevel.lastIpcObject : null;
            if (!info || !info.floating || !toplevel.workspace || toplevel.workspace.name !== minimizedWorkspace)
                continue;
            var from = fromWorkspace(info);
            if (from > 0)
                list.push({ toplevel: toplevel, from: from });
        }
        return list;
    }

    function iconFor(toplevel) {
        var appId = toplevel && toplevel.wayland ? String(toplevel.wayland.appId || "") : "";
        var entry = appId ? DesktopEntries.heuristicLookup(appId) : null;
        var names = [];
        if (entry && entry.icon)
            names.push(entry.icon);
        if (appId)
            names.push(appId);
        if (appId.indexOf("org.omarchy.") === 0)
            names.push(appId.slice("org.omarchy.".length), "omarchy");
        for (var i = 0; i < names.length; i++) {
            var path = Quickshell.iconPath(names[i], true);
            if (path.length > 0)
                return path;
        }
        return Quickshell.iconPath("application-x-executable", true);
    }

    function titleFor(toplevel) {
        var title = toplevel ? String(toplevel.title || "") : "";
        if (title)
            return title;
        var entry = toplevel && toplevel.wayland ? DesktopEntries.heuristicLookup(toplevel.wayland.appId) : null;
        return entry ? entry.name : (toplevel && toplevel.wayland ? String(toplevel.wayland.appId || "") : "");
    }

    function restore(toplevel) {
        var selector = "address:0x" + String(toplevel.address).replace(/^0x/, "");
        Quickshell.execDetached(["hyprctl", "eval",
            "if better_layouts and better_layouts.float and better_layouts.float.restore then better_layouts.float.restore(\"" + selector + "\") end"]);
    }

    Timer {
        id: refreshNow
        interval: 30
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
            Hyprland.refreshToplevels();
        }
    }

    readonly property var windowEvents: ({
            "openwindow": true,
            "closewindow": true,
            "movewindowv2": true,
            "windowtitlev2": true,
            "workspacev2": true,
            "focusedmonv2": true,
            "changefloatingmode": true,
            "fullscreen": true,
            "configreloaded": true
        })

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var name = event ? String(event.name) : "";
            if (shelf.windowEvents[name] === true)
                refreshNow.restart();
            if (name === "configreloaded")
                shelf.readLook();
        }
    }

    Component.onCompleted: {
        refreshNow.restart();
        readLook();
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: panel
            required property var modelData

            readonly property var monitor: Hyprland.monitorFor(modelData)
            readonly property var workspace: monitor ? monitor.activeWorkspace : null
            // Last first, so the column grows upwards from the first one.
            readonly property var tabs: {
                var id = workspace ? workspace.id : -1;
                return shelf.minimized.filter(function (item) { return item.from === id; }).reverse();
            }
            // Every tab as wide as the widest, up to tabMaxWidth.
            readonly property real tabWidth: {
                var widest = 0;
                for (var i = 0; i < tabRepeater.count; i++) {
                    var item = tabRepeater.itemAt(i);
                    if (item)
                        widest = Math.max(widest, item.naturalWidth);
                }
                return Math.min(shelf.tabMaxWidth, Math.ceil(widest));
            }

            screen: modelData
            visible: tabs.length > 0 && !(workspace && workspace.hasFullscreen)
            // Also read again each time it shows up, for a look changed
            // without a config reload (hyprctl eval).
            onVisibleChanged: if (visible) shelf.readLook()
            color: "transparent"

            WlrLayershell.namespace: "better-layouts-minimized"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            mask: Region { item: column }

            anchors {
                left: !shelf.onRight
                right: shelf.onRight
                bottom: true
            }
            margins.left: shelf.onRight ? 0 : shelf.edgeGap
            margins.right: shelf.onRight ? shelf.edgeGap : 0
            margins.bottom: shelf.edgeGap
            implicitWidth: Math.max(1, panel.tabWidth)
            implicitHeight: Math.max(1, column.implicitHeight)

            Column {
                id: column
                spacing: shelf.tabGap

                Repeater {
                    id: tabRepeater
                    model: panel.tabs

                    Rectangle {
                        id: tab
                        required property var modelData
                        readonly property var toplevel: modelData.toplevel

                        readonly property real naturalWidth: shelf.tabPadding * 2 + shelf.iconSize + 8 + label.implicitWidth
                        height: shelf.tabHeight
                        width: panel.tabWidth
                        color: area.pressed ? shelf.pressColor : area.containsMouse ? shelf.hoverColor : shelf.barColor
                        // Hyprland rounds the window inside its border; the
                        // tab's edge is the border's outer edge.
                        radius: shelf.rounding > 0 ? shelf.rounding + shelf.borderSize : 0
                        border.width: shelf.borderSize
                        border.color: shelf.borderColor

                        Image {
                            id: icon
                            anchors.left: parent.left
                            anchors.leftMargin: shelf.tabPadding
                            anchors.verticalCenter: parent.verticalCenter
                            width: shelf.iconSize
                            height: shelf.iconSize
                            sourceSize.width: shelf.iconSize * 2
                            sourceSize.height: shelf.iconSize * 2
                            source: shelf.iconFor(tab.toplevel)
                            asynchronous: true
                        }

                        Text {
                            id: label
                            anchors.left: icon.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: shelf.tabPadding
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: shelf.titleFor(tab.toplevel)
                            elide: Text.ElideRight
                            color: shelf.textColor
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
                        }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: shelf.restore(tab.toplevel)
                        }
                    }
                }
            }
        }
    }
}
