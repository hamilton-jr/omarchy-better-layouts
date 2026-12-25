import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Goes into the copy of Omarchy's dock that hypr/service.sh makes while the
// dock only launches apps. The shell hands a built-in dock its settings and
// the list of apps; a copy gets neither, so this reads them the way the shell
// does: shell.json (Omarchy's own when the user has none that works), and
// the shell's app library.
Item {
    id: host

    // What the shell hands the copy.
    property var shell: null

    readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
    property var userConfig: null
    property var defaultsConfig: ({})
    readonly property var defaultDockConfig: defaultsConfig.dock || ({})
    readonly property var savedConfig: (userConfig || defaultsConfig).dock || ({})
    readonly property var dockConfig: Object.assign({}, savedConfig, { position: position })

    // This dock stands at the top or the bottom, never at a side. Set to a
    // side, it stays where it is and puts the setting back. A side that was
    // set before this copy came stays saved for Omarchy's own dock, and this
    // one takes the bottom (the top, under a bar at the bottom).
    property string position: "bottom"
    property bool placed: false

    function place() {
        var wanted = String(savedConfig.position || defaultDockConfig.position || "bottom");
        if (wanted === "top" || wanted === "bottom") {
            position = wanted;
        } else if (placed) {
            Quickshell.execDetached(["omarchy-dock", "position", position]);
        } else {
            var bar = (userConfig || defaultsConfig).bar;
            position = bar && bar.position === "bottom" ? "top" : "bottom";
        }
        placed = true;
    }

    // The wordmark's look, in Better Layouts' settings as "dock_logo". The
    // middle click walks through them in this order.
    readonly property var logoLooks: ["text", "accent", "text-bands", "accent-bands"]
    property string logoLook: "text"

    // A click on the wordmark: the left button opens the Omarchy menu, the
    // middle one changes the look. Better Layouts swaps those two over the
    // whole dock (hypr/stagethumbs), for the apps; here they are swapped back,
    // when that part of it is loaded.
    property bool middleClicked: false

    function logoClicked(middle) {
        if (swapCheck.running)
            return;
        middleClicked = middle;
        swapCheck.running = true;
    }

    Process {
        id: swapCheck
        command: ["sh", "-c", "hyprctl eval 'assert(hl.plugin.stagethumbs.dock)' 2>/dev/null | grep -qx ok"]
        onExited: function (code) {
            if (host.middleClicked !== (code === 0))
                host.nextLogoLook();
            else
                Quickshell.execDetached(["omarchy-menu"]);
        }
    }

    function nextLogoLook() {
        logoLook = logoLooks[(logoLooks.indexOf(logoLook) + 1) % logoLooks.length];
        Quickshell.execDetached(["sh", "-c", "[ -s \"$1\" ] || echo '{}' >\"$1\"; t=$(mktemp \"$1.XXXXXX\") && if jq --arg look \"$2\" 'if type == \"object\" then .dock_logo = $look else error end' \"$1\" >\"$t\"; then mv \"$t\" \"$1\"; else rm -f \"$t\"; fi",
            "sh", settingsFile.path, logoLook]);
    }

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/omarchy/hamilton-jr.better-layouts.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var look = String(JSON.parse(String(text() || "{}")).dock_logo || "text");
                host.logoLook = host.logoLooks.indexOf(look) >= 0 ? look : "text";
            } catch (error) {}
        }
    }
    readonly property alias appLibrary: library

    function parse(text) {
        try {
            var value = JSON.parse(String(text || ""));
            return value && value.version === 1 ? value : null;
        } catch (error) {
            return null;
        }
    }

    // The "launching" message on screen is the shell's: asked for the way a
    // script does.
    QtObject {
        id: messages
        property var bar: null
        function summon(id, payload) {
            Quickshell.execDetached(["omarchy-shell", "shell", "summon", String(id), String(payload || "")]);
        }
        function hide(id) {
            Quickshell.execDetached(["omarchy-shell", "shell", "hide", String(id)]);
        }
    }

    AppLibrary {
        id: library
        omarchyPath: host.omarchyPath
        shell: messages
    }

    FileView {
        path: host.omarchyPath + "/config/omarchy/shell.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: host.defaultsConfig = host.parse(text()) || ({})
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            // Caught half written, it keeps what it had.
            var value = host.parse(text());
            if (value || !String(text() || "").trim())
                host.userConfig = value;
            host.place();
        }
        onLoadFailed: {
            host.userConfig = null;
            host.place();
        }
    }
}
