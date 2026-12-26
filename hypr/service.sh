#!/bin/bash
# Runtime loader used by the plugin's service (Service.qml).
#
# Better Layouts is loaded into the running Hyprland with `hyprctl eval`. A
# config reload starts a fresh Lua state without it, so it also adds one line
# to ~/.config/hypr/hyprland.lua (see hypr/preload.lua for why) that loads it
# on every config run; the line is taken out again when the plugin is
# disabled or removed. Without the line (if adding it failed), the service
# loads it again after each reload, with a short flash on Stage workspaces.
#
# Usage: service.sh start   add the preload line, build/load the thumbnails
#                           plugin, load Better Layouts
#        service.sh load    load Better Layouts (after a config reload)
#        service.sh stop    the shell let go of the service: when the plugin
#                           was disabled or removed, take the preload line out;
#                           reload Hyprland so the layouts are gone (or, on a
#                           shell restart, loaded again by the preload line)
#        service.sh preload    add the preload line
#        service.sh unpreload  take the preload line out (uninstall.sh)
#        service.sh dock on <depth> | off   the dock only launches apps:
#                              left click a new window, minimized windows and unpinned apps kept out of it; or Omarchy's way again
#                              (ui/DockLauncher.qml)
#        service.sh enable     turn Better Layouts on again, its button back
#                              where it was (the "turned off" notice's button)

set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$DIR/stagethumbs"
SO="$PLUGIN/stagethumbs.so"
STAMP="$PLUGIN/.built-for"
LOADED="$PLUGIN/.loaded" # path of the copy loaded into Hyprland

ID="hamilton-jr.better-layouts"
CONFIG="$HOME/.config/hypr/hyprland.lua"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
MARKER="-- better-layouts:preload"
PRELOAD_LINE="pcall(dofile, os.getenv(\"HOME\") .. \"/.config/omarchy/plugins/$ID/hypr/preload.lua\") $MARKER"

# Notifications carry a layout icon (md-view_quilt); without one, Omarchy
# shows the app name's first letter.
GLYPH=$'\U000f0574'

notify() {
  notify-send -a "Better Layouts" -h "string:omarchy-glyph:$GLYPH" "Better Layouts" "$1" 2>/dev/null || true
  echo "better-layouts: $1"
}

# The line goes at the end, after the user's own bindings, so the layout keys
# win. A comment above it says what it is.
add_preload() {
  [[ -f $CONFIG ]] || return 0
  grep -Fq -- "$MARKER" "$CONFIG" && return 0
  printf '\n-- Better Layouts (%s) keeps its layouts across config reloads; removed when disabled. %s\n%s\n' \
    "$ID" "$MARKER" "$PRELOAD_LINE" >>"$CONFIG"
}

remove_preload() {
  [[ -f $CONFIG ]] && grep -Fq -- "$MARKER" "$CONFIG" || return 0
  local tmp
  tmp=$(mktemp "$CONFIG.XXXXXX") || return 1
  # Drop the marked lines and the blank line the plugin put before them.
  awk -v marker="$MARKER" '
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (index(line[i], marker)) continue
        if (line[i] == "" && i < NR && index(line[i + 1], marker)) continue
        print line[i]
      }
    }
  ' "$CONFIG" >"$tmp" && cat "$tmp" >"$CONFIG"
  rm -f "$tmp"
}

