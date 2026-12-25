import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// "dock_launcher": true in the settings file makes the dock only launch apps.
// Minimized windows stay out of it (hypr/minimized.lua), and the left and
// middle clicks are swapped on the icons of Omarchy's dock, for every app: left always opens a
// new window, on the workspace you're on; middle goes to the open one. The
// dock is Omarchy's own and takes no such setting, so the swap happens in
// Hyprland before the dock sees the click (hypr/stagethumbs, "the dock's
// clicks"), and `service.sh dock` also evens out the launchers that ask the
// dock for a new window on every click (Terminal, the agents).
Item {
    id: dock

    required property string script
    property bool ready: false
    property bool on: false

    // How far the icons reach from the screen edge, as Omarchy's
    // DockWindow.qml has it: gap + icon + the icon's inset on both sides.
    readonly property real depth: Style.spacing.xs + Math.round(36 * Style.fontScale) + Style.spacing.md * 2

    onReadyChanged: soon.restart()
    onOnChanged: soon.restart()
    onDepthChanged: soon.restart()

    Timer {
        id: soon
        interval: 50
        onTriggered: {
            if (!dock.ready)
                return;
            if (apply.running) {
                restart();
                return;
            }
            apply.command = ["bash", dock.script, "dock"].concat(dock.on ? ["on", String(dock.depth)] : ["off"]);
            apply.running = true;
        }
    }

    Process {
        id: apply
    }

    // A launcher written anew (an Omarchy update, an app installed) has its
    // own line back: even it out too. Nothing is written when none has.
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            if (dock.on)
                launchersSettle.restart();
        }
    }

    Timer {
        id: launchersSettle
        interval: 1500
        onTriggered: soon.restart()
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/omarchy/hamilton-jr.better-layouts.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                dock.on = (JSON.parse(String(text() || "{}")) || {}).dock_launcher === true;
            } catch (error) {}
        }
        onLoadFailed: dock.on = false
    }
}
