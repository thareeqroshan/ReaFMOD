-- @noindex
-- Turns rows and files into the tree of FMOD objects that will be made. The window shows this same tree,
-- so what you see is what gets built.
--
-- A row is { id, t = FMOD type, n = its name in FMOD, v = the text in the box, rows = rows inside it }.
-- Other kinds of t: "set:<setting>", "link:<link>" with to = <type>, "auto:<setting>" for automation, "only".
--
-- Three rules cover everything: a wildcard splits, the same name joins, and a row only sees what it can use
-- (Destination Marker sees markers, Loop Region sees regions, everything else sees the rendered files).
local words = require "words"
local P = {}

-- These belong to the instrument, even when the row was added to a track or an event
local TO_INSTRUMENT = { ["set:start"] = true, ["set:length"] = true, ["link:parameter"] = true }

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

-- Boxes REAPER has to fill in
function P.texts(rows, folder)
  local seen, out = {}, {}
  local function add(v) if v:find("$", 1, true) and not seen[v] then seen[v] = true out[#out + 1] = v end end
  add(plain(folder or ""))
  P.each(rows, function(row) add(row.t == "Event" and plain(row.v or "") or row.v or "") end)
  return out
end

local function matcher(text)
  local p = "^" .. text:lower():gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*", ".*") .. "$"
  return function(f) local s = f.file:lower() return s:match(p) or s:gsub("%.%w+$", ""):match(p) or s:match("[^/]*$"):gsub("%.%w+$", ""):match(p) end
end

local function group(row, files, folder)
  local order, by, event, own = {}, {}, row.t == "Event", row.v
  if event then own, folder = plain(row.v), from_top(row.v) and "" or plain(folder or "") else folder = "" end
  local function name_of(f)
    local name = f and f.w[own] or own
    return event and tidy((f and f.w[folder] or folder) .. "/" .. name) or name
  end
  if not (folder .. own):find("$", 1, true) then return { { name = name_of(), files = files } } end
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

-- types: what FMOD said about its object types (see types() in fmod.js)
function P.build(rows, session, types, folder)
  local problems = {}
  local function problem(s, row) row.bad = s for _, x in ipairs(problems) do if x == s then return end end problems[#problems + 1] = s end
  local function kind(t) return types[t] or {} end

  local function setting(node, row, files, ev)
    local v, key = row.v, row.t:match("^%w+:(.+)$")
    local entry = { k = key, l = row.n, link = row.t:match("^link:") and (row.to or "") or nil }
    if v == "" then return end
    if v == "$position" then
      node.position = true
      entry.v = min(files, function(f) return f.sound and f.offset + f.sound end)
      if session.trims_start then problem("REAPER's render settings trim leading silence, so $position cannot know the timing.", row) end
      for _, f in ipairs(files) do if not f.wav then problem("$position needs WAV files.", row) break end end
      if not entry.v then entry.v, entry.pending = min(files, function(f) return f.offset + (f.guess or 0) end) or 0, true end
    elseif v == "$start" and key == "start" then entry.v = (min(files, function(f) return f.start end) or ev.from) - ev.from
    elseif v == "$length" then
      entry.v = 0
      for _, f in ipairs(files) do entry.v = math.max(entry.v, f.length or 0) end
      if entry.v == 0 then entry.pending = true end
    elseif v:find("$", 1, true) then entry.v = files[1] and files[1].w[v] or v
    else entry.v = v end
    node.set[#node.set + 1] = entry
  end

  -- An Event Instrument, a Send or a Plug-in has to name what it plays or feeds
  local function unnamed(c)
    if not kind(c.t).aims or c.v:gsub("%s", "") ~= "" then return false end
    problem((c.n or c.t) .. " is empty. Choose what it uses with ▾.", c)
    return true
  end

  local function own(row, files) -- "Only files named"
    for _, c in ipairs(row.rows or {}) do if c.t == "only" and c.v ~= "" then
      local ok, keep = matcher(c.v), {}
      for _, f in ipairs(files) do if ok(f) then keep[#keep + 1] = f end end
      c.count = (c.count or 0) + #keep files = keep
    end end
    return files
  end

  local children, fill

  local function instrument(row, t, name, files, key, extra, ev, inside)
    local k, node = kind(t), { k = key, t = t, l = row and row.n, n = name, auto = not row or nil, set = {}, ["in"] = {}, rows = row }
    local inner, takes = {}, false -- instruments inside this one. If they take files, the files are theirs
    for _, c in ipairs(row and row.rows or {}) do if kind(c.t).inst then inner[#inner + 1] = c takes = takes or kind(c.t).files ~= nil end end
    if (k.files == "one" or k.files == "many") and not takes then
      node.files = {}
      for _, f in ipairs(files) do node.files[#node.files + 1] = { k = key .. "|" .. f.src, f = f.file, src = f } end
    end
    for _, x in ipairs(extra) do setting(node, x, files, ev) end
    if row then children(node, row, files, ev) end
    if #inner > 0 then fill(node, inner, files, key, {}, ev, true) end
    local has, longest = {}, 0
    for _, s in ipairs(node.set) do has[s.k] = true end
    if not has.parameter and not inside then
      if not has.length then
        for _, f in ipairs(files) do longest = math.max(longest, f.length or 0) end
        if longest == 0 and not k.files then longest = ev.to < math.huge and ev.to - ev.from or 1 end
        if longest > 0 then node.set[#node.set + 1] = { k = "length", v = longest, auto = true, l = "Length" } end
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
        for _, f in ipairs(mine) do node["in"][#node["in"] + 1] = instrument(c, c.t, f.w[c.v] or c.v, { f }, key .. "/" .. c.id .. ":" .. f.src, extra, ev, inside) end
        c.count = (c.count or 0) + #mine
      else
        local g = unnamed(c) and {} or group(c, mine)
        for _, x in ipairs(g) do node["in"][#node["in"] + 1] = instrument(c, c.t, x.name, x.files, key .. "/" .. c.id .. ":" .. x.name, extra, ev, inside) end
        c.count = (c.count or 0) + #g
      end
    end end
    if any or #files == 0 then return end
    local apart = false
    for _, x in ipairs(extra) do if x.t == "set:start" and x.v == "$start" then apart = true end end
    if not apart then
      node["in"][#node["in"] + 1] = instrument(nil, #files > 1 and "MultiSound" or "SingleSound", nil, files, key .. "/auto", extra, ev)
      return
    end
    local at, order = {}, {} -- $start puts every file at its own time
    for _, f in ipairs(files) do
      local s = ("%.6f"):format(f.start)
      if not at[s] then at[s] = {} order[#order + 1] = s end
      at[s][#at[s] + 1] = f
    end
    for _, s in ipairs(order) do node["in"][#node["in"] + 1] = instrument(nil, #at[s] > 1 and "MultiSound" or "SingleSound", nil, at[s], key .. "/auto:" .. at[s][1].src, extra, ev) end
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
      local tempo = m.tempo and ("%.6g"):format(m.tempo)
      local w = { ["$region"] = m.name, ["$marker"] = m.name, ["$regionnumber"] = tostring(m.number), ["$markernumber"] = tostring(m.number), ["$tempo"] = tempo }
      local function text(v) return (v:gsub("%$%a+", function(x) -- longest known wildcard first: $regionnumber before $region
        for i = #x, 2, -1 do if w[x:sub(1, i)] then return w[x:sub(1, i)] .. x:sub(i + 1) end end
      end)) end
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
            c.set[#c.set + 1] = { k = key2, v = text(x.v), l = x.n, link = x.to }
          else c["in"][#c["in"] + 1] = { k = c.k .. "/" .. x.id, t = x.t, l = x.n, n = text(x.v), set = {}, ["in"] = {}, rows = x } end
          x.count = (x.count or 0) + 1
        end
        node["in"][#node["in"] + 1] = c
      end
    end
    row.count = (row.count or 0) + n
  end

  function children(node, row, files, ev, extra)
    for _, c in ipairs(row.rows or {}) do
      local k = kind(c.t)
      if c.t == "only" or k.inst or k.track then -- handled by the caller
      elseif extra and TO_INSTRUMENT[c.t] then extra[#extra + 1] = c
      elseif c.t:match("^set:") or c.t:match("^link:") then setting(node, c, files, ev)
      elseif k.logic then logic(node, c, node.k, ev)
      else
        local g = unnamed(c) and {} or group(c, own(c, files))
        c.count = (c.count or 0) + #g
        for _, x in ipairs(g) do
          local n = { k = node.k .. "/" .. c.id .. ":" .. x.name, t = c.t, l = c.n, n = k.moves and words.key(x.name) or x.name, set = {}, ["in"] = {}, rows = c }
          node["in"][#node["in"] + 1] = n
          if not c.t:match("^auto:") then children(n, c, x.files, ev) end
        end
      end
    end
  end

  local nodes = {}
  P.each(rows, function(row) row.count, row.bad = nil, nil end)
  for _, row in ipairs(rows) do
    local files = own(row, session.files)
    local g = group(row, files, folder)
    row.count = #g
    for _, x in ipairs(g) do
      if (row.t == "Event" and x.name:match("[^/]*$") or x.name):gsub("[/%s]", "") == "" then problem(("Type a name in the %s row."):format(row.n or "Event"), row) goto continue end
      local node = { k = row.id .. ":" .. x.name, t = row.t, l = row.n, n = x.name, set = {}, ["in"] = {}, rows = row, count = #x.files }
      local ev, apart = { from = math.huge, to = -math.huge }, false
      P.each(row.rows or {}, function(c) if c.v == "$start" then apart = true end end)
      for i, f in ipairs(x.files) do if i == 1 or apart then ev.from = math.min(ev.from, f.start) ev.to = math.max(ev.to, f.stop, f.start) end end
      if #x.files == 0 then ev.from, ev.to = 0, math.huge elseif ev.to <= ev.from then ev.to = math.huge end
      local tracks, loose, extra = {}, {}, {}
      for _, c in ipairs(row.rows or {}) do local k = kind(c.t) if k.track then tracks[#tracks + 1] = c elseif k.inst then loose[#loose + 1] = c end end
      children(node, row, x.files, ev, row.t ~= "ParameterPreset" and extra or nil)
      for _, c in ipairs(tracks) do
        local gt = group(c, own(c, x.files))
        c.count = (c.count or 0) + #gt
        for _, y in ipairs(gt) do
          local tn = { k = node.k .. "/" .. c.id .. ":" .. y.name, t = c.t, l = c.n, n = y.name, set = {}, ["in"] = {}, rows = c }
          local more = { table.unpack(extra) }
          children(tn, c, y.files, ev, more)
          fill(tn, c.rows or {}, y.files, tn.k, more, ev)
          node["in"][#node["in"] + 1] = tn
        end
      end
      if #loose > 0 or (#tracks == 0 and #x.files > 0 and row.t == "Event") then
        local tn = { k = node.k .. "/track", t = "GroupTrack", n = "Audio 1", auto = true, set = {}, ["in"] = {} }
        fill(tn, loose, x.files, tn.k, extra, ev, false, #tracks > 0)
        node["in"][#node["in"] + 1] = tn
      end
      nodes[#nodes + 1] = node
      ::continue::
    end
  end
  return nodes, problems
end

-- The tree without what only REAPER needs, ready to send
function P.pack(nodes)
  local out = {}
  for i, n in ipairs(nodes) do
    local c = { k = n.k, t = n.t, l = n.l, n = n.n, auto = n.auto }
    if n.files and #n.files > 0 then c.files = {} for j, f in ipairs(n.files) do c.files[j] = { k = f.k, f = f.f } end end
    if #n.set > 0 then c.set = {} for j, s in ipairs(n.set) do c.set[j] = { k = s.k, v = s.v, l = s.l, link = s.link, auto = s.auto } end end
    if #n["in"] > 0 then c["in"] = P.pack(n["in"]) end
    out[i] = c
  end
  return out
end

return P
