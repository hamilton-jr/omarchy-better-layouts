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

-- Float a tiled window at Float's opening size and place.
local function float_open(window)
  local selector = "address:" .. window.address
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

-- SUPER + T: a floating window tiles again, a tiled one floats as above.
function M.toggle(selector)
  local window = find(selector)
  if not window then
    return
  end
  if window.floating then
    set_floated("address:" .. window.address, false)
    hl.dispatch(hl.dsp.window.float({ action = "off", window = "address:" .. window.address }))
  else
    M.on(selector or ("address:" .. window.address))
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
    return
  end
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = target }))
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
hl.on("window.update_state", function(window, state)
  if not window or type(state) ~= "table" or state.float ~= false then
    return
  end
  local target = "address:" .. window.address
  hl.timer(function()
    local w = find(target)
    if not w or w.floating or w.fullscreen ~= 1 or has_tag(w, FLOAT_WORKSPACE_TAG) then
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

-- The window buttons' minimize button on a tiled window: it comes loose first,
-- tagged as let loose, and WindowButtons.qml then minimizes it, so it waits
-- on the shelf of minimized loose windows (MinimizedShelf.qml) like any loose
-- window. It isn't placed: it leaves at once, and M.restore puts it at
-- Float's spot when it comes back.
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
-- one when it has none.
local MINIMIZED_FROM = "omarchy-minimized-from-"

function M.restore(selector)
  local window = find(selector)
  if not window then
    return
  end
  local target = "address:" .. window.address
  local workspace
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    workspace = workspace or tag:match("^" .. MINIMIZED_FROM .. "(%d+)%*?$")
  end
  if not workspace then
    local active = hl.get_active_workspace()
    workspace = active and active.id and active.id > 0 and tostring(active.id) or nil
  end
  if not workspace then
    return
  end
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
  hl.dispatch(hl.dsp.focus({ window = target }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
  hl.timer(function()
    hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = target }))
  end, { type = "oneshot", timeout = 400 })
end

-- SUPER + INSERT: the windows minimized from this workspace that were tiled
-- become loose ones. They stay minimized, now floating and tagged as let
-- loose, so they join the shelf of minimized loose windows
-- (MinimizedShelf.qml) and a click there brings each one back to the middle.
function M.loosen_minimized()
  local ws = hl.get_active_workspace()
  if not ws or ws.special or not ws.id or ws.id <= 0 then
    return
  end
  for _, w in ipairs(hl.get_windows()) do
    if w.workspace and w.workspace.name == "special:minimized" and not w.floating
      and has_tag(w, MINIMIZED_FROM .. ws.id) then
      local target = "address:" .. w.address
      set_floated(target, true)
      hl.dispatch(hl.dsp.window.float({ action = "on", window = target }))
    end
  end
end

return M
