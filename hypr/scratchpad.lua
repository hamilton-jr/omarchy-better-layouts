-- A terminal in the empty scratchpad: opening the scratchpad (SUPER + S) with
-- nothing in it starts the default terminal there, floating in a corner, clear
-- of the bar. A scratchpad that holds a window is left alone, and so is one
-- made by sending a window to it. (Was a plugin of its own,
-- hamilton-jr.scratchpad-terminal; while that one is on, this does nothing.)
--
-- Off unless ~/.config/omarchy/hamilton-jr.better-layouts.json says so; the
-- settings card (ui/Welcome.qml) sets "terminal", the rest is by hand:
--
--   "scratchpad": {
--     "terminal": "top-right",  top-left, top-right, bottom-left,
--                               bottom-right, center, or false: none
--     "width": 0.5,             share of the screen less the bar and the dock
--     "height": 0.5,
--     "padding": "bar",         the gap around it: the bar's height, or pixels
--     "directory": "~/Work",    where it starts (the home folder)
--     "app_id": "my-terminal"   its own app id, for window rules of your own
--   }
--
-- Read each time an empty scratchpad opens, so a change counts at once.

local M = {}

local NAME = "special:scratchpad"
local OLD_PLUGIN = "hamilton-jr.scratchpad-terminal"
local HOME = os.getenv("HOME")
local CONFIG = HOME .. "/.config/omarchy/"
local CORNERS = {
  ["top-left"] = true,
  ["top-right"] = true,
  ["bottom-left"] = true,
  ["bottom-right"] = true,
  center = true,
}

local function read(path)
  local file = io.open(path, "r")
  if not file then
    return ""
  end
  local text = file:read("a") or ""
  file:close()
  return text
end

local function share(value)
  value = tonumber(value) or 0.5
  return math.min(1, math.max(0.1, value))
end

-- The settings, or nil when no terminal is wanted.
local function settings()
  local text = read(CONFIG .. "hamilton-jr.better-layouts.json"):match('"scratchpad"%s*:%s*(%b{})')
  if not text then
    return nil
  end
  local function word(name)
    return text:match('"' .. name .. '"%s*:%s*"([^"]*)"')
  end
  local function number(name)
    return text:match('"' .. name .. '"%s*:%s*(%-?[%d%.]+)')
  end
  local corner = word("terminal")
  if not CORNERS[corner or ""] then
    return nil
  end
  local app_id = word("app_id") or ""
  local padding = tonumber(number("padding"))
  return {
    corner = corner,
    width = share(number("width")),
    height = share(number("height")),
    padding = padding and math.min(200, math.max(0, padding)) or nil, -- nil: the bar's height
    directory = word("directory") or "",
    app_id = app_id:match("^[%w._-]+$") and app_id or "",
  }
end

-- The side of the screen Omarchy's bar is on, from shell.json's "bar"; the
-- widgets inside it may have a "position" of their own.
local function bar_edge(shell)
  local bar = shell:match('"bar"%s*:%s*(%b{})')
  local own = bar and bar:sub(2, -2):gsub("%b{}", ""):gsub("%b[]", "") or ""
  local edge = own:match('"position"%s*:%s*"(%a+)"')
  return (edge == "bottom" or edge == "left" or edge == "right") and edge or "top"
end

-- Its place on the monitor, in logical pixels: { x, y, w, h }.
function M.place(s, monitor, edge)
  local scale = monitor.scale and monitor.scale > 0 and monitor.scale or 1
  local width, height = monitor.width / scale, monitor.height / scale
  if (monitor.transform or 0) % 2 == 1 then
    width, height = height, width
  end
  local r = type(monitor.reserved) == "table" and monitor.reserved or {}
  local left, right, top, bottom = r.left or 0, r.right or 0, r.top or 0, r.bottom or 0
  -- The bar's own edge: another may be the dock's, which is taller. 8 when
  -- the bar keeps no room.
  local bar = r[edge] or 0
  local pad = s.padding or (bar > 0 and bar or 8)
  local room_w, room_h = width - left - right, height - top - bottom
  local w = math.max(200, room_w * s.width - 2 * pad)
  local h = math.max(120, room_h * s.height - 2 * pad)
  -- Under a bar at the top it goes one gap lower, so it doesn't crowd it.
  local from_top = edge == "top" and math.max(top, pad) + 2 * pad or top + pad
  local x, y
  if s.corner == "center" then
    x, y = left + (room_w - w) / 2, top + (room_h - h) / 2
  else
    x = s.corner:match("left$") and left + pad or width - right - pad - w
    y = s.corner:match("^top") and from_top or height - bottom - pad - h
  end
  local function whole(n)
    return math.floor(n + 0.5)
  end
  return { x = whole(x), y = whole(y), w = whole(w), h = whole(h) }
