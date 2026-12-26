import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// "dock_launcher": true in the settings file makes the dock only launch apps.
// Minimized windows stay out of it (hypr/minimized.lua), and a left click on
// an app always opens a new window, on the workspace you're on; a right click
// goes to the open one, or brings the last one minimized here, and shows the
// app's menu when it isn't open; a middle click always shows the menu.
// `service.sh dock` puts a copy of Omarchy's dock that does all this in its
// place. Where the copy can't be made, Omarchy's own
// stays, with its left and middle clicks swapped in Hyprland before the dock
// sees them (hypr/stagethumbs, "the dock's clicks") and the launchers that ask
// for a new window on every click (Terminal, the agents) evened out.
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
