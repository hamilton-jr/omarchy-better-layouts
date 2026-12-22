import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// Agent badges on Stage thumbnails: when an AI agent running in a thumbnail
// window finishes (✓) or asks something (!), a badge sits in the thumbnail's
// right corner until that window gets focus: the bottom corner when the bar
// is at the top of the screen, the top corner otherwise.
//
// Agent states come from the file the Workspace Control plugin's agent hooks
// write (Claude Code, Codex, Pi), keyed by window address. Which reports were
// already seen (the window had focus after them) is kept in
// ~/.local/state/hypr-stage/agent-seen.json, so badges don't come back after
// a shell restart.
//
// Nothing polls: the states file is watched, and window positions are asked
// of Hyprland only while a badge is due, after a window event or after Stage
// lays out again (its "more-layouts:layout" event).
Item {
    id: badges

    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property int maxAge: 4 * 60 * 60
    readonly property int badgeSize: 24
    readonly property int inset: 16 // from the thumbnail's edges
    // The bar's position ("top", "bottom", "left", "right").
    property string barPosition: "top"
    readonly property bool atBottom: barPosition === "top"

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

    // Windows with a badge due (thumbnail or not; the badge shows on thumbnails).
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
            Hyprland.refreshToplevels();
            refreshSettled.restart();
        }
    }
    Timer {
        id: refreshSettled
        interval: 450
        onTriggered: Hyprland.refreshToplevels()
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
            // "at"/"size" arrive as array-like lists: check their shape.
            readonly property bool showable: !!(kind !== "" && badges.hasTag(info, "stage-thumb")
                && modelData.workspace && modelData.workspace.active
                && info.at && info.at.length === 2 && info.size && info.size.length === 2
                && targetScreen !== null)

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

            // Inside the thumbnail's right corner, away from a top bar.
            anchors {
                left: true
                top: true
            }
            margins.left: showable ? Math.round(info.at[0] + info.size[0] - targetScreen.x - badges.badgeSize - badges.inset) : 0
            margins.top: !showable ? 0 : badges.atBottom
                ? Math.round(info.at[1] + info.size[1] - targetScreen.y - badges.badgeSize - badges.inset)
                : Math.round(info.at[1] - targetScreen.y + badges.inset)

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
