-- What + offers depends on what the row already has. Run from the repo: lua tests/unit/menu.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local words = require "words"
local ok, bad = 0, 0
local function case(name, t, rows, want)
  local have, got = {}, {}
  for i, c in ipairs(rows) do have[i] = { t = c:match("^%S+"), v = c:match("^%S+%s(.*)$") or "", rows = {} } end
  for i, m in ipairs(words.menu { t = t, v = "", rows = have }) do got[i] = m.n end
  got = table.concat(got, ", ")
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got  %s\n  want %s"):format(name, got, want)) end
end
local INST = "Single Instrument, Multi Instrument, Scatterer Instrument, Programmer Instrument, "
case("an event", "Event", {}, "Audio Track, " .. INST .. "Parameter Condition, Parameter Sheet, Position, Destination Marker, Loop Region, Tempo Marker, Output Bus, Bank, Only files named")
case("one bus and one bank, but as many tracks as you like", "Event", { "output", "bank", "GroupTrack", "NamedMarker" }, "Audio Track, " .. INST .. "Parameter Condition, Parameter Sheet, Position, Destination Marker, Loop Region, Tempo Marker, Only files named")
case("a track", "GroupTrack", {}, INST .. "Parameter Condition, Parameter Sheet, Position, Volume Automation, Only files named")
case("an instrument", "MultiSound", {}, "Parameter Sheet, Parameter Condition, Position, Loop, Only files named")
case("a place on a sheet can have a crossfade, and needs no Position", "MultiSound", { "sheet RPM = $region" }, "Crossfade, Parameter Condition, Loop, Only files named")
case("all of a sheet cannot", "MultiSound", { "sheet RPM" }, "Parameter Condition, Loop, Only files named")
case("one crossfade", "MultiSound", { "sheet RPM = $region", "crossfade 100" }, "Parameter Condition, Loop, Only files named")
case("a Position is on the Timeline, so there is no sheet", "MultiSound", { "position", "condition" }, "Parameter Condition, Loop, Only files named")
case("a loop region", "LoopRegion", {}, "Parameter Condition")
case("a marker", "NamedMarker", {}, "")
case("a setting", "sheet", {}, "")
for t, k in pairs(words.rows) do for _, x in ipairs(k.add or {}) do if words.rows[x] then ok = ok + 1 else bad = bad + 1 print("FAIL " .. t .. " offers " .. x) end end end
print(ok .. " ok, " .. bad .. " failed")
