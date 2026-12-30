-- @noindex
-- Everything ReaFMOD does, without any window: the setup, the plan, and the render.
-- The window and the automated tests both drive this file.
local r, json = reaper, require "json"
local bridge, session, plan, wav, words = require "bridge", require "session", require "plan", require "wav", require "words"
-- rows: what is in the window, nodes and problems: what they give, see plan.lua, look: what FMOD said about it, see fmod.js
-- news: counts up when there is something new to show
local C = { rows = {}, nodes = {}, problems = {}, session = nil, fmod = nil, look = nil, status = nil, busy = false, at = {}, news = 0 }

local SEC = "ReaFMOD"
local thread, fingerprint, last_read, changed_at = nil, nil, 0, 0
local looked, look_again, looked_at, look_took = false, 0, 0, 0 -- did FMOD say what is there, when to ask again when it did not work, when it did, and how long that took

-- ---------- setup, saved in the REAPER project ----------

-- C.project is the project the rows belong to. The user can go to another tab at any time, also during a render.
local function closed() return not r.ValidatePtr(C.project, "ReaProject*") end
local function stored(key)
  if closed() then return "" end
  local ok, s = r.GetProjExtState(C.project, SEC, key)
  return ok == 0 and "" or s
end
local function store(key, s)
  r.SetProjExtState(C.project, SEC, key, s)
  r.MarkProjectDirty(C.project)
end
local function there() return not closed() and stored("rows") == C.stored end -- otherwise nothing may be saved: these are the rows of another project
local function load_json(key)
  local s = stored(key)
  if s == "" then return nil end
  local fine, v = pcall(json.decode, s)
  return fine and v or nil
end

-- id: a number that no other row has, in any project. A preset keeps them, so what ReaFMOD made with it earlier is found again
function C.row(t, v, rows) return { id = tostring(tonumber(r.genGuid(""):match("%x+"), 16)), t = t, v = v or "", rows = rows or {} } end

