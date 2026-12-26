-- Layout Master's empty main spot. Once the main window leaves (closed,
-- minimized, let loose, moved away) its spot stays empty, as Stage's middle
-- does, until a window comes to the workspace or one of the stack is taken
-- there. The stagethumbs plugin keeps it so (main.cpp, "Master"); these ask it
-- about the spot. Without the plugin they say there is none, and Master works
-- as Hyprland has it: the first window of the stack becomes the main one.

local M = {}

local function ask(name, ...)
  local plugin = hl.plugin and hl.plugin.stagethumbs
  if plugin and plugin[name] then
    return plugin[name](...)
  end
end

-- Where the empty main spot of a workspace is ({ x, y, w, h }), or nil when a
-- window is there, or the layout isn't Master.
function M.empty(ws)
  if not ws or ws.special or not ws.id or ws.tiled_layout ~= "master" then
    return nil
  end
  local x, y, w, h = ask("master_empty", ws.id)
  return x and { x = x, y = y, w = w, h = h } or nil
end

-- A window of the stack takes the empty main spot. Returns whether it did.
function M.take(address)
  return ask("master_main", address, true) == true
end

-- The main window joins the stack, at its end, and leaves its spot empty.
function M.leave(address)
  return ask("master_main", address, false) == true
end

-- Whether the window, the last one to come to a Master workspace, found the
-- main spot empty and took it.
function M.filled(address)
  return ask("master_filled", address) == true
end

-- Whether the window, the last one taken out of a Master workspace, was the
-- main one there; nil when another was, or it is back.
function M.was_main(address)
  return ask("master_left", address)
end

-- The main window's width set by hand (a drag, the resize keys), a workspace,
-- as a share of the room; kept as Stage keeps its middle's (stage.lua), also
-- after logout. The plugin tells of each change.
local state_dir = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr-stage"
local share_file = state_dir .. "/master"
local shares = {}
do
  local file = io.open(share_file, "r")
  for line in file and file:lines() or function() end do
    local id, share = line:match("^(%d+)%s+([%d.]+)$")
    if id then
      shares[tonumber(id)] = tonumber(share)
    end
  end
  if file then
    file:close()
  end
end

function M.keep_share(id, share)
  shares[id] = share
  local file = io.open(share_file, "w")
  if not file then
    os.execute("mkdir -p '" .. state_dir .. "'")
    file = io.open(share_file, "w")
  end
  if file then
    for ws, value in pairs(shares) do
      file:write(string.format("%d %.5f\n", ws, value))
    end
    file:close()
  end
end

-- The stack's heights set by hand. Hyprland keeps them with the places, not
-- the windows: windows that swap places don't take them along, and the others
-- share the room of one that leaves in proportion. What it forgets is kept
-- here: a window that is back from the minimized ones (places.lua) or from
-- floating (float.lua) has its height again, and the stack has its heights
-- again after a config reload and on going back to Master (layout-set.sh).

