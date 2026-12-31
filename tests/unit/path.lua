-- A box with a path: folders and wildcards in the names of events, parameters, buses and banks. Run from the repo: lua tests/unit/path.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local plan = require "plan"
local ok, bad = 0, 0
local W = { a = { region = "jump", track = "Hero" }, b = { region = "land", track = "Hero" }, c = { region = "door", track = "" } }
local function R(t, v, ...) return { id = t, t = t, v = v, rows = { ... } } end
local function case(row, get, want, problem)
  local rows, files = { row }, {}
  for _, k in ipairs { "a", "b", "c" } do
    local f = { file = k .. ".wav", src = k, wav = true, w = {}, start = 0, stop = 1, offset = 0, length = 1 }
    for _, t in ipairs(plan.texts(rows)) do f.w[t] = t:gsub("%$(%a+)", W[k]) end
    files[#files + 1] = f
  end
  local nodes, problems = plan.build(rows, { files = files, markers = {}, tempos = {} })
  local got, seen = {}, {}
  local function go(list) for _, n in ipairs(list) do local s = get(n) if s and not seen[s] then seen[s] = true got[#got + 1] = s end go(n["in"]) end end
  go(nodes)
  local s = table.concat(got, ", ")
  if s == want and problems[1] == problem then ok = ok + 1 else bad = bad + 1 print(("FAIL %s %q\n  got  %s  %s\n  want %s  %s"):format(row.t, row.v, s, tostring(problems[1]), want, tostring(problem))) end
end
local function event(v, ...) case(R("Event", v), function(n) return n.t == "Event" and n.n end, ...) end
event("$region", "jump, land, door")
event("Player/$region", "Player/jump, Player/land, Player/door")
event("/ Player / Steps /$region", "Player/Steps/jump, Player/Steps/land, Player/Steps/door")
event("Player\\$region", "Player/jump, Player/land, Player/door")
event("Player/all", "Player/all")
event("$track/all", "Hero/all, all")
event("SFX/$track/$region", "SFX/Hero/jump, SFX/Hero/land, SFX/door")
event("", "", "Event cannot be empty.")
event("Steps/", "", "Event has no name for 3 files.")
local AT = "E"
local function inside(row, ...) case(R("Event", AT, row), function(n) if n.t == "parameter" then return n.n end for _, s in ipairs(n.set) do if s.k == "output" or s.k == "bank" then return s.v end end end, ...) end
inside(R("sheet", "Vehicles / RPM"), "Vehicles/RPM")
inside(R("sheet", "$track/RPM"), "Hero/RPM, RPM")
inside(R("sheet", "Vehicles/"), "", "Parameter Sheet has no name for 3 files.")
inside(R("sheet", "Vehicles/Timeline"), "", "Timeline is a reserved name in FMOD. Use another parameter name.")
inside(R("timeline", "", R("GroupTrack", "x", R("MultiSound", "", R("condition", "Player\\Surface = $region")))), "Player/Surface")
inside(R("output", "SFX/$track/"), "SFX/Hero/", 'Output Bus accepts one name. This text results in SFX/Hero/ and SFX//.')
inside(R("bank", "/Player/All"), "Player/All")
AT = "Vehicles/Engine" -- a parameter without a folder goes next to its event
inside(R("sheet", "RPM"), "Vehicles/RPM")
inside(R("sheet", "/RPM"), "RPM")
inside(R("sheet", "Shared/RPM"), "Shared/RPM")
inside(R("sheet", "$track"), "Vehicles/Hero", "Parameter Sheet has no name for 1 file.")
inside(R("timeline", "", R("GroupTrack", "x", R("volume", "Level"), R("MultiSound", "", R("condition", "Surface = $region")))), "Vehicles/Surface")
inside(R("output", "Cars"), "Cars")
AT = "Characters/$track/$region" -- as far as the folder is the same for all of them
inside(R("sheet", "RPM"), "Characters/RPM")
print(ok .. " ok, " .. bad .. " failed")
