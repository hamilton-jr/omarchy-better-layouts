-- After a workspace layout change the cursor jumps to the middle of the screen
-- and stays hidden until the mouse moves, so it comes back from the centre.
--
-- _G.better_layouts.cursor() is called by every layout change: the menu and the
-- layout cycle (scripts/layout-set.sh) and the quiet toggle
-- (scripts/quiet-toggle). The window buttons' maximize, moving a window to
-- its layout's main spot (focus.lua), calls it with that spot's centre, so
-- the cursor waits hidden over the window it brought there. Moving the
-- cursor does not change focus.
--
-- Hyprland has no mouse-motion event for Lua, so while the cursor is hidden a
-- short timer compares its position with the centre; it stops once it shows.
--
-- A layout change saves the layout in a file Hyprland watches, and the config
-- reload that follows resets cursor.invisible and drops this Lua state. The
-- marker file lets the new state hide it again if the mouse has not moved.

local MARKER = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-cursor"
local POLL_MS = 50

local timer

local function stop_watching()
  if timer then
    timer:set_enabled(false)
    timer = nil
  end
end

local function at(p, x, y)
  return p and math.abs(p.x - x) <= 1 and math.abs(p.y - y) <= 1
end

local function show()
  stop_watching()
  os.remove(MARKER)
  hl.config({ cursor = { invisible = false } })
end

local function hide_until_moved(x, y)
  hl.config({ cursor = { invisible = true } })
  stop_watching()
  timer = hl.timer(function()
    if not at(hl.get_cursor_pos(), x, y) then
      show()
    end
  end, { timeout = POLL_MS, type = "repeat" })
end

_G.better_layouts = _G.better_layouts or {}
-- At point ({ x, y }, layout coordinates), or the active monitor's middle.
function _G.better_layouts.cursor(point)
  local x, y
  if point and point.x and point.y then
    x, y = math.floor(point.x), math.floor(point.y)
  else
    local m = hl.get_active_monitor()
    if not m or not m.width then
      return
    end
    local width, height = m.width / m.scale, m.height / m.scale
    if (m.transform or 0) % 2 == 1 then
      width, height = height, width
    end
    x, y = math.floor((m.x or 0) + width / 2), math.floor((m.y or 0) + height / 2)
  end

  hl.dispatch(hl.dsp.cursor.move({ x = x, y = y }))
  local file = io.open(MARKER, "w")
  if file then
    file:write(x, " ", y, "\n")
    file:close()
  end
  hide_until_moved(x, y)
end

-- Loaded again by a reload while the cursor was hidden.
do
  local file = io.open(MARKER, "r")
  if file then
    local x, y = file:read("n", "n")
    file:close()
    if x and y and at(hl.get_cursor_pos(), x, y) then
      hide_until_moved(x, y)
    else
      os.remove(MARKER)
    end
  end
end
