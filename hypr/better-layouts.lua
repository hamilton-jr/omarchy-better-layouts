-- Better Layouts (hamilton-jr.better-layouts): loads the pieces into Hyprland's Lua
-- state and binds the layout keys.
--
--   cursor.lua  after a layout change the cursor waits hidden in the middle
--   focus.lua   Scroll's and Tile's main window (switching to a workspace, and
--               the focused window on a layout change)
--   stage.lua   the Stage layout and the Master step (a fork of Stage)
--   minimized.lua  where minimized windows wait: in the dock, or out of it
--   other-windows.lua  close, minimize or bring back the workspace's other
--               windows
--   open-behind.lua  new windows open behind the one you're in, per workspace
--   float.lua   SUPER + T: a tiled window comes loose where Float opens a
--               new window, at its size; minimized loose windows come back
--               there; SUPER + INSERT lets this workspace's minimized tiled
--               windows loose; SUPER + ALT + F maximizes as the window
--               buttons' maximize does (a tiled window goes to its layout's
--               main spot first)
--   scratchpad.lua  a terminal in the empty scratchpad
--
-- Loaded on every config run by hypr/preload.lua (the line the plugin adds to
-- ~/.config/hypr/hyprland.lua), and by the plugin's service with hyprctl eval
-- when that line is missing. Each config run is a fresh Lua state; within one,
-- it loads once.
--
-- Keys come from ~/.config/omarchy/hamilton-jr.better-layouts.json, for example
--   { "keys": { "next": "SUPER + L", "previous": "SUPER + ALT + L",
--               "menu": "SUPER + SHIFT + L", "display": "XF86Display",
--               "close_others": "SUPER + DELETE",
--               "minimize_others": "SUPER + PAGE_DOWN",
--               "restore_minimized": "SUPER + PAGE_UP",
--               "open_behind": "SUPER + END", "float": "SUPER + T",
--               "loosen_minimized": "SUPER + INSERT",
--               "maximize": "SUPER + ALT + F" } }
-- Any key left out keeps the default below; "" leaves it unbound.

if _G.better_layouts and _G.better_layouts.loaded then
  return _G.better_layouts
end

local ID = "hamilton-jr.better-layouts"
local here = debug.getinfo(1, "S").source:match("^@(.*/)")
local root = here:gsub("hypr/$", "")

_G.better_layouts = _G.better_layouts or {}
local M = _G.better_layouts
M.id = ID
M.root = root

local DEFAULT_KEYS = {
  next = "SUPER + L",
  previous = "SUPER + ALT + L",
  menu = "SUPER + SHIFT + L",
  display = "XF86Display",
  close_others = "SUPER + DELETE",
  minimize_others = "SUPER + PAGE_DOWN",
  restore_minimized = "SUPER + PAGE_UP",
  open_behind = "SUPER + END",
  float = "SUPER + T",
  loosen_minimized = "SUPER + INSERT",
  maximize = "SUPER + ALT + F",
}

-- The settings file is small, flat JSON; only "key": "value" strings are read.
local function read_keys()
  local keys = {}
  for name, value in pairs(DEFAULT_KEYS) do
    keys[name] = value
  end
  local file = io.open(os.getenv("HOME") .. "/.config/omarchy/" .. ID .. ".json", "r")
  if not file then
    return keys
  end
  local text = file:read("a") or ""
  file:close()
  for name in pairs(DEFAULT_KEYS) do
    local value = text:match('"' .. name .. '"%s*:%s*"([^"]*)"')
    if value then
      keys[name] = value
    end
  end
  return keys
end

-- true/false settings from the same file, such as "alone_on_main_spot": false.
local function read_flag(name, default)
  local file = io.open(os.getenv("HOME") .. "/.config/omarchy/" .. ID .. ".json", "r")
  if not file then
    return default
  end
  local text = file:read("a") or ""
  file:close()
  local value = text:match('"' .. name .. '"%s*:%s*(%a+)')
  if value == "true" then
    return true
  elseif value == "false" then
    return false
  end
  return default
end

