#!/usr/bin/env bash
# Step the active workspace to the next layout (SUPER + L) or the previous one
# (SUPER + ALT + L), in the order the menu lists them: Float -> Master ->
# Scroll -> Stage -> Tile -> Float. layout-set.sh does the change, so it goes
# the same way as picking it in the menu.
set -euo pipefail

order=(float master scroll stage tile)

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
current=$(bash "$here/layout-current.sh")

index=-1
for i in "${!order[@]}"; do
  [[ ${order[$i]} == "$current" ]] && index=$i
done

case "${1:-next}" in
  next) step=1 ;;
  back) step=-1 ;;
  *)
    echo "Usage: layout-cycle.sh [next|back]" >&2
    exit 1
    ;;
esac

# A layout outside the list starts the cycle from its first (or last) one.
if (( index < 0 )); then
  (( step > 0 )) && index=-1 || index=${#order[@]}
fi
next=$(( (index + step + ${#order[@]}) % ${#order[@]} ))

exec bash "$here/layout-set.sh" "${order[$next]}"
