import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "ui"

// Loads Better Layouts into the running Hyprland while the plugin is enabled,
// and keeps the one line in ~/.config/hypr/hyprland.lua that loads it on every
// config run (taken out again when the plugin is disabled or removed). See
// hypr/service.sh for what each step does.
Item {
    id: root

    readonly property string script: decodeURIComponent(Qt.resolvedUrl("hypr/service.sh").toString().replace(/^file:\/\//, ""))

    Process {
        id: start
        command: ["bash", root.script, "start"]
        // The Hyprland part is loaded by now (or never will be).
        onExited: dockLauncher.ready = true
    }

    Process {
        id: load
        command: ["bash", root.script, "load"]
    }

    // A config reload (save, `hyprctl reload`, `omarchy refresh`) starts a
    // fresh Lua state. The preload line loads Better Layouts in it; if the line
    // is missing, load it again once the reload settles (a no-op otherwise).
    Timer {
        id: reloadDebounce
        interval: 150
        onTriggered: load.running = true
    }

    // A Float workspace whose last floating window was tiled (or closed,
    // leaving only tiled ones) becomes the tiled layout they are in; see
    // scripts/float-settle.sh. The workspace is the tiled window's, or the
    // active one after a close.
    readonly property string settleScript: decodeURIComponent(Qt.resolvedUrl("scripts/float-settle.sh").toString().replace(/^file:\/\//, ""))
    property string settleWorkspace: ""

    Process {
        id: settle
    }

    Timer {
        id: settleSoon
        interval: 200
        onTriggered: {
            if (settle.running) {
                restart();
                return;
            }
            settle.command = ["bash", root.settleScript].concat(root.settleWorkspace ? [root.settleWorkspace] : []);
            settle.running = true;
        }
    }

    function workspaceOf(address) {
        var a = String(address || "").replace(/^0x/, "");
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            if (all[i] && String(all[i].address).replace(/^0x/, "") === a)
                return all[i].workspace && all[i].workspace.id > 0 ? String(all[i].workspace.id) : "";
        }
        return "";
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") {
                reloadDebounce.restart();
            } else if (event.name === "changefloatingmode") {
                // "address,0" when the window was tiled
                var parts = String(event.data).split(",");
                if (parts[1] === "0") {
                    root.settleWorkspace = root.workspaceOf(parts[0]);
                    settleSoon.restart();
                }
            } else if (event.name === "closewindow") {
                root.settleWorkspace = "";
                settleSoon.restart();
            }
        }
    }

    Component.onCompleted: start.running = true

    // Badges on Stage thumbnails whose AI agent finished or asks something.
    AgentBadges {}

    // Title-bar buttons (minimize, maximize, float, close) on hover in the
    // top-right corner of windows outside Float.
    WindowButtons {}

    // Loose windows minimized wait as tabs in the bottom-right corner; a click
    // brings one back to the middle, at Float's size.
    MinimizedShelf {}

    // The dock's left and middle clicks swapped, when set.
    DockLauncher {
        id: dockLauncher
        script: root.script
    }

    // The first start: thanks, the plugin's choices and its main keys. Later
    // on demand: omarchy-shell hamilton-jr.better-layouts setup
    Welcome {}

    // Disabled, removed or the shell restarting: drop the layout. A restarting
    // shell loads it again right away.
    Component.onDestruction: Quickshell.execDetached(["bash", root.script, "stop"])
}
