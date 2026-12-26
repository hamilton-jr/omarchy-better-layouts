-- Stage: a Stage Manager-style layout for Hyprland, as shipped in Better Layouts
-- (hamilton-jr.better-layouts), a fork of Stage by Sulejman Sarajlija
-- (https://github.com/Sulejman/omarchy-stage, MIT). Changes from Stage are
-- marked "Changed from Stage".
--
-- The window you're using sits alone in the middle of the screen. Every
-- other window on the workspace becomes a thumbnail in columns on the left
-- and right. Thumbnails are as big as the space allows: a few windows get one
-- column of large thumbnails, and more columns appear only when needed.
--
-- Thumbnails keep their spot. Bringing a window into the middle only swaps
-- it with the current middle window; nothing else moves.
--   hover / click a        focus it (it stays where it is)
--   thumbnail
--   ALT + TAB              hold ALT, tap TAB to move the highlight across the
--   ALT + SHIFT + TAB      thumbnails (left side, then right); release ALT
--                          to open it
--   SUPER + arrows         move focus without moving anything (you can type
--                          into a focused thumbnail)
--   SUPER + - / =          widen / narrow the middle window (ALT: a little,
--                          CTRL: a lot); thumbnails resize to use the
--                          space that's left
--
-- The layout cycle (SUPER + L) and the layout menu are Better Layouts' own
-- (better-layouts.lua, scripts/); this file owns the Stage layout, the way into
-- and out of it, and the Master step.
--
-- Inspired by Scott Jenson's talk "Are we really going to use the same Desktop
-- UX forever?" (https://www.youtube.com/watch?v=V7AfAcQwLW0).
--
-- Loaded by better-layouts.lua; see the README for how the plugin loads and
-- removes itself.

-- Loaded once per Hyprland Lua state. A config reload starts a fresh state,
-- so this only stops a second copy (the plugin's service and the hyprland.lua
-- preload) from registering everything twice. The global keeps Stage's name:
-- the stagethumbs plugin calls _G.omarchy_stage.hover.
if _G.omarchy_stage then
  return _G.omarchy_stage
end

local cfg = {
  center_aspect = 1.6, -- preferred width:height of the middle window...
  center_min = 0.40, -- ...but never less than this share of the screen width
  center_max = 0.64, -- ...and never more
  decay = 0.75, -- each thumbnail column further out is this much narrower
  center_step_min = 0.25, -- the middle window can be resized between these shares of the width
  center_step_max = 0.92,

  thumb_opacity = 0.72, -- thumbnails at rest; the selected or hovered one is fully opaque
  select_border = 4, -- border (px) on thumbnails; only the selected one's is visible
  swap_flash_ms = 700, -- both windows of a swap light up this long, so it's clear which two traded places
}

local LAYOUT = "lua:stage"
-- Changed from Stage: the plugin's quiet toggle, so layout changes send no
-- notification.
local PLUGIN_ROOT = (debug.getinfo(1, "S").source:match("^@(.*/)hypr/") or "")
local OMARCHY_TOGGLE = PLUGIN_ROOT .. "scripts/quiet-toggle"
-- Nerd Font md-view_carousel_outline: one window in the middle, others at the
-- sides. Shown like the icons on Omarchy's dwindle/scrolling notifications.
local STAGE_ICON = "\u{F1486}"
local state_home = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local state_dir = state_home .. "/hypr-stage"
local state_file = state_dir .. "/workspaces"
local error_file = state_dir .. "/errors.log"
local mode_state_dir = state_home .. "/omarchy/workspace-layouts"

-- Hyprland shows callback errors only in its error bar, and every config
-- reload clears that. Keep a copy, with a traceback, that survives.
local function guarded(fn)
  return function(...)
    local ok, err = xpcall(fn, debug.traceback, ...)
    if ok then
      return err
    end
    os.execute("mkdir -p '" .. state_dir .. "'")
    local file = io.open(error_file, "a")
    if file then
      file:write(os.date("%Y-%m-%d %H:%M:%S "), tostring(err), "\n\n")
      file:close()
    end
    error(err, 0)
  end
end

-- Focus changes that mean "put this window in the middle". Keyboard
-- navigation (SUPER + arrows), hover, workspace switches and windows closing
-- don't count; the window button's wheel up (or SUPER + ALT + F) takes a
-- thumbnail into the middle explicitly.
--
-- Changed from Stage: Hyprland 0.57 numbers focus reasons as bit flags (see
-- eFocusReason in hyprland/src/desktop/state/FocusState.hpp). The old
-- sequential numbers (3, 5, 8, 9, 16) no longer meant what they said: 8 had
-- become "moved into a group" and 16 a click.
local DELIBERATE = {
  [1 << 2] = true, -- focus dispatcher (window switchers, notifications)
  [1 << 8] = true, -- switch to window (soft)
  [1 << 9] = true, -- switch to window (hard)
  [1 << 16] = true, -- new window
}

-- Changed from Stage: a click on a thumbnail only focuses it; the window
-- button's wheel up (or SUPER + ALT + F) swaps it into the middle (M.to_main).
-- So a click focus (FOCUS_REASON_CLICK, 1 << 4) is not deliberate here.
local function deliberate(reason)
  return type(reason) == "number" and DELIBERATE[reason] == true
end

-- workspace id -> list of window stable_ids. [1] is the window in the
-- middle; [2], [3], ... are thumbnail slots (alternating left and right,
-- inner column first). Windows only change slot when swapped.
--
-- Changed from Stage: a window that closes leaves its slot empty (HOLE), the
-- middle one too, so no other window moves or changes side; a new window
-- takes the first empty slot (the middle first). Empty slots at the end are
-- dropped.
--
-- Changed from Stage: the slots are kept in a state file as well. A layout
-- change on a workspace whose layout Omarchy has saved reloads Hyprland's
-- config, and a reload starts a fresh Lua state; without the file every Stage
-- workspace came back in opening order (the oldest window in the middle), and
-- the window just taken into the middle on entering Stage lost its place.
local slots_file = state_dir .. "/slots"
local slots = {}
local HOLE = "-"

-- The first empty slot (the middle, then the thumbnails), or the end of the
-- list.
local function free_slot(list)
  for k = 1, #list do
    if list[k] == HOLE then
      return k
    end
  end
  return #list + 1
end

local function trim_holes(list)
  while #list > 0 and list[#list] == HOLE do
    table.remove(list)
  end
end

local function slots_text()
  local lines = {}
  for id, list in pairs(slots) do
    if #list > 0 then
      lines[#lines + 1] = id .. " " .. table.concat(list, " ")
    end
  end
  table.sort(lines)
  return table.concat(lines, "\n")
end

do
  local file = io.open(slots_file, "r")
  if file then
    for line in file:lines() do
      local id, rest = line:match("^(%-?%d+)%s+(.+)$")
      if id then
        local list = {}
        for sid in rest:gmatch("%S+") do
          list[#list + 1] = sid
        end
        slots[tonumber(id)] = list
      end
    end
    file:close()
  end
end
local saved_slots = slots_text()

-- Written only when the slots changed since the last write.
local function save_slots()
  local text = slots_text()
  if text == saved_slots then
    return
  end
  local file = io.open(slots_file, "w")
  if not file then
    os.execute("mkdir -p '" .. state_dir .. "'")
    file = io.open(slots_file, "w")
  end
  if file then
    file:write(text, "\n")
    file:close()
    saved_slots = text
  end
end

local function index_of(list, value)
  for i, v in ipairs(list) do
    if v == value then
      return i
    end
  end
end

-- Opening order (stable ids only grow): who takes the middle when the middle
-- window closes, and the slot order when a workspace is first seen.
local function sequence(list)
  local seq = {}
  for i, id in ipairs(list) do
    seq[i] = id
  end
  table.sort(seq)
  return seq
end

-- Bring the window with this id into the middle by swapping it with the
-- current middle window. Unknown windows take a new slot first.
local function swap_in(list, id)
  local j = index_of(list, id)
  if not j then
    list[#list + 1] = id
    j = #list
  end
  list[1], list[j] = list[j], list[1]
end

-- Changed from Stage: the slot each window had when it left, and the one a
-- minimized window coming back is to have again (places.lua).
local left, returning = {}, {}

-- Make the slot list match the windows that are actually there.
local function sync(list, windows, focused_id, ws_id)
  local present = {}
  for _, w in ipairs(windows) do
    present[w.stable_id] = true
  end

  -- Changed from Stage: a window that left leaves its slot empty, the middle
  -- one too, so no other window moves.
  for i = 1, #list do
    if not present[list[i]] then
      if list[i] ~= HOLE then
        left[list[i]] = i
      end
      list[i] = HOLE
    end
  end
  trim_holes(list)

  -- First time this workspace is seen (e.g. after a config reload): the
  -- focused window goes in the middle, the rest in opening order.
  if #list == 0 then
    for _, id in ipairs(sequence((function()
      local ids = {}
      for _, w in ipairs(windows) do
        ids[#ids + 1] = w.stable_id
      end
      return ids
    end)())) do
      list[#list + 1] = id
    end
    if focused_id and index_of(list, focused_id) then
      swap_in(list, focused_id)
    end
    return
  end

  -- Changed from Stage: with open behind on (open-behind.lua), a new window
  -- that didn't take focus takes the first empty slot, left and right in
  -- turn, so it opens where it stays and no window crosses to the other side.
  local behind = ws_id and _G.better_layouts and _G.better_layouts.open_behind
    and _G.better_layouts.open_behind.is_on(ws_id)
  -- Changed from Stage: a new window on the workspace in view goes straight
  -- to the middle, where its focus would bring it anyway, and the middle
  -- window takes the first empty slot: one move, not a thumbnail first and
  -- then a swap.
  local active_ws = hl.get_active_workspace()
  local in_view = ws_id and active_ws and active_ws.id == ws_id
  for _, w in ipairs(windows) do
    if not index_of(list, w.stable_id) then
      local slot = returning[w.stable_id]
      returning[w.stable_id] = nil
      if slot and (slot == 1 or slot > #list or list[slot] == HOLE) then
        for k = #list + 1, slot - 1 do
          list[k] = HOLE
        end
        -- The middle: whichever took it goes back to the slot it left empty.
        if slot == 1 and list[1] and list[1] ~= HOLE then
          list[free_slot(list)] = list[1]
        end
        list[slot] = w.stable_id
      elseif slot then
        list[free_slot(list)] = w.stable_id
      elseif behind and #list >= 2 and w.stable_id ~= focused_id then
        list[free_slot(list)] = w.stable_id
      elseif not behind and in_view and #list >= 1 then
        local k = free_slot(list)
        if k ~= 1 then
          list[k] = list[1]
        end
        list[1] = w.stable_id
      else
        list[free_slot(list)] = w.stable_id
      end
    end
  end
end

local function slots_for(ws_id)
  slots[ws_id] = slots[ws_id] or {}
  return slots[ws_id]
end

-- Changed from Stage: workspace id -> stable_id of the window that takes the middle as
-- the workspace enters Stage (the focused one). Hyprland hands the windows to
-- the layout one at a time, and sync rebuilds the slots on each pass, so every
-- recalculate puts it back in the middle until the change settles.
local want_middle = {}

-- Changed from Stage: the tiled window being dragged (SUPER + drag), as the
-- stagethumbs plugin reports it, or nil. Hyprland floats a dragged window; it
-- keeps its slot meanwhile, shown as a gap (the wallpaper).
local function dragged_address()
  local p = hl.plugin and hl.plugin.stagethumbs
  return p and p.dragging and p.dragging() or nil
end

-- workspace id -> the middle window's column on screen at the last layout
-- ({ x, w }), so a drop can tell the middle from the sides.
local middle_column = {}

-- A slot whose window isn't laid out in this pass (being dragged, or not
-- handed over by Hyprland yet): it keeps its place, empty.
local GAP = { place = function() end }

-- workspace id -> how much wider (+) or narrower (-) than the default the
-- middle window is, as a share of the screen width. Changed with the resize
-- keys and kept in a state file so config reloads don't reset it.
local center_file = state_dir .. "/center"
local center_adjust = {}
do
  local file = io.open(center_file, "r")
  if file then
    for line in file:lines() do
      local id, adjust = line:match("^(%-?%d+)%s+(%-?[%d.e+-]+)$")
      if id then
        center_adjust[tonumber(id)] = tonumber(adjust)
      end
    end
    file:close()
  end
end

local function save_center()
  os.execute("mkdir -p '" .. state_dir .. "'")
  local file = io.open(center_file, "w")
  if not file then
    return
  end
  for id, adjust in pairs(center_adjust) do
    file:write(id, " ", adjust, "\n")
  end
  file:close()
end

local function default_share(area)
  return math.min(cfg.center_max, math.max(cfg.center_min, cfg.center_aspect / (area.w / area.h)))
end

local function center_share(area, ws_id)
  local share = default_share(area) + (center_adjust[ws_id] or 0)
  return math.min(cfg.center_step_max, math.max(cfg.center_step_min, share))
end

-- Width of each side of the middle window.
local function side_geometry(area, ws_id)
  return area.w * (1 - center_share(area, ws_id)) / 2
end

-- Lay out one side's thumbnails, shaped like the middle window (so they are
-- true miniatures of it). Columns get smaller going outward (`decay`), and
-- inner columns fill first, top to bottom; each column is centred vertically.
-- For 1, 2, 3, ... columns, find the biggest inner column that still fits all
-- thumbnails, and keep the column count where that is biggest (fewer unless
-- more are clearly better): a few windows get one column of big thumbnails, and more columns only
-- appear once a column would get too crowded.
-- `inner` is the x of the edge facing the middle; `dir` is -1 (left) or 1.
local function fill_side(targets, area, inner, side_w, dir, aspect)
  local n = #targets
  if n == 0 then
    return
  end

  -- How many thumbnails each of `cols` columns holds when the inner one is w1 wide.
  local function capacities(w1, cols)
    local caps, total, w = {}, 0, w1
    for k = 1, cols do
      caps[k] = math.floor(area.h * aspect / w)
      total = total + caps[k]
      w = w * cfg.decay
    end
    return caps, total
  end

  local best
  for cols = 1, n do
    local span = (1 - cfg.decay ^ cols) / (1 - cfg.decay)
    local hi = math.min(side_w / span, area.h * aspect)
    local _, total = capacities(hi, cols)
    local w1 = hi
    if total < n then
      local lo = 0
      for _ = 1, 40 do
        local mid = (lo + hi) / 2
        if select(2, capacities(mid, cols)) >= n then
          lo = mid
        else
          hi = mid
        end
      end
      w1 = lo
    end
    -- Another column has to be clearly better (5%) to be worth adding.
    if not best or w1 > best.w1 * 1.05 then
      best = { w1 = w1, cols = cols }
    end
  end

  local caps = capacities(best.w1, best.cols)
  local x, i, w = inner, 1, best.w1
  for c = 1, best.cols do
    local count = math.min(caps[c], n - i + 1)
    if c == best.cols then
      count = n - i + 1 -- rounding: the last column takes what's left
    end
    local th = math.min(w / aspect, area.h / math.max(count, 1))
    local tw = th * aspect
    local tx = dir < 0 and (x - tw) or x
    local y = area.y + (area.h - th * count) / 2
    for j = 0, count - 1 do
      targets[i + j]:place({ x = tx, y = y + j * th, w = tw, h = th })
    end
    i = i + count
    x = x + dir * w
    w = w * cfg.decay
  end
end

-- The optional stagethumbs plugin (hypr/stagethumbs) turns
-- thumbnails into real miniatures: the app keeps its full size and is drawn
-- scaled down. Without it, thumbnails are just small windows.
local function thumbs()
  return hl.plugin and hl.plugin.stagethumbs
end

-- Register it on every config run while it is built. hl.plugin.load only adds
-- the path to Hyprland's wanted list; after each run Hyprland loads what is
-- listed and unloads what isn't. Registering it conditionally (e.g. "only if
-- not loaded yet") makes it flip between loaded and unloaded forever, which
-- freezes Hyprland.
--
-- When the Omarchy plugin loads this file at runtime (hyprctl eval), it sets
-- stage_runtime and loads the .so itself with `hyprctl plugin load`, which
-- survives config reloads; hl.plugin.load only takes effect during a config run.
local here = PLUGIN_ROOT .. "hypr/"
local plugin_so = here .. "stagethumbs/stagethumbs.so"
local built = io.open(plugin_so, "r")
if built then
  built:close()
  if not _G.stage_runtime then
    hl.plugin.load(plugin_so)
  end
end

local function show_full(target)
  local p = thumbs()
  local address = target.window and target.window.address
  if p and address then
    p.clear(address)
  end
end

local function show_thumbnail(target, w, h)
  local p = thumbs()
  local address = target.window and target.window.address
  if p and address then
    p.set(address, w, h)
  end
end

-- Changed from Stage: true while a window changes workspace. It is on the new
-- one already but still among the old one's targets, and dropping its
-- thumbnail look makes Hyprland lay the old one out right then: that pass
-- would take the new workspace (a special one has no id) for the old one.
-- Hyprland lays both out once the move is done.
local moving = false

hl.layout.register("stage", {
  recalculate = guarded(function(ctx)
    if #ctx.targets == 0 or moving then
      return
    end

    local windows, by_id, others = {}, {}, {}
    for _, t in ipairs(ctx.targets) do
      local w = t.window
      if w and w.stable_id and w.workspace then
        windows[#windows + 1] = w
        by_id[w.stable_id] = t
      else
        others[#others + 1] = t
      end
    end

    local middle, side = nil, {}
    if #windows > 0 then
      local ws = windows[1].workspace
      local list = slots_for(ws.id)
      local active = hl.get_active_window()
      -- Changed from Stage: Hyprland can hand the windows over one at a time
      -- (entering Stage, after a config reload), so a window missing from
      -- this pass may still be on the workspace. Only windows that left it
      -- give up their slot; the slots of the rest wait for them.
      local all, seen = {}, {}
      local dragged = dragged_address()
      for _, w in ipairs(windows) do
        all[#all + 1] = w
        seen[w.stable_id] = true
      end
      for _, w in ipairs(hl.get_workspace_windows(ws.id > 0 and tostring(ws.id) or ("name:" .. ws.name))) do
        if w.mapped and w.stable_id and not seen[w.stable_id] and (not w.floating or w.address == dragged) then
          all[#all + 1] = w
          seen[w.stable_id] = true
        end
      end
      sync(list, all, active and active.stable_id, ws.id)
      local want = want_middle[ws.id]
      if want and index_of(list, want) then
        swap_in(list, want)
      end
      save_slots()
      middle = by_id[list[1]] or GAP
      for k = 2, #list do
        side[#side + 1] = by_id[list[k]] or GAP
      end
    end
    for _, t in ipairs(others) do
      if middle then
        side[#side + 1] = t
      else
        middle = t
      end
    end

    local area = ctx.area
    if not middle then
      return
    end
    local ws_id = windows[1] and windows[1].workspace.id
    -- Changed from Stage: a window alone keeps to the middle column, as it
    -- will when thumbnails join it, unless "alone_on_main_spot" is false.
    local settings = _G.better_layouts and _G.better_layouts.settings
    if #side == 0 and not (settings and settings.alone_on_main_spot == false) then
      local side_w = side_geometry(area, ws_id)
      local column = { x = area.x + side_w, y = area.y, w = area.w - 2 * side_w, h = area.h }
      if ws_id then
        middle_column[ws_id] = { x = column.x, w = column.w, y = area.y, h = area.h }
      end
      show_full(middle)
      middle:place(column)
      return
    end
    if #side == 0 then
      if ws_id then
        middle_column[ws_id] = { x = area.x, w = area.w, y = area.y, h = area.h }
      end
      show_full(middle)
      middle:place(area)
      return
    end

    local side_w = side_geometry(area, ws_id)
    local mid_w = area.w - 2 * side_w
    if ws_id then
      middle_column[ws_id] = { x = area.x + side_w, w = mid_w, y = area.y, h = area.h }
    end
    if middle then
      show_full(middle)
      middle:place({ x = area.x + side_w, y = area.y, w = mid_w, h = area.h })
    end

    -- Thumbnails are miniatures of how the window looks in the middle at its
    -- default width, so resizing the middle doesn't change their shape.
    local thumb_w = area.w * default_share(area)
    for _, t in ipairs(side) do
      show_thumbnail(t, thumb_w, area.h)
    end

    -- Alternate sides so both stay balanced; slot order fixes the positions.
    local left, right = {}, {}
    for k, t in ipairs(side) do
      local list = k % 2 == 1 and left or right
      list[#list + 1] = t
    end
    local aspect = thumb_w / area.h
    fill_side(left, area, area.x + side_w, side_w, -1, aspect)
    fill_side(right, area, area.x + area.w - side_w, side_w, 1, aspect)
  end),

  layout_msg = function(_, msg)
    if msg ~= "refresh" then
      return "stage: expected refresh"
    end
    return true
  end,
})

-- Persisted list of workspaces in stage mode. Omarchy restores its own
-- dwindle/scrolling choice earlier in the config; this runs later, so stage wins.

local function read_state()
  local set = {}
  local file = io.open(state_file, "r")
  if file then
    for line in file:lines() do
      if line ~= "" then
        set[line] = true
      end
    end
    file:close()
  end
  return set
end

local function write_state(set)
  os.execute("mkdir -p " .. o.shell_quote(state_dir))
  local file = io.open(state_file, "w")
  if not file then
    return
  end
  for ws in pairs(set) do
    file:write(ws, "\n")
  end
  file:close()
end

local function selector(ws)
  return ws.id > 0 and tostring(ws.id) or ("name:" .. ws.name)
end

-- Omarchy loads these files at config startup and uses them to restore each
-- workspace's selected layout. The stock cycle supports only positive IDs.
local function persist_mode(ws, mode)
  local id = tonumber(ws and ws.id)
  if not id or id < 1 or id ~= math.floor(id) then
    return false
  end

  local workspace = tostring(math.floor(id))
  os.execute("mkdir -p " .. o.shell_quote(mode_state_dir))
  local file = io.open(mode_state_dir .. "/" .. workspace .. ".lua", "w")
  if not file then
    return false
  end

  file:write('o.workspace_mode({ workspace = "', workspace, '", mode = "', mode, '" })\n')
  file:close()
  return true
end

for ws in pairs(read_state()) do
  hl.workspace_rule({ workspace = ws, layout = LAYOUT })
end

local function is_stage(ws)
  return ws and not ws.special and ws.tiled_layout == LAYOUT
end

local function tiled_windows(ws)
  local windows = {}
  for _, w in ipairs(hl.get_workspace_windows(selector(ws))) do
    if w.mapped and not w.floating then
      windows[#windows + 1] = w
    end
  end
  return windows
end

-- Layout messages go to whatever layout owns the focused window, so only
-- send one when that is a tiled window on a stage workspace. Anything else
-- would land on dwindle and show up as an error.
local function stage_focused()
  local w = hl.get_active_window()
  if w and w.mapped and not w.floating and is_stage(w.workspace) then
    return w.workspace
  end
end

-- Changed from Stage: thumbnails take focus when the mouse passes over them, like any
-- other window (input:follow_mouse). Upstream blocked that so a click could
-- promote them; promotion is a right click now, so it no longer has to. They carry
-- the "stage-thumb" tag, which the highlight rules below style. The tag itself
-- is the source of truth (it survives config reloads, a Lua table wouldn't);
-- the hover block is always set together with it.
local function has_tag(window, name)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end

local function has_thumb_tag(window)
  return has_tag(window, "stage-thumb")
end

-- window: a window object or an "address:0x..." selector
local function tag_window(window, tag, on)
  hl.dispatch(hl.dsp.window.tag({ window = window, tag = (on and "+" or "-") .. tag }))
end

local function set_thumb(window, is_thumb)
  if not window or not window.stable_id or has_thumb_tag(window) == is_thumb then
    return
  end
  hl.dispatch(hl.dsp.window.set_prop({ window = window, prop = "no_follow_mouse", value = "0" }))
  tag_window(window, "stage-thumb", is_thumb)
  if not is_thumb and has_tag(window, "stage-hover") then
    tag_window(window, "stage-hover", false)
  end
end

local function update_thumbs(ws)
  local list = slots[ws.id] or {}
  for _, w in ipairs(tiled_windows(ws)) do
    set_thumb(w, list[1] ~= w.stable_id)
  end
end

-- Highlighting, all done with tags and window rules: taking a tag off puts the
-- window straight back under Omarchy's own opacity and border rules.
--   stage-thumb  every thumbnail: dimmed unless focused; the focused one (e.g.
--                reached with SUPER + arrows) gets a thick border in the
--                theme's active border colour, the others an invisible one
--   stage-hover  the thumbnail under the mouse: opaque, softer border
--   stage-swap   both windows of a swap, briefly: border in the accent colour.
--                Colour only, so no window changes size (and re-lays out) for it
local function accent(alpha)
  local ok, opt = pcall(hl.get_config, "general.col.active_border")
  local argb = ok and type(opt) == "table" and type(opt.colors) == "table" and opt.colors[1]
  local rgb = type(argb) == "string" and argb:match("^0[xX]%x%x(%x%x%x%x%x%x)$") or "ffffff"
  return "rgba(" .. rgb .. alpha .. ")"
end

o.window({ tag = "stage-thumb" }, {
  opacity = "1.0 " .. cfg.thumb_opacity,
  border_size = cfg.select_border,
  border_color = accent("ff") .. " rgba(00000000)",
})
o.window({ tag = "stage-hover" }, {
  opacity = "1.0 1.0",
  border_color = accent("ff") .. " " .. accent("99"),
})
o.window({ tag = "stage-swap" }, {
  opacity = "1.0 1.0",
  border_color = accent("ff") .. " " .. accent("ff"),
})

-- Flash both windows of a swap. A window flashed again before its last flash
-- ended keeps the newer one; a window that closed meanwhile is skipped.
local flash_gen = {}
local function flash(ws, ids)
  local want = {}
  for _, id in ipairs(ids) do
    want[id] = true
  end
  for _, w in ipairs(tiled_windows(ws)) do
    if want[w.stable_id] then
      local target = "address:" .. w.address
      local gen = (flash_gen[target] or 0) + 1
      flash_gen[target] = gen
      tag_window(target, "stage-swap", true)
      hl.timer(guarded(function()
        if flash_gen[target] == gen then
          flash_gen[target] = nil
          pcall(tag_window, target, "stage-swap", false)
        end
      end), { timeout = cfg.swap_flash_ms, type = "oneshot" })
    end
  end
end

-- swap_in plus the flash, for swaps the user caused
local function swap_and_flash(ws, list, id)
  local old = list[1]
  swap_in(list, id)
  if old and old ~= id and old ~= HOLE then
    flash(ws, { old, id })
  end
end

-- Focus events fire mid-update; act on the next tick, once state has settled.
local pending = false

-- Changed from Stage: tell the shell the windows moved (Hyprland has no event
-- for a layout pass), so Better Layouts' agent badges follow the thumbnails.
local function tell_shell()
  hl.dispatch(hl.dsp.event("better-layouts:layout"))
end

local function relayout_soon()
  if pending then
    return
  end
  pending = true
  hl.timer(guarded(function()
    pending = false
    local ws = stage_focused()
    if ws then
      hl.dispatch(hl.dsp.layout("refresh"))
      tell_shell()
      update_thumbs(ws)
    end
  end), { timeout = 1, type = "oneshot" })
end

-- Set while stage navigation moves focus, so that focus isn't a promotion.
local navigating = false

hl.on("window.active", guarded(function(window, reason)
  if navigating or not window or not window.stable_id or not deliberate(reason) then
    return
  end
  if not is_stage(window.workspace) or window.floating then
    return
  end
  swap_and_flash(window.workspace, slots_for(window.workspace.id), window.stable_id)
  relayout_soon()
end))

hl.on("window.close", guarded(relayout_soon))

-- Changed from Stage: a window that opens without focus (open behind) gets no
-- focus event, so its thumbnail look is set here.
hl.on("window.open", guarded(function(window)
  if window and is_stage(window.workspace) then
    relayout_soon()
  end
end))

-- Changed from Stage: as a new window takes the middle, the windows already
-- there go to their places at once (the middle one to its thumbnail slot, a
-- column making room), without sliding and shrinking across the screen; only
-- the new window animates, as it opens.
hl.on("window.open_early", guarded(function(window)
  local ws = window and window.workspace
  if not ws or window.floating or not is_stage(ws) then
    return
  end
  local active_ws = hl.get_active_workspace()
  local behind = _G.better_layouts and _G.better_layouts.open_behind
    and _G.better_layouts.open_behind.is_on(ws.id)
  if behind or not active_ws or active_ws.id ~= ws.id then
    return
  end
  local jumping = {}
  for _, w in ipairs(tiled_windows(ws)) do
    if w.address ~= window.address then
      jumping[#jumping + 1] = w.address
      local target = "address:" .. w.address
      hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = target }))
      hl.timer(guarded(function()
        hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = target }))
      end), { type = "oneshot", timeout = 600 })
    end
  end
  -- Their window buttons go along at once too (WindowButtons.qml).
  if #jumping > 0 then
    hl.dispatch(hl.dsp.event("better-layouts:jump " .. table.concat(jumping, ",")))
  end
end))

hl.on("window.destroy", guarded(function(window)
  show_full({ window = window })
end))

-- A thumbnail moved to a non-stage workspace becomes a normal window again.
-- After a config reload, bring tags in line with the current slots.
hl.timer(guarded(function()
  local ws = hl.get_active_workspace()
  if is_stage(ws) then
    if stage_focused() then
      hl.dispatch(hl.dsp.layout("refresh"))
      tell_shell()
    end
    update_thumbs(ws)
    -- A reload mid-flash would strand the swap highlight.
    for _, w in ipairs(tiled_windows(ws)) do
      if has_tag(w, "stage-swap") then
        tag_window(w, "stage-swap", false)
      end
    end
  end
  -- Changed from Stage: thumbnails made before hover focus was allowed still carry
  -- no_follow_mouse; give them follow-mouse back.
  for _, w in ipairs(hl.get_windows()) do
    if has_thumb_tag(w) then
      hl.dispatch(hl.dsp.window.set_prop({ window = "address:" .. w.address, prop = "no_follow_mouse", value = "0" }))
    end
  end
end), { timeout = 200, type = "oneshot" })

hl.on("window.move_to_workspace", guarded(function(window)
  if window and not is_stage(window.workspace) then
    moving = true
    local ok, err = pcall(set_thumb, window, false)
    moving = false
    show_full({ window = window })
    if not ok then
      error(err, 0)
    end
  end
end))

-- A thumbnail let loose (SUPER + T, the window button's right click) is a
-- plain window again: full size, and without the thumbnail's tag, so it isn't
-- dimmed or bordered as one. Tiled again on a Stage workspace, the tags are
-- set anew (a thumbnail again, unless it's the middle).
-- The event comes mid-change; the rest waits a tick.
hl.on("window.update_state", guarded(function(window, state)
  if not window or type(state) ~= "table" or state.float == nil then
    return
  end
  local tiled_again = state.float == false
  local address = window.address
  hl.timer(guarded(function()
    local w
    for _, x in ipairs(hl.get_windows()) do
      if x.address == address then
        w = x
      end
    end
    if not w then
      return
    end
    if tiled_again then
      if is_stage(w.workspace) then
        update_thumbs(w.workspace)
        relayout_soon()
      end
    elseif w.floating and has_thumb_tag(w) then
      set_thumb(w, false)
      show_full({ window = w })
    end
  end), { timeout = 1, type = "oneshot" })
end))


local M = {}

-- For a dropped window (float.lua): what focus() focuses, it doesn't promote,
-- so a window dropped on a side stays there.
function M.without_promoting(focus)
  navigating = true
  local ok, err = pcall(focus)
  navigating = false
  if not ok then
    error(err, 0)
  end
end

-- Swap the focused thumbnail into the middle.
function M.promote()
  local w = hl.get_active_window()
  local ws = stage_focused()
  if w and ws and w.stable_id then
    swap_and_flash(ws, slots_for(ws.id), w.stable_id)
    relayout_soon()
  end
end

-- dwindle -> floating -> scrolling -> stage -> master -> dwindle
-- Changed from Stage: the big window is the middle one in Stage and
-- the master in Master.
--  * Changing layout on a workspace: the focused window, the one being worked
--    on, takes the big spot as Stage or Master begins, and keeps focus.
--  * Switching to a Stage or Master workspace: focus goes to its big window.
-- Layout changes apply after the current call returns, and Stage's slots fill
-- only when it lays out, so what needs the new layout runs on the next tick.

-- Before Stage lays out: the focused window takes the middle slot.
local function stage_take_middle(ws)
  local w = hl.get_active_window()
  if w and w.stable_id and w.workspace and w.workspace.id == ws.id then
    want_middle[ws.id] = w.stable_id
    swap_in(slots_for(ws.id), w.stable_id)
    -- The reload that this layout change sets off starts a fresh Lua state;
    -- the saved slots carry the choice over.
    save_slots()
  end
end

-- Once Stage has laid out: tag the thumbnails from the filled slots (sooner,
-- every window, the middle one too, would be marked as one) and, with
-- focus_middle, focus the middle window. That focus is no promotion.
local function stage_settle(focus_middle)
  local ws = hl.get_active_workspace()
  if ws then
    want_middle[ws.id] = nil
  end
  if not is_stage(ws) then
    return
  end
  local id = (slots[ws.id] or {})[1]
  local active = hl.get_active_window()
  for _, w in ipairs(tiled_windows(ws)) do
    if focus_middle and w.stable_id == id and not (active and active.address == w.address) then
      navigating = true
      hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
      navigating = false
    end
  end
  update_thumbs(ws)
end

local function soon(fn)
  hl.timer(guarded(fn), { timeout = 1, type = "oneshot" })
end

-- Where Master's empty main spot is, or nil (master.lua).
local function master_empty(ws)
  local master = _G.better_layouts and _G.better_layouts.master
  return master and master.empty(ws)
end

-- Master: the focused window becomes the master and keeps focus. focusmaster
-- tells which window is the master now; swapwithmaster, from the focused
-- window, puts it there ("master" leaves focus on it). A floating window or
-- none focused leaves Master as it laid out.
function M.promote_master()
  local ws = hl.get_active_workspace()
  if not ws or ws.special or ws.tiled_layout ~= "master" then
    return
  end
  local f = hl.get_active_window()
  if not f or f.floating or not f.workspace or f.workspace.id ~= ws.id then
    return
  end
  if master_empty(ws) then
    _G.better_layouts.master.take(f.address)
    return
  end
  hl.dispatch(hl.dsp.layout("focusmaster master"))
  local m = hl.get_active_window()
  if m and m.address ~= f.address then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. f.address }))
    hl.dispatch(hl.dsp.layout("swapwithmaster master"))
  end
end

-- Switching workspaces focuses with FOCUS_REASON_WORKSPACE_CHANGE (1 << 11);
-- a window picked some other way (Alt+Tab, the dock, a click) keeps focus.
-- Hyprland restores the workspace's last focus first (a workspace change) and
-- then focuses the picked window, so act only if no focus came after it.
local WORKSPACE_CHANGE = 1 << 11
local focus_count = 0
hl.on("window.active", guarded(function(_, reason)
  focus_count = focus_count + 1
  if type(reason) ~= "number" or reason & WORKSPACE_CHANGE == 0 then
    return
  end
  local mine = focus_count
  soon(function()
    if focus_count ~= mine then
      return
    end
    local ws = hl.get_active_workspace()
    if not ws or ws.special then
      return
    end
    if is_stage(ws) then
      stage_settle(true)
    elseif ws.tiled_layout == "master" and not master_empty(ws) then
      hl.dispatch(hl.dsp.layout("focusmaster master"))
    end
  end)
end))

-- Changed from Stage: Omarchy's floating mode keeps the tiled layout underneath, so a
-- workspace floated from scrolling still reports scrolling. Read the saved mode
-- the way omarchy-hyprland-workspace-layout-current does, so SUPER + L goes
-- floating -> scrolling there instead of jumping to stage.
local function omarchy_floating(ws)
  if not ws or ws.id < 1 then
    return false
  end
  local function saved(name, pattern)
    local file = io.open(mode_state_dir .. "/" .. name .. ".lua", "r")
    if not file then
      return nil
    end
    local mode = (file:read("a") or ""):match(pattern)
    file:close()
    return mode
  end
  local mode = saved(tostring(math.floor(ws.id)), 'mode = "(%a+)"') or saved("default", 'default = "(%a+)"')
  return mode == "floating"
end

function M.cycle()
  local ws = hl.get_active_workspace()
  if not ws or ws.special then
    return
  end

  local set = read_state()
  local key = selector(ws)

  if ws.tiled_layout == "scrolling" and not omarchy_floating(ws) then
    set[key] = true
    write_state(set)
    stage_take_middle(ws)
    hl.workspace_rule({ workspace = key, layout = LAYOUT })
    -- Changed from Stage: no "layout set to stage" notification.
    soon(function() stage_settle(false) end)
    return
  end

  if ws.tiled_layout == LAYOUT then
    -- Named workspaces are not supported by Omarchy's saved-layout cycle.
    -- Keep the old behavior there rather than dropping their Stage state.
    if ws.id <= 0 then
      return
    end

    -- Leave Stage and enter Hyprland's native Master layout. Save the Omarchy
    -- mode too, so the next press and a config reload both see Master.
    set[key] = nil
    write_state(set)
    for _, w in ipairs(tiled_windows(ws)) do
      set_thumb(w, false)
      show_full({ window = w })
    end

    o.workspace_mode({ workspace = key, mode = "master" })
    local saved = persist_mode(ws, "master")
    hl.exec_cmd("omarchy-shell -q omarchy.workspaces refresh")
    hl.exec_cmd("omarchy-shell -q omarchy.dock refresh")
    soon(M.promote_master)
    -- Changed from Stage: only the warning is still sent.
    if not saved then
      hl.exec_cmd("omarchy-notification-send -g " .. STAGE_ICON .. " 'Master is active but could not be saved'")
    end
    return
  end

  -- From dwindle, floating, or master, Omarchy's toggle does the rest.
  hl.exec_cmd(OMARCHY_TOGGLE)
end

-- Changed from Stage: enter Stage straight from any layout (floating, dwindle, master),
-- for the layout menu and cycle. M.cycle only enters it from scrolling, so
-- the menu used to switch to scrolling first and the windows animated twice.
-- Hyprland applies layout changes once this call returns, so the scrolling set
-- here (which also ends Omarchy's floating mode and is what gets saved) is never
-- drawn: the windows animate once, into Stage.
-- With "unsaved" the caller saves the layout (auto-float.lua): saving it
-- reloads the config.
function M.enter_stage(unsaved)
  local ws = hl.get_active_workspace()
  if not ws or ws.special or ws.id <= 0 then
    return false
  end
  if ws.tiled_layout == LAYOUT then
    return true
  end

  local key = selector(ws)
  o.workspace_mode({ workspace = key, mode = "scrolling" })
  if not unsaved then
    persist_mode(ws, "scrolling")
  end

  local set = read_state()
  set[key] = true
  write_state(set)
  stage_take_middle(ws)
  hl.workspace_rule({ workspace = key, layout = LAYOUT })
  soon(function() stage_settle(false) end)
  return true
end

-- Changed from Stage: leave Stage straight for another layout (Omarchy's names:
-- dwindle, scrolling, master or floating), in one call so the windows move
-- once. Going through Master first (the cycle's way out) moved them twice.
-- The thumbnails are turned back into plain windows first. For floating, Omarchy
-- reads every window's spot before floating any of them, so the arrangement is
-- kept: the middle window floats big in the middle and the thumbnails small at
-- the sides; the tiled layout underneath becomes scrolling, Stage's own way in,
-- so nothing reports Stage any more. Into a tiled layout the focused window
-- then takes that layout's main spot, as on every layout change.
function M.leave_stage(mode)
  local ws = hl.get_active_workspace()
  if not is_stage(ws) or ws.id <= 0 then
    return false
  end
  if mode ~= "dwindle" and mode ~= "scrolling" and mode ~= "master" and mode ~= "floating" then
    return false
  end

  local key = selector(ws)
  local set = read_state()
  set[key] = nil
  write_state(set)
  want_middle[ws.id] = nil
  for _, w in ipairs(tiled_windows(ws)) do
    set_thumb(w, false)
    show_full({ window = w })
  end

  o.workspace_mode({ workspace = key, mode = mode })
  if mode == "floating" then
    hl.workspace_rule({ workspace = key, layout = "scrolling" })
  end
  persist_mode(ws, mode)
  hl.exec_cmd("omarchy-shell -q omarchy.workspaces refresh")
  hl.exec_cmd("omarchy-shell -q omarchy.dock refresh")

  if mode == "master" then
    soon(M.promote_master)
  elseif mode ~= "floating" then
    soon(function()
      if _G.better_layouts and _G.better_layouts.promote then
        _G.better_layouts.promote()
      end
    end)
  end
  return true
end

function M.float_in_place()
  return M.leave_stage("floating")
end

-- Hyprland's own directional focus only links windows whose edges touch,
-- which thumbnails separated by gaps never do. On stage workspaces pick the
-- nearest window in that direction instead; elsewhere keep the normal focus.
local DIRECTIONS = {
  l = { x = -1, y = 0 },
  r = { x = 1, y = 0 },
  u = { x = 0, y = -1 },
  d = { x = 0, y = 1 },
}

local function centre(w)
  return w.at.x + w.size.x / 2, w.at.y + w.size.y / 2
end

-- The window next to `current` in direction `dir` on a Stage workspace: only
-- windows within ~60 degrees of straight ahead, the closest first.
local function neighbour(ws, current, dir)
  local cx, cy = centre(current)
  local v = DIRECTIONS[dir]
  local best, best_score
  for _, w in ipairs(tiled_windows(ws)) do
    if w.stable_id ~= current.stable_id then
      local x, y = centre(w)
      local along = (x - cx) * v.x + (y - cy) * v.y
      local across = math.abs((x - cx) * v.y + (y - cy) * v.x)
      if along > 1 and across <= 2 * along then
        local score = along + 2 * across
        if not best_score or score < best_score then
          best, best_score = w, score
        end
      end
    end
  end
  return best
end

function M.focus(dir)
  return function()
    local ws = stage_focused()
    if not ws then
      -- Changed from Stage: keyboard navigation never promotes, also from a floating
      -- window onto a Stage workspace (a dispatched focus now counts).
      navigating = true
      hl.dispatch(hl.dsp.focus({ direction = dir }))
      navigating = false
      return
    end

    local current = hl.get_active_window()
    local best = current and neighbour(ws, current, dir)
    if best then
      navigating = true
      hl.dispatch(hl.dsp.focus({ window = best }))
      navigating = false
    end
  end
end

-- Changed from Stage: SUPER + SHIFT + arrows move the focused window on a
-- Stage workspace: it swaps places with the window next to it that way, and
-- keeps the focus. From the middle, SUPER + SHIFT + LEFT sends it to the
-- nearest left thumbnail's slot (that thumbnail takes the middle); from a left
-- thumbnail, RIGHT brings it back to the middle and LEFT moves it outward.
-- Elsewhere, Omarchy's own swap (default/hypr/bindings/tiling.lua).
function M.swap(dir)
  return function()
    local ws = stage_focused()
    local current = hl.get_active_window()
    -- Master: toward the empty main spot, the window goes there.
    local spot = current and not current.floating and master_empty(current.workspace)
    if spot and current.at and current.size then
      local at, size = current.at, current.size
      if dir == "l" and spot.x + spot.w <= at.x + 1 or dir == "r" and spot.x >= at.x + size.x - 1
        or dir == "u" and spot.y + spot.h <= at.y + 1 or dir == "d" and spot.y >= at.y + size.y - 1 then
        _G.better_layouts.master.take(current.address)
        return
      end
    end
    if not ws or not current or current.floating or not current.stable_id then
      hl.dispatch(hl.dsp.window.swap({ direction = dir }))
      return
    end
    local other = neighbour(ws, current, dir)
    if not other then
      return
    end
    local list = slots_for(ws.id)
    local i, j = index_of(list, current.stable_id), index_of(list, other.stable_id)
    if not i or not j then
      return
    end
    list[i], list[j] = list[j], list[i]
    flash(ws, { current.stable_id, other.stable_id })
    relayout_soon()
  end
end

-- Alt+Tab on a stage workspace is a switcher: while ALT is held, each TAB
-- moves the highlight (keyboard focus, which gives the thumbnail its border)
-- to the next thumbnail in screen order: the whole left side first (inner
-- column top to bottom, then the outer ones), then the right side the same
-- way. SHIFT goes backwards.
-- Releasing ALT opens the highlighted window into the middle (one swap).
-- A release bind can't see that (the TAB presses in between cancel it), so
-- the stagethumbs plugin watches for the ALT release and calls tab_commit.
-- Without the plugin, the window opens shortly after the last TAB instead.
-- Elsewhere, Omarchy's own Alt+Tab.
local switching = nil -- { ws = workspace id, p = position in the order } while ALT is held
local switch_gen = 0 -- for the no-plugin fallback timer

-- Slot indices in switcher order. Slots alternate sides (2 left, 3 right,
-- 4 left, ...) and each side fills its inner column first.
local function switch_order(n)
  local order = {}
  for start = 2, 3 do
    for k = start, n, 2 do
      order[#order + 1] = k
    end
  end
  return order
end

function M.tab(step)
  return function()
    local ws = stage_focused()
    if not ws then
      hl.dispatch(hl.dsp.window.cycle_next({ next = step > 0 }))
      hl.dispatch(hl.dsp.window.bring_to_top())
      return
    end

    local list = slots_for(ws.id)
    local windows = tiled_windows(ws)
    local active = hl.get_active_window()
    sync(list, windows, active and active.stable_id)
    local n = #list
    if n < 2 then
      return
    end

    local order = switch_order(n)
    if not switching or switching.ws ~= ws.id then
      switching = { ws = ws.id, p = step > 0 and 0 or #order + 1 }
    end
    local p = switching.p + step
    if p > #order then
      p = 1
    elseif p < 1 then
      p = #order
    end
    switching.p = p
    local k = order[p]

    for _, w in ipairs(windows) do
      if w.stable_id == list[k] then
        navigating = true
        hl.dispatch(hl.dsp.focus({ window = w }))
        navigating = false
        break
      end
    end

    local plugin = thumbs()
    if plugin and plugin.watch_alt then
      plugin.watch_alt()
    else
      switch_gen = switch_gen + 1
      local gen = switch_gen
      hl.timer(guarded(function()
        if gen == switch_gen then
          M.tab_commit()
        end
      end), { timeout = 800, type = "oneshot" })
    end
  end
end

-- ALT released: open the highlighted thumbnail.
function M.tab_commit()
  local sw = switching
  switching = nil
  local ws = sw and stage_focused()
  if not ws or ws.id ~= sw.ws then
    return
  end
  local w = hl.get_active_window()
  local list = slots_for(ws.id)
  if w and w.stable_id and list[1] ~= w.stable_id then
    swap_and_flash(ws, list, w.stable_id)
    relayout_soon()
  end
end

-- Omarchy's horizontal resize keys. On a stage workspace they widen or narrow
-- the middle window (kept centred); elsewhere they resize as usual.
function M.resize(dx)
  return function()
    local ws = stage_focused()
    if not ws then
      hl.dispatch(hl.dsp.window.resize({ x = dx, y = 0, relative = true }))
      return
    end

    local mon = ws.monitor
    local width = mon and (mon.width / mon.scale) or 1920
    -- Omarchy's "expand" is a negative x; widen by that much on each side.
    local share = default_share({ w = width, h = mon and (mon.height / mon.scale) or 1080 })
    local adjust = (center_adjust[ws.id] or 0) - 2 * dx / width
    -- clamp so repeated presses past a limit don't pile up
    adjust = math.min(cfg.center_step_max - share, math.max(cfg.center_step_min - share, adjust))
    center_adjust[ws.id] = adjust
    save_center()
    hl.dispatch(hl.dsp.layout("refresh"))
    tell_shell()
  end
end

-- The window with this address ("0x..."), as the stagethumbs plugin names it.
local function window_at_address(address)
  for _, w in ipairs(hl.get_windows()) do
    if w.address == address then
      return w
    end
  end
end

-- Changed from Stage: SUPER + right drag (Omarchy's mouse resize) on a stage
-- workspace widens or narrows the middle column, kept centred, by the same
-- setting as the resize keys. The stagethumbs plugin reports the sideways
-- motion. A thumbnail dragged towards the middle narrows it; the middle
-- window dragged towards a side widens it (which side: the half it was taken
-- by). The column edge follows the pointer; up and down do nothing.
function M.resize_drag(address, dx, grab_x, done)
  local w = window_at_address(address)
  local ws = w and w.workspace
  if not ws or not w.stable_id or not is_stage(ws) then
    return
  end
  local column = middle_column[ws.id]
  if not column then
    return
  end
  local edge -- how far each edge of the middle column moves outward
  if slots_for(ws.id)[1] == w.stable_id then
    edge = grab_x >= column.x + column.w / 2 and dx or -dx
  else
    local cx = centre(w)
    edge = cx < column.x and -dx or dx
  end
  local mon = ws.monitor
  local width = mon and (mon.width / mon.scale) or 1920
  local share = default_share({ w = width, h = mon and (mon.height / mon.scale) or 1080 })
  local adjust = (center_adjust[ws.id] or 0) + 2 * edge / width
  adjust = math.min(cfg.center_step_max - share, math.max(cfg.center_step_min - share, adjust))
  if adjust ~= center_adjust[ws.id] then
    center_adjust[ws.id] = adjust
    hl.dispatch(hl.dsp.layout("refresh"))
    tell_shell()
  end
  if done then
    save_center()
  end
end

-- Called by the stagethumbs plugin when the pointer moves onto a thumbnail
-- (its address) or off all of them (""). Hyprland has no hover event for Lua.
-- Every window on the workspace is brought in line, so a highlight left over
-- from before a config reload is cleared too.
-- The window buttons' maximize (through _G.better_layouts.to_main): a
-- thumbnail takes the middle, as with a right click, and a window in Master
-- becomes the master, as promote_master does; either gets the focus. True
-- when it moved; false for the middle window or the master, which
-- hypr/float.lua then maximizes as before.
function M.to_main(w)
  local ws = w and w.workspace
  if not ws or w.floating or not w.stable_id then
    return false
  end
  if is_stage(ws) then
    local list = slots_for(ws.id)
    if list[1] == nil or list[1] == w.stable_id then
      return false
    end
    swap_and_flash(ws, list, w.stable_id)
    navigating = true
    hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
    navigating = false
    relayout_soon()
    return true
  end
  if ws.special or ws.tiled_layout ~= "master" then
    return false
  end
  hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
  if master_empty(ws) then
    return _G.better_layouts.master.take(w.address)
  end
  hl.dispatch(hl.dsp.layout("focusmaster master"))
  local m = hl.get_active_window()
  if not m or m.address == w.address then
    return false
  end
  hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
  hl.dispatch(hl.dsp.layout("swapwithmaster master"))
  return true
end

-- Changed from Stage: dragging a window with SUPER + mouse. The stagethumbs
-- plugin tells which window is being dragged and reports the drop. A Stage workspace has three
-- drop areas: the middle column, and the thumbnails on the left and on the
-- right. Dropped in the middle, the window takes the middle; dropped on a
-- side, it swaps places with the thumbnail there, or with the nearest one on
-- that side. x, y: the dragged window's middle (main.cpp, dropPoint). Either way it swaps with the window whose
-- slot it takes, so nothing else moves.
function M.drop(address, x, y)
  local w = window_at_address(address)
  if not w or not w.stable_id then
    return
  end
  local ws = w.workspace
  if not ws or w.floating or not is_stage(ws) then
    relayout_soon()
    return
  end
  local list = slots_for(ws.id)
  local from = index_of(list, w.stable_id)
  local column = middle_column[ws.id]
  local to
  local function under(o)
    return x >= o.at.x and x < o.at.x + o.size.x and y >= o.at.y and y < o.at.y + o.size.y
  end
  if from and column then
    if under(w) then
      -- Dropped back on its own slot: it stays.
      to = from
    elseif x >= column.x and x < column.x + column.w then
      to = 1
    else
      local left = x < column.x
      local best, best_d
      for _, o in ipairs(tiled_windows(ws)) do
        local k = index_of(list, o.stable_id)
        local cx, cy = centre(o)
        if k and k > 1 and o.stable_id ~= w.stable_id and (cx < column.x) == left then
          local d = under(o) and -1 or ((cx - x) ^ 2 + (cy - y) ^ 2)
          if not best_d or d < best_d then
            best, best_d = k, d
          end
        end
      end
      to = best
    end
  end
  if from and to and from ~= to then
    local other = list[to]
    list[from], list[to] = list[to], list[from]
    flash(ws, { w.stable_id, other })
  end
  relayout_soon()
end

-- A drag began: what the plugin needs to mark, while it lasts, the place the
-- window would take, by the same rules as M.drop above: the middle column, the
-- middle's box (none when it is the window dragged), then each thumbnail's.
function M.drop_zones(address)
  local plugin = hl.plugin and hl.plugin.stagethumbs
  local dragged = window_at_address(address)
  local ws = dragged and dragged.workspace
  local column = ws and is_stage(ws) and middle_column[ws.id]
  if not column or not column.h or not (plugin and plugin.zones) then
    return
  end
  local list = slots_for(ws.id)
  local mid = index_of(list, dragged.stable_id) ~= 1 and { x = column.x, y = column.y, w = column.w, h = column.h } or nil
  local thumbs = {}
  for _, o in ipairs(tiled_windows(ws)) do
    local k = index_of(list, o.stable_id)
    if k and o.stable_id ~= dragged.stable_id then
      if k == 1 then
        mid = { x = o.at.x, y = o.at.y, w = o.size.x, h = o.size.y }
      else
        for _, n in ipairs({ o.at.x, o.at.y, o.size.x, o.size.y }) do
          thumbs[#thumbs + 1] = n
        end
      end
    end
  end
  mid = mid or { x = 0, y = 0, w = 0, h = 0 }
  plugin.zones(address, column.x, column.w, mid.x, mid.y, mid.w, mid.h, table.unpack(thumbs))
end

function M.hover(address)
  local ws = hl.get_active_workspace()
  if not is_stage(ws) then
    return
  end
  for _, w in ipairs(tiled_windows(ws)) do
    local want = address ~= "" and w.address == address and has_thumb_tag(w)
    if has_tag(w, "stage-hover") ~= want then
      tag_window(w, "stage-hover", want)
    end
  end
end

-- Changed from Stage: SUPER + L and SUPER + ALT + L are Better Layouts' layout
-- cycle (better-layouts.lua), in its menu's order (Float, Master, Scroll, Stage,
-- Tile). M.cycle stays for its fallbacks.


for _, k in ipairs({
  { "SUPER", -100, 100, "" },
  { "SUPER + ALT", -25, 25, " a little" },
  { "SUPER + CTRL", -300, 300, " a lot" },
}) do
  hl.unbind(k[1] .. " + code:20")
  hl.unbind(k[1] .. " + code:21")
  o.bind(k[1] .. " + code:20", "Expand window left" .. k[4], guarded(M.resize(k[2])))
  o.bind(k[1] .. " + code:21", "Shrink window left" .. k[4], guarded(M.resize(k[3])))
end

hl.unbind("ALT + TAB")
hl.unbind("ALT + SHIFT + TAB")
o.bind("ALT + TAB", "Focus on next window", guarded(M.tab(1)))
o.bind("ALT + SHIFT + TAB", "Focus on previous window", guarded(M.tab(-1)))

for key, dir in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
  local name = ({ l = "left", r = "right", u = "above", d = "below" })[dir]
  hl.unbind("SUPER + " .. key)
  o.bind("SUPER + " .. key, "Focus on " .. name .. " window", guarded(M.focus(dir)))
end

for key, dir in pairs({ LEFT = "l", RIGHT = "r", UP = "u", DOWN = "d" }) do
  local name = ({ l = "to the left", r = "to the right", u = "up", d = "down" })[dir]
  hl.unbind("SUPER + SHIFT + " .. key)
  o.bind("SUPER + SHIFT + " .. key, "Swap window " .. name, guarded(M.swap(dir)))
end

-- Changed from Stage: for places.lua and the windows it brings back.
function M.slot_left(id)
  return left[id]
end

function M.give_slot(id, slot)
  returning[id] = slot
end

-- The workspace in view, if on Stage, laid out again in a moment, with the
-- thumbnails' look.
M.relayout = relayout_soon

-- The address of the window in the middle of a Stage workspace, or nil.
function M.middle(ws)
  local id = is_stage(ws) and slots_for(ws.id)[1]
  for _, w in ipairs(id and tiled_windows(ws) or {}) do
    if w.stable_id == id then
      return w.address
    end
  end
end

_G.omarchy_stage = M
return M
