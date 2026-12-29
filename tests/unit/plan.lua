-- What the rows make, and what they say when they cannot. Run from the repo: lua tests/unit/plan.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local plan = require "plan"
local ok, bad = 0, 0
local TYPES = { Event = { root = true }, MixerGroup = { root = true }, Bank = { root = true }, GroupTrack = { track = true }, SingleSound = { inst = true, files = "one" }, MultiSound = { inst = true, files = "many" }, ProgrammerSound = { inst = true, files = "asks" }, SnapshotModule = { inst = true, aims = "Snapshot" }, ADSRModulator = { moves = true },
  EventSound = { inst = true, aims = "Event" }, NamedMarker = { logic = "marker" }, LoopRegion = { logic = "region" }, TempoMarker = { logic = "marker" }, RandomizerModulator = { moves = true } }
local id = 0
local function R(t, v, rows, n) id = id + 1 return { id = tostring(id), t = t, n = n or t, v = v, rows = rows or {} } end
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
local function needs(n, t) local q = {} for k, v in pairs(find(n, "ParameterProxy", t).needs) do if k ~= "r" then q[k] = v end end return q end
local function show(v) if type(v) == "number" then return ("%g"):format(v) elseif type(v) ~= "table" then return tostring(v) end local o = {} if #v > 0 then for i, x in ipairs(v) do o[i] = show(x) end else for k, x in pairs(v) do o[#o + 1] = k .. "=" .. show(x) end table.sort(o) end return "{" .. table.concat(o, " ") .. "}" end
local function check(name, got, want) got, want = show(got), show(want) if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got  %s\n  want %s"):format(name, got, want)) end end
local function build(rows, files, more, opt)
  more = more or {}
  for _, f in ipairs(files) do f.w = {} for _, x in ipairs(plan.texts(rows, "")) do f.w[x] = f.say(x) end end
  local nodes, problems = plan.build(rows, { files = files, markers = more.markers or {}, tempos = more.tempos or {}, trims_start = more.trims }, TYPES, "", opt)
  return nodes, problems
end
local function tree(nodes) local o = {} for i, n in ipairs(nodes) do local s = n.t .. ":" .. tostring(n.n or "-") if n.files then s = s .. "x" .. #n.files end o[i] = #n["in"] > 0 and { s, tree(n["in"]) } or s end return o end
local function start(n) for _, s in ipairs(n.set) do if s.k == "start" then return s.v end end end

