-- The place a tiled window had when it was minimized, so that it comes back
-- there: a click in the bar button's list (minimized.lua, put_back) and all of
-- them at once (other-windows.lua, restore).
--
--   Master  its place in the order, the master's too, and its height
--           next to the others of the stack
--   Scroll  its place in the row, at its width, and where it was on screen,
--           when the row is the same again
--   Stage   its slot (stage.lua keeps the slots), a thumbnail without the focus
--   Tile    the part of the split it had, at its size, when its other half is
--           still there and is one window, two, or all the others; else the
--           part of the screen it was over
--
-- Windows that came or went meanwhile are stepped over: it goes next to the
-- nearest one it was next to. With another layout on the workspace since, or
-- no place noted, it comes back where the layout puts it.
--
-- Hyprland's event for a window that moves away still has every window where
-- it was before; a moment later the others have taken up the room. Kept in a
-- file too, as a config reload starts a fresh Lua state.

local M = {}

local DOCK = "special:minimized"
local MINIMIZED_FROM = "^omarchy%-minimized%-from%-(%d+)%*?$"
local SETTLE = 20 -- ms for Hyprland to lay out again

-- address -> { ws, layout, seq, x, y, w, h, order, grown, box, slot }
local places, seq = {}, 0
local file_name = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-places.lua"

