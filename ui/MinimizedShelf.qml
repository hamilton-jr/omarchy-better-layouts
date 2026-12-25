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
// The dock still lists it too, unless it only launches apps ("dock_launcher",
// hypr/minimized.lua).
//
// Only the tabs of the workspace in view are shown, and none behind a
// fullscreen window. Tiled windows minimized get no tab: they go back through
// the dock, or with SUPER + PAGE_UP.
//
// A window minimized in view shrinks and slides into its tab, and a click on
// a tab grows the window out of it back to the middle: a box in the title
// bars' colour, the window's size at one end and the tab's at the other,
// flies between the two on a click-through layer over the screen, while the
// tab waits hidden. No picture of the window: capturing one as it is
// minimized made Hyprland drop the shell once. Off with Hyprland's animations
// (Style.reduceMotion).
//
// Nothing polls: windows are asked of Hyprland after a window event.
Item {
    id: shelf

    readonly property string minimizedWorkspace: "special:minimized"
    // Where they are moved on to while the dock only launches apps.
    readonly property string hiddenWorkspace: "special:better-layouts-minimized"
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
    // Omarchy's title bars (hyprbars), drawn above a floating window's box.
    property int titleBarHeight: 30

    // "aa595959 0deg" (AARRGGBB, then more colours and an angle) as a colour.
    function hyprColor(value) {
        var match = String(value || "").match(/^\s*(?:0x)?([0-9a-fA-F]{8})\b/);
        return match ? "#" + match[1] : "transparent";
    }

    Process {
        id: lookProcess
        command: ["bash", "-c", "for o in decoration:rounding general:border_size general:col.inactive_border plugin:hyprbars:bar_height; do hyprctl getoption \"$o\" -j | tr -d '\\n'; echo; done"]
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
                try {
                    shelf.titleBarHeight = Math.max(0, JSON.parse(lines[3]).int || 0);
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

    function isMinimized(toplevel) {
        var name = toplevel && toplevel.workspace ? toplevel.workspace.name : "";
        return name === minimizedWorkspace || name === hiddenWorkspace;
    }

    // Put back in the dock from hiddenWorkspace: minimized all along, so it
    // doesn't fly into its tab again.
    function wasHidden(address) {
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            if (info && key(all[i].address) === key(address))
                return !!info.workspace && info.workspace.name === hiddenWorkspace;
        }
        return false;
    }

    // Every minimized window that was floating, with where it came from.
    readonly property var minimized: {
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var toplevel = all[i];
            var info = toplevel ? toplevel.lastIpcObject : null;
            if (!info || !info.floating || !isMinimized(toplevel))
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

    // ---- The flight between a window and its tab ----

    // Into the tab a little slower, so the eye follows the window there.
    readonly property int flightInDuration: 450
    readonly property int flightOutDuration: 300
    readonly property bool animate: !Style.reduceMotion

    function key(address) {
        return String(address || "").replace(/^0x/, "").toLowerCase();
    }

    // Windows just sent to special:minimized, by address, with the time: only
    // those fly into their tab (not a window SUPER + INSERT lets loose while
    // it is minimized, which was never in view).
    property var justMinimized: ({})
    // Tabs kept hidden while a window flies into or out of them.
    property var hiddenTabs: ({})

    signal flyIn(var item)
    // Maps the flight layers ahead, so the first frame isn't late.
    signal armed()

    function hideTab(toplevel, hidden) {
        var copy = Object.assign({}, hiddenTabs);
        if (hidden)
            copy[key(toplevel.address)] = true;
        else
            delete copy[key(toplevel.address)];
        hiddenTabs = copy;
    }

    function tabHidden(toplevel) {
        return toplevel ? hiddenTabs[key(toplevel.address)] === true : false;
    }

    onMinimizedChanged: {
        if (!animate)
            return;
        var now = Date.now();
        var pending = justMinimized;
        var left = {};
        var changed = false;
        for (var address in pending)
            if (now - pending[address] < 1500)
                left[address] = pending[address];
        for (var i = 0; i < minimized.length; i++) {
            var item = minimized[i];
            var id = key(item.toplevel.address);
            if (left[id] === undefined)
                continue;
            delete left[id];
            changed = true;
            if (!inView(item.from))
                continue;
            hideTab(item.toplevel, true);
            flyIn(item);
        }
        if (changed || Object.keys(left).length !== Object.keys(pending).length)
            justMinimized = left;
    }

    // A workspace shown on a monitor, without a fullscreen window over it.
    function inView(workspaceId) {
        var monitors = Hyprland.monitors.values;
        for (var i = 0; i < monitors.length; i++) {
            var ws = monitors[i].activeWorkspace;
            if (ws && ws.id === workspaceId)
                return !ws.hasFullscreen;
        }
        return false;
    }

    // Has one of Omarchy's title bars (a floating window's, by its tag).
    function hasTitleBar(toplevel) {
        var tags = toplevel && toplevel.lastIpcObject && toplevel.lastIpcObject.tags ? toplevel.lastIpcObject.tags : [];
        for (var i = 0; i < tags.length; i++)
            if (String(tags[i]).indexOf("omarchy-titlebar") === 0)
                return true;
        return false;
    }

    // Where hypr/float.lua's restore will put the window: Float's opening
    // size, centred on the monitor, on the first 36 px cascade step no other
    // floating window of the workspace sits at. Kept in step with
    // place_open and free_step there. Layout coordinates, or null.
    function floatSpot(toplevel, monitor, workspaceId) {
        var m = monitor ? monitor.lastIpcObject : null;
        if (!m || !m.width || !m.scale)
            return null;
        var width = Math.floor(m.width / m.scale + 0.5);
        var height = Math.floor(m.height / m.scale + 0.5);
        if ((m.transform || 0) % 2 === 1) {
            var swap = width;
            width = height;
            height = swap;
        }
        var w = Math.floor(Math.min(1100, width * 0.64));
        var h = Math.floor(Math.min(760, height * 0.68));
        var ox = (m.x || 0) + Math.floor((width - w) / 2);
        var oy = (m.y || 0) + Math.floor((height - h) / 2);
        var taken = {};
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var other = all[i];
            var info = other ? other.lastIpcObject : null;
            if (!info || other === toplevel || !info.floating || !info.at || !other.workspace || other.workspace.id !== workspaceId)
                continue;
            for (var slot = 0; slot < 4; slot++)
                if (Math.abs(info.at[0] - (ox + slot * 36)) <= 2 && Math.abs(info.at[1] - (oy + slot * 36)) <= 2)
                    taken[slot] = true;
        }
        var step = 0;
        for (var s = 0; s < 4; s++) {
            if (!taken[s]) {
                step = s * 36;
                break;
            }
        }
        return Qt.rect(ox + step, oy + step, w, h);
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
            if (name === "movewindowv2" && shelf.animate) {
                var parts = String(event.data || "").split(",");
                if (parts.length >= 3 && parts.slice(2).join(",") === shelf.minimizedWorkspace && !shelf.wasHidden(parts[0])) {
                    var pending = Object.assign({}, shelf.justMinimized);
                    pending[shelf.key(parts[0])] = Date.now();
                    shelf.justMinimized = pending;
                    // At once, so the flight starts right where the window
                    // was.
                    Hyprland.refreshToplevels();
                    shelf.armed();
                }
            }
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

        Scope {
            id: screenScope
            required property var modelData

            PanelWindow {
                id: panel

                readonly property var monitor: Hyprland.monitorFor(screenScope.modelData)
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

                // A tab's box on the screen (the panel sits in its corner), or
                // the corner itself before the tab is laid out.
                function tabRect(toplevel) {
                    var x = shelf.onRight ? screenScope.modelData.width - shelf.edgeGap - implicitWidth : shelf.edgeGap;
                    var y = screenScope.modelData.height - shelf.edgeGap - implicitHeight;
                    for (var i = 0; i < tabRepeater.count; i++) {
                        var item = tabRepeater.itemAt(i);
                        if (item && item.toplevel === toplevel) {
                            var at = item.mapToItem(column, 0, 0);
                            return Qt.rect(x + at.x, y + at.y, item.width, item.height);
                        }
                    }
                    var width = Math.max(120, panel.tabWidth);
                    return Qt.rect(shelf.onRight ? screenScope.modelData.width - shelf.edgeGap - width : shelf.edgeGap,
                        screenScope.modelData.height - shelf.edgeGap - shelf.tabHeight, width, shelf.tabHeight);
                }

                screen: screenScope.modelData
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
                            opacity: shelf.tabHidden(tab.toplevel) ? 0 : 1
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
                                onClicked: flight.flyOut(tab.toplevel, panel.workspace ? panel.workspace.id : -1)
                            }
                        }
                    }
                }
            }

            // The flight: a box between the window's place and its tab, on a
            // click-through layer over the whole screen, mapped only while it
            // flies (and a moment before, see armed).
            PanelWindow {
                id: flight

                readonly property var monitor: Hyprland.monitorFor(screenScope.modelData)
                readonly property var workspace: monitor ? monitor.activeWorkspace : null

                property var toplevel: null
                // "in": window → tab (minimize); "out": tab → window (restore).
                property string direction: ""
                property bool waiting: false
                property bool flying: false
                property bool landing: false
                property bool primed: false
                property rect tabBox: Qt.rect(0, 0, 0, 0)
                property rect windowBox: Qt.rect(0, 0, 0, 0)
                property real barHeight: 0
                property real progress: 0
                // 1 while it is still the window, 0 once it is the tab.
                readonly property real shape: direction === "in" ? 1 - progress : progress

                function lerp(a, b, t) {
                    return a + (b - a) * t;
                }
                function clamp01(value) {
                    return Math.max(0, Math.min(1, value));
                }

                // The window's box with its title bar, on this screen.
                function windowRect(box, bar) {
                    return Qt.rect(box.x - screenScope.modelData.x, box.y - bar - screenScope.modelData.y, box.width, box.height + bar);
                }

                function begin(toplevel, direction, box) {
                    stop();
                    flight.toplevel = toplevel;
                    flight.direction = direction;
                    flight.barHeight = shelf.hasTitleBar(toplevel) ? shelf.titleBarHeight : 0;
                    flight.windowBox = windowRect(box, flight.barHeight);
                    flight.tabBox = panel.tabRect(toplevel);
                    flight.progress = 0;
                    flight.waiting = true;
                    // Off on the next frame, once a new tab is laid out.
                    layoutTick.restart();
                }

                // The tabs are laid out: take off.
                function takeOff() {
                    if (!waiting)
                        return;
                    waiting = false;
                    layoutTick.stop();
                    tabBox = panel.tabRect(toplevel);
                    flying = true;
                    travel.restart();
                }

                function land() {
                    flying = false;
                    if (direction === "out") {
                        // The window comes back under the box, at the spot the
                        // box grew to; the box goes once it is there.
                        landing = true;
                        shelf.restore(toplevel);
                        landTimeout.restart();
                        return;
                    }
                    stop();
                }

                function stop() {
                    travel.stop();
                    layoutTick.stop();
                    landTimeout.stop();
                    if (toplevel)
                        shelf.hideTab(toplevel, false);
                    waiting = false;
                    flying = false;
                    landing = false;
                    toplevel = null;
                    direction = "";
                }

                function flyOut(toplevel, workspaceId) {
                    var spot = shelf.animate ? shelf.floatSpot(toplevel, monitor, workspaceId) : null;
                    if (!spot) {
                        shelf.restore(toplevel);
                        return;
                    }
                    shelf.hideTab(toplevel, true);
                    begin(toplevel, "out", spot);
                }

                Connections {
                    target: shelf
                    function onFlyIn(item) {
                        if (!flight.workspace || flight.workspace.id !== item.from)
                            return;
                        var info = item.toplevel ? item.toplevel.lastIpcObject : null;
                        if (!info || !info.at || !info.size) {
                            shelf.hideTab(item.toplevel, false);
                            return;
                        }
                        flight.begin(item.toplevel, "in", Qt.rect(info.at[0], info.at[1], info.size[0], info.size[1]));
                    }
                    function onArmed() {
                        if (flight.monitor && flight.monitor.focused) {
                            flight.primed = true;
                            primeTimeout.restart();
                        }
                    }
                }

                // Restored: the window is out of special:minimized, under the box.
                Connections {
                    target: flight.landing && flight.toplevel ? flight.toplevel : null
                    function onWorkspaceChanged() {
                        if (flight.toplevel.workspace && !shelf.isMinimized(flight.toplevel))
                            settle.restart();
                    }
                }

                // A frame or two for the window to be drawn before the box goes.
                Timer {
                    id: settle
                    interval: 50
                    onTriggered: flight.stop()
                }
                Timer {
                    id: layoutTick
                    interval: 16
                    onTriggered: flight.takeOff()
                }
                Timer {
                    id: landTimeout
                    interval: 600
                    onTriggered: flight.stop()
                }
                Timer {
                    id: primeTimeout
                    interval: 800
                    onTriggered: flight.primed = false
                }

                NumberAnimation {
                    id: travel
                    target: flight
                    property: "progress"
                    from: 0
                    to: 1
                    duration: Style.duration(flight.direction === "in" ? shelf.flightInDuration : shelf.flightOutDuration)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Style.easeOut
                    onFinished: flight.land()
                }

                screen: screenScope.modelData
                visible: primed || toplevel !== null
                color: "transparent"

                WlrLayershell.namespace: "better-layouts-minimize-flight"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                mask: Region {}

                anchors {
                    left: true
                    right: true
                    top: true
                    bottom: true
                }

                // Shaped like the window (with its title bar) at one end and
                // like its tab at the other, in the title bars' colour and the
                // border of a window without focus; the tab's icon and title
                // fade in as it nears the tab.
                Rectangle {
                    id: ghost
                    visible: flight.toplevel !== null
                    opacity: flight.waiting ? 0 : 1
                    x: flight.lerp(flight.tabBox.x, flight.windowBox.x, flight.shape)
                    y: flight.lerp(flight.tabBox.y, flight.windowBox.y, flight.shape)
                    width: flight.lerp(flight.tabBox.width, flight.windowBox.width, flight.shape)
                    height: flight.lerp(flight.tabBox.height, flight.windowBox.height, flight.shape)
                    color: shelf.barColor
                    radius: shelf.rounding > 0 ? shelf.rounding + shelf.borderSize : 0
                    border.width: shelf.borderSize
                    border.color: shelf.borderColor
                    clip: true

                    readonly property real header: flight.lerp(shelf.tabHeight, flight.barHeight, flight.shape)


                    Item {
                        width: ghost.width
                        height: ghost.header
                        opacity: flight.clamp01((0.5 - flight.shape) / 0.4)

                        Image {
                            id: ghostIcon
                            anchors.left: parent.left
                            anchors.leftMargin: shelf.tabPadding
                            anchors.verticalCenter: parent.verticalCenter
                            width: shelf.iconSize
                            height: shelf.iconSize
                            sourceSize.width: shelf.iconSize * 2
                            sourceSize.height: shelf.iconSize * 2
                            source: flight.toplevel ? shelf.iconFor(flight.toplevel) : ""
                            asynchronous: true
                        }

                        Text {
                            anchors.left: ghostIcon.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: shelf.tabPadding
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: flight.toplevel ? shelf.titleFor(flight.toplevel) : ""
                            elide: Text.ElideRight
                            color: shelf.textColor
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
                        }
                    }
                }
            }
        }
    }
}
