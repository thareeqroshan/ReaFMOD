-- @description ReaFMOD
-- @author tRoshan
-- @version 0.4.0
-- @changelog
--   A Parameter Sheet row gives every sound its place: RPM = $region with numbers, Surface = $track with labels. No Position and Length rows needed
--   Crossfade: how far each sound on a parameter sheet goes on into the next one
--   Parameter Sheet can be added to the event or an Audio Track too, and works without an instrument row
--   Fixed: Volume, effects, modulation and automation of an Event row go to the Master track, so a Spatializer makes the event 3D
--   Fixed: an Audio Track with only Event or Snapshot Instruments no longer gets the sounds of the other tracks too
--   Fixed: LFO, AHDSR and Random move the Intensity of a Snapshot Instrument, not that of the event
--   Fixed: instruments inside a Scatterer Instrument are in its playlist, not next to it
--   Fixed: Seek Speed of a parameter is its Seek Speed. Velocity has a row of its own
--   FMOD writes only the audio files again that changed, which keeps Perforce and Git quiet
--   Fixed: a Parameter Condition or Parameter Sheet that is added after a render splits the playlist into one instrument for each value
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
