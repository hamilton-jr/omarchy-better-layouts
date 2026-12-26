-- SUPER + T (the setting "float") and the window buttons' float button: a
-- tiled window that comes loose outside Float opens where a new window opens
-- in Float, at the same size: Omarchy's open rule in
-- default/hypr/workspace-modes.lua, min(1100, 64% of the monitor's width) by
-- min(760, 68% of its height), centred on the monitor. Float steps each new
-- window 36 px down and to the right of the last, four steps round; here the
-- window takes the first of those spots no other floating window on the
-- workspace sits at, so two loose windows never cover each other exactly and
-- the first one always lands in the middle.
--
-- Hyprland's own toggle puts a window back where it last floated, or wherever
-- the tiling left it; that is what this replaces. A floating window is tiled
-- again as before, and on a Float workspace the key does what Omarchy's does.
--
--   hyprctl dispatch '_G.better_layouts.float.toggle()'
--   hyprctl dispatch '_G.better_layouts.float.on("address:0x...")'
--   hyprctl dispatch '_G.better_layouts.float.maximize("address:0x...")'
--   (without an address: the focused window, as SUPER + ALT + F does)
--   hyprctl dispatch '_G.better_layouts.float.loosen("address:0x...")'
--   hyprctl dispatch '_G.better_layouts.float.unmaximize("address:0x...")'

local M = {}

-- Kept in step with Omarchy's workspace-modes.lua.
local OPEN_WIDTH_MAX, OPEN_WIDTH_SHARE = 1100, 0.64
local OPEN_HEIGHT_MAX, OPEN_HEIGHT_SHARE = 760, 0.68
local CASCADE_STEP = 36
local CASCADE_SLOTS = 4
local FLOAT_WORKSPACE_TAG = "omarchy-floating-workspace"
-- Windows floated here carry this tag, so scripts/layout-semi.sh can tell
-- them from dialogs and apps that float on their own: a workspace with tiled
-- windows and windows you let loose is Semi.
local FLOATED_TAG = "better-layouts-floated"

local function set_floated(selector, on)
  hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. FLOATED_TAG, window = selector }))
end

local function has_tag(window, name)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end

local function find(selector)
  if not selector then
    return hl.get_active_window()
  end
  local address = tostring(selector):gsub("^address:", "")
  for _, w in ipairs(hl.get_windows()) do
    if w.address == address then
      return w
    end
  end
  return nil
end

-- The monitor in the layout's own coordinates, as the open rule's monitor_w
-- and monitor_h see it.
local function monitor_box(monitor)
  -- Rounded: 3840 / 1.6 comes out a hair under 2400.
  local width = math.floor(monitor.width / monitor.scale + 0.5)
  local height = math.floor(monitor.height / monitor.scale + 0.5)
  if (monitor.transform or 0) % 2 == 1 then
    width, height = height, width
  end
  return { x = monitor.x or 0, y = monitor.y or 0, width = width, height = height }
end

-- The first cascade spot on the workspace no other floating window sits at.
local function free_step(window, origin)
  local taken = {}
  local id = window.workspace and window.workspace.id
  for _, w in ipairs(id and hl.get_workspace_windows(tostring(id)) or {}) do
    if w.address ~= window.address and w.floating and w.at then
      for slot = 0, CASCADE_SLOTS - 1 do
        local step = slot * CASCADE_STEP
        if math.abs(w.at.x - (origin.x + step)) <= 2 and math.abs(w.at.y - (origin.y + step)) <= 2 then
          taken[slot] = true
        end
      end
    end
  end
  for slot = 0, CASCADE_SLOTS - 1 do
    if not taken[slot] then
      return slot * CASCADE_STEP
    end
  end
  return 0
end

