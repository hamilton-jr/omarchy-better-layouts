#!/bin/bash
# Runtime loader used by the plugin's service (Service.qml).
#
# Better Layouts is loaded into the running Hyprland with `hyprctl eval`. A
# config reload starts a fresh Lua state without it, so it also adds one line
# to ~/.config/hypr/hyprland.lua (see hypr/preload.lua for why) that loads it
# on every config run; the line is taken out again when the plugin is
# disabled or removed. Without the line (if adding it failed), the service
# loads it again after each reload, with a short flash on Stage workspaces.
#
# Usage: service.sh start   add the preload line, build/load the thumbnails
#                           plugin, load Better Layouts; the first time,
#                           ask about a layout per workspace (first-run.sh)
#        service.sh load    load Better Layouts (after a config reload)
#        service.sh stop    the shell let go of the service: when the plugin
#                           was disabled or removed, take the preload line out;
#                           reload Hyprland so the layouts are gone (or, on a
#                           shell restart, loaded again by the preload line)
#        service.sh preload    add the preload line
#        service.sh unpreload  take the preload line out (uninstall.sh)

set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$DIR/stagethumbs"
SO="$PLUGIN/stagethumbs.so"
STAMP="$PLUGIN/.built-for"
LOADED="$PLUGIN/.loaded" # path of the copy loaded into Hyprland

ID="hamilton-jr.better-layouts"
CONFIG="$HOME/.config/hypr/hyprland.lua"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
MARKER="-- better-layouts:preload"
PRELOAD_LINE="pcall(dofile, os.getenv(\"HOME\") .. \"/.config/omarchy/plugins/$ID/hypr/preload.lua\") $MARKER"

notify() {
  notify-send -a "Better Layouts" "Better Layouts" "$1" 2>/dev/null || true
  echo "better-layouts: $1"
}

# The line goes at the end, after the user's own bindings, so the layout keys
# win. A comment above it says what it is.
add_preload() {
  [[ -f $CONFIG ]] || return 0
  grep -Fq -- "$MARKER" "$CONFIG" && return 0
  printf '\n-- Better Layouts (%s) keeps its layouts across config reloads; removed when disabled. %s\n%s\n' \
    "$ID" "$MARKER" "$PRELOAD_LINE" >>"$CONFIG"
}

remove_preload() {
  [[ -f $CONFIG ]] && grep -Fq -- "$MARKER" "$CONFIG" || return 0
  local tmp
  tmp=$(mktemp "$CONFIG.XXXXXX") || return 1
  # Drop the marked lines and the blank line the plugin put before them.
  awk -v marker="$MARKER" '
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (index(line[i], marker)) continue
        if (line[i] == "" && i < NR && index(line[i + 1], marker)) continue
        print line[i]
      }
    }
  ' "$CONFIG" >"$tmp" && cat "$tmp" >"$CONFIG"
  rm -f "$tmp"
}

enabled() {
  [[ -f $SHELL_JSON ]] && grep -Fq "\"$ID\"" "$SHELL_JSON"
}

lua_quote() { # single-quoted Lua string
  local s=${1//\\/\\\\}
  printf "'%s'" "${s//\'/\\\'}"
}

load_stage() {
  hyprctl eval "_G.stage_runtime = true; dofile($(lua_quote "$DIR/better-layouts.lua"))" >/dev/null
}

# Hyprland plugins must be built against the exact Hyprland that's installed.
# Rebuild when the package version or the plugin source changes (a plugin
# update); on failure, run without miniatures.
build_thumbs() {
  local version want have
  version=$(pacman -Q hyprland 2>/dev/null | awk '{ print $2 }')
  [[ -n $version ]] || return 0
  want="$version $(md5sum "$PLUGIN/main.cpp" | cut -c1-12)"
  have=$(cat "$STAMP" 2>/dev/null)
  [[ $want == "$have" ]] && return 0

  if ! command -v make >/dev/null || ! command -v g++ >/dev/null || ! pkg-config --exists hyprland 2>/dev/null; then
    echo "$want" >"$STAMP"
    notify "Miniature thumbnails need base-devel (make, g++). Stage works without them."
    return 0
  fi

  if make -B -C "$PLUGIN" >"$PLUGIN/build.log" 2>&1; then
    echo "$want" >"$STAMP"
  else
    rm -f "$SO"
    echo "$want" >"$STAMP"
    notify "Couldn't build the miniature-thumbnails plugin for Hyprland $version; thumbnails are plain. See $PLUGIN/build.log"
  fi
}

# A Hyprland plugin can't be fully unloaded (its C++ code stays mapped), and
# loading the same path again just returns that old copy. So each build is
# loaded from its own file, named after its stamp, and the previous one is
# unloaded first.
load_thumbs() {
  [[ -f $SO && -f $STAMP ]] || return 0
  local target previous
  target="$PLUGIN/stagethumbs-$(md5sum <"$STAMP" | cut -c1-12).so"
  [[ -f $target ]] || cp -f "$SO" "$target"
  previous=$(cat "$LOADED" 2>/dev/null)

  if hyprctl plugin list 2>/dev/null | grep -q '^Plugin stagethumbs '; then
    [[ $previous == "$target" ]] && return 0
    # Older versions of this script loaded stagethumbs.so itself.
    hyprctl plugin unload "${previous:-$SO}" >/dev/null
    sleep 0.3
  fi
  hyprctl plugin load "$target" >/dev/null || return 0
  echo "$target" >"$LOADED"
  # Earlier builds are no longer needed on disk (a loaded one stays in memory).
  find "$PLUGIN" -maxdepth 1 -name 'stagethumbs-*.so' ! -path "$target" -delete
  sleep 0.5
}

case "${1:-start}" in
  start)
    add_preload
    load_stage # usable right away; the build can take a while
    # The first time only: ask whether workspaces 1-5 get a layout each.
    setsid -f "$DIR/../scripts/first-run.sh" </dev/null >/dev/null 2>&1
    build_thumbs
    # Loading a plugin re-runs the config (fresh Lua state), so load stage
    # again afterwards. Already loaded, it's a no-op.
    load_thumbs && load_stage
    ;;
  load)
    load_stage
    ;;
  stop)
    # Disabled or removed (no longer in shell.json): the preload line goes.
    # A shell restart keeps it, and the reload below loads the layouts again.
    enabled || remove_preload
    # A reload drops the layouts and their binds. The thumbnails plugin stays
    # loaded until logout, but only acts on stage workspaces, so it is idle.
    hyprctl reload >/dev/null
    ;;
  preload)
    add_preload
    ;;
  unpreload)
    remove_preload
    ;;
  *)
    echo "usage: $0 start|load|stop|preload|unpreload" >&2
    exit 1
    ;;
esac