-- fewer rows
local cond = R("ParameterCondition", "Surface = $track")
local rows = { R("Event", "Footsteps", { R("GroupTrack", "$track", { cond }) }) }
local n, p = build(rows, steps("grass", "stone", "wood"))
check("three rows make the whole event", tree(n), { { "Event:Footsteps", { "ParameterProxy:Surface", { "GroupTrack:grass", { { "MultiSound:-x2", { "ParameterCondition:Surface = grass" } } } }, { "GroupTrack:stone", { { "MultiSound:-x2", { "ParameterCondition:Surface = stone" } } } }, { "GroupTrack:wood", { { "MultiSound:-x2", { "ParameterCondition:Surface = wood" } } } } } } })
check("its labels", needs(n), { labels = { "grass", "stone", "wood" } }) check("no problems", p, {}) check("three conditions", cond.count, 3)
n = build({ R("Event", "Footsteps", { R("GroupTrack", "$track"), R("ParameterCondition", "$parenttrack = $track") }) }, steps("grass", "stone"))
check("the condition in the event works the same, and the parameter can come from REAPER", { find(n, "ParameterProxy").n, needs(n), find(n, "GroupTrack", "stone")["in"][1]["in"][1].c }, { "Surface", { labels = { "grass", "stone" } }, { p = "Surface", min = "stone", max = "stone", names = true } })
n = build({ R("Event", "Footsteps", { R("ParameterCondition", "Surface = $track") }) }, steps("grass", "stone"))
check("without tracks: one instrument for each value", tree(n[1]["in"][2]["in"]), { { "MultiSound:-x2", { "ParameterCondition:Surface = grass" } }, { "MultiSound:-x2", { "ParameterCondition:Surface = stone" } } })
n = build({ R("Event", "Run", { R("GroupTrack", "$track", { R("ParameterCondition", "Speed = $regionnumber") }) }) }, steps("a"))
check("numbers stay numbers", needs(n), { lo = 1, hi = 2 })
n = build({ R("Event", "Run", { R("GroupTrack", "$track", { R("ParameterCondition", "Layer = $track") }) }) }, steps("1", "kick"))
check("numbers next to names are names", needs(n), { labels = { "1", "kick" } })
n = build({ R("Event", "Run", { R("GroupTrack", "x", { R("ParameterCondition", "RPM = 1000 to 3000 Hz") }), R("GroupTrack", "y", { R("ParameterCondition", "Way = walk to run") }) }) }, steps("a"))
check("a range", { find(n, "ParameterProxy", "RPM").needs, find(n, "GroupTrack", "x")["in"][1]["in"][1].c }, { { lo = 1000, hi = 3000 }, { p = "RPM", min = "1000", max = "3000 Hz", whole = "1000 to 3000 Hz" } })
check("a range of names is looked up in FMOD", { find(n, "ParameterProxy", "Way").needs, find(n, "GroupTrack", "y")["in"][1]["in"][1].c }, { {}, { p = "Way", min = "walk", max = "run", whole = "walk to run", names = true } })
n = build({ R("Event", "Run", { R("GroupTrack", "$track", { R("ParameterCondition", "Way = $track") }) }) }, steps("walk to run", "wood, wet"))
check("names keep their commas and their to", find(n, "ParameterProxy").needs.labels, { "walk to run", "wood, wet" })
local own = R("ParameterProxy", "Surface", { R("set:enumerationLabels", "snow, $track") })
n = build({ R("Event", "Footsteps", { own, R("GroupTrack", "$track", { R("ParameterCondition", "Surface = $track") }) }) }, steps("grass", "wood, wet"))
check("a Parameter row stays the only one", { #n[1]["in"], n[1]["in"][1].rows == own, n[1]["in"][1].needs.labels }, { 3, true, { "grass", "wood, wet" } })
check("$track in Labels gives every name", n[1]["in"][1].set[1].v, { "snow", "grass", "wood, wet" })
n = build({ R("Event", "Level", { R("ParameterProxy", "Section", { R("set:enumerationLabels", "$region") }), R("LoopRegion", "$region", { R("ParameterCondition", "Section = $region") }) }) }, { file { track = "drums", length = 8 } }, { markers = { marker("Calm", 1, 0, 4), marker("Tense", 2, 4, 8) } })
check("labels from regions", { find(n, "ParameterProxy").set[1].v, find(n, "ParameterProxy").needs.labels }, { { "Calm", "Tense" }, { "Calm", "Tense" } })
local engine = {} for i, x in ipairs { "1000", "3000", "5000", "7000" } do engine[i] = file { region = x, name = x } end
n = build({ R("Event", "Engine", { R("SingleSound", "$region", { R("link:parameter", "RPM"), R("set:start", "$region"), R("set:length", "2000") }) }) }, engine)
check("a sheet gives the range", needs(n), { from = 1000, to = 7000, far = 9000 })
n = build({ R("Event", "Engine", { R("SingleSound", "$region", { R("link:parameter", "RPM"), R("set:start", "$region") }) }) }, engine)
check("without Length, the last is as long as the others are apart", needs(n), { from = 1000, to = 7000, far = 9000 })

-- position
local late = { file { track = "whoosh", region = "jump", at = 0 }, file { track = "land", region = "jump", at = .5, sound = .52 }, file { track = "land", region = "jump", number = "2", at = .6, sound = .61 } }
local function jump(...) return { R("Event", "$region", { R("GroupTrack", "$track", { ... }) }) } end
n = build(jump(), late) check("an older setup starts at 0", start(find(n, "GroupTrack", "land")["in"][1]), 0)
n = build(jump(), late, nil, { place = true }) check("a new one where the sound is", { start(find(n, "GroupTrack", "whoosh")["in"][1]), start(find(n, "GroupTrack", "land")["in"][1]), find(n, "GroupTrack", "land")["in"][1].position }, { 0, .52, true })
n = build(jump(R("set:start", "0")), late, nil, { place = true }) check("a Position row decides", start(find(n, "GroupTrack", "land")["in"][1]), "0")
-- places on a parameter sheet: "RPM = $region"
local function on(n, list) list = list or {} for _, x in ipairs(n) do if x.on then local o = {} for _, k in ipairs { "min", "next", "cross", "fade", "range", "names" } do if x.on[k] then o[k] = x.on[k] end end list[#list + 1] = o end on(x["in"], list) end return list end
local function loops(...) local out = {} for i, r in ipairs { ... } do out[i] = file { track = "Engine", region = r, start = i } end return out end
local function sheet(v, more, files) return build({ R("Event", "Engine", { R("link:parameter", v), table.unpack(more or {}) }) }, files or loops("1000", "3000", "7000")) end
n, p = sheet("RPM = $region") check("two rows: every sound goes on until the next one starts", { p, on(n), needs(n) }, { {}, { { min = "1000", next = 3000 }, { min = "3000", next = 7000 }, { min = "7000" } }, { from = 1000, to = 7000, far = 11000 } })
check("one instrument for each", tree(n[1]["in"][2]["in"]), { "SingleSound:-x1", "SingleSound:-x1", "SingleSound:-x1" })
n, p = sheet("RPM = $region", { R("crossfade", "500") }) check("crossfade", { p, on(n), needs(n) }, { {}, { { min = "1000", next = 3000, cross = 500 }, { min = "3000", next = 7000, cross = 500, fade = 500 }, { min = "7000", fade = 500 } }, { from = 1000, to = 7000, far = 11000 } })
n = sheet("RPM = $region", { R("crossfade", "9000") }, loops("0", "1", "3")) check("a crossfade never goes past the next sound", on(n), { { min = "0", next = 1, cross = 2 }, { min = "1", next = 3, cross = 2, fade = 2 }, { min = "3", fade = 2 } })
n, p = sheet("Surface = $track", nil, steps("grass", "stone")) check("labels", { p, on(n), needs(n) }, { {}, { { min = "grass", names = true }, { min = "stone", names = true } }, { labels = { "grass", "stone" } } })
n, p = sheet("Surface = $track", { R("crossfade", "1") }, steps("grass", "stone")) check("no crossfade between labels", p, { "crossfade needs a parameter with numbers, and Surface has labels." })
n, p = sheet("RPM", { R("crossfade", "1") }) check("a crossfade needs places", p, { "crossfade needs a Parameter Sheet with a value, such as RPM = $region." })
n = sheet("RPM = $region", nil, loops("1000 to 3500", "3000 to 5500")) check("a region can say both ends", { on(n), needs(n) }, { { { min = "1000", range = true }, { min = "3000", range = true } }, { from = 1000, to = 3000, far = 5500 } })
n = sheet("RPM = 1000 to 3000") check("typed", { on(n), needs(n) }, { { { min = "1000", range = true } }, { from = 1000, to = 1000, far = 3000 } })
n = sheet("RPM = $region", { R("set:length", "2000"), R("crossfade", "100") }, loops("1000", "3000")) check("a Length row decides", { needs(n), n[1]["in"][2]["in"][1].set[2].v }, { { from = 1000, to = 3000, far = 5000 }, 2100 })
local two = {} for _, t in ipairs { "Exhaust", "Intake" } do for _, r in ipairs(t == "Intake" and { "0", "4000" } or { "0", "2000", "4000" }) do two[#two + 1] = file { track = t, region = r } end end
n = build({ R("Event", "Engine", { R("GroupTrack", "$track"), R("link:parameter", "RPM = $region") }) }, two) check("every track for itself", { on(n), needs(n).far }, { { { min = "0", next = 2000 }, { min = "2000", next = 4000 }, { min = "4000" }, { min = "0", next = 4000 }, { min = "4000" } }, 6000 })
n = build({ R("Event", "Engine", { R("GroupTrack", "$region", { R("link:parameter", "RPM = $region") }) }) }, loops("0", "2000", "4000")) check("a track for each sound", on(n), { { min = "0", next = 2000 }, { min = "2000", next = 4000 }, { min = "4000" } })
n, p = build({ R("Event", "Engine", { R("MultiSound", "all", { R("link:parameter", "RPM = $region") }) }) }, loops("0", "2000")) check("one instrument, two places", p, { "One instrument can have one place, and this gives 0 and 2000." })
n, p = sheet("RPM = ") check("no value", p, { "link:parameter needs a value for RPM." })
n, p = sheet("RPM") check("a name alone is the whole range, as before", { p, on(n), tree(n[1]["in"][2]["in"]) }, { {}, {}, { "MultiSound:-x3" } })

n = build(jump(R("link:parameter", "RPM")), late, nil, { place = true }) check("not on a parameter sheet", start(find(n, "GroupTrack", "land")["in"][1]), nil)
n = build(jump(), late, nil, { place = true, at = function(k) return k:find("land") and 0 or nil end }) check("what somebody placed in FMOD stays there", start(find(n, "GroupTrack", "land")["in"][1]), 0)
n = build(jump(), late, nil, { place = true, at = function(k) return k:find("land") and .52 or nil end }) check("the same place is ours", start(find(n, "GroupTrack", "land")["in"][1]), .52)
n = build(jump(), late, { trims = true }, { place = true }) check("not when REAPER trims", start(find(n, "GroupTrack", "land")["in"][1]), 0)

-- what cannot work
local function says(name, row, want, long, files, more, wrap)
  local rows = wrap and wrap(row) or { R("Event", "E", { row }) }
  local _, problems = build(rows, files or steps("grass", "stone"), more)
  check(name, { row.bad or "fine", problems[1] or "nothing" }, { want, long or problems[1] or "nothing" })
end
local E = function(r) return { r } end
says("unknown wildcard", R("Event", "$foo_$track"), "no $foo", "REAPER has no $foo.", nil, nil, E)
says("empty", R("GroupTrack", " "), "empty", "GroupTrack is empty.")
says("an empty setting", R("set:volume", "", nil, "Volume"), "empty", "Volume is empty.")
says("a track without a name", R("GroupTrack", "$track", nil, "Audio Track"), "no name", "Audio Track has no name for 2 files.", steps("grass", ""))
says("two buses for one event", R("link:output", "B-$track", nil, "Output Bus"), "2 results", "Output Bus can be only one, and this gives B-grass and B-stone.")
says("the same bus for all files", R("link:output", "B-$region", nil, "Output Bus"), "fine")
says("no track in a region", R("LoopRegion", "$track", nil, "Loop Region"), "no track here", "Loop Region cannot use $track. A region has $region and $regionnumber.", nil, { markers = { marker("a", 1, 0, 1) } })
says("nor in a row inside it", R("ParameterCondition", "Section = $track", nil, "Parameter Condition"), "no track here", nil, nil, { markers = { marker("a", 1, 0, 1) } }, function(r) return { R("Event", "E", { R("LoopRegion", "$region", { r }) }) } end)
says("unknown in a marker", R("NamedMarker", "$foo"), "no $foo", "REAPER has no $foo.")
says("no =", R("ParameterCondition", "Surface", nil, "Parameter Condition"), 'no "="', "Parameter Condition needs a parameter and a value, such as Surface = grass.")
says("no value", R("ParameterCondition", "Surface = "), "no value", "ParameterCondition needs a value for Surface.")
says("three values for one instrument", R("ParameterCondition", "Surface = $track", nil, "Parameter Condition"), "2 results", "One instrument can wait for one value, and this gives Surface = grass and Surface = stone.", nil, nil, function(r) return { R("Event", "E", { R("MultiSound", "steps", { r }) }) } end)
says("$position with other text", R("set:start", "$position-7"), "only $position")
says("$position alone", R("set:start", "$position"), "fine")
says("$position needs WAV", R("set:start", "$position"), "needs WAV", nil, { file { track = "a", ext = ".ogg" } })
says("fine", R("GroupTrack", "$track-7"), "fine")

-- Only files named
local only = R("only", "$track*") n = build({ R("Event", "$track", { only }) }, steps("grass", "stone")) check("a wildcard and * together", { #n, only.count, n[1].count }, { 2, 4, 2 })
local none = R("Event", "ui", { R("only", "ui_*") }) n, p = build({ none, R("Event", "$track") }, steps("grass")) check("nothing fits: no empty event", { #n, none.count, #p }, { 1, 0, 0 })
n = build({ R("Event", "Set", { R("only", "none"), R("GroupTrack", "All", { R("EventSound", "kick") }) }) }, steps("grass")) check("an event that plays other events needs no files", tree(n), { { "Event:Set", { { "GroupTrack:All", { "EventSound:kick" } } } } })
-- Tracks and playlists that hold only events
local function event(...) return build({ R("Event", "E", { ... }) }, steps("grass")) end
local duck, all = function(name, more) return R("GroupTrack", name or "Duck", { R("SnapshotModule", "Quiet"), more }) end, R("GroupTrack", "Steps")
check("a track for a snapshot next to a track with sounds", tree(event(all, duck())), { { "Event:E", { { "GroupTrack:Steps", { "MultiSound:-x2" } }, { "GroupTrack:Duck", { "SnapshotModule:Quiet" } } } } })
check("the order does not matter", tree(event(duck(), R("GroupTrack", "$track"))), { { "Event:E", { { "GroupTrack:Duck", { "SnapshotModule:Quiet" } }, { "GroupTrack:grass", { "MultiSound:-x2" } } } } })
check("alone it has the sounds too", tree(event(duck())), { { "Event:E", { { "GroupTrack:Duck", { "SnapshotModule:Quiet", "MultiSound:-x2" } } } } })
check("next to an instrument without a track", tree(event(duck(), R("MultiSound", "Steps"))), { { "Event:E", { { "GroupTrack:Duck", { "SnapshotModule:Quiet" } }, { "GroupTrack:Audio 1", { "MultiSound:Stepsx2" } } } } })
check("next to a Programmer Instrument", tree(event(duck(), R("GroupTrack", "Voice", { R("ProgrammerSound", "line") }))), { { "Event:E", { { "GroupTrack:Duck", { "SnapshotModule:Quiet" } }, { "GroupTrack:Voice", { "ProgrammerSound:line" } } } } })
check("Only files named asks for sounds", tree(event(all, duck("Duck", R("only", "*")))), { { "Event:E", { { "GroupTrack:Steps", { "MultiSound:-x2" } }, { "GroupTrack:Duck", { "SnapshotModule:Quiet", "MultiSound:-x2" } } } } })
check("and so does a wildcard", tree(event(all, duck("$track"))), { { "Event:E", { { "GroupTrack:Steps", { "MultiSound:-x2" } }, { "GroupTrack:grass", { "SnapshotModule:Quiet", "MultiSound:-x2" } } } } })
check("a playlist of events on the same track", tree(event(R("GroupTrack", "Steps", { R("MultiSound", "all"), R("MultiSound", "events", { R("EventSound", "a"), R("EventSound", "b") }) }))), { { "Event:E", { { "GroupTrack:Steps", { "MultiSound:allx2", { "MultiSound:events", { "EventSound:a", "EventSound:b" } } } } } } })
check("sounds and an event in one playlist", tree(event(R("GroupTrack", "Steps", { R("MultiSound", "all", { R("EventSound", "a") }) }))), { { "Event:E", { { "GroupTrack:Steps", { { "MultiSound:allx2", { "EventSound:a" } } } } } } })

-- The Timeline looks like a parameter in FMOD
says("a curve over the Timeline", R("auto:volume", "Timeline", nil, "Volume Automation"), "no parameter", "Volume Automation needs a parameter, and Timeline is not one.")
says("a condition on the Timeline", R("ParameterCondition", "timeline = 2", nil, "Parameter Condition"), "no parameter", "Parameter Condition needs a parameter, and Timeline is not one.")
says("a parameter called Timeline", R("ParameterProxy", "Timeline", nil, "Parameter"), "no parameter", "Every event has a Timeline already. It is not a parameter.")
says("a track called Timeline", R("auto:volume", "$track", nil, "Volume Automation"), "no parameter", nil, steps("Timeline"))
says("Timeline as the sheet of an instrument", R("link:parameter", "Timeline", nil, "Parameter Sheet"), "fine")

-- One word, two settings
n = build({ R("Event", "E", { R("ADSRModulator", "Intensity") }) }, steps("grass")) check("Intensity can be two things", { n[1]["in"][1].n, n[1]["in"][1].any }, { "Intensity", { "Intensity", "snapshotIntensity" } })
print(ok .. " ok, " .. bad .. " failed")
