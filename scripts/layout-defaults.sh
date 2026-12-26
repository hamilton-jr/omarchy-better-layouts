#!/usr/bin/env bash
# Give workspaces a layout of their own, from a terminal: tile, float, scroll,
# stage or master. A workspace keeps its layout across restarts, as one set
# with SUPER + L does; the others follow Omarchy's default layout.
#
#   layout-defaults.sh                  show each workspace's saved layout
#   layout-defaults.sh alphabetical     1 Float, 2 Master, 3 Scroll, 4 Stage, 5 Tile
#                                       (new windows open behind in Master and
#                                       Stage, in front in the others)
#   layout-defaults.sh 3 scroll 4 stage set the layouts of the workspaces given
#   layout-defaults.sh --empty-only ...  leave workspaces with windows as they are
#
# An empty workspace, or one with nothing but minimized windows, only has its
# saved layout rewritten. A workspace with windows is visited and changed the
# way SUPER + L changes it, so its windows move once; then the workspace you
# were on comes back. With --empty-only it is skipped instead (the welcome card,
# Welcome.qml via scripts/setup-apply.sh, asks for that).
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
modes_dir="$state_home/omarchy/workspace-layouts"
stage_file="$state_home/hypr-stage/workspaces"
SHOW_UP_TO=10

usage() {
  cat >&2 <<'EOF'
Usage: layout-defaults.sh                     show each workspace's saved layout
       layout-defaults.sh alphabetical        1 Float, 2 Master, 3 Scroll, 4 Stage, 5 Tile
       layout-defaults.sh <ws> <layout> ...   e.g. 3 scroll 4 stage
       layout-defaults.sh --empty-only ...    leave workspaces with windows as they are
Layouts: tile, float, scroll, stage, master
EOF
  exit 1
}

# Omarchy's names for the layouts it saves; Stage is saved as scrolling plus
# the workspace's line in Stage's own list (hypr/stage.lua does the same).
omarchy_mode() {
  case "$1" in
    tile) echo dwindle ;;
    float) echo floating ;;
    scroll | stage) echo scrolling ;;
    master) echo master ;;
  esac
}

plugin_name() {
  case "$1" in
    dwindle) echo tile ;;
    floating) echo float ;;
    scrolling) echo scroll ;;
    *) echo "$1" ;;
  esac
}

in_stage_list() { [[ -f $stage_file ]] && grep -qx -- "$1" "$stage_file"; }

saved_layout() {
  local ws=$1 mode
  if in_stage_list "$ws"; then
    echo stage
  elif [[ -f $modes_dir/$ws.lua ]]; then
    mode=$(sed -n 's/.*mode = "\([a-z]*\)".*/\1/p' "$modes_dir/$ws.lua")
    plugin_name "${mode:-?}"
  fi
}

show() {
  local default ws layout
  default=$(plugin_name "$(omarchy-hyprland-workspace-layout-default 2>/dev/null || echo dwindle)")
  for ((ws = 1; ws <= SHOW_UP_TO; ws++)); do
    layout=$(saved_layout "$ws")
    if [[ -n $layout ]]; then
      printf '%2d  %s\n' "$ws" "$layout"
    else
      printf '%2d  %s (Omarchy default)\n' "$ws" "$default"
    fi
  done
}

# Workspaces with windows on them. Windows minimized from one don't count: they
# are out of view, and take their place in the new layout when they come back.
busy_workspaces() {
  hyprctl workspaces -j | jq -r '.[] | select(.id >= 1 and (.windows // 0) > 0) | .id'
}

# An empty workspace: rewrite what Omarchy and Stage load at start-up.
write_saved() {
  local ws=$1 layout=$2 tmp
  mkdir -p "$modes_dir" "$(dirname "$stage_file")"
  printf 'o.workspace_mode({ workspace = "%s", mode = "%s" })\n' "$ws" "$(omarchy_mode "$layout")" >"$modes_dir/$ws.lua"
  tmp=$(mktemp)
  [[ -f $stage_file ]] && grep -vx -- "$ws" "$stage_file" | grep -v '^$' >"$tmp" || true
  [[ $layout == stage ]] && echo "$ws" >>"$tmp"
  mv "$tmp" "$stage_file"
}

wait_for_stage() {
  local i
  for ((i = 0; i < 60; i++)); do
    hyprctl eval 'assert(_G.omarchy_stage)' >/dev/null 2>&1 && return 0
    sleep 0.05
  done
  return 1
}

focus_workspace() {
  hyprctl dispatch "hl.dsp.focus({ workspace = '$1' })" >/dev/null
  sleep 0.2
}

# Read the requests: pairs of workspace and layout.
declare -a order=()
declare -A want=()
empty_only=false
preset=false
if [[ ${1:-} == --empty-only ]]; then
  empty_only=true
  shift
  (( $# )) || usage
fi
case "${1:-}" in
  "") show; exit 0 ;;
  -h | --help) usage ;;
  alphabetical)
    preset=true
    set -- 1 float 2 master 3 scroll 4 stage 5 tile
    ;;
esac
(( $# % 2 == 0 )) || usage
while (( $# )); do
  ws=$1 layout=$2
  shift 2
  [[ $ws =~ ^[1-9][0-9]*$ ]] || { echo "Not a workspace number: $ws" >&2; usage; }
  case "$layout" in
    tile | float | scroll | stage | master) ;;
    *) echo "Not a layout: $layout" >&2; usage ;;
  esac
  [[ -n ${want[$ws]:-} ]] || order+=("$ws")
  want[$ws]=$layout
done

busy=" $(busy_workspaces | tr '\n' ' ') "
declare -a visit=()
behind=""
wrote=false
for ws in "${order[@]}"; do
  if [[ $busy == *" $ws "* ]]; then
    if $empty_only; then
      echo "Workspace $ws has windows: left as it is" >&2
      continue
    else
      visit+=("$ws")
    fi
  else
    write_saved "$ws" "${want[$ws]}"
    wrote=true
  fi
  # In the plugin's own layouts the main window stays where it is when a new
  # one opens (hypr/open-behind.lua); the others open in front.
  case "${want[$ws]}" in
    master | stage) behind+="[$ws] = true, " ;;
    *) behind+="[$ws] = false, " ;;
  esac
done

# Hyprland reloads by itself when Omarchy's files change, but Stage's list is
# read only at config load: reload once so both are applied.
if $wrote; then
  hyprctl reload >/dev/null
  wait_for_stage || true
fi

if (( ${#visit[@]} )); then
  back=$(hyprctl activeworkspace -j | jq -r '.id')
  for ws in "${visit[@]}"; do
    focus_workspace "$ws"
    bash "$here/layout-set.sh" "${want[$ws]}" || echo "Could not set workspace $ws to ${want[$ws]}" >&2
    wait_for_stage || true
  done
  focus_workspace "$back"
fi

if $preset && [[ -n $behind ]]; then
  hyprctl eval "if better_layouts and better_layouts.open_behind then better_layouts.open_behind.set({ $behind}) end" >/dev/null || true
fi

show
