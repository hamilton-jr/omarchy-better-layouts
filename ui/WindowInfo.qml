import QtQuick
import Quickshell

// A window's icon and title, for the bubbles (MinimizedShelf.qml) and the list
// of hidden windows (HiddenList.qml).
QtObject {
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
}
