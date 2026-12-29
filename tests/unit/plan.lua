-- What the rows make, and what they say when they cannot. Run from the repo: lua tests/unit/plan.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local plan = require "plan"
local ok, bad, id = 0, 0, 0
local function R(t, v, rows) id = id + 1 return { id = tostring(id), t = t, v = v, rows = rows or {} } end
-- REAPER, as far as these tests need it. An unknown wildcard comes back as it was typed. It is only asked for plan.texts(), so nothing else has an answer.
local function file(o)
  local w = { ["$track"] = o.track or "", ["$region"] = o.region or "", ["$regionnumber"] = o.number or "", ["$parenttrack"] = o.parent or "", ["$start"] = "0-01.000", ["$length"] = "0-01.000" }
  local function say(v) return (v:gsub("%$%a+", function(x) for i = #x, 2, -1 do if w[x:sub(1, i)] then return w[x:sub(1, i)] .. x:sub(i + 1) end end end)) end
  return { file = (o.name or say("$track_$region$regionnumber")) .. (o.ext or ".wav"), src = say("$track|$region|$regionnumber"), wav = (o.ext or ".wav") == ".wav", say = say,
    start = o.start or 0, stop = (o.start or 0) + (o.length or 1), offset = o.offset or 0, guess = o.at or 0, sound = o.sound, length = 1 }
end
local function steps(...) local out = {} for _, t in ipairs { ... } do for n = 1, 2 do out[#out + 1] = file { track = t, region = "step", number = "0" .. n, start = n * 2, parent = "Surface" } end end return out end
local function marker(name, number, start, stop) return { name = name, number = number, start = start, stop = stop or start, region = stop ~= nil, guid = name .. number } end
local function find(nodes, t, n) for _, x in ipairs(nodes) do if x.t == t and (not n or x.n == n) then return x end local y = find(x["in"], t, n) if y then return y end end end
local function needs(n, t) local q = {} for k, v in pairs(find(n, "parameter", t).needs) do if k ~= "r" then q[k] = v end end return q end
local function show(v) if type(v) == "number" then return ("%g"):format(v) elseif type(v) ~= "table" then return tostring(v) end local o = {} if #v > 0 then for i, x in ipairs(v) do o[i] = show(x) end else for k, x in pairs(v) do o[#o + 1] = k .. "=" .. show(x) end table.sort(o) end return "{" .. table.concat(o, " ") .. "}" end
local function check(name, got, want) got, want = show(got), show(want) if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got  %s\n  want %s"):format(name, got, want)) end end
local function build(rows, files, more, at)
  more = more or {}
  for _, f in ipairs(files) do f.w = {} for _, x in ipairs(plan.texts(rows, "")) do f.w[x] = f.say(x) end end
  return plan.build(rows, { files = files, markers = more.markers or {}, tempos = more.tempos or {}, trims_start = more.trims }, R("folder", ""), at)
end
local function tree(nodes) local o = {} for i, n in ipairs(nodes) do local s = n.t .. ":" .. tostring(n.n or "-") if n.files then s = s .. "x" .. #n.files end o[i] = #n["in"] > 0 and { s, tree(n["in"]) } or s end return o end
local function set(n, k) for _, s in ipairs(n.set) do if s.k == k then return s.v end end end

-- fewer rows
local cond = R("condition", "Surface = $track")
local n, p = build({ R("Event", "Footsteps", { R("GroupTrack", "$track", { cond }) }) }, steps("grass", "stone", "wood"))
check("three rows make the whole event", tree(n), { { "Event:Footsteps", { "parameter:Surface", { "GroupTrack:grass", { { "MultiSound:-x2", { "condition:Surface = grass" } } } }, { "GroupTrack:stone", { { "MultiSound:-x2", { "condition:Surface = stone" } } } }, { "GroupTrack:wood", { { "MultiSound:-x2", { "condition:Surface = wood" } } } } } } })
check("its labels", needs(n), { labels = { "grass", "stone", "wood" } }) check("no problems", p, {}) check("three conditions", cond.count, 3)
n = build({ R("Event", "Footsteps", { R("GroupTrack", "$track"), R("condition", "$parenttrack = $track") }) }, steps("grass", "stone"))
check("the condition in the event works the same, and the parameter can come from REAPER", { find(n, "parameter").n, needs(n), find(n, "GroupTrack", "stone")["in"][1]["in"][1].c }, { "Surface", { labels = { "grass", "stone" } }, { p = "Surface", min = "stone", max = "stone", names = true } })
n = build({ R("Event", "Footsteps", { R("condition", "Surface = $track") }) }, steps("grass", "stone"))
check("without tracks: one instrument for each value", tree(n[1]["in"][2]["in"]), { { "MultiSound:-x2", { "condition:Surface = grass" } }, { "MultiSound:-x2", { "condition:Surface = stone" } } })
n = build({ R("Event", "Run", { R("GroupTrack", "$track", { R("condition", "Speed = $regionnumber") }) }) }, steps("a"))
check("numbers stay numbers", needs(n), { lo = 1, hi = 2 })
n = build({ R("Event", "Run", { R("GroupTrack", "$track", { R("condition", "Layer = $track") }) }) }, steps("1", "kick"))
check("numbers next to names are names", needs(n), { labels = { "1", "kick" } })
n = build({ R("Event", "Run", { R("GroupTrack", "x", { R("condition", "RPM = 1000 to 3000") }), R("GroupTrack", "y", { R("condition", "Way = walk to run") }) }) }, steps("a"))
check("a range", { needs(n, "RPM"), find(n, "GroupTrack", "x")["in"][1]["in"][1].c }, { { lo = 1000, hi = 3000 }, { p = "RPM", min = "1000", max = "3000", whole = "1000 to 3000" } })
check("a range of names is looked up in FMOD", { needs(n, "Way"), find(n, "GroupTrack", "y")["in"][1]["in"][1].c }, { {}, { p = "Way", min = "walk", max = "run", whole = "walk to run", names = true } })
n = build({ R("Event", "Run", { R("GroupTrack", "$track", { R("condition", "Way = $track") }) }) }, steps("walk to run", "wood, wet"))
check("names keep their commas and their to", needs(n), { labels = { "walk to run", "wood, wet" } })
n = build({ R("Event", "Level", { R("LoopRegion", "$region", { R("condition", "Section = $region") }) }) }, { file { track = "drums", length = 8 } }, { markers = { marker("Calm", 1, 0, 4), marker("Tense", 2, 4, 8) } })
check("labels from regions", { needs(n), tree(n[1]["in"]) }, { { labels = { "Calm", "Tense" } }, { "parameter:Section", { "LoopRegion:Calm", { "condition:Section = Calm" } }, { "LoopRegion:Tense", { "condition:Section = Tense" } }, { "GroupTrack:Audio 1", { "SingleSound:-x1" } } } })

-- positions
local late = { file { track = "whoosh", region = "jump", at = 0 }, file { track = "land", region = "jump", at = .5, sound = .52 }, file { track = "land", region = "jump", number = "2", at = .6, sound = .61 } }
local function jump(...) return { R("Event", "$region", { R("GroupTrack", "$track", { ... }) }) } end
local function land(n) return find(n, "GroupTrack", "land")["in"][1] end
n = build(jump(), late) check("on a track: where the sound is", { set(find(n, "GroupTrack", "whoosh")["in"][1], "start"), set(land(n), "start"), land(n).position }, { 0, .52, true })
n = build({ R("Event", "$region") }, late) check("without tracks: at the start", set(n[1]["in"][1]["in"][1], "start"), 0)
n = build(jump(R("position", "0")), late) check("a Position row decides", set(land(n), "start"), 0)
n = build(jump(R("position", "0,25")), late) check("with a comma", set(land(n), "start"), .25)
n = build({ R("Event", "$region", { R("position", "3"), R("GroupTrack", "$track", { R("position", "2") }) }) }, late) check("the nearest one counts", { set(land(n), "start"), #land(n).set }, { 2, 2 })
n = build(jump(R("sheet", "RPM")), late) check("not on a parameter sheet", set(land(n), "start"), nil)
n = build(jump(), late, nil, function(k) return k:find("land") and 0 or nil end) check("what somebody placed in FMOD stays there", set(land(n), "start"), 0)
n = build(jump(), late, nil, function(k) return k:find("land") and .52 or nil end) check("the same place is ours", set(land(n), "start"), .52)
n = build(jump(), late, { trims = true }) check("not when REAPER trims", set(land(n), "start"), 0)
n = build({ R("Event", "E", { R("SingleSound", "$track", { R("loop", "on") }), R("SingleSound", "x", { R("loop", "off") }) }) }, steps("a")) check("Loop", { set(find(n, "SingleSound", "a"), "looping"), set(find(n, "SingleSound", "x"), "looping") }, { true, false })

-- places on a parameter sheet: "RPM = $region"
local function on(n, list) list = list or {} for _, x in ipairs(n) do if x.on and x.on.min then local o = {} for _, k in ipairs { "min", "next", "cross", "fade", "range", "names" } do if x.on[k] then o[k] = x.on[k] end end list[#list + 1] = o end on(x["in"], list) end return list end
local function loops(...) local out = {} for i, r in ipairs { ... } do out[i] = file { track = "Engine", region = r, start = i } end return out end
local function sheet(v, more, files) return build({ R("Event", "Engine", { R("sheet", v), table.unpack(more or {}) }) }, files or loops("1000", "3000", "7000")) end
n, p = sheet("RPM = $region") check("two rows: every sound goes on until the next one starts", { p, on(n), needs(n) }, { {}, { { min = "1000", next = 3000 }, { min = "3000", next = 7000 }, { min = "7000" } }, { from = 1000, to = 7000, far = 11000 } })
check("one instrument for each", tree(n[1]["in"][2]["in"]), { "SingleSound:-x1", "SingleSound:-x1", "SingleSound:-x1" })
n, p = sheet("RPM = $region", { R("crossfade", "500") }) check("crossfade", { p, on(n), needs(n) }, { {}, { { min = "1000", next = 3000, cross = 500 }, { min = "3000", next = 7000, cross = 500, fade = 500 }, { min = "7000", fade = 500 } }, { from = 1000, to = 7000, far = 11000 } })
n = sheet("RPM = $region", { R("crossfade", "9000") }, loops("0", "1", "3")) check("a crossfade never goes past the next sound", on(n), { { min = "0", next = 1, cross = 2 }, { min = "1", next = 3, cross = 2, fade = 2 }, { min = "3", fade = 2 } })
n, p = sheet("Surface = $track", nil, steps("grass", "stone")) check("labels", { p, on(n), needs(n) }, { {}, { { min = "grass", names = true }, { min = "stone", names = true } }, { labels = { "grass", "stone" } } })
n, p = sheet("Surface = $track", { R("crossfade", "1") }, steps("grass", "stone")) check("no crossfade between labels", p, { "Crossfade needs a parameter with numbers, and Surface has labels." })
n, p = sheet("RPM", { R("crossfade", "1") }) check("a crossfade needs places", p, { "Crossfade needs a Parameter Sheet with a value, such as RPM = $region." })
n = sheet("RPM = $region", nil, loops("1000 to 3500", "3000 to 5500")) check("a region can say both ends", { on(n), needs(n) }, { { { min = "1000", range = true }, { min = "3000", range = true } }, { from = 1000, to = 3000, far = 5500 } })
n = sheet("RPM = 1000 to 3000") check("typed", { on(n), needs(n) }, { { { min = "1000", range = true } }, { from = 1000, to = 1000, far = 3000 } })
n = sheet("Way = $region", nil, loops("walk to run", "idle")) check("a region called walk to run is a name", { on(n), needs(n) }, { { { min = "walk to run", names = true }, { min = "idle", names = true } }, { labels = { "walk to run", "idle" } } })
n = sheet("RPM = $region", nil, loops("-20", "-10")) check("below zero", needs(n), { from = -20, to = -10, far = 0 })
n = sheet("RPM = $region", nil, loops("800")) check("a single place", needs(n), { from = 800, to = 800, far = 801 })
local two = {} for _, t in ipairs { "Exhaust", "Intake" } do for _, r in ipairs(t == "Intake" and { "0", "4000" } or { "0", "2000", "4000" }) do two[#two + 1] = file { track = t, region = r } end end
n = build({ R("Event", "Engine", { R("GroupTrack", "$track"), R("sheet", "RPM = $region") }) }, two) check("every track for itself", { on(n), needs(n).far }, { { { min = "0", next = 2000 }, { min = "2000", next = 4000 }, { min = "4000" }, { min = "0", next = 4000 }, { min = "4000" } }, 6000 })
n = build({ R("Event", "Engine", { R("GroupTrack", "$region", { R("sheet", "RPM = $region") }) }) }, loops("0", "2000", "4000")) check("a track for each sound", on(n), { { min = "0", next = 2000 }, { min = "2000", next = 4000 }, { min = "4000" } })
n, p = build({ R("Event", "Engine", { R("MultiSound", "all", { R("sheet", "RPM = $region") }) }) }, loops("0", "2000")) check("one instrument, two places", p, { "One instrument can have one place, and this gives 0 and 2000." })
n, p = sheet("RPM = ") check("no value", p, { "Parameter Sheet needs a value for RPM." })
n, p = sheet("RPM") check("a name alone is the whole range", { p, on(n), tree(n[1]["in"]), find(n, "MultiSound").on.p }, { {}, {}, { "parameter:RPM", { "GroupTrack:Audio 1", { "MultiSound:-x3" } } }, "RPM" })

-- what cannot work
local function says(name, row, want, long, files, more, wrap)
  local rows = wrap and wrap(row) or { R("Event", "E", { row }) }
  local _, problems = build(rows, files or steps("grass", "stone"), more)
  check(name, { row.bad or "fine", problems[1] or "nothing" }, { want, long or problems[1] or "nothing" })
end
local E = function(r) return { r } end
says("unknown wildcard", R("Event", "$foo_$track"), "no $foo", "REAPER has no $foo.", nil, nil, E)
says("empty", R("GroupTrack", " "), "empty", "Audio Track is empty.")
says("an empty setting", R("position", ""), "empty", "Position is empty.")
says("an instrument needs no name", R("MultiSound", ""), "fine")
says("a track without a name", R("GroupTrack", "$track"), "no name", "Audio Track has no name for 2 files.", steps("grass", ""))
says("two buses for one event", R("output", "B-$track"), "2 results", "Output Bus can be only one, and this gives B-grass and B-stone.")
says("the same bus for all files", R("output", "B-$region"), "fine")
says("a bus without a name", R("output", "$track"), "no name", "Output Bus has no name.", steps(""))
says("no track in a region", R("LoopRegion", "$track"), "no track here", "Loop Region cannot use $track. A region has $region and $regionnumber.", nil, { markers = { marker("a", 1, 0, 1) } })
says("nor in a row inside it", R("condition", "Section = $track"), "no track here", nil, nil, { markers = { marker("a", 1, 0, 1) } }, function(r) return { R("Event", "E", { R("LoopRegion", "$region", { r }) }) } end)
says("unknown in a marker", R("NamedMarker", "$foo"), "no $foo", "REAPER has no $foo.")
says("no =", R("condition", "Surface"), 'no "="', "Parameter Condition needs a parameter and a value, such as Surface = grass.")
says("no value", R("condition", "Surface = "), "no value", "Parameter Condition needs a value for Surface.")
says("three values for one instrument", R("condition", "Surface = $track"), "2 results", "One instrument can wait for one value, and this gives Surface = grass and Surface = stone.", nil, nil, function(r) return { R("Event", "E", { R("MultiSound", "steps", { r }) }) } end)
says("$position with other text", R("position", "$position-7"), "only $position")
says("$position alone", R("position", "$position"), "fine")
says("$position needs WAV", R("position", "$position"), "needs WAV", nil, { file { track = "a", ext = ".ogg" } })
says("a Position that is no number", R("position", "$track"), "not a number", 'Position needs a number, and this gives "grass".', steps("grass"))
says("a Position on a sheet", R("position", "2"), "not on a sheet", "Position is for the Timeline. The place on RPM goes into the Parameter Sheet row, such as RPM = $region.", nil, nil, function(r) return { R("Event", "E", { R("sheet", "RPM"), r }) } end)
says("Loop", R("loop", "maybe"), "on or off", "Loop can be on or off.", nil, nil, function(r) return { R("Event", "E", { R("MultiSound", "x", { r }) }) } end)
says("a crossfade that is no number", R("crossfade", "wide"), "not a number", "Crossfade needs a number.")
says("fine", R("GroupTrack", "$track-7"), "fine")
-- The Timeline looks like a parameter in FMOD
says("a curve over the Timeline", R("volume", "Timeline"), "no parameter", "Volume Automation needs a parameter, and Timeline is not one.", nil, nil, function(r) return { R("Event", "E", { R("GroupTrack", "x", { r }) }) } end)
says("a condition on the Timeline", R("condition", "timeline = 2"), "no parameter", "Parameter Condition needs a parameter, and Timeline is not one.")
says("the Timeline as a sheet", R("sheet", "Timeline"), "no parameter", "Parameter Sheet needs a parameter, and Timeline is not one.")
says("a track called Timeline", R("volume", "$track"), "no parameter", nil, steps("Timeline"), nil, function(r) return { R("Event", "E", { R("GroupTrack", "x", { r }) }) } end)

-- Only files named
local only = R("only", "$track*") n = build({ R("Event", "$track", { only }) }, steps("grass", "stone")) check("a wildcard and * together", { #n, only.count }, { 2, 4 })
local none = R("Event", "ui", { R("only", "ui_*") }) n, p = build({ none, R("Event", "$track") }, steps("grass")) check("nothing fits: no empty event", { #n, none.count, #p }, { 1, 0, 0 })
n = build({ R("Event", "Voice", { R("ProgrammerSound", "line") }) }, steps("grass")) check("a Programmer Instrument has no sounds of its own", tree(n), { { "Event:Voice", { { "GroupTrack:Audio 1", { "ProgrammerSound:line" } } } } })
-- tempo
local tempos = { { tempo = 90, start = 0, stop = 0, num = 3, den = 4, guid = "a" }, { tempo = 140, start = 5, stop = 5, num = 4, den = 4, guid = "b" }, { tempo = 60, start = 99, stop = 99, num = 4, den = 4, guid = "c" } }
n, p = build({ R("Event", "Music", { R("TempoMarker", "$tempo") }) }, { file { start = 2, length = 10 } }, { tempos = tempos }) local found = {} for _, x in ipairs(n[1]["in"]) do if x.t == "TempoMarker" then found[#found + 1] = { set(x, "position"), set(x, "tempo"), set(x, "timeSignatureNumerator") } end end
check("an event has the tempo it starts in, and every change after that", { found, #p }, { { { 0, 90, 3 }, { 3, 140, 4 } }, 0 })
local typed = R("TempoMarker", "120") build({ R("Event", "Music", { typed }) }, steps("grass"), { tempos = tempos }) check("the tempo comes from REAPER", typed.bad, "only $tempo")
print(ok .. " ok, " .. bad .. " failed")