end

local function quote(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

-- The terminal comes from its corner's side of the screen, as the scratchpad
-- does; in the middle it opens as any window.
local function side(s)
  local edge = s.corner:match("^(%a+)%-")
  return edge and "slide " .. edge or nil
end

local function command(s)
  local directory = s.directory ~= "" and s.directory:gsub("^~", HOME, 1) or HOME
  local app_id = s.app_id ~= "" and " --app-id=" .. s.app_id or ""
  return "xdg-terminal-exec" .. app_id .. " --dir=" .. quote(directory)
end

-- A terminal on its way: closing and opening the scratchpad before it shows
-- must not start another. It is given up on after a few seconds.
local coming = false

local function seed()
  local ws = hl.get_workspace(NAME)
  if coming or not ws or not ws.visible or not ws.is_empty or not ws.monitor then
    return
  end
  local s = settings()
  if not s then
    return
  end
  local shell = read(CONFIG .. "shell.json")
  if shell:find('"' .. OLD_PLUGIN .. '"', 1, true) and read(CONFIG .. "plugins/" .. OLD_PLUGIN .. "/manifest.json") ~= "" then
    return
  end
  local at = M.place(s, ws.monitor, bar_edge(shell))
  local mine = {}
  coming = mine
  hl.timer(function()
    if coming == mine then
      coming = false
    end
  end, { timeout = 5000, type = "oneshot" })
  -- The rules go with the start, so no window rule stays behind. The tag is
  -- what Omarchy's copy and paste keys know a terminal by.
  hl.exec_cmd(command(s), {
    workspace = NAME .. " silent",
    float = true,
    tag = "+terminal",
    size = at.w .. " " .. at.h,
    move = at.x .. " " .. at.y,
    animation = side(s),
  })
end

-- Another place was picked on the settings card (scripts/setup-apply.sh): the
-- terminal already in the scratchpad goes there. Only when it's plain which
-- one that is: the one floating terminal there.
function M.replace()
  local s = settings()
  local ws = hl.get_workspace(NAME)
  if not s or not ws or not ws.monitor then
    return
  end
  local terminal
  for _, window in ipairs(hl.get_windows()) do
    if window.workspace and window.workspace.name == NAME and window.floating and (window.fullscreen or 0) == 0 then
      for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
        if tag:gsub("%*$", "") == "terminal" then
          if terminal then
            return
          end
          terminal = window
          break
        end
      end
    end
  end
  if not terminal then
    return
  end
  local at = M.place(s, ws.monitor, bar_edge(read(CONFIG .. "shell.json")))
  local target = "address:" .. terminal.address
  hl.dispatch(hl.dsp.window.set_prop({ prop = "animation", value = side(s) or "unset", window = target }))
  hl.dispatch(hl.dsp.window.resize({ x = at.w, y = at.h, relative = false, window = target }))
  hl.dispatch(hl.dsp.window.move({ x = (ws.monitor.x or 0) + at.x, y = (ws.monitor.y or 0) + at.y, relative = false, window = target }))
end

-- Omarchy slides every special workspace in from the top of the screen and out
-- over it. With the terminal in a corner at the bottom the scratchpad comes
-- from below, and leaves there: the stagethumbs plugin turns the slide around
-- as it starts (without the plugin it stays Omarchy's).
local function slide()
  local s = settings()
  local plugin = hl.plugin and hl.plugin.stagethumbs
  if s and s.corner:match("^bottom") and plugin and plugin.from_below then
    plugin.from_below(NAME)
  end
end

hl.on("workspace.special_active", function(ws)
  -- Any change: the scratchpad opens, closes, or gives way to another one.
  local ok, err = pcall(slide)
  if not ok then
    print("better-layouts scratchpad: " .. tostring(err))
  end
  if ws and ws.name == NAME and ws.is_empty then
    -- A window on its way there gets a moment to land.
    hl.timer(function()
      local ok, err = pcall(seed)
      if not ok then
        print("better-layouts scratchpad: " .. tostring(err))
      end
    end, { timeout = 150, type = "oneshot" })
  end
end)

hl.on("window.open", function(window)
  if coming and window and window.workspace and window.workspace.name == NAME then
    coming = false
  end
end)

return M