# Enabled: the button is in a bar section (the tray's included), or the id
# is in the plugin list, and it isn't among the disabled plugins.
enabled() {
  [[ -f $SHELL_JSON ]] && jq -e --arg id "$ID" '
    ([(.bar.layout // {})[]?[]? | (.id? // .)] + [(.plugins // [])[] | (.id? // .)] | index($id) != null)
    and ((.disabledPlugins // []) | index($id) == null)
  ' "$SHELL_JSON" >/dev/null 2>&1
}

# The button's place on the bar ("section index"), kept so it can go back
# there: setup-apply.sh's show after a hide, and `enable` after a turn-off.
PLACE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage/widget-place"
note_place() {
  local place
  place=$(jq -r --arg id "$ID" '
    [(.bar.layout // {}) | to_entries[] | select(.key != "tray") | .key as $section
     | (.value // []) | to_entries[] | select((.value.id? // .value) == $id)
     | "\($section) \(.key)"] | first // empty
  ' "$SHELL_JSON" 2>/dev/null) || return 0
  [[ -n $place ]] || return 0
  mkdir -p "${PLACE_FILE%/*}" && echo "$place" >"$PLACE_FILE"
}

# Taken off the bar (or disabled in Setup > Plugins), not removed and not a
# shell restart: say so, with a button that turns it on again. A removal
# moves the plugin's folder away, so the notice waits a moment and skips it.
notify_turned_off() {
  sleep 2
  [[ -d $HOME/.config/omarchy/plugins/$ID ]] || return 0
  enabled && return 0
  omarchy-notification-send --sticky --app-name "Better Layouts" -g "$GLYPH" \
    "Better Layouts turned off" \
    "Its button was taken off the bar. To hide it, keep it in the tray." \
    --action "Turn on again" bash "$DIR/service.sh" enable >/dev/null 2>&1 || true
}

# Terminal and the agents tell the dock to open a new window on every click
# (X-Omarchy-Dock-Click in their launchers), which would leave no click that
# goes to the open one. While the dock's clicks are swapped that line is
# renamed, so they answer as every other app does; swapped back, it gets its
# name again. Only the launchers in the user's own folder: Omarchy copies its
# own there, and ui/DockLauncher.qml runs this again when launchers change.
dock_marks() { # on|off
  local from=X-Omarchy-Dock-Click to=X-Better-Layouts-Dock-Click file
  [[ $1 == off ]] && { from=X-Better-Layouts-Dock-Click; to=X-Omarchy-Dock-Click; }
  for file in "${XDG_DATA_HOME:-$HOME/.local/share}"/applications/*.desktop; do
    [[ -f $file && ! -L $file && -w $file ]] || continue
    grep -q "^$from=" "$file" || continue
    # Copied anew by Omarchy next to an older rename: one line is enough.
    sed -i -e "/^$to=/d" -e "s/^$from=/$to=/" "$file"
  done
}

# Minimized windows out of the dock, or back in it (hypr/minimized.lua). Back
# in it also without Better Layouts loaded: taking the preload line out makes
# Hyprland reload without it, and no window may be left behind.
dock_minimized() { # on|off
  local on=false
  [[ $1 == on ]] && on=true
  hyprctl eval "
    local minimized = _G.better_layouts and _G.better_layouts.minimized
    if minimized then
      minimized.set($on)
    elseif not $on then
      for _, w in ipairs(hl.get_windows()) do
        if w.workspace and w.workspace.name == 'special:better-layouts-minimized' then
          hl.dispatch(hl.dsp.window.move({ workspace = 'special:minimized', follow = false, window = 'address:' .. w.address }))
        end
      end
    end" >/dev/null 2>&1
}

# The clicks of Omarchy's own dock, while the copy below can't take its place.
# The copy sees to its clicks itself, and needs no change to the launchers.
dock_clicks() { # on <depth> | off
  local on=false depth=0
  if [[ $1 == on && -d $DOCK_COPY ]] && { plugin_on "$DOCK_ID" || ! plugin_on omarchy.dock; }; then
    set -- off
  fi
  if [[ $1 == on && ${2:-} =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    # Without the Hyprland part there is no swap: leave the launchers alone.
    if hyprctl eval 'assert(hl.plugin.stagethumbs.dock)' 2>/dev/null | grep -qx ok; then
      on=true depth=$2
    fi
  fi
  hyprctl eval "if hl.plugin and hl.plugin.stagethumbs and hl.plugin.stagethumbs.dock then hl.plugin.stagethumbs.dock($on, $depth) end" >/dev/null 2>&1
  if [[ $on == true ]]; then dock_marks on; else dock_marks off; fi
}

# Omarchy's dock also shows every open app, pinned or not, and has no setting
# to leave those out. While the dock only launches apps, a copy of it that
# shows only the pinned ones, with a button for the Omarchy menu at the end,
# takes its place, the way `omarchy plugin clone` replaces a built-in. The copy
# is made from the dock that is installed, and made again after an Omarchy
# update. If the dock has changed so much that the edits don't fit, or the copy
# doesn't answer, Omarchy's own stays.
DOCK_ID="$ID-dock"
DOCK_COPY="$HOME/.config/omarchy/plugins/$DOCK_ID"
DOCK_SOURCE="${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/dock"

plugin_on() { # <id>
  timeout 5 omarchy-shell shell listPlugins 2>/dev/null |
    jq -e --arg id "$1" 'any(.[]; .id == $id and .enabled)' >/dev/null 2>&1
}

# A version that failed isn't tried again until something changes or the
# setting is switched off and on.
DOCK_FAILED="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage/dock-copy-failed"

# Files go in a folder named after their contents: the shell keeps QML it has
# loaded, so a new version needs a new path.
make_dock_copy() { # <folder> <version>
  mkdir -p "$1/$2" && cp -L "$DOCK_SOURCE"/*.qml "$DOCK_SOURCE"/*.js "$DIR"/../dock/*.qml "$1/$2/" || return 1
  python3 -I - "$1/$2" "$DIR/../dock/MenuSlot.qmlpart" "$DIR/../dock/CenterSlot.qmlpart" <<'PY' || return 1
import sys
edits = {
    "Dock.qml": [
        ("  readonly property var appLibrary: shell ? shell.appLibrary : null\n",
         "  DockHost { id: host; shell: root.shell }\n  readonly property var appLibrary: host.appLibrary\n"),
        ("  readonly property var dockConfig: shell && shell.shellConfig && shell.shellConfig.dock ? shell.shellConfig.dock : ({})\n",
         "  readonly property var dockConfig: host.dockConfig\n"),
        ("  readonly property var defaultDockConfig: shell && shell.defaultsConfig && shell.defaultsConfig.dock ? shell.defaultsConfig.dock : ({})\n",
         "  readonly property var defaultDockConfig: host.defaultDockConfig\n"
         "  readonly property string logoLook: host.logoLook\n  function nextLogoLook() { host.nextLogoLook() }\n"
         """
  // Better Layouts: a right click on an app goes to its open window (again:
  // the next one). With all of them minimized the last one comes to the
  // workspace in front, floating. False with none: the app's menu opens then.
  function focusApp(item) {
    if (!item) return true
    if (item.windows.length > 0) {
      var monitor = Hyprland.focusedMonitor
      root.bringForward(item.windows[DockModel.pickWindow(item.windows.map(function(window) {
        return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
      }), monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1)])
      return true
    }
    var addresses = []
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      var workspace = toplevels[i].workspace
      if (!toplevel || !toplevel.appId || !workspace || workspace.name !== "special:better-layouts-minimized") continue
      var entry = root.entryForAppId(toplevel.appId)
      if ((entry ? DockModel.standInKey(entry.id, entry.categories, root.pinnedKeys) : toplevel.appId) === item.key)
        addresses.push("0x" + String(toplevels[i].address).replace(/^0x/, ""))
    }
    if (addresses.length > 0) host.bringBack(addresses)
    return addresses.length > 0
  }
"""),
    ],
    # Left: a new window. Right: the open one, or the app's menu when it isn't
    # open. Middle: the app's menu.
    "DockWindow.qml": [
        ("""      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
""", """      if (event.button === Qt.MiddleButton || (event.button === Qt.RightButton && !window.dock.focusApp(appSlot.modelData))) {
        window.openMenu(appSlot.modelData, appSlot)
"""),
        ("""      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData)
""", """      if (event.button !== Qt.RightButton) window.dock.launch(appSlot.modelData)
"""),
    ],
    "DockModel.js": [
        ("    if (isDockWindow(window)) itemFor(window.key, false).windows.push(window)\n",
         "    if (isDockWindow(window) && byKey[window.key]) byKey[window.key].windows.push(window)\n"),
    ],
}
for name, changes in edits.items():
    path = f"{sys.argv[1]}/{name}"
    text = open(path, encoding="utf-8").read()
    for old, new in changes:
        if text.count(old) != 1:
            sys.exit(f"{name}: Omarchy's dock has changed, the copy can't be made")
        text = text.replace(old, new)
    open(path, "w", encoding="utf-8").write(text)

# One button in the middle for the Omarchy menu and all apps, with the apps on
# both sides (CenterSlot.qmlpart). All of it or nothing: where it doesn't fit,
# the dock keeps its button for all apps at the start and gets the menu's at
# the end (MenuSlot.qmlpart); where that doesn't fit either, it does without.
CENTER = 2
path = f"{sys.argv[1]}/DockWindow.qml"
text = open(path, encoding="utf-8").read()
center = [
    ("""    Grid {
      id: slots
      anchors.centerIn: parent
      columns: window.vertical ? 1 : appRepeater.count + 1

      AppsSlot {}

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null

        delegate: AppSlot {}
      }
    }
""", """    Item {
      id: slots
      anchors.centerIn: parent
      implicitWidth: (window.sideSlots * 2 + window.centerSlots) * window.slotSize
      implicitHeight: window.slotSize + window.gap
      width: implicitWidth
      height: implicitHeight

      AppsSlot { visible: window.fillsIn }

      CenterSlot { x: window.sideSlots * window.slotSize }

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null

        delegate: AppSlot { x: window.slotX(index) }
      }
    }
"""),
    ("""  // The slot a point along the dock falls before, counting from the first app,
  // which comes after the apps button.
  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    var first = window.slotSize
    var count = window.dock ? window.dock.itemModel.count : 0
    return Math.max(0, Math.min(count, Math.round((along - first) / window.slotSize)))
  }
""", ""),
    ("    property real displayedShift: window.insertIndex >= 0 ? -window.slotSize / 2 : 0\n",
     "    property real displayedShift: window.insertIndex >= 0 && !window.insertAfter ? -window.slotSize : 0\n"),
    ("    readonly property real shift: window.insertIndex >= 0 ? (index >= window.insertIndex ? 1 : -1) * window.slotSize / 2\n",
     "    readonly property real shift: window.insertIndex >= 0 ? (window.insertAfter ? (index >= window.insertIndex ? window.slotSize : 0) : (index < window.insertIndex ? -window.slotSize : 0))\n"),
    ("(window.dragIndex < index && index <= window.dropIndex) ? -window.slotSize\n",
     "(window.dragIndex < index && index <= window.dropIndex) ? window.slotX(index - 1) - window.slotX(index)\n"),
    ("(window.dropIndex <= index && index < window.dragIndex) ? window.slotSize\n",
     "(window.dropIndex <= index && index < window.dragIndex) ? window.slotX(index + 1) - window.slotX(index)\n"),
    ("window.dropIndex = DockModel.dropIndex(appSlot.index, delta, window.slotSize, appRepeater.count)\n",
     "window.dropIndex = window.dropIndexFor(appSlot.index, delta)\n"),
    ("window.dock.moveEdge = DockModel.nearestEdge(point.x, point.y, window.screen.width, window.screen.height, window.barEdge)\n",
     "window.dock.moveEdge = window.edgeAt(point)\n"),
    ('visible: window.openSubmenu === "position" && modelData[0] !== window.barEdge\n',
     'visible: window.openSubmenu === "position" && (modelData[0] === "top" || modelData[0] === "bottom")\n'),
    ("  component AppSlot: Slot {\n",
     open(sys.argv[3], encoding="utf-8").read().replace("@SLOTS@", str(CENTER)) + "  component AppSlot: Slot {\n"),
]
button = [
    ("      columns: window.vertical ? 1 : appRepeater.count + 1\n",
     "      columns: window.vertical ? 1 : appRepeater.count + 2\n"),
    ("        delegate: AppSlot {}\n      }\n",
     "        delegate: AppSlot {}\n      }\n\n      MenuSlot {}\n"),
    ("  component AppSlot: Slot {\n",
     open(sys.argv[2], encoding="utf-8").read() + "  component AppSlot: Slot {\n"),
]
centered = all(text.count(old) == 1 for old, _ in center)
if not centered:
    print("better-layouts: no room for one button in the middle of this dock", file=sys.stderr)
    center = button
# ui/MinimizedShelf.qml reads from the manifest how long the dock is.
open(f"{sys.argv[1]}/center", "w").write(str(CENTER if centered else 0))
if all(text.count(old) == 1 for old, _ in center):
    for old, new in center:
        text = text.replace(old, new)
    open(path, "w", encoding="utf-8").write(text)
else:
    print("better-layouts: no room for the menu's button in this dock", file=sys.stderr)

# Always visible, the dock keeps its room: windows end where it starts, a
# maximized one too, so the dock stays out beside that one. The room is for the
# bubbles of minimized windows as well (ui/MinimizedShelf.qml, dockRoom: keep
# the two in step). All of it or nothing: where it doesn't fit, windows go
# under the dock, as Omarchy has it.
room = {
    "Dock.qml": [
        ("  readonly property bool vertical: DockModel.isVertical(position)\n",
         """  readonly property bool vertical: DockModel.isVertical(position)
  // Better Layouts: the room the dock keeps for itself on its edge.
  readonly property int roomKept: visibility === "always" ? Math.round(Math.round(36 * Style.fontScale) * 1.5) + Style.spacing.xs * 2 : 0
  // The reserved room (left, top, right, bottom) without the dock's own.
  function reservedByOthers(reserved) {
    var edge = ["left", "top", "right", "bottom"].indexOf(position)
    return [0, 1, 2, 3].map(function(i) { return Math.max(0, (reserved[i] || 0) - (i === edge ? roomKept : 0)) })
  }
"""),
    ],
    "DockWindow.qml": [
        ('(dock.visibility === "hidden" || fullscreenMode === 1 ||',
         '(dock.visibility === "hidden" || (fullscreenMode === 1 && dock.roomKept === 0) ||'),
        ("    var left = reserved[0] || 0, top = reserved[1] || 0,",
         "    if (dock) reserved = dock.reservedByOthers(reserved)\n    var left = reserved[0] || 0, top = reserved[1] || 0,"),
        ("  exclusiveZone: 0\n", "  exclusiveZone: dock ? dock.roomKept : 0\n"),
    ],
    "DockMovePreview.qml": [
        ("  readonly property var reserved: monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]\n",
         "  readonly property var allReserved: monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]\n"
         "  readonly property var reserved: dock ? dock.reservedByOthers(allReserved) : allReserved\n"),
    ],
}
texts = {name: open(f"{sys.argv[1]}/{name}", encoding="utf-8").read() for name in room}
if all(texts[name].count(old) == 1 for name, changes in room.items() for old, _ in changes):
    for name, changes in room.items():
        for old, new in changes:
            texts[name] = texts[name].replace(old, new)
        open(f"{sys.argv[1]}/{name}", "w", encoding="utf-8").write(texts[name])
else:
    print("better-layouts: this dock can't keep its room", file=sys.stderr)
PY
  jq --arg id "$DOCK_ID" --arg entry "$2/Dock.qml" --argjson center "$(cat "$1/$2/center")" '
    .id = $id | .name = "Dock (Better Layouts)"
    | .description = "Made by Better Layouts while the dock only launches apps; it goes away with that setting"
    | .entryPoints.service = $entry
    | .omarchy = ((.omarchy // {}) + { clonedFrom: "omarchy.dock", centerSlots: $center })
  ' "$DOCK_SOURCE/manifest.json" >"$1/manifest.json"
}

remove_dock_copy() {
  [[ -d $DOCK_COPY ]] || return 0
  # Turning the copy off turns Omarchy's dock on again.
  timeout 5 omarchy-shell shell setPluginEnabled "$DOCK_ID" false >/dev/null 2>&1
  rm -rf "$DOCK_COPY"
  timeout 5 omarchy-shell shell rescanPlugins >/dev/null 2>&1
}

dock_copy_failed() { # <version>
  mkdir -p "${DOCK_FAILED%/*}" && echo "$1" >"$DOCK_FAILED"
  remove_dock_copy
}

dock_copy() { # on|off
  if [[ $1 != on ]]; then
    rm -f "$DOCK_FAILED"
    remove_dock_copy
    return
  fi
  local version stage
  version="v$(cat "$DOCK_SOURCE"/* "$DIR"/../dock/* "$DIR/service.sh" 2>/dev/null | md5sum | cut -c1-12)"
  if [[ -d $DOCK_COPY/$version ]] && plugin_on "$DOCK_ID"; then
    return 0
  fi
  [[ $(cat "$DOCK_FAILED" 2>/dev/null) == "$version" ]] && return 0
  # Omarchy's dock turned off, or replaced by the user's own copy: leave it.
  plugin_on omarchy.dock || plugin_on "$DOCK_ID" || return 0

  stage=$(mktemp -d "$HOME/.config/omarchy/plugins/.better-layouts-dock.XXXXXX") || return 0
  if ! make_dock_copy "$stage" "$version"; then
    rm -rf "$stage"
    dock_copy_failed "$version"
    return 0
  fi
  remove_dock_copy
  mv "$stage" "$DOCK_COPY"
  timeout 5 omarchy-shell shell rescanPlugins >/dev/null 2>&1
  for _ in {1..40}; do
    timeout 5 omarchy-shell shell listPlugins 2>/dev/null |
      jq -e --arg id "$DOCK_ID" 'any(.[]; .id == $id)' >/dev/null 2>&1 && break
    sleep 0.05
  done
  timeout 5 omarchy-shell shell enablePlugin "$DOCK_ID" '{}' >/dev/null 2>&1
  for _ in {1..20}; do
    plugin_on "$DOCK_ID" && timeout 5 omarchy-shell omarchy.dock refresh >/dev/null 2>&1 && return 0
    sleep 0.1
  done
  echo "better-layouts: the dock's copy doesn't answer; Omarchy's dock stays" >&2
  dock_copy_failed "$version"
}

lua_quote() { # single-quoted Lua string
  local s=${1//\\/\\\\}
  printf "'%s'" "${s//\'/\\\'}"
}

load_stage() {
  hyprctl eval "_G.stage_runtime = true; dofile($(lua_quote "$DIR/better-layouts.lua"))" >/dev/null
}

# Hyprland plugins must be built against the exact Hyprland that's installed.
# Rebuild when the package version or the plugin source changes (a plugin
# update); on failure, run without miniatures.
build_thumbs() {
  local version want have
  version=$(pacman -Q hyprland 2>/dev/null | awk '{ print $2 }')
  [[ -n $version ]] || return 0
  want="$version $(md5sum "$PLUGIN/main.cpp" | cut -c1-12)"
  have=$(cat "$STAMP" 2>/dev/null)
  [[ $want == "$have" ]] && return 0

  if ! command -v make >/dev/null || ! command -v g++ >/dev/null || ! pkg-config --exists hyprland 2>/dev/null; then
    echo "$want" >"$STAMP"
    notify "Miniature thumbnails need base-devel (make, g++). Stage works without them."
    return 0
  fi

  if make -B -C "$PLUGIN" >"$PLUGIN/build.log" 2>&1; then
    echo "$want" >"$STAMP"
  else
    rm -f "$SO"
    echo "$want" >"$STAMP"
    notify "Couldn't build the miniature-thumbnails plugin for Hyprland $version; thumbnails are plain. See $PLUGIN/build.log"
  fi
}

# A Hyprland plugin can't be fully unloaded (its C++ code stays mapped), and
# loading the same path again just returns that old copy. So each build is
# loaded from its own file, named after its stamp, and the previous one is
# unloaded first.
load_thumbs() {
  [[ -f $SO && -f $STAMP ]] || return 0
  local target previous
  target="$PLUGIN/stagethumbs-$(md5sum <"$STAMP" | cut -c1-12).so"
  [[ -f $target ]] || cp -f "$SO" "$target"
  previous=$(cat "$LOADED" 2>/dev/null)

  if hyprctl plugin list 2>/dev/null | grep -q '^Plugin stagethumbs '; then
    [[ $previous == "$target" ]] && return 0
    # Older versions of this script loaded stagethumbs.so itself.
    hyprctl plugin unload "${previous:-$SO}" >/dev/null
    sleep 0.3
  fi
  hyprctl plugin load "$target" >/dev/null || return 0
  echo "$target" >"$LOADED"
  # Earlier builds are no longer needed on disk (a loaded one stays in memory).
  find "$PLUGIN" -maxdepth 1 -name 'stagethumbs-*.so' ! -path "$target" -delete
  sleep 0.5
}

case "${1:-start}" in
  start)
    add_preload
    note_place
    load_stage # usable right away; the build can take a while
    build_thumbs
    # Loading a plugin re-runs the config (fresh Lua state), so load stage
    # again afterwards. Already loaded, it's a no-op.
    load_thumbs && load_stage
    ;;
  load)
    load_stage
    ;;
  stop)
    # Disabled or removed (no longer in shell.json): the preload line goes.
    # A shell restart keeps it, and the reload below loads the layouts again.
    # The shell lets go of the service once its new layout is written; wait
    # a moment for the file all the same before telling the two apart.
    off=0
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      enabled || { off=1; break; }
      sleep 0.1
    done
    if (( off )); then
      dock_minimized off
      dock_clicks off
      dock_copy off
      remove_preload
      notify_turned_off &
    fi
    # A reload drops the layouts and their binds. The thumbnails plugin stays
    # loaded until logout, but only acts on stage workspaces, so it is idle.
    hyprctl reload >/dev/null
    ;;
  preload)
    add_preload
    ;;
  unpreload)
    remove_preload
    ;;
  dock)
    dock_minimized "${2:-off}"
    dock_copy "${2:-off}"
    dock_clicks "${2:-off}" "${3:-}"
    ;;
  enable)
    enabled && exit 0
    omarchy plugin enable "$ID" >/dev/null
    if read -r section index <"$PLACE_FILE" 2>/dev/null && [[ -n $section ]]; then
      omarchy bar move "$ID" --section "$section" ${index:+--index "$index"} >/dev/null 2>&1 || true
    fi
    ;;
  *)
    echo "usage: $0 start|load|stop|preload|unpreload|dock|enable" >&2
    exit 1
    ;;
esac
