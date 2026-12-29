-- What + offers depends on what the row already has. Run from the repo: lua tests/unit/menu.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local words = require "words"
local ok, bad = 0, 0
local function s(k, moves) return { k, "", "", moves or false } end
local PARAMETER = { inside = { "Automator", "SnapshotProperty" }, links = {}, set = { s "note", s "color", s "name", s "parameterType", s "minimum", s "maximum", s "enumerationLabels", s "isGlobal", s "isReadOnly", s "isHeld", s "initialValue", s "velocity", s "seekSpeed", s "cursorPosition", s "isExposedRecursively" } }
local INSTRUMENT = { inside = { "ParameterCondition", "LFOModulator" }, links = { { "parameter", "ParameterProxy" } }, set = { s("volume", true), s("pitch", true), s "start", s "looping" } }
local function case(name, type, kind, menu, rows, want)
  local have, got = {}, {}
  for i, t in ipairs(rows) do have[i] = { t = t:match("^%S+"), v = t:match("^%S+%s(.*)$") or "" } end
  for i, m in ipairs(words.menu(type, kind, menu, have)) do got[i] = m.n end
  got = table.concat(got, ", ")
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got  %s\n  want %s"):format(name, got, want)) end
end
for _, t in ipairs { "ParameterProxy", "ParameterPreset" } do
  case("new", t, "other", PARAMETER, {}, "Labels, Minimum, Maximum, Initial Value, Seek Speed, Global, Hold Value, Parameter Type, Read-only, Only files named, Velocity")
  case("labels", t, "other", PARAMETER, { "set:enumerationLabels" }, "Initial Value, Global, Hold Value, Read-only, Seek Speed, Only files named, Velocity")
  case("minimum", t, "other", PARAMETER, { "set:minimum" }, "Maximum, Initial Value, Seek Speed, Global, Hold Value, Parameter Type, Read-only, Labels, Only files named, Velocity")
  case("both", t, "other", PARAMETER, { "set:minimum", "set:maximum" }, "Initial Value, Seek Speed, Global, Hold Value, Parameter Type, Read-only, Labels, Only files named, Velocity")
end
case("instrument", "MultiSound", "inst", INSTRUMENT, {}, "Parameter Sheet, Position, Volume, Pitch, Parameter Condition, Volume Automation, Loop, LFO, Only files named, Pitch Automation")
case("a setting is there once, the rest as often as you like", "MultiSound", "inst", INSTRUMENT, { "set:start", "link:parameter", "ParameterCondition", "auto:volume", "LFOModulator", "only" }, "Volume, Pitch, Parameter Condition, Volume Automation, Loop, LFO, Only files named, Pitch Automation")
case("a place on a sheet can have a crossfade", "MultiSound", "inst", INSTRUMENT, { "set:start", "link:parameter RPM = $region" }, "Crossfade, Volume, Pitch, Parameter Condition, Volume Automation, Loop, LFO, Only files named, Pitch Automation")
case("once", "MultiSound", "inst", INSTRUMENT, { "set:start", "link:parameter RPM = $region", "crossfade 100" }, "Volume, Pitch, Parameter Condition, Volume Automation, Loop, LFO, Only files named, Pitch Automation")
case("a track", "GroupTrack", "track", { set = { s "volume" } }, {}, "Parameter Condition, Parameter Sheet, Volume, Position, Only files named")
print(ok .. " ok, " .. bad .. " failed")
