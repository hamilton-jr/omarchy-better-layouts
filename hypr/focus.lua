-- Each layout's main window: the last column on the right in Scroll
-- (scrolling), the biggest window in Tile (dwindle): the root's half of the
-- screen. (Stage's is the middle one and Master's the master, on the left;
-- those live in stage.lua.)
--  * Changing layout into Scroll or Tile: the focused window, the one being
--    worked on, takes the main spot and keeps focus. The quiet toggle
--    (scripts/quiet-toggle), through which every change into either goes,
--    calls _G.better_layouts.promote() once the layout is on.
--  * Switching to a Scroll or Tile workspace: focus goes to its main window.
--  * The window buttons' maximize on a tiled window off the main spot
--    (_G.better_layouts.to_main, any tiled layout): the window takes the main
--    spot and the focus. In Scroll only that window goes, out of its column
--    into a column of its own at the end.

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

local function focus(w)
  hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
end

-- Tile: the main spot is the biggest window's, the left one (then the top
-- one) of two the same size. Of two windows, each holds one of the root's
-- halves already, so swapsplit makes them change sides; of more, movetoroot
-- gives the window a half of its own.
local function dwindle_to_main(ws, w)
  local b = biggest(ws)
  if not b or b.address == w.address then
    return false
  end
  focus(w)
  hl.dispatch(hl.dsp.layout(#tiled(ws) == 2 and "swapsplit" or "movetoroot"))
  return true
end

-- Scroll: alone in the last column, it is on the main spot already. Sharing a
-- column, "promote" takes it out into a new column just right of that one;
-- then swapcol moves that column right past every column that was to its
-- right. Everything is counted before the focus, which scrolls the view.
local function scrolling_to_main(ws, w)
  local mine, right, last = 0, {}, column(w)
  for _, o in ipairs(tiled(ws)) do
    if column(o) == column(w) then
      mine = mine + 1
    elseif column(o) > column(w) then
      right[column(o)] = true
      last = math.max(last, column(o))
    end
  end
  if last == column(w) and mine <= 1 then
    return false
  end
  focus(w)
  if mine > 1 then
    hl.dispatch(hl.dsp.layout("promote"))
  end
  for _ in pairs(right) do
    hl.dispatch(hl.dsp.layout("swapcol r"))
  end
  return true
end

-- Once the window is there, the cursor waits hidden (cursor.lua) over the
-- middle of its new place, so it leaves the corner the button was in and
-- comes back over the window it brought there. Hyprland gives the place
-- where a move ends at once, animations or not. Stage lays out a moment
-- later, but its middle window is centred on the monitor, so the monitor's
-- middle is the middle window's.
local function hide_cursor_over(w, ws)
  local hide = _G.better_layouts.cursor
  ws = ws or (w and w.workspace)
  if not hide or not ws then
    return
  end
  if ws.tiled_layout ~= "dwindle" and ws.tiled_layout ~= "scrolling" and ws.tiled_layout ~= "master" then
    hide()
    return
  end
  for _, o in ipairs(hl.get_windows()) do
    if o.address == w.address then
      hide({ x = o.at.x + o.size.x / 2, y = o.at.y + o.size.y / 2 })
      return
    end
  end
end

-- Also for hypr/float.lua, once a maximized window is tiled again in place.
_G.better_layouts.hide_cursor_over = hide_cursor_over

-- The window buttons' maximize on a tiled window: true when it went to its
-- layout's main spot (and took the focus), false when it was there already
-- or its layout has none, and then hypr/float.lua maximizes it as before.
-- Stage's and Master's main spots are stage.lua's.
function _G.better_layouts.to_main(w)
  local ws = w and w.workspace
  if not ws or w.floating or (w.fullscreen or 0) ~= 0 or ws.special then
    return false
  end
  local moved
  if ws.tiled_layout == "dwindle" then
    moved = dwindle_to_main(ws, w)
  elseif ws.tiled_layout == "scrolling" then
    moved = scrolling_to_main(ws, w)
  else
    local stage = _G.omarchy_stage
    moved = stage and stage.to_main and stage.to_main(w) or false
  end
  if moved then
    hide_cursor_over(w, ws)
  end
  return moved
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