-- Put a floating window at Float's opening size and place, on its monitor.
local function place_open(window)
  local selector = "address:" .. window.address
  local monitor = window.monitor
  if not monitor or not monitor.width or not monitor.scale then
    return
  end
  local box = monitor_box(monitor)
  local width = math.floor(math.min(OPEN_WIDTH_MAX, box.width * OPEN_WIDTH_SHARE))
  local height = math.floor(math.min(OPEN_HEIGHT_MAX, box.height * OPEN_HEIGHT_SHARE))
  local origin = {
    x = box.x + math.floor((box.width - width) / 2),
    y = box.y + math.floor((box.height - height) / 2),
  }
  local step = free_step(window, origin)
  hl.dispatch(hl.dsp.window.resize({ x = width, y = height, relative = false, window = selector }))
  hl.dispatch(hl.dsp.window.move({ x = origin.x + step, y = origin.y + step, relative = false, window = selector }))
end

M.place = place_open

-- A floating window that isn't all on its monitor goes to Float's opening size
-- and place; one that is stays where it is.
function M.keep_on_screen(selector)
  local window = find(selector)
  local monitor = window and window.monitor
  if not monitor or not monitor.width or not monitor.scale or not window.floating
    or (window.fullscreen or 0) ~= 0 or not window.at or not window.size then
    return
  end
  local box = monitor_box(monitor)
  if window.at.x < box.x or window.at.y < box.y or window.at.x + window.size.x > box.x + box.width
    or window.at.y + window.size.y > box.y + box.height then
    place_open(window)
  end
end

-- Float a tiled window at Float's opening size and place.
local function float_open(window)
  local selector = "address:" .. window.address
  _G.better_layouts.scroll.note_loose(window)
  _G.better_layouts.master.note_loose(window)
  -- Tagged before it floats, so whoever hears of the float sees the tag.
  set_floated(selector, true)
  hl.dispatch(hl.dsp.window.float({ action = "on", window = selector }))
  place_open(window)
end

-- Float a window (the focused one, or the one given): a tiled one outside
-- Float opens at Float's spot; anything else floats the Hyprland way.
function M.on(selector)
  local window = find(selector)
  if not window or window.floating then
    return
  end
  if (window.fullscreen or 0) ~= 0 or has_tag(window, FLOAT_WORKSPACE_TAG) then
    set_floated("address:" .. window.address, true)
    hl.dispatch(hl.dsp.window.float({ action = "on", window = "address:" .. window.address }))
    return
  end
  float_open(window)
end

-- Where a floating window was when it got tiled again: the middle of its box,
-- kept by M.tile for the tile-again handler below, which puts the window
-- there in the layout.
local drop_points = {}

local function inside(w, point)
  return w.at and w.size and point.x >= w.at.x and point.x < w.at.x + w.size.x
    and point.y >= w.at.y and point.y < w.at.y + w.size.y
end

