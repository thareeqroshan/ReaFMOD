-- @noindex
-- Turns rows and files into the tree of FMOD objects that will be made. The window shows this same tree,
-- so what you see is what gets built.
--
-- A row is { id, t = FMOD type, n = its name in FMOD, v = the text in the box, rows = rows inside it }.
-- Other kinds of t: "set:<setting>", "link:<link>" with to = <type>, "auto:<setting>" for automation, "only", "crossfade".
--
-- Three rules cover everything: a wildcard splits, the same name joins, and a row only sees what it can use
-- (Destination Marker sees markers, Loop Region sees regions, everything else sees the rendered files).
--
-- A row that cannot work gets row.bad, a few words for its end, and row.why, a sentence that is also in the list of problems.
local words = require "words"
local P = {}

-- These belong to the instrument, even when the row was added to a track or an event
local TO_INSTRUMENT = { ["set:start"] = true, ["set:length"] = true, ["link:parameter"] = true, ParameterCondition = true, crossfade = true }

function P.each(rows, fn, parent)
  for _, row in ipairs(rows) do
    fn(row, parent)
    P.each(row.rows or {}, fn, row)
  end
end

-- "event:/UI/click", as FMOD copies it, starts at the top. Any other event goes into the Event Folder.
local function from_top(s) return s:match("^%s*event:/") ~= nil end
local function plain(s) return (s:gsub("^%s*event:/", "")) end
local function tidy(path) return (path:gsub("\\", "/"):gsub("%s*/[/%s]*", "/"):gsub("^[/%s]+", "")) end

