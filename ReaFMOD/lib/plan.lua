-- @noindex
-- Turns rows and files into the tree of FMOD objects that will be made. The window shows this same tree,
-- so what you see is what gets built.
--
-- A row is { id, t = what it is, see words.lua, v = the text in its box, rows = rows inside it }.
-- Rows can stop early: an Event alone goes on the Timeline, and a sheet or a track without rows gets the instruments its files need.
--
-- Three rules cover everything: a wildcard splits, the same name joins, and a row only sees what it can use
-- (Destination Marker sees markers, Loop Region sees regions, everything else sees the rendered files).
--
-- A row that cannot work gets row.bad, a few words for its end, and row.why, a sentence that is also in the list of problems. row.read is the text they are about.
local words = require "words"
local P = {}

function P.each(rows, fn, parent)
  for _, row in ipairs(rows) do
    fn(row, parent)
    P.each(row.rows, fn, row)
  end
end

local tidy, leaf = words.tidy, words.leaf
-- The path of what a row names. row.home: the folder of its event, where a new parameter goes that has no folder of its own
local function whole(row, name) return tidy(not words.split(row) and row.home ~= "" and row.home .. "/" .. name or name) end
local function blank(s) return not s:find("%S") end
local function split(v, mark) local out = {} for x in (v .. mark):gmatch("(.-)%" .. mark) do out[#out + 1] = x end return out end
local function number(v) return v:find("^%s*[-+]?[%d.,]+%s*$") and tonumber((v:gsub(",", "."))) or nil end -- the same in fmod.js

-- "walk", "1000 to 3000": one value or two. The third is the whole text when there are two, because it can also be one name
local function ends(v)
  local a, b = v:match("^%s*(.-)%s+to%s+(.-)%s*$")
  if a and a ~= "" and b ~= "" then return a, b, v:match("^%s*(.-)%s*$") end
  v = v:match("^%s*(.-)%s*$")
  return v, v
end

-- "Surface = grass", "RPM = 1000 to 3000"
function P.condition(v)
  local name, rest = v:match("^%s*(.-)%s*=%s*(.-)%s*$")
  if not name then return nil end
  local a, b, whole = ends(rest)
  return { name = name, min = a, max = b, whole = whole }
end

-- The parts of a box that REAPER fills in one by one. It gives names, and a name can hold a comma, " to " or anything else
-- that means something in the box itself.
function P.parts(row)
  if row.t == "only" then return split(row.v, "*") end
  if row.t == "position" then local a, b = ends(row.v) return { row.v, a, b } end
  local c = row.t == "condition" and P.condition(row.v)
  return c and { row.v, c.name, c.min, c.max } or { row.v }
end

-- Everything REAPER has to fill in
function P.texts(rows)
  local seen, out = {}, {}
  local function add(v) if v:find("$", 1, true) and not seen[v] then seen[v] = true out[#out + 1] = v end end
  P.each(rows, function(row) for _, x in ipairs(P.parts(row)) do add(x) end end)
  return out
end

local function matches(f, row) -- a File Filter
  local p = {}
  for i, x in ipairs(P.parts(row)) do p[i] = (f.w[x] or x):lower():gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0") end
  p = "^" .. table.concat(p, ".*") .. "$"
  local s = f.file:lower()
  return s:match(p) or s:gsub("%.%w+$", ""):match(p) or s:match("[^/]*$"):gsub("%.%w+$", ""):match(p)
end

-- Fills in the wildcards of a marker or region row. wild: the ones it has, see words.lua
function P.for_marker(m, wild)
  local w = {}
  for _, x in ipairs(wild) do w[x] = x == "$tempo" and ("%.6g"):format(m.tempo or 0) or x:find("number") and tostring(m.number or "") or m.name or "" end
  return function(v) return (v:gsub("%$%a+", function(x) -- longest known wildcard first: $regionnumber before $region
    for i = #x, 2, -1 do local s = w[x:sub(1, i):lower()] if s then return s .. x:sub(i + 1) end end
  end)) end
end

-- Does this text ask for regions, and not for markers?
function P.of_regions(text) return text:lower():find("$region", 1, true) ~= nil end

-- The names a row gives, each with its files
local function group(row, files)
  local order, by, path = {}, {}, words.paths[words.rows[row.t].names] and row.t ~= "condition"
  row.from[#row.from + 1] = files
  local function name_of(f)
    local name = f and f.w[row.v] or row.v
    return path and whole(row, name) or name
  end
  if not row.v:find("$", 1, true) then return { { name = name_of(), files = files } } end
  for _, f in ipairs(files) do
    local name = name_of(f)
    if not by[name] then by[name] = { name = name, files = {} } order[#order + 1] = by[name] end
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

-- Every sound on a parameter sheet goes on until the next one starts: the next one on its track, or the next one from the same row
-- when each track has one. Returns how far the last two are apart.
local function neighbours(on)
  local function near(u, o, same) if same then return o.track == u.track end return o.row == u.row end
  local function after(u, at, same) -- where the next one starts, and if there are others at all
    local next, others
    for _, o in ipairs(on) do if near(u, o, same) then
      if o.from > at + 1e-9 and (not next or o.from < next) then next = o.from end
      others = others or math.abs(o.from - u.from) > 1e-9
    end end
    return next, others or false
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
      for _, o in ipairs(on) do if near(u, o, others) and math.abs(o.from - next) < 1e-9 then o.c.fade = math.max(o.c.fade or 0, u.c.cross) end end
    end
  end
  return hi - before
end

-- Events with the same parameter all ask for everything that any of them needs. Otherwise the next one would make the range of the first one wider,
-- and a sound that goes on to the end of it would be wrong right after the render.
local function share(nodes)
  local by = {}
  for _, e in ipairs(nodes) do for _, n in ipairs(e["in"]) do if n.t == "parameter" then
    local all = by[n.n] or { on = {}, labels = {} }
    by[n.n], all.on[#all.on + 1] = all, n
    if n.needs.labels then all.named = true else all.ranged = true end
    for k, v in pairs(n.needs) do
      if k == "labels" then for _, l in ipairs(v) do if not all[l .. "\0"] then all[l .. "\0"] = true table.insert(all.labels, l) end end
      elseif k == "lo" or k == "from" then all[k] = math.min(all[k] or v, v)
      elseif k ~= "r" then all[k] = math.max(all[k] or v, v) end
    end
  end end end
  for _, all in pairs(by) do if #all.on > 1 and not (all.named and all.ranged) then -- names in one and numbers in the other: FMOD says what is wrong
    for _, n in ipairs(all.on) do n.needs = { labels = all.named and all.labels or nil, lo = all.lo, hi = all.hi, from = all.from, to = all.to, far = all.far, r = n.needs.r } end
  end end
end

-- at(key): what FMOD says about something that is there: where an instrument starts that ReaFMOD did not put there, and "ActionSheet"
-- for an event that has its sounds on one
function P.build(rows, session, at)
  local problems = {}
  local function problem(row, short, s) if not row.bad then row.bad, row.why = short, s end for _, x in ipairs(problems) do if x == s then return end end problems[#problems + 1] = s end
  local function kind(row) return words.rows[row.t] end
  local function label(row) return kind(row).n end

  local function timeline(row, name) -- it looks like a parameter in FMOD, but it is none
    if leaf(name):lower():match("^%s*(.-)%s*$") ~= "timeline" then return false end
    problem(row, "Reserved name", "Timeline is a reserved name in FMOD. Use another parameter name.")
    return true
  end

  -- What is wrong with the text itself. over: the marker or region this row belongs to, so there are no files. sheet: the row of its sheet
  local function check(row, over, sheet)
    local v, f, k = row.v, session.files[1], kind(row)
    if k.logic then over = row end
    if k.sheet then sheet = row end
    local c = row.t == "condition" and P.condition(v)
    row.place = row.t == "position" and sheet and sheet.t == "sheet" or nil -- a value of the parameter, not a time
    if k.plain then -- it has no text
    elseif blank(v) then if not k.empty then problem(row, "Required", row.place and ("%s requires a value of %s."):format(label(row), leaf(sheet.v)) or label(row) .. " cannot be empty.") end
    elseif k.choices then
      local a, b = k.choices[1], k.choices[2]
      if v ~= a and v ~= b then problem(row, "Invalid value", ("%s accepts %s or %s."):format(label(row), a, b)) end
    elseif row.t == "condition" and not c then problem(row, "Missing =", label(row) .. " requires a parameter and a value, for example Surface = grass.")
    elseif c and blank(c.name) then problem(row, "Missing parameter", label(row) .. " requires a parameter before the = sign.")
    elseif c and blank(c.min) then problem(row, "Missing value", ("%s requires a value for %s."):format(label(row), c.name))
    elseif row.t == "crossfade" and not number(v) then problem(row, "Must be a number", label(row) .. " requires a number.")
    elseif row.place and (v == "$position" or v == "$start") then problem(row, "Timeline only", ("%s is a time and works on the Timeline only. On a Parameter Sheet, Position is a value of %s."):format(v, leaf(sheet.v)))
    elseif row.t == "TempoMarker" and v ~= "$tempo" then problem(row, "Use $tempo", label(row) .. " accepts only $tempo.") end
    if over then
      local w = P.for_marker({}, kind(over).wild)(v):match("%$%a+")
      if w then
        local region = kind(over).logic == "region"
        local real = f and f.w[v] and not f.w[v]:find(w, 1, true) -- a wildcard REAPER has, only not for this
        problem(row, real and "Not available" or "Unknown wildcard", real and ("%s is not available in %s. Available wildcards: %s."):format(w, label(row), region and "$region, $regionnumber" or "$marker, $markernumber, $region, $regionnumber") or ("%s is not a REAPER wildcard."):format(w))
      end
    elseif f and not (row.t == "position" and v == "$position") then
      for _, x in ipairs(P.parts(row)) do for w in x:gmatch("%$%a+") do if (f.w[x] or ""):find(w, 1, true) then
        if w == "$position" then problem(row, "Invalid $position", "$position works only in a Position row and without other text.")
        else problem(row, "Unknown wildcard", ("%s is not a REAPER wildcard."):format(w)) end
      end end end
    end
    for _, x in ipairs(row.rows) do check(x, over, sheet) end
  end

  -- Files that give an empty name cannot go anywhere
  local function named(row, groups)
    local out, without = {}, 0
    for _, g in ipairs(groups) do if blank(g.name:match("[^/]*$")) then without = without + #g.files else out[#out + 1] = g end end
    if #out < #groups and not blank(row.v) and not row.bad then problem(row, "Missing name", without > 0 and ("%s has no name for %s."):format(label(row), words.count(without, "file")) or ("%s has no name."):format(label(row))) end
    return out
  end

  local function only(row, files) -- its File Filters. The second value says that there is such a row
    local some_only
    for _, c in ipairs(row.rows) do if c.t == "only" and not blank(c.v) then
      local keep = {}
      c.from[#c.from + 1] = files
      for _, f in ipairs(files) do if matches(f, c) then keep[#keep + 1] = f end end
      c.count = (c.count or 0) + #keep files, some_only = keep, true
    end end
    return files, some_only
  end

  local function of(v, f) return f and f.w[v] or v end
  -- What a text gives for all these files together. Only one thing can work here.
  local function single(row, files)
    local all, seen = {}, {}
    for _, f in ipairs(files) do local s = of(row.v, f) if not seen[s] then seen[s] = true all[#all + 1] = s end end
    if #all > 1 then problem(row, "One name only", (label(row) .. " accepts one name. This text results in %s."):format(some(all))) end
    return all[1] or row.v
  end

  -- The parameters an event uses, with the places and conditions that need something from them. row: the one that names it
  local function uses(ev, name, row)
    local p = ev.params[name]
    if not p then p = { name = name, rows = {} } ev.params[name] = p ev.params[#ev.params + 1] = p end
    if row then p.rows[row] = true end
    return p
  end

  -- "Surface = $track" for an instrument, a marker or a region. say(text): what the text gives there
  local function condition(node, row, name, say, ev)
    local c = P.condition(row.v)
    if not c or blank(say(c.name)) then return end
    local n = { k = node.k .. "/" .. row.id .. ":" .. name, t = "condition", n = name, c = { p = whole(row, say(c.name)), min = say(c.min), max = say(c.max), whole = c.whole and say(c.whole) }, set = {}, ["in"] = {}, row = row }
    if timeline(row, n.c.p) then return end
    table.insert(uses(ev, n.c.p), { c = n.c, row = row })
    if blank(n.c.min) and not blank(c.min) then problem(row, "Missing value", ("%s has no value for %s."):format(label(row), leaf(n.c.p))) end
    node["in"][#node["in"] + 1] = n
    row.count = (row.count or 0) + 1
  end

  -- The place of an instrument on a parameter sheet: Position is a value of it. parameters() finds out where it ends.
  local function place(node, row, files, ev)
    local a, b, whole = ends(row.v)
    local f = files[1]
    if blank(a) or not f and row.v:find("$", 1, true) then return end
    a, b, whole = of(a, f), of(b, f), whole and of(a, f) .. " to " .. of(b, f)
    if blank(a) then problem(row, "Missing value", ("%s has no value for %s."):format(label(row), leaf(node.on.p))) return end
    if not whole then -- a region called "1000 to 3500" says both ends, "walk to run" is a name
      local x, y, all = ends(a)
      if all and number(x) and number(y) then a, b, whole = x, y, all end
    end
    node.on.min, node.on.max, node.on.whole, node.on.row = a, b, whole, row
    table.insert(uses(ev, node.on.p), { c = node.on, row = row, track = ev.track, sheet = true, cross = ev.sheet.cross })
    row.count = (row.count or 0) + 1
  end

  local function put(node, k, v, l, more) -- a setting. The row that is nearest to the object counts
    for i = #node.set, 1, -1 do if node.set[i].k == k then table.remove(node.set, i) end end
    local s = more or {}
    s.k, s.v, s.l = k, v, l
    node.set[#node.set + 1] = s
    return s
  end

  local function position(node, row, files, ev) -- on the Timeline
    local v, pending = row.v, nil
    if v == "$position" then
      node.position = true
      if session.trims_start then problem(row, "Timing unavailable", "$position is not available while REAPER's render settings trim leading silence.") end
      for _, f in ipairs(files) do if not f.wav then problem(row, "Requires WAV", "$position requires WAV files.") break end end
      v, pending = heard(files)
    elseif v == "$start" then v = (min(files, function(f) return f.start end) or ev.from) - ev.from
    elseif not blank(v) then
      v = of(v, files[1])
      if not number(v) and not row.bad then problem(row, "Must be a number", ('%s requires a number. This text results in "%s".'):format(label(row), v)) end
      v = number(v)
    end
    if type(v) == "number" then put(node, "start", v, label(row), { row = row, pending = pending }) end
  end

  -- An instrument on the sheet that ev.sheet says: { p = a parameter, cross = its crossfade }, { action = true } or nothing for the Timeline.
  -- row: nothing when it is made for the files of a sheet or a track that has no rows for them
  local function instrument(row, t, name, files, key, ev)
    local node, sheet = { k = key, t = t, n = name, auto = not row or nil, set = {}, ["in"] = {}, row = row }, ev.sheet
    if words.rows[t].files then
      node.files = {}
      for _, f in ipairs(files) do node.files[#node.files + 1] = { k = key .. "|" .. f.src, f = f.file, src = f } end
    end
    if sheet and sheet.p then node.on = { p = sheet.p } end
    for _, c in ipairs(row and row.rows or {}) do
      if c.t ~= "only" and c.t ~= "condition" then c.from[#c.from + 1] = files end
      if c.t == "position" and node.on then place(node, c, files, ev)
      elseif c.t == "position" and not sheet then position(node, c, files, ev)
      elseif c.t == "loop" then put(node, "looping", c.v == "on", label(c), { row = c })
      elseif c.t == "condition" and not (sheet and sheet.action) then
        for _, x in ipairs(group(c, files)) do local f = x.files[1] condition(node, c, x.name, function(s) return of(s, f) end, ev) end
      end
    end
    if sheet then return node end
    local function there(k) for _, s in ipairs(node.set) do if s.k == k then return s end end end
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

  -- An instrument can have one place and wait for one value, so every other one that its rows give needs an instrument of its own.
  local function apart(row, files)
    local texts, by, order = {}, {}, {}
    for _, c in ipairs(row.rows) do if (c.t == "position" or c.t == "condition") and c.v ~= "$position" and c.v:find("$", 1, true) then texts[#texts + 1] = c.v end end
    for _, f in ipairs(#texts > 0 and files or {}) do
      local s = ""
      for _, v in ipairs(texts) do s = s .. ">" .. (v == "$start" and ("%.6f"):format(f.start) or of(v, f)) end
      if not by[s] then by[s] = { k = s } order[#order + 1] = by[s] end
      table.insert(by[s], f)
    end
    if #order < 2 then return { files } end
    return order
  end

  -- The instruments of a track or an Action Sheet. Without a row for them, one sound is a Single Instrument and several are a Multi Instrument.
  local function fill(into, rows_in, files, ev)
    local key, any = into.k .. "/" .. (ev.sheet and ev.sheet.p and ev.sheet.p .. ">" or ""), false
    local function add(...) into["in"][#into["in"] + 1] = instrument(...) end
    for _, c in ipairs(rows_in) do if kind(c).inst then
      any = true
      local mine = only(c, files)
      c.count = c.count or 0
      if kind(c).files == "one" then
        c.from[#c.from + 1] = mine
        for _, f in ipairs(mine) do add(c, c.t, of(c.v, f), { f }, key .. c.id .. ":" .. f.src, ev) end
        c.count = c.count + #mine
      else
        for _, x in ipairs(group(c, mine)) do
          for _, y in ipairs(apart(c, x.files)) do add(c, c.t, x.name, y, key .. c.id .. ":" .. x.name .. (y.k or ""), ev) c.count = c.count + 1 end
        end
      end
    end end
    if not any and #files > 0 then add(nil, #files > 1 and "MultiSound" or "SingleSound", nil, files, key .. "auto", ev) end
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
      local want = region or P.of_regions(row.v)
      for _, m in ipairs(session.markers) do if m.region == want then list[#list + 1] = m end end
    else list = { { name = row.v, number = "", start = ev.from, guid = "one", single = true } } end
    row.count = row.count or 0
    for _, m in ipairs(list) do if m.start >= ev.from - 1e-6 and m.start < ev.to - 1e-6 then
      local say = P.for_marker(m, kind(row).wild)
      local name = say(row.v)
      if m.single or name ~= "" then
        local node = { k = event.k .. "/" .. row.id .. ":" .. m.guid, t = row.t, n = name, set = {}, ["in"] = {}, row = row }
        put(node, "position", m.start - ev.from, "Position")
        if region then put(node, "length", m.region and m.stop - m.start or ev.to < math.huge and ev.to - ev.from or 1, "Length") end
        if m.tempo then put(node, "tempo", m.tempo, "Tempo") put(node, "timeSignatureNumerator", m.num, "Time signature") put(node, "timeSignatureDenominator", m.den, "Time signature") end
        for _, c in ipairs(row.rows) do condition(node, c, say(c.v), say, ev) end
        event["in"][#event["in"] + 1] = node
        row.count = row.count + 1
      end
    end end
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
          if u.cross then problem(u.cross.row, "Numbers only", ("%s requires a parameter with numbers. %s uses labels."):format(label(u.cross.row), leaf(p.name))) end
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
      local free = true -- did nobody choose a folder for it?
      for row in pairs(p.rows) do free = free and not words.split(row) end
      for _, u in ipairs(p) do free = free and not words.split(u.row) end
      table.insert(event["in"], 1, { k = event.k .. "/parameter:" .. p.name, t = "parameter", n = p.name, free = free, needs = needs, set = {}, ["in"] = {}, also = p.rows })
    end
  end

  -- An event or track that is left without files is not made only to be empty
  local function content(node)
    for _, c in ipairs(node["in"]) do if words.rows[c.t].inst or words.rows[c.t].logic or content(c) then return true end end
    return false
  end

  -- The same name is the same track, also on another sheet. n.also: the other rows that gave it
  local function track(event, ev, name, row)
    local t = ev.tracks[name] or { k = event.k .. "/track:" .. name, t = "GroupTrack", n = name, auto = not row or nil, set = {}, ["in"] = {}, row = row, also = {} }
    if row then t.also[row], t.row, t.auto = true, t.row or row, nil end
    return t
  end
  local function keep(event, ev, t) if not ev.tracks[t.n] then ev.tracks[t.n] = t event["in"][#event["in"] + 1] = t end end

  -- The tracks of the Timeline or a parameter sheet. alone: other rows say where the files go
  local function tracks(event, rows_in, files, ev, alone)
    local any = false
    for _, c in ipairs(rows_in) do if kind(c).track then
      any = true
      local mine, some_only = only(c, files)
      c.count = c.count or 0
      for _, y in ipairs(named(c, group(c, mine))) do
        local t = track(event, ev, y.name, c)
        ev.track = t.k
        for _, z in ipairs(c.rows) do if z.t == "volume" then
          local all = named(z, group(z, y.files))
          for _, v in ipairs(all) do if not timeline(z, v.name) then t["in"][#t["in"] + 1] = { k = t.k .. "/" .. z.id .. ":" .. v.name, t = "volume", n = v.name, free = not words.split(z), set = {}, ["in"] = {}, row = z } end end
          z.count = (z.count or 0) + #all
        end end
        fill(t, c.rows, y.files, ev)
        if not some_only or #y.files > 0 or content(t) then keep(event, ev, t) c.count = c.count + 1 end
      end
      ev.track = nil
    end end
    if any or alone or #files == 0 then return end
    local t = track(event, ev, "Audio 1")
    fill(t, {}, files, ev)
    keep(event, ev, t)
  end

  local nodes = {}
  for _, event in ipairs(rows) do
    local home = words.home(event)
    P.each({ event }, function(row) row.read, row.count, row.bad, row.whole, row.from, row.home = row.v, nil, nil, nil, {}, home end)
  end
  for _, row in ipairs(rows) do
    check(row)
    local files, some_only = only(row, session.files)
    local g = named(row, group(row, files))
    row.count = #g
    local typed, starts = false, false -- do rows say where the files go?
    P.each(row.rows, function(c) typed = typed or kind(c).track or kind(c).inst starts = starts or c.v == "$start" end)
    for _, x in ipairs(g) do
      local node = { k = row.id .. ":" .. x.name, t = "Event", n = x.name, set = {}, ["in"] = {}, row = row }
      local ev, sheets = { from = math.huge, to = -math.huge, params = {}, tracks = {} }, {}
      for i, f in ipairs(x.files) do if i == 1 or starts then ev.from = math.min(ev.from, f.start) ev.to = math.max(ev.to, f.stop, f.start) end end
      if #x.files == 0 then ev.from, ev.to = 0, math.huge elseif ev.to <= ev.from then ev.to = math.huge end
      for _, c in ipairs(row.rows) do
        if kind(c).sheet then sheets[#sheets + 1] = c
        elseif c.t ~= "only" then -- a bus or a bank
          c.from[#c.from + 1] = x.files
          local v = tidy(single(c, x.files))
          if not blank(v) then put(node, c.t, v, label(c), { row = c }) elseif not c.bad then problem(c, "Missing name", label(c) .. " has no name.") end
        end
      end
      if #sheets == 0 then sheets[1] = { t = at and at(node.k) == "ActionSheet" and "ActionSheet" or "timeline", rows = {}, from = {}, auto = true } end
      for _, c in ipairs(sheets) do
        local mine = only(c, x.files)
        if c.t == "timeline" then
          ev.sheet = nil
          for _, l in ipairs(c.rows) do if kind(l).logic then logic(node, l, ev) end end
          tracks(node, c.rows, mine, ev, typed)
        elseif c.t == "ActionSheet" then
          local sheet = { k = node.k .. "/actions", t = "ActionSheet", set = {}, ["in"] = {}, row = not c.auto and c or nil }
          if not c.auto then put(sheet, "playbackMode", c.v == "Concurrent" and 1 or 0, label(c), { row = c, names = { "Consecutive", "Concurrent" } }) end
          ev.sheet = { action = true }
          if not typed or #c.rows > 0 then fill(sheet, c.rows, mine, ev) end
          if #sheet["in"] > 0 then node["in"][#node["in"] + 1] = sheet end
        else
          local cross
          for _, z in ipairs(c.rows) do if z.t == "crossfade" and number(z.v) then cross = { v = number(z.v), row = z } end end
          local all = named(c, group(c, mine))
          c.count = (c.count or 0) + #all
          for _, y in ipairs(all) do if not timeline(c, y.name) then
            ev.sheet = { p = y.name, cross = cross }
            uses(ev, y.name, c)
            tracks(node, c.rows, y.files, ev, typed)
            local n, placed = 0, false
            for _, t in ipairs(node["in"]) do for _, m in ipairs(t["in"]) do if m.on and m.on.p == y.name then n, placed = n + 1, placed or m.on.min end end end
            c.whole = c.whole or n > 1 and not placed or nil
            if cross and n > 0 and not placed then problem(cross.row, "Requires Position", ("%s requires instruments with a Position on %s."):format(label(cross.row), leaf(y.name))) end
          end end
        end
      end
      parameters(node, ev)
      if not some_only or #x.files > 0 or content(node) then nodes[#nodes + 1] = node else row.count = row.count - 1 end
    end
  end
  share(nodes)
  return nodes, problems
end

-- The tree without what only REAPER needs, ready to send
function P.pack(nodes)
  local out = {}
  for i, n in ipairs(nodes) do
    local c = { k = n.k, t = n.t, n = n.n, auto = n.auto, r = n.row and n.row.id, c = n.c, needs = n.needs, free = n.free or nil }
    if n.on then c.on = {} for k, v in pairs(n.on) do c.on[k] = v end c.on.row, c.on.r = nil, n.on.row and n.on.row.id end
    if n.files then c.files = {} for j, f in ipairs(n.files) do c.files[j] = { k = f.k, n = f.f, f = f.src.to or f.f, length = f.src.w_info and f.src.length } end end
    if #n.set > 0 then c.set = {} for j, s in ipairs(n.set) do c.set[j] = { k = s.k, v = s.v, l = s.l, auto = s.auto, guess = s.pending, names = s.names } end end
    if #n["in"] > 0 then c["in"] = P.pack(n["in"]) end
    out[i] = c
  end
  return out
end

return P
