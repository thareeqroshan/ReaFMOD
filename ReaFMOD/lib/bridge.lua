-- @noindex
-- Talks to FMOD Studio through bridge.eel. Calls run inside a coroutine and wait for FMOD's answer.
local r, json = reaper, require "json"
local SEC = "ReaFMOD_bridge"
local B = { state = "closed", session = 0, frames = {} }

local dir = debug.getinfo(1, "S").source:match("@(.*[\\/])")
local queued, read, partial, alive, starting, last_beat, beat_checks, command = 0, 0, "", 0, false, nil, 0, nil

local function get(k) return r.GetExtState(SEC, k) end
local function set(k, v) r.SetExtState(SEC, k, tostring(v), false) end

local function launch()
  command = r.AddRemoveReaScript(true, 0, dir .. "bridge.eel", true)
  r.Main_OnCommand(command, 0)
  queued, read, partial, B.session, starting = 0, 0, "", 0, false
end

-- A bridge left over from a crash is still running for a few seconds. Starting a second one would open a REAPER dialog.
function B.start()
  last_beat, beat_checks, starting = get("beat"), 0, true
end

function B.stop()
  if command then r.AddRemoveReaScript(false, 0, dir .. "bridge.eel", true) end
end

local function forget_requests()
  B.frames = {}
  partial = ""
end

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
      if kind == "out" or kind == "error" then B.frames[#B.frames + 1] = { kind, (text:gsub("[\r\n]+$", "")) } end
      partial = partial:sub(e + 1)
    end
  end
end

-- Send JavaScript and wait for the result. Raises an error with FMOD's message if it fails.
function B.eval(js, timeout)
  if B.state ~= "up" then error("FMOD Studio is not connected", 0) end
  local session = B.session
  B.frames = {}
  queued = queued + 1
  r.SetExtState(SEC, "q" .. queued, js, false)
  set("queued", queued)
  local t = r.time_precise()
  while #B.frames == 0 do
    if B.state ~= "up" or B.session ~= session then error("FMOD Studio closed the connection", 0) end
    if r.time_precise() - t > (timeout or 60) then error("FMOD Studio is not answering. Is a window open in FMOD that needs an answer?", 0) end
    coroutine.yield()
  end
  local f = table.remove(B.frames, 1)
  if f[1] == "error" then
    if f[2]:find("undo operation") then error("FMOD Studio is busy. Close any open window in FMOD and try again.", 0) end
    error((f[2]:gsub("^%a*Error: ", "")), 0)
  end
  return f[2]
end

local function upload(key, text)
  local size, i, n = 12000, 1, 0
  while i <= #text do
    local e = math.min(i + size - 1, #text)
    while e < #text and (text:byte(e + 1) & 0xC0) == 0x80 do e = e - 1 end -- never cut inside a character
    B.eval(("__reafmod.put(%s,%d,%s)"):format(json.quote(key), n, json.quote(text:sub(i, e))))
    i, n = e + 1, n + 1
  end
end

local source
local function install()
  if not source then
    local f = assert(io.open(dir .. "fmod.js", "rb"))
    source = f:read("a") f:close()
    local sum = 0
    for k = 1, #source do sum = (sum * 31 + source:byte(k)) % 4294967296 end
    B.version = ("%08x"):format(sum)
    source = source:gsub("__VERSION__", B.version, 1)
  end
  if B.eval("typeof __reafmod==='undefined'?'':String(__reafmod.version)") ~= B.version then
    B.eval("globalThis.__reafmod={buf:{},put:function(k,i,s){(this.buf[k]=this.buf[k]||[])[i]=s;return 'ok'}};'ok'")
    upload("source", source)
    B.eval("(0,eval)(__reafmod.buf.source.join(''))")
  end
  B.installed = true
end

-- Call one of the functions in fmod.js with a table, get a table back.
function B.call(name, args, timeout)
  if not B.installed then install() end
  upload("job", json.encode(args or {}))
  return json.decode(B.eval(("__reafmod.call(%s,'job')"):format(json.quote(name)), timeout))
end

return B
