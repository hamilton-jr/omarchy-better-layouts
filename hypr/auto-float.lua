-- A workspace left with nothing but windows you let loose (SUPER + T, the
-- window buttons, a bubble brought back) becomes Layout Float: the bar says so
-- and new windows open floating. The way back is scripts/float-settle.sh: once
-- they are all tiled, it is the layout it was before again. So it is with no
-- window left in view: closed, moved away or minimized. A Float you picked
-- yourself stays.
--
-- Only windows in view count. Dialogs and apps that float on their own don't
-- make a workspace Float, nor do pinned windows, which Omarchy never tiles.
--
-- Omarchy tiles the windows its Float floated when the layout changes, and
-- only those, so the loose ones are handed to it with its tag; otherwise
-- SUPER + L would leave them floating and the workspace would be Float again.
--
-- Tiled windows minimized from it keep the old layout in mind: when one comes
-- back (places.lua), the workspace goes back to that layout first, with the
-- loose ones still loose, as Omarchy floats any window that arrives on Float.
--
-- Under Float the workspace keeps the layout before as its tiled one, so that a
-- window tiled again goes straight to its place there. Stage only comes on
-- with the last of them (before_tile).
--
-- The layout before is kept in ~/.local/state/hypr-stage/float-from, one
-- "<workspace> <layout>" a line, in Hyprland's names.

local M = {}

local LOOSE_TAG = "better-layouts-floated"
local MODE_TAG = "omarchy-mode-floated"
local OPENED_TAG = "omarchy-mode-opened"
local FLOAT_WORKSPACE_TAG = "omarchy-floating-workspace"
local DRAG_TAG = "better-layouts-dragging"

local state_home = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local from_file = state_home .. "/hypr-stage/float-from"
local modes_dir = state_home .. "/omarchy/workspace-layouts"

local from = {}
do
  local file = io.open(from_file, "r")
  if file then
    for line in file:lines() do
      local id, layout = line:match("^(%d+) (%S+)$")
      if id then
        from[id] = layout
      end
    end
    file:close()
  end
end

local function save()
  local file = io.open(from_file, "w")
  if not file then
    os.execute("mkdir -p '" .. state_home .. "/hypr-stage'")
    file = io.open(from_file, "w")
  end
  if file then
    for id, layout in pairs(from) do
      file:write(id, " ", layout, "\n")
    end
    file:close()
  end
end

local function has_tag(window, name)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end

local function tag(window, name, on)
  hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. name, window = "address:" .. window.address }))
end

local function read_mode(name, pattern)
  local file = io.open(modes_dir .. "/" .. name .. ".lua", "r")
  local text = file and file:read("*a") or ""
  if file then
    file:close()
  end
  return text:match(pattern)
end

local function saved_mode(id)
  return read_mode(id, 'mode = "(%a+)"') or read_mode("default", 'default = "(%a+)"')
end

-- Before a loose window goes to a workspace: outside Float it is only loose,
-- or Omarchy would tile it there as one its Float floated.
function M.carry(window, id)
  if window.floating and (has_tag(window, MODE_TAG) or has_tag(window, OPENED_TAG)) and saved_mode(id) ~= "floating" then
    tag(window, MODE_TAG, false)
    tag(window, LOOSE_TAG, true)
  end
end

-- As Omarchy saves a workspace's layout. Hyprland reloads its config when the
-- file changes, which drops every timer: always the last thing done.
local function persist(id, mode)
  hl.exec_cmd("omarchy-shell -q omarchy.workspaces refresh; omarchy-shell -q omarchy.dock refresh")
  os.execute("mkdir -p '" .. modes_dir .. "'")
  local file = io.open(modes_dir .. "/" .. id .. ".lua", "w")
  if file then
    file:write(string.format('o.workspace_mode({ workspace = "%s", mode = "%s" })\n', id, mode))
    file:close()
  end
end

-- The layout under Float; a config reload makes Hyprland forget it.
local function keep_under(id)
  local layout = from[id]
  if layout then
    hl.workspace_rule({ workspace = id, layout = layout == "lua:stage" and "scrolling" or layout })
  end
end

for id in pairs(from) do
  if saved_mode(id) == "floating" then
    keep_under(id)
  end
end

