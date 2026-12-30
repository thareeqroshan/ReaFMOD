-- What the rows make, and what they say when they cannot. Run from the repo: lua tests/unit/plan.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local plan = require "plan"
local ok, bad, id = 0, 0, 0
local function R(t, v, rows) id = id + 1 return { id = tostring(id), t = t, v = v, rows = rows or {} } end
-- REAPER, as far as these tests need it. An unknown wildcard comes back as it was typed. It is only asked for plan.texts(), so nothing else has an answer.
local function file(o)
  local w = { ["$track"] = o.track or "", ["$region"] = o.region or "", ["$regionnumber"] = o.number or "", ["$parenttrack"] = o.parent or "", ["$marker"] = "", ["$markernumber"] = "", ["$start"] = "0-01.000", ["$length"] = "0-01.000" }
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
  return plan.build(rows, { files = files, markers = more.markers or {}, tempos = more.tempos or {}, trims_start = more.trims }, at)
end
local function tree(nodes) local o = {} for i, n in ipairs(nodes) do local s = n.t .. ":" .. tostring(n.n or "-") if n.files then s = s .. "x" .. #n.files end o[i] = #n["in"] > 0 and { s, tree(n["in"]) } or s end return o end
local function set(n, k) for _, s in ipairs(n.set) do if s.k == k then return s.v end end end

-- Rows in their order: an event has sheets, a sheet has tracks, a track has instruments
local function E(name, ...) return R("Event", name, { ... }) end
local function T(...) return R("timeline", "", { ... }) end
local function track(name, ...) return R("GroupTrack", name, { ... }) end
local function multi(...) return R("MultiSound", "", { ... }) end
local function one(...) return R("SingleSound", "", { ... }) end

