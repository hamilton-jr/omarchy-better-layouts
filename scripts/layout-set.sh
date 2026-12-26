#!/usr/bin/env bash
# Set the active workspace's layout: tile, float, scroll, stage or master.
#
# Omarchy's toggle handles Tile, Float and Scroll, under its own names: dwindle,
# floating and scrolling (omarchy_mode below), through scripts/quiet-toggle.
# Master is set here. Stage comes from hypr/stage.lua (a fork of Stage):
# enter_stage() enters it from any layout and leave_stage() leaves it straight
# for any other, so the windows move once.
set -euo pipefail

target=${1:-}
case "$target" in
  tile|float|scroll|stage|master) ;;
  *)
    echo "Usage: layout-set.sh <tile|float|scroll|stage|master>" >&2
    exit 1
    ;;
esac

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
current() { bash "$here/layout-current.sh"; }
# Omarchy's toggle without its "layout set" notification. It takes Omarchy's
# names for the layouts.
toggle() { "$here/quiet-toggle" "$(omarchy_mode "$1")"; }
omarchy_mode() {
  case "$1" in
    tile) echo dwindle ;;
    float) echo floating ;;
    scroll) echo scrolling ;;
    *) echo "$1" ;;
  esac
}

workspace_id=$(hyprctl activeworkspace -j | jq -r '.id // empty')
# Named and special workspaces report a non-positive id; Omarchy's saved
# layouts only cover numbered ones.
[[ $workspace_id =~ ^[0-9]+$ ]] && (( workspace_id > 0 )) || exit 1

[[ $(current) == "$target" ]] && exit 0

# A lone window on Scroll keeps to the right through a wide left gap
# (hypr/scroll.lua); the gap goes first, so the next layout never sees it.
hyprctl eval '_G.better_layouts.scroll.release()' >/dev/null 2>&1 || true
# Master's stack heights set by hand are put away, for when it is back.
hyprctl eval '_G.better_layouts.master.release()' >/dev/null 2>&1 || true

# A layout change rewrites the workspace's saved file under
# ~/.local/state/omarchy/workspace-layouts, which Hyprland watches: it reloads
# its config. Without the plugin's preload line that drops Stage until the
# plugin's service loads it again a moment later. Wait for it rather than
# finding it missing.
wait_for_stage() {
  local i
  for ((i = 0; i < 60; i++)); do
    hyprctl eval 'assert(_G.omarchy_stage)' >/dev/null 2>&1 && return 0
    sleep 0.05
  done
  return 1
}

# New windows open behind in Master and Stage, in front in the others
# (hypr/open-behind.lua). Before the change: it is saved by the time the change
# reloads the config. Quick presses of the key can find a reload under way.
set_direction() {
  local i
  for ((i = 0; i < 60; i++)); do
    hyprctl eval "assert(_G.better_layouts and _G.better_layouts.loaded); _G.better_layouts.open_behind.for_layout($workspace_id, \"$target\")" 2>/dev/null | grep -qx ok && return 0
    sleep 0.05
  done
}
set_direction

# The Stage layout lives in Lua; call it once it is there.
stage_call() {
  wait_for_stage && hyprctl eval "_G.omarchy_stage.$1" >/dev/null 2>&1 || {
    omarchy-notification-send --app-name "Better Layouts" -g $'\U000f0574' "Better Layouts" "The Stage layout is not loaded" || true
    exit 1
  }
}

set_master() {
  local apply="o.workspace_mode({ workspace = \"$workspace_id\", mode = \"master\" })"
  local dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/workspace-layouts"
  hyprctl eval "$apply" >/dev/null 2>&1 || exit 1
  mkdir -p "$dir" && printf '%s\n' "$apply" >"$dir/$workspace_id.lua"
  omarchy-shell -q omarchy.workspaces refresh || true
  omarchy-shell -q omarchy.dock refresh || true
}

case "$target" in
  tile|scroll|float|master)
    # Out of Stage straight into the target in one move (leave_stage); into
    # Float the windows stay where Stage drew them.
    if [[ $(current) == "stage" ]]; then
      stage_call "leave_stage(\"$(omarchy_mode "$target")\")"
      # The focused window takes Tile's or Scroll's main spot. leave_stage
      # schedules this too, but the config reload its layout change sets off
      # can drop the schedule; a separate call is done either way. (Toggling
      # from other layouts, the quiet toggle sees to it.)
      if [[ $target == tile || $target == scroll ]]; then
        hyprctl eval '_G.better_layouts.promote()' >/dev/null 2>&1 || true
      fi
    elif [[ $target == master ]]; then
      set_master
    else
      toggle "$target"
    fi
    # The focused window becomes the master; a separate call, so the layout
    # has applied by then.
    if [[ $target == master ]]; then
      hyprctl eval '_G.omarchy_stage.promote_master()' >/dev/null 2>&1 || true
      # Its stack has the heights set by hand again (hypr/master.lua); a config
      # reload may be under way, or the layout not on yet.
      for ((i = 0; i < 40; i++)); do
        hyprctl eval "assert(_G.better_layouts.loaded and _G.better_layouts.master.again($workspace_id))" 2>/dev/null | grep -qx ok && break
        sleep 0.05
      done
    fi
    ;;
  stage)
    # Straight from any layout in one step, so the windows animate once.
    stage_call "enter_stage()"
    ;;
esac

omarchy-shell -q omarchy.workspaces refresh || true
# Into Scroll with one window: the wide left gap again (hypr/scroll.lua).
hyprctl eval '_G.better_layouts.scroll.refresh()' >/dev/null 2>&1 || true
# The windows moved: Better Layouts' agent badges look again (AgentBadges.qml).
hyprctl dispatch 'hl.dsp.event("better-layouts:layout")' >/dev/null 2>&1 || true
# The cursor hides in the middle of the screen until the mouse moves
# (hypr/cursor.lua).
hyprctl eval '_G.better_layouts.cursor()' >/dev/null 2>&1 || true