-- The workspace in view: Float now?
function M.check()
  local ws = hl.get_active_workspace()
  if not ws or ws.special or not ws.id or ws.id <= 0 then
    return
  end
  local id = tostring(ws.id)
  -- Another layout picked since.
  if from[id] and saved_mode(id) ~= "floating" then
    from[id] = nil
    save()
  end
  local thumbs = hl.plugin and hl.plugin.stagethumbs
  if thumbs and thumbs.dragging and thumbs.dragging() then
    return
  end
  local loose = {}
  local new = false
  local empty = true
  for _, w in ipairs(hl.get_workspace_windows(id)) do
    if w.mapped then
      empty = false
      if not w.floating or has_tag(w, DRAG_TAG) then
        return
      end
      if not w.pinned and (has_tag(w, LOOSE_TAG) or has_tag(w, MODE_TAG) or has_tag(w, OPENED_TAG)) then
        loose[#loose + 1] = w
        new = new or not has_tag(w, FLOAT_WORKSPACE_TAG)
      end
    end
  end
  if empty then
    local finish = M.leave(id)
    if finish then
      finish()
    end
    return
  end
  -- Float already (Omarchy tags every window there), of its own accord: one
  -- let loose elsewhere and brought here is handed over too.
  if not new and not from[id] then
    return
  end
  for _, w in ipairs(loose) do
    if not has_tag(w, MODE_TAG) then
      tag(w, MODE_TAG, true)
    end
  end
  if not new then
    return
  end
  from[id] = ws.tiled_layout
  save()
  if ws.tiled_layout == "lua:stage" and _G.omarchy_stage then
    _G.omarchy_stage.leave_stage("floating")
    return
  end
  o.workspace_mode({ workspace = id, mode = "floating" })
  keep_under(id)
  persist(id, "floating")
end

-- A loose window is about to be tiled (float.lua). The last one on a workspace
-- that was on Stage: Stage first, so it goes straight to the middle.
-- scripts/float-settle.sh sees to the other layouts, a moment later.
function M.before_tile(window)
  local ws = hl.get_active_workspace()
  local id = window.workspace and tostring(window.workspace.id)
  if not ws or tostring(ws.id) ~= id or from[id] ~= "lua:stage" or saved_mode(id) ~= "floating" or not _G.omarchy_stage then
    return
  end
  for _, w in ipairs(hl.get_workspace_windows(id)) do
    if w.address ~= window.address and w.mapped and w.floating then
      return
    end
  end
  from[id] = nil
  save()
  _G.omarchy_stage.enter_stage(true)
  hl.timer(function()
    persist(id, "scrolling")
  end, { type = "oneshot", timeout = 400 })
end

-- Before a tiled window comes back to a workspace that became Float by itself:
-- its layout again, the loose windows staying loose. Returns what is to be
-- done once the windows are back, or nil, and the layout.
function M.leave(id)
  local layout = from[id]
  if not layout then
    return nil
  end
  from[id] = nil
  save()
  if saved_mode(id) ~= "floating" then
    return nil
  end
  for _, w in ipairs(hl.get_workspace_windows(id)) do
    if w.floating and (has_tag(w, MODE_TAG) or has_tag(w, OPENED_TAG)) then
      tag(w, MODE_TAG, false)
      tag(w, LOOSE_TAG, true)
    end
  end
  local stage = layout == "lua:stage"
  local mode = stage and "scrolling" or layout
  local ws = hl.get_active_workspace()
  if stage and _G.omarchy_stage and ws and tostring(ws.id) == id then
    _G.omarchy_stage.enter_stage(true)
  else
    o.workspace_mode({ workspace = id, mode = mode })
  end
  return function()
    persist(id, mode)
  end, layout
end

-- A moment after the last of a burst, when a window has floated, left or come.
local waiting = 0
local function check_soon()
  waiting = waiting + 1
  local mine = waiting
  hl.timer(function()
    if mine ~= waiting then
      return
    end
    local ok, err = pcall(M.check)
    if not ok then
      print("better-layouts auto-float: " .. tostring(err))
    end
  end, { type = "oneshot", timeout = 200 })
end

for _, name in ipairs({
  "window.update_state", "window.close", "window.destroy", "window.move_to_workspace", "workspace.active",
}) do
  hl.on(name, check_soon)
end

-- Omarchy steps each window it opens on Float from the last one it opened, and
-- doesn't know of those let loose: one that opens right over another goes to
-- the first free step (float.lua).
hl.on("window.open", function(window)
  if not window or not window.floating or not has_tag(window, OPENED_TAG) then
    return
  end
  local address = window.address
  hl.timer(function()
    local mine
    for _, w in ipairs(hl.get_windows()) do
      if w.address == address then
        mine = w
      end
    end
    if not mine or not mine.workspace or not mine.workspace.id or not mine.floating then
      return
    end
    for _, w in ipairs(hl.get_workspace_windows(tostring(mine.workspace.id))) do
      if w.address ~= address and w.mapped and w.floating and w.at.x == mine.at.x and w.at.y == mine.at.y then
        _G.better_layouts.float.place(mine)
        return
      end
    end
  end, { type = "oneshot", timeout = 1 })
end)

-- After a config reload, which may have dropped a look.
check_soon()

return M
