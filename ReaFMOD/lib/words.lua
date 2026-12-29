-- @noindex
-- Every kind of row, in FMOD's and REAPER's own words, and what + offers in it.
-- Capitals: an object in FMOD, with the name its scripting API uses. Small letters: something that belongs to the row above.
--   n: its name, icon, v: what a new row starts with, add: what + offers in it
--   track, inst, logic: what it is. files: how many sounds it holds, one or many. each: it is for every instrument in the row above
--   once: a second one would make no sense, names: what the list under its box shows from FMOD, empty: its box can be empty
local W = {}

local instrument = { "sheet", "crossfade", "condition", "position", "loop", "only" }
W.rows = {
  folder = { n = "Event Folder", icon = "folder", names = "folder", empty = true },
  Event = { n = "Event", icon = "event", v = "$region", names = "Event", add = { "GroupTrack", "SingleSound", "MultiSound", "SoundScatterer", "ProgrammerSound", "condition", "sheet", "crossfade", "position", "NamedMarker", "LoopRegion", "TempoMarker", "output", "bank", "only" } },
  GroupTrack = { n = "Audio Track", icon = "track", v = "$track", names = "GroupTrack", track = true, add = { "SingleSound", "MultiSound", "SoundScatterer", "ProgrammerSound", "condition", "sheet", "crossfade", "position", "volume", "only" } },
  SingleSound = { n = "Single Instrument", icon = "inst", v = "Single Instrument", names = "SingleSound", inst = true, files = "one", empty = true, add = instrument },
  MultiSound = { n = "Multi Instrument", icon = "inst", v = "Multi Instrument", names = "MultiSound", inst = true, files = "many", empty = true, add = instrument },
  SoundScatterer = { n = "Scatterer Instrument", icon = "inst", v = "Scatterer Instrument", names = "SoundScatterer", inst = true, files = "many", empty = true, add = instrument },
  ProgrammerSound = { n = "Programmer Instrument", icon = "inst", v = "Programmer Instrument", names = "ProgrammerSound", inst = true, empty = true, add = instrument }, -- the game gives it its sounds
  NamedMarker = { n = "Destination Marker", icon = "marker", v = "$marker", names = "NamedMarker", logic = "marker", empty = true },
  LoopRegion = { n = "Loop Region", icon = "loop", v = "$region", names = "LoopRegion", logic = "region", empty = true, add = { "condition" } },
  TempoMarker = { n = "Tempo Marker", icon = "marker", v = "$tempo", logic = "marker" },
  sheet = { n = "Parameter Sheet", icon = "curve", names = "parameter", each = true, once = true },
  crossfade = { n = "Crossfade", icon = "dial", each = true, once = true },
  condition = { n = "Parameter Condition", icon = "curve", names = "parameter", each = true },
  position = { n = "Position", icon = "dial", v = "$position", each = true, once = true },
  loop = { n = "Loop", icon = "dial", v = "on", each = true, once = true },
  volume = { n = "Volume Automation", icon = "curve", v = "$track_Volume", names = "parameter" },
  output = { n = "Output Bus", icon = "dial", names = "bus", once = true },
  bank = { n = "Bank", icon = "dial", names = "bank", once = true },
  only = { n = "Only files named", icon = "dial", v = "*" },
  parameter = { n = "Parameter" }, -- has no row: an event gets every parameter its rows use
}
for t, x in pairs(W.rows) do x.t = t end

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

-- What + offers in a row, without what would make no sense next to the rows that are there
function W.menu(row)
  local has, out = {}, {}
  for _, c in ipairs(row.rows) do has[c.t] = c.v end
  if not (has.sheet and has.sheet:find("=", 1, true)) then has.crossfade = "" end -- it needs places on a sheet
  if has.sheet then has.position = "" end -- the place on a sheet is in the Parameter Sheet row, the one on the Timeline in the Position row
  if has.position and not has.sheet then has.sheet = "" end
  for _, t in ipairs(W.rows[row.t].add or {}) do if not (has[t] and W.rows[t].once) then out[#out + 1] = W.rows[t] end end
  return out
end

return W