-- A workspace's tiled windows in reading order: by column, then from the top
-- (in Master, the master first, then the stack).
local function tiled_in_order(ws, except)
  local list = {}
  for _, w in ipairs(ws and hl.get_workspace_windows(tostring(ws.id)) or {}) do
    if w.address ~= except and w.mapped and not w.floating and not w.hidden and w.at then
      list[#list + 1] = w
    end
  end
  table.sort(list, function(a, b)
    if a.at.x ~= b.at.x then
      return a.at.x < b.at.x
    end
    return a.at.y < b.at.y
  end)
  return list
end

-- Tile a floating window again (SUPER + T, the window buttons' right click on
-- a floating window), noting where it floated first.
function M.tile(selector)
  local window = find(selector)
  if not window or not window.floating then
    return
  end
  local target = "address:" .. window.address
  if window.at and window.size and (window.fullscreen or 0) == 0 then
    local point = {
      x = window.at.x + window.size.x / 2,
      y = window.at.y + window.size.y / 2,
    }
    -- The tiled windows as they are, and the one under the middle: in Master
    -- the window takes that one's place in the order.
    local order, under = {}, nil
    for _, w in ipairs(tiled_in_order(window.workspace, window.address)) do
      order[#order + 1] = w.address
      if not under and inside(w, point) then
        under = w.address
      end
    end
    -- Stage: a floating window is wider than the thumbnails, so its middle
    -- is nearly always over the middle column. It goes by the thumbnail it
    -- covers most (a tenth of it at least), dropped on that thumbnail's
    -- middle; covering none, it takes the middle.
    local ws = window.workspace
    if ws and ws.tiled_layout == "lua:stage" then
      local tiled = tiled_in_order(ws, window.address)
      -- The middle window is the biggest (its thumbnail tag can lag behind
      -- when it just took the middle).
      local middle
      for _, w in ipairs(tiled) do
        if w.size and (not middle or w.size.x * w.size.y > middle.size.x * middle.size.y) then
          middle = w
        end
      end
      local best, best_area
      for _, w in ipairs(tiled) do
        if w ~= middle and w.size then
          local ox = math.min(window.at.x + window.size.x, w.at.x + w.size.x) - math.max(window.at.x, w.at.x)
          local oy = math.min(window.at.y + window.size.y, w.at.y + w.size.y) - math.max(window.at.y, w.at.y)
          local area = (ox > 0 and oy > 0) and ox * oy or 0
          if area >= 0.1 * w.size.x * w.size.y and (not best_area or area > best_area) then
            best, best_area = w, area
          end
        end
      end
      if best then
        point = { x = best.at.x + best.size.x / 2, y = best.at.y + best.size.y / 2 }
      else
        local m = window.monitor and monitor_box(window.monitor)
        point = m and { x = m.x + m.width / 2, y = m.y + m.height / 2 } or point
      end
    end
    drop_points[window.address] = { x = point.x, y = point.y, order = order, under = under }
    -- Tile splits the window that has the focus: the one under the middle,
    -- as a drop splits the window it lands on. The handler below then gives
    -- the window the half its middle was over.
    if under and ws and ws.tiled_layout == "dwindle" then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. under }))
    end
  end
  _G.better_layouts.auto_float.before_tile(window)
  _G.better_layouts.scroll.before_tile(window.workspace)
  _G.better_layouts.master.before_tile(window.workspace)
  set_floated(target, false)
  hl.dispatch(hl.dsp.window.float({ action = "off", window = target }))
  _G.better_layouts.scroll.tiled_again(window.address)
end

-- SUPER + T: a floating window tiles again, a tiled one floats as above.
function M.toggle(selector)
  local window = find(selector)
  if not window then
    return
  end
  if window.floating then
    M.tile("address:" .. window.address)
  else
    M.on(selector or ("address:" .. window.address))
  end
end

-- Maximized, the window is there for the keyboard: the pointer waits hidden
-- over its middle (cursor.lua) and shows from there once the mouse moves.
local function hide_pointer_over(target)
  local w = find(target)
  local hide = _G.better_layouts.cursor
  if hide and w and (w.fullscreen or 0) == 1 and w.at and w.size then
    hide({ x = w.at.x + w.size.x / 2, y = w.at.y + w.size.y / 2 })
  end
end

-- The window buttons' maximize button, and SUPER + ALT + F (the setting
-- "maximize", Omarchy's "Full width" key) on the focused window. A tiled
-- window off its layout's main spot goes there and takes the focus
-- (_G.better_layouts.to_main, in focus.lua and stage.lua). On the main spot,
-- it comes loose as above and is then maximized, so it fills the workspace in
-- front of the others with its title bar, and the title bar's maximize button
-- (or a double click on it) brings it back to Float's spot. On a window that
-- already floats, or one in fullscreen, maximize works as Hyprland's toggle.
function M.maximize(selector)
  local window = find(selector)
  if not window then
    return
  end
  local target = "address:" .. window.address
  if not window.floating and (window.fullscreen or 0) == 0 then
    local to_main = _G.better_layouts and _G.better_layouts.to_main
    if to_main and to_main(window) then
      return
    end
    -- Focused first: Hyprland maximizes a window without focusing it, and
    -- then no window has the focus, as the others are behind it.
    hl.dispatch(hl.dsp.focus({ window = target }))
    M.on(target)
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = target }))
    hide_pointer_over(target)
    return
  end
  if (window.fullscreen or 0) == 0 then
    hl.dispatch(hl.dsp.focus({ window = target }))
  end
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = target }))
  hide_pointer_over(target)
