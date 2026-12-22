import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Loads More Layouts into the running Hyprland while the plugin is enabled,
// and keeps the one line in ~/.config/hypr/hyprland.lua that loads it on every
// config run (taken out again when the plugin is disabled or removed). See
// hypr/service.sh for what each step does.
Item {
    id: root

    // Given by the shell: its bar (position, size...).
    property var shell: null

    readonly property string script: decodeURIComponent(Qt.resolvedUrl("hypr/service.sh").toString().replace(/^file:\/\//, ""))

    Process {
        id: start
        command: ["bash", root.script, "start"]
    }

    Process {
        id: load
        command: ["bash", root.script, "load"]
    }

    // A config reload (save, `hyprctl reload`, `omarchy refresh`) starts a
    // fresh Lua state. The preload line loads More Layouts in it; if the line
    // is missing, load it again once the reload settles (a no-op otherwise).
    Timer {
        id: reloadDebounce
        interval: 150
        onTriggered: load.running = true
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded")
                reloadDebounce.restart();
        }
    }

    Component.onCompleted: start.running = true

    // Badges on Stage thumbnails whose AI agent finished or asks something.
    AgentBadges {
        barPosition: root.shell && root.shell.bar ? root.shell.bar.position : "top"
    }

    // Disabled, removed or the shell restarting: drop the layout. A restarting
    // shell loads it again right away.
    Component.onDestruction: Quickshell.execDetached(["bash", root.script, "stop"])
}
