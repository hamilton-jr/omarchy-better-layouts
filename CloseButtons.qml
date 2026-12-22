import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Close buttons: in Float, Omarchy gives every window a title bar with a close
// button; the other layouts give windows none. So every window outside Float
// gets one in its top-right corner, shown while the pointer is over that
// corner: the title bar's "×" on the title bar's colour, the size of the
// title bar. A click closes the window, without focusing it first, so a
// Stage thumbnail closes where it is instead of coming to the middle.
//
// Windows on a Float workspace carry Omarchy's "omarchy-floating-workspace"
// tag (and its title bar); they are left alone. "close_button": false in
// ~/.config/omarchy/hamilton-jr.better-layouts.json turns the buttons off.
//
// Nothing polls: window positions are asked of Hyprland after a window event,
// after Stage lays out again (the "better-layouts:layout" event) and when the
// pointer reaches a corner.
Item {
    id: buttons

    readonly property int size: 30 // Omarchy's title bar height
    readonly property string floatTag: "omarchy-floating-workspace"

    // Settings: the buttons are on unless the file says "close_button": false.
    property bool turnedOn: true

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/omarchy/hamilton-jr.better-layouts.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var value = JSON.parse(String(text() || "{}"));
                buttons.turnedOn = !(value && value.close_button === false);
            } catch (error) {
                buttons.turnedOn = true;
            }
        }
        onLoadFailed: buttons.turnedOn = true
    }

    // The title bar's colours, the way Omarchy picks them: the theme's raised
    // surface (or its selection colour when that is the background too), and
    // its text colour for the cross.
    property color barColor: Commons.Color.background
    property color crossColor: Commons.Color.foreground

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
            buttons.barColor = bar;
            buttons.crossColor = colors.foreground || Commons.Color.foreground;
        }
    }

    // A theme change shows as new shell colours; read the file again then.
    Connections {
        target: Commons.Color
        function onBackgroundChanged() { themeColors.reload(); }
        function onForegroundChanged() { themeColors.reload(); }
    }

    function hasTag(info, tag) {
        var tags = info && info.tags ? info.tags : [];
        for (var i = 0; i < tags.length; i++) {
            if (tags[i] === tag || tags[i] === tag + "*")
                return true;
        }
        return false;
    }

    function screenFor(monitor) {
        if (!monitor)
            return null;
        var screens = Quickshell.screens;
        for (var i = 0; i < screens.length; i++) {
            if (screens[i].name === monitor.name)
                return screens[i];
        }
        return null;
    }

    // A normal workspace in view on its monitor, or the special workspace
    // (the scratchpad) shown over it.
    function inView(workspace) {
        if (!workspace)
            return false;
        if (workspace.id > 0)
            return workspace.active;
        var monitor = workspace.monitor ? workspace.monitor.lastIpcObject : null;
        return !!(monitor && monitor.specialWorkspace && monitor.specialWorkspace.name === workspace.name);
    }

    readonly property var windows: {
        if (!turnedOn)
            return [];
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            if (info && info.mapped !== false && !hasTag(info, floatTag) && inView(all[i].workspace))
                list.push(all[i]);
        }
        return list;
    }

    Timer {
        id: refreshNow
        interval: 30
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
            Hyprland.refreshToplevels();
            refreshSettled.restart();
        }
    }
    // Once more after animations and Stage's deferred layout pass.
    Timer {
        id: refreshSettled
        interval: 450
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
    }

    function refreshSoon() {
        if (turnedOn)
            refreshNow.restart();
    }

    readonly property var movingEvents: ({
            "openwindow": true,
            "closewindow": true,
            "movewindowv2": true,
            "activewindowv2": true,
            "workspacev2": true,
            "activespecialv2": true,
            "focusedmonv2": true,
            "changefloatingmode": true,
            "fullscreen": true,
            "configreloaded": true
        })

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var name = event ? String(event.name) : "";
            if (name === "custom" ? String(event.data) === "better-layouts:layout" : buttons.movingEvents[name] === true)
                buttons.refreshSoon();
        }
    }

    Component.onCompleted: refreshSoon()

    Variants {
        model: buttons.windows

        PanelWindow {
            id: corner
            required property var modelData

            readonly property var info: modelData ? modelData.lastIpcObject : null
            readonly property var targetScreen: buttons.screenFor(modelData ? modelData.monitor : null)
            readonly property var workspace: modelData ? modelData.workspace : null
            readonly property bool placed: !!(info && info.at && info.at.length === 2 && info.size && info.size.length === 2
                && targetScreen !== null)
            readonly property int left: placed ? Math.round(info.at[0] + info.size[0] - buttons.size - targetScreen.x) : 0
            readonly property int top: placed ? Math.round(info.at[1] - targetScreen.y) : 0
            // Not behind a fullscreen window, not on a fullscreen one (a video
            // or a game), not on a window too small for it, and not off the
            // screen (a column scrolled away).
            readonly property bool showable: !!(placed && workspace
                && !(workspace.hasFullscreen && !(info.fullscreen > 0))
                && !(info.fullscreen >= 2)
                && info.size[0] >= buttons.size * 3 && info.size[1] >= buttons.size * 2
                && left >= 0 && left + buttons.size <= targetScreen.width
                && top >= 0 && top + buttons.size <= targetScreen.height)

            screen: targetScreen
            visible: showable
            color: "transparent"

            WlrLayershell.namespace: "better-layouts-close-button"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore

            implicitWidth: buttons.size
            implicitHeight: buttons.size

            anchors {
                left: true
                top: true
            }
            margins.left: showable ? left : 0
            margins.top: showable ? top : 0

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton
                // The window may have moved without an event (a resize key):
                // check where it is now.
                onEntered: buttons.refreshSoon()
                // Closes on release over the button, like the title bar's.
                onClicked: Hyprland.dispatch("hl.dsp.window.close({ window = \"address:0x" + String(corner.modelData.address).replace(/^0x/, "") + "\" })")
            }

            Rectangle {
                anchors.fill: parent
                color: area.pressed ? Qt.darker(buttons.barColor, 1.25) : buttons.barColor
                opacity: area.containsMouse ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: Style.duration(area.containsMouse ? 120 : 80)
                        easing.type: Easing.OutCubic
                    }
                }

                // The title bar's thin cross.
                Repeater {
                    model: [45, -45]
                    Rectangle {
                        required property var modelData
                        anchors.centerIn: parent
                        width: Math.round(buttons.size * 0.36)
                        height: 1.5
                        antialiasing: true
                        color: buttons.crossColor
                        rotation: modelData
                    }
                }
            }
        }
    }
}
