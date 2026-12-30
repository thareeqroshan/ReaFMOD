-- @description ReaFMOD
-- @author tRoshan
-- @version 0.6.1
-- @changelog
--   The list of folders is a tree, as in FMOD's browser: the arrow in front of a folder shows what is in it
--   Dock and Undock at the top right of the window
--   A parameter that is in FMOD already is used where it is, unless you choose a folder. The folder in front of its name shows where that is
--   Long files: ReaFMOD needs almost no memory for them, and shows which file it is at
--   The window looks at FMOD again when you come back to it, and says how many audio files are new or updated
--   Only files that a row uses go into FMOD's Assets, and a file is replaced only when the new one is complete
--   Something you made in FMOD is never deleted or filled with other sounds, also when a row changes from Multi to Single Instrument
--   An audio file you renamed or moved in FMOD is found again
--   Easier to read: colours, notes that are cut off, narrow windows, tracks you removed in FMOD
--   Fixed: Enter took another name or choice than the one you typed
--   Fixed: a row said 0 markers when only the last event had none
--   Fixed: sounds without an end on a parameter sheet that several events use were wrong until the next render
--   Fixed: in projects with more than 100 folders the list showed only the outer ones
--   Fixed: a line in a list could not be read with the mouse on it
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