local function blank(s) return not s:find("%S") end
local function split(v, mark) local out = {} for x in (v .. mark):gmatch("(.-)%" .. mark) do out[#out + 1] = x end return out end
local UNITS = { [""] = true, db = true, st = true, s = true, hz = true, x = true }
local function number(v) -- also "-6 dB"
  if type(v) == "number" then return v end
  local n, unit = v:match("^%s*([-+]?[%d.,]+)%s*(%a*)%%?%s*$")
  return n and UNITS[unit:lower()] and tonumber((n:gsub(",", "."))) or nil
end

-- "Surface = grass", "RPM = 1000 to 3000". The same for a Parameter Condition and a place on a Parameter Sheet.
function P.condition(v)
  local name, rest = v:match("^%s*(.-)%s*=%s*(.-)%s*$")
  if not name then return nil end
  local a, b = rest:match("^(.-)%s+to%s+(.+)$")
  return { name = name, min = a or rest, max = b or rest, whole = a and rest or nil }
end

-- A row that names a parameter and a value of it
function P.valued(row) return row.t:find("Condition$") ~= nil or row.t == "link:parameter" and (row.v or ""):find("=", 1, true) ~= nil end

-- The parts of a box that REAPER fills in one by one. It gives names, and a name can hold a comma, " to " or anything else
-- that means something in the box itself.
function P.parts(row)
  local v = row.v or ""
  if row.t == "Event" or row.t == "folder" then return { plain(v) } end
  if row.t == "only" then return split(v, "*") end
  if row.t == "set:enumerationLabels" then local out = {} for _, x in ipairs(split(v, ",")) do x = x:match("^%s*(.-)%s*$") if x ~= "" then out[#out + 1] = x end end return out end
  local c = P.valued(row) and P.condition(v)
  return c and { v, c.name, c.min, c.max } or { v }
end

-- Everything REAPER has to fill in
function P.texts(rows, folder)
  local seen, out = {}, {}
  local function add(v) if v:find("$", 1, true) and not seen[v] then seen[v] = true out[#out + 1] = v end end
  add(plain(folder or ""))
  P.each(rows, function(row) for _, x in ipairs(P.parts(row)) do add(x) end end)
  return out
end

local function matches(f, row) -- "Only files named"
  local p = {}
  for i, x in ipairs(P.parts(row)) do p[i] = (f.w[x] or x):lower():gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0") end
  p = "^" .. table.concat(p, ".*") .. "$"
  local s = f.file:lower()
  return s:match(p) or s:gsub("%.%w+$", ""):match(p) or s:match("[^/]*$"):gsub("%.%w+$", ""):match(p)
end

-- What a marker or region row can use
local function for_marker(m)
  local w = { ["$region"] = m.name, ["$marker"] = m.name, ["$regionnumber"] = m.number and tostring(m.number), ["$markernumber"] = m.number and tostring(m.number), ["$tempo"] = m.tempo and ("%.6g"):format(m.tempo) }
  return function(v) return (v:gsub("%$%a+", function(x) -- longest known wildcard first: $regionnumber before $region
    for i = #x, 2, -1 do local s = w[x:sub(1, i):lower()] if s then return s .. x:sub(i + 1) end end
  end)) end
end
P.for_marker = for_marker

local function group(row, files, folder)
  local order, by, event, own = {}, {}, row.t == "Event", row.v
  row.from = row.from or {} row.from[#row.from + 1] = files
  if event then own, folder = plain(row.v), from_top(row.v) and "" or plain(folder or "") else folder = "" end
  local function name_of(f)
    local name = f and f.w[own] or own
    return event and tidy((f and f.w[folder] or folder) .. "/" .. name) or name
  end
  if not (folder .. own):find("$", 1, true) then return { { name = name_of(), files = files } } end
  for _, f in ipairs(files) do
    local name = name_of(f)
    if not by[name] then by[name] = { name = name, own = f.w[own] or own, files = {} } order[#order + 1] = by[name] end
    by[name].files[#by[name].files + 1] = f
  end
  return order
end

local function min(files, get)
  local m
  for _, f in ipairs(files) do local v = get(f) if not v then return nil end if not m or v < m then m = v end end
  return m
end

-- Up to three names for a sentence: "grass, stone and 4 more"
local function some(list)
  if #list <= 3 then return #list < 2 and tostring(list[1]) or table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list] end
  return table.concat(list, ", ", 1, 2) .. (" and %d more"):format(#list - 2)
end

-- types: what FMOD said about its object types (see types() in fmod.js)
-- opt.place: instruments on an Audio Track start where their sound starts in REAPER, also without a Position row
-- opt.at(key): where an instrument starts in FMOD that ReaFMOD did not put there
-- opt.folder: the Event Folder as a row, to say on it what is wrong
function P.build(rows, session, types, folder, opt)
  local problems = {}
  opt = opt or {}
  local function problem(row, short, s) if not row.bad then row.bad, row.why = short, s end for _, x in ipairs(problems) do if x == s then return end end problems[#problems + 1] = s end
  local function kind(t) return types[t] or {} end
  local function label(row) return row.n or row.t end

  local function timeline(row, name) -- it looks like a parameter in FMOD, but it is none
    if name:lower():match("^%s*(.-)%s*$") ~= "timeline" then return end
    problem(row, "no parameter", row.t == "ParameterProxy" and "Every event has a Timeline already. It is not a parameter." or label(row) .. " needs a parameter, and Timeline is not one.")
  end

  -- What is wrong with the text itself. in_logic: this row belongs to a marker or region, so there are no files.
  local function check(row, in_logic)
    local k, v = kind(row.t), row.v or ""
    if k.logic then in_logic = row end
    if blank(v) then
      if row.t:find("^%a+:") or row.t == "only" or row.t == "crossfade" or k.root or k.track or k.aims or row.t == "ParameterProxy" or row.t == "ParameterCondition" then problem(row, "empty", label(row) .. " is empty.") end
    else
      local c = (row.t == "ParameterCondition" or P.valued(row)) and P.condition(v)
      if row.t == "ParameterCondition" and not c then problem(row, 'no "="', label(row) .. " needs a parameter and a value, such as Surface = grass.")
      elseif c and blank(c.name) then problem(row, "no parameter", label(row) .. " needs a parameter before the =.")
      elseif c and blank(c.min) then problem(row, "no value", ("%s needs a value for %s."):format(label(row), c.name))
      elseif row.t == "crossfade" and not number(v) then problem(row, "not a number", label(row) .. " needs a number.") end
      if row.t:find("^auto:") or row.t == "ParameterProxy" then timeline(row, v) end
      local f = session.files[1]
      if in_logic then
        local w = for_marker(in_logic.v:find("$tempo", 1, true) and { tempo = 0 } or { name = "", number = "" })(v):match("%$%a+")
        if w then
          local region = kind(in_logic.t).logic == "region"
          local real = f and f.w[v] and not f.w[v]:find(w, 1, true) -- a wildcard REAPER has, only not for this
          problem(row, real and ("no %s here"):format(w:sub(2)) or "no " .. w, real and ("%s cannot use %s. A %s has %s."):format(label(row), w, region and "region" or "marker", region and "$region and $regionnumber" or "$marker, $markernumber, $region and $regionnumber") or ("REAPER has no %s."):format(w))
        end
      elseif f and not (v == "$position" and row.t:find("^set:")) then
        for _, x in ipairs(P.parts(row)) do for w in x:gmatch("%$%a+") do if (f.w[x] or ""):find(w, 1, true) then
          if w == "$position" then problem(row, "only $position", "$position works in a Position box, and without other text.")
          else problem(row, "no " .. w, ("REAPER has no %s."):format(w)) end
        end end end
      end
    end
    for _, c in ipairs(row.rows or {}) do check(c, in_logic) end
  end

  -- Files that give an empty name cannot go anywhere
  local function named(row, groups)
    local out, without = {}, 0
    for _, g in ipairs(groups) do if blank(g.name:match("[^/]*$")) then without = without + #g.files else out[#out + 1] = g end end
    if #out < #groups and not blank(row.v) and not row.bad then problem(row, "no name", without > 0 and ("%s has no name for %s."):format(label(row), words.count(without, "file")) or ("%s has no name."):format(label(row))) end
    return out
  end

  -- When the files are first heard, in their region. Before the render it is a good guess from the items.
  local function heard(files)
    local v = min(files, function(f) return f.sound and f.offset + f.sound end)
    if v then return v end
    return min(files, function(f) return f.offset + (f.guess or 0) end) or 0, true
  end

  -- The parameters an event uses, with the names and numbers it needs from them
  local function parameter(ev, name)
    local p = ev.params[name]
    if not p then p = { name = name, uses = {}, at = {} } ev.params[name] = p ev.params[#ev.params + 1] = p end
    return p
  end
  local function condition(node, row, say, ev)
    local c = P.condition(row.v)
    if not c or blank(say(c.name)) then return end
    node.c = { p = say(c.name), min = say(c.min), max = say(c.max), whole = c.whole and say(c.whole) }
    timeline(row, node.c.p)
    local p = parameter(ev, node.c.p)
    p.uses[#p.uses + 1] = { c = node.c, row = row }
    if blank(node.c.min) and not blank(c.min) then problem(row, "no name", ("%s has no value for %s."):format(label(row), node.c.p)) end
  end

  -- "RPM = $region": the place of an instrument on a parameter sheet. parameters() finds out where it ends.
  local function sheet(node, row, files)
    local c, f = P.condition(row.v), files[1]
    if not c or blank(c.name) or blank(c.min) then return end
    local function say(s) return f and f.w[s] or s end
    local on = { p = say(c.name), min = say(c.min), max = say(c.max), whole = c.whole and say(c.whole) }
    local seen, all = {}, {}
    for _, x in ipairs(files) do
      local at = (x.w[c.min] or c.min) .. (c.whole and " to " .. (x.w[c.max] or c.max) or "")
      if not seen[at] then seen[at] = true all[#all + 1] = at end
    end
    if on.p:lower() == "timeline" then problem(row, "no parameter", "To place sounds on the Timeline, use a Position row.") return end
    if #all > 1 then problem(row, #all .. " results", ("One instrument can have one place, and this gives %s."):format(some(all))) end
    if blank(on.min) then problem(row, "no name", ("%s has no value for %s."):format(label(row), on.p)) return end
    local a, b = on.min:match("^%s*([-+]?[%d.,]+)%s+to%s+([-+]?[%d.,]+)%s*$") -- a region called "1000 to 3500"
    if a and not c.whole then on.whole, on.min, on.max = on.min, a, b end
    node.on, node.on_row = on, row
    return on.p
  end

  -- Labels: what is typed, and every name the wildcards give
  local function labels(row, files, ev)
    local out, seen = {}, {}
    local function add(s) if not blank(s) and not seen[s] then seen[s] = true out[#out + 1] = s end end
    for _, x in ipairs(P.parts(row)) do
      if not x:find("$", 1, true) then add(x) else
        local before = #out
        for _, f in ipairs(files) do add(f.w[x]) end
        if #out == before then -- files of the whole project have no region of their own
          for _, m in ipairs(session.markers) do if m.region == (x:find("$region", 1, true) ~= nil) and m.start >= ev.from - 1e-6 and m.start < ev.to - 1e-6 then local s = for_marker(m)(x) if not s:find("$", 1, true) then add(s) end end end
        end
      end
    end
    if #out == 0 then problem(row, "no name", label(row) .. " has no names.") end
    return out
  end

  local function setting(node, row, files, ev)
    local v, key = row.v, row.t:match("^%w+:(.+)$")
    if row.t == "crossfade" then node.cross = { v = number(v), row = row } return end
    local entry = { k = key, l = row.n, link = row.t:match("^link:") and (row.to or "") or nil, rows = row }
    row.from = row.from or {} row.from[#row.from + 1] = files
    if blank(v) then return end
    if P.valued(row) then entry.v = sheet(node, row, files) if not entry.v then return end
    elseif key == "enumerationLabels" then entry.v = labels(row, files, ev)
    elseif v == "$position" then
      node.position = true
      if session.trims_start then problem(row, "no timing", "REAPER's render settings trim leading silence, so $position cannot know the timing.") end
      for _, f in ipairs(files) do if not f.wav then problem(row, "needs WAV", "$position needs WAV files.") break end end
      entry.v, entry.pending = heard(files)
    elseif v == "$start" and key == "start" then entry.v = (min(files, function(f) return f.start end) or ev.from) - ev.from
    elseif v == "$length" then
      entry.v = 0
      for _, f in ipairs(files) do entry.v = math.max(entry.v, f.length or 0) end
      if entry.v == 0 then entry.pending = true end
    elseif v:find("$", 1, true) then
      local all, seen = {}, {}
      for _, f in ipairs(files) do local s = f.w[v] if not seen[s] then seen[s] = true all[#all + 1] = s end end
      entry.v = all[1] or v
      if #all > 1 then problem(row, #all .. " results", ("%s can be only one, and this gives %s."):format(label(row), some(all)))
      elseif #all == 1 and blank(all[1]) then problem(row, "no name", label(row) .. " has no name.") end
    else entry.v = v end
    node.set[#node.set + 1] = entry
  end

  -- An Event Instrument, a Send or a Plug-in has to name what it plays or feeds
  local function unnamed(c) return kind(c.t).aims and blank(c.v) end

  local function own(row, files) -- "Only files named". The second value says that there is such a row
    local only
    for _, c in ipairs(row.rows or {}) do if c.t == "only" and not blank(c.v) then
      local keep = {}
      c.from = c.from or {} c.from[#c.from + 1] = files
      for _, f in ipairs(files) do if matches(f, c) then keep[#keep + 1] = f end end
      c.count = (c.count or 0) + #keep files, only = keep, true
    end end
    return files, only
  end
  -- Does this make a sound or mark a time? An event or track that is left without files is not made only to be empty.
  local function content(node)
    for _, c in ipairs(node["in"]) do if kind(c.t).inst or kind(c.t).logic or content(c) then return true end end
    return false
  end

  -- A track with a name of its own that has only Event or Snapshot Instruments gets no sounds when something else in the event
  -- takes them: a track for the ducking next to the tracks for the sounds. The same goes for a playlist that has only events.
  -- Returns if this row takes sounds, and marks it with row.guest when it only would if nothing else does.
  local function takes(row)
    local k, inside, sounds, only = kind(row.t), false, false, false
    if not k.track and not k.files then return false end
    for _, c in ipairs(row.rows or {}) do
      if c.t == "only" and not blank(c.v) then only = true end
      if kind(c.t).inst then inside = true if kind(c.t).files and takes(c) then sounds = true end end
    end
    row.guest = inside and not sounds and not only and not row.v:find("$", 1, true) or nil
    return not row.guest
  end
  local function guests(rows)
    local any, all = false, {}
    for _, c in ipairs(rows) do if kind(c.t).track or kind(c.t).inst then any = takes(c) or any end end
    if any then return end
    P.each(rows, function(c) c.guest = nil end) -- nothing else is there for the sounds
  end

  local children, fill, inner
  local playing = {} -- the instruments that hold files

  local function instrument(row, t, name, files, key, extra, ev, inside)
    local k, node = kind(t), { k = key, t = t, l = row and row.n, n = name, auto = not row or nil, set = {}, ["in"] = {}, rows = row }
    local nested, takes = {}, false -- instruments inside this one. If they take files, the files are theirs
    for _, c in ipairs(row and row.rows or {}) do if kind(c.t).inst then nested[#nested + 1] = c takes = takes or kind(c.t).files ~= nil end end
    if (k.files == "one" or k.files == "many") and not takes and not (row and row.guest) then
      node.files = {}
      for _, f in ipairs(files) do node.files[#node.files + 1] = { k = key .. "|" .. f.src, f = f.file, src = f } end
      playing[#playing + 1] = node
    end
    for _, x in ipairs(extra) do if x.t == "ParameterCondition" then inner(node, x, files, ev) else setting(node, x, files, ev) end end
    if row then children(node, row, files, ev) end
    if #nested > 0 then fill(node, nested, files, key, {}, ev, true) end
    local has, longest = {}, 0
    for _, s in ipairs(node.set) do has[s.k] = s end
    if has.parameter and type(has.parameter.v) == "string" and has.parameter.v:lower() ~= "timeline" and not blank(has.parameter.v) then
      local p = parameter(ev, has.parameter.v)
      if has.start and has.parameter.rows then has.parameter.rows.placed = true end
      if node.on then -- Position and Length rows decide over the value
        local u = { c = node.on, row = node.on_row, track = ev.track, cross = node.cross, from = has.start and number(has.start.v), len = has.length and number(has.length.v), length = has.length }
        p.uses[#p.uses + 1], u.sheet = u, true
      else p.at[#p.at + 1] = { has.start and number(has.start.v), has.length and number(has.length.v) } end
    end
    if node.cross and not node.on then problem(node.cross.row, "no place", label(node.cross.row) .. " needs a Parameter Sheet with a value, such as RPM = $region.") end
    if ev.place and node.files and not (has.start or has.parameter or inside or session.trims_start) then
      local v, pending = heard(files)
      for _, f in ipairs(files) do if not f.wav then v = 0 end end
      local there = opt.at and opt.at(key) -- an instrument somebody else placed keeps its place, and its files stay whole
      if v >= .001 and not (there and math.abs(there - v) > (pending and .05 or .002)) then
        has.start = { k = "start", v = v, l = "Position", pending = pending, place = true }
        node.set[#node.set + 1], node.position = has.start, true
      end
    end
    if not has.parameter and not inside then
      if not has.length then
        local cut = node.position and has.start and has.start.pending -- the silence is still in these lengths
        for _, f in ipairs(files) do longest = math.max(longest, (f.length or 0) - (cut and math.max(0, has.start.v - f.offset) or 0)) end
        if longest == 0 and not k.files then longest = ev.to < math.huge and ev.to - ev.from or 1 end
        if longest > 0 then node.set[#node.set + 1] = { k = "length", v = longest, auto = true, l = "Length", pending = cut or nil } end
      end
      if not has.start then node.set[#node.set + 1] = { k = "start", v = 0, auto = true, l = "Position" } end
    end
    return node
  end

  -- Instruments of one track. Without an instrument row: one sound is a Single Instrument, several are a Multi Instrument.
  -- inside: these sit in another instrument, which has the timing
  -- alone: add only what the rows say, because the files have a place already
  function fill(node, rows_in, files, key, extra, ev, inside, alone)
    local any = inside or alone
    for _, c in ipairs(rows_in) do if kind(c.t).inst then
      any = any or kind(c.t).files ~= nil -- an Event or Snapshot Instrument plays next to the files, it does not replace them
      local mine = unnamed(c) and {} or own(c, files)
      if kind(c.t).files == "one" then
        c.from = c.from or {} c.from[#c.from + 1] = mine
        for _, f in ipairs(mine) do node["in"][#node["in"] + 1] = instrument(c, c.t, f.w[c.v] or c.v, { f }, key .. "/" .. c.id .. ":" .. f.src, extra, ev, inside) end
        c.count = (c.count or 0) + #mine
      else
        local g = unnamed(c) and {} or group(c, mine)
        for _, x in ipairs(g) do node["in"][#node["in"] + 1] = instrument(c, c.t, x.name, x.files, key .. "/" .. c.id .. ":" .. x.name, extra, ev, inside) end
        c.count = (c.count or 0) + #g
      end
    end end
    if any or #files == 0 then return end
    local apart, conditions = false, {}
    for _, x in ipairs(extra) do
      if x.t == "set:start" and x.v == "$start" then apart = true end
      if P.valued(x) and x.v:find("$", 1, true) then conditions[#conditions + 1] = x.v end
    end
    local at, order = {}, {} -- $start puts every file at its own time, and every value of a condition or a sheet needs an instrument of its own
    for _, f in ipairs(files) do
      local s = apart and ("%.6f"):format(f.start) or ""
      for _, v in ipairs(conditions) do s = s .. "|" .. f.w[v] end
      if not at[s] then at[s] = {} order[#order + 1] = s end
      at[s][#at[s] + 1] = f
    end
    for _, s in ipairs(order) do
      node["in"][#node["in"] + 1] = instrument(nil, #at[s] > 1 and "MultiSound" or "SingleSound", nil, at[s], key .. "/auto" .. ((apart or #order > 1) and ":" .. at[s][1].src or ""), extra, ev)
    end
  end

  -- Markers and regions. $marker, $region and $tempo make one for each in REAPER, plain text makes a single one.
  local function logic(node, row, key, ev)
    local list, n = {}, 0
    if row.v:find("$tempo", 1, true) then list = session.tempos
    elseif row.v:find("$", 1, true) then
      local want = kind(row.t).logic == "region" or row.v:find("$region", 1, true)
      for _, m in ipairs(session.markers) do if m.region == (want and true or false) then list[#list + 1] = m end end
    else list = { { name = row.v, number = "", start = ev.from, guid = "one", single = true } } end
    for _, m in ipairs(list) do
      local text = for_marker(m)
      local name = text(row.v)
      if m.start >= ev.from - 1e-6 and m.start < ev.to - 1e-6 and (m.single or name ~= "") then
        n = n + 1
        local c = { k = key .. "/" .. row.id .. ":" .. m.guid, t = row.t, l = row.n, n = name, set = { { k = "position", v = m.start - ev.from, auto = true, l = "Position" } }, ["in"] = {}, rows = row }
        local function auto(k, v, l) c.set[#c.set + 1] = { k = k, v = v, auto = true, l = l } end
        if kind(row.t).logic == "region" then auto("length", m.region and m.stop - m.start or (ev.to < math.huge and ev.to - ev.from or 1), "Length") end
        if m.tempo then auto("tempo", m.tempo, "Tempo") auto("timeSignatureNumerator", m.num, "Time signature") auto("timeSignatureDenominator", m.den, "Time signature") end
        for _, x in ipairs(row.rows or {}) do
          if x.t:match("^set:") or x.t:match("^link:") then
            local key2 = x.t:match(":(.+)$")
            for i = #c.set, 1, -1 do if c.set[i].auto and c.set[i].k == key2 then table.remove(c.set, i) end end
            if not blank(x.v) then c.set[#c.set + 1] = { k = key2, v = text(x.v), l = x.n, link = x.to, rows = x } end
          elseif x.t ~= "only" then
            local y = { k = c.k .. "/" .. x.id, t = x.t, l = x.n, n = text(x.v), set = {}, ["in"] = {}, rows = x }
            if x.t == "ParameterCondition" then condition(y, x, text, ev) end
            c["in"][#c["in"] + 1] = y
          end
          x.count = (x.count or 0) + 1
        end
        node["in"][#node["in"] + 1] = c
      end
    end
    row.count = (row.count or 0) + n
  end

  -- One object inside another for every name
  function inner(node, c, files, ev)
    local k, g = kind(c.t), unnamed(c) and {} or group(c, own(c, files))
    if c.t == "ParameterProxy" or c.t:match("^auto:") then g = named(c, g) end
    c.count = (c.count or 0) + #g
    if #g > 1 and c.t == "ParameterCondition" then
      local all = {} for i, x in ipairs(g) do all[i] = x.name end
      problem(c, #g .. " results", ("One instrument can wait for one value, and this gives %s."):format(some(all)))
    end
    for _, x in ipairs(g) do
      if c.t == "ParameterProxy" or c.t:match("^auto:") then timeline(c, x.name) end
      local n = { k = node.k .. "/" .. c.id .. ":" .. x.name, t = c.t, l = c.n, n = x.name, any = k.moves and words.keys(x.name) or nil, set = {}, ["in"] = {}, rows = c }
      if c.t == "ParameterCondition" then local f = x.files[1] condition(n, c, function(s) return f and f.w[s] or s end, ev) end
      node["in"][#node["in"] + 1] = n
      if not c.t:match("^auto:") then children(n, c, x.files, ev) end
    end
  end

  function children(node, row, files, ev, extra)
    for _, c in ipairs(row.rows or {}) do
      local k = kind(c.t)
      if c.t == "only" or k.inst or k.track then -- handled by the caller
      elseif extra and TO_INSTRUMENT[c.t] then extra[#extra + 1] = c
      elseif c.t:match("^set:") or c.t:match("^link:") or c.t == "crossfade" then setting(node, c, files, ev)
      elseif k.logic then logic(node, c, node.k, ev)
      else inner(node, c, files, ev) end
    end
  end

  -- Every sound on a parameter sheet goes on until the next one starts: the next one on its track, or in the whole event when each track has one.
  local function neighbours(on)
    local function after(u, at, same) -- where the next one starts, and if there are others at all
      local next, others
      for _, o in ipairs(on) do if o.row == u.row and (not same or o.track == u.track) then
        if o.from > at + 1e-9 and (not next or o.from < next) then next = o.from end
        others = others or math.abs(o.from - u.from) > 1e-9
      end end
      return next, others
    end
    local hi, before = -math.huge, -math.huge
    for _, u in ipairs(on) do hi = math.max(hi, u.from) end
    for _, u in ipairs(on) do if u.from < hi - 1e-9 then before = math.max(before, u.from) end end
    for _, u in ipairs(on) do
      local _, others = after(u, u.from, true)
      local next = after(u, u.from, others)
      if not u.to then u.c.next = next end
      if u.cross and u.cross.v and next and (not u.to or math.abs(u.to - next) < 1e-9) then
        local over = after(u, next, others) -- never past the end of the next one. The last one is as long as the one before it
        u.c.cross = math.min(u.cross.v, over and over - next or hi - before)
        if u.len then u.length.v = u.len + u.c.cross end
        for _, o in ipairs(on) do if o.row == u.row and (not others or o.track == u.track) and math.abs(o.from - next) < 1e-9 then o.c.fade = math.max(o.c.fade or 0, u.c.cross) end end
      end
    end
    return hi - before
  end

  -- An event that uses a parameter also has it, with every name and number the rows ask for. So conditions and parameter sheets
  -- need no Parameter, Labels, Minimum or Maximum rows. FMOD gets these as wishes: what is there already stays (see grow() in fmod.js).
  local function parameters(node, ev)
    for i = #ev.params, 1, -1 do
      local p, needs, has, names = ev.params[i], {}, {}, {}
      local function wide(lo, hi) needs.lo = math.min(needs.lo or lo, lo) needs.hi = math.max(needs.hi or hi, hi) end
      local function value(u, v) if u.row.v:find("$", 1, true) then return v:find("^%s*[-+]?[%d.,]+%s*$") and number(v) end return number(v) end
      for _, u in ipairs(p.uses) do if not (value(u, u.c.min) and value(u, u.c.max)) then names[u.row] = true end end -- tracks called 1, 2 and kick: all three are names
      local on = {} -- the sounds that have a place on its sheet, by numbers
      for _, u in ipairs(p.uses) do
        local lo, hi = value(u, u.c.min), value(u, u.c.max)
        if not names[u.row] and u.sheet then
          u.from, u.range = u.from or math.min(lo, hi), u.c.whole and lo ~= hi or nil
          u.to = u.len and u.from + u.len or u.range and math.max(lo, hi) or nil
          u.c.range, on[#on + 1] = u.range, u
        elseif not names[u.row] then wide(lo, hi)
        elseif u.c.whole then u.c.names = true -- "walk to run" is a range of labels that are there, or one label
        else
          u.c.names = true
          if not blank(u.c.min) and not has[u.c.min] then has[u.c.min] = true needs.labels, needs.r = needs.labels or {}, needs.r or u.row.id table.insert(needs.labels, u.c.min) end
        end
        if names[u.row] and u.cross then problem(u.cross.row, "has labels", ("%s needs a parameter with numbers, and %s has labels."):format(label(u.cross.row), p.name)) end
      end
      local gap = neighbours(on)
      for _, u in ipairs(on) do p.at[#p.at + 1] = { u.from, u.to and u.to - u.from } end
      local first, last, starts, stop, closed, seen = nil, nil, 0, 0, false, {}
      for _, x in ipairs(p.at) do if x[1] then
        if not seen[x[1]] then seen[x[1]], starts = true, starts + 1 end
        first, last = math.min(first or x[1], x[1]), math.max(last or x[1], x[1])
        if x[2] then stop = math.max(stop, x[1] + x[2]) end
      end end
      for _, x in ipairs(p.at) do closed = closed or x[1] == last and x[2] ~= nil end
      if first then
        needs.from, needs.to = first, last
        needs.far = math.max(stop, closed and last or last + (starts < 2 and 0 or #on == #p.at and gap or (last - first) / (starts - 1))) -- nothing says where the last one ends: it is as long as the others
        if needs.far <= first then needs.far = first + 1 end
      end
      local owner
      for _, c in ipairs(node["in"]) do if c.t == "ParameterProxy" and c.n == p.name then owner = owner or c end end
      if not owner then
        owner = { k = node.k .. "/parameter:" .. p.name, t = "ParameterProxy", l = "Parameter", n = p.name, auto = true, set = {}, ["in"] = {} }
        table.insert(node["in"], 1, owner)
      end
      owner.needs = needs
    end
  end

  local nodes = {}
  P.each(rows, function(row) row.count, row.bad, row.from, row.placed, row.guest = nil, nil, nil, nil, nil end)
  if opt.folder then opt.folder.bad = nil check(opt.folder) end
  for _, row in ipairs(rows) do
    check(row)
    guests(row.rows or {})
    local files, only = own(row, session.files)
    local g = named(row, group(row, files, folder))
    row.count = #g
    for _, x in ipairs(g) do
      local node = { k = row.id .. ":" .. x.name, t = row.t, l = row.n, n = x.name, own = x.own, set = {}, ["in"] = {}, rows = row, count = #x.files }
      local ev, apart = { from = math.huge, to = -math.huge, params = {} }, false
      P.each(row.rows or {}, function(c) if c.v == "$start" then apart = true end end)
      for i, f in ipairs(x.files) do if i == 1 or apart then ev.from = math.min(ev.from, f.start) ev.to = math.max(ev.to, f.stop, f.start) end end
      if #x.files == 0 then ev.from, ev.to = 0, math.huge elseif ev.to <= ev.from then ev.to = math.huge end
      local tracks, loose, extra = {}, {}, {}
      for _, c in ipairs(row.rows or {}) do local k = kind(c.t) if k.track then tracks[#tracks + 1] = c elseif k.inst then loose[#loose + 1] = c end end
      children(node, row, x.files, ev, row.t ~= "ParameterPreset" and extra or nil)
      local on_track = setmetatable({ place = opt.place }, { __index = ev })
      for _, c in ipairs(tracks) do
        local mine, some_only = own(c, x.files)
        for _, y in ipairs(named(c, group(c, mine))) do
          on_track.track = c.id .. ":" .. y.name
          local tn = { k = node.k .. "/" .. c.id .. ":" .. y.name, t = c.t, l = c.n, n = y.name, set = {}, ["in"] = {}, rows = c }
          local more = { table.unpack(extra) }
          children(tn, c, y.files, on_track, more)
          fill(tn, c.rows or {}, y.files, tn.k, more, on_track, false, c.guest)
          if not some_only or #y.files > 0 or content(tn) then node["in"][#node["in"] + 1] = tn c.count = (c.count or 0) + 1 end
        end
        c.count = c.count or 0
      end
      if #loose > 0 or (#tracks == 0 and #x.files > 0 and row.t == "Event") then
        local tn = { k = node.k .. "/track", t = "GroupTrack", n = "Audio 1", auto = true, set = {}, ["in"] = {} }
        fill(tn, loose, x.files, tn.k, extra, ev, false, #tracks > 0)
        node["in"][#node["in"] + 1] = tn
      end
      parameters(node, ev)
      if not only or #x.files > 0 or content(node) then nodes[#nodes + 1] = node else row.count = row.count - 1 end
    end
  end
  if not opt.place then -- setups from before 0.3: a Position row in one event also cuts the silence from files that another event plays
    local cut = {}
    for _, n in ipairs(playing) do for _, s in ipairs(n.position and n.set or {}) do if s.k == "start" and s.pending then for _, f in ipairs(n.files) do cut[f.src] = math.max(0, s.v - f.src.offset) end end end end
    for _, n in ipairs(playing) do for _, s in ipairs(not n.position and n.set or {}) do if s.k == "length" and s.auto then
      local v, shorter = 0, false
      for _, f in ipairs(n.files) do v = math.max(v, (f.src.length or 0) - (cut[f.src] or 0)) shorter = shorter or cut[f.src] ~= nil end
      if shorter then s.v, s.pending = v, true end
    end end end
  end
  return nodes, problems
end

-- The tree without what only REAPER needs, ready to send
function P.pack(nodes)
  local out = {}
  for i, n in ipairs(nodes) do
    local c = { k = n.k, t = n.t, l = n.l, n = n.n, any = n.any, auto = n.auto, r = n.rows and n.rows.id, c = n.c, needs = n.needs, on = n.on }
    if n.files and #n.files > 0 then c.files = {} for j, f in ipairs(n.files) do c.files[j] = { k = f.k, f = f.f, new = f.src.written or f.src.unread, length = f.src.w_info and f.src.length } end end
    if #n.set > 0 then c.set = {} for j, s in ipairs(n.set) do c.set[j] = { k = s.k, v = s.v, l = s.l, link = s.link, auto = s.auto, r = s.rows and s.rows.id, guess = s.pending } end end
    if #n["in"] > 0 then c["in"] = P.pack(n["in"]) end
    out[i] = c
  end
  return out
end

return P
