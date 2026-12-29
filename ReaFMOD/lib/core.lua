-- @noindex
-- Everything ReaFMOD does, without any window: the setup, the plan, and the render.
-- The window and the automated tests both drive this file.
local r, json = reaper, require "json"
local bridge, session, plan, wav, words = require "bridge", require "session", require "plan", require "wav", require "words"
local C = { rows = {}, nodes = {}, problems = {}, folder = nil, types = nil, fmod = nil, look = nil, status = nil, busy = false, at = {}, version = "0.4.0" }

local SEC = "ReaFMOD"
local next_id, thread, fingerprint, last_read, changed_at, looked, look_again = 1, nil, nil, 0, 0, false, 0

-- ---------- setup, saved in the REAPER project ----------

local function stored(key) local ok, s = r.GetProjExtState(0, SEC, key) return ok == 0 and "" or s end
local function load_json(key)
  local s = stored(key)
  if s == "" then return nil end
  local fine, v = pcall(json.decode, s)
  return fine and v or nil
end

function C.row(t, n, v, rows, to)
  next_id = next_id + 1
  return { id = tostring(next_id), t = t, n = n, v = v or "", rows = rows or {}, to = to }
end

-- The line above the rows: where in FMOD's Events browser the events go. Empty is the top level.
local function place(v) return { id = "folder", t = "folder", n = "Event Folder", v = v or "", rows = {} } end
C.folder = place()

