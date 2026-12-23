#!/usr/bin/env bash
# The first time Better Layouts starts (right after it is installed and
# enabled), ask once whether workspaces 1-5 should get one layout each, in
# alphabetical order: Float, Master, Scroll, Stage, Tile. Only empty
# workspaces change; one with windows keeps its layout. Whatever the answer,
# even closing the menu, the question isn't asked again; the README gives the
# command for later (scripts/layout-defaults.sh alphabetical).
#
# Started in the background by hypr/service.sh start, on every shell start;
# after the first time it only finds its marker and exits.
#
#   first-run.sh          ask, unless asked before
#   first-run.sh --again  ask even if asked before (to try it out)
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage"
marker="$state_dir/first-run-layouts"

[[ ${1:-} == --again ]] || [[ ! -e $marker ]] || exit 0
mkdir -p "$state_dir"
# One question at a time, even if two services start together.
exec 9>"$state_dir/first-run.lock"
flock -n 9 || exit 0
[[ ${1:-} == --again ]] || [[ ! -e $marker ]] || exit 0

# Omarchy's display language picks the text: Portuguese or English.
language=$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/language" 2>/dev/null || true)
if [[ $language == pt* ]]; then
  title="Better Layouts: um layout para cada espaço?"
  yes="Dar um layout a cada espaço"
  yes_sub="Espaços vazios de 1 a 5: Float, Master, Scroll, Stage, Tile"
  no="Manter meus layouts"
  no_sub="Quando quiser: scripts/layout-defaults.sh alphabetical"
  done_msg="Espaços vazios de 1 a 5: Float, Master, Scroll, Stage, Tile."
  kept_msg="Com janelas, ficaram como estavam:"
else
  title="Better Layouts: a layout for each workspace?"
  yes="Give each workspace a layout"
  yes_sub="Empty workspaces 1 to 5: Float, Master, Scroll, Stage, Tile"
  no="Keep my layouts"
  no_sub="Any time later: scripts/layout-defaults.sh alphabetical"
  done_msg="Empty workspaces 1 to 5: Float, Master, Scroll, Stage, Tile."
  kept_msg="With windows, left as they were:"
fi

# Let the shell finish starting (at login) before its menu is asked for.
[[ ${1:-} == --again ]] || sleep 3

# Omarchy's menu is 300 wide by default, too narrow for the subtexts.
choice=$(omarchy-menu-select "$title" \
  $'\t'"$yes"$'\t'"$yes_sub" \
  $'\t'"$no"$'\t'"$no_sub" \
  -- --width 600) || choice=""
date '+%F %T' >"$marker"

[[ ${choice%%$'\t'*} == "$yes" ]] || exit 0

kept=$("$here/layout-defaults.sh" --empty-only alphabetical 2>&1 >/dev/null |
  sed -n 's/^Workspace \([0-9]*\) has windows.*/\1/p' | paste -sd ' ')
message=$done_msg
[[ -n $kept ]] && message+=" $kept_msg ${kept// /, }."
notify-send -a "Better Layouts" "Better Layouts" "$message" 2>/dev/null || true
