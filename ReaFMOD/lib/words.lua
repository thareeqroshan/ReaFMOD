-- @noindex
-- Every kind of row, in FMOD's and REAPER's own words, and what + offers in it: what comes next in FMOD, and nothing else.
-- An event has sheets, a sheet has tracks, a track has instruments. Rows can stop early, but they cannot skip one of these.
-- Capitals: an object in FMOD, with the name its scripting API uses. Small letters: something that belongs to the row above.
--   n: its name, icon, v: what a new row starts with, add: what + offers in it, choices: the only texts for its box, plain: it has no box
--   sheet, track, inst, logic: what it is. files: how many sounds it holds, one or many, wild: the wildcards of a row that REAPER's files are not for
--   once: a second one would make no sense, timed: not on an Action Sheet, names: what the list under its box shows from FMOD, empty: its box can be empty
local W = {}

local instrument = { "position", "condition", "loop", "only" }
W.rows = {
  Event = { n = "Event", icon = "event", v = "$region", names = "Event", add = { "timeline", "sheet", "ActionSheet", "output", "bank", "only" } },
  timeline = { n = "Timeline", icon = "timeline", sheet = true, once = true, plain = true, add = { "GroupTrack", "LoopRegion", "NamedMarker", "TempoMarker", "only" } },
  sheet = { n = "Parameter Sheet", icon = "curve", sheet = true, names = "parameter", add = { "GroupTrack", "crossfade", "only" } },
  ActionSheet = { n = "Action Sheet", icon = "actions", v = "Concurrent", sheet = true, once = true, choices = { "Concurrent", "Consecutive" }, add = { "SingleSound", "MultiSound", "ProgrammerSound", "only" } },
  GroupTrack = { n = "Audio Track", icon = "track", v = "$track", names = "GroupTrack", track = true, add = { "SingleSound", "MultiSound", "SoundScatterer", "ProgrammerSound", "volume", "only" } },
  SingleSound = { n = "Single Instrument", icon = "inst", names = "SingleSound", inst = true, files = "one", empty = true, add = instrument },
  MultiSound = { n = "Multi Instrument", icon = "inst", names = "MultiSound", inst = true, files = "many", empty = true, add = instrument },
  SoundScatterer = { n = "Scatterer Instrument", icon = "inst", names = "SoundScatterer", inst = true, files = "many", empty = true, add = instrument },
  ProgrammerSound = { n = "Programmer Instrument", icon = "inst", names = "ProgrammerSound", inst = true, empty = true, add = instrument }, -- the game gives it its sounds
  NamedMarker = { n = "Destination Marker", icon = "marker", v = "$marker", names = "NamedMarker", logic = "marker", empty = true, wild = { "$marker", "$markernumber", "$region", "$regionnumber" } },
  LoopRegion = { n = "Loop Region", icon = "loop", v = "$region", names = "LoopRegion", logic = "region", empty = true, wild = { "$region", "$regionnumber" }, add = { "condition" } },
  TempoMarker = { n = "Tempo Marker", icon = "marker", v = "$tempo", logic = "marker", wild = { "$tempo" } },
  crossfade = { n = "Crossfade", icon = "dial", once = true },
  position = { n = "Position", icon = "dial", v = "$position", once = true, timed = true },
  condition = { n = "Parameter Condition", icon = "curve", names = "parameter", timed = true },
  loop = { n = "Loop", icon = "dial", v = "on", once = true, choices = { "on", "off" } },
  volume = { n = "Volume Automation", icon = "curve", v = "$track_Volume", names = "parameter" },
  output = { n = "Output Bus", icon = "dial", names = "bus", once = true },
  bank = { n = "Bank", icon = "dial", names = "bank", once = true },
  only = { n = "Only files named", icon = "dial", v = "*" },
  parameter = { n = "Parameter" }, -- has no row: an event gets every parameter its rows use
}
for t, x in pairs(W.rows) do x.t = t end

-- Names of the whole project are in folders. A box shows the folder in front of the name, and its text has both: "Shared/RPM" is RPM in the
-- folder Shared, "SFX/Cars" the bus Cars in the bus SFX. A parameter without a folder is the one with this name in any folder, and a new one goes
-- where its event is. "/RPM" is in no folder.
-- All other names belong to one event.
W.paths = { Event = true, parameter = true, bus = true, bank = true }
W.none, W.master = "No folder", "Master Bus" -- every other bus is in the master bus
function W.tidy(path) return (path:gsub("^%s*%w+:/", ""):gsub("\\", "/"):gsub("%s*/[/%s]*", "/"):gsub("^[/%s]+", "")) end -- also what FMOD copies: "event:/UI/click"
function W.leaf(path) return path:match("^.*/([^/]+)/?$") or path:match("^[^/]*") end
function W.dir(path) return path:match("^(.*)/[^/]+/?$") or "" end

-- The folder of a row and the text behind it. No folder at all: the one of its event. "Shared/Surface = a/b" is Shared, and Surface = a/b
function W.split(row)
  local names, path, rest = W.rows[row.t].names, row.v, ""
  if not W.paths[names] then return nil, row.v end
  if row.t == "condition" then path, rest = row.v:match("^([^=]*)(.*)$") end
  if not path:find("[/\\]") then return names ~= "parameter" and "" or nil, row.v end
  path = W.tidy(path)
  return path:match("^(.*)/") or "", path:match("[^/]*$") .. rest
end
function W.join(row, folder, text)
  if not folder or folder == "" and W.rows[row.t].names ~= "parameter" then return text end
  return folder .. "/" .. text
end
-- The same two parts while somebody types a name. With a "/", what is before it goes behind the folder in front: "Steps/" makes Player into Player/Steps.
-- It replaces a folder that nobody chose, and a text such as "/RPM" or "event:/UI/click" says all of it. own: the folder was typed just now
function W.typed(row, v, home, own)
  local folder = W.split(row)
  local into, rest = W.split { t = row.t, v = v }
  if rest == v then return folder, v end
  local all = v:find("^%s*[/\\]") or v:find("^%s*%w+:/") or not folder or folder == "" or folder == home and not own
  return all and into or folder .. "/" .. into, rest
end
-- The folder for the new parameters of an event, as far as it is the same for everything that this Event row gives
function W.home(event) return W.tidy(event.v:match("^[^$]*")):match("^(.*)/") or "" end

function W.plural(w) return w .. (w:find("s$") and "es" or "s") end
function W.count(n, w) return n .. " " .. (n == 1 and w or W.plural(w)) end
-- "2 new Audio Tracks, 1 new Bank", from a list of types
function W.tally(list, before)
  local by, order = {}, {}
  for _, t in ipairs(list) do
    if not by[t] then by[t] = 0 order[#order + 1] = t end
    by[t] = by[t] + 1
  end
  for i, t in ipairs(order) do order[i] = W.count(by[t], before .. W.rows[t].n) end
  return table.concat(order, ", ")
end

-- What + offers in a row. sheet: the row of the sheet it is on
function W.menu(row, sheet)
  local has, out = {}, {}
  for _, c in ipairs(row.rows) do has[c.t] = true end
  for _, t in ipairs(W.rows[row.t].add or {}) do
    local x = W.rows[t]
    if not (x.once and has[t]) and not (x.timed and sheet and sheet.t == "ActionSheet") then out[#out + 1] = x end
  end
  return out
end

return W