end

-- The way back: a maximized floating window tiled again (the title bar's tile
-- button, SUPER + T, or anything else that tiles it). Hyprland keeps it
-- maximized, in front of the windows it now tiles with and hiding them; it
-- comes out of maximized instead and takes its layout's main spot, as the
-- maximize button would send it there (_G.better_layouts.to_main, which also
-- focuses it and hides the cursor over it). On the main spot already, it is
-- focused and the cursor waits hidden over it all the same. Not on a Float workspace, where
-- Omarchy's tile button works as before. Hyprland's "window.update_state"
-- says float = false once the window is tiled; the rest waits a tick, as
-- dispatching from inside an event isn't safe.
--
-- A window that wasn't maximized lands where it floated, as if dragged there
-- and dropped: once tiled, it swaps places with the window now under the
-- point where its middle was (M.tile notes it). Tiled by Omarchy's title bar,
-- which this can't see beforehand, the point is the pointer, on the title
-- bar, when that one window is all that was tiled (a layout change tiles many
-- at once, and those stay where the layout puts them). Not on a Float
-- workspace.
local tiled_batch = {}

-- Master: the window goes into the order where the one under it was, which
-- moves one down, and the rest keep theirs (the master stays the master
-- unless the window was dropped on it), by swapping windows into place.
local function land_in_master(w, drop)
  local wanted = {}
  for _, address in ipairs(drop.order) do
    if address == drop.under then
      wanted[#wanted + 1] = w.address
    end
    wanted[#wanted + 1] = address
  end
  local now = {}
  for _, x in ipairs(tiled_in_order(w.workspace)) do
    now[#now + 1] = x.address
  end
  if #now ~= #wanted then
    return false
  end
  for i = 1, #now do
    if now[i] ~= wanted[i] then
      local j
      for k = i + 1, #now do
        if now[k] == wanted[i] then
          j = k
        end
      end
      if not j then
        return false
      end
      hl.dispatch(hl.dsp.window.swap({ window = "address:" .. now[j], target = "address:" .. now[i] }))
      now[i], now[j] = now[j], now[i]
    end
  end
  hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
  return true
end

local function land_at(w, point)
  local ws = w.workspace
  if not ws or ws.special then
    return
  end
  -- Stage: its own drop (stage.lua's M.drop, as for a SUPER + drag) decides,
  -- once Stage has given the window a slot: in the middle column it takes
  -- the middle, on a side it swaps with the thumbnail under it or nearest.
  if ws.tiled_layout == "lua:stage" then
    local address = w.address
    hl.timer(function()
      local stage = _G.omarchy_stage
      if stage and stage.drop then
        stage.drop(address, point.x, point.y)
      end
    end, { type = "oneshot", timeout = 150 })
    return
  end
  -- Master with its main spot empty: tiled, the window took it. Over another
  -- window it belongs in the stack, and the spot stays empty.
  local master = _G.better_layouts.master
  if ws.tiled_layout == "master" and master.filled(w.address) then
    local over = point.under
    for _, other in ipairs(not point.order and tiled_in_order(ws, w.address) or {}) do
      over = over or inside(other, point) and other.address
    end
    if over then
      master.leave(w.address)
      w = find("address:" .. w.address) or w
    end
  end
  if ws.tiled_layout == "master" and point.order and point.under and land_in_master(w, point) then
    return
  end
  if inside(w, point) then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
    return
  end
  for _, other in ipairs(hl.get_workspace_windows(tostring(ws.id))) do
    if other.address ~= w.address and other.mapped and not other.floating and not other.hidden and inside(other, point) then
      local target = "address:" .. w.address
      hl.dispatch(hl.dsp.window.swap({ window = target, target = "address:" .. other.address }))
      hl.dispatch(hl.dsp.focus({ window = target }))
      return
    end
  end
end

-- A dragged window was dropped by its middle, so the pointer, holding it by its
-- corner, may be over another window now, which would get the focus. The one
-- dropped has it, and the pointer waits hidden in its middle until the mouse
-- moves (cursor.lua). Over the window as it is, the pointer stays.
local function hold_dropped(address)
  hl.timer(function()
    local w = find("address:" .. address)
    local pointer = hl.get_cursor_pos()
    if not w or w.floating or not w.at or not w.size or not pointer or (w.workspace and not w.workspace.visible) then
      return
    end
    if not inside(w, pointer) then
      _G.better_layouts.cursor({ x = w.at.x + w.size.x / 2, y = w.at.y + w.size.y / 2 })
    end
    local active = hl.get_active_window()
    if not active or active.address ~= address then
      _G.omarchy_stage.without_promoting(function()
        _G.better_layouts.minimized.focus_in_place(address)
      end)
    end
  end, { type = "oneshot", timeout = 80 }) -- Stage has placed it by then
end

-- The tiled window floating for a SUPER + drag, until it is dropped; by the
-- time Hyprland tells of the drop, the drag is over.
local dragged

hl.on("window.update_state", function(window, state)
  if not window or type(state) ~= "table" then
    return
  end
  if state.float == true then
    local thumbs = hl.plugin and hl.plugin.stagethumbs
    dragged = thumbs and thumbs.dragging and thumbs.dragging() == window.address and window.address or nil
  end
  if state.float ~= false then
    return
  end
  local target = "address:" .. window.address
  local point = drop_points[window.address]
  drop_points[window.address] = nil
  local cursor = hl.get_cursor_pos()
  local active = hl.get_active_window()
  -- Dropped after a drag: the thumbnails plugin has put it in its place
  -- already, by the window's middle; the pointer may be over another one.
  local dropped = dragged == window.address
  dragged = nil
  tiled_batch[#tiled_batch + 1] = window.address
  hl.timer(function()
    local alone = #tiled_batch == 1
    tiled_batch = {}
    local w = find(target)
    if not w or w.floating or has_tag(w, FLOAT_WORKSPACE_TAG) then
      return
    end
    _G.better_layouts.scroll.tiled_again(w.address)
    if w.fullscreen ~= 1 then
      if dropped then
        hold_dropped(w.address)
        return
      end
      if not point and alone and cursor and active and active.address == w.address then
        point = { x = cursor.x, y = cursor.y }
      end
      if point and (w.fullscreen or 0) == 0 then
        land_at(w, point)
      end
      _G.better_layouts.master.tiled_again(w)
      return
    end
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = target }))
    w = find(target)
    local bl = _G.better_layouts
    if w and bl and bl.to_main and not bl.to_main(w) then
      hl.dispatch(hl.dsp.focus({ window = target }))
      if bl.hide_cursor_over then
        bl.hide_cursor_over(w)
      end
    end
  end, { type = "oneshot", timeout = 1 })
end)

-- A tiled window becomes a loose one, tagged as let loose: a right click on
-- its app in the dock brings it back that way (minimized.lua, bring_back). It
-- isn't placed: M.restore puts it at Float's spot.
function M.loosen(selector)
  local window = find(selector)
  if not window or window.floating then
    return
  end
  local target = "address:" .. window.address
  set_floated(target, true)
  hl.dispatch(hl.dsp.window.float({ action = "on", window = target }))
end

-- The window buttons' minimize button on a maximized floating window (a
-- window maximized as above, in Semi for one): instead of minimizing, it
-- comes back to Float's spot and size, in the middle, still floating, as the
-- title bar's maximize button brings it back.
function M.unmaximize(selector)
  local window = find(selector)
  if not window or not window.floating or (window.fullscreen or 0) ~= 1 then
    return
  end
  local target = "address:" .. window.address
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = target }))
  place_open(find(target) or window)
