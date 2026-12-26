import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ui"

// Better Layouts' button on the bar: the workspace's layout (and which way
// new windows open), a keyboard-driven layout menu on a left click, open
// behind on a right click, the settings card on a middle click, and the
// minimized windows back (or into bubbles) with the wheel. Hidden, it waits in
// the tray; taken off the bar, Better Layouts turns off with it.
BarWidget {
  id: root
  moduleName: "hamilton-jr.better-layouts"

  readonly property var monitor: Hyprland.focusedMonitor
  readonly property string scripts: decodeURIComponent(Qt.resolvedUrl("scripts/").toString().replace(/^file:\/\//, ""))
  readonly property string layoutScript: root.scripts + "layout-current.sh"
  // Prints "semi" when the workspace has tiled windows and windows you let
  // loose (SUPER + T, the window buttons, Float); the button then says Semi.
  readonly property string semiScript: root.scripts + "layout-semi.sh"
  property string layoutKey: "other"
  // Semi is shown, never picked: the menu, SUPER + L and the rest keep
  // working from layoutKey, the layout the tiled windows are in.
  property bool semi: false
  property bool refreshPending: false
  property bool menuOpen: false
  // The row the arrow keys are on.
  property int cursor: 0
  // The shell's panel toggle (scripts/layout-menu.sh) finds the menu through
  // open(), close() and this.
  readonly property bool opened: menuOpen

  readonly property string setScript: root.scripts + "layout-set.sh"
  readonly property string openBehindScript: root.scripts + "open-behind-toggle.sh"
  // Listed by their shown names in alphabetical order, re-sorted when the
  // language (and so the names) changes.
  readonly property var choices: ["tile", "float", "scroll", "stage", "master"].sort(function(a, b) {
    return strings.t("layout." + a).localeCompare(strings.t("layout." + b))
  })

  // Workspaces where new windows open behind (Better Layouts' SUPER + END),
  // from its state file; the button marks the focused one with an icon.
  property var openBehindIds: []
  readonly property int workspaceId: root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  readonly property bool openBehind: root.openBehindIds.indexOf(root.workspaceId) >= 0
  // Which way new windows open on this workspace, always after the layout's
  // name: the front window filled (in front, the default) or the back one
  // (open behind). Turned half round, so the front window sits below and to
  // the right of the one behind.
  readonly property string openBehindIcon: root.openBehind ? "\u{F003F}" // md-arrange_send_backward
    : "\u{F003D}" // md-arrange_bring_forward

  // The button draws its text as one line, with no way to turn one glyph; so
  // the text keeps blank room for the icon and the icon is drawn over it.
  // On a vertical bar the text is turned anyway: the icon stays in it there.
  readonly property bool iconApart: !button.vertical
  readonly property string iconRoom: {
    var space = spaceSizer.advanceWidth
    var count = space > 0 ? Math.max(1, Math.ceil(iconMetrics.advanceWidth(root.openBehindIcon) / space)) : 2
    return " ".repeat(count)
  }

  // While the dock only launches apps (dock_launcher in the settings file), a
  // tiled window minimized shows nowhere, nor does a loose one put out of
  // sight (the wheel down on its bubble): a dot under the icon says this
  // workspace has some (SUPER + PAGE_UP brings them back), and the pointer
  // resting on the button lists them (ui/HiddenList.qml). The window list is
  // kept fresh by ui/MinimizedShelf.qml.
  property bool dockLauncher: false
  // Every hidden window, from any workspace: { toplevel, address, tags, used }.
  readonly property var hiddenWindows: {
    var out = []
    if (!root.dockLauncher) return out
    var all = Hyprland.toplevels.values
    for (var i = 0; i < all.length; i++) {
      var info = all[i] ? all[i].lastIpcObject : null
      if (!info || !all[i].workspace || all[i].workspace.name !== "special:better-layouts-minimized") continue
      var tags = (info.tags || []).map(function(tag) { return String(tag).replace(/\*$/, "") })
      if (!info.floating || tags.indexOf("better-layouts-hidden") >= 0)
        out.push({ toplevel: all[i], address: String(all[i].address).replace(/^0x/, ""), tags: tags, used: info.focusHistoryID || 0 })
    }
    return out
  }
  // Their addresses, the last one hidden first. Several at once (the shell
  // just started) go by which was used last.
  property var hiddenOrder: []
  onHiddenWindowsChanged: {
    var now = root.hiddenWindows.map(function(window) { return window.address })
    var kept = root.hiddenOrder.filter(function(address) { return now.indexOf(address) >= 0 })
    var added = root.hiddenWindows.filter(function(window) { return kept.indexOf(window.address) < 0 })
      .sort(function(a, b) { return a.used - b.used }).map(function(window) { return window.address })
    if (added.length > 0 || kept.length !== root.hiddenOrder.length) root.hiddenOrder = added.concat(kept)
  }
  readonly property var hiddenHere: {
    var from = "omarchy-minimized-from-" + root.workspaceId
    var order = root.hiddenOrder
    return root.hiddenWindows.filter(function(window) { return root.workspaceId > 0 && window.tags.indexOf(from) >= 0 })
      .sort(function(a, b) { return order.indexOf(a.address) - order.indexOf(b.address) })
  }

  // Condensed (widget_compact in the settings file): the icon alone.
  property bool compact: false
  // With the name, justified: the name at the start of the slot (as wide as
  // the widest name), the icon at its end, and the spaces between them
  // making up the difference, so neither side moves when the layout changes.
  readonly property string layoutName: strings.t("layout." + (root.semi ? "semi" : root.layoutKey))
  readonly property int justifySpaces: {
    var space = spaceSizer.advanceWidth
    if (!root.iconApart || space <= 0 || root.widestLabel <= 0) return 0
    return Math.max(0, Math.round((root.widestLabel - nameSizer.advanceWidth) / space))
  }
  // On a horizontal bar the name is drawn apart too (nameText), over blank
  // room as wide as the widest name, so a short name can spread its letters.
  readonly property bool nameApart: root.iconApart && !root.compact && spaceSizer.advanceWidth > 0 && root.widestLabel > 0
  readonly property string layoutText: root.compact ? (root.iconApart ? root.iconRoom : root.openBehindIcon)
    : root.nameApart ? " ".repeat(Math.round(root.widestLabel / spaceSizer.advanceWidth) + 1) + root.iconRoom
    : root.layoutName + " " + " ".repeat(root.justifySpaces) + (root.iconApart ? root.iconRoom : root.openBehindIcon)
  // A shorter name than the widest spreads its letters over half the
  // difference (the other half stays before the icon), at most a quarter of
  // the font size between two letters.
  readonly property real nameSpacing: {
    var gaps = root.layoutName.length - 1
    if (!root.nameApart || gaps <= 0) return 0
    var spare = root.widestLabel - nameSizer.advanceWidth
    return Math.max(0, Math.min(button.fontSize / 4, spare / 2 / gaps))
  }

  // The widest layout name in the current language, so the button keeps one
  // width whichever layout is shown.
  readonly property real widestLabel: {
    var widest = 0
    for (var i = 0; i < labelSizer.count; i++) {
      var item = labelSizer.itemAt(i)
      if (item) widest = Math.max(widest, item.implicitWidth)
    }
    return widest
  }

  // The menu card fits its names: the widest one in the menu's font, the
  // check mark, the row margins and the card's own padding (menu.padding,
  // counted in its content width), with a gap between name and mark.
  readonly property real menuWidest: {
    var widest = 0
    for (var i = 0; i < menuSizer.count; i++) {
      var item = menuSizer.itemAt(i)
      if (item) widest = Math.max(widest, item.implicitWidth)
    }
    return widest
  }
  readonly property int menuWidth: Math.ceil(root.menuWidest + checkSizer.implicitWidth
    + Style.spacing.controlPaddingX * 2 + Style.space(8) * 2 + Style.space(20))

  // As wide as the widest layout name, so the bar doesn't move when the
  // layout changes; the button itself is as wide as its name and starts at
  // the left, so the room left over is at the end, not before the name.
  // Room after the icon as wide as a bar widget's own margin (WidgetButton's
  // 8.5): the widget before keeps that margin on its side, the next one's
  // separator doesn't, so the icon would sit close to the separator. With
  // the name, the slot is the widest name's (justified: see layoutText).
  readonly property real afterRoom: Style.spaceReal(8.5)
  implicitWidth: button.vertical ? button.implicitWidth
    : root.compact || root.widestLabel <= 0 ? Math.ceil(button.implicitWidth + root.alertRoom + root.afterRoom)
    : Math.ceil(Math.max(button.implicitWidth, root.widestLabel + openBehindSizer.implicitWidth + button.scaledHorizontalMargin * 2) + root.alertRoom + root.afterRoom)

  // --- AI agents on other workspaces ----------------------------------------
  // The windows' own badges (ui/AgentBadges.qml) show on the workspace in
  // view; for the others, each workspace's most urgent agent takes the place
  // of its number on Omarchy's workspace widget (or, without that widget, the
  // most urgent of all shows after this button's icon, with its workspace's
  // number, and a click on it goes to that window): ! (a permission),
  // ? (a question), ✓ (done), then a cog (at work). Done,
  // a question or a permission counts as seen once the window had focus, as
  // for the windows' badges (the same seen file); the cog shows while the
  // agent works. Read from the hooks' states file, watched, never polled.
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
  property var agentStates: ({})
  property var agentSeen: ({})

  function parseJson(raw) {
    try {
      var value = JSON.parse(String(raw || "{}"))
      return value && typeof value === "object" ? value : {}
    } catch (error) {
      return {}
    }
  }

  FileView {
    path: root.stateHome + "/omarchy/ai-agents.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.agentStates = root.parseJson(text())
    onLoadFailed: root.agentStates = ({})
  }

  FileView {
    path: root.stateHome + "/hypr-stage/agent-seen.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.agentSeen = root.parseJson(text())
    onLoadFailed: root.agentSeen = ({})
  }

  readonly property var agentRank: ({ "blocked": 4, "question": 3, "done": 2, "working": 1 })

  // The state a window's agents report, "" for none (or all seen).
  function agentKind(address) {
    var states = root.agentStates[address]
    if (!states) return ""
    var seenAt = Number(root.agentSeen[address] || 0)
    var now = Date.now() / 1000
    var best = ""
    for (var name in states) {
      var item = states[name] || {}
      var time = Number(item.time || 0)
      if (now - time > 4 * 60 * 60) continue
      var kind = String(item.state || "")
      if (!root.agentRank[kind]) continue
      if (kind !== "working" && time <= seenAt) continue
      if (!best || root.agentRank[kind] > root.agentRank[best]) best = kind
    }
    return best
  }

  // { kind, workspace, address } of the most urgent agent on another
  // workspace (the lowest workspace number among equals), or null.
  readonly property var agentAlert: {
    var states = root.agentStates
    var seen = root.agentSeen
    var best = null
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var toplevel = list[i]
      var ws = toplevel ? toplevel.workspace : null
      if (!ws || ws.id <= 0 || ws.id === root.workspaceId) continue
      var address = String(toplevel.address || "")
      if (address.indexOf("0x") !== 0) address = "0x" + address
      var kind = root.agentKind(address)
      if (!kind) continue
      if (!best || root.agentRank[kind] > root.agentRank[best.kind]
          || (root.agentRank[kind] === root.agentRank[best.kind] && ws.id < best.workspace))
        best = { kind: kind, workspace: ws.id, address: address }
    }
    return best
  }
  // Each other workspace's most urgent agent: { workspace id: kind }.
  readonly property var agentByWorkspace: {
    var states = root.agentStates
    var seen = root.agentSeen
    var result = {}
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var toplevel = list[i]
      var ws = toplevel ? toplevel.workspace : null
      if (!ws || ws.id <= 0 || ws.id === root.workspaceId) continue
      var address = String(toplevel.address || "")
      if (address.indexOf("0x") !== 0) address = "0x" + address
      var kind = root.agentKind(address)
      if (kind && (!result[ws.id] || root.agentRank[kind] > root.agentRank[result[ws.id]]))
        result[ws.id] = kind
    }
    return result
  }

  // With Omarchy's own workspace numbers on the same bar, each badge sits on
  // its workspace's number (below it with the bar at the top, above it
  // otherwise), as a workspace widget of its own would draw it; without them,
  // the most urgent one shows after this button's icon. The numbers are found
  // in the bar when the agents' states change, never polled.
  property var workspaceNumbers: null
  function findWorkspaceNumbers() {
    var top = root
    while (top.parent) top = top.parent
    var queue = [top]
    while (queue.length) {
      var item = queue.shift()
      if (item.moduleName === "omarchy.workspaces") return item
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) queue.push(kids[i])
    }
    return null
  }
  function numberButton(id) {
    var widget = root.workspaceNumbers
    if (!widget) return null
    var queue = [widget]
    while (queue.length) {
      var item = queue.shift()
      if (item !== widget && item.modelData === id && item.slot !== undefined) return item
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) queue.push(kids[i])
    }
    return null
  }
  onAgentByWorkspaceChanged: {
    if (!root.workspaceNumbers || !root.workspaceNumbers.parent)
      root.workspaceNumbers = root.findWorkspaceNumbers()
  }

  Item {
    parent: root.workspaceNumbers || root
    visible: !!root.workspaceNumbers
    anchors.fill: parent
    z: 10

    Repeater {
      // One per workspace, kept while its badge comes and goes, so the
      // Binding below always gives the digit back.
      model: root.workspaceNumbers ? Hyprland.workspaces.values.filter(function(ws) { return ws && ws.id > 0 }) : []

      // The badge takes the number's place: the same size, where the digit
      // was, and the digit is hidden while it shows (the Binding gives the
      // digit back as it was when the badge goes).
      Item {
        id: slotBadge
        required property var modelData
        readonly property string kind: root.agentByWorkspace[modelData.id] || ""
        // Found again whenever the workspaces change (new buttons).
        readonly property var target: Hyprland.workspaces.values.length >= 0 ? root.numberButton(modelData.id) : null
        readonly property var label: target ? root.numberLabel(target) : null
        // mapToItem isn't followed by itself: reading the places makes the
        // badge move with the number.
        readonly property real moved: label ? label.x + label.y + label.width + label.height + target.x + target.y + target.parent.x + target.parent.y : 0
        readonly property point centre: label ? (moved, label.mapToItem(parent, label.width / 2, label.height / 2)) : Qt.point(0, 0)
        visible: !!label && kind !== ""

        AgentBadge {
          kind: slotBadge.kind
          size: slotBadge.label ? Math.round(slotBadge.label.font.pixelSize * (slotBadge.kind === "working" ? 1.0 : 1.15)) : 14
          x: slotBadge.centre.x - width / 2
          y: slotBadge.centre.y - height / 2
        }

        Binding {
          target: slotBadge.label
          property: "opacity"
          value: 0
          when: !!slotBadge.label && slotBadge.kind !== ""
          restoreMode: Binding.RestoreBindingOrValue
        }

        // Going away with its badge showing (the workspace closed, the
        // shell reloading): give the digit back all the same.
        Component.onDestruction: {
          if (label && kind !== "") label.opacity = 1
        }
      }
    }
  }

  // The digit inside a workspace number button: its text item.
  function numberLabel(button) {
    var queue = [button]
    while (queue.length) {
      var item = queue.shift()
      if (item !== button && item.font !== undefined && item.text !== undefined && String(item.text) === String(button.text)) return item
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) queue.push(kids[i])
    }
    return null
  }

  readonly property bool alertShown: !!root.agentAlert && !button.vertical && !root.workspaceNumbers
  readonly property real alertGap: Style.spaceReal(6)
  readonly property real alertRoom: root.alertShown ? alertRow.implicitWidth + root.alertGap : 0

  Row {
    id: alertRow
    visible: root.alertShown
    x: button.width + root.alertGap
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.spaceReal(3)

    AgentBadge {
      anchors.verticalCenter: parent.verticalCenter
      kind: root.agentAlert ? root.agentAlert.kind : ""
      size: Math.round(button.fontSize * (root.agentAlert && root.agentAlert.kind === "working" ? 0.85 : 1))
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.agentAlert ? String(root.agentAlert.workspace) : ""
      color: button.foreground
      font.family: button.fontFamily
      font.pixelSize: button.fontSize
      renderType: Text.NativeRendering
    }
  }

  MouseArea {
    x: alertRow.x - root.alertGap / 2
    width: root.alertRoom
    height: parent.height
    visible: root.alertShown
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      if (root.agentAlert)
        Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + root.agentAlert.address + "\" })")
    }
  }
  implicitHeight: button.implicitHeight

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // The layout on the first line, "semi" on the second when the workspace is
  // Semi.
  function acceptLayout(value) {
    const lines = String(value || "").trim().split("\n")
    const mode = String(lines[0] || "").trim()
    const known = ["stage", "scroll", "tile", "float", "master", "other"]
    root.layoutKey = known.indexOf(mode) >= 0 ? mode : "other"
    root.semi = String(lines[1] || "").trim() === "semi"
  }

  function refresh() {
    if (layoutProcess.running) {
      root.refreshPending = true
      return
    }
    layoutProcess.running = true
  }

  // Opens on the current layout, so Enter right away changes nothing.
  function open() {
    var current = root.choices.indexOf(root.layoutKey)
    root.cursor = current >= 0 ? current : 0
    root.pointerStart = null
    root.pointerMoved = false
    root.menuOpen = true
    root.refresh()
  }

  // The panel closes the menu through this too, when a click lands elsewhere.
  function close() { root.menuOpen = false }

  function toggle() { root.menuOpen ? root.close() : root.open() }

  function moveCursor(step) {
    var count = root.choices.length
    root.cursor = ((root.cursor + step) % count + count) % count
  }

  // keepOpen (Shift + Enter, Shift + Right, Shift + l) leaves the menu up, so
  // you can try the layouts one after another.
  function chooseLayout(mode, keepOpen) {
    if (!keepOpen) root.menuOpen = false
    if (mode === root.layoutKey || setProcess.running) return
    setProcess.command = ["bash", root.setScript, mode]
    setProcess.running = true
  }

  // A layout's number in the menu (1 for the first row) applies it at once.
  function chooseNumber(number) {
    if (number < 1 || number > root.choices.length) return false
    root.cursor = number - 1
    root.chooseLayout(root.choices[number - 1])
    return true
  }

  // A letter selects the next layout whose shown name starts with it, after
  // the selected one and round again, so pressing s twice goes from Scroll to
  // Stage. It only selects: Enter applies.
  function selectByLetter(letter) {
    var key = String(letter).toLocaleLowerCase()
    var count = root.choices.length
    for (var step = 1; step <= count; step++) {
      var index = (root.cursor + step) % count
      var name = strings.t("layout." + root.choices[index]).toLocaleLowerCase()
      if (name.charAt(0) === key) {
        root.cursor = index
        return true
      }
    }
    return false
  }

  function scheduleRefresh() {
    refreshDebounce.restart()
  }

  Component.onCompleted: {
    root.refresh()
    // The workspace numbers may come after this button on the bar.
    Qt.callLater(function() { root.workspaceNumbers = root.findWorkspaceNumbers() })
  }

  Timer {
    id: refreshDebounce
    interval: 80
    repeat: false
    onTriggered: root.refresh()
  }

  Process {
    id: layoutProcess
    command: ["bash", "-c", "bash \"$1\"; bash \"$2\" || true", "layout-current", root.layoutScript, root.semiScript]

    stdout: StdioCollector {
      onStreamFinished: root.acceptLayout(text)
    }

    onExited: {
      if (!root.refreshPending) return
      root.refreshPending = false
      root.scheduleRefresh()
    }
  }

  Process {
    id: setProcess
    onExited: root.scheduleRefresh()
  }

  // Right click: open behind on or off for this workspace (SUPER + END).
  Process {
    id: openBehindProcess
    command: ["bash", root.openBehindScript]
  }

  function toggleOpenBehind() {
    if (openBehindProcess.running) return
    openBehindProcess.running = true
  }

  // The wheel over the button, for this workspace's minimized windows: up
  // brings them back (SUPER + PAGE_UP), down turns the tiled ones into bubbles
  // (SUPER + INSERT). One turn acts once, however many notches it has; a
  // touchpad's small steps add up to a notch first.
  property real wheelTurn: 0
  property bool wheelActed: false

  function turnWheel(delta) {
    if (delta === 0) return
    wheelRest.restart()
    if (root.wheelTurn * delta < 0) {
      root.wheelTurn = 0
      root.wheelActed = false
    }
    root.wheelTurn += delta
    if (root.wheelActed || Math.abs(root.wheelTurn) < 120) return
    root.wheelActed = true
    var action = delta > 0 ? "other_windows.restore" : "float.loosen_minimized"
    Quickshell.execDetached(["hyprctl", "eval", "if _G.better_layouts and _G.better_layouts.loaded then _G.better_layouts." + action + "() end"])
  }

  Timer {
    id: wheelRest
    interval: 300
    onTriggered: {
      root.wheelTurn = 0
      root.wheelActed = false
    }
  }

  // A middle click opens the settings card (ui/Welcome.qml).
  function openSettings() {
    root.close()
    Quickshell.execDetached(["omarchy-shell", "hamilton-jr.better-layouts", "setup"])
  }


  Connections {
    target: Hyprland

    function onRawEvent(event) {
      const name = event ? String(event.name) : ""
      // Windows floating, tiling, opening, closing or changing workspace can
      // start or end Semi.
      if (name === "workspacev2" || name === "workspace" || name === "configreloaded" ||
          name === "moveworkspacev2" || name === "renameworkspace" || name === "activespecial" ||
          name === "changefloatingmode" || name === "openwindow" || name === "closewindow" ||
          name === "movewindowv2") {
        root.scheduleRefresh()
      }
    }

    function onFocusedMonitorChanged() { root.scheduleRefresh() }
  }

  Connections {
    target: root.monitor
    function onActiveWorkspaceChanged() { root.scheduleRefresh() }
  }

  // The native Omarchy layout toggle broadcasts this refresh after changing a
  // workspace. Stage changes also update the state file watched below.
  ShellIpc {
    target: "omarchy.workspaces"
    function refresh(): void { root.scheduleRefresh() }
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/hamilton-jr.better-layouts.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var settings = JSON.parse(String(text() || "{}")) || {}
        root.compact = settings.widget_compact === true
        root.dockLauncher = settings.dock_launcher === true
      } catch (error) {
        root.compact = false
        root.dockLauncher = false
      }
    }
    onLoadFailed: {
      root.compact = false
      root.dockLauncher = false
    }
  }

  FileView {
    id: openBehindFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr-stage/open-behind"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var ids = []
      String(openBehindFile.text()).split("\n").forEach(function(line) {
        var id = parseInt(line, 10)
        if (id > 0) ids.push(id)
      })
      root.openBehindIds = ids
    }
    onLoadFailed: root.openBehindIds = []
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/hypr-stage/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: {
      reload()
      root.scheduleRefresh()
    }
    onLoaded: root.scheduleRefresh()
    onLoadFailed: root.scheduleRefresh()
  }

  Item {
    visible: false

    Repeater {
      id: menuSizer
      model: root.choices

      Text {
        required property string modelData
        textFormat: Text.PlainText
        text: strings.t("layout." + modelData)
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }
    }

    Text {
      id: checkSizer
      textFormat: Text.PlainText
      text: "✓"
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    Text {
      id: openBehindSizer
      textFormat: Text.PlainText
      text: " " + root.openBehindIcon
      font.family: button.fontFamily
      font.pixelSize: button.fontSize
    }

    Text {
      id: labelSizer2
      textFormat: Text.PlainText
      text: root.layoutText
      font.family: button.fontFamily
      font.pixelSize: button.fontSize
    }

    Repeater {
      id: labelSizer
      model: root.choices.concat(["other", "semi"])

      Text {
        required property string modelData
        textFormat: Text.PlainText
        text: strings.t("layout." + modelData)
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
      }
    }
  }

  WidgetButton {
    id: button
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: button.vertical ? parent.width : implicitWidth
    bar: root.bar
    text: root.layoutText
    horizontalMargin: 6
    verticalPadding: 6
    onPressed: function(mouseButton) {
      hiddenList.close()
      if (mouseButton === Qt.RightButton) root.toggleOpenBehind()
      else if (mouseButton === Qt.MiddleButton) root.openSettings()
      else root.toggle()
    }
    onWheelMoved: function(delta) {
      hiddenList.close()
      root.turnWheel(delta)
    }

    // The layout's name, at the start of the blank room kept for it (the
    // button centres its text, so the text's own start), lined up with the
    // text the way the button lines up its own: by the figures' middle.
    Text {
      id: nameText
      visible: root.nameApart
      x: (button.width - labelSizer2.implicitWidth) / 2
      anchors.verticalCenter: parent.verticalCenter
      anchors.verticalCenterOffset: (iconMetrics.descent - iconMetrics.ascent + iconMetrics.tightBoundingRect("0").height) / 2
      textFormat: Text.PlainText
      text: root.layoutName
      color: button.foreground
      font.family: button.fontFamily
      font.pixelSize: button.fontSize
      font.letterSpacing: root.nameSpacing
      renderType: Text.NativeRendering
      verticalAlignment: Text.AlignVCenter
      scale: button.pressScale
    }

    // The icon, turned half round over the blank room at the end of the text
    // (which the button centres). Its drawn shape, not its line box, is
    // centred on the room and on the bar, so turning it doesn't move it.
    Item {
      id: directionIcon
      visible: root.iconApart
      readonly property rect shape: iconMetrics.tightBoundingRect(root.openBehindIcon)
      readonly property real roomWidth: iconMetrics.advanceWidth(root.iconRoom)
      width: shape.width
      height: shape.height
      x: button.width / 2 + labelSizer2.implicitWidth / 2 - roomWidth / 2 - width / 2
      y: (button.height - height) / 2
      rotation: 180
      scale: button.pressScale

      Text {
        x: -directionIcon.shape.x
        y: -(iconMetrics.ascent + directionIcon.shape.y)
        textFormat: Text.PlainText
        text: root.openBehindIcon
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
      }
    }

    // Hidden windows here (hiddenHere).
    Rectangle {
      visible: root.hiddenHere.length > 0
      width: Math.max(3, Math.round(button.fontSize / 4))
      height: width
      radius: width / 2
      color: button.foreground
      x: Math.round((root.iconApart ? directionIcon.x + directionIcon.width / 2 : button.width / 2) - width / 2)
      y: Math.round(Math.min(button.height - height - 1, root.iconApart ? directionIcon.y + directionIcon.height + 2 : button.height))
    }
  }

  HiddenList {
    id: hiddenList
    anchorItem: root
    bar: root.bar
    pointed: button.tooltipHovered
    blocked: root.menuOpen
    windows: root.hiddenHere
  }

  FontMetrics {
    id: iconMetrics
    font.family: button.fontFamily
    font.pixelSize: button.fontSize
  }

  TextMetrics {
    id: nameSizer
    font.family: button.fontFamily
    font.pixelSize: button.fontSize
    text: root.layoutName
  }

  TextMetrics {
    id: spaceSizer
    font.family: button.fontFamily
    font.pixelSize: button.fontSize
    text: " "
  }

  // A pointer resting where the menu opens must not move the cursor; only a
  // real pointer move does. Compared on screen, since the rows themselves move
  // under a still pointer while the menu grows open.
  property var pointerStart: null
  property bool pointerMoved: false

  function pointerAt(item, mouse) {
    var at = item.mapToGlobal(mouse.x, mouse.y)
    if (!root.pointerStart) root.pointerStart = at
    else if (Math.abs(at.x - root.pointerStart.x) > 2 || Math.abs(at.y - root.pointerStart.y) > 2) root.pointerMoved = true
    return root.pointerMoved
  }

  // A keyboard panel rather than a popup card, so a hotkey can open it with
  // the keyboard: Up/Down (or j/k) pick a layout, Home and End jump to the
  // first and the last, PageUp to Master, PageDown to Stage and Left to Scroll,
  // a layout's first letter selects it, Enter (or Right, or l) applies it and
  // with Shift keeps the menu open, a row's number applies it at once, Space
  // turns open behind on or off, Esc closes.
  KeyboardPanel {
    id: menu
    anchorItem: root
    owner: root
    bar: root.bar
    open: root.menuOpen
    padding: Style.space(8)
    focusTarget: menu.loadedContent
    contentWidth: menu.fittedContentWidth(root.menuWidth)
    contentHeight: menu.fittedContentHeight(menu.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: menuColumn.implicitHeight
      // Up/Down step through the list; Left/Right (h/l) do nothing here: the
      // arrows are shortcuts below.
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) root.moveCursor(dy)
      }
      // Enter applies; Shift + Enter applies and keeps the menu open. (Space
      // would land here too, but the Space shortcut below takes it first.)
      onActivateRequested: function(modifiers) {
        root.chooseLayout(root.choices[root.cursor], !!(modifiers & Qt.ShiftModifier))
      }
      onCloseRequested: root.close()
      // 1 to 5 apply the layout on that row; a letter selects by name.
      onTextKey: function(text, modifiers) {
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (/^[0-9]$/.test(text)) root.chooseNumber(parseInt(text, 10))
        else if (text.toLocaleLowerCase() !== text.toLocaleUpperCase()) root.selectByLetter(text)
      }

      // Home and End jump to the first and the last layout, PageUp to Master
      // and PageDown to Stage, the Left arrow to Scroll (found by name,
      // wherever the sorting puts them).
      // PanelKeyCatcher passes over these keys, so they are shortcuts of the
      // menu's own window, live only while it is open.
      Shortcut {
        sequence: "Home"
        enabled: root.menuOpen
        onActivated: root.cursor = 0
      }
      Shortcut {
        sequence: "End"
        enabled: root.menuOpen
        onActivated: root.cursor = root.choices.length - 1
      }
      Shortcut {
        sequence: "PgUp"
        enabled: root.menuOpen
        onActivated: root.cursor = Math.max(0, root.choices.indexOf("master"))
      }
      Shortcut {
        sequence: "PgDown"
        enabled: root.menuOpen
        onActivated: root.cursor = Math.max(0, root.choices.indexOf("stage"))
      }
      Shortcut {
        sequence: "Left"
        enabled: root.menuOpen
        onActivated: root.cursor = Math.max(0, root.choices.indexOf("scroll"))
      }
      // The Right arrow and l apply the selected layout, like Enter.
      Shortcut {
        sequences: ["Right", "L"]
        enabled: root.menuOpen
        onActivated: root.chooseLayout(root.choices[root.cursor])
      }
      // With Shift they apply it and keep the menu open, like Shift + Enter.
      Shortcut {
        sequences: ["Shift+Right", "Shift+L"]
        enabled: root.menuOpen
        onActivated: root.chooseLayout(root.choices[root.cursor], true)
      }
      // Space: open behind on or off for this workspace (Better Layouts'
      // SUPER + END), with the menu still open; the icon on the button shows it.
      Shortcut {
        sequence: "Space"
        enabled: root.menuOpen
        onActivated: root.toggleOpenBehind()
      }

      Column {
        id: menuColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        Repeater {
          model: root.choices

          // Styled like Omarchy's PopupMenuRow, but lit only by the cursor, so
          // the keyboard and the pointer never light two rows at once.
          Rectangle {
            id: row
            required property string modelData
            required property int index
            width: parent ? parent.width : 0
            height: Style.spacing.popupRowHeight
            radius: Style.cornerRadius
            color: root.cursor === index ? Style.hoverFill : "transparent"

            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.leftMargin: Style.spacing.controlPaddingX
              textFormat: Text.PlainText
              text: strings.t("layout." + row.modelData)
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Text {
              visible: root.layoutKey === row.modelData
              anchors.verticalCenter: parent.verticalCenter
              anchors.right: parent.right
              anchors.rightMargin: Style.spacing.controlPaddingX
              textFormat: Text.PlainText
              text: "✓"
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: function(mouse) {
                if (root.pointerAt(row, mouse)) root.cursor = row.index
              }
              onClicked: root.chooseLayout(row.modelData)
            }
          }
        }
      }
    }
  }
}