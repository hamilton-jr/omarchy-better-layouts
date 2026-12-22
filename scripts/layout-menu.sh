#!/usr/bin/env bash
# The layout menu key. Opens (or closes) the menu of the Better Layouts Widget
# plugin (hamilton-jr.better-layouts-widget) when its widget sits in a bar
# section of a shown bar. Otherwise (no widget plugin, the bar hidden, the
# widget in the tray's drawer or off the bar; the shell finds a widget's menu
# through the widget) it lists the layouts in Omarchy's own menu; clicking the
# widget in the drawer still opens its menu.
set -euo pipefail

WIDGET="hamilton-jr.better-layouts-widget"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
shell_json="$HOME/.config/omarchy/shell.json"

# In a bar section of a shown bar; the tray's drawer doesn't count. Omarchy
# hides the bar (`omarchy toggle bar`) by leaving this flag.
on_bar() {
  [[ ! -e $HOME/.local/state/omarchy/toggles/bar-off ]] || return 1
  [[ -f $shell_json ]] && jq -e --arg id "$WIDGET" '
    (.bar.layout // {}) as $layout
    | [($layout | keys) - ["tray"] | .[] as $s | ($layout[$s] // [])[]? | (.id? // .) | strings]
    | index($id) != null
  ' "$shell_json" >/dev/null 2>&1
}

if on_bar; then
  exec omarchy-shell shell toggle "$WIDGET"
fi

# Omarchy's menu: the layouts in the widget menu's order, a check mark on the
# current one, and an Open behind row. Its cursor starts on the first row;
# typing filters the rows, and Enter picks the first one left.
#
# Pressing the key again while it is open closes it, like the widget's menu.
# omarchy-menu-select waits until its own menu answers, and a menu opened over
# it never does, so the earlier wait is ended here too.
pid_file="${XDG_RUNTIME_DIR:-/tmp}/better-layouts-menu.pid"
kill_tree() {
  local child
  for child in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$child"; done
  kill "$1" 2>/dev/null || true
}
if [[ -s $pid_file ]] && previous=$(<"$pid_file") && kill -0 "$previous" 2>/dev/null &&
  [[ $(ps -o args= -p "$previous") == *layout-menu.sh* ]]; then
  kill_tree "$previous"
  rm -f "$pid_file"
  omarchy-menu close >/dev/null 2>&1 || true
  exit 0
fi
echo $$ >"$pid_file"
trap '[[ $(cat "$pid_file" 2>/dev/null) == $$ ]] && rm -f "$pid_file"' EXIT

labels=(Float Master Scroll Stage Tile)
# The last row turns open behind on or off for this workspace (SUPER + END,
# a right click on the widget); its check mark says it's on. The menu then
# opens again, so a layout can still be picked.
OPEN_BEHIND="Open behind"
open_behind_file="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage/open-behind"

open_behind_on() {
  local id
  id=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty') || return 1
  [[ -n $id && -f $open_behind_file ]] && grep -qx "$id" "$open_behind_file"
}

while true; do
  current=$("$here/layout-current.sh" 2>/dev/null || echo other)
  rows=()
  for label in "${labels[@]}"; do
    if [[ ${label,,} == "$current" ]]; then
      rows+=($'\u2713\t'"$label")
    else
      rows+=($' \t'"$label")
    fi
  done
  if open_behind_on; then
    rows+=($'\u2713\t'"$OPEN_BEHIND")
  else
    rows+=($' \t'"$OPEN_BEHIND")
  fi

  choice=$(printf '%s\n' "${rows[@]}" | omarchy-menu-select "Layout") || exit 0
  [[ -n $choice ]] || exit 0
  if [[ $choice == "$OPEN_BEHIND" ]]; then
    "$here/open-behind-toggle.sh" || true
    continue
  fi
  exec "$here/layout-set.sh" "${choice,,}"
done
