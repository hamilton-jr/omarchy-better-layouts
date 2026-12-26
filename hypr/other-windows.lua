-- Act on every window of the current workspace except the focused one:
--
--   close_others       close them
--   minimize_others    minimize them, with Omarchy's own minimize
--   restore_minimized  bring back every window minimized from this workspace
--                      (by minimize_others or any other way)
--
-- None of them does anything when the focus is not on the current workspace
-- (e.g. the scratchpad), so a whole workspace is never emptied by accident.
-- better-layouts.lua binds them to keys; scripts can call them too:
--   hyprctl dispatch '_G.better_layouts.other_windows.close()'

-- The focused window and the others on its workspace, or nil.
local function others()
  local keep = hl.get_active_window()
  local ws = hl.get_active_workspace()
  if not keep or not ws or not keep.workspace or keep.workspace.id ~= ws.id or ws.id <= 0 then
    return nil
  end
  local list = {}
  for _, w in ipairs(hl.get_workspace_windows(tostring(ws.id))) do
    if w.mapped and w.address ~= keep.address then
      list[#list + 1] = w
    end
  end
  return keep, list
end

local function close_others()
  local _, list = others()
  for _, w in ipairs(list or {}) do
    hl.dispatch(hl.dsp.window.close({ window = "address:" .. w.address }))
  end
end

-- Omarchy's minimize tags a window with the workspace it came from
-- (omarchy-minimized-from-<id>); that is how restore_minimized finds what to
-- bring back.
local MINIMIZED_FROM = "omarchy-minimized-from-"

local function has_tag(window, name)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end

-- Omarchy's own minimize, one window at a time, so each one can also be
-- brought back alone. Focus goes back to the kept window at the end.
local function minimize_others()
  local keep, list = others()
  if not keep or #list == 0 then
    return
  end
  local steps = {}
  for _, w in ipairs(list) do
    steps[#steps + 1] = "omarchy-hyprland-window-minimize " .. w.address
  end
  steps[#steps + 1] = "hyprctl dispatch 'hl.dsp.focus({ window = \"address:" .. keep.address .. "\" })' >/dev/null"
  hl.exec_cmd(table.concat(steps, "; "))
end

-- Bring back every window minimized from this workspace, without moving the
-- focus; with nothing focused, the one of them used last gets it (on Stage, the
-- one in the middle). Windows minimized from other workspaces stay minimized. A floating one
-- comes back where it was, or in the middle when part of it would be off the
-- screen.
local function restore_minimized()
  local ws = hl.get_active_workspace()
  local active = hl.get_active_window()
  if not ws or ws.id <= 0 or (active and active.workspace and active.workspace.id ~= ws.id) then
    return
  end
  local last
  local tiled = {}
  for _, w in ipairs(hl.get_windows()) do
    if _G.better_layouts.minimized.is(w) and has_tag(w, MINIMIZED_FROM .. ws.id) then
      if w.floating then
        _G.better_layouts.auto_float.carry(w, tostring(ws.id))
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(ws.id), follow = false, window = "address:" .. w.address }))
        _G.better_layouts.float.keep_on_screen("address:" .. w.address)
      else
        tiled[#tiled + 1] = w
      end
      if not last or (w.focus_history_id or 0) < last.used then
        last = { address = w.address, used = w.focus_history_id or 0 }
      end
    end
  end
  if not last then
    return
  end
  -- The tiled ones where they were (places.lua); then the focus, once they are
  -- in place: one that came back under the pointer may have taken it.
  _G.better_layouts.places.back(tiled, function()
    hl.timer(function()
      local shown = hl.get_active_workspace()
      if not shown or shown.id ~= ws.id then
        return
      end
      if active then
        _G.better_layouts.minimized.focus_in_place(active.address)
        return
      end
      -- On Stage the one in the middle: a thumbnail would take its place.
      local middle = #tiled > 0 and _G.omarchy_stage and _G.omarchy_stage.middle(shown)
      _G.better_layouts.minimized.focus_in_place(middle or last.address)
      local now = hl.get_active_window()
      if now and now.address == last.address and now.floating then
        hl.dispatch(hl.dsp.window.bring_to_top())
      end
    end, { type = "oneshot", timeout = 30 })
  end)
end

return { close = close_others, minimize = minimize_others, restore = restore_minimized }
