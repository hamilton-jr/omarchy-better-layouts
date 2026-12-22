-- Each layout's main window: the last column on the right in Scroll
-- (scrolling), the biggest window in Tile (dwindle): the root's half of the
-- screen. (Stage's is the middle one and Master's the master, on the left;
-- those live in stage.lua.)
--  * Changing layout into Scroll or Tile: the focused window, the one being
--    worked on, takes the main spot and keeps focus. The quiet toggle
--    (scripts/quiet-toggle), through which every change into either goes,
--    calls _G.better_layouts.promote() once the layout is on.
--  * Switching to a Scroll or Tile workspace: focus goes to its main window.

local WORKSPACE_CHANGE = 1 << 11 -- FOCUS_REASON_WORKSPACE_CHANGE

local function tiled(ws)
  local windows = {}
  for _, w in ipairs(hl.get_workspace_windows(tostring(ws.id))) do
    if w.mapped and not w.floating then
      windows[#windows + 1] = w
    end
  end
  return windows
end

local function column(w)
  return math.floor(w.at.x + 0.5)
end

local function area(w)
  return w.size.x * w.size.y
end

-- The active workspace if it runs this layout.
local function workspace_in(layout)
  local ws = hl.get_active_workspace()
  if ws and not ws.special and ws.id > 0 and ws.tiled_layout == layout then
    return ws
  end
end

-- The focused window if it is tiled on that workspace.
local function focused_on(ws)
  local f = hl.get_active_window()
  if ws and f and not f.floating and f.workspace and f.workspace.id == ws.id then
    return f
  end
end

-- swapcol moves the focused window's column one step right and keeps focus on
-- it. scrolling:wrap_swapcol sends the last column round to the start, so swap
-- exactly as many times as there are columns to its right.
local function scrolling_promote()
  local ws = workspace_in("scrolling")
  local f = focused_on(ws)
  if not f then
    return
  end

  local right = {}
  for _, w in ipairs(tiled(ws)) do
    if column(w) > column(f) then
      right[column(w)] = true
    end
  end
  for _ in pairs(right) do
    hl.dispatch(hl.dsp.layout("swapcol r"))
  end
end

-- The biggest window, on the left and then on top when two are the same size.
local function biggest(ws)
  local best
  for _, w in ipairs(tiled(ws)) do
    local a, b = area(w), best and area(best)
    if not best or a > b + 1
      or (math.abs(a - b) <= 1 and (w.at.x < best.at.x or (w.at.x == best.at.x and w.at.y < best.at.y))) then
      best = w
    end
  end
  return best
end

-- movetoroot gives the focused window the root's half of the screen and keeps
-- focus on it. Already there (or as big as any), it is left alone: Hyprland
-- refuses to move a window that is at the root already.
local function dwindle_promote()
  local ws = workspace_in("dwindle")
  local f = focused_on(ws)
  local b = ws and biggest(ws)
  if f and b and area(f) + 1 < area(b) then
    hl.dispatch(hl.dsp.layout("movetoroot"))
  end
end

_G.better_layouts = _G.better_layouts or {}
function _G.better_layouts.promote()
  scrolling_promote()
  dwindle_promote()
end

-- The last column's window; in a column of several, the one used last.
local function last_column_window(ws)
  local best
  for _, w in ipairs(tiled(ws)) do
    if not best or column(w) > column(best)
      or (column(w) == column(best) and (w.focus_history_id or 0) < (best.focus_history_id or 0)) then
      best = w
    end
  end
  return best
end

-- Hyprland restores the workspace's last focus first (a workspace change) and
-- then focuses a picked window (Alt+Tab, the dock), so act only if no focus
-- came after it.
local focus_count = 0
hl.on("window.active", function(_, reason)
  focus_count = focus_count + 1
  if type(reason) ~= "number" or reason & WORKSPACE_CHANGE == 0 then
    return
  end
  local mine = focus_count
  hl.timer(function()
    if focus_count ~= mine then
      return
    end
    local ws = workspace_in("scrolling")
    local w = ws and last_column_window(ws)
    if not ws then
      ws = workspace_in("dwindle")
      w = ws and biggest(ws)
    end
    local active = hl.get_active_window()
    if w and not (active and active.address == w.address) then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
    end
  end, { timeout = 1, type = "oneshot" })
end)
