#!/usr/bin/env bash
# Save what the welcome card (Welcome.qml) was left with when Done was
# pressed, and note that it has been shown.
#
#   setup-apply.sh <layouts yes|no> <window_buttons true|false> <alone_on_main_spot true|false>
#
# layouts yes gives the empty workspaces 1 to 5 Float, Master, Scroll, Stage
# and Tile (layout-defaults.sh --empty-only alphabetical). The two settings go
# into ~/.config/omarchy/hamilton-jr.better-layouts.json, keeping everything
# else in it; the window buttons follow the file at once, and a changed
# alone_on_main_spot reloads Hyprland's config, where it is read.
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
settings="$HOME/.config/omarchy/hamilton-jr.better-layouts.json"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage"

layouts=${1:-} buttons=${2:-} alone=${3:-}
if [[ ! $layouts =~ ^(yes|no)$ || ! $buttons =~ ^(true|false)$ || ! $alone =~ ^(true|false)$ ]]; then
  echo "Usage: setup-apply.sh <yes|no> <true|false> <true|false>" >&2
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
  was_alone=$(jq -r 'if .alone_on_main_spot == false then "false" else "true" end' <<<"$current")
  tmp=$(mktemp "$settings.XXXXXX")
  if jq --argjson buttons "$buttons" --argjson alone "$alone" \
    '.window_buttons = $buttons | .alone_on_main_spot = $alone' <<<"$current" >"$tmp"; then
    mv "$tmp" "$settings"
  else
    rm -f "$tmp"
  fi
  [[ $alone == "$was_alone" ]] || hyprctl reload >/dev/null
fi

if [[ $layouts == yes ]]; then
  kept=$("$here/layout-defaults.sh" --empty-only alphabetical 2>&1 >/dev/null |
    sed -n 's/^Workspace \([0-9]*\) has windows.*/\1/p' | paste -sd ' ')
  message="Empty workspaces 1 to 5: Float, Master, Scroll, Stage, Tile."
  [[ -n $kept ]] && message+=" With windows, left as they were: ${kept// /, }."
  notify-send -a "Better Layouts" "Better Layouts" "$message" 2>/dev/null || true
fi
