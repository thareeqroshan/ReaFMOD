-- What the list under a box offers. Run from the repo: lua tests/unit/list.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local L = require "list"
local ok, bad = 0, 0
local files = {} for _, t in ipairs { "grass", "stone", "wood", "mud" } do for n = 1, 2 do files[#files + 1] = { w = { ["$track"] = t, ["$region"] = "step", ["$regionnumber"] = "0" .. n } } end end
local WILD = { "$track", "$region", "$regionnumber" }
local PARAMETERS = { { n = "Player/", folder = true }, { n = "Player/Surface", l = { "grass", "stone" } }, { n = "RPM" }, { n = "Speed" } }
local function parameters(more) local e = { names = PARAMETERS, title = "Existing in FMOD", home = "", wild = {} } for k, v in pairs(more or {}) do e[k] = v end return e end
local function case(name, t, v, q, env, want, folders)
  env.files, env.wild = env.files or files, env.wild or WILD
  local o = {}
  for _, s in ipairs(L[folders and "folders" or "list"]({ t = t, v = v }, q, env)) do
    if s.says then o[#o + 1] = "!" .. s.says end
    if s.title then o[#o + 1] = "[" .. s.title .. "]" end
    for _, x in ipairs(s.gives or {}) do o[#o + 1] = x.n .. "=" .. x.s end
    for _, x in ipairs(s.items or {}) do o[#o + 1] = (x.on and "* " or "") .. ("> "):rep(x.deep or 0) .. (x.open and "- " or x.open == false and "+ " or "") .. x.label .. (x.folder and "/" or "") .. (x.text ~= x.label and " -> " .. x.text .. (x.more and "…" or "") or "") .. (x.hint ~= "" and " (" .. x.hint .. (x.at or "") .. ")" or "") end
    if s.rest then o[#o + 1] = "+" .. s.rest end
  end
  local got = table.concat(o, "\n    ")
  want = table.concat(want, "\n    ")
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got\n    %s\n  want\n    %s"):format(name, got, want)) end
end
local tracks = function() return { names = { { n = "grass" }, { n = "stone" } }, title = "In Footsteps" } end
case("just opened", "GroupTrack", "x", nil, tracks(), { "[In Footsteps]", "grass", "stone", "[REAPER wildcards]", "$track (grass, stone, wood, …)", "$region (step)", "$regionnumber (01, 02)" })
case("part of a name", "GroupTrack", "gr", "gr", tracks(), { "gr (New)", "[In Footsteps]", "grass" })
case("the whole name", "GroupTrack", "Grass", "Grass", { names = { { n = "a grass" }, { n = "grass" } }, title = "In Footsteps", wild = {} }, { "[In Footsteps]", "grass", "a grass" })
case("text before a wildcard", "GroupTrack", "Step-", "Step-", tracks(), { "Step- (New)", "[REAPER wildcards]", "Step-$track (Step-grass, Step-stone, Step-wood, …)", "Step-$region (Step-step)", "Step-$regionnumber (Step-01, Step-02)" })
case("part of a wildcard", "GroupTrack", "$re", "$re", tracks(), { "[REAPER wildcards]", "$region (step)", "$regionnumber (01, 02)" })
local gives = { { n = "grass-7", s = "New" }, { n = "stone", s = "In FMOD" } }
local env = tracks() env.gives = gives case("a finished text", "GroupTrack", "$track-7", "$track-7", env, { "[Result]", "grass-7=New", "stone=In FMOD" })
env = tracks() env.gives = gives case("$region is one, and could go on", "GroupTrack", "$region", "$region", env, { "[Result]", "grass-7=New", "stone=In FMOD", "[REAPER wildcards]", "$regionnumber (01, 02)" })
env = tracks() env.why = "$foo is not a REAPER wildcard." case("not a wildcard", "GroupTrack", "$foo", "$foo", env, { "!$foo is not a REAPER wildcard." })
case("a condition starts with a parameter", "condition", "", nil, parameters(), { "[Existing in FMOD]", "RPM -> /RPM = …", "Speed -> /Speed = …", "Surface -> Player/Surface = … (In Player)" })
case("part of a parameter", "condition", "sp", "sp", parameters { home = "Vehicles" }, { "sp -> sp = … (New)", "[Existing in FMOD]", "Speed -> /Speed = …" })
case("a space, and the = comes next", "condition", "Grip ", "Grip ", parameters { wild = WILD }, { "Grip  -> Grip  = … (New)" })
case("then a value", "condition", "Player/Surface = ", "Surface = ", parameters { wild = WILD }, { "[REAPER wildcards]", "$track -> Player/Surface = $track (grass, stone, wood, …)", "$region -> Player/Surface = $region (step)", "$regionnumber -> Player/Surface = $regionnumber (01, 02)", "[Surface labels]", "grass -> Player/Surface = grass", "stone -> Player/Surface = stone" })
case("opened again: other values of the one in the folder of the event", "condition", "Surface = grass", nil, parameters { home = "Player" }, { "[Surface labels]", "grass -> Surface = grass", "stone -> Surface = stone" })
case("a new value", "condition", "Surface = sn", "Surface = sn", parameters(), { "sn -> Surface = sn (New)" })
case("the place on a sheet", "position", "", nil, parameters { parameter = "RPM", wild = { "$regionnumber" } }, { "[REAPER wildcards]", "$regionnumber (01, 02)" })
case("a typed place", "position", "1000", "1000", parameters { parameter = "RPM" }, {})
case("a label", "position", "gr", "gr", parameters { parameter = "Player/Surface" }, { "gr (New)", "[Surface labels]", "grass" })
case("an Action Sheet", "ActionSheet", "Concurrent", nil, {}, { "Concurrent", "Consecutive" })
case("opened again: what it gives, then other names", "GroupTrack", "$track", nil, (function() local e = tracks() e.gives = {} for i = 1, 7 do e.gives[i] = { n = "t" .. i, s = "new" } end return e end)(), { "[Result]", "t1=new", "t2=new", "t3=new", "t4=new", "+3 more", "[In Footsteps]", "grass", "stone", "[REAPER wildcards]", "$track (grass, stone, wood, …)", "$region (step)", "$regionnumber (01, 02)" })
case("one bank for each track, so not $regionnumber", "bank", "", nil, { names = { { n = "Player" } }, title = "Existing in FMOD", home = "", single = { { files[1], files[2] }, { files[3], files[4] } } }, { "[Existing in FMOD]", "Player", "[REAPER wildcards]", "$track (grass, stone, wood, …)", "$region (step)" })
case("a number offers numbers", "crossfade", "", nil, { number = true }, { "[REAPER wildcards]", "$regionnumber (01, 02)" })
case("a typed number is just that", "crossfade", "500", "500", { number = true, wild = {} }, {})
case("Position", "position", "", nil, { number = true, special = { { "$position", "Offset from region start" }, { "$start", "Project time" } } }, { "[REAPER wildcards]", "$position (Offset from region start)", "$start (Project time)", "$regionnumber (01, 02)" })
case("on or off", "loop", "on", nil, {}, { "on", "off" })
case("regions", "LoopRegion", "", nil, { files = {}, markers = { { name = "Calm", number = 1, region = true }, { name = "hit", number = 5 }, { name = "Tense", number = 2, region = true } }, wild = { "$region", "$regionnumber" } }, { "[REAPER wildcards]", "$region (Calm, Tense)", "$regionnumber (1, 2)" })
local many = {} for i = 1, 40 do many[i] = { n = ("e%02d"):format(i) } end
case("on or off, typed", "loop", "off", "off", {}, { "off" })
case("a choice that is not there", "ActionSheet", "x", "x", {}, {})
case("what is typed comes before what is selected in FMOD", "Event", "Foot", "Foot", { names = { { n = "Other/Footsteps", now = true }, { n = "Foot" } }, title = "Existing in FMOD", home = "", wild = {} }, { "[Existing in FMOD]", "Foot", "Footsteps -> Other/Footsteps (Selected in FMOD)" })
case("labels of a parameter in another folder", "condition", "Surface = ", nil, parameters { home = "Vehicles" }, { "[Surface labels]", "grass -> Surface = grass", "stone -> Surface = stone" })
case("but not when somebody chose a folder", "condition", "Other/Surface = ", nil, parameters { home = "Vehicles" }, {})
case("$REGION is $region", "LoopRegion", "$REGION", "$REGION", { files = {}, markers = { { name = "Calm", number = 1, region = true }, { name = "hit", number = 5 } }, wild = { "$region", "$regionnumber" } }, { "[REAPER wildcards]", "$regionnumber (1)" })
for _, c in ipairs { { "$tr", nil }, { "$track", true }, { "$track-", true }, { "$", nil }, { "$TRACK", true } } do -- before it is known what the text gives, Enter must not make it longer
  local s = L.list({ t = "GroupTrack", v = c[1] }, c[1], { files = files, wild = { "$track", "$tracknumber", "$region" }, gives = {} })
  if #s > 0 and (s[1].can or nil) == c[2] then ok = ok + 1 else bad = bad + 1 print("FAIL Enter behind " .. c[1]) end
end
case("many", "GroupTrack", "", nil, { names = many, title = "In Footsteps", wild = {} }, { "[In Footsteps]", "e01", "e02", "e03", "e04", "e05", "e06", "e07", "e08", "+32 more. Type to search." })

-- names in folders: the list under the name has names, first those in the same folder
case("opened", "sheet", "Load", nil, parameters { home = "Player" }, { "[Existing in FMOD]", "Surface -> Player/Surface (In Player)", "RPM -> /RPM", "Speed -> /Speed" })
case("one that is there", "sheet", "Player/Surface", nil, parameters(), { "[Existing in FMOD]", "* Surface -> Player/Surface (In Player)", "RPM -> /RPM", "Speed -> /Speed" })
case("a wildcard stays in the folder", "sheet", "Player/", nil, parameters { wild = { "$region" } }, { "[Existing in FMOD]", "Surface -> Player/Surface (In Player)", "RPM -> /RPM", "Speed -> /Speed", "[REAPER wildcards]", "$region -> Player/$region (step)" })
case("a new name in a folder", "sheet", "Player/Load", "Load", parameters { home = "Vehicles" }, { "Load -> Player/Load (New)" })
case("a name goes next to the event", "sheet", "Load", "Load", parameters { home = "Vehicles" }, { "Load (New)" })
case("or in no folder", "sheet", "/Load", "Load", parameters { home = "Vehicles" }, { "Load -> /Load (New)" })
case("a new one in a folder somebody chose", "sheet", "UI/Surface", "Surface", parameters { home = "Vehicles" }, { "Surface -> UI/Surface (New)", "[Existing in FMOD]", "Surface -> Player/Surface (In Player)" })
case("the whole name finds it in any folder", "sheet", "surface", "surface", parameters { home = "Vehicles" }, { "[Existing in FMOD]", "Surface -> Player/Surface (In Player)" })
case("an event is only in its own folder", "Event", "Steps", "Steps", { names = { { n = "Player/", folder = true }, { n = "Player/Steps", now = true } }, title = "Existing in FMOD", home = "", wild = {} }, { "Steps (New)", "[Existing in FMOD]", "Steps -> Player/Steps (Selected in FMOD)" })
case("what is selected in FMOD comes first", "Event", "$region", nil, { names = { { n = "A/" , folder = true }, { n = "A/One" }, { n = "A/Two", now = true } }, title = "Existing in FMOD", home = "", wild = {} }, { "[Existing in FMOD]", "Two -> A/Two (Selected in FMOD)", "One -> A/One (In A)" })

-- and the list under the folder has folders
local function folders(name, t, v, q, env, want) case(name, t, v, q, env, want, true) end
local TREE = { { n = "Player/", folder = true }, { n = "Player/Steps/", folder = true }, { n = "Player/Surface" }, { n = "UI/", folder = true, now = true }, { n = "RPM" } }
local function tree(home) return { names = TREE, home = home, wild = { "$track" } } end
folders("a parameter", "sheet", "Load", nil, tree("Vehicles"), { "* Same folder as event/ -> Load (Vehicles)", "No folder/ -> /Load", "+ Player/ -> Player/Load", "UI/ -> UI/Load (Selected in FMOD)", "+Search or create a folder" })
folders("not the same folder twice", "sheet", "/Load", nil, tree("UI"), { "Same folder as event/ -> Load (UI)", "* No folder/ -> /Load", "+ Player/ -> Player/Load", "+Search or create a folder" })
folders("the parameter is in another folder", "sheet", "Surface", nil, tree("UI"), { "Same folder as event/ -> UI/Surface (UI)", "No folder/ -> /Surface", "* - Player/ -> Player/Surface", "> Steps/ -> Player/Steps/Surface", "+Search or create a folder" })
folders("and somebody wants a new one", "sheet", "UI/Surface", nil, tree("UI"), { "* Same folder as event/ -> UI/Surface (UI)", "No folder/ -> /Surface", "+ Player/ -> Player/Surface", "+Search or create a folder" })
folders("its event is in no folder", "sheet", "Player/Load", nil, tree(""), { "No folder/ -> /Load", "* - Player/ -> Player/Load", "> Steps/ -> Player/Steps/Load", "UI/ -> UI/Load (Selected in FMOD)", "+Search or create a folder" })
folders("an event without a name yet", "Event", "", nil, tree(""), { "* No folder/ -> …", "+ Player/ -> Player/…", "UI/ -> UI/… (Selected in FMOD)", "+Search or create a folder" })
folders("typed", "Event", "ste/Jump", "ste", tree(""), { "ste/ -> ste/Jump (New)", "[Existing in FMOD]", "Steps/ -> Player/Steps/Jump (In Player)" })
folders("typed one that is there", "Event", "x/Jump", "player", tree(""), { "[Existing in FMOD]", "Player/ -> Player/Jump" })
folders("a new one in another one", "condition", "Surface = grass", "Player/New", tree("UI"), { "New/ -> Player/New/Surface = grass (New in Player)" })
folders("half a wildcard", "Event", "SFX/$t/Jump", "SFX/$t", tree(""), { "[REAPER wildcards]", "SFX/$track/ -> SFX/$track/Jump (SFX/grass, SFX/stone, SFX/wood, …)" })
folders("a wildcard", "Event", "$track/Jump", "$track", tree(""), { "$track/ -> $track/Jump (grass, stone, wood, …)" })
folders("a bus is in a bus", "output", "SFX", nil, { names = { { n = "Master Bus" }, { n = "Music" }, { n = "SFX" }, { n = "SFX/Cars" } }, home = "", wild = {} }, { "* Master Bus/ -> SFX", "Music/ -> Music/SFX", "+ SFX/ -> SFX/SFX", "+Search or create a bus" })
local DEEP = { { n = "Player/", folder = true }, { n = "Player/Steps/", folder = true }, { n = "Player/Steps/Snow/", folder = true }, { n = "Player/Voice/", folder = true }, { n = "Players/", folder = true }, { n = "UI/", folder = true }, { n = "UI/Menu/", folder = true } }
local function deep(open, home) return { names = DEEP, home = home or "", wild = {}, open = open } end
folders("a tree: closed, with an arrow where more is inside", "Event", "x", nil, deep(), { "* No folder/ -> x", "+ Player/ -> Player/x", "Players/ -> Players/x", "+ UI/ -> UI/x", "+Search or create a folder" })
folders("one opened", "Event", "x", nil, deep { ["player/"] = true }, { "* No folder/ -> x", "- Player/ -> Player/x", "> + Steps/ -> Player/Steps/x", "> Voice/ -> Player/Voice/x", "Players/ -> Players/x", "+ UI/ -> UI/x", "+Search or create a folder" })
folders("the way to the folder of the row is open", "Event", "Player/Steps/Snow/x", nil, deep(), { "No folder/ -> x", "- Player/ -> Player/x", "> - Steps/ -> Player/Steps/x", "* > > Snow/ -> Player/Steps/Snow/x", "> Voice/ -> Player/Voice/x", "Players/ -> Players/x", "+ UI/ -> UI/x", "+Search or create a folder" })
folders("and can be closed", "Event", "Player/Steps/Snow/x", nil, deep { ["player/"] = false }, { "No folder/ -> x", "+ Player/ -> Player/x", "Players/ -> Players/x", "+ UI/ -> UI/x", "+Search or create a folder" })
folders("the folder of the event has more inside", "sheet", "x", nil, deep(nil, "UI"), { "* Same folder as event/ -> x (UI)", "No folder/ -> /x", "+ Player/ -> Player/x", "Players/ -> Players/x", "- UI/ -> UI/x", "> Menu/ -> UI/Menu/x", "+Search or create a folder" })
folders("typing finds closed ones", "Event", "men/x", "men", deep(), { "men/ -> men/x (New)", "[Existing in FMOD]", "Menu/ -> UI/Menu/x (In UI)" })

-- a "/" in the name box
local words = require "words"
local function typed(t, v, text, home, own, want, name)
  local a, b = words.typed({ t = t, v = v }, text, home, own)
  if a == want and b == name then ok = ok + 1 else bad = bad + 1 print(("FAIL typed %q in %q: %s, %s"):format(text, v, tostring(a), b)) end
end
typed("sheet", "Load", "Load2", "Vehicles", nil, nil, "Load2")
typed("sheet", "Load", "Shared/", "Vehicles", nil, "Shared", "")
typed("sheet", "Vehicles/Load", "Shared/Load", "Vehicles", nil, "Shared", "Load") -- it looks like "same as the event"
typed("sheet", "Vehicles/", "Deep/", "Vehicles", true, "Vehicles/Deep", "")
typed("sheet", "Shared/Load", "Deep/Load", "Vehicles", nil, "Shared/Deep", "Load")
typed("sheet", "Shared/Load", "/Load", "Vehicles", nil, "", "Load")
typed("condition", "Load = 1", "Load = a/b", "Vehicles", nil, nil, "Load = a/b")
typed("condition", "Load = 1", "Shared/Load = a/b", "Vehicles", nil, "Shared", "Load = a/b")
typed("Event", "Player/Steps", "event:/UI\\Click", "", nil, "UI", "Click")
typed("Event", "Player/Steps", "Deep/Click", "", nil, "Player/Deep", "Click")
typed("Event", "Steps", "Player/Steps", "", nil, "Player", "Steps")
typed("output", "SFX", "SFX/Cars", "", nil, "SFX", "Cars")

-- what the box says when somebody is done with it
local function done(t, v, want, more)
  local e = parameters(more) e.files = files
  local got = L.done({ t = t, v = v }, e)
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL done with %q\n  got  %s\n  want %s"):format(v, got, want)) end
end
local V = { home = "Vehicles" }
done("sheet", "Load", "Load", V) -- goes with its event
done("sheet", "surface", "Surface", V) -- it is found in any folder
done("sheet", "Other/surface", "Other/surface", V) -- but not when somebody chose one
done("sheet", "Player/surface", "Player/Surface", V)
done("sheet", "rpm", "RPM", V)
done("sheet", "/Load", "/Load", V)
done("sheet", "Other/Load", "Other/Load", V)
done("sheet", "Player/", "Player/", V)
done("sheet", "", "", V)
done("sheet", "$region_$track", "$region_$track", V)
done("volume", "$track_Volume", "$track_Volume", { home = "Vehicles", names = { { n = "Mix/wood_Volume" } } })
done("condition", "Load = $track", "Load = $track", V)
done("condition", "surface = a/b", "Surface = a/b", V)
done("condition", "Player/Surface = grass", "Player/Surface = grass", V)
done("Event", "Click", "Click", { names = { { n = "UI/Click" } } })
done("Event", "ui/click", "UI/Click", { names = { { n = "UI/Click" } } })
done("output", "cars", "SFX/Cars", { names = { { n = "SFX" }, { n = "SFX/Cars" } } })
done("output", "Music/cars", "Music/cars", { names = { { n = "SFX" }, { n = "SFX/Cars" } } })
done("position", "1000", "1000", { home = "", parameter = "RPM" })
done("GroupTrack", "a/b", "a/b", { home = false })
print(ok .. " ok, " .. bad .. " failed")
