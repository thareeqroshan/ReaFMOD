-- @description ReaFMOD
-- @author tRoshan
-- @version 0.2.0
-- @changelog
--   New: Event Folder, where your events go in FMOD. Type it or choose a folder from your project
--   New: "In FMOD" shows the events in their folders
--   New: a green dot and the name of the FMOD project it is connected to
--   Fixed: + Add stayed empty when FMOD opened a project after ReaFMOD was started
--   + Add shows its list right away
-- @links
--   Tutorials https://github.com/thareeqroshan/ReaFMOD/blob/main/docs/README.md
--   GitHub https://github.com/thareeqroshan/ReaFMOD
-- @screenshot https://github.com/thareeqroshan/ReaFMOD/raw/main/docs/images/layers.png
-- @about
--   # ReaFMOD
--
--   Render from REAPER straight into FMOD Studio events.
--
--   REAPER's render settings decide which files exist. Wildcards decide where they go in FMOD:
--   events, audio tracks, instruments, markers, loop regions, parameters, buses.
--
--   ## Before you start
--
--   1. Install **ReaImGui** from ReaPack too, then restart REAPER.
--   2. Open your project in FMOD Studio. From FMOD Studio 2.03.14 on, turn on **Preferences > Interface > Enable Script Server** and restart FMOD Studio.
--   3. Run **ReaFMOD** from REAPER's action list.
--
--   The **?** button in the window opens the tutorials.
-- @provides
--   lib/*.lua
--   lib/*.eel
--   lib/*.js

local dir = debug.getinfo(1, "S").source:match("@(.*[\\/])")
package.path = dir .. "lib/?.lua;" .. package.path

if not reaper.ImGui_GetBuiltinPath then
  local text = "ReaFMOD needs one more thing: ReaImGui, which draws its window.\n\n"
  if reaper.ReaPack_BrowsePackages then
    reaper.MB(text .. "ReaPack opens now and shows it. Right-click \"ReaImGui: ReaScript binding for Dear ImGui\", choose Install, press Apply, and restart REAPER.", "ReaFMOD", 0)
    reaper.ReaPack_BrowsePackages("ReaImGui")
  else
    reaper.MB(text .. "Install ReaPack from reapack.com first, then ReaImGui from Extensions > ReaPack > Browse packages.", "ReaFMOD", 0)
  end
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
