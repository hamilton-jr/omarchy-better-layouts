-- Run from ~/.config/hypr/hyprland.lua on every config run, by the one line
-- Better Layouts adds there:
--   pcall(dofile, os.getenv("HOME") .. "/.config/omarchy/plugins/hamilton-jr.better-layouts/hypr/preload.lua") -- better-layouts:preload
--
-- Why: every layout change saves the workspace's layout in a file Hyprland
-- watches, and Hyprland then reloads its config, which starts a fresh Lua
-- state without the Stage layout. Loaded only by the shell, Stage comes back
-- some 150 ms later, and Stage workspaces flash to another layout meanwhile.
-- Loaded here, it is part of every config run.
--
-- It loads nothing while the plugin is not enabled in the shell, and the
-- pcall skips it once the plugin is gone. The plugin takes the line out when
-- it is disabled or removed, and uninstall.sh does too.

local home = os.getenv("HOME")
local shell = io.open(home .. "/.config/omarchy/shell.json", "r")
if not shell then
  return
end
local enabled = shell:read("a"):find('"hamilton-jr.better-layouts"', 1, true)
shell:close()
if not enabled then
  return
end

-- The service loads the thumbnails .so with `hyprctl plugin load`, which
-- outlives config reloads; stage.lua must not register it a second time.
_G.stage_runtime = true
local here = debug.getinfo(1, "S").source:match("^@(.*/)")
local ok, err = pcall(dofile, here .. "better-layouts.lua")
if not ok then
  hl.exec_cmd("notify-send -a 'Better Layouts' -h 'string:omarchy-glyph:\u{F0574}' 'Better Layouts' " .. o.shell_quote("Could not load: " .. tostring(err)))
end