-- how early rows can stop
local all = { "GroupTrack:Audio 1", { "MultiSound:-x4" } }
local two = steps("grass", "stone")
for name, row in pairs { ["an event alone"] = E("Steps"), ["a Timeline alone"] = E("Steps", T()), ["with a track"] = E("Steps", T(track("Audio 1"))) } do check(name, tree(build({ row }, two)), { { "Event:Steps", { all } } }) end
check("a sheet alone", tree(build({ E("Steps", R("sheet", "RPM")) }, two)), { { "Event:Steps", { "parameter:RPM", all } } })
local n, p = build({ E("Steps", R("ActionSheet", "Concurrent")) }, two) check("an Action Sheet alone", { p, tree(n), n[1]["in"][1].set[1].v, find(n, "MultiSound").on }, { {}, { { "Event:Steps", { { "ActionSheet:-", { "MultiSound:-x4" } } } } }, 1, nil })
n = build({ E("Steps") }, two, nil, function(k) return k:find(":Steps$") and "ActionSheet" end) check("an event that has its sounds on one keeps them there", { tree(n), #n[1]["in"][1].set }, { { { "Event:Steps", { { "ActionSheet:-", { "MultiSound:-x4" } } } } }, 0 })
n = build({ E("Steps", T(R("LoopRegion", "x")), R("sheet", "RPM", { track("a") })) }, two) check("rows on one sheet: the others get nothing by themselves", tree(n), { { "Event:Steps", { "parameter:RPM", "LoopRegion:x", { "GroupTrack:a", { "MultiSound:-x4" } } } } })
n = build({ E("Steps", R("ActionSheet", "Consecutive", { one(), R("MultiSound", "$track", { R("loop", "on") }) })) }, two) check("instruments on an Action Sheet", { tree(n[1]["in"]), n[1]["in"][1].set[1].v }, { { { "ActionSheet:-", { "SingleSound:x1", "SingleSound:x1", "SingleSound:x1", "SingleSound:x1", "MultiSound:grassx2", "MultiSound:stonex2" } } }, 0 })
check("they have no place", #find(n, "SingleSound").set, 0)
local a, b = track("x", one()), track("x", one(R("position", "$region")))
n = build({ E("Engine", T(a), R("sheet", "RPM", { b })) }, { file { track = "e", region = "1000" } }) check("the same name is the same track, on every sheet", { tree(n[1]["in"]), n[1]["in"][2].also[a], n[1]["in"][2].also[b] }, { { "parameter:RPM", { "GroupTrack:x", { "SingleSound:x1", "SingleSound:x1" } } }, true, true })

-- conditions
local cond = R("condition", "Surface = $track")
n, p = build({ E("Footsteps", T(track("$track", multi(cond)))) }, steps("grass", "stone", "wood"))
check("a track for each surface", tree(n), { { "Event:Footsteps", { "parameter:Surface", { "GroupTrack:grass", { { "MultiSound:x2", { "condition:Surface = grass" } } } }, { "GroupTrack:stone", { { "MultiSound:x2", { "condition:Surface = stone" } } } }, { "GroupTrack:wood", { { "MultiSound:x2", { "condition:Surface = wood" } } } } } } })
check("its labels", needs(n), { labels = { "grass", "stone", "wood" } }) check("no problems", p, {}) check("three conditions", cond.count, 3)
local row = multi(R("condition", "Surface = $track")) n, p = build({ E("Footsteps", T(track("steps", row))) }, two)
check("on one track: an instrument for each value", { p, tree(n[1]["in"][2]["in"]), row.count }, { {}, { { "MultiSound:x2", { "condition:Surface = grass" } }, { "MultiSound:x2", { "condition:Surface = stone" } } }, 2 })
local keys = {} for i, x in ipairs(n[1]["in"][2]["in"]) do keys[i] = x.k:match(">.*") end check("each has a key of its own", keys, { ">Surface = grass", ">Surface = stone" })
n = build({ E("Footsteps", T(track("$track", multi(R("condition", "$parenttrack = $track"))))) }, two)
check("the parameter can come from REAPER", { find(n, "parameter").n, needs(n), find(n, "GroupTrack", "stone")["in"][1]["in"][1].c }, { "Surface", { labels = { "grass", "stone" } }, { p = "Surface", min = "stone", max = "stone", names = true } })
n = build({ E("Run", T(track("$track", multi(R("condition", "Speed = $regionnumber"))))) }, steps("a"))
check("numbers stay numbers", needs(n), { lo = 1, hi = 2 })
n = build({ E("Run", T(track("$track", multi(R("condition", "Layer = $track"))))) }, steps("1", "kick"))
check("numbers next to names are names", needs(n), { labels = { "1", "kick" } })
n = build({ E("Run", T(track("x", multi(R("condition", "RPM = 1000 to 3000"))), track("y", multi(R("condition", "Way = walk to run"))))) }, steps("a"))
check("a range", { needs(n, "RPM"), find(n, "GroupTrack", "x")["in"][1]["in"][1].c }, { { lo = 1000, hi = 3000 }, { p = "RPM", min = "1000", max = "3000", whole = "1000 to 3000" } })
check("a range of names is looked up in FMOD", { needs(n, "Way"), find(n, "GroupTrack", "y")["in"][1]["in"][1].c }, { {}, { p = "Way", min = "walk", max = "run", whole = "walk to run", names = true } })
n = build({ E("Run", T(track("$track", multi(R("condition", "Way = $track"))))) }, steps("walk to run", "wood, wet"))
check("names keep their commas and their to", needs(n), { labels = { "walk to run", "wood, wet" } })
n = build({ E("Level", T(R("LoopRegion", "$region", { R("condition", "Section = $region") }))) }, { file { track = "drums", length = 8 } }, { markers = { marker("Calm", 1, 0, 4), marker("Tense", 2, 4, 8) } })
check("labels from regions", { needs(n), tree(n[1]["in"]) }, { { labels = { "Calm", "Tense" } }, { "parameter:Section", { "LoopRegion:Calm", { "condition:Section = Calm" } }, { "LoopRegion:Tense", { "condition:Section = Tense" } }, { "GroupTrack:Audio 1", { "SingleSound:-x1" } } } })

-- positions on the Timeline
local late = { file { track = "whoosh", region = "jump", at = 0 }, file { track = "land", region = "jump", at = .5, sound = .52 }, file { track = "land", region = "jump", number = "2", at = .6, sound = .61 } }
local function jump(position) return { E("$region", T(track("$track", position and multi(R("position", position))))) } end
local function land(n) return find(n, "GroupTrack", "land")["in"][1] end
n = build(jump(), late) check("on a track: where the sound is", { set(find(n, "GroupTrack", "whoosh")["in"][1], "start"), set(land(n), "start"), land(n).position }, { 0, .52, true })
n = build({ E("$region") }, late) check("without tracks: at the start", set(n[1]["in"][1]["in"][1], "start"), 0)
n = build(jump("0"), late) check("a Position row decides", set(land(n), "start"), 0)
n = build(jump("0,25"), late) check("with a comma", set(land(n), "start"), .25)
n = build({ E("Line", T(track("x", R("MultiSound", "steps", { R("position", "$start") })))) }, steps("grass")) check("$start: one instrument for each time", { tree(n[1]["in"][1]["in"]), set(n[1]["in"][1]["in"][2], "start") }, { { "MultiSound:stepsx1", "MultiSound:stepsx1" }, 2 })
n = build({ E("$region", R("sheet", "RPM", { track("$track") })) }, late) check("not on a parameter sheet", set(land(n), "start"), nil)
n = build(jump(), late, nil, function(k) return k:find("land") and 0 or nil end) check("what somebody placed in FMOD stays there", set(land(n), "start"), 0)
n = build(jump(), late, nil, function(k) return k:find("land") and .52 or nil end) check("the same place is ours", set(land(n), "start"), .52)
n = build(jump(), late, { trims = true }) check("not when REAPER trims", set(land(n), "start"), 0)
n = build({ E("E", T(track("x", R("SingleSound", "$track", { R("loop", "on") }), R("SingleSound", "x", { R("loop", "off") })))) }, steps("a")) check("Loop", { set(find(n, "SingleSound", "a"), "looping"), set(find(n, "SingleSound", "x"), "looping") }, { true, false })

-- positions on a parameter sheet
local function on(n, list) list = list or {} for _, x in ipairs(n) do if x.on and x.on.min then local o = {} for _, k in ipairs { "min", "next", "cross", "fade", "range", "names" } do if x.on[k] then o[k] = x.on[k] end end list[#list + 1] = o end on(x["in"], list) end return list end
local function loops(...) local out = {} for i, r in ipairs { ... } do out[i] = file { track = "Engine", region = r, start = i } end return out end
local sheet_row
local function sheet(position, cross, files, name)
  sheet_row = R("sheet", name or "RPM", { track("Engine", multi(position and R("position", position))), cross and R("crossfade", cross) })
  return build({ E("Engine", sheet_row) }, files or loops("1000", "3000", "7000"))
end
n, p = sheet("$region") check("every sound goes on until the next one starts", { p, on(n), needs(n) }, { {}, { { min = "1000", next = 3000 }, { min = "3000", next = 7000 }, { min = "7000" } }, { from = 1000, to = 7000, far = 11000 } })
check("one instrument for each", { tree(n[1]["in"][2]["in"]), sheet_row.whole }, { { "MultiSound:x1", "MultiSound:x1", "MultiSound:x1" }, nil })
n, p = sheet("$region", "500") check("crossfade", { p, on(n), needs(n) }, { {}, { { min = "1000", next = 3000, cross = 500 }, { min = "3000", next = 7000, cross = 500, fade = 500 }, { min = "7000", fade = 500 } }, { from = 1000, to = 7000, far = 11000 } })
n = sheet("$region", "9000", loops("0", "1", "3")) check("a crossfade never goes past the next sound", on(n), { { min = "0", next = 1, cross = 2 }, { min = "1", next = 3, cross = 2, fade = 2 }, { min = "3", fade = 2 } })
n, p = sheet("$track", nil, two, "Surface") check("labels", { p, on(n), needs(n) }, { {}, { { min = "grass", names = true }, { min = "stone", names = true } }, { labels = { "grass", "stone" } } })
n, p = sheet("$track", "1", two, "Surface") check("no crossfade between labels", p, { "Crossfade requires a parameter with numbers. Surface uses labels." })
n, p = sheet(nil, "1") check("a crossfade needs places", p, { "Crossfade requires instruments with a Position on RPM." })
n = sheet("$region", nil, loops("1000 to 3500", "3000 to 5500")) check("a region can say both ends", { on(n), needs(n) }, { { { min = "1000", range = true }, { min = "3000", range = true } }, { from = 1000, to = 3000, far = 5500 } })
n = sheet("1000 to 3000") check("typed", { on(n), needs(n) }, { { { min = "1000", range = true } }, { from = 1000, to = 1000, far = 3000 } })
n = sheet("$region", nil, loops("walk to run", "idle"), "Way") check("a region called walk to run is a name", { on(n), needs(n) }, { { { min = "walk to run", names = true }, { min = "idle", names = true } }, { labels = { "walk to run", "idle" } } })
n = sheet("$region", nil, loops("-20", "-10")) check("below zero", needs(n), { from = -20, to = -10, far = 0 })
n = sheet("$region", nil, loops("800")) check("a single place", needs(n), { from = 800, to = 800, far = 801 })
local layers = {} for _, t in ipairs { "Exhaust", "Intake" } do for _, r in ipairs(t == "Intake" and { "0", "4000" } or { "0", "2000", "4000" }) do layers[#layers + 1] = file { track = t, region = r } end end
n = build({ E("Engine", R("sheet", "RPM", { track("$track", one(R("position", "$region"))) })) }, layers) check("every track for itself", { on(n), needs(n).far }, { { { min = "0", next = 2000 }, { min = "2000", next = 4000 }, { min = "4000" }, { min = "0", next = 4000 }, { min = "4000" } }, 6000 })
n = build({ E("Engine", R("sheet", "RPM", { track("$region", one(R("position", "$region"))) })) }, loops("0", "2000", "4000")) check("a track for each sound", on(n), { { min = "0", next = 2000 }, { min = "2000", next = 4000 }, { min = "4000" } })
n = build({ E("Engine", R("sheet", "$track", { track("x", multi(R("position", "$region"))) })) }, layers) check("a sheet for each track", { needs(n, "Exhaust").to, needs(n, "Intake").to, #find(n, "GroupTrack")["in"] }, { 4000, 4000, 5 })
n, p = build({ E("Engine", R("sheet", "RPM", { track("$region") })) }, loops("1", "2")) check("without a Position they all cover the whole sheet, and the row says so", { p, on(n), find(n, "SingleSound").on.p }, { {}, {}, "RPM" })

-- what cannot work. Every row goes where + offers it
local function where(row)
  local t = row.t
  if t == "Event" then return row end
  if t == "GroupTrack" or t == "LoopRegion" or t == "NamedMarker" or t == "TempoMarker" then return E("E", T(row)) end
  if t == "position" or t == "condition" or t == "loop" then return E("E", T(track("x", multi(row)))) end
  if t == "volume" or t == "MultiSound" then return E("E", T(track("x", row))) end
  if t == "crossfade" then return E("E", R("sheet", "RPM", { row })) end
  return E("E", row)
end
local function says(name, row, want, long, files, more, top)
  local _, problems = build({ top or where(row) }, files or steps("grass", "stone"), more)
  check(name, { row.bad or "fine", problems[1] or "nothing" }, { want, long or problems[1] or "nothing" })
end
local function on_sheet(row) return E("E", R("sheet", "RPM", { track("x", multi(row)) })) end
says("unknown wildcard", R("Event", "$foo_$track"), "Unknown wildcard", "$foo is not a REAPER wildcard.")
says("empty", R("GroupTrack", " "), "Required", "Audio Track cannot be empty.")
says("an empty setting", R("position", ""), "Required", "Position cannot be empty.")
local row = R("position", "") says("an empty place", row, "Required", "Position requires a value of RPM.", nil, nil, on_sheet(row))
says("an instrument needs no name", R("MultiSound", ""), "fine")
says("a Timeline has no text", R("timeline", ""), "fine")
says("a track without a name", R("GroupTrack", "$track"), "Missing name", "Audio Track has no name for 2 files.", steps("grass", ""))
says("two buses for one event", R("output", "B-$track"), "One name only", "Output Bus accepts one name. This text results in B-grass and B-stone.")
says("the same bus for all files", R("output", "B-$region"), "fine")
says("a bus without a name", R("output", "$track"), "Missing name", "Output Bus has no name.", steps(""))
says("no track in a region", R("LoopRegion", "$track"), "Not available", "$track is not available in Loop Region. Available wildcards: $region, $regionnumber.", nil, { markers = { marker("a", 1, 0, 1) } })
row = R("condition", "Section = $track") says("nor in a row inside it", row, "Not available", nil, nil, { markers = { marker("a", 1, 0, 1) } }, E("E", T(R("LoopRegion", "$region", { row }))))
says("unknown in a marker", R("NamedMarker", "$foo"), "Unknown wildcard", "$foo is not a REAPER wildcard.")
says("no =", R("condition", "Surface"), "Missing =", "Parameter Condition requires a parameter and a value, for example Surface = grass.")
says("no value", R("condition", "Surface = "), "Missing value", "Parameter Condition requires a value for Surface.")
says("$position with other text", R("position", "$position-7"), "Invalid $position")
says("$position alone", R("position", "$position"), "fine")
says("$position needs WAV", R("position", "$position"), "Requires WAV", nil, { file { track = "a", ext = ".ogg" } })
says("a Position that is no number", R("position", "$track"), "Must be a number", 'Position requires a number. This text results in "grass".', steps("grass"))
row = R("position", "$position") says("a time on a sheet", row, "Timeline only", "$position is a time and works on the Timeline only. On a Parameter Sheet, Position is a value of RPM.", nil, nil, on_sheet(row))
says("Loop", R("loop", "maybe"), "Invalid value", "Loop accepts on or off.")
says("Action Sheet", R("ActionSheet", "both"), "Invalid value", "Action Sheet accepts Concurrent or Consecutive.")
says("a crossfade that is no number", R("crossfade", "wide"), "Must be a number", "Crossfade requires a number.")
says("fine", R("GroupTrack", "$track-7"), "fine")
-- The Timeline looks like a parameter in FMOD
says("a curve over the Timeline", R("volume", "Timeline"), "Reserved name", "Timeline is a reserved name in FMOD. Use another parameter name.")
says("a condition on the Timeline", R("condition", "timeline = 2"), "Reserved name", "Timeline is a reserved name in FMOD. Use another parameter name.")
says("the Timeline as a sheet", R("sheet", "Timeline"), "Reserved name", "Timeline is a reserved name in FMOD. Use another parameter name.")
says("a track called Timeline", R("volume", "$track"), "Reserved name", nil, steps("Timeline"))

-- File Filter
local only = R("only", "$track*") n = build({ E("$track", only) }, two) check("a wildcard and * together", { #n, only.count }, { 2, 4 })
local none = E("ui", R("only", "ui_*")) n, p = build({ none, R("Event", "$track") }, steps("grass")) check("nothing fits: no empty event", { #n, none.count, #p }, { 1, 0, 0 })
n = build({ E("Voice", T(track("x", R("ProgrammerSound", "line")))) }, steps("grass")) check("a Programmer Instrument has no sounds of its own", tree(n), { { "Event:Voice", { { "GroupTrack:x", { "ProgrammerSound:line" } } } } })
-- tempo
local tempos = { { tempo = 90, start = 0, stop = 0, num = 3, den = 4, guid = "a" }, { tempo = 140, start = 5, stop = 5, num = 4, den = 4, guid = "b" }, { tempo = 60, start = 99, stop = 99, num = 4, den = 4, guid = "c" } }
n, p = build({ E("Music", T(R("TempoMarker", "$tempo"))) }, { file { start = 2, length = 10 } }, { tempos = tempos }) local found = {} for _, x in ipairs(n[1]["in"]) do if x.t == "TempoMarker" then found[#found + 1] = { set(x, "position"), set(x, "tempo"), set(x, "timeSignatureNumerator") } end end
check("an event has the tempo it starts in, and every change after that", { found, #p }, { { { 0, 90, 3 }, { 3, 140, 4 } }, 0 })
local typed = R("TempoMarker", "120") build({ E("Music", T(typed)) }, steps("grass"), { tempos = tempos }) check("the tempo comes from REAPER", typed.bad, "Use $tempo")

-- Markers and regions of several events
local two_regions = { file { track = "x", region = "a", start = 0, length = 2 }, file { track = "x", region = "b", start = 10, length = 2 } }
local here = { markers = { marker("hit", 1, 1), marker("a", 1, 0, 2), marker("b", 2, 10, 12) } }
local hits = R("NamedMarker", "$marker") build({ E("$region", T(hits)) }, two_regions, here) check("the last event has no marker, the first one has", hits.count, 1)
local loops = R("LoopRegion", "$REGION") n = build({ E("$region", T(loops)) }, two_regions, here) check("$REGION is $region", { loops.count, find(n, "LoopRegion", "b") ~= nil }, { 2, true })
says("no markers in a region", R("LoopRegion", "$marker"), "Not available", "$marker is not available in Loop Region. Available wildcards: $region, $regionnumber.", nil, here)
says("nor their numbers", R("LoopRegion", "x$markernumber"), "Not available", nil, nil, here)
says("a Destination Marker can have regions", R("NamedMarker", "$region"), "fine", nil, nil, here)
local whole = R("sheet", "RPM", { track("$track") }) build({ E("$region", whole) }, { file { track = "x", region = "a" }, file { track = "y", region = "a" }, file { track = "x", region = "b" } }) check("one event has several sounds over the whole range", whole.whole, true)

-- Events with one parameter
local function engine(name, at) return E(name, R("sheet", "RPM", { track("x", multi(R("position", at))) })) end
n = build({ engine("A", "10"), engine("B", "50 to 90") }, two) check("they ask for the same range", { needs(n), needs({ n[2] }) }, { { from = 10, to = 50, far = 90 }, { from = 10, to = 50, far = 90 } })
local function surfaces(name, at) return E(name, T(track("x", multi(R("condition", "Surface = " .. at))))) end
n = build({ surfaces("A", "grass"), surfaces("B", "stone") }, two) check("and for the same labels", { needs(n), needs({ n[2] }) }, { { labels = { "grass", "stone" } }, { labels = { "grass", "stone" } } })
n = build({ surfaces("A", "3"), surfaces("B", "stone") }, two) check("numbers and names stay apart", { needs(n), needs({ n[2] }) }, { { lo = 3, hi = 3 }, { labels = { "stone" } } })

-- What FMOD gets
local function packed(rows) local out = {} plan.each(rows, function(row, up) row.home = up and "Cars" or nil end) for _, x in ipairs(plan.pack(build(rows, two))[1]["in"]) do if x.t == "parameter" then out[#out + 1] = { x.n, x.free or false } end end return out end
check("a parameter without a folder can be in any", packed { E("Cars/Engine", R("sheet", "RPM")) }, { { "Cars/RPM", true } })
check("one with a folder is only there", packed { E("Cars/Engine", R("sheet", "Cars/RPM")) }, { { "Cars/RPM", false } })
check("also when only one of its rows has it", packed { E("Cars/Engine", R("sheet", "RPM", { track("$track", multi(R("position", "1"), R("condition", "Cars/RPM = 1"))) })) }, { { "Cars/RPM", false } })
two[1].to = "Cars/new name.wav" check("a file has its name in REAPER and its path in FMOD", { plan.pack(build({ E("Cars/Engine") }, two))[1]["in"][1]["in"][1].files[1].n, plan.pack(build({ E("Cars/Engine") }, two))[1]["in"][1]["in"][1].files[1].f }, { two[1].file, "Cars/new name.wav" })
print(ok .. " ok, " .. bad .. " failed")
