#!/usr/bin/env bash
# Open behind on or off for the active workspace, as SUPER + END does: new
# windows open behind the one you're in, or in front again. The bar widget
# runs this on a right click.
set -euo pipefail

hyprctl eval 'if better_layouts and better_layouts.open_behind then better_layouts.open_behind.toggle() end' >/dev/null
