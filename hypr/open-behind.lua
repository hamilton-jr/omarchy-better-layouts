-- Open behind: on a workspace where it is on, a new window opens behind the
-- one you're in instead of taking its place. It doesn't get focus, and it
-- stays off the layout's main spot (the first window on an empty workspace has
-- none to open behind, so it gets the focus as usual):
--
--   Stage   it takes the next free thumbnail place (stage.lua places it);
--           with the middle empty, it takes the middle, and the focus
--   Master  it joins the stack; the master stays the master. With the main
--           spot empty, it takes the spot, and the focus
--   Scroll  its column goes before yours, which stays on screen
--   Tile    it takes the right / bottom half of your window's split
--   Float   it opens behind your window
--
-- Dialogs (modal windows, and the file pickers and other portal windows)
-- still open in front, with focus. Each workspace has its own setting, kept
-- in ~/.local/state/hypr-stage/open-behind; better-layouts.lua binds the
-- toggle (SUPER + END by default) to the focused workspace. Picking a layout
-- sets it to the layout's own: on in Master and Stage, off in the others.

local M = {}

local state_dir = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr-stage"
local state_file = state_dir .. "/open-behind"

-- workspace id -> true while open behind is on there
local on = {}
-- workspace id -> its window rule (rules can be turned off, not removed)
local rules = {}

do
  local file = io.open(state_file, "r")
  if file then
    for line in file:lines() do
      local id = tonumber(line:match("^%s*(%d+)%s*$"))
      if id and id > 0 then
        on[id] = true
      end
    end
    file:close()
  end
end

local function save()
  os.execute("mkdir -p '" .. state_dir .. "'")
  local ids = {}
  for id in pairs(on) do
    ids[#ids + 1] = id
  end
  table.sort(ids)
  local file = io.open(state_file, "w")
  if not file then
    return
  end
  for _, id in ipairs(ids) do
    file:write(id, "\n")
  end
  file:close()
end

-- The rule that keeps focus off a new window on the workspace. A named rule
-- is updated in place when it is made again, so one per workspace.
local function set_rule(id, enabled)
  local rule = rules[id]
  if not rule then
    if not enabled then
      return
    end
    rule = hl.window_rule({
      name = "better-layouts-open-behind-" .. id,
      match = {
        workspace = tostring(id),
        modal = false,
        class = "negative:^(xdg-desktop-portal.*)$",
      },
      no_initial_focus = true,
    })
    rules[id] = rule
  end
  rule:set_enabled(enabled)
end

for id in pairs(on) do
  set_rule(id, true)
end

function M.is_on(id)
  return on[id] == true
end

-- Several workspaces at once, id -> on or off (scripts/layout-defaults.sh).
function M.set(wanted)
  for id, value in pairs(wanted) do
    on[id] = value or nil
    set_rule(id, value)
  end
  save()
  hl.dispatch(hl.dsp.event("better-layouts:open-behind"))
end

-- A layout was picked for the workspace (scripts/layout-set.sh): it starts the
-- way that suits it, whatever the layout before it had. In Master and Stage the
-- main window stays where it is when a new one opens; the others open in front.
function M.for_layout(id, layout)
  local wanted = layout == "master" or layout == "stage"
  if M.is_on(id) ~= wanted then
    M.set({ [id] = wanted })
  end
end

-- SUPER + END: switch the focused workspace between the two. Nothing for the
-- scratchpad and other special workspaces.
function M.toggle()
  local ws = hl.get_active_workspace()
  if not ws or ws.special or not ws.id or ws.id <= 0 then
    return
  end
  local id = ws.id
  on[id] = (not on[id]) or nil
  set_rule(id, on[id] == true)
  save()
  hl.dispatch(hl.dsp.event("better-layouts:open-behind"))
end

local function is_tiled(w)
  return w and w.mapped ~= false and not w.floating
end

-- The master before a new window arrives: when a new window takes the
-- master's place, the one that had it is noted and put back.
local master_before = {}

-- Whether it does is Hyprland's master:new_status: "master" (Omarchy's) always,
-- "slave" never, "inherit" when the window you're in is the master.
local function takes_master(active, master)
  local ok, status = pcall(hl.get_config, "master.new_status")
  if ok and status == "slave" then
    return false
  end
  if ok and status == "inherit" then
    return active.address == master
  end
  return true
end

local function biggest_tiled(ws, except)
  local best, best_area
  for _, w in ipairs(hl.get_workspace_windows(tostring(ws.id))) do
    if w.address ~= except and is_tiled(w) and w.size then
      local area = w.size.x * w.size.y
      if not best or area > best_area then
        best, best_area = w, area
      end
    end
  end
  return best
end

hl.on("window.open_early", function(window)
  local ws = window and window.workspace
  if not ws or not on[ws.id] or ws.tiled_layout ~= "master" then
    return
  end
  local master = biggest_tiled(ws, window.address)
  master_before[ws.id] = master and master.address or nil
end)

-- The first window on the workspace in view: nothing there to stay behind, and
-- the rule kept the focus off it. The pointer stays where it is, as when any
-- window opens.
local function focus_first(window, ws)
  local shown = hl.get_active_workspace()
  if not shown or shown.id ~= ws.id then
    return false
  end
  for _, w in ipairs(hl.get_workspace_windows(tostring(ws.id))) do
    if w.address ~= window.address and w.mapped ~= false then
      return false
    end
  end
  _G.better_layouts.minimized.focus_in_place(window.address)
  return true
end

-- Whether the new window took Stage's empty middle, or Master's empty main
-- spot (that window was closed or minimized).
local function took_main(window, ws)
  if ws.tiled_layout == "master" then
    return _G.better_layouts.master.filled(window.address)
  end
  local stage = _G.omarchy_stage
  return stage and stage.middle and stage.middle(ws) == window.address
end

-- With nothing there to stay behind, it gets the focus from the window beside
-- it that had it. Not from a floating window, nor out of view.
local function focus_main(window, ws, active)
  local shown = hl.get_active_workspace()
  if window.floating or (active and active.floating) or not shown or shown.id ~= ws.id or not took_main(window, ws) then
    return false
  end
  _G.better_layouts.minimized.focus_in_place(window.address)
  return true
end

hl.on("window.open", function(window)
  local ws = window and window.workspace
  if not ws or not on[ws.id] then
    return
  end
  local prev_master = master_before[ws.id]
  master_before[ws.id] = nil
  local active = hl.get_active_window()
  if not active and focus_first(window, ws) then
    return
  end
  if focus_main(window, ws, active) then
    return
  end
  -- Focus went to the new window (a dialog) or is on another workspace.
  if not active or active.address == window.address or not active.workspace or active.workspace.id ~= ws.id then
    return
  end

  if window.floating then
    -- Float: back in front goes your window, the new one right behind it.
    if active.floating then
      hl.dispatch(hl.dsp.window.bring_to_top())
    end
    return
  end
  if active.floating then
    return
  end

  if ws.tiled_layout == "scrolling" then
    -- Hyprland put the new column right after yours; swap the two.
    hl.dispatch(hl.dsp.layout("swapcol r"))
  elseif ws.tiled_layout == "master" then
    if prev_master and prev_master ~= window.address and takes_master(active, prev_master) then
      _G.better_layouts.minimized.in_place(
        hl.dsp.window.swap({ window = "address:" .. window.address, target = "address:" .. prev_master })
      )
    end
  end
end)

return M
