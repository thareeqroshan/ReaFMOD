-- What + offers depends on what the row already has. Run from the repo: lua tests/unit/menu.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local words = require "words"
local ok, bad = 0, 0
local function case(name, t, rows, want, sheet)
  local have, got = {}, {}
  for i, c in ipairs(rows) do have[i] = { t = c, v = "", rows = {} } end
  for i, m in ipairs(words.menu({ t = t, v = "", rows = have }, sheet and { t = sheet })) do got[i] = m.n end
  got = table.concat(got, ", ")
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got  %s\n  want %s"):format(name, got, want)) end
end
case("an event has sheets", "Event", {}, "Timeline, Parameter Sheet, Action Sheet, Output Bus, Bank, File Filter")
case("one Timeline, one Action Sheet, one bus and one bank, but as many parameter sheets as you like", "Event", { "timeline", "sheet", "ActionSheet", "output", "bank" }, "Parameter Sheet, File Filter")
case("the Timeline has tracks", "timeline", { "GroupTrack" }, "Audio Track, Loop Region, Destination Marker, Tempo Marker, File Filter", "timeline")
case("so does a parameter sheet", "sheet", {}, "Audio Track, Crossfade, File Filter", "sheet")
case("one crossfade", "sheet", { "crossfade" }, "Audio Track, File Filter", "sheet")
case("an Action Sheet has none, only instruments", "ActionSheet", {}, "Single Instrument, Multi Instrument, Programmer Instrument, File Filter", "ActionSheet")
case("a track has instruments", "GroupTrack", {}, "Single Instrument, Multi Instrument, Scatterer Instrument, Programmer Instrument, Volume Automation, File Filter", "timeline")
case("an instrument", "MultiSound", { "condition" }, "Position, Parameter Condition, Loop, File Filter", "sheet")
case("one Position", "MultiSound", { "position", "loop" }, "Parameter Condition, File Filter", "timeline")
case("no place and no condition on an Action Sheet", "MultiSound", {}, "Loop, File Filter", "ActionSheet")
case("a loop region", "LoopRegion", {}, "Parameter Condition", "timeline")
case("a marker", "NamedMarker", {}, "", "timeline")
case("a setting", "position", {}, "", "timeline")
for t, k in pairs(words.rows) do for _, x in ipairs(k.add or {}) do if words.rows[x] then ok = ok + 1 else bad = bad + 1 print("FAIL " .. t .. " offers " .. x) end end end
print(ok .. " ok, " .. bad .. " failed")
