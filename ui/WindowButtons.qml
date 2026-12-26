import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The window button: Omarchy gives every floating window a title bar with
// minimize, maximize, tile and close buttons; tiled windows get none. So every
// tiled window outside Float gets one button, on hover: the pointer reaching
// the window's top-right corner shows a square there with Omarchy's logo, in
// the title bar's colours, and the mouse does the rest on it:
//
//   click            close the window (a plain click: press and let go,
//                    without moving)
//   press and hold   pick it up: after a moment (holdTime) the pointer jumps
//                    to the window's middle, and from there it moves as
//                    SUPER + drag does (its place stays empty, each layout's
//                    drop rules), through the thumbnails plugin
//                    (hl.plugin.stagethumbs.move), until the left button is
//                    let go. Moving before that does nothing; let go without
//                    moving after it, the window stays where it was
//   wheel up         maximize: takes its layout's main spot (Tile's biggest
//                    window, Scroll's last column, Stage's middle, Master's
//                    master) and the focus; a window already there comes
//                    loose, then fills the workspace in front of the others,
//                    with Omarchy's title bar (hypr/float.lua, focus.lua,
//                    stage.lua); a maximized floating window is minimized,
//                    and the wheel up on its bubble maximizes it again
//   wheel down       minimize (Omarchy's minimize), as it is: a floating
//                    window waits as a bubble (MinimizedShelf.qml), a tiled
//                    one out of sight, under the dot on the bar button, and
//                    comes back tiled; a maximized floating window goes back
//                    to Float's spot and size instead
//   right click      let it float (SUPER + T); on a floating window, tile
//                    it back, as the title bar's tile button does. Floating,
//                    it comes loose where Float
//                    opens a new window, at its size; floating, it has
//                    Omarchy's title bar, whose tile button brings it back.
//                    A Stage thumbnail too: loose, it is a plain window
//                    (stage.lua), and tiled again a thumbnail anew
//   right double     put the button away, to reach the app under it
//   click
//
// A right click waits a moment (the double click's time) before it floats,
// to tell it from a double click.
//
// Kept from accidents: a click in the first moment after the button shows
// (the pointer was on its way to the app's own corner) does nothing, nor does
// a press that moved and was let go too soon; a wheel turned in that first moment is
// taken for scrolling the app and does nothing until it stops; and one turn of the
// wheel does one thing, however long it goes on (a touchpad sends many
// steps), also when it ends up over another window's button. No tooltip: the
// welcome and settings card explain it (the ? by Smart Window Button).
//
// The button leaves the corner to the app until the focus moves to another
// window once put away.
//
// With "floating_button" on, floating windows (Float's too) get the button in
// place of Omarchy's title bar (better-layouts.lua hides it): the same
// gestures, drag moving the window as SUPER + drag does. A window whose
// corner another window covers shows no button.
//
// Windows on a Float workspace carry Omarchy's "omarchy-floating-workspace"
// tag (and its title bar); they are left alone. "window_buttons" in
// ~/.config/omarchy/hamilton-jr.better-layouts.json: true (the default) shows
// the button on hover, "always" all the time (a right double click still puts
// it away), false turns it off.
//
// Nothing polls: window positions are asked of Hyprland after a window event,
// after Stage lays out again (the "better-layouts:layout" event) and when the
// pointer reaches a corner.
Item {
    id: buttons

    // The square in the window's corner, about a title bar button's size;
    // the 26 x 26 corner under it opens it.
    readonly property int boxSize: 35
    readonly property int buttonSize: 30
    readonly property int corner: 26
    // Hyprland's window border, drawn outside the window: the button's top
    // and right edges sit on the border's, so its lines are the window's.
    property int borderSize: 2
    // The focused window's border colour (the first of its gradient): the
    // focused window's button is framed in it all round, its logo too.
    property color activeBorder: Commons.Color.accent
    // Hyprland's window rounding: with rounded windows the button's top-right
    // corner follows the window's (its border's outer curve) and its
    // bottom-left is rounded alike; the two corners on the border lines stay
    // square.
    property int rounding: 0
    // The window being dragged (moved or resized), as the stagethumbs plugin
    // announces it: Hyprland tells nothing of where it is until the drop, so
    // its button hides meanwhile and comes back at the new place. "0x..."
    property string draggedAddress: ""
    // Just dropped: its button's surface goes away until the window has all
    // but reached its new place, and comes back there. Kept, Hyprland would
    // slide it over from where the window was.
    property string droppedAddress: ""
    Timer {
        id: landed
        interval: 170
        onTriggered: buttons.droppedAddress = ""
    }
    // Windows about to go to another place at once, without animation (Stage,
    // as a new window takes the middle): "0x...,0x...", for as long as that
    // takes. Their buttons do the same (bar.follow).
    property string jumping: ""
    Timer {
        id: jumped
        interval: 600
        onTriggered: buttons.jumping = ""
    }
    // The scratchpad (any special workspace) slides in and out with its
    // windows, and a window that opens there slides or grows into place. The
    // buttons have their final place at once, so they wait until the windows
    // are all but there, and go as soon as the workspace starts to leave.
    // The last change: the monitor, and what shows on it now ("" for none).
    property string specialMonitor: ""
    property string specialName: ""
    property string newInSpecial: "" // "0x...", a window just opened there
    // How long the two animations take, in milliseconds (slideReader).
    property int slideTime: 300
    property int openTime: 300
    readonly property real nearlyThere: 0.7 // of that time: a few pixels to go
    function specialChanged(data) {
        // "id,name,monitor", without id and name when it goes.
        var parts = data.split(",");
        specialMonitor = parts.length > 2 ? parts.slice(2).join(",") : "";
        specialName = parts.length > 2 ? parts[1] : "";
        slidIn.restart();
        slidOut.restart();
    }
    Timer {
        id: slidIn
        interval: Math.round(buttons.slideTime * buttons.nearlyThere)
    }
    // By then the windows' list knows which workspace is in view.
    Timer {
        id: slidOut
        interval: buttons.slideTime + 400
        onTriggered: buttons.specialMonitor = ""
    }
    Timer {
        id: openedThere
        interval: Math.round(buttons.openTime * buttons.nearlyThere)
        onTriggered: buttons.newInSpecial = ""
    }
    // "300 328", 0 for an animation that is off.
    Process {
        id: slideReader
        command: ["sh", "-c", "hyprctl -j getoption animations:enabled | jq -c .; hyprctl -j animations | jq -c '[.[0][] | select(.name == \"specialWorkspaceIn\" or .name == \"windowsIn\") | {name, enabled, overridden, speed}]'"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var lines = String(text).trim().split("\n");
                    var option = JSON.parse(lines[0]);
                    var on = !(option.bool === false || option.int === 0);
                    JSON.parse(lines[1]).forEach(function (leaf) {
                        var time = !on || !leaf.enabled ? 0 : leaf.overridden && leaf.speed > 0 ? Math.min(3000, Math.round(leaf.speed * 100)) : 300;
                        if (leaf.name === "windowsIn")
                            buttons.openTime = time;
                        else
                            buttons.slideTime = time;
                    });
                } catch (error) {}
            }
        }
    }
    readonly property string floatTag: "omarchy-floating-workspace"
    readonly property string thumbTag: "stage-thumb"
    // Kept from accidents (see above), in milliseconds.
    readonly property int settleTime: 350 // after showing, before a click or the wheel counts
    readonly property int holdTime: 400 // held this long, a press picks the window up
    readonly property int wheelRest: 700 // one wheel action, then quiet this long
    readonly property int wheelStop: 300 // and until the wheel has stopped this long
    property double wheelActedAt: 0
    property double wheelTurnedAt: 0

    // A step of the wheel, on any window's button: still the turn that did
    // something?
    function sameTurn() {
        var now = Date.now();
        var same = now - wheelActedAt < wheelRest || (wheelActedAt > 0 && now - wheelTurnedAt < wheelStop);
        wheelTurnedAt = now;
        return same;
    }
    readonly property int clickSlack: 6 // pixels a click may move
    readonly property int doubleClick: 300 // a second right click this soon: a double click

    // Settings: the button is on unless the file says "window_buttons": false,
    // and always shown with "always".
    property bool turnedOn: true
    property bool always: false
    // "floating_button": true: floating windows (Float's too) get the button
    // instead of Omarchy's title bar, which better-layouts.lua turns off.
    property bool floatingOn: false

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/omarchy/hamilton-jr.better-layouts.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var value = JSON.parse(String(text() || "{}"));
                buttons.turnedOn = !(value && value.window_buttons === false);
                buttons.always = !!(value && value.window_buttons === "always");
                buttons.floatingOn = !!(value && value.floating_button === true);
            } catch (error) {
                buttons.turnedOn = true;
                buttons.always = false;
                buttons.floatingOn = false;
            }
        }
        onLoadFailed: {
            buttons.turnedOn = true;
            buttons.always = false;
            buttons.floatingOn = false;
        }
    }

    // The theme's background, the one terminals and Omarchy's apps draw their
    // windows in, so the button sits quietly on the window; its text colour
    // for the logo.
    property color barColor: Commons.Color.background
    property color iconColor: Commons.Color.foreground
    readonly property color hoverColor: Qt.tint(barColor, Qt.rgba(iconColor.r, iconColor.g, iconColor.b, 0.14))
    readonly property color pressColor: Qt.tint(barColor, Qt.rgba(iconColor.r, iconColor.g, iconColor.b, 0.26))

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
            buttons.barColor = colors.background || Commons.Color.background;
            buttons.iconColor = colors.foreground || Commons.Color.foreground;
        }
    }

    // A theme change shows as new shell colours; read the file again then.
    Connections {
        target: Commons.Color
        function onBackgroundChanged() { themeColors.reload(); }
        function onForegroundChanged() { themeColors.reload(); }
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

    // A normal workspace in view on its monitor, or the special workspace
    // (the scratchpad) shown over it.
    function inView(workspace) {
        if (!workspace)
            return false;
        if (workspace.id > 0)
            return workspace.active;
        var monitor = workspace.monitor ? workspace.monitor.lastIpcObject : null;
        return !!(monitor && monitor.specialWorkspace && monitor.specialWorkspace.name === workspace.name);
    }

    readonly property var windows: {
        if (!turnedOn)
            return [];
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            var loose = info && (info.floating || hasTag(info, floatTag));
            if (info && info.mapped !== false && (!loose || floatingOn) && inView(all[i].workspace))
                list.push(all[i]);
        }
        return list;
    }

    // The window worked in last on each workspace (workspace id -> address):
    // the one focused before the focused window, by Hyprland's focus history.
    // Its button has a dot in the middle of the logo, so after a new window
    // takes the main spot you still see where you were; the focused window's
    // has the logo's inner square filled. The history comes with each window event, as the rest.
    readonly property var lastUsed: {
        var active = Hyprland.activeToplevel ? String(Hyprland.activeToplevel.address) : "";
        var best = {};
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            var ws = all[i] ? all[i].workspace : null;
            if (!info || !ws || info.mapped === false || info.focusHistoryID === undefined || info.focusHistoryID < 0)
                continue;
            if (String(all[i].address) === active)
                continue;
            var seen = best[ws.id];
            if (!seen || info.focusHistoryID < seen.order)
                best[ws.id] = { order: info.focusHistoryID, address: String(all[i].address) };
        }
        var map = {};
        for (var id in best)
            map[id] = best[id].address;
        return map;
    }

    // Floating windows in view, to tell whether one covers a window's corner.
    readonly property var floaters: {
        var list = [];
        var all = Hyprland.toplevels.values;
        for (var i = 0; i < all.length; i++) {
            var info = all[i] ? all[i].lastIpcObject : null;
            if (info && info.mapped !== false && info.floating && info.at && info.size && inView(all[i].workspace))
                list.push(info);
        }
        return list;
    }

    // Is this window's corner under another window? Floating windows sit over
    // tiled ones, and among floating ones the one focused last is on top.
    // Its button then stays away, so it neither shows over the other window
    // nor takes its clicks.
    function covered(info) {
        if (!info || !info.at || !info.size)
            return false;
        var x = info.at[0] + info.size[0] - corner / 2;
        var y = info.at[1] + corner / 2;
        for (var i = 0; i < floaters.length; i++) {
            var other = floaters[i];
            if (other.address === info.address)
                continue;
            var over = !info.floating || (other.focusHistoryID !== undefined && info.focusHistoryID !== undefined
                && other.focusHistoryID < info.focusHistoryID);
            if (over && x >= other.at[0] && x < other.at[0] + other.size[0] && y >= other.at[1] && y < other.at[1] + other.size[1])
                return true;
        }
        return false;
    }

    function selector(toplevel) {
        return "address:0x" + String(toplevel.address).replace(/^0x/, "");
    }

    // The move button, pressed: the thumbnails plugin drags the window until
    // the left button is let go (a press already let go gets nothing).
    function move(toplevel) {
        Quickshell.execDetached(["hyprctl", "eval",
            "if hl.plugin and hl.plugin.stagethumbs and hl.plugin.stagethumbs.move then hl.plugin.stagethumbs.move(\"0x"
            + String(toplevel.address).replace(/^0x/, "") + "\") end"]);
    }

    function run(action, toplevel) {
        var address = "0x" + String(toplevel.address).replace(/^0x/, "");
        if (action === "close")
            Hyprland.dispatch("hl.dsp.window.close({ window = \"" + selector(toplevel) + "\" })");
        // To its layout's main spot; already there, it floats first (as
        // below), then maximized: in front of the others, with its title bar.
        // A maximized floating window is minimized, to its bubble; without a
        // dock Omarchy doesn't minimize, and it goes back to its size.
        else if (action === "maximize")
            Quickshell.execDetached(["sh", "-c",
                "[ \"$(hyprctl clients -j | jq -r --arg a \"$1\" \"$3\")\" = maximized ] && [ \"$(omarchy-dock visibility)\" != off ] "
                + "&& exec omarchy-hyprland-window-minimize \"$1\"; exec hyprctl eval \"$2\" >/dev/null",
                "sh", address,
                "if better_layouts and better_layouts.float and better_layouts.float.maximize then better_layouts.float.maximize(\"" + selector(toplevel) + "\") "
                + "else hl.dispatch(hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", window = \"" + selector(toplevel) + "\" })) end",
                maximizedFloating]);
        // Like SUPER + T (hypr/float.lua): the window comes loose where Float
        // opens a new window, at its size.
        // Floating already: back into the layout, as the title bar's tile
        // button does.
        // Tiled where it floats, as if dropped there (float.tile); without
        // Better Layouts' Lua, Omarchy's own tile.
        else if (action === "tile")
            Quickshell.execDetached(["hyprctl", "eval",
                "if better_layouts and better_layouts.float and better_layouts.float.tile then better_layouts.float.tile(\"" + selector(toplevel) + "\") "
                + "else hl.dispatch(hl.dsp.window.float({ action = \"off\", window = \"" + selector(toplevel) + "\" })) end"]);
        else if (action === "float")
            Quickshell.execDetached(["hyprctl", "eval",
                "if better_layouts and better_layouts.float then better_layouts.float.on(\"" + selector(toplevel) + "\") "
                + "else hl.dispatch(hl.dsp.window.float({ action = \"on\", window = \"" + selector(toplevel) + "\" })) end"]);
        // As it is, tiled or floating (hypr/minimized.lua tells where each
        // waits). Without a dock Omarchy doesn't minimize. A maximized
        // floating window isn't minimized: it goes back to Float's spot and
        // size, in the middle (float.unmaximize).
        else if (action === "minimize")
            Quickshell.execDetached(["sh", "-c",
                "[ \"$(hyprctl clients -j | jq -r --arg a \"$1\" \"$3\")\" = maximized ] && exec hyprctl eval \"$2\" >/dev/null; "
                + "exec omarchy-hyprland-window-minimize \"$1\"",
                "sh", address,
                "if better_layouts and better_layouts.float and better_layouts.float.unmaximize then better_layouts.float.unmaximize(\"" + selector(toplevel) + "\") end",
                maximizedFloating]);
    }

    // jq, over Hyprland's windows: "maximized" when window $a floats, maximized.
    readonly property string maximizedFloating: ".[] | select(.address == $a and .floating and .fullscreen == 1) | \"maximized\""

    // The border's width and the focused border's colour, read at start and
    // after each config reload: a line of JSON for each.
    Process {
        id: borderReader
        command: ["sh", "-c", "hyprctl -j getoption general:border_size; echo; hyprctl -j getoption general:col.active_border; echo; hyprctl -j getoption decoration:rounding"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = String(text).split("\n");
                for (var i = 0; i < lines.length; i++) {
                    try {
                        var value = JSON.parse(lines[i]);
                        if (value.option === "general:border_size" && typeof value.int === "number" && value.int >= 0 && value.int <= 20)
                            buttons.borderSize = value.int;
                        if (value.option === "decoration:rounding" && typeof value.int === "number" && value.int >= 0 && value.int <= 40)
                            buttons.rounding = value.int;
                        // "ff7f680b 0deg": AARRGGBB, then more colours and the angle.
                        var first = value.option === "general:col.active_border" ? String(value.gradient || "").split(" ")[0] : "";
                        if (/^[0-9a-fA-F]{8}$/.test(first))
                            buttons.activeBorder = "#" + first;
                    } catch (error) {}
                }
            }
        }
    }
    Timer {
        id: refreshNow
        interval: 30
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
            Hyprland.refreshToplevels();
            refreshSettled.restart();
        }
    }
    // Once more after animations and Stage's deferred layout pass.
    Timer {
        id: refreshSettled
        interval: 450
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
    }

    function refreshSoon() {
        if (turnedOn)
            refreshNow.restart();
    }

    readonly property var movingEvents: ({
            "openwindow": true,
            "closewindow": true,
            "movewindowv2": true,
            "activewindowv2": true,
            "workspacev2": true,
            "activespecialv2": true,
            "focusedmonv2": true,
            "changefloatingmode": true,
            "fullscreen": true,
            "configreloaded": true
        })

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var name = event ? String(event.name) : "";
            if (name === "configreloaded") {
                borderReader.running = true;
                slideReader.running = true;
            } else if (name === "activespecialv2")
                buttons.specialChanged(String(event.data));
            else if (name === "openwindow") {
                // "address,workspace,class,title"
                var opened = String(event.data).split(",");
                if (String(opened[1]).indexOf("special:") === 0) {
                    buttons.newInSpecial = "0x" + opened[0].replace(/^0x/, "");
                    openedThere.restart();
                }
            }
            var data = name === "custom" ? String(event.data) : "";
            if (data.indexOf("better-layouts:drag ") === 0)
                buttons.draggedAddress = "0x" + data.slice("better-layouts:drag ".length).replace(/^0x/, "");
            else if (data.indexOf("better-layouts:jump ") === 0) {
                buttons.jumping = data.slice("better-layouts:jump ".length);
                jumped.restart();
            } else if (data === "better-layouts:drop") {
                buttons.droppedAddress = buttons.draggedAddress;
                landed.restart();
                buttons.draggedAddress = "";
                buttons.refreshSoon();
            }
            if (name === "custom" ? String(event.data) === "better-layouts:layout" : buttons.movingEvents[name] === true)
                buttons.refreshSoon();
        }
    }

    Component.onCompleted: refreshSoon()

    Variants {
        model: buttons.windows

        PanelWindow {
            id: bar
            required property var modelData

            readonly property var info: modelData ? modelData.lastIpcObject : null
            readonly property var targetScreen: buttons.screenFor(modelData ? modelData.monitor : null)
            readonly property var workspace: modelData ? modelData.workspace : null
            readonly property bool thumb: buttons.hasTag(info, buttons.thumbTag)
            // The focused window: its button takes the border's colour.
            readonly property bool focused: !!(Hyprland.activeToplevel && modelData
                && String(Hyprland.activeToplevel.address) === String(modelData.address))
            readonly property bool loose: !!(info && (info.floating || buttons.hasTag(info, buttons.floatTag)))
            // The window worked in last on its workspace (buttons.lastUsed):
            // its button stays shown, also on HOVER, with the mark.
            readonly property bool lastUsed: !focused && !!(workspace && modelData)
                && buttons.lastUsed[workspace.id] === String(modelData.address)

            property bool open: false
            // On view: hovered, or always (the setting), unless put away.
            readonly property bool dragged: buttons.draggedAddress !== "" && !!modelData
                && buttons.draggedAddress === "0x" + String(modelData.address).replace(/^0x/, "")
            readonly property bool shown: (open || buttons.always || lastUsed) && !dismissed && !dragged
            readonly property bool landing: buttons.droppedAddress !== "" && !!modelData
                && buttons.droppedAddress === "0x" + String(modelData.address).replace(/^0x/, "")
            // On a special workspace that is sliding in or out, or just opened
            // on one (buttons.specialChanged).
            readonly property bool sliding: !!(workspace && workspace.id < 0 && modelData)
                && ((targetScreen !== null && targetScreen.name === buttons.specialMonitor
                        && (slidIn.running || workspace.name !== buttons.specialName))
                    || buttons.newInSpecial === "0x" + String(modelData.address).replace(/^0x/, ""))
            property double openedAt: 0
            // Put away (a right double click) until the focus moves on.
            property bool dismissed: false
            property string dismissedWith: ""

            readonly property bool placed: !!(info && info.at && info.at.length === 2 && info.size && info.size.length === 2
                && targetScreen !== null)
            readonly property int rightEdge: placed ? Math.round(info.at[0] + info.size[0] - targetScreen.x) : 0
            readonly property int topEdge: placed ? Math.round(info.at[1] - targetScreen.y) : 0
            // Not behind a fullscreen window, not on a fullscreen one (a video
            // or a game), not on a window too small for it, and not off the
            // screen (a column scrolled away).
            readonly property bool showable: !!(placed && workspace
                && !(workspace.hasFullscreen && !(info.fullscreen > 0))
                && !(info.fullscreen >= 2)
                && info.size[0] >= buttons.boxSize * 3 && info.size[1] >= buttons.boxSize * 2
                && rightEdge - buttons.boxSize >= 0 && rightEdge <= targetScreen.width
                && topEdge >= 0 && topEdge + buttons.boxSize <= targetScreen.height
                && !buttons.covered(info))

            // Where the button's surface goes.
            readonly property int leftMargin: showable ? Math.min(targetScreen.width, rightEdge + buttons.borderSize) - buttons.boxSize : 0
            readonly property int topMargin: showable ? Math.max(0, topEdge - buttons.borderSize) : 0
            property int lastLeft: 0
            property int lastTop: 0
            // Hyprland slides a surface to its new place. When the window
            // jumped there, the surface goes away and comes back at the new
            // corner instead. A shift of a few pixels isn't worth it.
            property bool jumpingOver: false
            function follow() {
                var far = Math.abs(leftMargin - lastLeft) + Math.abs(topMargin - lastTop) > buttons.boxSize;
                lastLeft = leftMargin;
                lastTop = topMargin;
                if (far && modelData && buttons.jumping.split(",").indexOf("0x" + String(modelData.address).replace(/^0x/, "")) >= 0) {
                    jumpingOver = true;
                    jumpOver.restart();
                }
            }
            onLeftMarginChanged: follow()
            onTopMarginChanged: follow()
            Timer {
                id: jumpOver
                interval: 30
                onTriggered: bar.jumpingOver = false
            }

            screen: targetScreen
            visible: showable && !landing && !jumpingOver && !sliding
            color: "transparent"

            WlrLayershell.namespace: "better-layouts-window-buttons"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            // The surface always has the button's size and place, so the
            // pointer is where Qt thinks it is the moment it shows. Shown,
            // the button takes the pointer; hidden, only the corner does; put
            // away, nothing does, and clicks go through to the app.
            mask: dismissed ? noInput : shown ? buttonInput : cornerInput

            Region { id: noInput }
            Region { id: buttonInput; item: button }
            Region { id: cornerInput; item: cornerArea }

            implicitWidth: buttons.boxSize
            implicitHeight: buttons.boxSize

            anchors {
                left: true
                top: true
            }
            margins.left: leftMargin
            margins.top: topMargin

            function dismiss() {
                dismissed = true;
                open = false;
                dismissedWith = Hyprland.activeToplevel ? String(Hyprland.activeToplevel.address) : "";
            }

            function settled() {
                return Date.now() - bar.openedAt >= buttons.settleTime;
            }

            Connections {
                target: Hyprland
                function onActiveToplevelChanged() {
                    var now = Hyprland.activeToplevel ? String(Hyprland.activeToplevel.address) : "";
                    if (bar.dismissed && now !== bar.dismissedWith)
                        bar.dismissed = false;
                }
            }
            Connections {
                target: bar.workspace
                function onActiveChanged() { bar.dismissed = false; }
            }

            // Hiding waits a moment, so a pointer that slips off for an
            // instant doesn't make the button blink.
            Timer {
                id: closeLater
                interval: 250
                onTriggered: bar.open = false
            }
            // A right click floats once no second one follows.
            Timer {
                id: rightLater
                interval: buttons.doubleClick
                property bool counts: false
                onTriggered: {
                    if (!counts)
                        return;
                    bar.open = false;
                    buttons.run(bar.loose ? "tile" : "float", bar.modelData);
                }
            }
            Item {
                id: cornerArea
                anchors.right: parent.right
                anchors.top: parent.top
                width: buttons.corner
                height: buttons.corner
            }

            Rectangle {
                id: button
                // In the surface's top-right corner, on the window border's.
                anchors.right: parent.right
                anchors.top: parent.top
                width: buttons.buttonSize
                height: buttons.buttonSize
                readonly property real curve: buttons.rounding > 0 ? Math.min(width / 2, buttons.rounding + buttons.borderSize) : 0
                topRightRadius: curve
                bottomLeftRadius: curve
                color: press.pressed ? buttons.pressColor : press.containsMouse ? buttons.hoverColor : buttons.barColor
                border.width: bar.focused ? Math.max(1, buttons.borderSize) : 1
                border.color: bar.focused ? buttons.activeBorder : Qt.rgba(buttons.iconColor.r, buttons.iconColor.g, buttons.iconColor.b, 0.25)
                opacity: bar.shown ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: Style.duration(bar.open ? 120 : 80)
                        easing.type: Easing.OutCubic
                    }
                }

                // Omarchy's logo, as on its menu button.
                Text {
                    id: logo
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "\ue900"
                    color: bar.focused ? buttons.activeBorder : buttons.iconColor
                    font.family: "omarchy"
                    font.pixelSize: 18
                }

                // The focused window: the logo's inner square filled, so it
                // shows at a glance. The logo is one glyph, an outer square
                // around an inner one, whose inside goes from 20% to 80% of
                // its width. The window worked in last: only a dot in the
                // middle, in the logo's own colour, as big as the one under
                // the bar button's icon (BarWidget.qml, hiddenHere).
                TextMetrics {
                    id: logoInk
                    font: logo.font
                    text: logo.text
                }
                Rectangle {
                    id: mark
                    visible: bar.focused || bar.lastUsed
                    readonly property rect ink: logoInk.tightBoundingRect
                    width: bar.focused ? ink.width * 0.62 : Math.max(3, Math.round(Style.font.body / 4))
                    height: bar.focused ? ink.height * 0.62 : width
                    radius: bar.focused ? 0 : width / 2
                    x: logo.x + ink.x + (ink.width - width) / 2
                    y: logo.y + logo.baselineOffset + ink.y + (ink.height - height) / 2
                    color: logo.color
                }

                MouseArea {
                    id: press
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                    property bool dragging: false
                    property real fromX: 0
                    property real fromY: 0
                    property bool moved: false

                    // Held long enough: the window is picked up, and the
                    // thumbnails plugin carries it until the left button is
                    // let go.
                    Timer {
                        id: hold
                        interval: buttons.holdTime
                        onTriggered: {
                            if (!(press.pressedButtons & Qt.LeftButton))
                                return;
                            press.dragging = true;
                            bar.open = false;
                            buttons.move(bar.modelData);
                        }
                    }

                    onPressed: function (mouse) {
                        // Right: a second click soon after puts the button
                        // away; one alone floats the window (rightLater).
                        if (mouse.button === Qt.RightButton) {
                            if (rightLater.running) {
                                rightLater.stop();
                                bar.dismiss();
                            } else {
                                rightLater.counts = bar.settled();
                                rightLater.restart();
                            }
                            return;
                        }
                        dragging = false;
                        fromX = mouse.x;
                        fromY = mouse.y;
                        moved = false;
                        hold.restart();
                    }
                    onPositionChanged: function (mouse) {
                        if ((pressedButtons & Qt.LeftButton) && Math.abs(mouse.x - fromX) + Math.abs(mouse.y - fromY) >= buttons.clickSlack)
                            moved = true;
                    }
                    onCanceled: hold.stop()
                    // Let go before that, without moving: a click, which
                    // closes the window.
                    onReleased: function (mouse) {
                        if (mouse.button !== Qt.LeftButton)
                            return;
                        hold.stop();
                        if (dragging || moved || !bar.settled())
                            return;
                        bar.open = false;
                        buttons.run("close", bar.modelData);
                    }
                    onWheel: function (wheel) {
                        var step = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y;
                        if (step === 0)
                            return;
                        if (buttons.sameTurn())
                            return;
                        // Turning as the pointer came by: nothing, nor the
                        // rest of this turn (sameTurn), until it stops.
                        if (!bar.settled()) {
                            buttons.wheelActedAt = Date.now() - buttons.wheelRest;
                            return;
                        }
                        buttons.wheelActedAt = Date.now();
                        bar.open = false;
                        buttons.run(step > 0 ? "maximize" : "minimize", bar.modelData);
                    }
                }
            }

            // Shown, or hidden again: hovered over the corner or the button.
            HoverHandler {
                onHoveredChanged: {
                    if (hovered) {
                        closeLater.stop();
                        if (!bar.open) {
                            buttons.refreshSoon(); // the window may have moved without an event
                            bar.openedAt = Date.now();
                        }
                        bar.open = true;
                    } else {
                        closeLater.restart();
                    }
                }
            }
        }
    }
}
