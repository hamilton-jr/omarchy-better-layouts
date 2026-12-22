#!/usr/bin/env bash
# Print "semi" when the active workspace (or the one given) is Semi: some of
# its windows are tiled and some float because you let them, with SUPER + T or
# the window buttons (hypr/float.lua tags those better-layouts-floated), or
# because Float floated them (Omarchy's omarchy-mode-floated and
# omarchy-mode-opened tags). Dialogs and apps that float on their own account
# don't count, nor do minimized windows. Prints nothing otherwise.
#
# Semi is not a layout you can pick: the bar widget shows it in place of the
# layout's name, and everything else keeps using layout-current.sh.
set -euo pipefail

workspace_id=${1:-$(hyprctl activeworkspace -j | jq -r '.id // empty')}
[[ -n $workspace_id ]] || exit 0

hyprctl clients -j | jq -r --argjson ws "$workspace_id" '
  def tagged($name): (.tags // []) | any(. == $name or . == ($name + "*"));
  [.[] | select(.workspace.id == $ws and .mapped and (.hidden | not))] as $windows
  | ($windows | any(.floating | not)) as $tiled
  | ($windows | any(.floating and (tagged("better-layouts-floated")
      or tagged("omarchy-mode-floated") or tagged("omarchy-mode-opened")))) as $loose
  | if $tiled and $loose then "semi" else empty end
'
