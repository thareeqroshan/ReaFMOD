-- @noindex
-- Runs ReaFMOD's core without its window and executes test steps that Python writes to a folder
local dir = debug.getinfo(1, "S").source:match("@(.*[\\/])")
local f = io.open(dir .. "drive.cfg") local work, lib, window = f:read("l"), f:read("l"), f:read("l") f:close()
package.path = lib .. "/?.lua;" .. package.path
local json, C = require "json", nil
local n, step, t0 = 1, nil, 0
function wait(test, secs) local t = reaper.time_precise() while not test() do if reaper.time_precise() - t > (secs or 20) then error("timeout waiting. " .. tostring(C and C.trouble or ""), 2) end coroutine.yield() end end
local function write(v) local o = io.open(work .. "/tmp", "wb") o:write(json.encode(v)) o:close() os.rename(work .. "/tmp", work .. "/out" .. n .. ".json") n = n + 1 end

-- The real window, off-screen. Buttons are pressed by their label and boxes filled by their content,
-- because ReaImGui reads the real mouse and a test must not move that.
local function open_window()
  package.path = reaper.ImGui_GetBuiltinPath() .. "/?.lua;" .. package.path
  local I = setmetatable({}, { __index = require "imgui" "0.9" })
  local want, typed, seen, sticky, used, boxes = nil, nil, {}, nil, false, 0
  function press(label, nth) want = { label, nth or 1 } wait(function() return not want end, 5) end
  function fill(old, new, nth) typed = { old, new, nth or 1 } wait(function() return not typed end, 5) U.close() end
  local function hit(label) if not want then return false end
    seen[label] = (seen[label] or 0) + 1
    if want[1] == label and want[2] == seen[label] then want = nil return true end return false end
  local real = getmetatable(I).__index
  local near = 0 -- NEAR = 2: draw the second row as if the mouse is on it
  -- DOCK = -1: the window sits in REAPER's docker. SIZES counts the sizes it had there, because a docker starts very small
  function I.Begin(ctx, ...) seen, boxes, near = {}, 0, 0 if not used then sticky = nil end used = false
    if FREE then local v, o = real.Begin(ctx, ...) if v then DOCKED, SIZE = real.IsWindowDocked(ctx), { real.GetWindowSize(ctx) } end return v, o end -- the window goes where its buttons send it
    if DOCK then real.SetNextWindowDockID(ctx, DOCK) local v, o = real.Begin(ctx, ...) if v then DOCKED = real.IsWindowDocked(ctx) local w, h = real.GetWindowSize(ctx) SIZES = SIZES or {} SIZES[("%dx%d"):format(w, h)] = true end return v, o end
    real.SetNextWindowPos(ctx, AT or 3000, 60) real.SetNextWindowSize(ctx, WIDTH or 780, HEIGHT or 760) return real.Begin(ctx, ...) end
  function I.IsWindowHovered(...) return NEAR ~= nil or real.IsWindowHovered(...) end
  function I.IsMouseHoveringRect(...) near = near + 1 if NEAR then return near == NEAR end return real.IsMouseHoveringRect(...) end
  -- KEYS: real key presses, so the boxes take the cursor. Otherwise not: a box with the cursor in it keeps its own copy of the text, so fill() could not change it
  function I.SetKeyboardFocusHere(...) if KEYS then real.SetKeyboardFocusHere(...) end end
  function I.Button(ctx, label, ...) local b = real.Button(ctx, label, ...) return hit((label:gsub("##.*", ""))) or b end
  function I.InvisibleButton(ctx, label, ...) local b = real.InvisibleButton(ctx, label, ...) return hit((label:gsub("##.*", ""))) or b end
  function I.Checkbox(ctx, label, v) local b, now = real.Checkbox(ctx, label, v) if hit(label) then return true, not v end return b, now end
  function I.Selectable(ctx, label, ...) local b = real.Selectable(ctx, label, ...) return hit((label:gsub("##.*", ""))) or b end
  function I.InputTextWithHint(ctx, id, hint, v, ...)
    if id == "##name" then local a, b = real.InputTextWithHint(ctx, id, hint, v, ...) if typed and typed[1] == "name" then b, typed = typed[2], nil return true, b end return a, b end
    if id ~= "##q" then
      local a, b = real.InputTextWithHint(ctx, id, hint, v, ...)
      if typed and id == "##v" and typed[1] == v then boxes = boxes + 1 if boxes == typed[3] then b = typed[2] typed = nil return true, b end end
      return a, b
    end
    local a, b = real.InputTextWithHint(ctx, id, hint, v, ...) used = true if typed and typed[1] == "search" then sticky = typed[2] typed = nil end return a, sticky or b end
  package.loaded.imgui = function() return I end
  _G.U = require "ui"
end
local ok, err = xpcall(function() C = require "core" _G.C, _G.W, _G.plan = C, require "words", require "plan" if window == "window" then open_window() end C.start() end, debug.traceback)
if not ok then write { error = err } return end
function ready() wait(function() return C.fmod and C.look and not C.busy end, 90) end
function render() local res C.render(function(x) res = x end) wait(function() return res or (C.status and C.status.bad and not C.busy) end, 100) return res or { failed = C.status.text } end
function settle() C.changed() local t = reaper.time_precise() wait(function() return reaper.time_precise() - t > 1.2 and C.look and not C.busy end) end
local function loop()
  local fine, why = xpcall(function() C.update() if U then U.frame() end end, debug.traceback)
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