M.settings = {
  -- A window alone on a Stage, Master or Scroll workspace sits on the main
  -- spot (Stage's middle, Master's left, Scroll's right column), not across
  -- the whole screen (hypr/scroll.lua for Scroll).
  alone_on_main_spot = read_flag("alone_on_main_spot", true),
  -- Floating windows get the window button instead of Omarchy's title bar
  -- (ui/WindowButtons.qml); not while the button is turned off.
  floating_button = read_flag("floating_button", false) and read_flag("window_buttons", true),
}

-- Omarchy's title bar off every floating window, Float's included, while
-- floating windows have the window button. setup-apply.sh calls this when the
-- settings card changes it; rules can be turned off, not removed.
function M.set_floating_button(on)
  M.settings.floating_button = on and true or false
  hl.window_rule({
    name = "better-layouts-floating-button",
    match = { float = true },
    ["hyprbars:no_bar"] = true,
    enabled = M.settings.floating_button,
  })
end
M.set_floating_button(M.settings.floating_button)

-- Floating windows focus by click, as on Windows: one gets the focus (and
-- the keyboard) only when clicked, not when the mouse passes over it. That's
-- every window in Layout Float, and the windows let loose in Semi (or any
-- other layout); tiled windows keep focus following the mouse. Setting
-- "float_click_to_focus": false turns it off.
M.settings.float_click_to_focus = read_flag("float_click_to_focus", true)
hl.window_rule({
  name = "better-layouts-float-click-to-focus",
  match = { float = true },
  no_follow_mouse = true,
  enabled = M.settings.float_click_to_focus,
})

-- Master: Hyprland's own option keeps a lone master at its width, on its side.
-- Turned off, the plugin leaves Hyprland's setting as it was.
if M.settings.alone_on_main_spot then
  hl.config({ master = { always_keep_position = true } })
end

dofile(here .. "cursor.lua")
M.master = dofile(here .. "master.lua")
dofile(here .. "focus.lua")
dofile(here .. "stage.lua")
M.minimized = dofile(here .. "minimized.lua")
M.minimized.set(read_flag("dock_launcher", false))
M.places = dofile(here .. "places.lua")
M.other_windows = dofile(here .. "other-windows.lua")
M.open_behind = dofile(here .. "open-behind.lua")
M.float = dofile(here .. "float.lua")
M.auto_float = dofile(here .. "auto-float.lua")
M.scroll = dofile(here .. "scroll.lua")
M.scratchpad = dofile(here .. "scratchpad.lua")

-- Hyprland floats a tiled window while it is dragged, and Omarchy's title bar
-- goes on floating windows. The thumbnails plugin tags the dragged window
-- until the drop, and this rule keeps the bar off it meanwhile.
if hl.plugin and hl.plugin.hyprbars then
  hl.window_rule({
    name = "better-layouts-dragging",
    match = { tag = "better-layouts-dragging" },
    ["hyprbars:no_bar"] = true,
  })
end

local cycle = root .. "scripts/layout-cycle.sh"
-- The menu key opens the Better Layouts Widget plugin's menu, or Omarchy's menu
-- with the layouts when that widget is not in view (scripts/layout-menu.sh).
local keys = read_keys()
local function bind(key, description, dispatcher)
  if key and key ~= "" then
    o.rebind(key, description, dispatcher)
  end
end
bind(keys.next, "Next workspace layout", cycle .. " next")
bind(keys.display, "Next workspace layout", cycle .. " next")
bind(keys.previous, "Previous workspace layout", cycle .. " back")
bind(keys.menu, "Choose workspace layout", root .. "scripts/layout-menu.sh")
bind(keys.close_others, "Close other windows on this workspace", M.other_windows.close)
bind(keys.minimize_others, "Minimize other windows on this workspace", M.other_windows.minimize)
bind(keys.restore_minimized, "Restore minimized windows on this workspace", M.other_windows.restore)
bind(keys.open_behind, "New windows open behind or in front (this workspace)", M.open_behind.toggle)
bind(keys.float, "Toggle window floating/tiling", function() M.float.toggle() end)
bind(keys.loosen_minimized, "Minimized tiled windows join the minimized loose windows (this workspace)", M.float.loosen_minimized)
-- Omarchy's "Full width" key, which maximizes the focused window: it does
-- what the window buttons' maximize does (hypr/float.lua). A tiled window off
-- its layout's main spot goes there; on it, it comes loose and is maximized;
-- a floating or fullscreen window is maximized or brought back, as before.
bind(keys.maximize, "Full width (a tiled window goes to the layout's main spot first)", function() M.float.maximize() end)

-- The keys in effect, for the welcome card (Welcome.qml) to list: the
-- defaults with the settings file's changes.
do
  local dir = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
  local names = {}
  for name in pairs(keys) do
    names[#names + 1] = name
  end
  table.sort(names)
  local fields = {}
  for _, name in ipairs(names) do
    local value = keys[name]:gsub("\\", "\\\\"):gsub('"', '\\"')
    fields[#fields + 1] = string.format('"%s": "%s"', name, value)
  end
  local file = io.open(dir .. "/better-layouts-keys.json", "w")
  if file then
    file:write("{", table.concat(fields, ", "), "}\n")
    file:close()
  end
end

M.keys = keys
M.loaded = true
-- Everything is there: Scroll's rows and Master's windows as they were before
-- a config reload.
do
  local ok, err = pcall(M.scroll.loaded)
  if not ok then
    print("better-layouts scroll: " .. tostring(err))
  end
  ok, err = pcall(M.master.loaded)
  if not ok then
    print("better-layouts master: " .. tostring(err))
  end
end
return M