local function clean(rows) -- only what belongs in a file
  local out = {}
  for i, row in ipairs(rows) do out[i] = { id = row.id, t = row.t, v = row.v, rows = #row.rows > 0 and clean(row.rows) or nil } end
  return #out > 0 and out or json.empty_array
end
local function read(rows)
  plan.each(rows, function(row) row.rows = row.rows or {} end)
  return rows
end

function C.save()
  local still = C.rendered == session.fingerprint() -- saving the rows is no change of the sounds
  C.unsaved = false
  if not there() then return end
  C.stored = json.encode { preset = C.preset, base = C.base, rows = clean(C.rows) }
  store("rows", C.stored)
  if still then C.rendered = session.fingerprint() end
end

local function default_name()
  local pattern = session.str("RENDER_PATTERN"):gsub("\\", "/"):match("[^/]*$")
  return pattern ~= "" and pattern or "$project"
end
function C.default_rows() return { C.row("Event", default_name()) } end -- one event per file, named like the file

-- Another project was opened, in this tab or another one, or Undo brought back older rows.
-- Rows nobody touched yet follow the file name in the render settings.
local function other_project()
  if r.EnumProjects(-1) ~= C.project or stored("rows") ~= C.stored then return true end
  local row = C.rows[1]
  return C.stored == "" and #C.rows == 1 and #row.rows == 0 and row.v == C.default and C.default ~= default_name()
end

function C.load()
  if C.unsaved then C.save() end
  C.project = r.EnumProjects(-1)
  local s = load_json("rows")
  C.stored, C.default = stored("rows"), default_name()
  C.preset, C.base = s and s.preset, s and s.base
  C.rows = s and read(s.rows) or C.default_rows()
  C.status, C.result = nil, nil
  C.changed()
end

-- What ReaFMOD made in this FMOD project earlier, so it can be found and updated without undoing your changes
local function memory() return (load_json("links") or {})[C.fmod.id] or {} end
local learned -- what a render that is still going on adds to it: { the id of the FMOD project, all of it }
local function remember()
  if learned and there() then
    local all = load_json("links") or {}
    all[learned[1]] = learned[2]
    store("links", json.encode(all))
  end
  learned = nil
end

-- ---------- presets: rows, and the render settings they were made for ----------

local function read_file(path) local f = io.open(path, "rb") if not f then return nil end local s = f:read("a") f:close() return s end

-- A file changes completely or not at all, also when the disk is full: the new content goes next to it, and when it is all there, it takes its place.
-- write_new returns nothing and the reason when it did not work. What comes after the path is for a for loop that gives the content piece by piece
local function write_new(path, ...)
  local f, why = io.open(path .. ".new", "wb")
  if not f then return nil, why end
  local ok = true
  for s in ... do ok, why = f:write(s) if not ok then break end end
  local closed, reason = f:close()
  if ok and closed then return true end
  os.remove(path .. ".new")
  return nil, why or reason
end
local function use_new(path)
  local there = io.open(path, "rb")
  if there then
    there:close() os.remove(path .. ".old")
    local ok, why = os.rename(path, path .. ".old")
    if not ok then return nil, why end
  end
  local ok, why = os.rename(path .. ".new", path)
  if ok then os.remove(path .. ".old") elseif there then os.rename(path .. ".old", path) end
  return ok, why
end

-- They are in a file for all projects: { [name] = { rows, render } }. A project keeps its own version of those that are different in it, so nobody loses
-- anything by choosing another one. "" are the rows without a preset.
local FILE = r.GetResourcePath() .. "/ReaFMOD presets.json"
local function read_presets()
  local fine, all = pcall(json.decode, read_file(FILE) or "{}")
  if not fine then error("Your presets cannot be read. They are in " .. FILE, 0) end
  return all, load_json("presets") or {}
end
local function write_presets(all, own)
  local text = json.encode(all)
  local ok, why = write_new(FILE, function() local s = text text = nil return s end)
  if ok then ok, why = use_new(FILE) end
  if not ok then error("Your presets cannot be saved: " .. why, 0) end
  store("presets", json.encode(own))
end

local function version() return { render = session.settings(), rows = clean(C.rows) } end -- the open rows as they would be in a preset
function C.differs() return not C.preset or json.encode(version()) ~= C.base end -- from the preset as it was saved

function C.presets()
  local out, all, own = {}, read_presets()
  local names = { [C.preset or ""] = true }
  for _, list in ipairs { all, own } do for n in pairs(list) do names[n] = true end end
  for n in pairs(names) do if n ~= "" then out[#out + 1] = { n = n, open = n == C.preset, saved = all[n] ~= nil, differs = own[n] ~= nil or n == C.preset and C.differs() } end end
  table.sort(out, function(a, b) return a.n:lower() < b.n:lower() end)
  return out
end

-- name: nil for no preset. saved: as it was saved, without what is different in this project
function C.choose(name, saved)
  if C.unsaved then C.save() end
  local all, own = read_presets()
  if C.stored ~= "" and (C.differs() or not all[C.preset]) then own[C.preset or ""] = version() end
  local mine = not saved and own[name or ""]
  local p = mine or all[name]
  if name and not p then return end
  own[name or ""] = nil
  if p then session.settings(p.render) end
  C.rows, C.preset = p and read(p.rows) or C.default_rows(), name
  C.base = name and json.encode(mine and (all[name] or {}) or version())
  store("presets", json.encode(own))
  C.status = nil
  C.save() C.changed()
end

function C.keep(name) -- saves the open rows as this preset
  local all, own = read_presets()
  all[name], own[name] = version(), nil
  write_presets(all, own)
  C.preset, C.base, C.status = name, json.encode(all[name]), nil
  C.save()
end

function C.forget(name)
  local all, own = read_presets()
  all[name], own[name] = nil, nil
  write_presets(all, own)
end

-- ---------- what is in FMOD ----------

local function hello()
  local f = bridge.call("hello")
  f.unsaved = (f.project or "") == "" or nil
  f.name = (f.project or ""):match("([^/\\]*)%.fspro$") or "New project, not saved yet"
  C.fmod = f
end

-- The names for the list under a box. C.update() asks for them, and the last answer stays until the new one is there.
-- kind: names in words.lua. event: the id of an event in FMOD, for the names in it
local names, asked, ask_for = {}, {}, {}
function C.choices(kind, event)
  local key = kind .. "|" .. (event or "")
  if not asked[key] then asked[key] = true ask_for[#ask_for + 1] = { key, { type = kind, event = event } } end
  return names[key]
end
function C.ask_names() asked, ask_for, C.news = {}, {}, C.news + 1 end -- a list opens, or somebody comes back from FMOD: there can be others now

-- ---------- one job at a time ----------

-- Messages for people are raised without a place in the code. Anything else is a mistake in ReaFMOD itself.
local function message(err)
  err = tostring(err)
  local where = err:match("[%w_]+%.lua:%d+: .*") or err:match("^attempt to .*") or err:match("^bad argument .*")
  return where and "Something went wrong in ReaFMOD: " .. where or err
end

for _, k in ipairs { "presets", "choose", "keep", "forget" } do -- what the window calls directly
  local fn = C[k]
  C[k] = function(...)
    if other_project() then return C.load() end
    local ok, v = pcall(fn, ...)
    if ok then return v end
    C.status = { bad = true, text = message(v) }
  end
end

-- What happened since the start, for a report on GitHub
C.log = {}
local function log(s)
  C.log[#C.log + 1] = os.date("%H:%M:%S  ") .. s
  if #C.log > 200 then table.remove(C.log, 1) end
end
local said, seen = {}, nil
local function watch()
  local function changed(kind, s) if s ~= said[kind] then said[kind] = s if s then log(s) end end end
  local ok, link = C.link()
  changed("link", ok and "Connected to FMOD Studio " .. C.fmod.version or link)
  changed("step", C.progress and C.progress:match("^[%a ]*%a"))
  changed("status", C.status and C.status.text)
  changed("trouble", C.trouble)
  if seen == C.news then return end
  seen = C.news
  changed("plan", C.session and words.count(#C.session.files, "file") .. ", " .. words.count(#C.nodes, "event"))
  for kind, list in pairs { rows = C.problems, fmod = C.look and C.look.problems } do changed(kind, list[1] and table.concat(list, " ")) end
end
local function try(fn) return xpcall(fn, function(err) if message(err) ~= err then log(debug.traceback(err, 2)) end return err end) end

function C.run(fn, quiet)
  if thread then return false end
  thread = coroutine.create(function()
    local ok, err = try(fn)
    remember() -- also what was made before an error
    if not ok and not quiet then C.status = { bad = true, text = message(err) } end
    if not quiet then C.busy = false end
    C.news = C.news + 1
  end)
  if not quiet then C.busy = true C.status = nil end
  return true
end

function C.changed() changed_at, fingerprint, looked, C.news = r.time_precise(), nil, false, C.news + 1 end

local given = {}
local job, answered = "[]" -- what FMOD is asked about the plan, and the last question it answered
local function question() return job .. stored("links") end -- Undo can bring back older links with the same rows
local function build_plan() return plan.build(C.rows, C.session, function(k) return C.at[k] end) end
local function replan()
  local texts, has = plan.texts(C.rows), {}
  for _, x in ipairs(texts) do has[x] = true end
  for _, x in ipairs(session.wildcards) do if not has[x] then texts[#texts + 1] = x end end -- for the lists: what they give
  C.session = session.read(texts)
  C.nodes, C.problems = build_plan()
  given, C.news, job = {}, C.news + 1, #C.nodes > 0 and json.encode(plan.pack(C.nodes)) or "[]"
end

-- Asks FMOD what is there already and what the rows would change
local function look()
  local typed = {}
  plan.each(C.rows, function(row) typed[row.id] = row.v end)
  answered = question()
  local res = bridge.call("look", ('{"project":%s,"nodes":%s,"mem":%s}'):format(json.quote(C.fmod.project), job, json.encode(memory())))
  local at, moved = {}, false
  for k, n in pairs(res.nodes) do at[k] = n.at end
  for k, v in pairs(at) do moved = moved or C.at[k] ~= v end
  for k in pairs(C.at) do moved = moved or at[k] == nil end
  C.at, res.typed, C.look, given, C.news = at, typed, res, {}, C.news + 1
  return moved -- the plan depends on it: an instrument that somebody placed in FMOD stays there
end

-- What is wrong with a row: a few words, and a sentence. It counts until the text changes.
function C.wrong(row)
  if row.bad and row.read == row.v then return row.bad, row.why end
  local x = C.look and C.look.bad[row.id]
  if x and C.look.typed[row.id] == row.v then return x[1], x[2] end
end
function C.red()
  local n = 0
  plan.each(C.rows, function(row) if C.wrong(row) then n = n + 1 end end)
  return n
end

local function each_node(nodes, fn, root, into) for _, n in ipairs(nodes) do fn(n, root or n, into) each_node(n["in"] or {}, fn, root or n, n) end end

-- new, up, same, gone or ask. Nothing when FMOD has not said yet.
function C.state(n)
  local x = C.look and C.look.nodes[n.k]
  if not x then return nil end
  if x.s == "same" and x.audio and C.rendered ~= C.printed then return "up", x end -- these sounds may have changed in REAPER
  return x.s, x
end

-- The names a row gives, each with its state: { { n = name, s = new, same or gone, on = tracks that have these sounds already } }.
-- Labels and values of a parameter count as names. folder: where its parameter is in FMOD
function C.gives(row)
  if given[row.id] then return given[row.id] end
  local out, by = {}, {}
  local function add(name, s, on, id) -- id: for things that can have the same name
    name = tostring(name or "")
    id = id or name
    if by[id] then if s == "new" then by[id].s = s end return end
    by[id] = { n = name, s = s, on = on and #on > 0 and table.concat(on, ", ") or nil } out[#out + 1] = by[id]
  end
  local function where(x) if x and x.path then out.folder = out.folder or words.dir(x.path) end end
  local function label(root, parameter, name) -- is this label or this parameter new?
    for _, p in ipairs(root["in"]) do if p.t == "parameter" and p.n == parameter then
      local s, x = C.state(p)
      if not s then return nil end
      where(x)
      if x.made then return "new" end
      for _, l in ipairs(x.add or {}) do if l == name then return "new" end end
    end end
    return "same"
  end
  each_node(C.nodes, function(n, root, into)
    local s, x = C.state(n)
    if n.row == row or n.also and n.also[row] then
      if n.t == "parameter" or n.t == "volume" then where(x) end
      if n.t == "parameter" then add(n.n, s and (x.made and "new" or "same"))
      elseif n.c then add(n.c.min == n.c.max and n.c.min or n.c.min .. " to " .. n.c.max, label(root, n.c.p, n.c.min)) elseif n.files or n.t == "ProgrammerSound" then add(n.n ~= "" and n.n or into.n or "Action Sheet", s, x and x.on, n.k)
      else add(n.n, s, x and x.on) end
    end
    if n.on and n.on.row == row then add(n.on.whole or n.on.min or n.on.p, label(root, n.on.p, n.on.min)) end
    for _, e in ipairs(n.set) do if e.row == row then
      local change = x and x.set and x.set[e.k]
      add(type(e.v) == "number" and ("%.3f"):format(e.v):gsub("%.?0+$", "") or e.v, s and (change and change.isNew and "new" or "same"))
    end end
  end)
  given[row.id] = out
  return out
end

-- A parameter of an event: its labels in FMOD's order with the new ones at the end, or the two ends of its range
function C.scale(event, name)
  for _, p in ipairs(event["in"]) do if p.t == "parameter" and p.n == name then
    local _, x = C.state(p)
    local q, labels = p.needs, {}
    for _, l in ipairs(x and x.has or {}) do labels[#labels + 1] = l end
    for _, l in ipairs(x and x.add or not x and q.labels or {}) do labels[#labels + 1] = l end
    if #labels > 0 then return labels end
    if x and x.range then return nil, x.range[1], x.range[2] end
    local lo, hi = q.from or 0, q.far or 1
    return nil, math.min(lo, q.lo or lo), math.max(hi, q.hi or hi)
  end end
end

-- Where an instrument is on its parameter sheet: from, to, and how far the crossfades go at both ends. FMOD says it, see place() in fmod.js, and
-- without FMOD it is the same as far as that is known.
-- labels, first, last: what C.scale() says about the parameter
function C.spot(n, labels, first, last)
  local on, _, x = n.on, C.state(n)
  if x and x.span then return x.span[1], x.span[2], on.fade or 0, on.cross or 0 end
  if not on.min then return first or 0, labels and #labels or last, 0, 0 end
  local a, b = tonumber((on.min:gsub(",", "."))), tonumber((on.max:gsub(",", ".")))
  for i, l in ipairs(labels or {}) do if l == (on.whole or on.min) then a, b = i - 1, i - 1 break end if l == on.min then a = i - 1 end if l == on.max then b = i - 1 end end
  if not a or not b then return 0, 0, 0, 0 end
  a, b = math.min(a, b), math.max(a, b)
  if labels then return a, b + 1, 0, 0 end
  local to = on.range and b or on.next or last
  if to <= a then to = a + 1 end
  return a, to + (on.cross or 0), on.fade or 0, on.cross or 0
end

-- The Event row that a row belongs to
local function top(row)
  for _, x in ipairs(C.rows) do
    local mine = x == row
    plan.each(x.rows, function(y) mine = mine or y == row end)
    if mine then return x end
  end
end
-- Its event in FMOD: the id and the name
function C.event_of(row)
  local mine = top(row)
  for _, n in ipairs(C.nodes) do if n.row == mine then local x = C.look and C.look.nodes[n.k] if x and x.id then return x.id, words.leaf(n.n) end end end
end
-- The folder of its event, where a parameter goes that has no folder of its own
function C.home(row) return words.rows[row.t].names == "parameter" and words.home(top(row)) or "" end

-- Somebody comes back to the window, maybe from FMOD Studio. In a big project FMOD needs a while for the answer, so it is not asked too often
function C.again()
  C.ask_names()
  if looked and r.time_precise() - looked_at > math.max(2, 10 * look_took) then looked = false end
end

local read_took = 0
function C.update()
  bridge.update()
  watch()
  if thread then
    local ok, err = coroutine.resume(thread)
    if not ok then C.status = { bad = true, text = message(err) } C.busy = false end
    if coroutine.status(thread) == "dead" then thread = nil end
    if thread then return end
    if C.after then local go = C.after C.after = nil go() return end
  end
  local now = r.time_precise()
  if now - last_read > math.max(.4, fingerprint and 40 * read_took or 0) and now - changed_at > 0.12 then
    if other_project() then C.load() end
    local f, files = session.fingerprint()
    last_read, read_took = now, r.time_precise() - now
    if f ~= fingerprint then
      if fingerprint and not C.busy then C.status = nil end -- something changed in REAPER, so the last message is old
      local ok, err = try(replan)
      if not ok then C.status = { bad = true, text = message(err), plan = true } elseif C.status and C.status.plan then C.status = nil end
      if question() ~= answered then looked = false end -- a fader moves, and FMOD would give the same answer
      fingerprint = session.fingerprint(files)
      C.printed = fingerprint
    end
  end
  if bridge.state ~= "up" then C.fmod, C.look = nil, nil
  elseif now - (C.asked or 0) > (C.fmod and 3 or 1) then -- also notices when another FMOD project is opened
    C.asked = now
    C.run(function()
      local was = C.fmod and C.fmod.project
      local ok, err = pcall(hello)
      if not ok then C.fmod, C.look, looked = nil, nil, false error(err, 0) end -- do not go on showing what is no longer true
      if was ~= C.fmod.project then C.look, C.at, names, looked = nil, {}, {}, false C.ask_names() end
    end, true)
  elseif not C.fmod then return
  elseif #ask_for > 0 then
    local q = table.remove(ask_for, 1)
    C.run(function() names[q[1]] = bridge.call("choices", q[2]) end, true)
  elseif not looked and fingerprint and not C.fmod.unsaved and now > look_again then
    looked, look_again = true, now + 2
    C.run(function()
      local ok, moved = pcall(look)
      if not ok then C.look, looked, C.trouble = nil, false, moved return end
      look_again, looked_at, look_took = 0, r.time_precise(), r.time_precise() - now
      if moved then fingerprint = nil end
    end, true)
  end
end

-- ---------- render to FMOD ----------

local function clear(folder)
  local files, folders, i = {}, {}, 0
  r.EnumerateFiles(folder, -1) r.EnumerateSubdirectories(folder, -1) -- -1 makes REAPER look again
  while true do local n = r.EnumerateFiles(folder, i) if not n then break end files[#files + 1], i = n, i + 1 end
  i = 0
  while true do local n = r.EnumerateSubdirectories(folder, i) if not n then break end folders[#folders + 1], i = n, i + 1 end
  for _, n in ipairs(files) do if not os.remove(folder .. "/" .. n) then return false end end
  for _, n in ipairs(folders) do if not clear(folder .. "/" .. n) then return false end end
  return true
end

-- What the window says while many files are read or written. Now and then REAPER gets a moment to draw it
local shown_at = 0
local function progress(what, i, n)
  C.progress = ("%s %d of %d"):format(what, i, n)
  if r.time_precise() - shown_at > .1 then coroutine.yield() shown_at = r.time_precise() end
end
-- FMOD's window does not react while it works, so it gets a few things at a time: as many as it can do in a quarter of a second
local function in_parts(what, list, fn)
  local i, size = 1, 5
  while i <= #list do
    local part, started = { table.unpack(list, i, math.min(i + size - 1, #list)) }, r.time_precise()
    C.progress = ("%s %d of %d"):format(what, i, #list)
    fn(part, i > 1)
    i, size = i + #part, math.max(1, math.min(100, #part * .25 // (r.time_precise() - started)))
  end
end

-- used: the files that the rows put somewhere. REAPER renders all of them, but the others do not go to FMOD
local function render_files(s, used, base)
  r.RecursiveCreateDirectory(base, 0)
  if not clear(base) then error("Could not empty the folder " .. base, 0) end
  local folder, add = session.str("RENDER_FILE"), math.floor(session.num("RENDER_ADDTOPROJ"))
  local ok, err = pcall(function()
    session.str("RENDER_FILE", base)
    session.num("RENDER_ADDTOPROJ", add & ~1) -- the files move into FMOD, so do not add them to this project
    r.Main_OnCommand(42230, 0) -- File: Render project, using the most recent render settings, auto-close render dialog
  end)
  session.str("RENDER_FILE", folder)
  session.num("RENDER_ADDTOPROJ", add)
  if not ok then error(err, 0) end
  local missing = {}
  for _, f in ipairs(s.files) do
    f.path = base .. "/" .. f.file
    if not r.file_exists(f.path) then missing[#missing + 1], f.path = f.file, nil end
  end
  if #missing == #s.files then error("REAPER rendered nothing. Nothing was changed in FMOD.", 0) end
  if #missing > 0 and add & 2 == 0 then error(("REAPER did not render %d of %d files. Nothing was changed in FMOD."):format(#missing, #s.files), 0) end
  for i = #s.files, 1, -1 do if not s.files[i].path or not used[s.files[i]] then table.remove(s.files, i) end end
end

local function measure(s)
  for i, f in ipairs(s.files) do
    progress("Reading file", i, #s.files)
    local w = f.wav and wav.read(f.path)
    if w then f.w_info, f.length, f.sound = w, w.frames / w.rate, wav.first_sound(w) / w.rate end
  end
end

-- $position: every instrument starts where its earliest file is first heard. The same time is cut from the files,
-- so small differences between variations stay exactly as they were in REAPER.
local function shift_files(s)
  local start
  for _ = 1, 4 do
    local nodes, clash = build_plan(), false
    start = {}
    each_node(nodes, function(n)
      if not n.files then return end
      local at
      if n.position then for _, x in ipairs(n.set) do if x.k == "start" and not x.pending then at = x.v end end end
      for _, y in ipairs(n.files) do
        local f = y.src
        local t = at or f.offset -- not placed: the file stays whole
        if start[f] and math.abs(start[f] - t) > 1e-9 and f.sound ~= 0 then f.sound, clash = 0, true end -- used twice at different times: leave it whole
        start[f] = t
      end
    end)
    if not clash then break end
  end
  for f, t in pairs(start) do if f.w_info then
    local cut = math.floor((t - f.offset) * f.w_info.rate + 0.5)
    if cut ~= 0 then
      local ok, why = write_new(f.path, wav.shift(f.w_info, cut))
      if not ok then error(("Could not write %s: %s. Nothing was changed in FMOD."):format(f.path, why), 0) end
      f.path, f.length = f.path .. ".new", (f.w_info.frames - cut) / f.w_info.rate
    end
  end end
end

local unread = {} -- files that were written, but FMOD did not get to read them because something went wrong after that
-- Files that sound the same stay untouched on disk, which keeps Perforce and Git quiet. Returns how many are new and how many changed
local function place_files(s)
  local root, todo, new, made = C.fmod.assets:gsub("\\", "/"):gsub("/$", ""), {}, 0, {}
  for i, f in ipairs(s.files) do
    progress("Checking file", i, #s.files)
    local path = root .. "/" .. f.to
    f.unread = unread[path]
    if not wav.same(path, f.path) then
      if not r.file_exists(path) then new = new + 1
      else
        local test = io.open(path, "r+b")
        if not test then error(f.file .. " cannot be replaced. It is read-only (not checked out?) or FMOD is playing it. Nothing was changed.", 0) end
        test:close()
      end
      todo[#todo + 1] = { path = path, f = f }
    end
  end
  local done = 0
  local ok, err = pcall(function()
    for i, x in ipairs(todo) do -- all of them are complete before the first one takes its place
      progress("Copying file", i, #todo)
      local folder = x.path:match("^(.*)/")
      if not made[folder] then made[folder] = true r.RecursiveCreateDirectory(folder, 0) end
      local fine, why = write_new(x.path, wav.pieces(x.f.path))
      if not fine then error(("Could not write %s: %s. Nothing was changed."):format(x.path, why), 0) end
    end
    for i, x in ipairs(todo) do
      local fine, why = use_new(x.path)
      if not fine then error(("%s cannot be replaced: %s. Is FMOD playing it?"):format(x.f.file, why), 0) end
      done, x.f.written, unread[x.path] = i, true, true
    end
  end)
  for i = done + 1, #todo do os.remove(todo[i].path .. ".new") end
  if not ok then error(err, 0) end
  return new, #todo - new
end

-- Is FMOD Studio there, with which project, and if not, what to do about it. Without the third value there is nothing to do but wait.
function C.link()
  if bridge.state ~= "up" and not bridge.trying() then return false, "FMOD Studio is not open", "Open your project in FMOD Studio.\nAlready open? In FMOD Studio, turn on Edit > Preferences > Interface > Enable Script Server and restart it." end
  if bridge.waiting() > 8 and not C.busy then return false, "FMOD Studio is busy", "This can take a moment. If FMOD Studio shows a message, close it." end
  if not C.fmod then return false, "Connecting to FMOD Studio…" end
  if C.fmod.unsaved then return false, "Connected, but this FMOD project is not saved yet", "Save it once in FMOD Studio, or open another project there." end
  return true, "Connected to " .. C.fmod.name, "port 3663"
end

-- The third value says that the top of the window already explains it
function C.can_render()
  if C.busy then return false, "Working…" end
  local ok, text, todo = C.link()
  if not ok then return false, text .. (todo and ". " .. todo:gsub("\n", " ") or ""), true end
  local red = C.red()
  if red > 0 then return false, red == 1 and "Fix the red row to render" or ("Fix the %d red rows to render"):format(red) end
  if not C.session or #C.nodes == 0 then return false, C.session and #C.session.files > 0 and "No file fits these rows" or "REAPER's render settings give no files.", not (C.session and #C.session.files > 0) end
  return true
end

function C.render(done)
  local ok, why = C.can_render()
  if not ok then C.status = { bad = true, text = why } return false end
  if thread then C.status, C.after = nil, function() C.render(done) end return true end -- a quick background question to FMOD comes first
  return C.run(function()
    C.progress = "Rendering" coroutine.yield() coroutine.yield()
    hello() -- the project may have changed since the last look
    if C.fmod.unsaved then error("This FMOD project is not saved yet. Save it once in FMOD Studio.", 0) end
    replan()
    if look() then replan() end
    if other_project() then C.load() error("Another project is in front in REAPER now. Nothing was changed.", 0) end
    if C.red() > 0 then error((C.problems[1] or C.look.problems[1]) .. " Nothing was changed.", 0) end
    local s, used, nodes, problems, new_files, changed_files = C.session, {}, C.nodes, C.problems, 0, 0
    each_node(nodes, function(n) for _, f in ipairs(n.files or {}) do used[f.src] = true f.src.to = C.look.files[f.f] or f.f end end)
    if next(used) then
      local base, project = session.staging() .. "/x", C.fmod.project
      local fine, err = pcall(function()
        render_files(s, used, base)
        hello() -- a render can take a while
        if C.fmod.project ~= project then error("Another project is open in FMOD Studio now. Nothing was changed.", 0) end
        measure(s)
        shift_files(s)
        nodes, problems = build_plan() -- the start times are fixed now, and lengths changed if silence was cut
        C.nodes, given = nodes, {}
        new_files, changed_files = place_files(s)
      end)
      clear(base)
      if not fine then error(err, 0) end
    end
    local total = { byHand = {}, gone = {}, problems = problems, new = 0, updated = 0, others = C.linked(), inside = C.inside(), new_files = new_files, changed_files = changed_files }
    local before, changed = C.look.nodes, {} -- to say which events are different now
    each_node(nodes, function(n, root) for _, f in ipairs(n.files or {}) do if f.src.written then changed[root.k] = true end end end)
    local fresh = {}
    for _, f in ipairs(s.files) do if f.written or f.unread then fresh[#fresh + 1] = { f = f.to, new = true } end end
    in_parts("FMOD reads file", fresh, function(part) bridge.call("read", { project = C.fmod.project, files = part }, 120) end)
    unread = {}
    local pack, mem, own, whole = plan.pack(nodes), memory(), {}, {} -- own: what we know about each event, whole: about things of the whole project
    learned = { C.fmod.id, mem }
    for _, n in ipairs(pack) do own[n.k] = {} end
    for k, v in pairs(mem) do
      if k:find("^%a+:") then whole[k] = v end
      for to in (k .. "/"):gmatch("()/") do local mine = own[k:sub(1, to - 1)] if mine then mine[k] = v end end
    end
    in_parts("Event", pack, function(part, more)
      local known = {}
      for k, v in pairs(whole) do known[k] = v end
      for _, n in ipairs(part) do for k, v in pairs(own[n.k]) do known[k] = v end end
      local res = bridge.call("build", { project = C.fmod.project, nodes = part, mem = known, more = more }, 120)
      for _, k in ipairs(res.drop) do mem[k] = nil end
      for k, v in pairs(res.mem) do mem[k] = v if k:find("^%a+:") then whole[k] = v end end
      for _, n in ipairs(part) do
        if res.made[n.k] then total.new = total.new + 1
        elseif res.made[n.k] == false and (changed[n.k] or before[n.k] and before[n.k].s == "up") then total.updated = total.updated + 1 end
      end
      for k, v in pairs(res.byHand) do total.byHand[k] = v end
      for k, v in pairs(res.gone) do total.gone[k] = v end
      for _, v in ipairs(res.problems) do total.problems[#total.problems + 1] = v end
    end)
    remember()
    C.save()
    C.result = total
    C.status = { text = C.describe(total), bad = #total.problems > 0 }
    C.progress, names, looked = "Checking", {}, false -- the window says at once how it is now
    C.ask_names()
    if not other_project() then
      replan()
      fingerprint = session.fingerprint()
      C.rendered, C.printed = fingerprint, fingerprint
      local fine, moved = pcall(look)
      if fine and moved then replan() end
      looked = fine
    end
    C.progress = nil
    if not looked then C.look = nil end
    if done then done(total) end
  end)
end

-- What is new inside events that are there already: only the outermost, a new track and not also what is in it
function C.inside()
  local out = {}
  local function go(n)
    local s, x = C.state(n)
    if s == "new" then if n.t ~= "parameter" or x.made then out[#out + 1] = n.t end -- a parameter the project has already is nothing new
    elseif s == "up" then for _, c in ipairs(n["in"]) do go(c) end end
  end
  for _, n in ipairs(C.nodes) do if C.state(n) == "up" then for _, c in ipairs(n["in"]) do go(c) end end end
  return out
end

-- Buses and banks that will be made, because the project does not have them yet
function C.linked()
  local out, seen = {}, {}
  for _, n in ipairs(C.nodes) do
    local _, x = C.state(n)
    for k, c in pairs(x and x.set or {}) do if c.isNew and not seen[k .. c.to] then seen[k .. c.to] = true out[#out + 1] = k end end
  end
  table.sort(out)
  return out
end

-- "2 new events, 1 event updated, 1 new Audio Track", and after a render also "3 new files, 1 file updated"
function C.sum(new, updated, others, inside)
  local out = {}
  if new > 0 then out[1] = words.count(new, "new event") end
  if #others > 0 then out[#out + 1] = words.tally(others, "new ") end
  if updated > 0 then out[#out + 1] = words.count(updated, "event") .. " updated" end
  if #inside > 0 then out[#out + 1] = words.tally(inside, "new ") end
  return table.concat(out, ", ")
end
function C.expect()
  local new, updated = 0, 0
  for _, n in ipairs(C.nodes) do
    local s = C.state(n)
    if not s then return "" end
    if s == "new" then new = new + 1 elseif s == "up" then updated = updated + 1 end
  end
  local s = C.sum(new, updated, C.linked(), C.inside())
  return s ~= "" and s or "No changes"
end

function C.describe(t)
  local count, out = words.count, {}
  if #t.problems > 0 then out[1] = "Not everything worked" end
  local s, files = C.sum(t.new, t.updated, t.others, t.inside), {}
  if s ~= "" then files[1] = s end
  if t.new_files > 0 then files[#files + 1] = count(t.new_files, "new file") end
  if t.changed_files > 0 then files[#files + 1] = count(t.changed_files, "file") .. " updated" end
  out[#out + 1] = #files > 0 and table.concat(files, ", ") or #out == 0 and "No changes" or nil
  local hand, gone = 0, 0
  for _, v in pairs(t.byHand) do hand = hand + #v end
  for _, v in pairs(t.gone) do gone = gone + #v end
  if hand > 0 then out[#out + 1] = "Kept " .. count(hand, "change") .. " you made in FMOD" end
  if gone > 0 then out[#out + 1] = "Left out " .. gone .. " you removed in FMOD" end
  if s ~= "" then out[#out + 1] = "Save the project in FMOD to keep it." end
  return table.concat(out, ". ")
end

function C.start() bridge.start() C.load() end
function C.stop() remember() bridge.stop() end
return C