local function clean(rows) -- only what belongs in the project file
  local out = {}
  for i, row in ipairs(rows) do out[i] = { id = row.id, t = row.t, n = row.n, v = row.v, to = row.to, rows = #row.rows > 0 and clean(row.rows) or nil } end
  return #out > 0 and out or json.empty_array
end

function C.save()
  local still = C.rendered == session.fingerprint() -- saving the rows is no change of the sounds
  C.unsaved = false
  C.stored = json.encode { version = C.place and 2 or 1, next_id = next_id, folder = C.folder.v ~= "" and C.folder.v or nil, rows = clean(C.rows) }
  r.SetProjExtState(0, SEC, "setup", C.stored)
  r.MarkProjectDirty(0)
  if still then C.rendered = session.fingerprint() end
end

local function default_name()
  local pattern = session.str("RENDER_PATTERN"):gsub("\\", "/"):match("[^/]*$")
  return pattern ~= "" and pattern or "$project"
end
function C.default_rows() return { C.row("Event", "Event", default_name()) } end -- one event per file, named like the file

-- Another project was opened, in this tab or another one, or Undo brought back older rows.
-- Rows nobody touched yet follow the file name in the render settings.
local function other_project()
  if r.EnumProjects(-1) ~= C.project or stored("setup") ~= C.stored then return true end
  local row = C.rows[1]
  return C.stored == "" and #C.rows == 1 and #row.rows == 0 and row.v == C.default and C.default ~= default_name()
end

function C.load()
  C.unsaved = false
  local s = load_json("setup")
  C.project, C.stored, C.default = r.EnumProjects(-1), stored("setup"), default_name()
  C.folder = place(s and s.folder)
  C.place = not (s and s.rows) or (s.version or 1) >= 2 -- instruments on tracks start where they start in REAPER. Setups from before 0.3 say so with a Position row
  if s and s.rows then
    next_id = tonumber(s.next_id) or 1000
    C.rows = s.rows
    plan.each(C.rows, function(row) row.rows = row.rows or {} row.v = row.v or "" end)
  else C.rows = C.default_rows() end
  C.changed()
end

-- What ReaFMOD made in this FMOD project earlier, so it can be found and updated without undoing your changes
local function memory() local all = load_json("links") or {} return all[C.fmod.id] or {}, all end
local function remember(new, drop)
  local mem, all = memory()
  for _, k in ipairs(drop or {}) do mem[k] = nil end
  for k, v in pairs(new) do mem[k] = v end
  all[C.fmod.id] = mem
  r.SetProjExtState(0, SEC, "links", json.encode(all))
  r.MarkProjectDirty(0)
end

-- ---------- what FMOD can do ----------

local cache = r.GetResourcePath() .. "/ReaFMOD types.json"
local lists = r.GetResourcePath() .. "/ReaFMOD lists.json" -- what + Add showed last time, so it has something to show at once
local function from_disk(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local ok, t = pcall(json.decode, f:read("a")) f:close()
  return ok and type(t) == "table" and t or nil
end
local function to_disk(path, t) local f = io.open(path, "wb") if f then f:write(json.encode(t)) f:close() end end
local basic = { Event = { root = true }, GroupTrack = { track = true }, SingleSound = { inst = true, files = "one" }, MultiSound = { inst = true, files = "many" },
  SoundScatterer = { inst = true, files = "many" }, ProgrammerSound = { inst = true }, NamedMarker = { logic = "marker" }, LoopRegion = { logic = "region" } }

local function types()
  if C.types then return C.types end
  local t = from_disk(cache)
  if t and t.Event then C.types = t return t end
  return basic
end

local function hello()
  local f = bridge.call("hello")
  f.unsaved = (f.project or "") == "" or nil
  f.name = (f.project or ""):match("([^/\\]*)%.fspro$") or "New project, not saved yet"
  C.fmod = f
end

-- Lists are fetched in the background. Each one is asked for at most once a second, and the last answer stays until then.
local menus, known, asked = {}, nil, {}
local function ask(key, fn)
  if C.busy or not C.fmod or r.time_precise() - (asked[key] or -9) < 1 then return end
  if C.run(fn, true) then asked[key] = r.time_precise() end
end
function C.menu(t) known = known or from_disk(lists) or {} return menus[t] or known[t] end
function C.ask_menu(t)
  if not menus[t] then ask("menu " .. t, function() menus[t] = bridge.call("menu", { type = t }) known[t] = menus[t] to_disk(lists, known) end) end
  return menus[t] ~= nil
end
local names = {}
-- event: the id of an event in FMOD, for the names in it, and to put what it uses first
function C.choices(t, event) return names[t .. "|" .. (event or "")] end
function C.ask_choices(t, event)
  local key = t .. "|" .. (event or "")
  ask("choices " .. key, function() names[key] = bridge.call(t == "folder" and "folders" or "choices", { type = t, event = event }) end)
end

-- ---------- one job at a time ----------

-- Messages for people are raised without a place in the code. Anything else is a mistake in ReaFMOD itself.
local function message(err)
  local where = tostring(err):match("[%w_]+%.lua:%d+: .*")
  return where and "Something went wrong in ReaFMOD. Please report this: " .. where or tostring(err)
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
local function build_plan() return plan.build(C.rows, C.session, types(), C.folder.v, { place = C.place, at = function(k) return C.at[k] end, folder = C.folder }) end
local function replan()
  local texts, has = plan.texts(C.rows, C.folder.v), {}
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
  local res = bridge.call("look", { project = C.fmod.project, nodes = #C.nodes > 0 and plan.pack(C.nodes) or json.empty_array, mem = (memory()) })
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
  local n = C.wrong(C.folder) and 1 or 0
  plan.each(C.rows, function(row) if C.wrong(row) then n = n + 1 end end)
  return n
end

local function each_node(nodes, fn, root) for _, n in ipairs(nodes) do fn(n, root or n) each_node(n["in"] or {}, fn, root or n) end end

-- new, up, same, gone or ask. Nothing when FMOD has not said yet.
function C.state(n)
  local x = C.look and C.look.nodes[n.k]
  if not x then return nil end
  if x.s == "same" and x.audio and C.rendered ~= C.printed then return "up", x end -- these sounds may have changed in REAPER
  return x.s, x
end

-- The names a row gives, each with its state: { { n = name, s = state } }. Labels and values of conditions count as names.
function C.gives(row)
  if given[row.id] then return given[row.id] end
  local out, by = {}, {}
  local function add(name, s, on)
    name = tostring(name or "")
    if by[name] then if s == "new" then by[name].s = s end return end
    by[name] = { n = name, s = s, on = on and #on > 0 and table.concat(on, ", ") or nil } out[#out + 1] = by[name]
  end
  local function label(root, parameter, name) -- is this label new?
    for _, p in ipairs(root["in"]) do if p.t == "ParameterProxy" and p.n == parameter then
      local s, x = C.state(p)
      if not s then return nil end
      if x.made then return "new" end
      for _, l in ipairs(x.add or {}) do if l == name then return "new" end end
    end end
    return "same"
  end
  each_node(C.nodes, function(n, root)
    if n.rows == row then
      if n.c then add(n.c.min == n.c.max and n.c.min or n.c.min .. " to " .. n.c.max, C.look and label(root, n.c.p, n.c.min))
      else
        local s, x = C.state(n)
        add(n.own or n.l and n.t:find("^auto:") and n.n or n.n, n.t == "ParameterProxy" and (x and x.made and "new" or s and "same") or s, x and x.on)
      end
    end
    for _, e in ipairs(n.set) do if e.rows == row then
      if type(e.v) == "table" then for _, l in ipairs(e.v) do add(l, C.look and label(root, n.n, l)) end
      else
        local s, x = C.state(n)
        local change = x and x.set and x.set[e.k]
        if n.on and e.k == "parameter" then add(n.on.whole or n.on.min, C.look and label(root, n.on.p, n.on.min))
        else add(type(e.v) == "number" and ("%.3f"):format(e.v):gsub("%.?0+$", "") or e.v, s and (change and change.isNew and "new" or "same")) end
      end
    end end
  end)
  given[row.id] = out
  return out
end

-- A parameter of an event: its labels in FMOD's order with the new ones at the end, or the two ends of its range
function C.scale(event, name)
  for _, p in ipairs(event["in"]) do if p.t == "ParameterProxy" and p.n == name then
    local _, x = C.state(p)
    local q, labels = p.needs or {}, {}
    for _, l in ipairs(x and x.has or {}) do labels[#labels + 1] = l end
    for _, l in ipairs(x and x.add or not x and q.labels or {}) do labels[#labels + 1] = l end
    if #labels > 0 then return labels end
    return nil, x and x.range and x.range[1] or q.from or 0, x and x.range and x.range[2] or q.far or 1
  end end
end

-- Where an instrument is on its parameter sheet: from, to, and how far the crossfades go at both ends. The same as spot() in fmod.js
function C.spot(n, labels, last)
  local on = n.on
  local a, b = tonumber((on.min:gsub(",", "."))), tonumber((on.max:gsub(",", ".")))
  for i, l in ipairs(labels or {}) do if l == (on.whole or on.min) then a, b = i - 1, i - 1 break end if l == on.min then a = i - 1 end if l == on.max then b = i - 1 end end
  if not a or not b then return 0, 0, 0, 0 end
  if labels then return a, b + 1, 0, 0 end
  a, b = math.min(a, b), math.max(a, b)
  local to = on.range and b or on.next or last
  if to <= a then to = a + 1 end
  return a, to + (on.cross or 0), on.fade or 0, on.cross or 0
end

-- The event in FMOD that a row belongs to: its id and its name
function C.event_of(row)
  for _, top in ipairs(C.rows) do
    local mine = top == row
    plan.each(top.rows, function(x) mine = mine or x == row end)
    if mine then
      for _, n in ipairs(C.nodes) do if n.rows == top then local x = C.look and C.look.nodes[n.k] if x and x.id then return x.id, n.own or n.n end end end
      return nil
    end
  end
end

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
      if C.known_types ~= C.fmod.version then menus = {}
        C.types = bridge.call("types") C.known_types = C.fmod.version fingerprint = nil
        to_disk(cache, C.types)
      end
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
  elseif C.ask_menu("Event") then C.ask_menu("") end -- so + Add opens with its list
end

-- ---------- render to FMOD ----------

local function read_file(path) local f = io.open(path, "rb") if not f then return nil end local s = f:read("a") f:close() return s end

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
      if not n.files or not n.position and not C.place then return end -- in setups from before 0.3, only a Position row decides
      local at
      if n.position then for _, x in ipairs(n.set) do if x.k == "start" and type(x.v) == "number" and not x.pending then at = x.v end end end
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
    local path = root .. "/" .. f.file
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
    if C.red() > 0 then error((C.problems[1] or C.look.problems[1]) .. " Nothing was changed.", 0) end
    local s = C.session
    if #s.files > 0 then
      render_files(s)
      measure(s)
      shift_files(s)
    end
    -- the start times are fixed now; lengths changed if silence was cut
    local nodes, problems = build_plan()
    C.nodes, given = nodes, {}
    local written = #s.files > 0 and place_files(s) or 0
    local total = { made = {}, byHand = {}, gone = {}, problems = problems, new = 0, updated = 0, others = C.linked(), inside = C.inside(), written = written, files = #s.files }
    local before, changed = C.look.nodes, {} -- to say which events are different now
    each_node(nodes, function(n, root) for _, f in ipairs(n.files or {}) do if f.src.written then changed[root.k] = true end end end)
    local pack, first, last = {}, {}, {}
    for _, n in ipairs(plan.pack(nodes)) do -- buses and banks come first, events that play other events come last, so what they need exists by then
      local uses, project = false, n.t ~= "Event" and n.t ~= "Snapshot"
      each_node({ n }, function(x) uses = uses or (types()[x.t] or {}).aims == "Event" end)
      if project then first[#first + 1] = n elseif uses then last[#last + 1] = n else pack[#pack + 1] = n end
    end
    table.move(last, 1, #last, #pack + 1, pack)
    local i = #first > 0 and -4 or 1
    while i <= #pack do -- a few events at a time, so FMOD's window does not freeze
      C.progress = ("Event %d of %d"):format(math.max(1, i), #pack)
      local part = i < 1 and first or { table.unpack(pack, i, math.min(i + 4, #pack)) }
      i = i + 5
      local mem, own = memory(), {}
      for k, v in pairs(mem) do for _, n in ipairs(part) do if k == n.k or k:sub(1, #n.k + 1) == n.k .. "/" then own[k] = v end end end
      local res = bridge.call("build", { project = C.fmod.project, nodes = part, mem = own }, 120)
      remember(res.mem, res.drop)
      for _, n in ipairs(part) do
        local x = res.paths[n.k]
        if x and n.t ~= "Event" then if x.isNew then total.others[#total.others + 1] = n end
        elseif x and x.isNew then total.new = total.new + 1
        elseif x and (changed[n.k] or before[n.k] and before[n.k].s == "up") then total.updated = total.updated + 1 end
      end
      for k, v in pairs(res.byHand) do total.byHand[k] = v end
      for k, v in pairs(res.gone) do total.gone[k] = v end
      for _, v in ipairs(res.problems) do total.problems[#total.problems + 1] = v end
      for _, v in ipairs(res.made) do total.made[#total.made + 1] = v end
    end
    unread = {}
    for _, f in ipairs(s.files) do f.data, f.w_info, f.written, f.unread = nil, nil, nil, nil end
    C.result = total
    C.status = { text = C.describe(total), bad = #total.problems > 0 }
    C.progress, names = "Checking", {} -- the window says at once how it is now
    replan()
    fingerprint = session.fingerprint()
    C.rendered, C.printed = fingerprint, fingerprint
    local fine, moved = pcall(look)
    if fine and moved then replan() end
    C.progress, looked = nil, fine
    if not fine then C.look = nil end
    if done then done(total) end
  end)
end

-- What is new inside events, buses and so on that are there already: only the outermost, a new track and not also what is in it
function C.inside()
  local out = {}
  local function go(n)
    local s, x = C.state(n)
    if s == "new" then if n.t ~= "ParameterProxy" or x.made then out[#out + 1] = { t = n.t, l = n.l } end -- a parameter the project has already is nothing new
    elseif s == "up" then for _, c in ipairs(n["in"]) do go(c) end end
  end
  for _, n in ipairs(C.nodes) do if C.state(n) == "up" then for _, c in ipairs(n["in"]) do go(c) end end end
  return out
end

-- Buses, banks and tags that a row like Output Bus makes, because the project does not have them yet
function C.linked()
  local out, seen = {}, {}
  for _, n in ipairs(C.nodes) do if n.t ~= "Event" then seen[n.t .. n.n] = true end end -- they have a row of their own
  each_node(C.nodes, function(n)
    local _, x = C.state(n)
    for _, s in ipairs(n.set) do
      local c = x and x.set and x.set[s.k]
      if s.link and s.link ~= "" and not s.link:find("^Parameter") and c and c.isNew and not seen[s.link .. s.v] then seen[s.link .. s.v] = true out[#out + 1] = { t = s.link } end
    end
  end)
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
  local new, updated, others = 0, 0, C.linked()
  for _, n in ipairs(C.nodes) do
    local s = C.state(n)
    if not s then return "" end
    if n.t ~= "Event" then if s == "new" then others[#others + 1] = n end
    elseif s == "new" then new = new + 1 elseif s == "up" then updated = updated + 1 end
  end
  local s = C.sum(new, updated, others, C.inside())
  return s ~= "" and s or "No changes"
end

function C.describe(t)
  local count = words.count
  local s = C.sum(t.new, t.updated, t.others, t.inside)
  if s == "" then s = "No changes" end
  local hand, gone = 0, 0
  for _, v in pairs(t.byHand) do hand = hand + #v end
  for _, v in pairs(t.gone) do gone = gone + #v end
  if hand > 0 then s = s .. ". Kept " .. count(hand, "change") .. " you made in FMOD" end
  if gone > 0 then s = s .. ". Left out " .. gone .. " you removed in FMOD" end
  return s == "No changes" and s or s .. ". Save the project in FMOD to keep it."
end

function C.start() bridge.start() C.load() end
function C.stop() bridge.stop() end
C.bridge = bridge
return C
