-- Where events go: the Event Folder and the Event row together. Run from the repo: lua tests/unit/folder.lua
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local plan = require "plan"
local ok, bad = 0, 0
local W = { a = { region = "jump", track = "Hero" }, b = { region = "land", track = "Hero" }, c = { region = "door", track = "" } }
local function files(texts)
  local out = {}
  for _, k in ipairs { "a", "b", "c" } do
    local f = { file = k .. ".wav", src = k, wav = true, w = {}, start = 0, stop = 1, offset = 0, length = 1 }
    for _, t in ipairs(texts) do f.w[t] = t:gsub("%$(%a+)", W[k]) end
    out[#out + 1] = f
  end
  return out
end
local function case(folder, row, want, problem)
  local rows = { { id = "2", t = "Event", n = "Event", v = row, rows = {} } }
  local texts = plan.texts(rows, folder)
  for _, t in ipairs(texts) do assert(not t:find("event:"), "REAPER must never see event:/") end
  local nodes, problems = plan.build(rows, { files = files(texts), markers = {}, tempos = {} }, { Event = { root = true } }, folder)
  local got = {} for i, n in ipairs(nodes) do got[i] = n.n end
  local s = table.concat(got, ", ")
  if s == want and problems[1] == problem then ok = ok + 1 else bad = bad + 1 print(("FAIL %q + %q\n  got  %s  %s\n  want %s  %s"):format(folder, row, s, tostring(problems[1]), want, tostring(problem))) end
end
case("", "$region", "jump, land, door")
case("Player", "$region", "Player/jump, Player/land, Player/door")
case("Player/", "/$region", "Player/jump, Player/land, Player/door")
case(" Player / Steps ", "$region", "Player/Steps/jump, Player/Steps/land, Player/Steps/door")
case("event:/Player", "$region", "Player/jump, Player/land, Player/door")
case("Player\\Steps", "$region", "Player/Steps/jump, Player/Steps/land, Player/Steps/door")
case("Player", "all", "Player/all")
case("$track", "all", "Hero/all, all")
case("SFX/$track", "$region", "SFX/Hero/jump, SFX/Hero/land, SFX/door")
case("Player", "event:/UI/$region", "UI/jump, UI/land, UI/door")
case("Player", "Steps/$region", "Player/Steps/jump, Player/Steps/land, Player/Steps/door")
case("Player", "", "", "Type a name in the Event row.")
case("Player", "Steps/", "", "Type a name in the Event row.")
case("", "Player/$region", "Player/jump, Player/land, Player/door")
print(ok .. " ok, " .. bad .. " failed")
