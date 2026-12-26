-- Scroll: a window alone on the workspace sits on the main spot, at the right,
-- instead of across the whole screen: Master's lone window (which keeps to the
-- left) in a mirror, as wide as that one. From the second window on, Scroll is
-- itself again.
--
-- Hyprland's scrolling layout always centres a lone column, and with
-- scrolling:fullscreen_on_one_column (Omarchy's default) widens it to the
-- whole screen. So the plugin leaves that alone and narrows the workspace
-- instead: a workspace rule gives it a wide outer gap on the left, and the
-- lone window fills what's left.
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

local function gaps(name, fallback)
  local g = config(name, nil)
  if type(g) == "table" then
    return { top = g.top or 0, right = g.right or 0, bottom = g.bottom or 0, left = g.left or 0 }
  end
  local n = tonumber(g) or fallback
  return { top = n, right = n, bottom = n, left = n }
end

local function gaps_out()
  return gaps("general.gaps_out", 10)
end

local function gaps_in()
  return gaps("general.gaps_in", 5)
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

-- The gaps that make a lone column the mirror of Master's lone window: from
-- the right edge, as wide as Master's master (master:mfact). Scroll keeps
-- gaps_in on both sides of a column, Master only where another window goes,
-- so the right gap is that much narrower.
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
  local share = tonumber(config("master.mfact", 0.55)) or 0.55
  if share <= 0 or share >= 1 then
    return nil
  end
  local inner = gaps_in()
  return {
    top = g.top,
    bottom = g.bottom,
    left = math.floor(g.left + area * (1 - share) + 0.5),
    right = math.max(0, g.right - inner.right),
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
    pcall(M.look_at_widths)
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

-- A loose window is about to be tiled (float.lua), or a minimized one to come
-- back (places.lua), the same: alone there, the gap first; next to one that
-- was alone, the gap away first.
function M.before_tile(ws)
  if not ws or ws.special or ws.tiled_layout ~= "scrolling" then
    return
  end
  local settings = _G.better_layouts and _G.better_layouts.settings
  local alone = tiled_count(ws) == 0 and not (settings and settings.alone_on_main_spot == false)
  local key = selector(ws)
  local gaps = alone and lone_gaps(ws)
  if gaps then
    set_gaps(ws, gaps)
    narrowed[key] = true
    save()
  elseif not alone and narrowed[key] then
    set_gaps(ws, gaps_out())
    narrowed[key] = nil
    save()
  end
end

for _, name in ipairs({
  "window.open", "window.close", "window.destroy", "window.move_to_workspace",
  "window.update_state", "window.minimize", "workspace.active",
}) do
  hl.on(name, refresh_soon)
end

-- The width of a column set by hand (SUPER + right drag, the resize keys), as
-- a share of the workspace; nil at the width columns open with.
local function hand_set(share)
  local usual = tonumber(config("scrolling.column_width", 0.5)) or 0.5
  if share and share > 0.02 and math.abs(share - usual) > 0.003 then
    return share
  end
end

local function column_width(window)
  local column = type(window.layout) == "table" and window.layout.column
  return hand_set(type(column) == "table" and tonumber(column.width) or nil)
end

-- address -> its column's width, when set by hand, as of the last look (each
-- time a window comes or goes).
local known = {}

function M.look_at_widths()
  local widths = {}
  for _, w in ipairs(hl.get_windows()) do
    if not w.floating and w.workspace and not w.workspace.special then
      widths[w.address] = column_width(w)
    end
  end
  known = widths
end

-- For a window just gone from its column (places.lua): from the size it had.
-- Alone, that is the lone window's size, and the last look tells.
function M.width_of(ws, address, size, alone)
  if alone then
    return known[address]
  end
  local m = ws.monitor
  if not m or not m.width then
    return nil
  end
  local g, inner, r = gaps_out(), gaps_in(), m.reserved or {}
  local width = ((m.transform or 0) % 2 == 1 and m.height or m.width) / (m.scale and m.scale > 0 and m.scale or 1)
  local area = width - (r.left or 0) - (r.right or 0) - g.left - g.right
  return area > 0 and hand_set((size + inner.left + inner.right + 2 * (tonumber(config("general.border_size", 2)) or 2)) / area) or nil
end

local function focus(address)
  _G.better_layouts.minimized.focus_in_place(address)
end

-- Hyprland resizes the focused column only: its way to resize another one
-- goes wrong when that one is past the edge of the screen.
function M.set_width(address, share)
  focus(address)
  _G.better_layouts.minimized.in_place(hl.dsp.layout(string.format("colresize %.4f", share)))
end

-- A window let loose keeps its column's width in mind, for when it is tiled
-- again (float.lua). Kept in a file too, as that may reload the config.
local loose_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-scroll-loose"
local loose = {}

local function save_loose()
  local file = io.open(loose_file, "w")
  if file then
    for address, share in pairs(loose) do
      file:write(address, " ", string.format("%.4f", share), "\n")
    end
    file:close()
  end
end

do
  local file = io.open(loose_file, "r")
  if file then
    for line in file:lines() do
      local address, share = line:match("^(%S+) (%S+)$")
      loose[address or ""] = tonumber(share)
    end
    file:close()
  end
end

function M.note_loose(window)
  local ws = window.workspace
  local share = ws and not ws.special and ws.tiled_layout == "scrolling" and column_width(window) or nil
  if loose[window.address] ~= share then
    loose[window.address] = share
    save_loose()
  end
end

function M.tiled_again(address)
  local share = loose[address]
  if not share then
    return
  end
  loose[address] = nil
  save_loose()
  local shown, active = hl.get_active_workspace(), hl.get_active_window()
  for _, w in ipairs(hl.get_windows()) do
    if w.address == address and not w.floating and w.workspace and shown and w.workspace.id == shown.id
      and shown.tiled_layout == "scrolling" then
      M.set_width(address, share)
      if active and active.address ~= address then
        focus(active.address)
      end
    end
  end
end

hl.on("window.destroy", function(window)
  if window and loose[window.address] then
    loose[window.address] = nil
    save_loose()
  end
end)

-- A config reload (each layout change makes one, on any workspace) drops the
-- workspaces' layouts for a moment: the windows go through Tile, and Scroll
-- takes them back in another order, all at the usual width. The order, the
-- widths set by hand and where the row was on screen are noted as the old
-- config goes, and put back while the new one loads, so nothing is seen
-- moving. A workspace out of view gets its widths once it is in view, as only
-- the focused column can be resized. Windows that shared a column come back in
-- columns of their own, side by side, as without this.
--
-- One line a workspace: its id, x=<left end of the row>, and the windows from
-- left to right, each with its width when set by hand (<address>:<width>).
local order_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-scroll-order"

-- workspace id -> { x, addresses, widths }, for once it is in view
local pending_widths = {}

local function in_order(id)
  local list = {}
  for _, w in ipairs(hl.get_workspace_windows(id)) do
    if w.mapped and not w.floating and w.at then
      list[#list + 1] = {
        address = w.address, x = w.at.x, y = w.at.y, width = column_width(w), last_used = w.focus_history_id or 0,
      }
    end
  end
  table.sort(list, function(a, b)
    if a.x ~= b.x then
      return a.x < b.x
    end
    return a.y < b.y
  end)
  local addresses = {}
  for i, w in ipairs(list) do
    addresses[i] = w.address
  end
  return addresses, list
end

hl.on("config.unload", function()
  local all = hl.get_workspaces()
  if #all == 0 then
    return -- Hyprland only checking the config
  end
  local lines = {}
  for _, ws in ipairs(all) do
    if not ws.special and ws.id and ws.id > 0 and ws.tiled_layout == "scrolling" then
      local id = tostring(ws.id)
      local waiting = pending_widths[id]
      local _, list = in_order(id)
      local parts, shared, any = {}, false, #list > 1
      for i, w in ipairs(list) do
        local width = w.width or waiting and waiting.widths[w.address]
        parts[i] = w.address .. (width and string.format(":%.4f", width) or "")
        shared = shared or i > 1 and list[i - 1].x == w.x
        any = any or width ~= nil
      end
      if any then
        local x = waiting and waiting.x or not waiting and list[1].x or nil
        lines[#lines + 1] = id .. (x and not shared and #list > 1 and " x=" .. x or "") .. " " .. table.concat(parts, " ")
      end
    end
  end
  local file = io.open(order_file, "w")
  if file then
    file:write(table.concat(lines, "\n"), "\n")
    file:close()
  end
end)

local function find_workspace(id)
  for _, ws in ipairs(hl.get_workspaces()) do
    if not ws.special and tostring(ws.id) == id then
      return ws
    end
  end
end

-- The noted widths, on the workspace in view, and the row where it was. The
-- windows are gone through from the one used longest ago to the last, so the
-- order they were used in stays.
local function put_widths(id, noted)
  local addresses, list = in_order(id)
  local by_use, needed, same = {}, false, #addresses == #noted.addresses
  for i, w in ipairs(list) do
    by_use[i] = w
    needed = needed or not w.width and noted.widths[w.address] ~= nil
    same = same and noted.addresses[i] == w.address
  end
  local active = hl.get_active_window()
  if needed then
    table.sort(by_use, function(a, b)
      return a.last_used > b.last_used
    end)
    local started = false
    for _, w in ipairs(by_use) do
      local width = not w.width and noted.widths[w.address]
      started = started or width
      if width then
        M.set_width(w.address, width)
      elseif started then
        focus(w.address)
      end
    end
  end
  if same and noted.x and #list > 1 then
    addresses, list = in_order(id)
    local by = math.floor(noted.x - list[1].x + 0.5)
    if math.abs(by) > 1 then
      _G.better_layouts.minimized.in_place(hl.dsp.layout(string.format("move %+d", by)))
      needed = true
    end
  end
  if needed and active then
    focus(active.address)
  end
end

-- True once done: Scroll is on there, or has been given up on.
local function put_back(id, noted)
  local ws = find_workspace(id)
  if not ws then
    return true
  end
  if ws.tiled_layout ~= "scrolling" then
    return false
  end
  local now, here, wanted = in_order(id), {}, {}
  for _, address in ipairs(now) do
    here[address] = true
  end
  for _, address in ipairs(noted.addresses) do
    if here[address] then
      wanted[#wanted + 1] = address
      here[address] = nil
    end
  end
  for _, address in ipairs(now) do
    if here[address] then
      wanted[#wanted + 1] = address
    end
  end
  local moved = false
  for i, address in ipairs(wanted) do
    for k = i + 1, now[i] ~= address and #now or 0 do
      if now[k] == address then
        _G.better_layouts.minimized.in_place(hl.dsp.window.swap({ window = "address:" .. address, target = "address:" .. now[i] }))
        now[i], now[k] = now[k], now[i]
        moved = true
        break
      end
    end
  end
  -- The focused column may be out of view now.
  local active = moved and hl.get_active_window()
  if active and not active.floating and active.workspace and tostring(active.workspace.id) == id then
    focus(active.address)
  end
  local shown = hl.get_active_workspace()
  if shown and tostring(shown.id) == id then
    put_widths(id, noted)
  elseif next(noted.widths) then
    pending_widths[id] = noted
  end
  return true
end

hl.on("workspace.active", function()
  local ws = hl.get_active_workspace()
  local id = ws and not ws.special and tostring(ws.id)
  local noted = id and pending_widths[id]
  if not noted then
    return
  end
  pending_widths[id] = nil
  if ws.tiled_layout == "scrolling" then
    -- In place at once, or the columns would be seen widening.
    local still = in_order(id)
    local function animate(value)
      for _, address in ipairs(still) do
        hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = value, window = "address:" .. address }))
      end
    end
    animate("1")
    hl.timer(function()
      local there = {}
      for _, w in ipairs(hl.get_windows()) do
        there[w.address] = true
      end
      for i = #still, 1, -1 do
        if not there[still[i]] then
          table.remove(still, i)
        end
      end
      animate("unset")
    end, { type = "oneshot", timeout = 60 })
    local ok, err = pcall(put_widths, id, noted)
    if not ok then
      print("better-layouts scroll: " .. tostring(err))
    end
  end
end)

-- Called at the very end of the plugin's load (better-layouts.lua).
function M.loaded()
  local ok, all = pcall(hl.get_workspaces)
  if not ok or #all == 0 then
    return -- Hyprland only checking the config, or just starting
  end
  local file = io.open(order_file, "r")
  local noted = {}
  for line in file and file:lines() or function() end do
    local id, rest = line:match("^(%d+) (.+)$")
    if id then
      local item = { addresses = {}, widths = {} }
      for part in rest:gmatch("%S+") do
        local x = part:match("^x=(%-?%d+)")
        local address, width = part:match("^(%w+):?([%d%.]*)$")
        if x then
          item.x = tonumber(x)
        elseif address then
          item.addresses[#item.addresses + 1] = address
          item.widths[address] = tonumber(width)
        end
      end
      noted[id] = item
    end
  end
  if file then
    file:close()
    os.remove(order_file)
  end
  local tries = 0
  local function try()
    tries = tries + 1
    for id, item in pairs(noted) do
      local fine, done = pcall(put_back, id, item)
      if not fine then
        print("better-layouts scroll: " .. tostring(done))
      end
      if not fine or done then
        noted[id] = nil
      end
    end
    if next(noted) and tries < 20 then
      hl.timer(try, { timeout = 25, type = "oneshot" })
    end
  end
  if next(noted) then
    try()
  end
end

-- After a config reload the rules are gone. The narrowed workspaces get theirs
-- back right here, still inside the reload: a moment later would be a frame
-- too late, and the lone window would be seen growing and shrinking back. The
-- layouts may not be on again yet, so what was noted is trusted; the look a
-- moment later settles the rest.
do
  local ok, list = pcall(hl.get_workspaces)
  for _, ws in ipairs(ok and list or {}) do
    if not ws.special and narrowed[selector(ws)] then
      local fine, gaps = pcall(lone_gaps, ws)
      if fine and gaps then
        set_gaps(ws, gaps)
      end
    end
  end
end
refresh_soon()

return M
