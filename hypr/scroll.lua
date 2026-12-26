-- Scroll: a window alone on the workspace sits on the main spot, the right
-- column, at a column's width, instead of across the whole screen: Master
-- turned round (Master's lone window keeps to the left). From the second
-- window on, Scroll is itself again.
--
-- Hyprland's scrolling layout always centres a lone column, and with
-- scrolling:fullscreen_on_one_column (Omarchy's default) widens it to the
-- whole screen. So the plugin leaves that alone and narrows the workspace
-- instead: a workspace rule gives it a wide outer gap on the left, and the
-- lone window fills what's left, exactly where the right column of two sits.
-- With a second tiled window (or none, or another layout) the gaps go back to
-- general:gaps_out. Floating windows don't count.
--
-- Follows "alone_on_main_spot" in the settings file, as Stage and Master do.
-- Window events and workspace changes look again; layout-set.sh calls
-- release() before a layout change (so the next layout never sees the gap)
-- and refresh() after it.

local M = {}

-- workspace selector -> true while it has the wide left gap. Kept in a file
-- too: a config reload starts a fresh Lua state, and a rule set before it
-- may still be in effect, to be put back if it no longer fits.
local narrowed = {}
local narrowed_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-scroll-narrowed"

do
  local file = io.open(narrowed_file, "r")
  if file then
    for line in file:lines() do
      if line ~= "" then
        narrowed[line] = true
      end
    end
    file:close()
  end
end

local function save()
  local file = io.open(narrowed_file, "w")
  if file then
    for key in pairs(narrowed) do
      file:write(key, "\n")
    end
    file:close()
  end
end

local function selector(ws)
  return ws.id and ws.id > 0 and tostring(ws.id) or ("name:" .. ws.name)
end

local function config(name, fallback)
  local ok, value = pcall(hl.get_config, name)
  if ok and value ~= nil then
    return value
  end
  return fallback
end

local function gaps_out()
  local g = config("general.gaps_out", nil)
  if type(g) == "table" then
    return { top = g.top or 0, right = g.right or 0, bottom = g.bottom or 0, left = g.left or 0 }
  end
  local n = tonumber(g) or 10
  return { top = n, right = n, bottom = n, left = n }
end

local function tiled_count(ws)
  local n = 0
  for _, w in ipairs(hl.get_workspace_windows(selector(ws))) do
    if w.mapped and not w.floating then
      n = n + 1
    end
  end
  return n
end

-- Omarchy's Float floats every window but keeps the tiled layout it came
-- from: no tiled window, so it never counts as alone.
local function wants_gap(ws)
  if not ws or ws.special or ws.tiled_layout ~= "scrolling" then
    return false
  end
  local settings = _G.better_layouts and _G.better_layouts.settings
  if settings and settings.alone_on_main_spot == false then
    return false
  end
  return tiled_count(ws) == 1
end

-- A tiled window is closing: will one tiled window be left?
local function wants_gap_after_close(ws)
  if not ws or ws.special or ws.tiled_layout ~= "scrolling" then
    return false
  end
  local settings = _G.better_layouts and _G.better_layouts.settings
  if settings and settings.alone_on_main_spot == false then
    return false
  end
  return tiled_count(ws) == 2
end

-- The gaps that put a lone column where the right one of two sits: two
-- columns of scrolling:column_width are centred in the work area, so the
-- right one starts at its middle less half the spare room.
local function lone_gaps(ws)
  local g = gaps_out()
  local m = ws.monitor
  if not m then
    return nil
  end
  local scale = m.scale and m.scale > 0 and m.scale or 1
  local r = m.reserved or {}
  local width = m.width / scale
  if m.transform and m.transform % 2 == 1 then
    width = m.height / scale
  end
  local area = width - (r.left or 0) - (r.right or 0) - g.left - g.right
  local share = tonumber(config("scrolling.column_width", 0.5)) or 0.5
  if share <= 0 or share >= 1 then
    return nil
  end
  local column = area * share
  local spare = math.max(0, (area - 2 * column) / 2)
  return {
    top = g.top,
    bottom = g.bottom,
    left = math.floor(g.left + area - column - spare + 0.5),
    right = math.floor(g.right + spare + 0.5),
  }
end

local function set_gaps(ws, gaps)
  hl.workspace_rule({ workspace = selector(ws), gaps_out = gaps })
end

-- Returns true when it changed what's saved.
local function update(ws)
  if not ws or ws.special then
    return false
  end
  local key = selector(ws)
  if wants_gap(ws) then
    local gaps = lone_gaps(ws)
    if gaps then
      set_gaps(ws, gaps)
      local changed = not narrowed[key]
      narrowed[key] = true
      return changed
    end
  end
  if narrowed[key] then
    set_gaps(ws, gaps_out())
    narrowed[key] = nil
    return true
  end
  return false
end

-- Look again on every workspace with windows, and the ones narrowed before.
-- Special workspaces are skipped: they have no id, and one is there as long as
-- a window is minimized (hypr/minimized.lua).
function M.refresh()
  local seen, changed = {}, false
  local ok, list = pcall(hl.get_workspaces)
  for _, ws in ipairs(ok and list or {}) do
    if not ws.special then
      seen[selector(ws)] = true
      changed = update(ws) or changed
    end
  end
  -- A workspace gone empty and removed: its rule waits for it, put back.
  for key in pairs(narrowed) do
    if not seen[key] then
      hl.workspace_rule({ workspace = key, gaps_out = gaps_out() })
      narrowed[key] = nil
      changed = true
    end
  end
  if changed then
    save()
  end
end

-- Before a layout change on the focused workspace: back to the usual gaps.
function M.release()
  local ws = hl.get_active_workspace()
  if ws and narrowed[selector(ws)] then
    set_gaps(ws, gaps_out())
    narrowed[selector(ws)] = nil
    save()
  end
end

-- Window events land before Hyprland has counted the window in or out;
-- look a moment later, once per burst.
local pending = false
local function refresh_soon()
  if pending then
    return
  end
  pending = true
  hl.timer(function()
    pending = false
    local ok, err = pcall(M.refresh)
    if not ok then
      print("better-layouts scroll: " .. tostring(err))
    end
  end, { timeout = M.delay or 1, type = "oneshot" })
end

-- Ahead of Hyprland's own layout, so the windows don't flash: a tiled window
-- about to open on a narrowed workspace takes the gap away at once, and a
-- window about to close that leaves one tiled window puts it in. The look a
-- moment later settles anything these guess wrong (a window that turns out
-- to float, say).
hl.on("window.open_early", function(window)
  local ws = window and window.workspace
  if ws and not ws.special and narrowed[selector(ws)] and not window.floating then
    set_gaps(ws, gaps_out())
    narrowed[selector(ws)] = nil
    save()
  end
end)

hl.on("window.close", function(window)
  local ws = window and window.workspace
  if not ws or window.floating or not wants_gap_after_close(ws) then
    return
  end
  local gaps = lone_gaps(ws)
  if gaps then
    set_gaps(ws, gaps)
    narrowed[selector(ws)] = true
    save()
  end
end)

for _, name in ipairs({
  "window.open", "window.close", "window.destroy", "window.move_to_workspace",
  "window.update_state", "window.minimize", "workspace.active",
}) do
  hl.on(name, refresh_soon)
end

-- After a config reload the rules are gone: set them again.
refresh_soon()

return M