local function write(value)
  if type(value) ~= "table" then
    return type(value) == "string" and string.format("%q", value) or tostring(value)
  end
  local parts = {}
  for k, v in pairs(value) do
    parts[#parts + 1] = "[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "]=" .. write(v)
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

local function save()
  local file = io.open(file_name, "w")
  if file then
    file:write("return ", write(places), "\n")
    file:close()
  end
end

do
  local chunk = loadfile(file_name, "t", {})
  local ok, saved = pcall(chunk or function() end)
  if ok and type(saved) == "table" then
    places = saved
    for _, place in pairs(places) do
      seq = math.max(seq, place.seq or 0)
    end
  end
end

local function find(address)
  for _, w in ipairs(hl.get_windows()) do
    if w.address == address then
      return w
    end
  end
end

local function find_workspace(id)
  for _, ws in ipairs(hl.get_workspaces()) do
    if not ws.special and tostring(ws.id) == id then
      return ws
    end
  end
end

function M.origin(window)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    local id = tag:match(MINIMIZED_FROM)
    if id then
      return id
    end
  end
end

-- The tiled windows of a workspace, left to right and top to bottom.
local function tiled(id, except)
  local list = {}
  for _, w in ipairs(hl.get_workspace_windows(id)) do
    if w.address ~= except and w.mapped and not w.floating and w.at and w.size then
      list[#list + 1] = { address = w.address, x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }
    end
  end
  table.sort(list, function(a, b)
    if a.x ~= b.x then
      return a.x < b.x
    end
    return a.y < b.y
  end)
  return list
end

local function bounds(list)
  local x1, y1, x2, y2
  for _, r in ipairs(list) do
    x1, y1 = math.min(x1 or r.x, r.x), math.min(y1 or r.y, r.y)
    x2, y2 = math.max(x2 or r.x + r.w, r.x + r.w), math.max(y2 or r.y + r.h, r.y + r.h)
  end
  return x1 and { x = x1, y = y1, w = x2 - x1, h = y2 - y1 }
end

hl.on("window.move_to_workspace", function(window)
  local name = window and window.workspace and window.workspace.name
  if name ~= DOCK then
    if name and places[window.address] and not name:match("^special:") then
      places[window.address] = nil
      save()
    end
    return
  end
  -- Noted already: moved here from the plugin's own special workspace.
  if window.floating or places[window.address] or not window.at then
    return
  end
  local id = M.origin(window)
  local ws = id and find_workspace(id)
  if not ws then
    return
  end
  seq = seq + 1
  local place = {
    ws = id, layout = ws.tiled_layout, seq = seq,
    x = window.at.x, y = window.at.y, w = window.size.x, h = window.size.y,
    order = {},
  }
  local before = tiled(id, window.address)
  local all = { { address = window.address, x = place.x, y = place.y, w = place.w, h = place.h } }
  for _, r in ipairs(before) do
    all[#all + 1] = r
  end
  table.sort(all, function(a, b)
    if a.x ~= b.x then
      return a.x < b.x
    end
    return a.y < b.y
  end)
  for i, r in ipairs(all) do
    place.order[i] = r.address
  end
  -- Master: whether it was the main window. Hyprland tells of the move before
  -- it takes the window out, so an empty main spot was so already.
  if place.layout == "master" then
    local master = _G.better_layouts.master
    place.stack = master.stack_with(window, id)
    place.main = master.was_main(window.address)
    if place.main == nil then
      place.main = not master.empty(ws) and place.order[1] == window.address
    end
  end
  -- Scroll: its column's width, when set by hand.
  if place.layout == "scrolling" then
    place.share = _G.better_layouts.scroll.width_of(ws, window.address, place.w, #before == 0)
  end
  places[window.address] = place
  local address, stable_id = window.address, window.stable_id
  hl.timer(function()
    if places[address] ~= place then
      return
    end
    -- Tile: those that grew into its room are its other half in the split.
    if place.layout == "dwindle" then
      local now = {}
      for _, r in ipairs(tiled(id)) do
        now[r.address] = r
      end
      local grown, rects = {}, { place }
      for _, r in ipairs(before) do
        local n = now[r.address]
        if n and (n.x ~= r.x or n.y ~= r.y or n.w ~= r.w or n.h ~= r.h) then
          grown[#grown + 1] = r.address
          rects[#rects + 1] = r
        end
      end
      place.grown, place.box = grown, bounds(rects)
    end
    if place.layout == "lua:stage" and _G.omarchy_stage and _G.omarchy_stage.slot_left then
      place.slot = _G.omarchy_stage.slot_left(stable_id)
    end
    save()
  end, { type = "oneshot", timeout = SETTLE })
end)

hl.on("window.destroy", function(window)
  if window and places[window.address] then
    places[window.address] = nil
    save()
  end
end)

local function in_place(dispatcher)
  _G.better_layouts.minimized.in_place(dispatcher)
end

local function focus(address)
  _G.better_layouts.minimized.focus_in_place(address)
end

local function layout(message)
  in_place(hl.dsp.layout(message))
end

-- Where the window goes in a list it isn't in: right after the nearest one
-- that was before it, else right before the nearest that was after it.
-- `index` gives a window's position in the list, or nil.
local function position(place, address, index, count)
  local at
  for i, other in ipairs(place.order) do
    if other == address then
      at = i
    end
  end
  for i = (at or 1) - 1, 1, -1 do
    local k = index(place.order[i])
    if k then
      return k + 1
    end
  end
  for i = (at or 0) + 1, #place.order do
    local k = index(place.order[i])
    if k then
      return k
    end
  end
  return count + 1
end

local settle = {}

-- `before` is the order without it. Coming in, it took the main spot: from the
-- window there, sent to the end of the stack, or empty (master.filled). The
-- main window keeps it, sending the one there to the stack; any other goes
-- back to its place in the stack, and the spot is as it was, also empty.
settle["master"] = function(address, place, before, _, _, heights)
  local master = _G.better_layouts.master
  local stack = {}
  for _, r in ipairs(before) do
    stack[#stack + 1] = r.address
  end
  local main
  if not master.filled(address) then
    main = table.remove(stack, 1)
  end
  local joins, known = address, {}
  for _, a in ipairs(place.order) do
    known[a] = true
  end
  local was_main = place.main
  if was_main == nil then
    was_main = place.order[1] == address
  end
  if was_main then
    main, joins = address, main
  elseif not main then
    master.leave(address)
  end
  if joins and not known[joins] then
    stack[#stack + 1] = joins -- opened since
  elseif joins then
    table.insert(stack, position(place, joins, function(other)
      for k, a in ipairs(stack) do
        if a == other then
          return k
        end
      end
    end, #stack), joins)
  end
  local now, others = {}, { main }
  for _, r in ipairs(tiled(place.ws)) do
    now[#now + 1] = r.address
  end
  for _, a in ipairs(stack) do
    others[#others + 1] = a
  end
  for i, wanted in ipairs(others) do
    if now[i] ~= wanted then
      for k = i + 1, #now do
        if now[k] == wanted then
          in_place(hl.dsp.window.swap({ window = "address:" .. now[k], target = "address:" .. now[i] }))
          now[i], now[k] = now[k], now[i]
          break
        end
      end
    end
  end
  master.settle_heights(place.ws, heights, address, place.stack)
end

-- The row back where it was on screen, with the same windows in it as then.
-- With others, or out of view there, it stays where Hyprland shows it. As the
-- last one of several that came back it may be out of view: the focus goes to
-- another one then (other-windows.lua).
local function same_view(address, place, several)
  local now, mine = {}, nil
  for _, r in ipairs(tiled(place.ws)) do
    now[r.address] = true
    if r.address == address then
      mine = r
    end
  end
  for _, other in ipairs(place.order) do
    if not now[other] then
      return
    end
    now[other] = nil
  end
  local window = find(address)
  local m = window and window.monitor
  if next(now) or not mine or not m or not m.width or math.abs(mine.w - place.w) > 2 then
    return
  end
  local width = ((m.transform or 0) % 2 == 1 and m.height or m.width) / (m.scale and m.scale > 0 and m.scale or 1)
  local left = m.x or 0
  local by = math.floor(place.x - mine.x + 0.5)
  local in_view = place.x >= left and place.x + place.w <= left + width
  if math.abs(by) < 2 or not in_view and not several then
    return
  end
  layout(string.format("move %+d", by))
  if in_view then
    focus(address) -- "move" may focus another
  end
end

settle["scrolling"] = function(address, place, _, _, several)
  local columns, column_of, mine, x = 0, {}, nil, nil
  for _, r in ipairs(tiled(place.ws)) do
    if r.x ~= x then
      columns, x = columns + 1, r.x
    end
    if r.address == address then
      mine = columns
    end
    column_of[r.address] = columns
  end
  if not mine then
    return
  end
  local function index(other)
    local k = other ~= address and column_of[other]
    return k and (k > mine and k - 1 or k)
  end
  local wanted = position(place, address, index, columns - 1)
  focus(address)
  for _ = 1, math.abs(wanted - mine) do
    layout(wanted > mine and "swapcol r" or "swapcol l")
  end
  if place.share then
    _G.better_layouts.scroll.set_width(address, place.share)
  end
  same_view(address, place, several)
end

-- How one part of a split lies to the other: above or beside, first or
-- second, and its share of the room.
local function relation(mine, other)
  local box = bounds({ mine, other })
  local stacked = mine.y >= other.y + other.h or other.y >= mine.y + mine.h
  return {
    stacked = stacked,
    first = stacked and mine.y < other.y or not stacked and mine.x < other.x,
    share = stacked and mine.h / box.h or not stacked and mine.w / box.w,
  }
end

-- Before the move: the window to split (Tile splits the focused one), and how
-- to go on from there, by what is left of its other half in the split:
--   "one"    one window: split that one
--   "pair"   two windows that share a split: split one, trade places with the
--            other, and the two are together again
--   "root"   all the others: split a window that has one side of the
--            workspace to itself, then movetoroot trades places with the rest
--   "near"   none of these: split the window nearest to where it was
local function tile_plan(address, place)
  local now = tiled(place.ws, address)
  local grown, present = {}, {}
  for _, a in ipairs(place.grown or {}) do
    grown[a] = true
  end
  for _, r in ipairs(now) do
    if grown[r.address] then
      present[#present + 1] = r
    end
  end
  local cx, cy = place.x + place.w / 2, place.y + place.h / 2
  local function away(r)
    return math.max(r.x - cx, 0, cx - r.x - r.w) + math.max(r.y - cy, 0, cy - r.y - r.h)
  end
  local plan = { how = "near", away = away }
  for _, r in ipairs(now) do
    if not plan.target or away(r) < away(plan.target) then
      plan.target = r
    end
  end
  if not place.box or #present == 0 then
    return plan
  end
  if #present == 1 then
    plan.how, plan.target = "one", present[1]
  elseif #present == 2 and #now >= 2 then
    local a, b = present[1], present[2]
    -- The same width one above the other, or the same height side by side.
    if (a.x == b.x and a.w == b.w) or (a.y == b.y and a.h == b.h) then
      plan.how, plan.target, plan.rest = "pair", a, { b }
      plan.inner = relation(a, b)
    end
  elseif #present == #now then
    for _, r in ipairs(now) do
      local rest = {}
      for _, other in ipairs(now) do
        if other ~= r then
          rest[#rest + 1] = other
        end
      end
      local o = bounds(rest)
      if r.x + r.w <= o.x or o.x + o.w <= r.x or r.y + r.h <= o.y or o.y + o.h <= r.y then
        plan.how, plan.target, plan.rest = "root", r, rest
        plan.inner = relation(r, o)
        break
      end
    end
  end
  return plan
end

-- Make a window's split what `want` says; the other part is `others`.
local function arrange(id, address, others, want)
  local wanted = {}
  for _, r in ipairs(others) do
    wanted[r.address] = true
  end
  local mine
  local rects = {}
  for _, r in ipairs(tiled(id)) do
    if r.address == address then
      mine = r
    elseif wanted[r.address] then
      rects[#rects + 1] = r
    end
  end
  local other = bounds(rects)
  if not mine or not other then
    return
  end
  local is = relation(mine, other)
  focus(address)
  if is.stacked ~= want.stacked then
    layout("togglesplit")
  end
  if is.first ~= want.first then
    layout("swapsplit")
  end
  if math.abs(is.share - want.share) > 0.01 then
    layout(string.format("splitratio exact %.4f", 2 * (want.first and want.share or 1 - want.share)))
  end
end

local function later(run)
  hl.timer(function()
    local ok, err = pcall(run)
    if not ok then
      print("better-layouts places: " .. tostring(err))
    end
  end, { type = "oneshot", timeout = SETTLE })
end

settle["dwindle"] = function(address, place, _, plan)
  if not plan.target then
    return
  end
  if plan.how == "near" then
    local mine, target
    for _, r in ipairs(tiled(place.ws)) do
      if r.address == address then
        mine = r
      elseif r.address == plan.target.address then
        target = r
      end
    end
    focus(address)
    if mine and target and plan.away(target) < plan.away(mine) then
      layout("swapsplit")
    end
    return
  end
  local others = { plan.target }
  if plan.how == "pair" then
    in_place(hl.dsp.window.swap({ window = "address:" .. address, target = "address:" .. plan.rest[1].address }))
  elseif plan.how == "root" then
    focus(address)
    layout("movetoroot")
  end
  for _, r in ipairs(plan.rest or {}) do
    others[#others + 1] = r
  end
  local w = { x = place.x, y = place.y, w = place.w, h = place.h }
  local box = place.box
  local stacked = box.h - w.h > box.w - w.w
  local want = {
    stacked = stacked,
    first = stacked and w.y - box.y < 1 or not stacked and w.x - box.x < 1,
    share = stacked and w.h / box.h or not stacked and w.w / box.w,
  }
  later(function()
    arrange(place.ws, address, others, want)
    if plan.rest then
      later(function()
        arrange(place.ws, plan.target.address, plan.rest, plan.inner)
        focus(address)
      end)
    end
  end)
end

-- Bring minimized tiled windows back, the last one minimized first, so that
-- each finds the others as it left them. `done` runs once they are in place.
function M.back(windows, done)
  local list = {}
  for _, w in ipairs(windows) do
    list[#list + 1] = { address = w.address, stable_id = w.stable_id, ws = M.origin(w), place = places[w.address] }
  end
  table.sort(list, function(a, b)
    return (a.place and a.place.seq or 0) > (b.place and b.place.seq or 0)
  end)
  -- Float by itself since they were minimized: its layout again first.
  local finish = {}
  local looked, layout_again = {}, {}
  for _, item in ipairs(list) do
    if item.ws and not looked[item.ws] then
      looked[item.ws] = true
      finish[#finish + 1], layout_again[item.ws] = _G.better_layouts.auto_float.leave(item.ws)
    end
  end
  local function step(i)
    local item = list[i]
    if not item then
      if _G.omarchy_stage and _G.omarchy_stage.relayout then
        _G.omarchy_stage.relayout()
      end
      if done then
        done()
      end
      if #finish > 0 then
        -- After the focus (minimized.lua, other-windows.lua): this may reload
        -- the config, which drops every timer.
        hl.timer(function()
          for _, run in ipairs(finish) do
            run()
          end
        end, { type = "oneshot", timeout = 100 })
      end
      return
    end
    local place = item.place
    local ws = item.ws and find_workspace(item.ws)
    if not place or place.ws ~= item.ws or not ws or (layout_again[item.ws] or ws.tiled_layout) ~= place.layout then
      place = nil
    end
    local plan
    local before = place and tiled(place.ws, item.address)
    local heights = place and place.layout == "master" and _G.better_layouts.master.heights(place.ws)
    if place and place.layout == "dwindle" then
      plan = tile_plan(item.address, place)
      if plan.target then
        focus(plan.target.address)
      end
    elseif place and place.layout == "lua:stage" and place.slot and _G.omarchy_stage and _G.omarchy_stage.give_slot then
      _G.omarchy_stage.give_slot(item.stable_id, place.slot)
    end
    -- Scroll has it in the row at once, so the rest is done at once too, and
    -- the row never sets off for another place first.
    local at_once = place and place.layout == "scrolling"
    if at_once then
      _G.better_layouts.scroll.before_tile(ws)
    end
    in_place(hl.dsp.window.move({ workspace = item.ws, follow = false, window = "address:" .. item.address }))
    local function settle_it()
      if place and settle[place.layout] and find(item.address) then
        local ok, err = pcall(settle[place.layout], item.address, place, before, plan, #list > 1, heights)
        if not ok then
          print("better-layouts places: " .. tostring(err))
        end
      end
    end
    if at_once then
      settle_it()
      step(i + 1)
      return
    end
    hl.timer(function()
      settle_it()
      hl.timer(function()
        step(i + 1)
      end, { type = "oneshot", timeout = plan and 2 * SETTLE + 10 or 1 })
    end, { type = "oneshot", timeout = SETTLE })
  end
  if #finish > 0 then
    -- Once Hyprland has the layout on.
    hl.timer(function()
      step(1)
    end, { type = "oneshot", timeout = SETTLE })
  else
    step(1)
  end
end

return M
