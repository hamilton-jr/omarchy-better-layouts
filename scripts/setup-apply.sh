#!/usr/bin/env bash
# Save what the welcome card (Welcome.qml) was left with when Done was
# pressed, and note that it has been shown.
#
#   setup-apply.sh <layouts yes|no> <window_buttons true|false> <widget install|remove|keep>
#
# layouts yes gives the empty workspaces 1 to 5 Float, Master, Scroll, Stage
# and Tile (layout-defaults.sh --empty-only alphabetical). window_buttons
# goes into ~/.config/omarchy/hamilton-jr.better-layouts.json, keeping
# everything else in it; the buttons follow the file at once. widget install
# or remove opens Omarchy's floating terminal on `omarchy plugin add` or
# `omarchy plugin remove` for Better Layouts Widget, so the user sees it and
# answers its questions (which bar section; are you sure).
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
settings="$HOME/.config/omarchy/hamilton-jr.better-layouts.json"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage"
widget_id="hamilton-jr.better-layouts-widget"
# Filled in when the widget is published.
widget_url="https://github.com/<you>/omarchy-better-layouts-widget"

layouts=${1:-} buttons=${2:-} widget=${3:-}
if [[ ! $layouts =~ ^(yes|no)$ || ! $buttons =~ ^(true|false)$ || ! $widget =~ ^(install|remove|keep)$ ]]; then
  echo "Usage: setup-apply.sh <yes|no> <true|false> <install|remove|keep>" >&2
  exit 1
fi

mkdir -p "$state_dir"
date '+%F %T' >"$state_dir/first-run-layouts"

# The current file, or {} when it is missing or isn't JSON an object.
current='{}'
if [[ -s $settings ]] && jq -e 'type == "object"' "$settings" >/dev/null 2>&1; then
  current=$(cat "$settings")
elif [[ -s $settings ]]; then
  echo "setup-apply.sh: $settings isn't a JSON object; left as it is" >&2
  current=""
fi

if [[ -n $current ]]; then
  tmp=$(mktemp "$settings.XXXXXX")
  if jq --argjson buttons "$buttons" '.window_buttons = $buttons' <<<"$current" >"$tmp"; then
    mv "$tmp" "$settings"
  else
    rm -f "$tmp"
  fi
fi

if [[ $layouts == yes ]]; then
  kept=$("$here/layout-defaults.sh" --empty-only alphabetical 2>&1 >/dev/null |
    sed -n 's/^Workspace \([0-9]*\) has windows.*/\1/p' | paste -sd ' ')
  message="Empty workspaces 1 to 5: Float, Master, Scroll, Stage, Tile."
  [[ -n $kept ]] && message+=" With windows, left as they were: ${kept// /, }."
  notify-send -a "Better Layouts" "Better Layouts" "$message" 2>/dev/null || true
fi

case $widget in
install)
  omarchy-launch-floating-terminal-with-presentation "omarchy plugin add $widget_url --enable" ;;
remove)
  omarchy-launch-floating-terminal-with-presentation "omarchy plugin remove $widget_id" ;;
esac
