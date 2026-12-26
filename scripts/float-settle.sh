#!/usr/bin/env bash
# A Float workspace whose windows have all been tiled (the title bar's tile
# button, SUPER + T) becomes the tiled layout those windows are in: Tile, or
# Master or Scroll when it was floated from one of them (Float keeps the
# tiled layout it came from). Then the bar says so, and new windows open
# tiled, like the rest. The windows stay where they are. A workspace that was
# on another layout when it became Float by itself (hypr/auto-float.lua) is on
# that one again, Stage too.
#
#   float-settle.sh [workspace-id]   (default: the active workspace)
#
# Run by the plugin's service after a window is tiled or closed. Nothing
# happens on an empty workspace, or while any window there still floats.
set -euo pipefail

workspace_id=${1:-$(hyprctl activeworkspace -j | jq -r '.id // empty')}
[[ $workspace_id =~ ^[0-9]+$ ]] && (( workspace_id > 0 )) || exit 0

[[ $(omarchy-hyprland-workspace-layout-current "$workspace_id" 2>/dev/null) == floating ]] || exit 0

read -r total floating < <(hyprctl clients -j | jq -r --argjson ws "$workspace_id" '
  [.[] | select(.workspace.id == $ws and .mapped != false)]
  | "\(length) \(map(select(.floating)) | length)"')
(( total > 0 && floating == 0 )) || exit 0

# On Stage already: auto-float.lua put it there before tiling the last window,
# and saves it itself.
[[ $(hyprctl workspaces -j | jq -r --argjson ws "$workspace_id" 'first(.[] | select(.id == $ws) | .tiledLayout) // empty') == lua:stage ]] && exit 0

# Float by itself (hypr/auto-float.lua): the layout it was before, noted there,
# as a config reload since then has made Hyprland forget it.
from="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage/float-from"
tiled=$(sed -n "s/^$workspace_id //p" "$from" 2>/dev/null || true)
if [[ $tiled == lua:stage && $(hyprctl activeworkspace -j | jq -r '.id') == "$workspace_id" ]] &&
  hyprctl eval 'assert(_G.omarchy_stage.enter_stage())' >/dev/null 2>&1; then
  omarchy-shell -q omarchy.workspaces refresh || true
  omarchy-shell -q omarchy.dock refresh || true
  exit 0
fi
[[ -n $tiled ]] || tiled=$(hyprctl workspaces -j | jq -r --argjson ws "$workspace_id" 'first(.[] | select(.id == $ws) | .tiledLayout) // empty')
case "$tiled" in
  dwindle | master | scrolling) mode=$tiled ;;
  lua:stage) mode=scrolling ;;
  *) mode=dwindle ;;
esac

# How Omarchy itself saves a workspace's layout (as layout-set.sh does for
# Master): apply it, and write it to the file it loads on every start.
apply="o.workspace_mode({ workspace = \"$workspace_id\", mode = \"$mode\" })"
dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/workspace-layouts"
hyprctl eval "$apply" >/dev/null 2>&1 || exit 1
mkdir -p "$dir" && printf '%s\n' "$apply" >"$dir/$workspace_id.lua"
omarchy-shell -q omarchy.workspaces refresh || true
omarchy-shell -q omarchy.dock refresh || true
