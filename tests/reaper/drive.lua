-- Runs ReaFMOD's core without its window and executes test steps that Python writes to a folder
local dir = debug.getinfo(1, "S").source:match("@(.*[\\/])")
local f = io.open(dir .. "drive.cfg") local work, lib = f:read("l"), f:read("l") f:close()
package.path = lib .. "/?.lua;" .. package.path
local json, C = require "json", nil
local n, step, t0 = 1, nil, 0
function wait(test, secs) local t = reaper.time_precise() while not test() do if reaper.time_precise() - t > (secs or 20) then error("timeout waiting", 2) end coroutine.yield() end end
local function write(v) local o = io.open(work .. "/tmp", "wb") o:write(json.encode(v)) o:close() os.rename(work .. "/tmp", work .. "/out" .. n .. ".json") n = n + 1 end
local ok, err = xpcall(function() C = require "core" _G.C = C C.start() end, debug.traceback)
if not ok then write { error = err } return end
function ready() wait(function() return C.fmod and C.look and not C.busy end, 25) end
function render() local res C.render(function(x) res = x end) wait(function() return res or (C.status and C.status.bad and not C.busy) end, 100) return res or { failed = C.status.text } end
function settle() C.changed() local t = reaper.time_precise() wait(function() return reaper.time_precise() - t > 1.2 and C.look and not C.busy end) end
local function loop()
  local fine, why = xpcall(C.update, debug.traceback)
  if not fine then write { error = why } return end
  if not step then
    local g = io.open(work .. "/cmd" .. n .. ".lua", "rb")
    if g then local src = g:read("a") g:close()
      if src == "quit" then C.stop() return end
      local fn, e = load(src, "=step" .. n)
      if not fn then write { error = e } else step = coroutine.create(fn) end end
  end
  if step then
    local good, v = coroutine.resume(step)
    if not good then write { error = debug.traceback(step, tostring(v)) } step = nil
    elseif coroutine.status(step) == "dead" then write { ok = true, v = v } step = nil end
  end
  reaper.defer(loop)
end
loop()
