-- @noindex
-- Everything ReaFMOD does, without any window: the setup, the plan, and the render.
-- The window and the automated tests both drive this file.
local r, json = reaper, require "json"
local bridge, session, plan, wav, words = require "bridge", require "session", require "plan", require "wav", require "words"
-- rows: what is in the window, nodes and problems: what they give, see plan.lua, look: what FMOD said about it, see fmod.js
local C = { rows = {}, nodes = {}, problems = {}, session = nil, fmod = nil, look = nil, status = nil, busy = false, at = {} }

local SEC = "ReaFMOD"
local thread, fingerprint, last_read, changed_at, looked, look_again = nil, nil, 0, 0, false, 0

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

local function clean(rows, change) -- only what belongs in a file
  local out = {}
  for i, row in ipairs(rows) do out[i] = { id = row.id, t = row.t, v = change and change(row) or row.v, rows = #row.rows > 0 and clean(row.rows, change) or nil } end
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
  C.changed()
end

-- What ReaFMOD made in this FMOD project earlier, so it can be found and updated without undoing your changes
local function memory() return (load_json("links") or {})[C.fmod.id] or {} end
local function remember(mem, res)
  for _, k in ipairs(res.drop or {}) do mem[k] = nil end
  for k, v in pairs(res.mem) do mem[k] = v end
  if not there() then return end
  local all = load_json("links") or {}
  all[C.fmod.id] = mem
  store("links", json.encode(all))
end

-- ---------- presets: rows, and the render settings they were made for ----------

local function read_file(path) local f = io.open(path, "rb") if not f then return nil end local s = f:read("a") f:close() return s end

-- They are in a file for all projects: { [name] = { rows, render } }. A project keeps its own version of those that are different in it, so nobody loses
-- anything by choosing another one. "" are the rows without a preset.
local FILE = r.GetResourcePath() .. "/ReaFMOD presets.json"
local function read_presets()
  local fine, all = pcall(json.decode, read_file(FILE) or "{}")
  if not fine then error("Your presets cannot be read. They are in " .. FILE, 0) end
  return all, load_json("presets") or {}
end
local function write_presets(all, own)
  local f, why = io.open(FILE, "wb")
  if not f then error("Your presets cannot be saved: " .. why, 0) end
  f:write(json.encode(all)) f:close()
  store("presets", json.encode(own))
end

-- The open rows as they would be in a preset. A parameter in the folder of its event goes there in the next project too, so it needs no folder of its own.
local function version()
  return { render = session.settings(), rows = clean(C.rows, function(row)
    local folder, text = words.split(row)
    return words.rows[row.t].names == "parameter" and folder == C.home(row) and text
  end) }
end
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
  if C.stored ~= "" and (C.differs() or not all[C.preset]) then own[C.preset or ""] = { rows = clean(C.rows), render = session.settings() } end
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

-- The names for the list under a box. They are asked for in the background, at most once a second, and the last answer stays until then.
-- kind: names in words.lua. event: the id of an event in FMOD, for the names in it
local names, asked = {}, {}
function C.choices(kind, event)
  local key = kind .. "|" .. (event or "")
  if not C.busy and C.fmod and r.time_precise() - (asked[key] or -9) >= 1 and C.run(function() names[key] = bridge.call("choices", { type = kind, event = event }) end, true) then asked[key] = r.time_precise() end
  return names[key]
end

-- ---------- one job at a time ----------

-- Messages for people are raised without a place in the code. Anything else is a mistake in ReaFMOD itself.
local function message(err)
  local where = tostring(err):match("[%w_]+%.lua:%d+: .*")
  return where and "Something went wrong in ReaFMOD. Please report this: " .. where or tostring(err)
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

function C.run(fn, quiet)
  if thread then return false end
  thread = coroutine.create(function()
    local ok, err = pcall(fn)
    if not ok and not quiet then C.status = { bad = true, text = message(err) } end
    if not quiet then C.busy = false end
  end)
  if not quiet then C.busy = true C.status = nil end
  return true
end

-- A list is open: it shows what the wildcards give. With many files REAPER needs a moment for that, so it is only asked then.
function C.help(on)
  if on == (C.helping or false) then return end
  C.helping = on
  if on and C.session and #C.session.files > 300 then C.changed() end
end

function C.changed() changed_at = r.time_precise() fingerprint = nil looked = false end

local given = {}
local function build_plan() return plan.build(C.rows, C.session, function(k) return C.at[k] end) end
local function replan()
  local texts, has = plan.texts(C.rows), {}
  for _, x in ipairs(texts) do has[x] = true end
  if C.helping or not C.session or #C.session.files <= 300 then for _, x in ipairs(session.wildcards) do if not has[x] then texts[#texts + 1] = x end end end -- for the lists: what they give
  C.session = session.read(texts)
  C.nodes, C.problems = build_plan()
  given = {}
end

-- Asks FMOD what is there already and what the rows would change
local function look()
  local typed = {}
  plan.each(C.rows, function(row) typed[row.id] = row.v end)
  local res = bridge.call("look", { project = C.fmod.project, nodes = #C.nodes > 0 and plan.pack(C.nodes) or json.empty_array, mem = memory() })
  local at, moved = {}, false
  for k, n in pairs(res.nodes) do at[k] = n.at end
  for k, v in pairs(at) do moved = moved or C.at[k] ~= v end
  for k in pairs(C.at) do moved = moved or at[k] == nil end
  C.at, res.typed, C.look, given = at, typed, res, {}
  return moved -- the plan depends on it: an instrument that somebody placed in FMOD stays there
end

-- What is wrong with a row: a few words, and a sentence. What FMOD said counts until the text changes.
function C.wrong(row)
  if row.bad then return row.bad, row.why end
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
-- Labels and values of a parameter count as names.
function C.gives(row)
  if given[row.id] then return given[row.id] end
  local out, by = {}, {}
  local function add(name, s, on, id) -- id: for things that can have the same name
    name = tostring(name or "")
    id = id or name
    if by[id] then if s == "new" then by[id].s = s end return end
    by[id] = { n = name, s = s, on = on and #on > 0 and table.concat(on, ", ") or nil } out[#out + 1] = by[id]
  end
  local function label(root, parameter, name) -- is this label or this parameter new?
    for _, p in ipairs(root["in"]) do if p.t == "parameter" and p.n == parameter then
      local s, x = C.state(p)
      if not s then return nil end
      if x.made then return "new" end
      for _, l in ipairs(x.add or {}) do if l == name then return "new" end end
    end end
    return "same"
  end
  each_node(C.nodes, function(n, root, into)
    local s, x = C.state(n)
    if n.row == row or n.also and n.also[row] then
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

-- Where an instrument is on its parameter sheet: from, to, and how far the crossfades go at both ends. The same as place() in fmod.js.
-- labels, first, last: what C.scale() says about the parameter
function C.spot(n, labels, first, last)
  local on = n.on
  if not on.min then return first or 0, labels and #labels or last, 0, 0 end
  local a, b = tonumber((on.min:gsub(",", "."))), tonumber((on.max:gsub(",", ".")))
  for i, l in ipairs(labels or {}) do if l == (on.whole or on.min) then a, b = i - 1, i - 1 break end if l == on.min then a = i - 1 end if l == on.max then b = i - 1 end end
  if not a or not b then return 0, 0, 0, 0 end
  if labels then return a, b + 1, 0, 0 end
  a, b = math.min(a, b), math.max(a, b)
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

function C.update()
  bridge.update()
  if thread then
    local ok, err = coroutine.resume(thread)
    if not ok then C.status = { bad = true, text = message(err) } C.busy = false end
    if coroutine.status(thread) == "dead" then thread = nil end
    if thread then return end
    if C.after then local go = C.after C.after = nil go() return end
  end
  local now = r.time_precise()
  if now - last_read > 0.4 and now - changed_at > 0.12 then
    last_read = now
    if other_project() then C.load() end
    local f = session.fingerprint()
    if f ~= fingerprint then
      if fingerprint and not C.busy then C.status = nil end -- something changed in REAPER, so the last message is old
      fingerprint, looked = f, false
      local ok, err = pcall(replan)
      if not ok then C.status = { bad = true, text = message(err), plan = true } elseif C.status and C.status.plan then C.status = nil end
      fingerprint = session.fingerprint()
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
      if was ~= C.fmod.project then C.look, C.at, names, asked, looked = nil, {}, {}, {}, false end
    end, true)
  elseif not C.fmod then return
  elseif not looked and fingerprint and not C.fmod.unsaved and now > look_again then
    looked, look_again = true, now + 2
    C.run(function()
      local ok, moved = pcall(look)
      if not ok then C.look, looked, C.trouble = nil, false, moved return end
      look_again = 0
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

local function render_files(s)
  local base = session.staging() .. "/x"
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
    f.data = read_file(base .. "/" .. f.file)
    if not f.data then missing[#missing + 1] = f.file end
  end
  if #missing == #s.files then error("REAPER rendered nothing. Nothing was changed in FMOD.", 0) end
  if #missing > 0 and add & 2 == 0 then error(("REAPER did not render %d of %d files. Nothing was changed in FMOD."):format(#missing, #s.files), 0) end
  for i = #s.files, 1, -1 do if not s.files[i].data then table.remove(s.files, i) end end
end

local function measure(s)
  for _, f in ipairs(s.files) do
    local w = f.wav and wav.parse(f.data)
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
    if cut ~= 0 then f.data = wav.shift(f.w_info, cut) f.length = (f.w_info.frames - cut) / f.w_info.rate end
  end end
end

-- REAPER writes the date into every file, so compare what can be heard. Untouched files stay untouched on disk,
-- which keeps Perforce and Git quiet.
local function same_audio(a, b)
  if a == b then return true end
  if not a or not b then return false end
  local x, y = wav.parse(a), wav.parse(b)
  if not x or not y or x.rate ~= y.rate or x.channels ~= y.channels or x.bits ~= y.bits or x.float ~= y.float then return false end
  return x.chunks[x.data][2] == y.chunks[y.data][2]
end

local unread = {} -- files that were written, but FMOD did not get to read them because something went wrong after that
local function place_files(s)
  local root, todo = C.fmod.assets:gsub("\\", "/"):gsub("/$", ""), {}
  for _, f in ipairs(s.files) do
    local path = root .. "/" .. f.to
    f.unread = unread[path]
    if not same_audio(read_file(path), f.data) then
      local test = io.open(path, "rb")
      if test then
        test:close() test = io.open(path, "r+b")
        if not test then error(f.file .. " cannot be replaced. It is read-only (not checked out?) or FMOD is playing it. Nothing was changed.", 0) end
        test:close()
      end
      todo[#todo + 1] = { path, f }
    end
  end
  for _, x in ipairs(todo) do
    r.RecursiveCreateDirectory(x[1]:match("^(.*)/"), 0)
    local out, why = io.open(x[1], "wb")
    if not out then error("Could not write " .. x[1] .. ": " .. tostring(why), 0) end
    out:write(x[2].data) out:close()
    x[2].written, unread[x[1]] = true, true
  end
  return #todo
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
  if thread then C.after = function() C.render(done) end return true end -- a quick background question to FMOD comes first
  return C.run(function()
    C.progress = "Rendering" coroutine.yield() coroutine.yield()
    hello() -- the project may have changed since the last look
    if C.fmod.unsaved then error("This FMOD project is not saved yet. Save it once in FMOD Studio.", 0) end
    replan()
    if look() then replan() end
    if other_project() then error("Another project is in front in REAPER now. Nothing was changed.", 0) end
    if C.red() > 0 then error((C.problems[1] or C.look.problems[1]) .. " Nothing was changed.", 0) end
    local s = C.session
    for _, f in ipairs(s.files) do f.to = C.look.files[f.file] or f.file end
    if #s.files > 0 then
      render_files(s)
      measure(s)
      shift_files(s)
    end
    -- the start times are fixed now; lengths changed if silence was cut
    local nodes, problems = build_plan()
    C.nodes, given = nodes, {}
    local written = #s.files > 0 and place_files(s) or 0
    local total = { byHand = {}, gone = {}, problems = problems, new = 0, updated = 0, others = C.linked(), inside = C.inside(), written = written, files = #s.files }
    local before, changed = C.look.nodes, {} -- to say which events are different now
    each_node(nodes, function(n, root) for _, f in ipairs(n.files or {}) do if f.src.written then changed[root.k] = true end end end)
    local pack, mem = plan.pack(nodes), memory()
    for i = 1, #pack, 5 do -- a few events at a time, so FMOD's window does not freeze
      C.progress = ("Event %d of %d"):format(i, #pack)
      local part = { table.unpack(pack, i, math.min(i + 4, #pack)) }
      local own = {}
      for k, v in pairs(mem) do for _, n in ipairs(part) do if k == n.k or k:sub(1, #n.k + 1) == n.k .. "/" or k:find("^%a+:") then own[k] = v end end end
      local res = bridge.call("build", { project = C.fmod.project, nodes = part, mem = own }, 120)
      remember(mem, res)
      for _, n in ipairs(part) do
        if res.made[n.k] then total.new = total.new + 1
        elseif res.made[n.k] == false and (changed[n.k] or before[n.k] and before[n.k].s == "up") then total.updated = total.updated + 1 end
      end
      for k, v in pairs(res.byHand) do total.byHand[k] = v end
      for k, v in pairs(res.gone) do total.gone[k] = v end
      for _, v in ipairs(res.problems) do total.problems[#total.problems + 1] = v end
    end
    unread = {}
    plan.each(C.rows, function(row) -- the new parameters are in a folder now and stay there, also when the event goes to another one
      local folder, text = words.split(row)
      if words.rows[row.t].names == "parameter" and not folder then row.v = words.join(row, C.home(row), text) end
    end)
    C.save()
    for _, f in ipairs(s.files) do f.data, f.w_info, f.written, f.unread = nil, nil, nil, nil end
    C.result = total
    C.status = { text = C.describe(total), bad = #total.problems > 0 }
    C.progress, names, looked = "Checking", {}, false -- the window says at once how it is now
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

-- "2 new events, 1 event updated, 1 new Audio Track"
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
  local count = words.count
  local s = C.sum(t.new, t.updated, t.others, t.inside)
  local keep = s ~= "" and ". Save the project in FMOD to keep it." or ""
  if s == "" then s = "No changes" end
  local hand, gone = 0, 0
  for _, v in pairs(t.byHand) do hand = hand + #v end
  for _, v in pairs(t.gone) do gone = gone + #v end
  if hand > 0 then s = s .. ". Kept " .. count(hand, "change") .. " you made in FMOD" end
  if gone > 0 then s = s .. ". Left out " .. gone .. " you removed in FMOD" end
  return s .. keep
end

function C.start() bridge.start() C.load() end
function C.stop() bridge.stop() end
C.bridge = bridge
return C
