#!/usr/bin/env bash
# Print the active workspace's layout: tile, float, scroll, stage, master or
# other. Hyprland and Omarchy call Tile, Float and Scroll dwindle, floating and
# scrolling; this plugin uses its own names.
set -euo pipefail

workspace_json=$(hyprctl activeworkspace -j)
workspace_id=$(jq -r '.id // empty' <<<"$workspace_json")
tiled_layout=$(jq -r '.tiledLayout // empty' <<<"$workspace_json")

# Stage is a Lua layout, so Omarchy's built-in layout helper can report the
# workspace's previous standard mode instead of the layout Hyprland is running.
case "$tiled_layout" in
  lua:stage)
    printf 'stage\n'
    exit 0
    ;;
  master)
    # Float keeps the tiled layout it came from, so a workspace floated from
    # Master still reports master: ask Omarchy before calling it Master.
    if [[ -n "$workspace_id" ]] &&
      [[ $(omarchy-hyprland-workspace-layout-current "$workspace_id" 2>/dev/null) == floating ]]; then
      printf 'float\n'
    else
      printf 'master\n'
    fi
    exit 0
    ;;
esac

# Omarchy's names for Tile, Float and Scroll, in this plugin's names.
short_name() {
  case "$1" in
    dwindle) printf 'tile\n' ;;
    floating) printf 'float\n' ;;
    scrolling) printf 'scroll\n' ;;
    *) return 1 ;;
  esac
}

# Omarchy remembers Float separately; use its helper for its own layouts.
if [[ -n "$workspace_id" ]]; then
  mode=$(omarchy-hyprland-workspace-layout-current "$workspace_id" 2>/dev/null || true)
  short_name "$mode" && exit 0
fi

short_name "$tiled_layout" || printf 'other\n'
