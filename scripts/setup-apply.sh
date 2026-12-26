#!/usr/bin/env bash
# Save what the welcome card (Welcome.qml) was left with when Done was
# pressed, and note that it has been shown.
#
#   setup-apply.sh <layouts yes|no> <window_buttons true|false|always> <widget show|hide|keep> [floating_button true|false] [widget_compact true|false] [dock_launcher true|false] [scratchpad off|<corner>|center]
#
# layouts yes gives the empty workspaces 1 to 5 Float, Master, Scroll, Stage
# and Tile (layout-defaults.sh --empty-only alphabetical). window_buttons
# (true: the window button on hover, "always": always shown, false: none)
# goes into ~/.config/omarchy/hamilton-jr.better-layouts.json, keeping
# everything else in it; the buttons follow the file at once. widget show
# puts Better Layouts' bar widget back where it was before it was hidden (or
# in the bar's left section), hide tucks it into the tray (`omarchy bar
# move`, or `put` when it isn't on the bar); it is never taken off the bar,
# which would turn Better Layouts off. floating_button (true: floating windows
# get the window button instead of Omarchy's title bar) goes into the same
# file, and the title bars follow at once (better-layouts.lua). widget_compact
# (true: the bar widget shows only its icon) goes there too; the widget
# follows the file at once. dock_launcher (true: the dock only launches
# apps; minimized windows stay out of it) goes there too;
# ui/DockLauncher.qml follows the file at once. scratchpad (top-left,
# top-right, bottom-left, bottom-right or center: where a terminal opens in the
# empty scratchpad, off: none) goes there too, as "terminal" in "scratchpad";
# hypr/scratchpad.lua reads the file each time, and a terminal already there
# goes to the new place.
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
settings="$HOME/.config/omarchy/hamilton-jr.better-layouts.json"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage"
id="hamilton-jr.better-layouts"

layouts=${1:-} buttons=${2:-} widget=${3:-} floating=${4:-} compact=${5:-} dock=${6:-} scratchpad=${7:-}
if [[ ! $layouts =~ ^(yes|no)$ || ! $buttons =~ ^(true|false|always)$ || ! $widget =~ ^(show|hide|keep)$ || ! $floating =~ ^(true|false|)$ || ! $compact =~ ^(true|false|)$ || ! $dock =~ ^(true|false|)$ || ! $scratchpad =~ ^(off|(top|bottom)-(left|right)|center|)$ ]]; then
  echo "Usage: setup-apply.sh <yes|no> <true|false|always> <show|hide|keep> [true|false] [true|false] [true|false] [off|<corner>|center]" >&2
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

old_place=$(jq -r '.scratchpad | objects | .terminal // "off"' <<<"${current:-null}" 2>/dev/null)
if [[ -n $current ]]; then
  tmp=$(mktemp "$settings.XXXXXX")
  [[ $buttons == always ]] && buttons='"always"'
  if jq --argjson buttons "$buttons" --arg floating "$floating" --arg compact "$compact" --arg dock "$dock" --arg scratchpad "$scratchpad" '
    .window_buttons = $buttons
    | if $floating == "" then . else .floating_button = ($floating == "true") end
    | if $compact == "" then . else .widget_compact = ($compact == "true") end
    | if $dock == "" then . else .dock_launcher = ($dock == "true") end
    | if $scratchpad == "" or ($scratchpad == "off" and (.scratchpad | type) != "object") then .
      else .scratchpad = ((.scratchpad | objects) // {}) + {terminal: (if $scratchpad == "off" then false else $scratchpad end)} end
  ' <<<"$current" >"$tmp"; then
    mv "$tmp" "$settings"
  else
    rm -f "$tmp"
  fi
fi

# Floating windows' title bars follow at once (none while the button is off).
if [[ -n $floating ]]; then
  on=false
  [[ $floating == true && $buttons != false ]] && on=true
  hyprctl eval "if _G.better_layouts and _G.better_layouts.set_floating_button then _G.better_layouts.set_floating_button($on) end" >/dev/null 2>&1 || true
fi

# The terminal in the scratchpad follows to the place just picked; with the
# same place as before it stays where it is, wherever it was dragged.
if [[ -n $current && -n $scratchpad && $scratchpad != off && $scratchpad != "${old_place:-off}" ]]; then
  hyprctl eval "if _G.better_layouts and _G.better_layouts.scratchpad then _G.better_layouts.scratchpad.replace() end" >/dev/null 2>&1 || true
fi

if [[ $layouts == yes ]]; then
  kept=$("$here/layout-defaults.sh" --empty-only alphabetical 2>&1 >/dev/null |
    sed -n 's/^Workspace \([0-9]*\) has windows.*/\1/p' | paste -sd ' ')
  message="Empty workspaces 1 to 5: Float, Master, Scroll, Stage, Tile."
  [[ -n $kept ]] && message+=" With windows, left as they were: ${kept// /, }."
  notify-send -a "Better Layouts" -h "string:omarchy-glyph:$(printf '\U000f0574')" "Better Layouts" "$message" 2>/dev/null || true
fi

# Where the widget is now: its bar section and place in it, the tray, or
# nowhere. Hiding notes the place, so showing it puts it back there.
read -r on_bar index < <(jq -r --arg id "$id" '
  [(.bar.layout // {}) | to_entries[] | .key as $section
   | (.value // []) | to_entries[] | select((.value.id? // .value) == $id)
   | "\($section) \(.key)"] | first // ""
' "$HOME/.config/omarchy/shell.json" 2>/dev/null || true)
place_file="$state_dir/widget-place"
place() { # <section> [index]
  local at=(--section "$1")
  [[ -n ${2:-} ]] && at+=(--index "$2")
  if [[ -n $on_bar ]]; then
    omarchy bar move "$id" "${at[@]}" >/dev/null
  else
    omarchy bar put "$id" "${at[@]}" >/dev/null
  fi
}
case $widget in
show)
  if [[ -z $on_bar || $on_bar == tray ]]; then
    read -r section index <"$place_file" 2>/dev/null || section=left index=""
    [[ -n $section && $section != tray ]] || section=left
    place "$section" "$index"
  fi
  ;;
hide)
  if [[ $on_bar != tray ]]; then
    [[ -n $on_bar ]] && echo "$on_bar $index" >"$place_file"
    place tray
  fi
  ;;
esac
