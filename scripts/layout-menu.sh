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
# current one. Its cursor starts on the first row; typing filters the rows.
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
current=$("$here/layout-current.sh" 2>/dev/null || echo other)
rows=()
for label in "${labels[@]}"; do
  if [[ ${label,,} == "$current" ]]; then
    rows+=($'\u2713\t'"$label")
  else
    rows+=($' \t'"$label")
  fi
done

choice=$(printf '%s\n' "${rows[@]}" | omarchy-menu-select "Layout") || exit 0
[[ -n $choice ]] || exit 0
exec "$here/layout-set.sh" "${choice,,}"
