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

-- A config reload (each layout change makes one, on any workspace) drops the
-- workspaces' layouts for a moment: the windows go through Tile, and Master
-- takes them back with the last one as the main window. The main window, or its
-- empty spot, and the order of the stack are noted as the old config goes, and
-- put back while the new one loads, so nothing is seen moving.
--
-- One line a workspace: its id, the main window's address or "-", and the
-- stack's from top to bottom.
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
local function put_back(id, noted)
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
  local noted = {}
  for line in file and file:lines() or function() end do
    local id, rest = line:match("^(%d+) (.+)$")
    if id then
      noted[id] = {}
      for address in rest:gmatch("%S+") do
        table.insert(noted[id], address)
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
      local fine, done = pcall(put_back, id, list)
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
