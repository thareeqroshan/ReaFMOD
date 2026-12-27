-- @description ReaFMOD: render from REAPER straight into FMOD Studio events
-- @version 0.1.0
-- @about
--   # ReaFMOD
--   REAPER's render settings decide which files exist, and wildcards decide where they go in FMOD Studio:
--   events, audio tracks, instruments, markers, loop regions, parameters and settings.
-- @provides
--   [nomain] lib/*.lua
--   [nomain] lib/*.eel
--   [nomain] lib/*.js

local dir = debug.getinfo(1, "S").source:match("@(.*[\\/])")
package.path = dir .. "lib/?.lua;" .. package.path

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB("ReaFMOD needs the ReaImGui extension.\n\nInstall it with Extensions > ReaPack > Browse packages, search for ReaImGui, then restart REAPER.", "ReaFMOD", 0)
  if reaper.ReaPack_BrowsePackages then reaper.ReaPack_BrowsePackages("ReaImGui") end
  return
end

local core, ui = require "core", require "ui"
core.start()
reaper.atexit(core.stop)

local function loop()
  core.update()
  if ui.frame() then reaper.defer(loop) end
end
reaper.defer(loop)
