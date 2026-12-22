import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// Agent badges: when an AI agent running in a window that isn't in its
// layout's main spot finishes (✓) or asks something (!), a badge sits at the
// top centre of the window (where a floating window's title is, clear of
// corner buttons such as a close button) until that window gets focus.
//
// The main spot is the one hypr/focus.lua and hypr/stage.lua use: Stage's
// middle window (the others are tagged "stage-thumb"), the last column in
// Scroll, the biggest window in Tile and Master. Floating windows have no main
// spot, so they get badges, except in Float, where no window gets one.
//
// Agent states come from the file the Workspace Control plugin's agent hooks
// write (Claude Code, Codex, Pi), keyed by window address. Which reports were
// already seen (the window had focus after them) is kept in
// ~/.local/state/hypr-stage/agent-seen.json, so badges don't come back after
// a shell restart.
//
// Nothing polls: the states file is watched, and window positions are asked
// of Hyprland only while a badge is due, after a window event, after Stage
// lays out again or after a layout change (the "more-layouts:layout" event).
Item {
    id: badges

    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property int maxAge: 4 * 60 * 60
    readonly property int badgeSize: 24
    readonly property int inset: 8 // from the window's top edge

    property var agents: ({})
    property var seen: ({})

    // Window events after which a thumbnail may have moved.
    readonly property var movingEvents: ({
            "openwindow": true,
            "closewindow": true,
            "movewindowv2": true,
            "activewindowv2": true,
            "workspacev2": true,
            "focusedmonv2": true,
            "changefloatingmode": true,
            "fullscreen": true,
            "configreloaded": true
        })

    function parse(raw) {
        try {
            var value = JSON.parse(String(raw || "{}"));
            return value && typeof value === "object" ? value : {};
        } catch (error) {
            return {};
        }
    }

    // Quickshell gives addresses without the 0x the states file uses.
    function norm(address) {
        var a = String(address || "");
        return a.indexOf("0x") === 0 ? a : "0x" + a;
    }

    // "blocked", "done", or "" when nothing unseen is reported for the window.
    function badgeFor(address) {
        var states = agents[address];
        if (!states)
            return "";
        var seenAt = Number(seen[address] || 0);
        var now = Date.now() / 1000;
        var result = "";
        for (var name in states) {
            var item = states[name] || {};
            var time = Number(item.time || 0);
            if (now - time > maxAge || time <= seenAt)
                continue;
            if (item.state === "blocked")
                return "blocked";
            if (item.state === "done")
                result = "done";
        }
        return result;
    }

    function latestReport(address) {
        var states = agents[address] || {};
        var latest = 0;
        for (var name in states)
            latest = Math.max(latest, Number((states[name] || {}).time || 0));
        return latest;
    }

    function markSeen(address) {
        if (!agents[address])
            return;
        var latest = latestReport(address);
        if (Number(seen[address] || 0) >= latest)
            return;
        var next = {};
        for (var a in seen) {
            if (agents[a])
                next[a] = seen[a]; // forget windows with no reports left
        }
        next[address] = latest;
        seen = next;
        seenFile.setText(JSON.stringify(next) + "\n");
    }

    function markActiveSeen() {
        if (Hyprland.activeToplevel)
            markSeen(norm(Hyprland.activeToplevel.address));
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

    function tiledOn(workspace) {
        var list = [];
        var all = workspace ? workspace.toplevels.values : [];
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            if (info && info.mapped !== false && !info.floating && info.at && info.size)
                list.push(info);
        }
        return list;
    }

    // The address of the window in the workspace's main spot, or "".
    function mainOf(workspace, layout) {
        var best = null;
        var windows = tiledOn(workspace);
        for (var i = 0; i < windows.length; i++) {
            var w = windows[i];
            if (!best) {
                best = w;
            } else if (layout === "scrolling") {
                // the last column; in a column of several, the one used last
                var col = Math.round(w.at[0]), bestCol = Math.round(best.at[0]);
                if (col > bestCol || (col === bestCol && Number(w.focusHistoryID) < Number(best.focusHistoryID)))
                    best = w;
            } else {
                // the biggest; on the left and then on top when two are the same size
                var a = w.size[0] * w.size[1], b = best.size[0] * best.size[1];
                if (a > b + 1 || (Math.abs(a - b) <= 1 && (w.at[0] < best.at[0] || (w.at[0] === best.at[0] && w.at[1] < best.at[1]))))
                    best = w;
            }
        }
        return best ? String(best.address) : "";
    }

    // Float isn't a Hyprland layout (the workspace keeps the tiled layout it came
    // from): Omarchy names it in the workspace's layouts file, as
    // omarchy-hyprland-workspace-layout-current reads it. Workspace id -> the
    // mode its file names ("" for none), for workspaces with a badge due.
    property var modes: ({})
    property string defaultMode: ""
    readonly property string layoutsDir: stateHome + "/omarchy/workspace-layouts"

    function modeIn(text) {
        var match = String(text || "").match(/mode = "([a-z]*)"/);
        return match ? match[1] : "";
    }

    function setMode(id, mode) {
        var next = {};
        for (var key in modes)
            next[key] = modes[key];
        next[id] = mode;
        modes = next;
    }

    function isFloat(id) {
        var mode = modes[id];
        return mode !== undefined && (mode || defaultMode) === "floating";
    }

    readonly property var pendingWorkspaces: {
        var ids = [];
        for (var i = 0; i < pending.length; i++) {
            var ws = pending[i].workspace;
            if (ws && ws.id > 0 && ids.indexOf(ws.id) < 0)
                ids.push(ws.id);
        }
        return ids;
    }

    Variants {
        model: badges.pendingWorkspaces

        FileView {
            required property var modelData
            path: badges.layoutsDir + "/" + modelData + ".lua"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: badges.setMode(modelData, badges.modeIn(text()))
            onLoadFailed: badges.setMode(modelData, "")
        }
    }

    FileView {
        path: badges.layoutsDir + "/default.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: badges.defaultMode = badges.modeIn(text())
        onLoadFailed: badges.defaultMode = ""
    }

    // Whether the window is out of its layout's main spot.
    function offMain(toplevel) {
        var info = toplevel ? toplevel.lastIpcObject : null;
        var workspace = toplevel ? toplevel.workspace : null;
        if (!info || !workspace || isFloat(workspace.id))
            return false;
        if (info.floating)
            return true;
        var layout = workspace.lastIpcObject ? String(workspace.lastIpcObject.tiledLayout || "") : "";
        if (layout === "lua:stage")
            return hasTag(info, "stage-thumb");
        var main = mainOf(workspace, layout);
        return main !== "" && main !== norm(toplevel.address);
    }

    // Windows with a badge due (wherever they are; it shows off the main spot).
    readonly property var pending: {
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            if (all[i] && badgeFor(norm(all[i].address)) !== "")
                list.push(all[i]);
        }
        return list;
    }

    // Once right away, and once more when the windows' animation has settled.
    Timer {
        id: refreshNow
        interval: 30
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
            refreshSettled.restart();
        }
    }
    Timer {
        id: refreshSettled
        interval: 450
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
    }

    function refreshSoon() {
        if (pending.length > 0)
            refreshNow.restart();
    }

    FileView {
        id: agentFile
        path: badges.stateHome + "/omarchy/workspace-control-agents.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            badges.agents = badges.parse(text());
            badges.markActiveSeen(); // the focused window's agent is already in view
            badges.refreshSoon();
        }
        onLoadFailed: badges.agents = ({})
    }

    FileView {
        id: seenFile
        path: badges.stateHome + "/hypr-stage/agent-seen.json"
        printErrors: false
        onLoaded: {
            badges.seen = badges.parse(text());
            badges.markActiveSeen();
        }
        onLoadFailed: badges.seen = ({})
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var name = event ? String(event.name) : "";
            if (name === "custom" ? String(event.data) === "more-layouts:layout" : badges.movingEvents[name] === true)
                badges.refreshSoon();
        }
        function onActiveToplevelChanged() {
            badges.markActiveSeen();
        }
    }

    Variants {
        model: badges.pending

        PanelWindow {
            id: badge
            required property var modelData

            readonly property var info: modelData ? modelData.lastIpcObject : null
            readonly property string kind: modelData ? badges.badgeFor(badges.norm(modelData.address)) : ""
            readonly property var targetScreen: badges.screenFor(modelData ? modelData.monitor : null)
            readonly property var workspace: modelData ? modelData.workspace : null
            // "at"/"size" arrive as array-like lists: check their shape.
            readonly property bool placed: !!(info && info.at && info.at.length === 2 && info.size && info.size.length === 2
                && targetScreen !== null)
            readonly property int left: placed ? Math.round(info.at[0] + (info.size[0] - badges.badgeSize) / 2 - targetScreen.x) : 0
            readonly property int top: placed ? Math.round(info.at[1] - targetScreen.y + badges.inset) : 0
            // Not on a hidden or special workspace, behind a fullscreen
            // window, or scrolled off the screen.
            readonly property bool showable: !!(kind !== "" && placed && workspace && workspace.active && workspace.id > 0
                && !(workspace.hasFullscreen && !(info.fullscreen > 0))
                && left >= 0 && left + badges.badgeSize <= targetScreen.width
                && top >= 0 && top + badges.badgeSize <= targetScreen.height
                && badges.offMain(modelData))

            screen: targetScreen
            visible: showable
            color: "transparent"

            WlrLayershell.namespace: "more-layouts-agent-badge"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            mask: Region {} // clicks go to the window under it

            implicitWidth: badges.badgeSize
            implicitHeight: badges.badgeSize

            // At the window's top centre.
            anchors {
                left: true
                top: true
            }
            margins.left: showable ? left : 0
            margins.top: showable ? top : 0

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                // Workspace Control's badge colours.
                color: badge.kind === "blocked" ? "#e5a84b" : "#75c98b"
                border.width: 2
                border.color: "#17202b"

                Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: badge.kind === "blocked" ? "!" : "✓"
                    color: "#17202b"
                    font.pixelSize: 14
                    font.bold: true
                }
            }
        }
    }
}
