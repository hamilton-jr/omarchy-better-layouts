-- Where minimized windows wait. Omarchy keeps them on special:minimized, and
-- its dock shows every window there. With "dock_launcher" on (the dock only
-- launches apps) they wait on a special workspace of Better Layouts' own
-- instead, which the dock leaves out: loose ones as bubbles (MinimizedShelf.qml),
-- tiled ones out of sight, with a dot on the bar button (BarWidget.qml).
-- Turned off, they all go back to Omarchy's.
--
-- A loose window can be put out of sight too (the wheel down on its bubble):
-- it keeps floating, and the tag better-layouts-hidden says it has no bubble.
-- The tag goes once the window is back, or gets its bubble back (SUPER +
-- INSERT, float.lua).
--
-- Minimizing itself stays Omarchy's: a window that arrives on
-- special:minimized is moved on from there. One without the tag that tells
-- its workspace (omarchy-minimized-from-<id>) stays, as only the dock could
-- bring it back.

local M = { launcher = false }

local DOCK = "special:minimized"
local OWN = "special:better-layouts-minimized"
local HIDDEN_TAG = "better-layouts-hidden"

function M.is(window)
  local name = window and window.workspace and window.workspace.name
  return name == DOCK or name == OWN
end

-- The workspace it was minimized from, or nil.
local function origin(window)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    local id = tag:match("^omarchy%-minimized%-from%-(%d+)%*?$")
    if id then
      return id
    end
  end
end

function M.is_hidden(window)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    if tag == HIDDEN_TAG or tag == HIDDEN_TAG .. "*" then
      return true
    end
  end
  return false
end

-- Hyprland tells nobody about a tag, so the shell is told to look again.
local function mark(window, on)
  hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. HIDDEN_TAG, window = "address:" .. window.address }))
  hl.dispatch(hl.dsp.event("better-layouts-minimized"))
end

-- The wheel down on a bubble (MinimizedShelf.qml).
function M.hide(selector)
  local address = tostring(selector):gsub("^address:", "")
  for _, w in ipairs(hl.get_windows()) do
    if w.address == address and M.is(w) and not M.is_hidden(w) then
      mark(w, true)
    end
  end
end

-- A right click on a bubble (MinimizedShelf.qml) or in the bar button's list
-- (HiddenList.qml): closes the window. One that is still there after a moment
-- is likely asking something ("Save changes?") out of sight: it comes back, as
-- put_back does, with the window it opened to ask, if any, in front of it.
function M.close(selector)
  local address = tostring(selector):gsub("^address:", "")
  local target = "address:" .. address
  local before = {}
  for _, w in ipairs(hl.get_windows()) do
    before[w.address] = true
  end
  if not before[address] then
    return
  end
  hl.dispatch(hl.dsp.window.close({ window = target }))
  hl.timer(function()
    local windows = hl.get_windows()
    local window
    for _, w in ipairs(windows) do
      if w.address == address then
        window = w
      end
    end
    if not window or not M.is(window) then
      return
    end
    local home = origin(window)
    local asking
    for _, w in ipairs(windows) do
      if not before[w.address] and w.mapped and w.pid == window.pid then
        asking = w
      end
    end
    M.put_back(address)
    if not asking then
      return
    end
    local question = "address:" .. asking.address
    if home and asking.workspace and tostring(asking.workspace.id) ~= home then
      hl.dispatch(hl.dsp.window.move({ workspace = home, follow = false, window = question }))
    end
    -- Once the window behind it has the focus (put_back).
    hl.timer(function()
      hl.dispatch(hl.dsp.focus({ window = question }))
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = question }))
    end, { type = "oneshot", timeout = 80 })
  end, { type = "oneshot", timeout = 2000 })
end

function M.show(window)
  if M.is_hidden(window) then
    mark(window, false)
  end
end

