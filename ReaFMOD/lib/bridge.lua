-- @noindex
-- Talks to FMOD Studio through bridge.eel. Calls run inside a coroutine and wait for FMOD's answer.
local r, json = reaper, require "json"
local SEC = "ReaFMOD_bridge"
local B = { state = "closed", session = 0, frames = {} }
-- Every ReaFMOD window has its own place in FMOD, so a second REAPER or another version of ReaFMOD cannot get in between
B.name = "__reafmod_" .. r.genGuid(""):gsub("%W", ""):sub(1, 12):lower()

local dir = debug.getinfo(1, "S").source:match("@(.*[\\/])")
local queued, read, partial, alive, starting, last_beat, beat_checks, command = 0, 0, "", 0, false, nil, 0, nil
local started
local late, asked_at = 0, nil -- answers nobody waits for any more, and since when a question is open

local function get(k) return r.GetExtState(SEC, k) end
local function set(k, v) r.SetExtState(SEC, k, tostring(v), false) end

local function launch()
  command = r.AddRemoveReaScript(true, 0, dir .. "bridge.eel", true)
  r.Main_OnCommand(command, 0)
  queued, read, partial, B.session, starting = 0, 0, "", 0, false
end

-- A bridge left over from a crash is still running for a few seconds. Starting a second one would open a REAPER dialog.
function B.start()
  last_beat, beat_checks, starting, started = get("beat"), 0, true, r.time_precise()
end

function B.stop()
  if command then r.AddRemoveReaScript(false, 0, dir .. "bridge.eel", true) end
end

local function forget_requests()
  B.frames = {}
  partial = ""
  late = 0
end

-- How long FMOD has been thinking about the last question, in seconds
function B.waiting() return asked_at and r.time_precise() - asked_at or 0 end

-- The first moments, when nobody can know yet whether FMOD is there
function B.trying() return started ~= nil and r.time_precise() - started < 4 end

function B.update()
  alive = alive + 1
  set("alive", alive)
  if starting then
    beat_checks = beat_checks + 1
    local beat = get("beat")
    if beat ~= last_beat and beat ~= "" then -- one is running already: use it from where it is now
      starting, queued, read = false, tonumber(get("queued")) or 0, tonumber(get("pages")) or 0
      B.session = tonumber(get("session")) or 0
    elseif beat_checks > 8 then launch() end
    return
  end
  local state, session = get("state"), tonumber(get("session")) or 0
  if session ~= B.session then B.session = session B.installed = nil forget_requests() end
  B.state = state == "up" and "up" or "closed"
  if B.state == "closed" then B.installed = nil end
  local pages = tonumber(get("pages")) or 0
  while read < pages do
    partial = partial .. get("rx" .. read)
    r.DeleteExtState(SEC, "rx" .. read, false)
    read = read + 1
    while true do
      local e = partial:find("\1", 1, true)
      if not e then break end
      local kind, text = partial:sub(1, e - 1):match("^(%a+)%(%): (.*)$")
      if kind == "out" or kind == "error" then
        if late > 0 then late = late - 1 else B.frames[#B.frames + 1] = { kind, (text:gsub("[\r\n]+$", "")) } end
      end
      partial = partial:sub(e + 1)
    end
  end
end

-- Sends pieces of JavaScript, each as soon as FMOD has answered the one before, and gives the last answer. Raises an error with FMOD's message if one fails.
function B.eval(list, timeout)
  if B.state ~= "up" then error("FMOD Studio is not connected", 0) end
  local session = B.session
  B.frames = {}
  for _, js in ipairs(list) do queued = queued + 1 r.SetExtState(SEC, "q" .. queued, js, false) end
  set("queued", queued)
  local t = r.time_precise()
  asked_at = t
  while #B.frames < #list do
    if B.state ~= "up" or B.session ~= session then asked_at = nil error("FMOD Studio closed the connection", 0) end
    if r.time_precise() - t > (timeout or 60) then asked_at = nil late = late + #list - #B.frames error(B.silent, 0) end
    coroutine.yield()
  end
  asked_at = nil
  for _, f in ipairs(B.frames) do if f[1] == "error" then
    if f[2]:find("undo operation") then error("FMOD Studio is busy. Close any open window in FMOD and try again.", 0) end
    error((f[2]:gsub("^%a*Error: ", "")), 0)
  end end
  return B.frames[#list][2]
end

B.silent = "FMOD Studio is not answering. Is a window open in FMOD that needs an answer?"

-- FMOD forgets our script when it opens or reloads a project, so every request first checks that it is still there.
-- text goes there first, in pieces, because FMOD cuts what is longer than 64 KB. js finds them in buf[key].
local function ask(key, text, js, timeout)
  local list, size, i = {}, 12000, 1
  local function add(s) list[#list + 1] = ("typeof %s==='undefined'?'gone':%s.%s"):format(B.name, B.name, s) end
  while i <= #text do
    local e = math.min(i + size - 1, #text)
    while e < #text and (text:byte(e + 1) & 0xC0) == 0x80 do e = e - 1 end -- never cut inside a character
    add(("put(%s,%d,%s)"):format(json.quote(key), #list, json.quote(text:sub(i, e))))
    i = e + 1
  end
  add(js)
  local s = B.eval(list, timeout)
  if s == "gone" then B.installed = nil return nil end
  return s
end

local source
local function install()
  if not source then
    local f = assert(io.open(dir .. "fmod.js", "rb"))
    source = f:read("a") f:close()
    local sum = 0
    for k = 1, #source do sum = (sum * 31 + source:byte(k)) % 4294967296 end
    B.version = ("%08x"):format(sum)
    source = source:gsub("__VERSION__", B.version, 1):gsub("globalThis%.__reafmod", "globalThis." .. B.name, 1)
  end
  if B.eval { ("typeof %s==='undefined'?'':String(%s.version)"):format(B.name, B.name) } ~= B.version then
    B.eval { "globalThis." .. B.name .. "={buf:{},put:function(k,i,s){(this.buf[k]=this.buf[k]||[])[i]=s;return 'ok'},run:function(){return (0,eval)(this.buf.source.join(''))}};'ok'" }
    if not ask("source", source, "run()") then return end
  end
  B.installed = true
end

-- Call one of the functions in fmod.js with a table, or with its JSON, and get a table back.
function B.call(name, args, timeout)
  local job = type(args) == "string" and args or json.encode(args or {})
  for _ = 1, 5 do
    if not B.installed then install() end
    local s = B.installed and ask("job", job, ("call(%s,'job')"):format(json.quote(name)), timeout)
    if s then return json.decode(s) end
  end
  error("FMOD Studio is still opening the project", 0)
end

return B
