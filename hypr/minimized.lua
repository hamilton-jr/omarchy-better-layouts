-- Where minimized windows wait. Omarchy keeps them on special:minimized, and
-- its dock shows every window there. With "dock_launcher" on (the dock only
-- launches apps) they wait on a special workspace of Better Layouts' own
-- instead, which the dock leaves out: loose ones as bubbles (MinimizedShelf.qml),
-- tiled ones out of sight, with a dot on the bar button (BarWidget.qml).
-- Turned off, they all go back to Omarchy's.
--
-- Minimizing itself stays Omarchy's: a window that arrives on
-- special:minimized is moved on from there. One without the tag that tells
-- its workspace (omarchy-minimized-from-<id>) stays, as only the dock could
-- bring it back.

local M = { launcher = false }

local DOCK = "special:minimized"
local OWN = "special:better-layouts-minimized"

function M.is(window)
  local name = window and window.workspace and window.workspace.name
  return name == DOCK or name == OWN
end

local function has_origin(window)
  for _, tag in ipairs(type(window.tags) == "table" and window.tags or {}) do
    if tag:match("^omarchy%-minimized%-from%-%d+%*?$") then
      return true
    end
  end
  return false
end

local function settle()
  local from, to = OWN, DOCK
  if M.launcher then
    from, to = DOCK, OWN
  end
  for _, w in ipairs(hl.get_windows()) do
    if w.workspace and w.workspace.name == from and (not M.launcher or has_origin(w)) then
      hl.dispatch(hl.dsp.window.move({ workspace = to, follow = false, window = "address:" .. w.address }))
    end
  end
end

function M.set(on)
  M.launcher = on and true or false
  settle()
end

-- The event comes mid-change; the move waits a tick.
hl.on("window.move_to_workspace", function(window)
  if M.launcher and window and window.workspace and window.workspace.name == DOCK then
    hl.timer(settle, { type = "oneshot", timeout = 1 })
  end
end)

return M