end

-- A loose window minimized to the dock, clicked on the shelf of minimized
-- windows (MinimizedShelf.qml): back on its workspace, where SUPER + T lets a
-- window loose, in front and focused. It goes back to the workspace it was
-- minimized from (Omarchy's omarchy-minimized-from-<id> tag), or the active
-- one when it has none. With "maximized" (the wheel up on its bubble) it fills
-- the workspace instead, and coming out of that (unmaximize above) puts it at
-- the same spot.
-- With "here" (a right click on its app in the dock) it comes to the active
-- workspace, wherever it was minimized from.
local MINIMIZED_FROM = "omarchy-minimized-from-"

function M.restore(selector, maximized, here)
  local window = find(selector)
  if not window then
    return
  end
  local target = "address:" .. window.address
  local workspace
  for _, tag in ipairs(not here and type(window.tags) == "table" and window.tags or {}) do
    workspace = workspace or tag:match("^omarchy%-minimized%-from%-(%d+)%*?$")
  end
  if not workspace then
    local active = hl.get_active_workspace()
    workspace = active and active.id and active.id > 0 and tostring(active.id) or nil
  end
  if not workspace then
    return
  end
  _G.better_layouts.auto_float.carry(window, workspace)
  -- Simply there again, without animating in, as the dock brings one back.
  hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = target }))
  hl.dispatch(hl.dsp.window.move({ workspace = workspace, follow = false, window = target }))
  -- Minimized while maximized (or fullscreen), it would come back filling
  -- the screen: it comes back as a loose window in the middle instead.
  local full = window.fullscreen or 0
  if full ~= 0 then
    hl.dispatch(hl.dsp.window.fullscreen({ mode = full == 1 and "maximized" or "fullscreen", action = "unset", window = target }))
  end
  if not window.floating then
    hl.dispatch(hl.dsp.window.float({ action = "on", window = target }))
  end
  -- Read again: it now has its workspace's monitor and neighbours.
  place_open(find(target) or window)
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
  -- Focused once it is there: the focus takes the pointer to the window's
  -- middle, and until Hyprland has drawn it at its new spot the pointer would
  -- be over the window behind, which then takes the focus.
  hl.timer(function()
    if not find(target) then
      return
    end
    hl.dispatch(hl.dsp.focus({ window = target }))
    if maximized then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = target }))
      hide_pointer_over(target)
    end
  end, { type = "oneshot", timeout = 30 })
  hl.timer(function()
    hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = target }))
  end, { type = "oneshot", timeout = 400 })
end

-- SUPER + INSERT: the windows minimized from this workspace that were tiled
-- become loose ones. They stay minimized, now floating and tagged as let
-- loose, so they join the shelf of minimized loose windows
-- (MinimizedShelf.qml) and a click there brings each one back to the middle.
-- Loose ones put out of sight (minimized.lua) get their bubble back too.
function M.loosen_minimized()
  local ws = hl.get_active_workspace()
  if not ws or ws.special or not ws.id or ws.id <= 0 then
    return
  end
  for _, w in ipairs(hl.get_windows()) do
    if _G.better_layouts.minimized.is(w) and has_tag(w, MINIMIZED_FROM .. ws.id) then
      _G.better_layouts.minimized.show(w)
      if not w.floating then
        local target = "address:" .. w.address
        set_floated(target, true)
        hl.dispatch(hl.dsp.window.float({ action = "on", window = target }))
      end
    end
  end
end

return M
