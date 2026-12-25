import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The shelf of minimized loose windows: a window that was floating when it was
// minimized (let loose with SUPER + T or the window buttons, or one of Float's)
// waits as a bubble at the bottom of its workspace's monitor: a circle with its
// app's icon, as big as in the dock. With the pointer over it, it grows a
// little, as the dock's icons do, and its title shows above it.
// The bubbles stand in a row from the bottom-left corner, each new one to the
// right of the last, and the others close up when one goes. The dock's place in
// the middle is always skipped, even while the dock is hidden: they share its
// layer, where whichever came last is in front, and a dock that hides comes
// out by itself on a workspace without windows. The row goes on after the
// dock, and then in a second row above. The shell doesn't tell where the dock
// is, so its length is reckoned the way the dock does (dockSlots).
//
// A click brings a window back where SUPER + T lets a window loose (the
// middle, at Float's size), in front and focused (hypr/float.lua, restore).
// The wheel over a bubble goes on from the window buttons' wheel: up brings
// the window back maximized, down puts it out of sight, with only the dot on
// the bar button left (hypr/minimized.lua, hide), one step for each turn.
// The dock still lists it too, unless it only launches apps ("dock_launcher",
// hypr/minimized.lua).
//
// Only the bubbles of the workspace in view are shown, and none behind a
// fullscreen window. Tiled windows minimized get no bubble: they go back through
// the dock, or with SUPER + PAGE_UP.
//
// A window minimized in view shrinks and slides into its bubble, and a click on
// a bubble grows the window out of it back to the middle: a box in the title
// bars' colour, the window's size at one end and the bubble's at the other,
// flies between the two on a click-through layer over the screen, while the
// bubble waits hidden. No picture of the window: capturing one as it is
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
    // On a loose one put out of sight (hypr/minimized.lua).
    readonly property string hiddenTag: "better-layouts-hidden"

    // The icon as big as the dock's (DockWindow.qml), and a circle around it
    // with room for a square icon's corners.
    readonly property int iconSize: Math.round(36 * Style.fontScale)
    readonly property int bubbleSize: Math.round(iconSize * 1.5)
    readonly property int titleMaxWidth: Math.round(280 * Style.fontScale)
    readonly property int edgeGap: 10
    readonly property int bubbleGap: 8
    readonly property int bubbleStep: bubbleSize + bubbleGap

    // Omarchy's dock, to keep out of its way: its settings (shell.json, or
    // Omarchy's own where the user has none), and whether it is Better
    // Layouts' copy, which has the menu's button and only pinned apps.
    property var dockConfig: ({})
    property var dockDefaults: ({})
    property bool dockCopied: false
    // The copy's button in the middle, in slots (0: a dock without it).
    property int dockCenter: 0
    property string dockPosition: "bottom"
    property bool dockPlaced: false

    // The copy never stands at a side (dock/DockHost.qml, place: keep the two in
    // step).
    function placeDock(barPosition) {
        var wanted = String(dockConfig.position || dockDefaults.position || "bottom");
        if (!dockCopied || wanted === "top" || wanted === "bottom")
            dockPosition = wanted;
        else if (!dockPlaced || dockEdge % 2 === 0)
            dockPosition = barPosition === "bottom" ? "top" : "bottom";
        dockPlaced = true;
    }

    FileView {
        id: copyManifest
        path: Quickshell.env("HOME") + "/.config/omarchy/plugins/hamilton-jr.better-layouts-dock/manifest.json"
        printErrors: false
        onLoaded: {
            try {
                shelf.dockCenter = JSON.parse(String(text())).omarchy.centerSlots || 0;
            } catch (error) {
                shelf.dockCenter = 0;
            }
        }
    }
    // As in the dock's DockWindow.qml.
    readonly property int dockSlotSize: iconSize + Style.spacing.md * 2
    readonly property int dockDepth: dockSlotSize + Style.spacing.xs
    // Around a dock that is out, a margin of this keeps it out, and takes the
    // pointer.
    readonly property int dockMargin: Math.round(dockDepth / 2)

    // Always visible, Better Layouts' copy keeps room for itself and for the
    // bubbles beside it (make_dock_copy in hypr/service.sh: keep the two in
    // step), and no window reaches down there.
    readonly property int dockRoom: bubbleSize + Style.spacing.xs * 2
    readonly property int dockEdge: ["left", "top", "right", "bottom"].indexOf(dockPosition)

    function dockKeepsRoom(kept) {
        return dockCopied && String(dockConfig.visibility || dockDefaults.visibility || "") === "always"
            && dockEdge >= 0 && kept[dockEdge] >= dockRoom;
    }

    function reservedOn(monitor) {
        return monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0];
    }

    // The dock may take or give back its room without a window event.
    onDockConfigChanged: roomSettled.restart()
    onDockCopiedChanged: roomSettled.restart()

    Timer {
        id: roomSettled
        interval: 400
        onTriggered: refreshNow.restart()
    }

    // How many slots the dock has: the button for all apps, the pinned apps that
    // are installed, and the other open ones.
    readonly property int dockSlots: {
        if (dockConfig.visibility === "off")
            return 0;
        var installed = DesktopEntries.applications.values.length;
        var seen = {};
        var pinned = Array.isArray(dockConfig.pinned) ? dockConfig.pinned : Array.isArray(dockDefaults.pinned) ? dockDefaults.pinned : [];
        for (var i = 0; i < pinned.length; i++) {
            var id = String(pinned[i]).replace(/\.desktop$/, "");
            if (DesktopEntries.byId(id))
                seen[id] = true;
        }
        if (!dockCopied) {
            var all = Hyprland.toplevels.values;
            for (var j = 0; j < all.length; j++) {
                var appId = all[j] && all[j].wayland ? String(all[j].wayland.appId || "") : "";
                if (!appId)
                    continue;
                var entry = DesktopEntries.heuristicLookup(appId);
                seen[entry ? entry.id : appId] = true;
            }
        }
        var apps = Object.keys(seen).length;
        // As many slots on each side of the button in the middle.
        if (dockCopied && dockCenter > 0)
            return apps + apps % 2 + dockCenter;
        return 1 + apps + (dockCopied ? 1 : 0);
    }

    // Where the row runs on a screen this big: how many bubbles fit before the
    // dock and after it, where each part starts, and how far it stands from
    // the bottom. "reserved" is what the bar and the dock keep for themselves
    // on each edge.
    function rowOn(width, height, reserved) {
        var keepsRoom = dockKeepsRoom(reserved);
        // Without the dock's: what the bar keeps.
        var kept = reserved.map(function (room, i) { return keepsRoom && i === dockEdge ? room - dockRoom : room; });
        var first = kept[0] + edgeGap;
        var last = width - kept[2] - edgeGap;
        // Beside a dock that keeps its room, in that room.
        var bottom = kept[3] + (keepsRoom && dockPosition === "bottom" ? Style.spacing.xs : edgeGap);
        var dockLength = dockSlots * dockSlotSize;
        function fit(from, to) {
            return Math.max(0, Math.floor((to - from + bubbleGap) / bubbleStep));
        }
        if (dockSlots > 0 && dockPosition === "bottom") {
            // The dock is centred between the edges the bar leaves.
            var middle = (kept[0] + width - kept[2]) / 2;
            var before = Math.floor(middle - dockLength / 2) - dockMargin;
            var after = Math.ceil(middle + dockLength / 2) + dockMargin;
            var right = fit(after, last);
            // Up against the right edge, as the first part is against the left.
            if (fit(first, before) + right >= 4)
                return { left: fit(first, before), right: right, leftX: first, rightX: last + bubbleGap - right * bubbleStep, bottom: bottom };
            // Hardly any room beside it: above it.
            bottom += dockDepth + dockMargin;
        } else if (dockSlots > 0 && (dockPosition === "left" || dockPosition === "right")) {
            // At a side, it is only in the way when it reaches this far down.
            var end = (kept[1] + height - kept[3] + dockLength) / 2 + dockMargin;
            if (end > height - bottom - bubbleSize) {
                if (dockPosition === "left")
                    first += dockDepth + dockMargin;
                else
                    last -= dockDepth + dockMargin;
            }
        }
        return { left: Math.max(1, fit(first, last)), right: 0, leftX: first, rightX: 0, bottom: bottom };
    }

    // The place of a bubble by its number: its left edge, and its top from the
    // bottom of the screen.
    function placeIn(row, index) {
        var each = row.left + row.right;
        var column = index % each;
        return Qt.point(column < row.left ? row.leftX + column * bubbleStep : row.rightX + (column - row.left) * bubbleStep,
            row.bottom + Math.floor(index / each) * bubbleStep + bubbleSize);
    }

    FileView {
        path: (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/config/omarchy/shell.json"
        printErrors: false
        onLoaded: {
            try {
                shelf.dockDefaults = JSON.parse(String(text() || "{}")).dock || ({});
            } catch (error) {}
        }
    }

    FileView {
        id: shellConfig
        path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var value = JSON.parse(String(text() || "{}"));
                shelf.dockCopied = JSON.stringify(value.plugins || []).indexOf("\"hamilton-jr.better-layouts-dock\"") >= 0
                    && (value.disabledPlugins || []).indexOf("omarchy.dock") >= 0;
                shelf.dockConfig = value.dock || ({});
                shelf.placeDock(value.bar ? value.bar.position : "");
                copyManifest.reload();
            } catch (error) {
                // Caught half written: it keeps what it had.
            }
        }
    }

    property color barColor: Commons.Color.background
    property color textColor: Commons.Color.foreground
    readonly property color hoverColor: Qt.tint(barColor, Qt.rgba(textColor.r, textColor.g, textColor.b, 0.14))
    readonly property color pressColor: Qt.tint(barColor, Qt.rgba(textColor.r, textColor.g, textColor.b, 0.26))

    // A bubble has the border of a window without focus (its first colour,
    // when it is a gradient), and a window's rounding is where its flight
    // starts from: read again whenever Hyprland reloads its config or the
    // bubbles show up.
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

    function isHidden(info) {
        return (info.tags || []).some(function (tag) { return tag === hiddenTag || tag === hiddenTag + "*"; });
    }

    function isMinimized(toplevel) {
        var name = toplevel && toplevel.workspace ? toplevel.workspace.name : "";
        return name === minimizedWorkspace || name === hiddenWorkspace;
    }

    // Put back in the dock from hiddenWorkspace: minimized all along, so it
    // doesn't fly into its bubble again.
    function wasHidden(address) {
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            if (info && key(all[i].address) === key(address))
                return !!info.workspace && info.workspace.name === hiddenWorkspace;
        }
        return false;
    }

    // Every minimized window that was floating, with where it came from, but
    // for those put out of sight.
    readonly property var minimized: {
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var toplevel = all[i];
            var info = toplevel ? toplevel.lastIpcObject : null;
            if (!info || !info.floating || !isMinimized(toplevel) || isHidden(info))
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

    function selector(toplevel) {
        return "address:0x" + String(toplevel.address).replace(/^0x/, "");
    }

    function restore(toplevel, maximized) {
        Quickshell.execDetached(["hyprctl", "eval",
            "if better_layouts and better_layouts.float and better_layouts.float.restore then better_layouts.float.restore(\"" + selector(toplevel) + "\", " + (maximized === true) + ") end"]);
    }

    function putOutOfSight(toplevel) {
        Quickshell.execDetached(["hyprctl", "eval",
            "if better_layouts and better_layouts.minimized and better_layouts.minimized.hide then better_layouts.minimized.hide(\"" + selector(toplevel) + "\") end"]);
    }

    // The wheel, for all the bubbles together: one step for each turn, until
    // it rests. With a bubble gone the next one comes under the pointer, and
    // the same turn must not take it too.
    property real wheelTurn: 0
    property bool wheelActed: false

    // 1 (up) or -1 (down) when the turn comes to a step, else 0.
    function turnWheel(delta) {
        if (delta === 0)
            return 0;
        wheelRest.restart();
        wheelTurn += delta;
        if (wheelActed || Math.abs(wheelTurn) < 120)
            return 0;
        wheelActed = true;
        return wheelTurn > 0 ? 1 : -1;
    }

    Timer {
        id: wheelRest
        interval: 300
        onTriggered: {
            shelf.wheelTurn = 0;
            shelf.wheelActed = false;
        }
    }

    // ---- The flight between a window and its bubble ----

    // Into the bubble a little slower, so the eye follows the window there.
    readonly property int flightInDuration: 450
    readonly property int flightOutDuration: 300
    readonly property bool animate: !Style.reduceMotion

    function key(address) {
        return String(address || "").replace(/^0x/, "").toLowerCase();
    }

    // Windows just sent to special:minimized, by address, with the time: only
    // those fly into their bubble (not a window SUPER + INSERT lets loose while
    // it is minimized, which was never in view).
    property var justMinimized: ({})
    // Bubbles kept hidden while a window flies into or out of them.
    property var hiddenBubbles: ({})

    signal flyIn(var item)
    // Maps the flight layers ahead, so the first frame isn't late.
    signal armed()

    function hideBubble(toplevel, hidden) {
        var copy = Object.assign({}, hiddenBubbles);
        if (hidden)
            copy[key(toplevel.address)] = true;
        else
            delete copy[key(toplevel.address)];
        hiddenBubbles = copy;
    }

    function bubbleHidden(toplevel) {
        return toplevel ? hiddenBubbles[key(toplevel.address)] === true : false;
    }

    // The bubbles' windows in the order they came: Hyprland's own order changes
    // as windows come forward.
    property var lined: []

    function lineUp() {
        var left = minimized.slice();
        var next = [];
        for (var i = 0; i < lined.length; i++) {
            for (var j = 0; j < left.length; j++) {
                if (left[j].toplevel === lined[i].toplevel) {
                    next.push(left.splice(j, 1)[0]);
                    break;
                }
            }
        }
        lined = next.concat(left);
    }

    onMinimizedChanged: {
        lineUp();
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
            hideBubble(item.toplevel, true);
            flyIn(item);
        }
        if (changed || Object.keys(left).length !== Object.keys(pending).length)
            justMinimized = left;
    }

    // Whether a window covers the bubbles: a fullscreen one, and a maximized one
    // unless the dock keeps room for them.
    function covered(workspace, monitor) {
        if (!workspace || !workspace.hasFullscreen)
            return false;
        if (dockPosition !== "bottom" || !dockKeepsRoom(reservedOn(monitor)))
            return true;
        return Hyprland.toplevels.values.some(function (toplevel) {
            var info = toplevel ? toplevel.lastIpcObject : null;
            return !!info && !!toplevel.workspace && toplevel.workspace.id === workspace.id && info.fullscreen >= 2;
        });
    }

    // A workspace shown on a monitor, with its bubbles in view.
    function inView(workspaceId) {
        var monitors = Hyprland.monitors.values;
        for (var i = 0; i < monitors.length; i++) {
            var ws = monitors[i].activeWorkspace;
            if (ws && ws.id === workspaceId)
                return !covered(ws, monitors[i]);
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

    // Where a window maximized fills the monitor: all but what the bar and
    // the dock keep for themselves, its title bar included.
    function maximizedSpot(monitor) {
        var m = monitor ? monitor.lastIpcObject : null;
        if (!m || !m.width || !m.scale)
            return null;
        var width = Math.floor(m.width / m.scale + 0.5);
        var height = Math.floor(m.height / m.scale + 0.5);
        var turned = (m.transform || 0) % 2 === 1;
        var kept = m.reserved || [0, 0, 0, 0];
        return Qt.rect((m.x || 0) + kept[0], (m.y || 0) + kept[1],
            (turned ? height : width) - kept[0] - kept[2], (turned ? width : height) - kept[1] - kept[3]);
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
            if (name === "openlayer" && String(event.data) === "omarchy-dock")
                copyManifest.reload();
            if (shelf.windowEvents[name] === true || (name === "custom" && String(event.data) === "better-layouts-minimized")
                || (name === "openlayer" && String(event.data) === "omarchy-dock"))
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
                readonly property var bubbles: {
                    var id = workspace ? workspace.id : -1;
                    return shelf.lined.filter(function (item) { return item.from === id; })
                        .map(function (item) { return item.toplevel; });
                }
                readonly property var row: shelf.rowOn(screenScope.modelData.width, screenScope.modelData.height, shelf.reservedOn(monitor))

                // A bubble's box on the screen, where it stands or is sliding to.
                function bubbleRect(toplevel) {
                    var place = shelf.placeIn(row, Math.max(0, bubbles.indexOf(toplevel)));
                    return Qt.rect(place.x, screenScope.modelData.height - place.y, shelf.bubbleSize, shelf.bubbleSize);
                }

                screen: screenScope.modelData
                visible: bubbles.length > 0 && !shelf.covered(workspace, monitor)
                // Also read again each time it shows up, for a look changed
                // without a config reload (hyprctl eval).
                onVisibleChanged: if (visible) shelf.readLook()
                color: "transparent"

                WlrLayershell.namespace: "better-layouts-minimized"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                // Only the bubbles take the pointer.
                mask: Region { regions: bubbleRegions.instances }

                Variants {
                    id: bubbleRegions
                    model: panel.bubbles.map(function (toplevel, index) { return index; })

                    Region {
                        required property var modelData
                        readonly property point place: shelf.placeIn(panel.row, modelData)
                        x: place.x
                        y: panel.height - place.y
                        width: shelf.bubbleSize
                        height: shelf.bubbleSize
                    }
                }

                anchors {
                    left: true
                    right: true
                    bottom: true
                }
                // Taller than the bubbles, for the title above one.
                implicitHeight: shelf.placeIn(row, Math.max(0, bubbles.length - 1)).y + shelf.bubbleGap * 2 + titleSize.implicitHeight + Style.spacing.controlPaddingY * 2

                Text {
                    id: titleSize
                    visible: false
                    text: "0"
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                }

                Item {
                    anchors.fill: parent

                    Repeater {
                        id: bubbleRepeater
                        // Keeps the bubbles there are when the list is made
                        // anew, which any window's title does.
                        model: ScriptModel { values: panel.bubbles }

                        Item {
                            id: bubble
                            required property var modelData
                            required property int index
                            readonly property var toplevel: modelData
                            readonly property point place: shelf.placeIn(panel.row, index)
                            readonly property bool away: shelf.bubbleHidden(bubble.toplevel)
                            // Shrinking away, to be put out of sight.
                            property bool leaving: false
                            readonly property bool hovered: area.containsMouse && !away && !leaving

                            // The row closes up; a new one is there at once.
                            property bool settled: false
                            Component.onCompleted: Qt.callLater(function () { settled = true; })

                            x: place.x
                            y: panel.height - place.y
                            z: hovered ? 1 : 0
                            width: shelf.bubbleSize
                            height: shelf.bubbleSize

                            Behavior on x {
                                enabled: bubble.settled
                                NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
                            }

                            Rectangle {
                                anchors.fill: parent
                                opacity: bubble.away ? 0 : 1
                                radius: width / 2
                                color: area.pressed ? shelf.pressColor : bubble.hovered ? shelf.hoverColor : shelf.barColor
                                border.width: Math.max(1, shelf.borderSize)
                                border.color: shelf.borderColor
                                scale: bubble.leaving ? 0 : bubble.hovered ? 1.1 : 1

                                Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                                Image {
                                    anchors.centerIn: parent
                                    width: shelf.iconSize
                                    height: shelf.iconSize
                                    sourceSize: Qt.size(shelf.iconSize * 2, shelf.iconSize * 2)
                                    source: shelf.iconFor(bubble.toplevel)
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                }
                            }

                            // The window's title, above it and within the screen.
                            Rectangle {
                                id: title
                                readonly property real pad: Style.spacing.controlPaddingX
                                width: Math.min(shelf.titleMaxWidth, Math.ceil(label.implicitWidth) + pad * 2)
                                height: Math.ceil(label.implicitHeight) + Style.spacing.controlPaddingY * 2
                                x: Math.max(shelf.edgeGap, Math.min(panel.width - shelf.edgeGap - width, Math.round(bubble.x + (bubble.width - width) / 2))) - bubble.x
                                y: -height - shelf.bubbleGap
                                radius: height / 2
                                color: shelf.barColor
                                border.width: Math.max(1, shelf.borderSize)
                                border.color: shelf.borderColor
                                opacity: bubble.hovered && label.text !== "" ? 1 : 0
                                visible: opacity > 0

                                Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                                Text {
                                    id: label
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: title.pad
                                    width: title.width - title.pad * 2
                                    textFormat: Text.PlainText
                                    text: shelf.titleFor(bubble.toplevel)
                                    elide: Text.ElideRight
                                    color: shelf.textColor
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.body
                                }
                            }

                            MouseArea {
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (!bubble.leaving) flight.flyOut(bubble.toplevel, panel.workspace ? panel.workspace.id : -1, false)
                                onWheel: function (wheel) {
                                    var step = shelf.turnWheel(wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y);
                                    if (step === 0 || bubble.away || bubble.leaving)
                                        return;
                                    if (step > 0) {
                                        flight.flyOut(bubble.toplevel, panel.workspace ? panel.workspace.id : -1, true);
                                        return;
                                    }
                                    bubble.leaving = true;
                                    shrunk.restart();
                                    stayed.restart();
                                }
                            }

                            Timer {
                                id: shrunk
                                interval: Math.max(1, Style.duration(120))
                                onTriggered: shelf.putOutOfSight(bubble.toplevel)
                            }
                            // Still here: Hyprland didn't do it.
                            Timer {
                                id: stayed
                                interval: 1500
                                onTriggered: bubble.leaving = false
                            }
                        }
                    }
                }
            }

            // The flight: a box between the window's place and its bubble, on a
            // click-through layer over the whole screen, mapped only while it
            // flies (and a moment before, see armed).
            PanelWindow {
                id: flight

                readonly property var monitor: Hyprland.monitorFor(screenScope.modelData)
                readonly property var workspace: monitor ? monitor.activeWorkspace : null

                property var toplevel: null
                // "in": window → bubble (minimize); "out": bubble → window (restore).
                property string direction: ""
                property bool waiting: false
                property bool flying: false
                property bool landing: false
                property bool primed: false
                // Flying out to a maximized window.
                property bool maximized: false
                property rect bubbleBox: Qt.rect(0, 0, 0, 0)
                property rect windowBox: Qt.rect(0, 0, 0, 0)
                property real barHeight: 0
                property real progress: 0
                // 1 while it is still the window, 0 once it is the bubble.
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

                function begin(toplevel, direction, box, maximized) {
                    stop();
                    flight.maximized = maximized === true;
                    flight.toplevel = toplevel;
                    flight.direction = direction;
                    // A maximized window's spot has its title bar in it.
                    flight.barHeight = !flight.maximized && shelf.hasTitleBar(toplevel) ? shelf.titleBarHeight : 0;
                    flight.windowBox = windowRect(box, flight.barHeight);
                    flight.bubbleBox = panel.bubbleRect(toplevel);
                    flight.progress = 0;
                    flight.waiting = true;
                    // Off on the next frame, once a new bubble is laid out.
                    layoutTick.restart();
                }

                // The bubbles are laid out: take off.
                function takeOff() {
                    if (!waiting)
                        return;
                    waiting = false;
                    layoutTick.stop();
                    bubbleBox = panel.bubbleRect(toplevel);
                    flying = true;
                    travel.restart();
                }

                function land() {
                    flying = false;
                    if (direction === "out") {
                        // The window comes back under the box, at the spot the
                        // box grew to; the box goes once it is there.
                        landing = true;
                        shelf.restore(toplevel, maximized);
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
                        shelf.hideBubble(toplevel, false);
                    waiting = false;
                    flying = false;
                    landing = false;
                    toplevel = null;
                    direction = "";
                    maximized = false;
                }

                function flyOut(toplevel, workspaceId, maximized) {
                    var spot = !shelf.animate ? null
                        : maximized ? shelf.maximizedSpot(monitor) : shelf.floatSpot(toplevel, monitor, workspaceId);
                    if (!spot) {
                        shelf.restore(toplevel, maximized);
                        return;
                    }
                    begin(toplevel, "out", spot, maximized);
                    shelf.hideBubble(toplevel, true);
                }

                Connections {
                    target: shelf
                    function onFlyIn(item) {
                        if (!flight.workspace || flight.workspace.id !== item.from)
                            return;
                        var info = item.toplevel ? item.toplevel.lastIpcObject : null;
                        if (!info || !info.at || !info.size) {
                            shelf.hideBubble(item.toplevel, false);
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
                // like its bubble at the other, in the title bars' colour and
                // the border of a window without focus; the app's icon fades
                // in as it nears the bubble.
                Rectangle {
                    id: ghost
                    visible: flight.toplevel !== null
                    opacity: flight.waiting ? 0 : 1
                    x: flight.lerp(flight.bubbleBox.x, flight.windowBox.x, flight.shape)
                    y: flight.lerp(flight.bubbleBox.y, flight.windowBox.y, flight.shape)
                    width: flight.lerp(flight.bubbleBox.width, flight.windowBox.width, flight.shape)
                    height: flight.lerp(flight.bubbleBox.height, flight.windowBox.height, flight.shape)
                    color: shelf.barColor
                    radius: Math.min(width, height, flight.lerp(shelf.bubbleSize, shelf.rounding > 0 ? (shelf.rounding + shelf.borderSize) * 2 : 0, flight.shape)) / 2
                    border.width: Math.max(1, shelf.borderSize)
                    border.color: shelf.borderColor
                    clip: true

                    Image {
                        anchors.centerIn: parent
                        opacity: flight.clamp01((0.5 - flight.shape) / 0.4)
                        width: shelf.iconSize
                        height: shelf.iconSize
                        sourceSize: Qt.size(shelf.iconSize * 2, shelf.iconSize * 2)
                        source: flight.toplevel ? shelf.iconFor(flight.toplevel) : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }
                }
            }
        }
    }
}
