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
    property bool buttonsOn: true
    // Better Layouts' widget (BarWidget.qml) shown on the bar: YES puts it in
    // a bar section, NO tucks it into the tray (scripts/setup-apply.sh). It
    // starts as it is now, so the answer the installer gave stands.
    property bool widgetOn: true
    property bool widgetWasOn: true
    readonly property string pluginId: "hamilton-jr.better-layouts"
    property int cursor: 0 // 0-2 the rows, 3 the button (Let's Go, Apply Changes)
    property int lastRow: 0 // the row Left goes back to from the button
    property int hintRow: -1 // the row whose hint is open, -1 none
    readonly property int doneRow: 3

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
        welcome.buttonsOn = settings.window_buttons !== false;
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
        if (row === 0)
            welcome.layouts = !welcome.layouts;
        else if (row === 1)
            welcome.buttonsOn = !welcome.buttonsOn;
        else if (row === 2)
            welcome.widgetOn = !welcome.widgetOn;
    }

    function done() {
        // The welcome card never uninstalls: its question is only Install?
        var widget = welcome.widgetOn === welcome.widgetWasOn ? "keep" : (welcome.widgetOn ? "show" : "hide");
        Quickshell.execDetached(["bash", welcome.applyScript, welcome.layouts ? "yes" : "no", String(welcome.buttonsOn), widget]);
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
    // Let's Go, so leaving it applies the answers as Let's Go does; the
    // settings card closes without changing anything.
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

    // [setting key, or a fixed key in "fixed"], what it does. A key left
    // unbound ("") is not listed.
    readonly property var keyRows: [
        { name: "next", text: "Next layout" },
        { name: "previous", text: "Previous layout" },
        { name: "menu", text: "Layout menu" },
        { fixed: "SUPER + drag", text: "Move a window; its place waits for it" },
        { name: "float", text: "Float a window in the middle" },
        { name: "maximize", text: "Window to the layout's main spot" },
        { name: "open_behind", text: "New windows open behind (this workspace)" },
        { name: "close_others", text: "Close the other windows" },
        { name: "minimize_others", text: "Minimize the other windows" },
        { name: "restore_minimized", text: "Bring the minimized ones back" }
    ]
    readonly property var shownKeys: {
        var rows = [];
        for (var i = 0; i < keyRows.length; i++) {
            var row = keyRows[i];
            var key = row.fixed || welcome.keys[row.name] || "";
            if (key !== "")
                rows.push({ key: String(key), text: row.text });
        }
        return rows;
    }

    readonly property color foreground: Commons.Color.popups.text
    readonly property color dim: Qt.darker(Commons.Color.popups.text, 1.5)
    readonly property color accent: Commons.Color.accent
    // The question the rows' text size is fitted to.
    readonly property string longestLabel: "Show Better Layouts Widget on the bar?"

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
            y: Math.round(box.y + box.h * (1 - size) / 2)
            width: Math.round(box.w * size * wider)
            height: Math.round(box.h * size)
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
                        welcome.done();
                    } else if (key === Qt.Key_Space) {
                        if (welcome.cursor === welcome.doneRow)
                            welcome.done();
                        else
                            welcome.flip(welcome.cursor);
                    } else if ((key === Qt.Key_Right || event.text === "l") && welcome.cursor < welcome.doneRow) {
                        welcome.lastRow = welcome.cursor;
                        welcome.cursor = welcome.doneRow;
                        welcome.hintRow = -1;
                    } else if ((key === Qt.Key_Left || event.text === "h") && welcome.cursor === welcome.doneRow) {
                        welcome.cursor = welcome.lastRow;
                    } else if (key === Qt.Key_Down || key === Qt.Key_Tab || event.text === "j") {
                        welcome.cursor = (welcome.cursor + 1) % (welcome.doneRow + 1);
                        welcome.hintRow = -1;
                    } else if (key === Qt.Key_Up || key === Qt.Key_Backtab || event.text === "k") {
                        welcome.cursor = (welcome.cursor + welcome.doneRow) % (welcome.doneRow + 1);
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
                    }
                    PixelTitle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "omarchy plugin"
                        cell: 2
                        color: welcome.accent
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
                    spacing: Style.space(36)

                Column {
                    id: questions
                    spacing: Style.space(4)

                    // The longest question's width, for every row.
                    readonly property real labelWidth: Math.ceil(longestQuestion.advanceWidth) + Style.space(2)

                    TextMetrics {
                        id: longestQuestion
                        font.family: Style.font.family
                        font.pixelSize: Style.font.subtitle
                        text: welcome.longestLabel
                    }

                    WelcomeToggle {
                        id: firstQuestion
                        labelWidth: questions.labelWidth
                        label: "Set Default Layouts?"
                        hintScale: body.zoom
                        hint: "Gives workspaces 1 to 5 a layout each, so every layout is one workspace away:\n\n  1 \u2192 Float    windows float freely, where you put them\n  2 \u2192 Master   one big window on the left, the others stacked beside it\n  3 \u2192 Scroll   windows side by side in a row you scroll through\n  4 \u2192 Stage    the window you're in alone in the middle, the others as\n               live thumbnails at the sides\n  5 \u2192 Tile     the screen split between all the windows\n\nOnly empty workspaces change: a workspace with windows keeps its layout.\nChange a workspace's layout any time with SUPER + L, or pick one in the\nlayout menu (SUPER + CTRL + L)."
                        checked: welcome.layouts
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
                        labelWidth: questions.labelWidth
                        label: "Hover Buttons?"
                        hintScale: body.zoom
                        hint: "Small buttons on tiled windows, outside Float. They show only while the\nmouse is in the window's top-right corner, so they never cover the app:\n\n  minimize   send it to a small tab in the bottom-right corner\n  maximize   give it the layout's main spot, or fill the screen\n  float      let it float in the middle (SUPER + T does the same)\n  close      close the window\n  move       press and drag it to another place (like SUPER + drag)\n\nFloating windows keep Omarchy's own title bar buttons either way."
                        checked: welcome.buttonsOn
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
                        labelWidth: questions.labelWidth
                        label: "Show Better Layouts Widget on the bar?"
                        hintScale: body.zoom
                        hint: "The Better Layouts button on the bar names the workspace's layout\n(Float, Master, Scroll, Stage, Tile) and opens the layout menu:\n\n  left click     the layout menu\n  middle click   these settings\n  right click    new windows open behind the one you're in, on or off\n\nNO tucks the button into the bar's tray: it's out of sight, and Better\nLayouts keeps working.\n\nCareful: taking the button off the bar turns Better Layouts off. A notice\nthen offers to turn it on again."
                        checked: welcome.widgetOn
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
                }

                // The card's one button, beside the questions, looking like a
                // key you press: filled with the accent, a darker edge under
                // it that it sinks into when pressed, lighter under the mouse
                // or the cursor. Let's Go with Omarchy's logo on the welcome
                // card, Apply Changes on the settings card.
                Item {
                    id: goButton
                    readonly property bool hot: welcome.cursor === welcome.doneRow || goMouse.containsMouse
                    readonly property real depth: Style.space(4)
                    anchors.verticalCenter: parent.verticalCenter
                    width: goLabel.implicitWidth + Style.space(44)
                    height: goLabel.implicitHeight + Style.space(26) + depth

                    // The edge under the key.
                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: goButton.depth
                        radius: Style.cornerRadius > 0 ? Style.space(10) : 0
                        color: Qt.darker(welcome.accent, 1.8)
                    }

                    Rectangle {
                        id: goFace
                        width: parent.width
                        height: parent.height - goButton.depth
                        y: goMouse.pressed ? goButton.depth : 0
                        radius: Style.cornerRadius > 0 ? Style.space(10) : 0
                        color: goButton.hot ? Qt.lighter(welcome.accent, 1.12) : welcome.accent
                        border.width: welcome.cursor === welcome.doneRow ? Math.max(2, Style.normalBorderWidth * 2) : 0
                        border.color: welcome.foreground

                        Behavior on color { ColorAnimation { duration: Style.duration(100) } }
                        Behavior on y { NumberAnimation { duration: Style.duration(60) } }

                        Row {
                            id: goLabel
                            anchors.centerIn: parent
                            spacing: Style.space(12)

                            // Omarchy's logo, as on its menu button.
                            Text {
                                visible: welcome.firstRun
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: "\ue900"
                                color: Commons.Color.popups.background
                                font.family: "omarchy"
                                font.pixelSize: Style.font.title * 1.3
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: welcome.firstRun ? "Let's Go" : "Apply Changes"
                                color: Commons.Color.popups.background
                                font.family: Style.font.family
                                font.pixelSize: Style.font.title
                                font.bold: true
                            }
                        }
                    }

                    MouseArea {
                        id: goMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: welcome.done()
                        onContainsMouseChanged: {
                            if (containsMouse)
                                welcome.cursor = welcome.doneRow;
                        }
                    }
                }
                }

                Column {
                    id: keyList
                    width: parent.width
                    spacing: Style.space(6)

                    // The widest key, so the descriptions line up.
                    readonly property real keyWidth: {
                        var widest = 0;
                        for (var i = 0; i < keyMeasure.count; i++) {
                            var item = keyMeasure.itemAt(i);
                            if (item)
                                widest = Math.max(widest, item.implicitWidth);
                        }
                        return widest;
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: "Main keys"
                        color: welcome.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.font.subtitle
                        font.bold: true
                    }

                    // The rows: key in the accent colour, aligned in a column,
                    // and what it does beside it.
                    Column {
                        width: parent.width
                        spacing: Style.space(4)

                        Repeater {
                            model: welcome.shownKeys
                            delegate: Row {
                                required property var modelData
                                spacing: Style.space(16)

                                Text {
                                    textFormat: Text.PlainText
                                    width: keyList.keyWidth
                                    text: modelData.key
                                    color: welcome.accent
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.body
                                }
                                Text {
                                    textFormat: Text.PlainText
                                    text: modelData.text
                                    color: welcome.foreground
                                    font.family: Style.font.family
                                    font.pixelSize: Style.font.body
                                }
                            }
                        }
                    }

                    Repeater {
                        id: keyMeasure
                        model: welcome.shownKeys
                        delegate: Text {
                            required property var modelData
                            visible: false
                            textFormat: Text.PlainText
                            text: modelData.key
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
                        }
                    }
                }

                // How to drive the card, centred like the title.
                Column {
                    width: parent.width
                    spacing: Style.space(2)

                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                        text: welcome.firstRun ? "Space switches, ? explains, Enter or a click outside: Let's Go." : "Space switches, ? explains, Enter applies, Esc or a click outside closes."
                        color: welcome.dim
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                    }
                    Text {
                        textFormat: Text.PlainText
                        width: parent.width
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                        text: "Back here later: omarchy-shell hamilton-jr.better-layouts setup"
                        color: welcome.dim
                        font.family: Style.font.family
                        font.pixelSize: Style.font.caption
                    }
                }
            }
        }
    }
}
