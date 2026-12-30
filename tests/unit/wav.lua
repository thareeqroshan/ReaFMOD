-- lua54 tests/unit/wav.lua, from the root of the repo. Reads, compares and shortens WAV files.
package.path = "ReaFMOD/lib/?.lua;" .. package.path
local wav = require "wav"
local ok, bad, made = 0, 0, {}
local function is(name, got, want)
  if got == want then ok = ok + 1 else bad = bad + 1 print(("FAIL %s\n  got  %s\n  want %s"):format(name, tostring(got):sub(1, 200), tostring(want):sub(1, 200))) end
end
local function path(name) local p = os.tmpname() .. name made[#made + 1] = p return p end
local function save(p, s) local f = assert(io.open(p, "wb")) f:write(s) f:close() return p end
local function chunk(id, body) return id .. string.pack("<I4", #body) .. body .. (#body % 2 == 1 and "\0" or "") end
-- kind: i2, i3, i4, f or d. frames: { { left, right }, … }
local function file(kind, frames, o)
  o = o or {}
  local bytes, ch, t = string.packsize("<" .. kind), #frames[1], {}
  for _, f in ipairs(frames) do for _, v in ipairs(f) do t[#t + 1] = string.pack("<" .. kind, v) end end
  local fmt = string.pack("<I2I2I4I4I2I2", o.ext and 0xFFFE or kind:find("[fd]") and 3 or 1, ch, 48000, 48000 * ch * bytes, ch * bytes, bytes * 8)
  if o.ext then fmt = fmt .. string.pack("<I2I2I4I2", 22, bytes * 8, 3, 1) .. "\0\0\0\0\16\0\128\0\0\170\0\56\155\113" end
  local data = table.concat(t)
  local all = (o.big and chunk("ds64", string.pack("<I8I8I8I4", 0, #data, #frames, 0)) or "") .. chunk("fmt ", fmt) .. chunk("LIST", o.date or "monday")
    .. (o.more or "") .. "data" .. string.pack("<I4", o.big and 0xFFFFFFFF or #data) .. data .. (#data % 2 == 1 and "\0" or "") .. (o.after or "")
  return save(path(".wav"), (o.big and "RF64" or "RIFF") .. string.pack("<I4", 4 + #all) .. "WAVE" .. all)
end
local function audio(p) local w, t = wav.read(p), {} for s in wav.pieces(p, w.at, w.size) do t[#t + 1] = s end return table.concat(t) end
local function rep(n, v) local t = {} for i = 1, n do t[i] = { v, -v } end return t end
local function join(a, b) return table.move(b, 1, #b, #a + 1, a) end

for _, x in ipairs { { "i2", 0, 5000 }, { "i3", 3, 900000 }, { "i4", 100, 1 << 28 }, { "f", 1e-6, .5 }, { "d", 1e-6, .5 } } do
  for _, quiet in ipairs { 0, 1, 255, 256, 257, 700 } do -- the quiet part ends around the blocks that are looked at together
    local p = file(x[1], join(rep(quiet, x[2]), rep(300, x[3])))
    local w = wav.read(p)
    is(x[1] .. " frames", w.frames, quiet + 300)
    is(x[1] .. " first sound after " .. quiet, wav.first_sound(w), quiet)
  end
end
is("only the right side sounds", wav.first_sound(wav.read(file("i3", { { 0, 0 }, { 0, 0 }, { 0, 90000 } }))), 2)
is("mono", wav.first_sound(wav.read(file("i3", { { 0 }, { 5 }, { -90000 } }))), 2)
is("silent", wav.first_sound(wav.read(file("i2", rep(500, 0)))), 0)
is("a sound after more than one piece", wav.first_sound(wav.read(file("i3", join(rep(400000, 1), rep(10, 900000))))), 400000)
is("the longer kind of head", wav.read(file("i3", rep(4, 7), { ext = true })).bits, 24)
is("RF64", wav.read(file("i2", rep(9, 7), { big = true })).frames, 9)
is("no WAV file", wav.read(save(path(".ogg"), "OggS and so on")), nil)
is("no file", wav.read("not there.wav"), nil)
is("nothing in it", wav.read(save(path(".wav"), "")), nil)
is("ends in the middle", wav.read(save(path(".wav"), "RIFF\0\0\0\0WAVEfmt ")), nil)

local a = file("i3", rep(1000, 7000), { date = "monday" })
is("another date", wav.same(a, file("i3", rep(1000, 7000), { date = "a longer tuesday" })), true)
is("another sound", wav.same(a, file("i3", rep(1000, 7001))), false)
is("longer", wav.same(a, file("i3", rep(1001, 7000))), false)
is("other bits", wav.same(file("i2", rep(6, 7)), file("i3", rep(4, 7))), false)
is("not there", wav.same(a, "not there.wav"), false)
is("both not there", wav.same("not there.wav", "not there.wav"), false)
is("other kinds, the same", wav.same(save(path(".ogg"), "abc"), save(path(".ogg"), "abc")), true)
is("other kinds, not the same", wav.same(save(path(".ogg"), "abc"), save(path(".ogg"), "abcd")), false)
is("a different end after more than one piece", wav.same(file("i3", join(rep(400000, 1), rep(1, 5))), file("i3", join(rep(400000, 1), rep(1, 6)))), false)

local cue = chunk("cue ", string.pack("<I4I4I4c4I4I4I4", 1, 1, 50, "data", 0, 0, 50))
local smpl = chunk("smpl", ("\0"):rep(28) .. string.pack("<I4I4I4I4I4I4I4I4", 1, 0, 1, 0, 30, 90, 0, 0))
local p = file("i3", join(rep(20, 0), rep(81, 7000)), { more = cue, after = smpl })
for _, cut in ipairs { 20, 1, -10 } do
  local new = {} for s in wav.shift(wav.read(p), cut) do new[#new + 1] = s end
  new = table.concat(new)
  local q = save(path(".wav"), new)
  local w = wav.read(q)
  is("cut " .. cut .. ": size in the head", string.unpack("<I4", new, 5), #new - 8)
  is("frames", w.frames, 101 - cut)
  is("audio", audio(q), cut > 0 and audio(p):sub(cut * 6 + 1) or ("\0"):rep(-cut * 6) .. audio(p))
  is("first sound", wav.first_sound(w), 20 - cut)
  local got = {}
  for _, c in ipairs(w.chunks) do got[c[1]] = c[2] end
  is("cue", select(2, string.unpack("<I4I4", got["cue "], 5)), 50 - cut)
  is("loop", ("%d %d"):format(string.unpack("<I4I4", got.smpl, 45)), ("%d %d"):format(30 - cut, 90 - cut))
end

-- a loop that stops early closes the file too
local long = save(path(".raw"), ("x"):rep(3 << 20))
for s in wav.pieces(long) do is("a piece", #s, 1 << 20) break end
for s in wav.shift(wav.read(made[1]), 1) do is("the head", s:sub(1, 4), "RIFF") break end

for _, x in ipairs(made) do
  local gone, why = os.remove(x) -- a file that is still open cannot be removed on Windows
  if not gone then bad = bad + 1 print("FAIL still open: " .. why) end
  os.remove(x:match("^(.*)%.%w+$"))
end
print(("%d ok, %d failed"):format(ok, bad))
os.exit(bad == 0)
