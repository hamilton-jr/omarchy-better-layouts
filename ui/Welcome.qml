import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The welcome card. The first time Better Layouts starts (right after it is
// installed and enabled) it offers the plugin's choices as switches, all on
// to start with, and lists the main keys. Apply Changes saves them
// (scripts/setup-apply.sh); Esc or a click beside it closes it and changes
// nothing. It comes once:
// a marker in ~/.local/state/hypr-stage says it was shown, whatever the
// answer. To bring it back as the settings card:
//
//   omarchy-shell hamilton-jr.better-layouts setup
//
// and to see the welcome card again: ... hamilton-jr.better-layouts welcome
//
// Keys: Up/Down (or Tab, j/k) move between the rows and the button (Right and
// Left, or l/h, too: the button stands beside the rows), Space flips the
// row under the cursor, ? shows or hides its hint, Enter is the button, Esc
// closes an open hint, else it leaves the card as a click beside it does:
// the welcome card then applies its answers (Let's Go is its one way out),
// the settings card closes without changing anything.
Item {
    id: welcome

    property bool shown: false
    property bool firstRun: false
    property var targetScreen: null

    // The choices while the card is open.
    property bool layouts: false
    // The window button: "hover" (HOVER), "always" (ALWAYS ON) or "off" (NEVER).
    property string buttonsMode: "hover"
    // Floating windows: the window button (true) or Omarchy's title bar.
    property bool floatingButton: false
    // Better Layouts' widget (BarWidget.qml) shown on the bar: YES puts it in
    // a bar section, NO tucks it into the tray (scripts/setup-apply.sh). It
    // starts as it is now, so the answer the installer gave stands.
    property bool widgetOn: true
    // The widget condensed to its icon (true), or the layout's name and the
    // icon (false, the default).
    property bool widgetCompact: false
    // The dock only launches apps: a left click always opens a new window and
    // minimized windows stay out of it (true), or as Omarchy has it.
    property bool dockLauncher: false
    // Where a terminal opens in the empty scratchpad, "off" for none.
    property string scratchpad: "off"
    property bool widgetWasOn: true
    readonly property string pluginId: "hamilton-jr.better-layouts"
    property int cursor: 0 // 0-6 the rows, then the buttons (doneRow, quitRow)
    property int lastRow: 0 // the row Left goes back to from the button
    property int hintRow: -1 // the row whose hint is open, -1 none
    // Every answer a row can show, so all the switches line up.
    readonly property var answerWords: ["YES", "NO", "TITLE BAR", "BUTTON"]
    // The window button's choices, in the order Space steps through them.
    readonly property var buttonModes: ["hover", "always", "off"]
    // The scratchpad terminal's choices, and how the card draws them.
    readonly property var scratchpadPlaces: ["off", "top-left", "top-right", "bottom-left", "bottom-right", "center"]
    readonly property var scratchpadWords: ["NO", "\u{F005B}", "\u{F005C}", "\u{F0042}", "\u{F0043}", "CENTER"] // md-arrow_top_left and so on
    readonly property int doneRow: 7 // Let's Go, Apply Changes
    readonly property int quitRow: 8 // Quit, on the settings card only
    readonly property int stops: firstRun ? 8 : 9 // where the cursor can be

    property var keys: ({})

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
    readonly property string markerPath: stateHome + "/hypr-stage/first-run-layouts"
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string applyScript: decodeURIComponent(Qt.resolvedUrl("../scripts/setup-apply.sh").toString().replace(/^file:\/\//, ""))

    function focusedScreen() {
        var name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        var screens = Quickshell.screens;
        for (var i = 0; i < screens.length; i++) {
            if (screens[i].name === name)
                return screens[i];
        }
        return screens.length > 0 ? screens[0] : null;
    }

    function open(first) {
        var settings = {};
        try {
            settings = JSON.parse(String(settingsFile.text() || "{}")) || {};
        } catch (error) {
            settings = {};
        }
        welcome.firstRun = first;
        // On every time (the user's choice): Apply Changes then sets the empty ones
        // of workspaces 1 to 5; workspaces with windows keep theirs.
        welcome.layouts = true;
        welcome.buttonsMode = settings.window_buttons === false ? "off" : settings.window_buttons === "always" ? "always" : "hover";
        // The welcome card recommends the window button on floating windows
        // too (the user's choice); the settings card shows what's set.
        welcome.floatingButton = first ? true : settings.floating_button === true;
        welcome.widgetCompact = settings.widget_compact === true;
        // Recommended on the welcome card; the settings card shows what's set.
        welcome.dockLauncher = first ? true : settings.dock_launcher === true;
        // Not recommended, only offered: off unless it was chosen.
        var place = settings.scratchpad ? settings.scratchpad.terminal : false;
        welcome.scratchpad = welcome.scratchpadPlaces.indexOf(place) > 0 ? place : "off";
        shellFile.reload();
        welcome.widgetWasOn = welcome.widgetShown();
        welcome.widgetOn = welcome.widgetWasOn;
        welcome.cursor = 0;
        welcome.hintRow = -1;
        keysFile.reload();
        welcome.targetScreen = welcome.focusedScreen();
        // Show once the gaps and the bar's room are known (a few ms).
        geometry.running = false;
        geometry.running = true;
    }

    // Where a window alone on a Stage workspace sits, so the card takes its
    // place: the work area (the screen less the bar's reserved room and
    // general:gaps_out), Stage's middle column of it (hypr/stage.lua: width
    // to height 1.6, between 40% and 64% of the width), less general:gaps_in
    // at its sides (a window touching the work area's top and bottom gets no
    // inner gap there) and the border around it. Stage's own width at its
    // default, not a workspace's resized one.
    property var gapsOut: [10, 10, 10, 10] // top right bottom left
    property var gapsIn: [5, 5, 5, 5]
    property int borderSize: 2
    property var reserved: [0, 0, 0, 0] // left top right bottom

    function parseGaps(line, fallback) {
        var numbers = String(line || "").replace(/^[^:]*:/, "").trim().split(/\s+/).map(Number);
        if (numbers.length === 1 && !isNaN(numbers[0]))
            return [numbers[0], numbers[0], numbers[0], numbers[0]];
        return numbers.length === 4 && numbers.every(function (n) {
            return !isNaN(n);
        }) ? numbers : fallback;
    }

    Process {
        id: geometry
        command: ["sh", "-c", "hyprctl getoption general:gaps_out | head -1; hyprctl getoption general:gaps_in | head -1; hyprctl getoption general:border_size | head -1; hyprctl monitors -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = String(text).split("\n");
                welcome.gapsOut = welcome.parseGaps(lines[0], [10, 10, 10, 10]);
                welcome.gapsIn = welcome.parseGaps(lines[1], [5, 5, 5, 5]);
                var border = Number(String(lines[2] || "").replace(/^[^:]*:/, ""));
                welcome.borderSize = isNaN(border) ? 2 : border;
                try {
                    var monitors = JSON.parse(lines.slice(3).join("\n"));
                    var name = welcome.targetScreen ? welcome.targetScreen.name : "";
                    for (var i = 0; i < monitors.length; i++) {
                        if (monitors[i].name === name && monitors[i].reserved && monitors[i].reserved.length === 4)
                            welcome.reserved = monitors[i].reserved;
                    }
                } catch (error) {}
                welcome.shown = true;
            }
        }
        onExited: function (code) {
            if (code !== 0)
                welcome.shown = true;
        }
    }

    function stageBox(screenWidth, screenHeight) {
        var areaX = welcome.reserved[0] + welcome.gapsOut[3];
        var areaY = welcome.reserved[1] + welcome.gapsOut[0];
        var areaW = screenWidth - welcome.reserved[0] - welcome.reserved[2] - welcome.gapsOut[1] - welcome.gapsOut[3];
        var areaH = screenHeight - welcome.reserved[1] - welcome.reserved[3] - welcome.gapsOut[0] - welcome.gapsOut[2];
        var share = Math.min(0.64, Math.max(0.40, 1.6 / (areaW / Math.max(1, areaH))));
        var columnW = areaW * share;
        var columnX = areaX + (areaW - columnW) / 2;
        var inset = welcome.borderSize;
        return {
            x: Math.round(columnX + welcome.gapsIn[3] + inset),
            y: Math.round(areaY + inset),
            w: Math.round(columnW - welcome.gapsIn[1] - welcome.gapsIn[3] - 2 * inset),
            h: Math.round(areaH - 2 * inset)
        };
    }

    function toggleHint(row) {
        welcome.cursor = row;
        welcome.hintRow = welcome.hintRow === row ? -1 : row;
    }

    function flip(row) {
        welcome.hintRow = -1;
        // The rows, top to bottom: the bar button, its look, floating
        // windows, the window button, the dock, the scratchpad's terminal, the
        // default layouts.
        if (row === 6)
            welcome.layouts = !welcome.layouts;
        else if (row === 5)
            welcome.scratchpad = welcome.scratchpadPlaces[(welcome.scratchpadPlaces.indexOf(welcome.scratchpad) + 1) % welcome.scratchpadPlaces.length];
        else if (row === 4)
            welcome.dockLauncher = !welcome.dockLauncher;
        else if (row === 3)
            // HOVER, then ALWAYS ON, then NEVER, then HOVER again.
            welcome.buttonsMode = welcome.buttonsMode === "hover" ? "always" : welcome.buttonsMode === "always" ? "off" : "hover";
        else if (row === 2)
            welcome.floatingButton = !welcome.floatingButton;
        else if (row === 1)
            welcome.widgetCompact = !welcome.widgetCompact;
        else if (row === 0)
            welcome.widgetOn = !welcome.widgetOn;
    }

    function done() {
        // The welcome card never uninstalls: its question is only Install?
        var widget = welcome.widgetOn === welcome.widgetWasOn ? "keep" : (welcome.widgetOn ? "show" : "hide");
        Quickshell.execDetached(["bash", welcome.applyScript, welcome.layouts ? "yes" : "no", welcome.buttonsMode === "off" ? "false" : welcome.buttonsMode === "always" ? "always" : "true", widget, String(welcome.floatingButton), String(welcome.widgetCompact), String(welcome.dockLauncher), welcome.scratchpad]);
        welcome.shown = false;
    }

    // Closed without Apply Changes: nothing changes, but the first-run card is still
    // not shown again.
    function dismiss() {
        if (welcome.firstRun)
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && date '+%F %T' > \"$1\"", "sh", welcome.markerPath]);
        welcome.shown = false;
    }

    // A click beside the card, or Esc: the welcome card has one way out,
    // Let's Go, so leaving it applies the answers as Let's Go does; leaving
    // the settings card is its Quit, which changes nothing.
    // The plugin's page, in the footer.
    readonly property string homepage: "https://github.com/hamilton-jr/omarchy-better-layouts"

    function leave() {
        if (welcome.firstRun)
            welcome.done();
        else
            welcome.dismiss();
    }

    IpcHandler {
        target: "hamilton-jr.better-layouts"
        function setup(): void {
            welcome.open(false);
        }
        // The welcome card as a first start shows it, to look at it again.
        // Done applies the answers, as it does then.
        function welcome(): void {
            welcome.open(true);
        }
        // Closes either card without applying anything.
        function close(): void {
            if (welcome.shown)
                welcome.dismiss();
        }
    }

    // No marker: this is the first start. Wait for the shell to settle (at
    // login) before showing the card.
    FileView {
        path: welcome.markerPath
        printErrors: false
        onLoadFailed: firstRunDelay.start()
    }

    Timer {
        id: firstRunDelay
        interval: 3000
        onTriggered: welcome.open(true)
    }

    // Whether the widget sits in a bar section other than the tray's drawer.
    function widgetShown() {
        try {
            var layout = (JSON.parse(String(shellFile.text() || "{}")).bar || {}).layout || {};
            for (var section in layout) {
                if (section === "tray" || !Array.isArray(layout[section]))
                    continue;
                for (var i = 0; i < layout[section].length; i++) {
                    var entry = layout[section][i];
                    if ((entry && entry.id !== undefined ? entry.id : entry) === welcome.pluginId)
                        return true;
                }
            }
        } catch (error) {}
        return false;
    }

    FileView {
        id: shellFile
        path: welcome.home + "/.config/omarchy/shell.json"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: settingsFile
        path: welcome.home + "/.config/omarchy/hamilton-jr.better-layouts.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // The keys in effect, written by hypr/better-layouts.lua when it loads.
    FileView {
        id: keysFile
        path: welcome.runtimeDir + "/better-layouts-keys.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                welcome.keys = JSON.parse(String(text() || "{}")) || {};
            } catch (error) {
                welcome.keys = {};
            }
        }
    }

    // The tips under the questions, in three columns: the bar button (its
    // clicks, its keys, the layout menu's keys), the workspace's other
    // windows, then Omarchy's own keys, which Better Layouts improves. A row
    // is a key or a click and what it does: [setting key] or "fixed", or a
    // "note" across the column. A key left unbound ("") is not listed.
    readonly property var keyGroups: [
        { title: "Bar Widget Button", rows: [
            { fixed: "Left click", text: "Layout menu" },
            { fixed: "Middle click", text: "These settings" },
            { fixed: "Right click", text: "New windows open behind" },
            { name: "menu", text: "Layout menu" },
            { name: "open_behind", text: "New windows open behind" },
            { note: "In the menu: j k or the arrows move, l or Enter picks, 1 to 5 pick at once, Space opens behind, Esc closes." }
        ] },
        { title: "Control Other Windows", rows: [
            { name: "close_others", text: "Close them" },
            { name: "minimize_others", text: "Minimize them" },
            { name: "restore_minimized", text: "Bring the minimized back" },
            { name: "loosen_minimized", text: "Hidden minimized ones to bubbles" },
            { note: "Or the mouse wheel over the bar button: up brings the minimized back, down turns the hidden ones into bubbles." }
        ] },
        { title: "Your Omarchy keys still work", rows: [
            { name: "next", text: "Next layout" },
            { name: "previous", text: "Previous layout" },
            { name: "float", text: "Float in the middle" },
            { name: "maximize", text: "To the layout's main spot" }
        ] }
    ]
    readonly property var shownGroups: {
        var groups = [];
        for (var g = 0; g < keyGroups.length; g++) {
            var rows = [];
            for (var i = 0; i < keyGroups[g].rows.length; i++) {
                var row = keyGroups[g].rows[i];
                if (row.note) {
                    rows.push({ key: "", text: row.note, note: true });
                    continue;
                }
                var key = String(row.fixed || welcome.keys[row.name] || "");
                if (key !== "")
                    rows.push({ key: key, text: row.text, note: false });
            }
            if (rows.length > 0)
                groups.push({ title: keyGroups[g].title, rows: rows });
        }
        return groups;
    }

    readonly property color foreground: Commons.Color.popups.text
    readonly property color background: Commons.Color.popups.background
    // The text dimmed toward the background, so it dims on light themes too.
    readonly property color dim: Qt.rgba(foreground.r + (background.r - foreground.r) * 0.35, foreground.g + (background.g - foreground.g) * 0.35, foreground.b + (background.b - foreground.b) * 0.35, 1)
    readonly property color accent: Commons.Color.accent

    PanelWindow {
        id: panel
        screen: welcome.targetScreen
        visible: welcome.shown && welcome.targetScreen !== null
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "better-layouts-welcome"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        onVisibleChanged: if (visible)
            keyCatcher.forceActiveFocus()

        Rectangle {
            anchors.fill: parent
            color: Util.alpha(Commons.Color.background, 0.7)
        }

        // A click beside the card closes it, as Esc does: nothing is saved.
        MouseArea {
            anchors.fill: parent
            onClicked: welcome.leave()
        }

        BorderSurface {
            id: card
            // A lone Stage window's place, taken down to `size` around its
            // centre, content and all (the user chose 80%), then made
            // `wider` (the user chose 20% more), its content's lines too.
            readonly property var box: welcome.stageBox(panel.width, panel.height)
            readonly property real size: 0.8
            readonly property real wider: 1.2
            x: Math.round(box.x + box.w * (1 - size * wider) / 2)
            y: Math.max(0, Math.round(box.y + (box.h - height) / 2))
            width: Math.round(box.w * size * wider)
            // Taller where its content wouldn't fit, as on a small screen with
            // a dock that keeps its room.
            height: Math.min(panel.height, Math.max(Math.round(box.h * size), Math.ceil(body.implicitHeight * body.zoom + Style.space(24) * 2)))
            radius: Style.cornerRadius
            color: Commons.Color.popups.background
            borderSpec: Border.flat(Commons.Color.popups.border, Style.normalBorderWidth)
            padding: Style.space(24)

            opacity: welcome.shown ? 1 : 0
            scale: welcome.shown ? 1 : 0.97
            Behavior on opacity {
                NumberAnimation {
                    duration: Style.duration(180)
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Style.duration(180)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Style.easeOut
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: keyCatcher.forceActiveFocus()
            }

            Item {
                id: keyCatcher
                anchors.fill: parent
                focus: true
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: function (event) {
                    var key = event.key;
                    if (key === Qt.Key_Escape) {
                        if (welcome.hintRow >= 0)
                            welcome.hintRow = -1;
                        else
                            welcome.leave();
                    } else if (event.text === "?") {
                        if (welcome.cursor < welcome.doneRow)
                            welcome.toggleHint(welcome.cursor);
                    } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
                        if (welcome.cursor === welcome.quitRow)
                            welcome.dismiss();
                        else
                            welcome.done();
                    } else if (key === Qt.Key_Space) {
                        if (welcome.cursor === welcome.doneRow)
                            welcome.done();
                        else if (welcome.cursor === welcome.quitRow)
                            welcome.dismiss();
                        else
                            welcome.flip(welcome.cursor);
                    } else if ((key === Qt.Key_Right || event.text === "l") && welcome.cursor < welcome.doneRow) {
                        welcome.lastRow = welcome.cursor;
                        welcome.cursor = welcome.doneRow;
                        welcome.hintRow = -1;
                    } else if ((key === Qt.Key_Left || event.text === "h") && welcome.cursor >= welcome.doneRow) {
                        welcome.cursor = welcome.lastRow;
                    } else if (key === Qt.Key_Down || key === Qt.Key_Tab || event.text === "j") {
                        welcome.cursor = (welcome.cursor + 1) % welcome.stops;
                        welcome.hintRow = -1;
                    } else if (key === Qt.Key_Up || key === Qt.Key_Backtab || event.text === "k") {
                        welcome.cursor = (welcome.cursor + welcome.stops - 1) % welcome.stops;
                        welcome.hintRow = -1;
                    } else {
                        return;
                    }
                    event.accepted = true;
                }
            }

            Column {
                id: body
                // Laid out at the card's usual size, then drawn larger to
                // fill Stage's middle: text, switches and button alike.
                readonly property real baseWidth: Style.space(620)
                readonly property real room: Style.space(48)
                // Fitted to the full Stage place, then taken down with the card.
                readonly property real zoom: card.size * Math.max(1, Math.min(2.2, (card.box.w - 2 * room) / baseWidth, (card.box.h - 2 * room) / Math.max(1, implicitHeight)))
                width: baseWidth * card.wider
                anchors.centerIn: parent
                scale: zoom
                spacing: Style.space(14)

                Column {
                    width: parent.width
                    spacing: Style.space(4)

                    // The name in the Omarchy wordmark's letters, centred,
                    // the second line half its size (PixelTitle.qml).
                    PixelTitle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "better layouts"
                        cell: 4 // 147 cells: 588 of the 620 the card's content is laid out in
                        color: welcome.accent
                        background: welcome.background
                    }
                    PixelTitle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "omarchy plugin"
                        cell: 2
                        color: welcome.accent
                        background: welcome.background
                    }
                    Item {
                        width: 1
                        height: Style.space(6)
                    }
                    // What the card is. The first time it is the welcome card,
                    // with the recommended answers; opened later it is the
                    // settings card.
                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        wrapMode: Text.WordWrap
                        horizontalAlignment: Text.AlignHCenter
                        topPadding: Style.space(4)
                        lineHeight: 1.15
                        text: welcome.firstRun ? "Welcome, this improves your layout experience.\nThese are our recommended configs:" : "Settings"
                        color: welcome.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.font.title
                        font.bold: true
                    }
                }

                // One question a row, answered YES or NO, the answers lined up
                // one under the other; the button that applies them beside
                // them, the two centred together.
                Row {
                    id: choices
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Style.space(28)

                Column {
                    id: questions
                    spacing: Style.space(4)

                    // The widest row's width, for every row, so their fills match.
                    readonly property real rowWidth: Math.ceil(Math.max(barQuestion.naturalRowWidth, compactQuestion.naturalRowWidth, floatingQuestion.naturalRowWidth, buttonQuestion.naturalRowWidth, dockQuestion.naturalRowWidth, scratchpadQuestion.naturalRowWidth, layoutsQuestion.naturalRowWidth, gestureNote.implicitWidth + Style.space(10)))

                    // The bar button pictured as on a Stage workspace, so it's
                    // plain which button this is.
                    WelcomeToggle {
                        id: barQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Show"
                        chipText: "Stage"
                        chipIcon: "\u{F003D}" // md-arrange_bring_forward, as on the bar
                        labelAfter: "on the bar?"
                        hintScale: body.zoom
                        hint: "The Better Layouts button on the bar names the workspace's layout\n(Float, Master, Scroll, Stage, Tile) and opens the layout menu:\n\n  left click     the layout menu\n  middle click   these settings\n  right click    new windows open behind the one you're in, on or off"
                        checked: welcome.widgetOn
                        hasCursor: welcome.cursor === 0
                        hintOpen: welcome.hintRow === 0
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(0)
                        onClicked: {
                            welcome.cursor = 0;
                            welcome.flip(0);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 0;
                        }
                    }
                    WelcomeToggle {
                        id: compactQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Bar Widget:"
                        hintScale: body.zoom
                        hint: "How the Better Layouts button looks on the bar:\n\n  NAME AND ICON   the workspace's layout by name, and the icon of\n                  where new windows open (in front, or behind)\n  ICON ONLY       just the icon, to keep the bar short; the layout's\n                  name is still in the layout menu\n\nThe clicks are the same either way."
                        checked: welcome.widgetCompact
                        options: ["NAME AND ICON", "ICON ONLY"]
                        selected: welcome.widgetCompact ? 1 : 0
                        onOptionClicked: function (index) {
                            welcome.cursor = 1;
                            welcome.hintRow = -1;
                            welcome.widgetCompact = index === 1;
                        }
                        hasCursor: welcome.cursor === 1
                        hintOpen: welcome.hintRow === 1
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(1)
                        onClicked: {
                            welcome.cursor = 1;
                            welcome.flip(1);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 1;
                        }
                    }
                    WelcomeToggle {
                        id: floatingQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Floating Windows:"
                        hintScale: body.zoom
                        hint: "What floating windows wear at the top, Layout Float's included:\n\n  TITLE BAR   Omarchy's own title bar: the window's name, and its\n              minimize, maximize, tile and close buttons\n  BUTTON      the Smart Window Button instead, as on tiled windows: no\n              bar, so the app gets that room. The same gestures,\n              with a right click tiling the window back\n\nWith the Smart Window Button on NEVER, floating windows keep the title\nbar."
                        checked: welcome.floatingButton
                        stateText: welcome.floatingButton ? "BUTTON" : "TITLE BAR"
                        hasCursor: welcome.cursor === 2
                        hintOpen: welcome.hintRow === 2
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(2)
                        onClicked: {
                            welcome.cursor = 2;
                            welcome.flip(2);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 2;
                        }
                    }
                    WelcomeToggle {
                        id: buttonQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Smart Window Button:"
                        hintScale: body.zoom
                        hint: "A button with Omarchy's logo in the top-right corner of each window\n(of floating windows too, when Floating Windows above says BUTTON).\nHOVER shows it while the mouse is in that corner; ALWAYS ON keeps it\nshown; NEVER turns it off.\n\n  click          close the window\n  drag           move the window (like SUPER + drag), the mouse jumping to\n                 its middle; the place it lands in is marked\n  wheel up       to the layout's main spot; already there, fill the\n                 screen; filled, minimize it to a bubble, where wheel up\n                 fills the screen again\n  wheel down     minimize it: floating, it waits as a bubble; tiled, out of\n                 sight, under the dot on the bar button, and comes back\n                 tiled; maximized and floating, back to the middle at\n                 Float's size\n  right click    float it in the middle (like SUPER + T); on a floating\n                 window, tile it back\n  right double   hide the button, to reach the app under it; it comes\n                 back once you focus another window"
                        checked: welcome.buttonsMode !== "off"
                        options: ["HOVER", "ALWAYS ON", "NEVER"]
                        selected: Math.max(0, welcome.buttonModes.indexOf(welcome.buttonsMode))
                        onOptionClicked: function (index) {
                            welcome.cursor = 3;
                            welcome.hintRow = -1;
                            welcome.buttonsMode = welcome.buttonModes[index];
                        }
                        hasCursor: welcome.cursor === 3
                        hintOpen: welcome.hintRow === 3
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(3)
                        onClicked: {
                            welcome.cursor = 3;
                            welcome.flip(3);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 3;
                        }
                    }
                    // The window button's gestures in brief, under its question
                    // like a subtitle, lined up with the question: "Mouse" and an
                    // arrow per button; the rows are made as wide as its longest.
                    Text {
                        id: gestureNote
                        width: questions.rowWidth
                        leftPadding: buttonQuestion.labelX
                        topPadding: -Style.space(4)
                        bottomPadding: Style.space(4)
                        // One "Mouse" and three arrows, drawn with box characters
                        // in the monospace font; single line spacing so the
                        // lines join.
                        textFormat: Text.PlainText
                        text: "       ┌─▸ left button: click to close or drag to move\nMouse ─┼─▸ wheel: roll up to maximize or down to minimize\n       └─▸ right button: click to float/tile or double click to hide"
                        color: welcome.dim
                        font.family: Style.font.family
                        font.pixelSize: Style.font.bodySmall
                    }
                    WelcomeToggle {
                        id: dockQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Dock Only Launches Apps?"
                        hintScale: body.zoom
                        hint: "YES makes the dock a plain app launcher, for every app:\n\n  left click     always opens a new window, on the workspace you're on\n  right click    goes to the app's open window; all minimized, brings the last\n                 one here, floating; not open, shows the app's menu\n  middle click   the app's menu: remove it from the dock, quit\n\nMinimized windows stay out of the dock:\n\n  floating       wait as bubbles from the bottom-left corner; a click brings\n                 one back to the middle, wheel up maximized, wheel down\n                 hides it, right click closes it\n  tiled          are hidden, with a small dot under the bar button's icon;\n                 rest the mouse there to list them, a click puts one back\n                 in its place, right click closes it, SUPER + PAGE UP\n                 brings all\n\nOnly the apps you pinned show in the dock, open or not, on both sides of the\nomarchy logo: click for the Omarchy menu, right click for all apps, middle\nclick for another look. This dock stands at the top or the bottom; always\nvisible, it keeps its room and windows end above it.\n\nNO leaves the dock as Omarchy has it."
                        checked: welcome.dockLauncher
                        hasCursor: welcome.cursor === 4
                        hintOpen: welcome.hintRow === 4
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(4)
                        onClicked: {
                            welcome.cursor = 4;
                            welcome.flip(4);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 4;
                        }
                    }
                    WelcomeToggle {
                        id: scratchpadQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Terminal in Empty Scratchpad:"
                        hintScale: body.zoom
                        hint: "SUPER + S on an empty scratchpad opens your default terminal in it, floating\nover a quarter of the screen, ready to type in. Pick where:\n\n  NO        the scratchpad opens empty, as Omarchy has it\n  \u{F005B} \u{F005C} \u{F0042} \u{F0043}   in that corner of the screen, clear of the bar\n  CENTER    in the middle\n\nA terminal already there moves to the place you pick. Close it, and the next\nSUPER + S opens a fresh one. With a window in it, the scratchpad opens as it is."
                        checked: welcome.scratchpad !== "off"
                        options: welcome.scratchpadWords
                        selected: Math.max(0, welcome.scratchpadPlaces.indexOf(welcome.scratchpad))
                        onOptionClicked: function (index) {
                            welcome.cursor = 5;
                            welcome.hintRow = -1;
                            welcome.scratchpad = welcome.scratchpadPlaces[index];
                        }
                        hasCursor: welcome.cursor === 5
                        hintOpen: welcome.hintRow === 5
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(5)
                        onClicked: {
                            welcome.cursor = 5;
                            welcome.flip(5);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 5;
                        }
                    }
                    WelcomeToggle {
                        id: layoutsQuestion
                        rowWidth: questions.rowWidth
                        stateTexts: welcome.answerWords
                        label: "Set Default Layouts?"
                        hintScale: body.zoom
                        hint: "Gives workspaces 1 to 5 a layout each, so every layout is one workspace away:\n\n  1 \u2192 Float    windows float freely, where you put them\n  2 \u2192 Master   one big window on the left, the others stacked beside it\n  3 \u2192 Scroll   windows side by side in a row you scroll through\n  4 \u2192 Stage    the window you're in alone in the middle, the others as\n               live thumbnails at the sides\n  5 \u2192 Tile     the screen split between all the windows\n\nIn Master and Stage new windows open behind the one you're in, which keeps\nits place; in the others, in front. A right click on the bar button or\nSUPER + END switches it, until you pick another layout.\n\nOnly workspaces with no window in view change (minimized ones don't count).\nChange a workspace's layout any time with SUPER + L, or pick one in the\nlayout menu (SUPER + CTRL + L)."
                        checked: welcome.layouts
                        hasCursor: welcome.cursor === 6
                        hintOpen: welcome.hintRow === 6
                        hintRoom: body.width
                        hintLeft: choices.x
                        onHintClicked: welcome.toggleHint(6)
                        onClicked: {
                            welcome.cursor = 6;
                            welcome.flip(6);
                        }
                        onHovered: function (isHovered) {
                            if (isHovered)
                                welcome.cursor = 6;
                        }
                    }
                }

                // The card's buttons, beside the questions, shaped like keys
                // (KeyButton.qml): on the welcome card one, Let's Go with
                // Omarchy's logo; on the settings card Apply Changes, and
                // Quit under it, which closes without changing anything.
                Column {
                    id: buttons
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(10)
                    readonly property real keyWidth: Math.max(goButton.naturalWidth, quitButton.visible ? quitButton.naturalWidth : 0)

                    KeyButton {
                        id: goButton
                        minWidth: buttons.keyWidth
                        text: welcome.firstRun ? "Let's Go" : "Apply Changes"
                        icon: welcome.firstRun ? "\ue900" : ""
                        iconFont: "omarchy"
                        primary: true
                        accent: welcome.accent
                        foreground: welcome.foreground
                        hasCursor: welcome.cursor === welcome.doneRow
                        onClicked: welcome.done()
                        onHovered: welcome.cursor = welcome.doneRow
                    }
                    KeyButton {
                        id: quitButton
                        visible: !welcome.firstRun
                        minWidth: buttons.keyWidth
                        text: "Quit"
                        primary: false
                        accent: welcome.accent
                        foreground: welcome.foreground
                        hasCursor: welcome.cursor === welcome.quitRow
                        onClicked: welcome.dismiss()
                        onHovered: welcome.cursor = welcome.quitRow
                    }
                }
                }

                // How to come back here later, with the bar button pictured as
                // in the first question.
                Row {
                    id: comeBack
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Style.space(8)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: welcome.firstRun ? "Open these settings again with a middle click on" : "Middle click on"
                        color: welcome.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: comeBackChip.implicitWidth + Style.space(16)
                        height: comeBackChip.implicitHeight + Style.space(8)
                        radius: Style.cornerRadius > 0 ? Style.space(4) : 0
                        color: Commons.Color.popups.background
                        border.width: Math.max(1, Style.normalBorderWidth)
                        border.color: welcome.dim

                        Row {
                            id: comeBackChip
                            anchors.centerIn: parent
                            spacing: Style.space(6)

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: "Stage"
                                color: welcome.foreground
                                font.family: Style.font.family
                                font.pixelSize: Style.font.body
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: "\u{F003D}" // md-arrange_bring_forward, as on the bar
                                rotation: 180
                                color: welcome.foreground
                                font.family: Style.font.family
                                font.pixelSize: Style.font.body
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: welcome.firstRun ? "on the bar." : "on the bar to open this panel again."
                        color: welcome.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                    }
                }

                // The tips: a column per group, each of the same width, in a
                // smaller font: the key or click in the accent colour, what it
                // does close beside it (wrapped when long), a note across.
                // The plugin's page goes in the room left under the second
                // and third columns (the first is the longest), at the
                // bottom, level with the first column's last line.
                Item {
                    id: tips
                    width: parent.width
                    readonly property real sideHeight: {
                        var tallest = 0;
                        for (var i = 1; i < groupRepeater.count; i++) {
                            var item = groupRepeater.itemAt(i);
                            if (item)
                                tallest = Math.max(tallest, item.implicitHeight);
                        }
                        return tallest;
                    }
                    implicitHeight: Math.max(keyList.implicitHeight, sideHeight + Style.space(14) + link.implicitHeight)

                // A click opens the page in the browser and leaves the card
                // as a click outside would.
                Text {
                    id: link
                    anchors.bottom: parent.bottom
                    x: keyList.columnWidth + keyList.spacing + Math.round((keyList.columnWidth * 2 + keyList.spacing - implicitWidth) / 2)
                    textFormat: Text.PlainText
                    text: welcome.homepage
                    color: linkMouse.containsMouse ? welcome.accent : welcome.dim
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    font.underline: linkMouse.containsMouse

                    MouseArea {
                        id: linkMouse
                        anchors.fill: parent
                        anchors.margins: -Style.space(4)
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Qt.openUrlExternally(welcome.homepage);
                            welcome.leave();
                        }
                    }
                }

                Row {
                    id: keyList
                    width: parent.width
                    spacing: Style.space(24)
                    readonly property real columnWidth: Math.floor((width - spacing * Math.max(0, welcome.shownGroups.length - 1)) / Math.max(1, welcome.shownGroups.length))

                    Repeater {
                        id: groupRepeater
                        model: welcome.shownGroups

                        Column {
                            id: group
                            required property var modelData
                            width: keyList.columnWidth
                            spacing: Style.space(4)

                            // This column's widest key, so its words line up.
                            readonly property real keyWidth: {
                                var widest = 0;
                                for (var i = 0; i < groupMeasure.count; i++) {
                                    var item = groupMeasure.itemAt(i);
                                    if (item)
                                        widest = Math.max(widest, item.implicitWidth);
                                }
                                return widest;
                            }

                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                textFormat: Text.PlainText
                                text: group.modelData.title
                                color: welcome.foreground
                                font.family: Style.font.family
                                font.pixelSize: Style.font.body
                                font.bold: true
                                bottomPadding: Style.space(2)
                            }

                            Repeater {
                                model: group.modelData.rows
                                delegate: Item {
                                    id: tip
                                    required property var modelData
                                    width: group.width
                                    implicitHeight: modelData.note ? noteText.implicitHeight : Math.max(keyText.implicitHeight, whatText.implicitHeight)

                                    Text {
                                        id: keyText
                                        visible: !tip.modelData.note
                                        width: group.keyWidth
                                        textFormat: Text.PlainText
                                        text: tip.modelData.key
                                        color: welcome.accent
                                        font.family: Style.font.family
                                        font.pixelSize: Style.font.bodySmall
                                    }
                                    Text {
                                        id: whatText
                                        visible: !tip.modelData.note
                                        x: group.keyWidth + Style.space(8)
                                        width: tip.width - x
                                        wrapMode: Text.WordWrap
                                        textFormat: Text.PlainText
                                        text: tip.modelData.text
                                        color: welcome.foreground
                                        font.family: Style.font.family
                                        font.pixelSize: Style.font.bodySmall
                                    }
                                    Text {
                                        id: noteText
                                        visible: tip.modelData.note
                                        width: tip.width
                                        topPadding: Style.space(4)
                                        wrapMode: Text.WordWrap
                                        textFormat: Text.PlainText
                                        text: tip.modelData.text
                                        color: welcome.dim
                                        font.family: Style.font.family
                                        font.pixelSize: Style.font.bodySmall
                                    }
                                }
                            }

                            Repeater {
                                id: groupMeasure
                                model: group.modelData.rows
                                delegate: Text {
                                    required property var modelData
                                    visible: false
                                    textFormat: Text.PlainText
                                    text: modelData.key
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.bodySmall
                                }
                            }
                        }
                    }
                }

                }

            }
        }
    }
}
