#!/bin/bash
# Uninstall Better Layouts.
#
#   ./uninstall.sh [--yes] [--purge]
#
# 1. Takes the plugin's preload line out of ~/.config/hypr/hyprland.lua (the
#    plugin also does this itself when it is disabled or removed), and the AI
#    agent hooks out of Claude Code's, Codex's and Pi's settings.
# 2. Removes the plugin with `omarchy plugin remove`, which disables it first;
#    --yes is passed on to skip its confirmation.
# 3. Reloads Hyprland, so the layouts and their keys are gone, then unloads
#    the thumbnails plugin (stagethumbs) from Hyprland, so its drag and
#    thumbnail hooks are gone too, not only at logout.
#
# --purge also deletes the settings file and the saved Stage state:
#   ~/.config/omarchy/hamilton-jr.better-layouts.json
#   ~/.local/state/hypr-stage/
# Workspaces left in Stage then come back in Scroll, and in Master as saved.
set -euo pipefail

ID="hamilton-jr.better-layouts"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

yes=()
purge=0
for arg in "$@"; do
  case "$arg" in
    --yes | -y) yes=(--yes) ;;
    --purge) purge=1 ;;
    *)
      echo "Usage: uninstall.sh [--yes] [--purge]" >&2
      exit 1
      ;;
  esac
done

# Which copy of the thumbnails plugin Hyprland has loaded: read now, as the
# plugin's folder goes below.
thumbs=$(cat "$here/hypr/stagethumbs/.loaded" 2>/dev/null || true)

bash "$here/hypr/service.sh" dock off || true
bash "$here/hypr/service.sh" unpreload
echo "Removed the preload line from ~/.config/hypr/hyprland.lua."

python3 "$here/hooks/install-agent-hooks.py" --remove || true
echo "Removed the AI agent hooks, if they were there."

if [[ -e $HOME/.config/omarchy/plugins/$ID ]]; then
  omarchy plugin remove "$ID" "${yes[@]}"
fi

if (( purge )); then
  rm -f "$HOME/.config/omarchy/$ID.json"
  rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/hypr-stage"
  echo "Deleted the settings file and the saved Stage state."
fi

hyprctl reload >/dev/null 2>&1 || true

# After the reload, so no Stage code is left to call it. Its exit takes out
# every hook it put in.
if hyprctl plugin list 2>/dev/null | grep -q '^Plugin stagethumbs '; then
  sleep 0.5
  hyprctl plugin unload "${thumbs:-$here/hypr/stagethumbs/stagethumbs.so}" >/dev/null 2>&1 \
    && echo "Unloaded the thumbnails plugin from Hyprland." \
    || echo "The thumbnails plugin stays loaded in Hyprland until you log out."
fi