-- The addresses of a workspace's stack, from top to bottom, with the share of
-- the height of each, and whether the shares are uneven: set by hand.
local function stack(id)
  local list, share, least, most = {}, {}, 1, 0
  local told = table.pack(ask("master_stack", tonumber(id)))
  for i = 1, told.n - 1, 2 do
    list[#list + 1] = told[i]
    share[told[i]] = told[i + 1]
    least, most = math.min(least, told[i + 1]), math.max(most, told[i + 1])
  end
  return list, share, most - least > 0.005
end

-- What the heights of a workspace's stack are, for M.settle_heights later.
function M.heights(id)
  local _, share, uneven = stack(id)
  return { share = share, uneven = uneven }
end

-- The stack a window is in, as each one's share of the height, by address;
-- nil when it isn't in one with others. Hyprland tells of a move before it
-- takes the window out, so a window that is leaving is still counted.
function M.stack_with(window, id)
  local list, share = stack(id)
  return #list > 1 and share[window.address] and share or nil
end

-- A window came to the stack that had these heights (M.heights). It is as high
-- next to the others as in the stack it left (`left`, M.stack_with), whatever
-- came or went since; without one it gets an even share. The others keep
-- theirs, in proportion.
function M.settle_heights(id, before, address, left)
  local list = stack(id)
  if #list < 2 or not before.uneven and not left then
    return
  end
  local shares, total, was, is, mine = {}, 0, 0, 0, nil
  for i, a in ipairs(list) do
    if a == address then
      mine = i
    else
      shares[i] = before.share[a] or 1 / #list
      total = total + shares[i]
      if left and left[a] then
        was, is = was + left[a], is + shares[i]
      end
    end
  end
  if mine then
    shares[mine] = was > 0 and left[address] and left[address] / was * is or total / (#list - 1)
  end
  ask("master_heights", tonumber(id), table.unpack(shares))
end

-- Heights put away for later in a file, as a config reload may come between:
-- the stack a window let loose was in (M.stack_with), by its address, and those
-- of workspaces that went to another layout, by id, from top to bottom.
local away_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-master-heights"
local put_away = {}
do
  local file = io.open(away_file, "r")
  for line in file and file:lines() or function() end do
    local key, rest = line:match("^(%S+) (.+)$")
    if key then
      put_away[key] = {}
      for word in rest:gmatch("%S+") do
        local address, share = word:match("^(.-):(.+)$")
        put_away[key][address or #put_away[key] + 1] = tonumber(share or word)
      end
    end
  end
  if file then
    file:close()
  end
end

local function put(key, shares)
  if not shares and not put_away[key] then
    return
  end
  put_away[key] = shares
  local file = io.open(away_file, "w")
  if file then
    for k, list in pairs(put_away) do
      local words = { k }
      for i, share in pairs(list) do
        if type(i) == "string" then
          words[#words + 1] = string.format("%s:%.5f", i, share)
        end
      end
      for _, share in ipairs(list) do
        words[#words + 1] = string.format("%.5f", share)
      end
      file:write(table.concat(words, " "), "\n")
    end
    file:close()
  end
end

-- A tiled window is about to float.
function M.note_loose(window)
  local ws = window.workspace
  put(window.address, ws and not ws.special and ws.tiled_layout == "master" and M.stack_with(window, ws.id) or nil)
end

-- And to tile again: before, and once it is in its place.
local before_tiling
function M.before_tile(ws)
  before_tiling = ws and not ws.special and ws.tiled_layout == "master" and { id = ws.id, heights = M.heights(ws.id) } or nil
end

function M.tiled_again(window)
  local before, left = before_tiling, put_away[window.address]
  before_tiling = nil
  put(window.address, nil)
  if before and window.workspace and window.workspace.id == before.id then
    M.settle_heights(before.id, before.heights, window.address, left)
  end
end

hl.on("window.destroy", function(window)
  if window then
    put(window.address, nil)
  end
end)

-- The focused workspace is about to change layout.
function M.release()
  local ws = hl.get_active_workspace()
  if not ws or ws.special or ws.tiled_layout ~= "master" then
    return
  end
  local list, share, uneven = stack(ws.id)
  -- None there: all of them float (Float), and the heights are away already.
  if #list == 0 then
    return
  end
  for i, address in ipairs(list) do
    list[i] = share[address]
  end
  put(tostring(ws.id), uneven and list or nil)
end

-- Back in Master. The heights are the places': with as many windows in the
-- stack as then, it has them again. False while the layout isn't on yet.
function M.again(id)
  local shares = put_away[tostring(id)]
  if not shares then
    return true
  end
  for _, ws in ipairs(hl.get_workspaces()) do
    if ws.id == id and ws.tiled_layout ~= "master" then
      return false
    end
  end
  put(tostring(id), nil)
  ask("master_heights", id, table.unpack(shares)) -- not with another number of windows
  return true
end

-- A config reload (each layout change makes one, on any workspace) drops the
-- workspaces' layouts for a moment: the windows go through Tile, and Master
-- takes them back with the last one as the main window. The main window, or its
-- empty spot, and the order of the stack and its heights are noted as the old
-- config goes, and put back while the new one loads, so nothing is seen moving.
--
-- One line a workspace: its id, the main window's address or "-", and the
-- stack's from top to bottom, each with its share of the height when set by
-- hand (<address>:<share>).
local order_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/better-layouts-master-order"

local function in_order(id)
  local list = {}
  for _, w in ipairs(hl.get_workspace_windows(id)) do
    if w.mapped and not w.floating and w.at then
      list[#list + 1] = { address = w.address, x = w.at.x, y = w.at.y }
    end
  end
  table.sort(list, function(a, b)
    if a.x ~= b.x then
      return a.x < b.x
    end
    return a.y < b.y
  end)
  for i, w in ipairs(list) do
    list[i] = w.address
  end
  return list
end

hl.on("config.unload", function()
  local all = hl.get_workspaces()
  if #all == 0 then
    return -- Hyprland only checking the config
  end
  local lines = {}
  for _, ws in ipairs(all) do
    if not ws.special and ws.id and ws.id > 0 and ws.tiled_layout == "master" then
      local list = in_order(tostring(ws.id))
      if M.empty(ws) then
        table.insert(list, 1, "-")
      end
      local _, share, uneven = stack(ws.id)
      for i, address in ipairs(uneven and list or {}) do
        if share[address] then
          list[i] = string.format("%s:%.5f", address, share[address])
        end
      end
      if #list > 1 then
        lines[#lines + 1] = ws.id .. " " .. table.concat(list, " ")
      end
    end
  end
  local file = io.open(order_file, "w")
  if file then
    file:write(table.concat(lines, "\n"), "\n")
    file:close()
  end
end)

-- True once done: Master is on there, or has been given up on.
local function put_back(id, noted, heights)
  local found
  for _, ws in ipairs(hl.get_workspaces()) do
    if not ws.special and tostring(ws.id) == id then
      found = ws
    end
  end
  if not found then
    return true
  end
  if found.tiled_layout ~= "master" then
    return false
  end
  local now = in_order(id)
  if noted[1] == "-" and now[1] and not M.empty(found) and M.leave(now[1]) then
    now = in_order(id)
  end
  local here, wanted = {}, {}
  for _, address in ipairs(now) do
    here[address] = true
  end
  for _, address in ipairs(noted) do
    if here[address] then
      wanted[#wanted + 1] = address
      here[address] = nil
    end
  end
  for _, address in ipairs(now) do
    if here[address] then
      wanted[#wanted + 1] = address
    end
  end
  for i, address in ipairs(wanted) do
    for k = i + 1, now[i] ~= address and #now or 0 do
      if now[k] == address then
        _G.better_layouts.minimized.in_place(hl.dsp.window.swap({ window = "address:" .. address, target = "address:" .. now[i] }))
        now[i], now[k] = now[k], now[i]
        break
      end
    end
  end
  M.settle_heights(id, heights)
  return true
end

-- Called at the very end of the plugin's load (better-layouts.lua).
function M.loaded()
  local ok, all = pcall(hl.get_workspaces)
  if not ok or #all == 0 then
    return -- Hyprland only checking the config, or just starting
  end
  for id, share in pairs(shares) do
    ask("master_share", id, share)
  end
  local file = io.open(order_file, "r")
  local noted, heights = {}, {}
  for line in file and file:lines() or function() end do
    local id, rest = line:match("^(%d+) (.+)$")
    if id then
      noted[id], heights[id] = {}, { share = {} }
      for word in rest:gmatch("%S+") do
        local address, share = word:match("^(.-):(.+)$")
        table.insert(noted[id], address or word)
        if address then
          heights[id].share[address] = tonumber(share)
          heights[id].uneven = true
        end
      end
    end
  end
  if file then
    file:close()
    os.remove(order_file)
  end
  local tries = 0
  local function try()
    tries = tries + 1
    for id, list in pairs(noted) do
      local fine, done = pcall(put_back, id, list, heights[id])
      if not fine then
        print("better-layouts master: " .. tostring(done))
      end
      if not fine or done then
        noted[id] = nil
      end
    end
    if next(noted) and tries < 20 then
      hl.timer(try, { timeout = 25, type = "oneshot" })
    end
  end
  if next(noted) then
    try()
  end
end

return M
