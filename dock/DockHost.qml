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
    readonly property var dockConfig: (userConfig || defaultsConfig).dock || ({})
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
        }
        onLoadFailed: host.userConfig = null
    }
}
