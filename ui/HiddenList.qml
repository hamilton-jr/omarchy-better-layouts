import QtQuick
import Quickshell
import qs.Commons

// The hidden windows of the workspace, as tabs under the bar button while the
// pointer rests on it, each like a window put away: minimized tiled ones, and loose ones whose bubble was
// put away. The last one hidden comes first. A click on one brings it back:
// a tiled one to its place, a loose one to the middle (hypr/minimized.lua,
// put_back). A right click closes the window (hypr/minimized.lua, close).
// The list goes when the pointer leaves it, or on a click or a turn
// of the wheel on the button.
Item {
    id: list

    required property Item anchorItem
    required property var bar
    // The pointer is on the button.
    required property bool pointed
    // Something else of the button's is open.
    required property bool blocked
    // Those of the workspace in view: { toplevel, address }, last hidden first.
    required property var windows

    readonly property int openDelay: 350
    readonly property int closeDelay: 250 // time to get from the button to the list

    // After a right click the next tab comes under the pointer: a second one
    // this soon (a double click) doesn't close that window too.
    readonly property int closeRest: 500
    property double closedAt: 0

    property bool open: false
    readonly property int maxRows: 12

    function close() {
        openTimer.stop();
        open = false;
    }

    onPointedChanged: settle()
    onBlockedChanged: if (blocked) close()
    onWindowsChanged: if (windows.length === 0) close()

    function settle() {
        if (pointed || hover.hovered) {
            closeTimer.stop();
            if (pointed && !open && !blocked && windows.length > 0) {
                look.read();
                openTimer.restart();
            }
        } else {
            openTimer.stop();
            closeTimer.restart();
        }
    }

    Timer {
        id: openTimer
        interval: list.openDelay
        onTriggered: list.open = list.pointed && !list.blocked && list.windows.length > 0
    }

    Timer {
        id: closeTimer
        interval: list.closeDelay
        onTriggered: list.open = false
    }

    WindowInfo {
        id: info
    }

    WindowLook {
        id: look
    }

    FontMetrics {
        id: metrics
        font.family: Style.font.family
        font.pixelSize: Style.font.body
    }

    readonly property int tabHeight: 30
    readonly property int tabPadding: 10
    readonly property int tabGap: 6
    readonly property int tabMaxWidth: 240
    readonly property int iconSize: 16
    readonly property int iconGap: 8
    // Every tab as wide as the widest, up to tabMaxWidth.
    readonly property int tabWidth: {
        var widest = 0;
        for (var i = 0; i < windows.length; i++)
            widest = Math.max(widest, metrics.advanceWidth(info.titleFor(windows[i].toplevel)));
        return Math.min(tabMaxWidth, Math.ceil(widest) + 2 + tabPadding * 2 + iconSize + iconGap);
    }

    // Placed and shown as the shell's own popup cards (PopupCard), without the
    // card: nothing around the tabs, nor between them.
    PopupWindow {
        id: popup

        readonly property int margin: Style.gapsOut
        readonly property int rows: Math.min(list.maxRows, list.windows.length)

        visible: list.open || tabs.opacity > 0
        color: "transparent"
        mask: Region { item: list.open ? tabs : null }
        implicitWidth: Math.max(1, list.tabWidth)
        implicitHeight: Math.max(1, rows * (list.tabHeight + list.tabGap) - list.tabGap)

        anchor {
            window: list.anchorItem ? list.anchorItem.QsWindow.window : null
            adjustment: PopupAdjustment.Slide
            edges: Edges.Top | Edges.Left
            gravity: Edges.Bottom | Edges.Right
            rect.width: 1
            rect.height: 1

            onAnchoring: {
                var target = list.anchorItem;
                var window = target ? target.QsWindow.window : null;
                if (!window || !list.bar)
                    return;
                var side = list.bar.position;
                var width = popup.implicitWidth, height = popup.implicitHeight, margin = popup.margin;
                var x = side === "left" ? target.width + margin : side === "right" ? -width - margin : (target.width - width) / 2;
                var y = side === "bottom" ? -height - margin : side === "top" ? target.height + margin : (target.height - height) / 2;
                var point = window.contentItem.mapFromItem(target, x, y);
                if (side === "top" || side === "bottom")
                    point.x = Math.max(margin, Math.min(point.x, window.width - width - margin));
                else
                    point.y = Math.max(margin, Math.min(point.y, window.height - height - margin));
                popup.anchor.rect.x = Math.round(point.x);
                popup.anchor.rect.y = Math.round(point.y);
            }
        }

        ListView {
            id: tabs
            anchors.fill: parent
            spacing: list.tabGap
            clip: interactive
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel {
                values: list.windows
                objectProp: "address"
            }

            property real shown: list.open ? 1 : 0
            Behavior on shown {
                id: showing
                NumberAnimation {
                    duration: Style.duration(showing.targetValue > 0 ? 180 : 120)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Style.easeOut
                }
            }
            opacity: shown
            scale: 0.97 + 0.03 * shown
            transformOrigin: !list.bar || list.bar.position === "top" ? Item.Top
                : list.bar.position === "bottom" ? Item.Bottom
                : list.bar.position === "left" ? Item.Left : Item.Right

            HoverHandler {
                id: hover
                onHoveredChanged: list.settle()
            }

            delegate: Rectangle {
                id: tab
                required property var modelData
                // Told to close: faded until it is gone.
                property bool closing: false
                opacity: closing ? 0.4 : 1
                width: list.tabWidth
                height: list.tabHeight
                color: area.pressed ? look.pressColor : area.containsMouse ? look.hoverColor : look.barColor
                // Hyprland rounds the window inside its border; the tab's edge
                // is the border's outer edge.
                radius: look.rounding > 0 ? look.rounding + look.borderSize : 0
                border.width: Math.max(1, look.borderSize)
                border.color: area.containsMouse ? look.activeBorder : look.borderColor

                Image {
                    id: icon
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: list.tabPadding
                    width: list.iconSize
                    height: list.iconSize
                    sourceSize: Qt.size(list.iconSize * 2, list.iconSize * 2)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    source: info.iconFor(tab.modelData.toplevel)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: icon.right
                    anchors.leftMargin: list.iconGap
                    anchors.right: parent.right
                    anchors.rightMargin: list.tabPadding
                    textFormat: Text.PlainText
                    text: info.titleFor(tab.modelData.toplevel)
                    elide: Text.ElideRight
                    color: look.textColor
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function (mouse) {
                        if (tab.closing)
                            return;
                        var action = "put_back";
                        if (mouse.button === Qt.RightButton) {
                            if (Date.now() - list.closedAt < list.closeRest)
                                return;
                            list.closedAt = Date.now();
                            tab.closing = true;
                            action = "close";
                        }
                        Quickshell.execDetached(["hyprctl", "eval",
                            "if better_layouts and better_layouts.minimized and better_layouts.minimized." + action + " then better_layouts.minimized." + action + "(\"0x" + tab.modelData.address + "\") end"]);
                    }
                }
            }
        }
    }

    // The bar closes one popup when another opens.
    onOpenChanged: {
        if (!bar)
            return;
        if (open)
            bar.requestPopout(list);
        else if (bar.activePopout === list)
            bar.releasePopout(list);
    }
}
