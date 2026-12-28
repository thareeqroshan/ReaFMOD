-- @noindex
-- Everything ReaFMOD does, without any window: the setup, the plan, and the render.
-- The window and the automated tests both drive this file.
local r, json = reaper, require "json"
local bridge, session, plan, wav, words = require "bridge", require "session", require "plan", require "wav", require "words"
local C = { rows = {}, nodes = {}, problems = {}, types = nil, fmod = nil, look = nil, status = nil, busy = false, version = "0.1.0" }

local SEC = "ReaFMOD"
local next_id, thread, fingerprint, last_read, changed_at, looked = 1, nil, nil, 0, 0, false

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

local function clean(rows) -- only what belongs in the project file
  local out = {}
  for i, row in ipairs(rows) do out[i] = { id = row.id, t = row.t, n = row.n, v = row.v, to = row.to, rows = #row.rows > 0 and clean(row.rows) or nil } end
  return #out > 0 and out or json.empty_array
end

function C.save()
  C.unsaved = false
  C.stored = json.encode { version = 1, next_id = next_id, rows = clean(C.rows) }
  r.SetProjExtState(0, SEC, "setup", C.stored)
  r.MarkProjectDirty(0)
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
  if s and s.rows then
    next_id = tonumber(s.next_id) or 1000
    C.rows = s.rows
    plan.each(C.rows, function(row) row.rows = row.rows or {} row.v = row.v or "" end)
  else C.rows = C.default_rows() end
  C.changed()
end

-- What ReaFMOD made in this FMOD project earlier, so it can be found and updated without undoing your changes
local function memory() local all = load_json("links") or {} return all[C.fmod.id] or {}, all end
local function remember(new)
  local mem, all = memory()
  for k, v in pairs(new) do mem[k] = v end
  all[C.fmod.id] = mem
  r.SetProjExtState(0, SEC, "links", json.encode(all))
  r.MarkProjectDirty(0)
end

-- ---------- what FMOD can do ----------

local cache = r.GetResourcePath() .. "/ReaFMOD types.json"
local basic = { Event = { root = true }, GroupTrack = { track = true }, SingleSound = { inst = true, files = "one" }, MultiSound = { inst = true, files = "many" },
  SoundScatterer = { inst = true, files = "many" }, ProgrammerSound = { inst = true }, NamedMarker = { logic = "marker" }, LoopRegion = { logic = "region" } }

local function types()
  if C.types then return C.types end
  local f = io.open(cache, "rb")
  if f then local ok, t = pcall(json.decode, f:read("a")) f:close() if ok and type(t) == "table" and t.Event then C.types = t return t end end
  return basic
end

local function hello()
  local f = bridge.call("hello")
  f.unsaved = (f.project or "") == "" or nil
  f.name = (f.project or ""):match("([^/\\]*)%.fspro$") or "Unsaved project"
  C.fmod = f
end

local menus = {}
function C.menu(t) return menus[t] end
function C.ask_menu(t) if not menus[t] and not C.busy then C.run(function() menus[t] = bridge.call("menu", { type = t }) end, true) end end
local names = {}
function C.choices(t) return names[t] end
function C.ask_choices(t) if not C.busy then C.run(function() names[t] = bridge.call("choices", { type = t }) end, true) end end

-- ---------- one job at a time ----------

function C.run(fn, quiet)
  if thread then return false end
  thread = coroutine.create(function()
    local ok, err = pcall(fn)
    if not ok and not quiet then C.status = { bad = true, text = tostring(err) } end
    if not quiet then C.busy = false end
  end)
  if not quiet then C.busy = true C.status = nil end
  return true
end

function C.changed() changed_at = r.time_precise() fingerprint = nil looked = false end

local function replan()
  C.session = session.read(plan.texts(C.rows))
  C.nodes, C.problems = plan.build(C.rows, C.session, types())
end

function C.update()
  bridge.update()
  if thread then
    local ok, err = coroutine.resume(thread)
    if not ok then C.status = { bad = true, text = tostring(err) } C.busy = false end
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
      if not ok then C.status = { bad = true, text = tostring(err) } end
      fingerprint = session.fingerprint()
    end
  end
  if bridge.state ~= "up" then C.fmod, C.look = nil, nil
  elseif not C.fmod or now - (C.asked or 0) > 3 then -- also notices when another FMOD project is opened
    C.asked = now
    C.run(function()
      local was = C.fmod and C.fmod.project
      hello()
      if was ~= C.fmod.project then menus, names, looked = {}, {}, false end
      if not C.known_types then
        C.types = bridge.call("types") C.known_types = true fingerprint = nil
        local out = io.open(cache, "wb") if out then out:write(json.encode(C.types)) out:close() end
      end
    end, true)
  elseif not looked and fingerprint and not C.fmod.unsaved then
    looked = true
    C.run(function() C.look = bridge.call("look", { project = C.fmod.project, nodes = #C.nodes > 0 and plan.pack(C.nodes) or json.empty_array, mem = (memory()) }) end, true)
  end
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

local function each_node(nodes, fn) for _, n in ipairs(nodes) do fn(n) each_node(n["in"] or {}, fn) end end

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
    local nodes, clash = plan.build(C.rows, s, types()), false
    start = {}
    each_node(nodes, function(n)
      if not (n.position and n.files) then return end
      for _, x in ipairs(n.set) do if x.k == "start" and type(x.v) == "number" and not x.pending then
        for _, y in ipairs(n.files) do
          local f = y.src
          if start[f] and math.abs(start[f] - x.v) > 1e-9 then f.sound, clash = 0, true end -- used twice at different times: leave it whole
          start[f] = x.v
        end
      end end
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

local function place_files(s)
  local root, todo = C.fmod.assets:gsub("\\", "/"):gsub("/$", ""), {}
  for _, f in ipairs(s.files) do
    local path = root .. "/" .. f.file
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
  end
  return #todo
end

function C.can_render()
  if C.busy then return false, "Working…" end
  if bridge.state ~= "up" or not C.fmod then return false, "Open your project in FMOD Studio. From FMOD 2.03.14 on, also turn on Preferences > Interface > Enable Script Server and restart FMOD Studio." end
  if C.fmod.unsaved then return false, "Save the FMOD project first." end
  if not C.session or #C.nodes == 0 then return false, "REAPER's render settings give no files." end
  return true
end

function C.render(done)
  local ok, why = C.can_render()
  if not ok then C.status = { bad = true, text = why } return false end
  if thread then C.after = function() C.render(done) end return true end -- a quick background question to FMOD comes first
  return C.run(function()
    C.progress = "Rendering" coroutine.yield() coroutine.yield()
    hello() -- the project may have changed since the last look
    if C.fmod.unsaved then error("Save the FMOD project first.", 0) end
    replan()
    local s = C.session
    if #s.files > 0 then
      render_files(s)
      measure(s)
      shift_files(s)
    end
    -- the start times are fixed now; lengths changed if silence was cut
    local nodes, problems = plan.build(C.rows, s, types())
    C.nodes = nodes
    local written = #s.files > 0 and place_files(s) or 0
    local total = { made = {}, byHand = {}, gone = {}, problems = problems, new = 0, updated = 0, others = {}, written = written, files = #s.files }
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
      remember(res.mem)
      for _, n in ipairs(part) do
        local x = res.paths[n.k]
        if x and n.t ~= "Event" then if x.isNew then total.others[#total.others + 1] = n end
        elseif x and x.isNew then total.new = total.new + 1 elseif x then total.updated = total.updated + 1 end
      end
      for k, v in pairs(res.byHand) do total.byHand[k] = v end
      for k, v in pairs(res.gone) do total.gone[k] = v end
      for _, v in ipairs(res.problems) do total.problems[#total.problems + 1] = v end
      for _, v in ipairs(res.made) do total.made[#total.made + 1] = v end
    end
    for _, f in ipairs(s.files) do f.data, f.w_info = nil, nil end
    C.result = total
    C.status = { text = C.describe(total), bad = #total.problems > 0 }
    C.progress, looked, fingerprint, names = nil, false, nil, {}
    if done then done(total) end
  end)
end

function C.describe(t)
  local out, count = {}, words.count
  if t.new > 0 then out[#out + 1] = count(t.new, "new event") end
  if t.updated > 0 then out[#out + 1] = count(t.updated, "event") .. " updated" end
  if #t.others > 0 then out[#out + 1] = words.tally(t.others, "new ") end
  local s = table.concat(out, ", ")
  if s == "" then s = "Nothing new was made" end
  local hand, gone = 0, 0
  for _, v in pairs(t.byHand) do hand = hand + #v end
  for _, v in pairs(t.gone) do gone = gone + #v end
  if hand > 0 then s = s .. ". Kept " .. count(hand, "change") .. " you made in FMOD" end
  if gone > 0 then s = s .. ". Left out " .. gone .. " you removed in FMOD" end
  return s .. ". Save the project in FMOD to keep it."
end

function C.start() bridge.start() C.load() end
function C.stop() bridge.stop() end
C.bridge = bridge
return C
