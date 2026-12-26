import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The hidden windows of the workspace, listed under the bar button while the
// pointer rests on it: minimized tiled ones, and loose ones whose bubble was
// put away. The last one hidden comes first. A click on one brings it back:
// a tiled one to its place, a loose one to the middle (hypr/minimized.lua,
// put_back). The list goes when the pointer leaves it, or on a click or a turn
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

    property bool open: false
    readonly property int maxRows: 12

    // The bar closes one popup when another opens.
    function close() {
        openTimer.stop();
        open = false;
    }

    onPointedChanged: settle()
    onBlockedChanged: if (blocked) close()
    onWindowsChanged: if (windows.length === 0) close()

    function settle() {
        if (pointed || card.containsMouse) {
            closeTimer.stop();
            if (pointed && !open && !blocked && windows.length > 0)
                openTimer.restart();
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

    FontMetrics {
        id: metrics
        font.family: Style.font.family
        font.pixelSize: Style.font.body
    }

    readonly property int iconSize: Math.round(Style.font.body * 1.4)

    PopupCard {
        id: card
        anchorItem: list.anchorItem
        bar: list.bar
        owner: list
        triggerMode: "hover"
        open: list.open
        padding: Style.space(8)
        onContainsMouseChanged: list.settle()

        contentWidth: {
            var widest = 0;
            for (var i = 0; i < list.windows.length; i++)
                widest = Math.max(widest, metrics.advanceWidth(info.titleFor(list.windows[i].toplevel)));
            var around = Style.spacing.controlPaddingX * 2 + list.iconSize + Style.spacing.md + verticalContentInset;
            return fittedContentWidth(Math.ceil(widest) + 2 + around, Style.space(360));
        }
        contentHeight: fittedContentHeight(Math.min(list.maxRows, list.windows.length) * Style.spacing.popupRowHeight)

        ListView {
            anchors.fill: parent
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel {
                values: list.windows
                objectProp: "address"
            }

            delegate: Rectangle {
                id: row
                required property var modelData
                width: ListView.view ? ListView.view.width : 0
                height: Style.spacing.popupRowHeight
                radius: Style.cornerRadius
                color: area.containsMouse ? Style.hoverFill : "transparent"

                Image {
                    id: icon
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Style.spacing.controlPaddingX
                    width: list.iconSize
                    height: list.iconSize
                    sourceSize: Qt.size(list.iconSize * 2, list.iconSize * 2)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    source: info.iconFor(row.modelData.toplevel)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: icon.right
                    anchors.leftMargin: Style.spacing.md
                    anchors.right: parent.right
                    anchors.rightMargin: Style.spacing.controlPaddingX
                    textFormat: Text.PlainText
                    text: info.titleFor(row.modelData.toplevel)
                    elide: Text.ElideRight
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["hyprctl", "eval",
                        "if better_layouts and better_layouts.minimized and better_layouts.minimized.put_back then better_layouts.minimized.put_back(\"0x" + row.modelData.address + "\") end"])
                }
            }
        }
    }
}
