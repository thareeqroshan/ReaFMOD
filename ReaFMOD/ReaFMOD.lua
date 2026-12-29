-- @description ReaFMOD
-- @author tRoshan
-- @version 0.4.0
-- @changelog
--   Rows have the same order as in FMOD: an event has sheets, a sheet has tracks, a track has instruments. Every + offers only what comes next
--   Timeline, Parameter Sheet and Action Sheet are rows, and an event can have all of them
--   On a parameter sheet, Position gives every sound its place: $region by its number, $track by its label. Crossfade lets them go on into each other
--   Rows that are added after a render move the sounds to their new sheet, track or instrument, with everything you set on them in FMOD
--   + Add shows only what helps to get the sounds into FMOD. Mixing, effects and modulation are done in FMOD and stay when you render again
--   Tempo Marker also brings the tempo an event starts in
--   FMOD reads only the audio files again that changed, which keeps Perforce and Git quiet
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
--   events, sheets, audio tracks, instruments, markers, loop regions, buses.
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