local function show_returned()
  for _, w in ipairs(hl.get_windows()) do
    if not M.is(w) then
      M.show(w)
    end
  end
end

local function settle()
  local from, to = OWN, DOCK
  if M.launcher then
    from, to = DOCK, OWN
  end
  for _, w in ipairs(hl.get_windows()) do
    if w.workspace and w.workspace.name == from and (not M.launcher or origin(w)) then
      hl.dispatch(hl.dsp.window.move({ workspace = to, follow = false, window = "address:" .. w.address }))
    end
  end
end

function M.set(on)
  M.launcher = on and true or false
  settle()
end

-- When each window was minimized: a higher number is later.
local minimized_at, count = {}, 0

-- Dispatch something and leave the pointer where it is (open-behind.lua, for
-- the swap that keeps the master in its place).
function M.in_place(dispatcher)
  if hl.get_config("cursor.no_warps") then
    hl.dispatch(dispatcher)
    return
  end
  hl.config({ cursor = { no_warps = true } })
  pcall(hl.dispatch, dispatcher)
  hl.config({ cursor = { no_warps = false } })
end

-- Focus a window that way (other-windows.lua and open-behind.lua, for a window
-- that shows up with nothing focused).
function M.focus_in_place(address)
  M.in_place(hl.dsp.focus({ window = "address:" .. address }))
end

-- The right click on an app in the dock (dock/DockHost.qml, bringBack), with
-- all of its windows minimized: the last one minimized comes to the workspace
-- you're on as a loose window in the middle, focused, also when it was tiled.
-- After a config reload the order is lost and the one used last counts as the
-- last.
function M.bring_back(addresses)
  local wanted = {}
  for _, address in ipairs(addresses) do
    wanted[address] = true
  end
  local last
  for _, w in ipairs(hl.get_windows()) do
    if wanted[w.address] and M.is(w) then
      local at, last_at = minimized_at[w.address] or 0, last and minimized_at[last.address] or 0
      if not last or at > last_at or (at == last_at and (w.focus_history_id or 0) < (last.focus_history_id or 0)) then
        last = w
      end
    end
  end
  if not last then
    return
  end
  local target = "address:" .. last.address
  _G.better_layouts.float.loosen(target)
  _G.better_layouts.float.restore(target, false, true)
end

-- A click on a hidden window in the bar button's list (ui/HiddenList.qml): it
-- goes back to its workspace and gets the focus. A tiled one takes the place it
-- had in the layout again (places.lua), on Stage without the focus unless it is
-- in the middle; a loose one comes back in the middle, as from its bubble:
-- where it was may be partly off the screen (let loose only to be minimized,
-- it was never placed).
function M.put_back(address)
  local window
  for _, w in ipairs(hl.get_windows()) do
    if w.address == address and M.is(w) then
      window = w
    end
  end
  local workspace = window and origin(window)
  if not workspace then
    return
  end
  local target = "address:" .. address
  if window.floating then
    _G.better_layouts.float.restore(target)
    return
  end
  _G.better_layouts.places.back({ window }, function()
    local ws
    for _, w in ipairs(hl.get_windows()) do
      if w.address == address then
        ws = w.workspace
      end
    end
    -- A thumbnail that gets the focus takes the middle.
    local middle = ws and _G.omarchy_stage and _G.omarchy_stage.middle(ws)
    if not middle or middle == address then
      M.focus_in_place(address)
    end
  end)
end

-- The event comes mid-change; the move waits a tick.
hl.on("window.move_to_workspace", function(window)
  if window and window.workspace and window.workspace.name == DOCK then
    count = count + 1
    minimized_at[window.address] = count
  end
  if M.launcher and window and window.workspace and window.workspace.name == DOCK then
    hl.timer(settle, { type = "oneshot", timeout = 1 })
  elseif window and not M.is(window) and M.is_hidden(window) then
    hl.timer(show_returned, { type = "oneshot", timeout = 1 })
  end
end)

return M
