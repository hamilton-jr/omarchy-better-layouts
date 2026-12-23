import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Window buttons: Omarchy gives every floating window a title bar with
// minimize, maximize, tile and close buttons; tiled windows get none. So every
// tiled window outside Float gets the same buttons, on hover: the
// pointer reaching the window's top-right corner opens a small bar there,
// leftwards, with the title bar's buttons at the title bar's size and colours.
// The pointer leaving it closes it again, so only the 30 x 30 corner is ever
// in the way of the app while nothing is shown.
//
// The bar has two rows, both against the window's right edge, so it steps
// down like a tab: minimize, maximize and close on top, as on Windows; move
// and float below, under maximize and close. The empty corner under minimize
// is neither drawn nor takes the pointer.
//
//   move      press and drag: moves the window as SUPER + drag does (its
//             place stays empty, each layout's drop rules), through the
//             thumbnails plugin (hl.plugin.stagethumbs.move), until the
//             left button is let go
//   minimize  comes loose, then to the dock (Omarchy's minimize), so it
//             waits as a tab on the shelf of minimized loose windows
//   maximize  takes its layout's main spot (Tile's biggest window, Scroll's
//             last column, Stage's middle, Master's master) and the focus;
//             a window already there comes loose as with float, then fills
//             the workspace in front of the others, with Omarchy's title bar
//             (hypr/float.lua, focus.lua, stage.lua)
//   float     let it float (SUPER + T); floating, it has Omarchy's title
//             bar, whose tile button brings it back
//   close     close it
//
// Only maximize focuses the window. A Stage thumbnail gets minimize, maximize
// (it takes the middle, as with a right click) and close, and move below,
// but not float.
//
// A right click or the wheel turned (either way) on the bar puts it away and
// leaves the corner to the app until the focus moves to another window. The
// wheel does too, so scrolling the app with the pointer in its corner isn't
// stopped by the bar for more than a notch.
//
// Windows on a Float workspace carry Omarchy's "omarchy-floating-workspace"
// tag (and its title bar); they are left alone. "window_buttons": false in
// ~/.config/omarchy/hamilton-jr.better-layouts.json turns the buttons off.
//
// Nothing polls: window positions are asked of Hyprland after a window event,
// after Stage lays out again (the "better-layouts:layout" event) and when the
// pointer reaches a corner.
Item {
    id: buttons

    // Omarchy's title bar: 30 high, 20 x 20 buttons 8 apart, 10 from the end.
    readonly property int barHeight: 30
    readonly property int buttonSize: 20
    readonly property int buttonGap: 8
    readonly property int barPadding: 10
    readonly property int corner: barHeight // the square that opens the bar
    readonly property string floatTag: "omarchy-floating-workspace"
    readonly property string thumbTag: "stage-thumb"

    function barWidth(count) {
        return barPadding * 2 + count * buttonSize + (count - 1) * buttonGap;
    }

    // Settings: the buttons are on unless the file says "window_buttons": false.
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
                buttons.turnedOn = !(value && value.window_buttons === false);
            } catch (error) {
                buttons.turnedOn = true;
            }
        }
        onLoadFailed: buttons.turnedOn = true
    }

    // The title bar's colours, the way Omarchy picks them: the theme's raised
    // surface (or its selection colour when that is the background too), and
    // its text colour for the icons.
    property color barColor: Commons.Color.background
    property color iconColor: Commons.Color.foreground
    readonly property color hoverColor: Qt.tint(barColor, Qt.rgba(iconColor.r, iconColor.g, iconColor.b, 0.14))
    readonly property color pressColor: Qt.tint(barColor, Qt.rgba(iconColor.r, iconColor.g, iconColor.b, 0.26))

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
            buttons.iconColor = colors.foreground || Commons.Color.foreground;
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
            if (info && info.mapped !== false && !info.floating && !hasTag(info, floatTag) && inView(all[i].workspace))
                list.push(all[i]);
        }
        return list;
    }

    function selector(toplevel) {
        return "address:0x" + String(toplevel.address).replace(/^0x/, "");
    }

    // The move button, pressed: the thumbnails plugin drags the window until
    // the left button is let go (a press already let go gets nothing).
    function move(toplevel) {
        Quickshell.execDetached(["hyprctl", "eval",
            "if hl.plugin and hl.plugin.stagethumbs and hl.plugin.stagethumbs.move then hl.plugin.stagethumbs.move(\"0x"
            + String(toplevel.address).replace(/^0x/, "") + "\") end"]);
    }

    function run(action, toplevel) {
        var address = "0x" + String(toplevel.address).replace(/^0x/, "");
        if (action === "close")
            Hyprland.dispatch("hl.dsp.window.close({ window = \"" + selector(toplevel) + "\" })");
        // To its layout's main spot; already there, it floats first (as
        // below), then maximized: in front of the others, with its title bar.
        else if (action === "maximize")
            Quickshell.execDetached(["hyprctl", "eval",
                "if better_layouts and better_layouts.float and better_layouts.float.maximize then better_layouts.float.maximize(\"" + selector(toplevel) + "\") "
                + "else hl.dispatch(hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", window = \"" + selector(toplevel) + "\" })) end"]);
        // Like SUPER + T (hypr/float.lua): the window comes loose where Float
        // opens a new window, at its size.
        else if (action === "float")
            Quickshell.execDetached(["hyprctl", "eval",
                "if better_layouts and better_layouts.float then better_layouts.float.on(\"" + selector(toplevel) + "\") "
                + "else hl.dispatch(hl.dsp.window.float({ action = \"on\", window = \"" + selector(toplevel) + "\" })) end"]);
        // Comes loose first (hypr/float.lua), then to the dock: it waits as a
        // tab on the shelf of minimized loose windows. Without a dock Omarchy
        // doesn't minimize, so then the window stays as it is.
        else if (action === "minimize")
            Quickshell.execDetached(["sh", "-c",
                "[ \"$(omarchy-dock visibility)\" = off ] && exit 0; "
                + "hyprctl eval \"$2\" >/dev/null; exec omarchy-hyprland-window-minimize \"$1\"",
                "sh", address,
                "if better_layouts and better_layouts.float and better_layouts.float.loosen then better_layouts.float.loosen(\"" + selector(toplevel) + "\") end"]);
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
            id: bar
            required property var modelData

            readonly property var info: modelData ? modelData.lastIpcObject : null
            readonly property var targetScreen: buttons.screenFor(modelData ? modelData.monitor : null)
            readonly property var workspace: modelData ? modelData.workspace : null
            readonly property bool thumb: buttons.hasTag(info, buttons.thumbTag)
            // Left to right in each row, both rows against the right edge.
            readonly property var topActions: ["minimize", "maximize", "close"]
            readonly property var bottomActions: thumb ? ["move"] : ["move", "float"]
            readonly property int openWidth: buttons.barWidth(topActions.length)
            readonly property int bottomWidth: buttons.barWidth(bottomActions.length)
            readonly property var cells: {
                var list = [];
                [topActions, bottomActions].forEach(function (row, r) {
                    row.forEach(function (kind, i) {
                        list.push({ kind: kind, row: r, fromRight: row.length - 1 - i });
                    });
                });
                return list;
            }

            property bool open: false
            // Put away (right click, wheel) until the focus moves on.
            property bool dismissed: false
            property string dismissedWith: ""

            readonly property bool placed: !!(info && info.at && info.at.length === 2 && info.size && info.size.length === 2
                && targetScreen !== null)
            readonly property int rightEdge: placed ? Math.round(info.at[0] + info.size[0] - targetScreen.x) : 0
            readonly property int topEdge: placed ? Math.round(info.at[1] - targetScreen.y) : 0
            // Not behind a fullscreen window, not on a fullscreen one (a video
            // or a game), not on a window too small for the bar, and not off
            // the screen (a column scrolled away).
            readonly property bool showable: !!(placed && workspace
                && !(workspace.hasFullscreen && !(info.fullscreen > 0))
                && !(info.fullscreen >= 2)
                && info.size[0] >= openWidth + buttons.barHeight && info.size[1] >= buttons.barHeight * 3
                && rightEdge - openWidth >= 0 && rightEdge <= targetScreen.width
                && topEdge >= 0 && topEdge + buttons.barHeight * 2 <= targetScreen.height)

            screen: targetScreen
            visible: showable
            color: "transparent"

            WlrLayershell.namespace: "better-layouts-window-buttons"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            // The surface always has the open bar's size and place, so the
            // pointer is where Qt thinks it is the moment the bar opens. Open,
            // its two rows take the pointer (not the corner under minimize);
            // closed, only the corner does; put away, nothing does, and clicks
            // go through to the app.
            mask: dismissed ? noInput : open ? allInput : cornerInput

            Region { id: noInput }
            Region {
                id: allInput
                item: topRow
                Region { item: bottomRow }
            }
            Region { id: cornerInput; item: cornerArea }

            implicitWidth: bar.openWidth
            implicitHeight: buttons.barHeight * 2

            anchors {
                left: true
                top: true
            }
            margins.left: showable ? rightEdge - bar.openWidth : 0
            margins.top: showable ? topEdge : 0

            function dismiss() {
                dismissed = true;
                open = false;
                dismissedWith = Hyprland.activeToplevel ? String(Hyprland.activeToplevel.address) : "";
            }

            Connections {
                target: Hyprland
                function onActiveToplevelChanged() {
                    var now = Hyprland.activeToplevel ? String(Hyprland.activeToplevel.address) : "";
                    if (bar.dismissed && now !== bar.dismissedWith)
                        bar.dismissed = false;
                }
            }
            Connections {
                target: bar.workspace
                function onActiveChanged() { bar.dismissed = false; }
            }

            // Closing waits a moment, so a pointer that slips off for an instant
            // doesn't make the bar jump.
            Timer {
                id: closeLater
                interval: 250
                onTriggered: bar.open = false
            }

            Item {
                id: cornerArea
                anchors.right: parent.right
                anchors.top: parent.top
                width: buttons.corner
                height: buttons.corner
            }

            Item {
                id: body
                anchors.fill: parent
                opacity: bar.open && !bar.dismissed ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: Style.duration(bar.open ? 120 : 80)
                        easing.type: Easing.OutCubic
                    }
                }

                // The rows: the top one the bar's full width, the bottom one
                // only as wide as its buttons, against the right edge.
                Rectangle {
                    id: topRow
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: bar.openWidth
                    height: buttons.barHeight
                    color: buttons.barColor
                }
                Rectangle {
                    id: bottomRow
                    anchors.right: parent.right
                    anchors.top: topRow.bottom
                    width: bar.bottomWidth
                    height: buttons.barHeight
                    color: buttons.barColor
                }

                // Hovered over the bar or any of its buttons (the corner under
                // minimize takes no pointer, so leaving the rows is leaving it).
                HoverHandler {
                    onHoveredChanged: {
                        if (hovered) {
                            closeLater.stop();
                            if (!bar.open)
                                buttons.refreshSoon(); // the window may have moved without an event
                            bar.open = true;
                        } else {
                            closeLater.restart();
                        }
                    }
                }

                // Between the buttons: a right click or the wheel puts it away.
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: bar.dismiss()
                    onWheel: function (wheel) {
                        if (wheel.angleDelta.y !== 0)
                            bar.dismiss();
                    }
                }

                // Each button in its row, counted from the right edge.
                Repeater {
                    model: bar.cells

                    Rectangle {
                        id: button
                        required property var modelData
                        readonly property string kind: modelData.kind
                        readonly property bool mover: kind === "move"
                        x: bar.openWidth - buttons.barPadding - buttons.buttonSize
                            - modelData.fromRight * (buttons.buttonSize + buttons.buttonGap)
                        y: modelData.row * buttons.barHeight + (buttons.barHeight - buttons.buttonSize) / 2
                        width: buttons.buttonSize
                        height: buttons.buttonSize
                        color: press.pressed ? buttons.pressColor : press.containsMouse ? buttons.hoverColor : "transparent"

                        MouseArea {
                            id: press
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: button.mover ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            // Move acts on the press: the drag goes on while the
                            // button is held, and the bar steps out of its way.
                            onPressed: function (mouse) {
                                if (!button.mover || mouse.button !== Qt.LeftButton)
                                    return;
                                bar.open = false;
                                buttons.move(bar.modelData);
                            }
                            // The others act on release over the button, like the
                            // title bar's; a right click puts the bar away instead.
                            onClicked: function (mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    bar.dismiss();
                                    return;
                                }
                                if (button.mover)
                                    return;
                                bar.open = false;
                                buttons.run(button.kind, bar.modelData);
                            }
                            onWheel: function (wheel) {
                                if (wheel.angleDelta.y !== 0)
                                    bar.dismiss();
                            }
                        }

                        WindowButtonIcon {
                            anchors.centerIn: parent
                            kind: button.kind
                            color: buttons.iconColor
                            background: press.pressed ? buttons.pressColor : press.containsMouse ? buttons.hoverColor : buttons.barColor
                        }
                    }
                }
            }
        }
    }
}
