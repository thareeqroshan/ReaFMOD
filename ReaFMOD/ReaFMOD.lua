-- @description ReaFMOD
-- @author tRoshan
-- @version 0.3.0
-- @changelog
--   Fewer rows: a Parameter Condition such as Surface = $track makes the parameter with its labels, and a parameter sheet its range
--   Every box has a list that fits it: what is in your FMOD project, and wildcards with what they give. Text and wildcards can be mixed
--   + Add also finds buses, banks, events and parameters in your FMOD project by their name
--   Preview says for every line if it is New, Updated or No change, and what will be different
--   A row that cannot work turns red and says why, before you render
--   Audio Tracks keep their timing from REAPER without a Position row. Setups you already have stay as they are
--   Output Bus, Bank and Tag rows make what is not there yet
--   Another text in an Audio Track or instrument row renames what it made, and so does another name of a region or marker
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
--   **Help** in the window opens the tutorials.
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
