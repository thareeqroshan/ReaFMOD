-- What the list under a box offers. Run from the repo: lua tests/unit/list.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local L = require "list"
local ok, bad = 0, 0
local files = {} for _, t in ipairs { "grass", "stone", "wood", "mud" } do for n = 1, 2 do files[#files + 1] = { w = { ["$track"] = t, ["$region"] = "step", ["$regionnumber"] = "0" .. n } } end end
local WILD = { "$track", "$region", "$regionnumber" }
local PARAMETERS = { { n = "Surface", h = "grass, stone", l = { "grass", "stone" } }, { n = "Speed", h = "0 to 10" }, { n = "RPM", h = "1000 to 9000" } }
local function case(name, t, v, q, env, want)
  env.files, env.wild = env.files or files, env.wild or WILD
  local o = {}
  for _, s in ipairs(L.list({ t = t, v = v }, q, env)) do
    if s.says then o[#o + 1] = "!" .. s.says end
    if s.title then o[#o + 1] = "[" .. s.title .. "]" end
    for _, x in ipairs(s.gives or {}) do o[#o + 1] = x.n .. "=" .. x.s end
    for _, x in ipairs(s.items or {}) do o[#o + 1] = x.label .. (x.text ~= x.label and " -> " .. x.text .. (x.more and "…" or "") or "") .. (x.hint ~= "" and " (" .. x.hint .. ")" or "") end
    if s.rest then o[#o + 1] = "+" .. s.rest end
  end
  local got = table.concat(o, "\n    ")
  want = table.concat(want, "\n    ")
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got\n    %s\n  want\n    %s"):format(name, got, want)) end
end
local tracks = function() return { names = { { n = "grass" }, { n = "stone" } }, new = true, title = "Audio Tracks in Footsteps" } end
case("just opened", "GroupTrack", "x", nil, tracks(), { "[Audio Tracks in Footsteps]", "grass", "stone", "[From REAPER]", "$track (grass, stone, wood, …)", "$region (step)", "$regionnumber (01, 02)" })
case("part of a name", "GroupTrack", "gr", "gr", tracks(), { "[Audio Tracks in Footsteps]", "grass", "New: gr -> gr" })
case("the whole name", "GroupTrack", "Grass", "Grass", { names = { { n = "grass" } }, new = true, title = "In FMOD", wild = {} }, { "[In FMOD]", "grass" })
case("text before a wildcard", "GroupTrack", "Step-", "Step-", tracks(), { "New: Step- -> Step-", "[From REAPER]", "Step-$track (Step-grass, Step-stone, Step-wood, …)", "Step-$region (Step-step)", "Step-$regionnumber (Step-01, Step-02)" })
case("part of a wildcard", "GroupTrack", "$re", "$re", tracks(), { "[From REAPER]", "$region (step)", "$regionnumber (01, 02)" })
local gives = { { n = "grass-7", s = "New" }, { n = "stone", s = "in FMOD" } }
local env = tracks() env.gives = gives case("a finished text", "GroupTrack", "$track-7", "$track-7", env, { "[Gives]", "grass-7=New", "stone=in FMOD" })
env = tracks() env.gives = gives case("$region is one, and could go on", "GroupTrack", "$region", "$region", env, { "[Gives]", "grass-7=New", "stone=in FMOD", "[From REAPER]", "$regionnumber (01, 02)" })
env = tracks() env.why = "REAPER has no $foo." case("not a wildcard", "GroupTrack", "$foo", "$foo", env, { "!REAPER has no $foo." })
local params = function() return { names = PARAMETERS, new = true, title = "Parameters in FMOD" } end
case("a condition starts with a parameter", "ParameterCondition", "", nil, { names = PARAMETERS, new = true, title = "Parameters in FMOD", wild = {} }, { "[Parameters in FMOD]", "Surface -> Surface = … (grass, stone)", "Speed -> Speed = … (0 to 10)", "RPM -> RPM = … (1000 to 9000)" })
case("part of a parameter", "ParameterCondition", "sp", "sp", { names = PARAMETERS, new = true, title = "Parameters in FMOD", wild = {} }, { "[Parameters in FMOD]", "Speed -> Speed = … (0 to 10)", "New: sp -> sp = … (makes a new parameter)" })
case("then a value", "ParameterCondition", "Surface = ", "Surface = ", params(), { "[From REAPER]", "$track -> Surface = $track (grass, stone, wood, …)", "$region -> Surface = $region (step)", "$regionnumber -> Surface = $regionnumber (01, 02)", "[Labels of Surface in FMOD]", "grass -> Surface = grass", "stone -> Surface = stone" })
case("opened again: other values", "ParameterCondition", "Surface = grass", nil, { names = PARAMETERS, new = true, wild = {} }, { "[Labels of Surface in FMOD]", "grass -> Surface = grass", "stone -> Surface = stone" })
case("a new value", "ParameterCondition", "Surface = sn", "Surface = sn", { names = PARAMETERS, new = true, wild = {} }, { "New: sn -> Surface = sn" })
case("a parameter sheet starts with a parameter too", "link:parameter", "rp", "rp", { names = PARAMETERS, new = true, title = "Parameters in FMOD", wild = {} }, { "[Parameters in FMOD]", "RPM -> RPM = … (1000 to 9000)", "New: rp -> rp = … (makes a new parameter)" })
case("then a place, or all of it", "link:parameter", "RPM = ", "RPM = ", { names = PARAMETERS, new = true, wild = { "$regionnumber" } }, { "[From REAPER]", "$regionnumber -> RPM = $regionnumber (01, 02)", "Whole range -> RPM (every sound covers all of it)" })
case("a label", "link:parameter", "Surface = gr", "Surface = gr", { names = PARAMETERS, new = true, wild = {} }, { "[Labels of Surface in FMOD]", "grass -> Surface = grass", "New: gr -> Surface = gr" })
case("the next label", "set:enumerationLabels", "grass, st", "grass, st", { names = PARAMETERS, new = true, parameter = "Surface", wild = {} }, { "[Labels of Surface in FMOD]", "stone -> grass, stone", "New: st -> grass, st" })
case("opened again: what it gives, then other names", "GroupTrack", "$track", nil, (function() local e = tracks() e.gives = {} for i = 1, 7 do e.gives[i] = { n = "t" .. i, s = "new" } end return e end)(), { "[Gives]", "t1=new", "t2=new", "t3=new", "t4=new", "+3 more", "[Audio Tracks in Footsteps]", "grass", "stone", "[From REAPER]", "$track (grass, stone, wood, …)", "$region (step)", "$regionnumber (01, 02)" })
case("one bank for each track, so not $regionnumber", "link:banks", "", nil, { names = { { n = "Player" } }, new = true, title = "Banks in FMOD", single = { { files[1], files[2] }, { files[3], files[4] } } }, { "[Banks in FMOD]", "Player", "[From REAPER]", "$track (grass, stone, wood, …)", "$region (step)" })
case("a number after a number is no wildcard", "set:maxVoices", "3", "3", { number = true }, {})
case("no names for on or off", "set:looping", "", nil, { yesno = true, title = "Loop" }, { "[Loop]", "on", "off" })
case("a number offers numbers", "set:volume", "", nil, { number = true }, { "[From REAPER]", "$regionnumber (01, 02)" })
case("a typed number is just that", "set:volume", "-6", "-6", { number = true, wild = {} }, {})
case("Position", "set:start", "", nil, { number = true, special = { { "$position", "same as in the region" }, { "$start", "same as in the project" } } }, { "[From REAPER]", "$position (same as in the region)", "$start (same as in the project)", "$regionnumber (01, 02)" })
case("on or off", "set:looping", "", nil, { yesno = true, wild = {}, title = "Loop" }, { "[Loop]", "on", "off" })
case("an event that has to be there", "EventSound", "xy", "xy", { names = { { n = "kick" } }, new = false, wild = {} }, { '!FMOD has nothing called "xy".' })
case("regions", "LoopRegion", "", nil, { files = {}, markers = { { name = "Calm", number = 1, region = true }, { name = "hit", number = 5 }, { name = "Tense", number = 2, region = true } }, wild = { "$region", "$regionnumber" }, new = true }, { "[From REAPER]", "$region (Calm, Tense)", "$regionnumber (1, 2)" })
local many = {} for i = 1, 40 do many[i] = { n = ("e%02d"):format(i) } end
case("many", "Event", "", nil, { names = many, title = "Events in FMOD", wild = {}, new = true }, { "[Events in FMOD]", "e01", "e02", "e03", "e04", "e05", "e06", "e07", "e08", "+32 more. Type to find them." })
print(ok .. " ok, " .. bad .. " failed")
