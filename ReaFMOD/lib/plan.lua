-- @noindex
-- Turns rows and files into the tree of FMOD objects that will be made. The window shows this same tree,
-- so what you see is what gets built.
--
-- A row is { id, t = what it is, see words.lua, v = the text in its box, rows = rows inside it }.
--
-- Three rules cover everything: a wildcard splits, the same name joins, and a row only sees what it can use
-- (Destination Marker sees markers, Loop Region sees regions, everything else sees the rendered files).
--
-- A row that cannot work gets row.bad, a few words for its end, and row.why, a sentence that is also in the list of problems.
local words = require "words"
local P = {}

function P.each(rows, fn, parent)
  for _, row in ipairs(rows) do
    fn(row, parent)
    P.each(row.rows, fn, row)
  end
end

-- "event:/UI/click", as FMOD copies it, starts at the top. Any other event goes into the Event Folder.
local function from_top(s) return s:match("^%s*event:/") ~= nil end
local function plain(s) return (s:gsub("^%s*event:/", "")) end
local function tidy(path) return (path:gsub("\\", "/"):gsub("%s*/[/%s]*", "/"):gsub("^[/%s]+", "")) end

local function blank(s) return not s:find("%S") end
local function split(v, mark) local out = {} for x in (v .. mark):gmatch("(.-)%" .. mark) do out[#out + 1] = x end return out end
local function number(v) return v:find("^%s*[-+]?[%d.,]+%s*$") and tonumber((v:gsub(",", "."))) or nil end -- the same in fmod.js

-- "Surface = grass", "RPM = 1000 to 3000": a condition, or a place on a parameter sheet
function P.condition(v)
  local name, rest = v:match("^%s*(.-)%s*=%s*(.-)%s*$")
  if not name then return nil end
  local a, b = rest:match("^(.-)%s+to%s+(.+)$")
  return { name = name, min = a or rest, max = b or rest, whole = a and rest or nil }
end

-- A row that names a parameter and a value of it
function P.valued(row) return (row.t == "condition" or row.t == "sheet") and row.v:find("=", 1, true) ~= nil end

-- The parts of a box that REAPER fills in one by one. It gives names, and a name can hold a comma, " to " or anything else
-- that means something in the box itself.
function P.parts(row)
  if row.t == "Event" or row.t == "folder" then return { plain(row.v) } end
  if row.t == "only" then return split(row.v, "*") end
  local c = P.valued(row) and P.condition(row.v)
  return c and { row.v, c.name, c.min, c.max } or { row.v }
end

-- Everything REAPER has to fill in
function P.texts(rows, folder)
  local seen, out = {}, {}
  local function add(v) if v:find("$", 1, true) and not seen[v] then seen[v] = true out[#out + 1] = v end end
  add(plain(folder))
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
function P.for_marker(m)
  local w = { ["$region"] = m.name, ["$marker"] = m.name, ["$regionnumber"] = m.number and tostring(m.number), ["$markernumber"] = m.number and tostring(m.number), ["$tempo"] = m.tempo and ("%.6g"):format(m.tempo) }
  return function(v) return (v:gsub("%$%a+", function(x) -- longest known wildcard first: $regionnumber before $region
    for i = #x, 2, -1 do local s = w[x:sub(1, i):lower()] if s then return s .. x:sub(i + 1) end end
  end)) end
end

-- The names a row gives, each with its files
local function group(row, files, folder)
  local order, by, event, own = {}, {}, row.t == "Event", row.v
  row.from[#row.from + 1] = files
  if event then own, folder = plain(row.v), from_top(row.v) and "" or plain(folder) else folder = "" end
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

-- When the files are first heard, in their region. Before the render it is a good guess from the items.
local function heard(files)
  local v = min(files, function(f) return f.sound and f.offset + f.sound end)
  if v then return v end
  return min(files, function(f) return f.offset + (f.guess or 0) end) or 0, true
end

-- Up to three names for a sentence: "grass, stone and 4 more"
local function some(list)
  if #list <= 3 then return #list < 2 and tostring(list[1]) or table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list] end
  return table.concat(list, ", ", 1, 2) .. (" and %d more"):format(#list - 2)
end

-- Every sound on a parameter sheet goes on until the next one starts: the next one on its track, or in the whole event when each
-- track has one. Returns how far the last two are apart.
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
    if u.cross and next and (not u.to or math.abs(u.to - next) < 1e-9) then
      local over = after(u, next, others) -- never past the end of the next one. The last one is as long as the one before it
      u.c.cross = math.min(u.cross.v, over and over - next or hi - before)
      for _, o in ipairs(on) do if o.row == u.row and (not others or o.track == u.track) and math.abs(o.from - next) < 1e-9 then o.c.fade = math.max(o.c.fade or 0, u.c.cross) end end
    end
  end
  return hi - before
end

-- folder: the row of the Event Folder
-- at(key): where an instrument starts in FMOD that ReaFMOD did not put there
function P.build(rows, session, folder, at)
  local problems = {}
  local function problem(row, short, s) if not row.bad then row.bad, row.why = short, s end for _, x in ipairs(problems) do if x == s then return end end problems[#problems + 1] = s end
  local function kind(row) return words.rows[row.t] end
  local function label(row) return kind(row).n end

  local function timeline(row, name) -- it looks like a parameter in FMOD, but it is none
    if name:lower():match("^%s*(.-)%s*$") ~= "timeline" then return false end
    problem(row, "no parameter", label(row) .. " needs a parameter, and Timeline is not one.")
    return true
  end

  -- What is wrong with the text itself. over: the marker or region this row belongs to, so there are no files.
  local function check(row, over)
    local v, f = row.v, session.files[1]
    if kind(row).logic then over = row end
    local c = P.valued(row) and P.condition(v)
    if blank(v) then if not kind(row).empty then problem(row, "empty", label(row) .. " is empty.") end
    elseif row.t == "condition" and not c then problem(row, 'no "="', label(row) .. " needs a parameter and a value, such as Surface = grass.")
    elseif c and blank(c.name) then problem(row, "no parameter", label(row) .. " needs a parameter before the =.")
    elseif c and blank(c.min) then problem(row, "no value", ("%s needs a value for %s."):format(label(row), c.name))
    elseif row.t == "crossfade" and not number(v) then problem(row, "not a number", label(row) .. " needs a number.")
    elseif row.t == "loop" and v ~= "on" and v ~= "off" then problem(row, "on or off", label(row) .. " can be on or off.")
    elseif row.t == "TempoMarker" and v ~= "$tempo" then problem(row, "only $tempo", label(row) .. " takes the tempo from REAPER, with $tempo.") end
    if over then
      local w = P.for_marker(over.t == "TempoMarker" and { tempo = 0 } or { name = "", number = "" })(v):match("%$%a+")
      if w then
        local region = kind(over).logic == "region"
        local real = f and f.w[v] and not f.w[v]:find(w, 1, true) -- a wildcard REAPER has, only not for this
        problem(row, real and ("no %s here"):format(w:sub(2)) or "no " .. w, real and ("%s cannot use %s. A %s has %s."):format(label(row), w, region and "region" or "marker", region and "$region and $regionnumber" or "$marker, $markernumber, $region and $regionnumber") or ("REAPER has no %s."):format(w))
      end
    elseif f and not (row.t == "position" and v == "$position") then
      for _, x in ipairs(P.parts(row)) do for w in x:gmatch("%$%a+") do if (f.w[x] or ""):find(w, 1, true) then
        if w == "$position" then problem(row, "only $position", "$position works in a Position box, and without other text.")
        else problem(row, "no " .. w, ("REAPER has no %s."):format(w)) end
      end end end
    end
    for _, x in ipairs(row.rows) do check(x, over) end
  end

  -- Files that give an empty name cannot go anywhere
  local function named(row, groups)
    local out, without = {}, 0
    for _, g in ipairs(groups) do if blank(g.name:match("[^/]*$")) then without = without + #g.files else out[#out + 1] = g end end
    if #out < #groups and not blank(row.v) and not row.bad then problem(row, "no name", without > 0 and ("%s has no name for %s."):format(label(row), words.count(without, "file")) or ("%s has no name."):format(label(row))) end
    return out
  end

  local function only(row, files) -- "Only files named". The second value says that there is such a row
    local some_only
    for _, c in ipairs(row.rows) do if c.t == "only" and not blank(c.v) then
      local keep = {}
      c.from[#c.from + 1] = files
      for _, f in ipairs(files) do if matches(f, c) then keep[#keep + 1] = f end end
      c.count = (c.count or 0) + #keep files, some_only = keep, true
    end end
    return files, some_only
  end

  -- What a text gives for all these files together. Only one thing can work here.
  local function single(row, files, say, sentence)
    local all, seen = {}, {}
    for _, f in ipairs(files) do local s = say(f) if not seen[s] then seen[s] = true all[#all + 1] = s end end
    if #all > 1 then problem(row, #all .. " results", (sentence or label(row) .. " can be only one, and this gives %s."):format(some(all))) end
    return all[1] or say()
  end
  local function of(v) return function(f) return f and f.w[v] or v end end

  -- The parameters an event uses, with the places and conditions that need something from them
  local function uses(ev, name)
    local p = ev.params[name]
    if not p then p = { name = name } ev.params[name] = p ev.params[#ev.params + 1] = p end
    return p
  end

  -- "Surface = $track" for an instrument, a marker or a region. say(text): what the text gives there
  local function condition(node, row, name, say, ev)
    local c = P.condition(row.v)
    if not c or blank(say(c.name)) then return end
    local n = { k = node.k .. "/" .. row.id .. ":" .. name, t = "condition", n = name, c = { p = say(c.name), min = say(c.min), max = say(c.max), whole = c.whole and say(c.whole) }, set = {}, ["in"] = {}, row = row }
    if timeline(row, n.c.p) then return end
    table.insert(uses(ev, n.c.p), { c = n.c, row = row })
    if blank(n.c.min) and not blank(c.min) then problem(row, "no name", ("%s has no value for %s."):format(label(row), n.c.p)) end
    node["in"][#node["in"] + 1] = n
    row.count = (row.count or 0) + 1
  end

  -- "RPM = $region": the place of an instrument on a parameter sheet, or "RPM" for all of it. parameters() finds out where it ends.
  local function sheet(node, row, files, ev)
    local c = P.condition(row.v) or { name = row.v }
    if blank(c.name) or c.min and blank(c.min) then return end
    local name = single(row, files, of(c.name))
    if timeline(row, name) then return end
    node.on = { p = name, row = row }
    if not c.min then uses(ev, name) return end
    local from, to = of(c.min), of(c.max)
    local place = single(row, files, c.whole and function(f) return from(f) .. " to " .. to(f) end or from, "One instrument can have one place, and this gives %s.")
    if blank(place) then problem(row, "no name", ("%s has no value for %s."):format(label(row), name)) return end
    local a, b = place:match("^(.-)%s+to%s+(.+)$")
    if a and not c.whole and not (number(a) and number(b)) then a = nil end -- a region called "1000 to 3500" says both ends, "walk to run" is a name
    node.on.min, node.on.max, node.on.whole = a or place, a and b or place, a and place or nil
    table.insert(uses(ev, name), { c = node.on, row = row, track = ev.track, sheet = true, cross = node.cross })
  end

  local function put(node, k, v, l, more) -- a setting. The row that is nearest to the object counts
    for i = #node.set, 1, -1 do if node.set[i].k == k then table.remove(node.set, i) end end
    local s = more or {}
    s.k, s.v, s.l = k, v, l
    node.set[#node.set + 1] = s
    return s
  end

  local function position(node, row, files, ev)
    local v, pending = row.v, nil
    if node.on then problem(row, "not on a sheet", ("Position is for the Timeline. The place on %s goes into the Parameter Sheet row, such as %s = $region."):format(node.on.p, node.on.p)) return end
    if v == "$position" then
      node.position = true
      if session.trims_start then problem(row, "no timing", "REAPER's render settings trim leading silence, so $position cannot know the timing.") end
      for _, f in ipairs(files) do if not f.wav then problem(row, "needs WAV", "$position needs WAV files.") break end end
      v, pending = heard(files)
    elseif v == "$start" then v = (min(files, function(f) return f.start end) or ev.from) - ev.from
    elseif not blank(v) then
      v = single(row, files, of(v))
      if not number(v) and not row.bad then problem(row, "not a number", ('%s needs a number, and this gives "%s".'):format(label(row), v)) end
      v = number(v)
    end
    if type(v) == "number" then put(node, "start", v, label(row), { row = row, pending = pending }) end
  end

  -- extra: the rows of the track and the event that are for every instrument in them
  local function instrument(row, t, name, files, key, extra, ev)
    local node, mine = { k = key, t = t, n = name, auto = not row or nil, set = {}, ["in"] = {}, row = row }, { table.unpack(extra) }
    local function there(k) for _, s in ipairs(node.set) do if s.k == k then return s end end end
    for _, c in ipairs(row and row.rows or {}) do if kind(c).each then mine[#mine + 1] = c end end
    if words.rows[t].files then
      node.files = {}
      for _, f in ipairs(files) do node.files[#node.files + 1] = { k = key .. "|" .. f.src, f = f.file, src = f } end
    end
    for _, c in ipairs(mine) do if c.t == "crossfade" and number(c.v) then node.cross = { v = number(c.v), row = c } end end
    for _, c in ipairs(mine) do if c.t == "sheet" then sheet(node, c, files, ev) end end
    for _, c in ipairs(mine) do
      if c.t ~= "condition" then c.from[#c.from + 1] = files end
      if c.t == "position" then position(node, c, files, ev)
      elseif c.t == "loop" then put(node, "looping", c.v == "on", label(c), { row = c })
      elseif c.t == "crossfade" and not (node.on and node.on.min) then problem(c, "no place", label(c) .. " needs a Parameter Sheet with a value, such as RPM = $region.")
      elseif c.t == "condition" then
        local all = group(c, files, "")
        if #all > 1 then local list = {} for i, x in ipairs(all) do list[i] = x.name end problem(c, #all .. " results", ("One instrument can wait for one value, and this gives %s."):format(some(list))) end
        for _, x in ipairs(all) do local f = x.files[1] condition(node, c, x.name, function(s) return f and f.w[s] or s end, ev) end
      end
    end
    if node.on then return node end
    if ev.track and node.files and not there("start") and not session.trims_start then -- on an Audio Track, a sound starts when it starts in REAPER
      local v, pending = heard(files)
      for _, f in ipairs(files) do if not f.wav then v = 0 end end
      local other = at and at(key) -- an instrument somebody else placed keeps its place, and its files stay whole
      if v >= .001 and not (other and math.abs(other - v) > (pending and .05 or .002)) then
        put(node, "start", v, "Position", { pending = pending })
        node.position = true
      end
    end
    local start, longest = there("start"), 0
    local cut = node.position and start.pending -- the silence is still in these lengths
    for _, f in ipairs(files) do longest = math.max(longest, (f.length or 0) - (cut and math.max(0, start.v - f.offset) or 0)) end
    if longest > 0 then put(node, "length", longest, "Length", { auto = true, pending = cut or nil }) end
    if not start then put(node, "start", 0, "Position", { auto = true }) end
    return node
  end

  -- The instruments of one track. Without a row for them, one sound is a Single Instrument and several are a Multi Instrument.
  -- alone: add only what the rows say, because the files have a place already
  local function fill(track, rows_in, files, extra, ev, alone)
    local key, any = track.k, alone
    local function add(...) track["in"][#track["in"] + 1] = instrument(...) end
    for _, c in ipairs(rows_in) do if kind(c).inst then
      any = true
      local mine = only(c, files)
      if kind(c).files == "one" then
        c.from[#c.from + 1] = mine
        for _, f in ipairs(mine) do add(c, c.t, f.w[c.v] or c.v, { f }, key .. "/" .. c.id .. ":" .. f.src, extra, ev) end
        c.count = (c.count or 0) + #mine
      else
        local g = group(c, mine, "")
        for _, x in ipairs(g) do add(c, c.t, x.name, x.files, key .. "/" .. c.id .. ":" .. x.name, extra, ev) end
        c.count = (c.count or 0) + #g
      end
    end end
    if any then return end
    local apart, values = false, {}
    for _, x in ipairs(extra) do
      if x.t == "position" and x.v == "$start" then apart = true end
      if P.valued(x) and x.v:find("$", 1, true) then values[#values + 1] = x.v end
    end
    local by, order = {}, {} -- $start puts every file at its own time, and every value of a condition or a sheet needs an instrument of its own
    for _, f in ipairs(files) do
      local s = apart and ("%.6f"):format(f.start) or ""
      for _, v in ipairs(values) do s = s .. "|" .. f.w[v] end
      if not by[s] then by[s] = {} order[#order + 1] = s end
      by[s][#by[s] + 1] = f
    end
    for _, s in ipairs(order) do add(nil, #by[s] > 1 and "MultiSound" or "SingleSound", nil, by[s], key .. "/auto" .. ((apart or #order > 1) and ":" .. by[s][1].src or ""), extra, ev) end
  end

  -- Markers and regions. $marker, $region and $tempo make one for each in REAPER, plain text makes a single one.
  local function logic(event, row, ev)
    local list, region = {}, kind(row).logic == "region"
    if row.t == "TempoMarker" then
      for i, m in ipairs(session.tempos) do -- the tempo an event starts in counts from its start
        local after = session.tempos[i + 1]
        if not after or after.start > ev.from + 1e-6 then list[#list + 1] = setmetatable({ start = math.max(m.start, ev.from) }, { __index = m }) end
      end
    elseif row.v:find("$", 1, true) then
      local want = region or row.v:find("$region", 1, true) ~= nil
      for _, m in ipairs(session.markers) do if m.region == want then list[#list + 1] = m end end
    else list = { { name = row.v, number = "", start = ev.from, guid = "one", single = true } } end
    row.count = 0
    for _, m in ipairs(list) do
      local say = P.for_marker(m)
      local name = say(row.v)
      if m.start >= ev.from - 1e-6 and m.start < ev.to - 1e-6 and (m.single or name ~= "") then
        local node = { k = event.k .. "/" .. row.id .. ":" .. m.guid, t = row.t, n = name, set = {}, ["in"] = {}, row = row }
        put(node, "position", m.start - ev.from, "Position")
        if region then put(node, "length", m.region and m.stop - m.start or ev.to < math.huge and ev.to - ev.from or 1, "Length") end
        if m.tempo then put(node, "tempo", m.tempo, "Tempo") put(node, "timeSignatureNumerator", m.num, "Time signature") put(node, "timeSignatureDenominator", m.den, "Time signature") end
        for _, c in ipairs(row.rows) do condition(node, c, say(c.v), say, ev) end
        event["in"][#event["in"] + 1] = node
        row.count = row.count + 1
      end
    end
  end

  -- An event that uses a parameter also has it, with every name and number its rows ask for.
  -- FMOD gets these as wishes: what is there already stays, see parameter() in fmod.js.
  local function parameters(event, ev)
    for i = #ev.params, 1, -1 do
      local p, needs, has, names, on = ev.params[i], {}, {}, {}, {}
      for _, u in ipairs(p) do if not (number(u.c.min) and number(u.c.max)) then names[u.row] = true end end -- tracks called 1, 2 and kick: all three are names
      for _, u in ipairs(p) do
        local lo, hi = number(u.c.min), number(u.c.max)
        if names[u.row] then
          u.c.names = true
          if not u.c.whole and not blank(u.c.min) and not has[u.c.min] then -- "walk to run" is a range of labels that are there, or one label
            has[u.c.min], needs.labels, needs.r = true, needs.labels or {}, needs.r or u.row.id
            table.insert(needs.labels, u.c.min)
          end
          if u.cross then problem(u.cross.row, "has labels", ("%s needs a parameter with numbers, and %s has labels."):format(label(u.cross.row), p.name)) end
        elseif u.sheet then
          u.from, u.to = math.min(lo, hi), lo ~= hi and math.max(lo, hi) or nil
          u.c.range, on[#on + 1] = u.to and true, u
        else needs.lo, needs.hi = math.min(needs.lo or lo, lo, hi), math.max(needs.hi or hi, lo, hi) end
      end
      if #on > 0 then
        local gap, first, last, stop, closed = neighbours(on), math.huge, -math.huge, -math.huge, false
        for _, u in ipairs(on) do first, last, stop = math.min(first, u.from), math.max(last, u.from), math.max(stop, u.to or u.from) end
        for _, u in ipairs(on) do closed = closed or u.from == last and u.to end
        needs.from, needs.to = first, last
        needs.far = (closed or first == last) and stop or math.max(stop, last + gap) -- nothing says where the last one ends: it is as long as the others
        if needs.far <= first then needs.far = first + 1 end
      end
      table.insert(event["in"], 1, { k = event.k .. "/parameter:" .. p.name, t = "parameter", n = p.name, needs = needs, set = {}, ["in"] = {} })
    end
  end

  -- An event or track that is left without files is not made only to be empty
  local function content(node)
    for _, c in ipairs(node["in"]) do if words.rows[c.t].inst or words.rows[c.t].logic or content(c) then return true end end
    return false
  end

  local nodes = {}
  P.each(rows, function(row) row.count, row.bad, row.from = nil, nil, {} end)
  folder.bad = nil
  check(folder)
  for _, row in ipairs(rows) do
    check(row)
    local files, some_only = only(row, session.files)
    local g = named(row, group(row, files, folder.v))
    row.count = #g
    for _, x in ipairs(g) do
      local node = { k = row.id .. ":" .. x.name, t = "Event", n = x.name, own = x.own, set = {}, ["in"] = {}, row = row }
      local ev, apart, tracks, loose, extra = { from = math.huge, to = -math.huge, params = {} }, false, {}, {}, {}
      P.each(row.rows, function(c) if c.v == "$start" then apart = true end end)
      for i, f in ipairs(x.files) do if i == 1 or apart then ev.from = math.min(ev.from, f.start) ev.to = math.max(ev.to, f.stop, f.start) end end
      if #x.files == 0 then ev.from, ev.to = 0, math.huge elseif ev.to <= ev.from then ev.to = math.huge end
      for _, c in ipairs(row.rows) do
        local k = kind(c)
        if k.track then tracks[#tracks + 1] = c
        elseif k.inst then loose[#loose + 1] = c
        elseif k.each then extra[#extra + 1] = c
        elseif k.logic then logic(node, c, ev)
        elseif c.t ~= "only" then -- a bus or a bank
          c.from[#c.from + 1] = x.files
          local v = single(c, x.files, of(c.v))
          if not blank(v) then put(node, c.t, v, label(c), { row = c }) elseif not c.bad then problem(c, "no name", label(c) .. " has no name.") end
        end
      end
      for _, c in ipairs(tracks) do
        local mine, track_only = only(c, x.files)
        c.count = c.count or 0
        for _, y in ipairs(named(c, group(c, mine, ""))) do
          local track, more = { k = node.k .. "/" .. c.id .. ":" .. y.name, t = "GroupTrack", n = y.name, set = {}, ["in"] = {}, row = c }, { table.unpack(extra) }
          ev.track = track.k
          for _, z in ipairs(c.rows) do
            if kind(z).each then more[#more + 1] = z
            elseif z.t == "volume" then
              local all = named(z, group(z, y.files, ""))
              for _, v in ipairs(all) do if not timeline(z, v.name) then track["in"][#track["in"] + 1] = { k = track.k .. "/" .. z.id .. ":" .. v.name, t = "volume", n = v.name, set = {}, ["in"] = {}, row = z } end end
              z.count = (z.count or 0) + #all
            end
          end
          fill(track, c.rows, y.files, more, ev)
          if not track_only or #y.files > 0 or content(track) then node["in"][#node["in"] + 1] = track c.count = c.count + 1 end
        end
      end
      ev.track = nil
      if #loose > 0 or #tracks == 0 and #x.files > 0 then
        local track = { k = node.k .. "/track", t = "GroupTrack", n = "Audio 1", auto = true, set = {}, ["in"] = {} }
        fill(track, loose, x.files, extra, ev, #tracks > 0)
        node["in"][#node["in"] + 1] = track
      end
      parameters(node, ev)
      if not some_only or #x.files > 0 or content(node) then nodes[#nodes + 1] = node else row.count = row.count - 1 end
    end
  end
  return nodes, problems
end

-- The tree without what only REAPER needs, ready to send
function P.pack(nodes)
  local out = {}
  for i, n in ipairs(nodes) do
    local c = { k = n.k, t = n.t, n = n.n, auto = n.auto, r = n.row and n.row.id, c = n.c, needs = n.needs }
    if n.on then c.on = {} for k, v in pairs(n.on) do c.on[k] = v end c.on.row, c.on.r = nil, n.on.row.id end
    if n.files then c.files = {} for j, f in ipairs(n.files) do c.files[j] = { k = f.k, f = f.f, new = f.src.written or f.src.unread, length = f.src.w_info and f.src.length } end end
    if #n.set > 0 then c.set = {} for j, s in ipairs(n.set) do c.set[j] = { k = s.k, v = s.v, l = s.l, auto = s.auto, guess = s.pending } end end
    if #n["in"] > 0 then c["in"] = P.pack(n["in"]) end
    out[i] = c
  end
  return out
end

return P
