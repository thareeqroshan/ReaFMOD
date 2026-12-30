-- @noindex
-- Reads and shortens WAV files, so an instrument can start where its sound starts. A file can be longer than the memory of the PC,
-- so its audio is never read at once.
local W = {}

local SILENCE = 10 ^ (-96 / 20)
local PIECE, FRAMES = 1 << 20, 256 -- how much is read at a time, and how many frames are looked at together

-- What is in a WAV file, without its audio: { path, rate, channels, bits, float, block, frames, at, size = where its audio is,
-- chunks = { { id, body } }, the one of the audio has no body }
function W.read(path)
  local f <close> = io.open(path, "rb")
  local head = f and f:read(12) or ""
  if not head:find("^RIFF....WAVE") and not head:find("^RF64....WAVE") then return nil end
  local w, i, all, big = { path = path, chunks = {} }, 12, f:seek("end"), nil
  while i + 8 <= all do
    f:seek("set", i)
    local id, n = string.unpack("<c4I4", f:read(8))
    if id == "data" and n == 0xFFFFFFFF then n = big or all end
    n = math.min(n, all - i - 8)
    local body = id ~= "data" and (f:read(n) or "") or nil
    w.chunks[#w.chunks + 1] = { id, body }
    if id == "data" then w.at, w.size = i + 8, n
    elseif id == "ds64" then big = string.unpack("<I8", body, 9)
    elseif id == "fmt " then
      local tag, ch, rate, _, block, bits = string.unpack("<I2I2I4I4I2I2", body)
      if tag == 0xFFFE and n >= 26 then tag = string.unpack("<I2", body, 25) end
      if tag ~= 1 and tag ~= 3 then return nil end
      w.channels, w.rate, w.block, w.bits, w.float = ch, rate, block, bits, tag == 3
    end
    i = i + 8 + n + n % 2
  end
  if not (w.rate and w.at and w.block > 0) then return nil end
  w.frames = w.size // w.block
  return w
end

-- The content of a file, piece by piece: all of it, or size bytes from at on. For a for loop, which closes the file at its end, also when it stops early
function W.pieces(path, at, size)
  local f = io.open(path, "rb")
  if not f then return nil end
  f:seek("set", at or 0)
  local left = size or math.maxinteger
  return function()
    local s = left > 0 and f:read(math.min(PIECE, left)) or nil
    left = left - #(s or "")
    return s
  end, nil, nil, f
end

-- Do two files sound the same? REAPER writes the date into every file, so only the audio of a WAV file counts
function W.same(a, b)
  local x, y = W.read(a) or {}, W.read(b) or {}
  for _, k in ipairs { "rate", "channels", "bits", "float", "size" } do if x[k] ~= y[k] then return false end end
  local one, _, _, f <close> = W.pieces(a, x.at, x.size)
  local two, _, _, g <close> = W.pieces(b, y.at, y.size)
  if not one or not two then return false end
  while true do
    local s = one()
    if s ~= two() then return false end
    if not s then return true end
  end
end

-- First frame that can be heard. 0 when unsure or silent, which only means nothing is cut.
function W.first_sound(w)
  local bytes = w.bits // 8
  if bytes < 2 then return 0 end
  local kind = w.float and (bytes == 8 and "d" or "f") or "i" .. bytes
  local limit, seen = SILENCE * (w.float and 1 or 2 ^ (w.bits - 1)), 0
  local next_piece, _, _, f <close> = W.pieces(w.path, w.at, w.frames * w.block)
  local rest = ""
  for s in next_piece do
    s = rest .. s
    local whole = #s // w.block * w.block -- a piece can end inside a frame
    for p = ((s:find("[^\0]") or #s + 1) - 1) // w.block * w.block + 1, whole, FRAMES * w.block do
      local n = math.min(FRAMES * w.block, whole - p + 1) // bytes
      local all = "<" .. kind:rep(n)
      if math.max(string.unpack(all, s, p)) > limit or math.min(string.unpack(all, s, p)) < -limit then
        for i = 0, n - 1 do if math.abs(string.unpack("<" .. kind, s, p + i * bytes)) > limit then return seen + (p - 1) // w.block + i // w.channels end end
      end
    end
    seen, rest = seen + whole // w.block, s:sub(whole + 1)
  end
  return 0
end

-- The same file without the first frames, or with silence before them when the number is negative. Loop points and cues move along.
-- For a for loop, as in W.pieces
function W.shift(w, cut)
  local out, all = {}, 4
  for _, ck in ipairs(w.chunks) do
    local id, body = ck[1], ck[2]
    if id == "cue " and #body >= 4 then
      local n, t = string.unpack("<I4", body), { body:sub(1, 4) }
      for k = 0, n - 1 do
        local p = 5 + k * 24
        if #body < p + 23 then break end
        local cid, pos, chunk, a, b, off = string.unpack("<I4I4c4I4I4I4", body, p)
        t[#t + 1] = string.pack("<I4I4c4I4I4I4", cid, math.max(0, pos - cut), chunk, a, b, math.max(0, off - cut))
      end
      body = table.concat(t)
    elseif id == "smpl" and #body >= 36 then
      local n, t = string.unpack("<I4", body, 29), { body:sub(1, 36) }
      for k = 0, n - 1 do
        local p = 37 + k * 24
        if #body < p + 23 then break end
        local cid, kind, a, b, frac, count = string.unpack("<I4I4I4I4I4I4", body, p)
        t[#t + 1] = string.pack("<I4I4I4I4I4I4", cid, kind, math.max(0, a - cut), math.max(0, b - cut), frac, count)
      end
      body = table.concat(t)
    end
    if id ~= "ds64" and id ~= "JUNK" then
      local n = body and #body or w.size - cut * w.block
      out[#out + 1], all = { id .. string.pack("<I4", n), body, n % 2 == 1 and "\0" or "" }, all + 8 + n + n % 2
    end
  end
  local job = coroutine.create(function()
    coroutine.yield("RIFF" .. string.pack("<I4", all) .. "WAVE")
    for _, x in ipairs(out) do
      coroutine.yield(x[1])
      if x[2] then coroutine.yield(x[2])
      else
        if cut < 0 then coroutine.yield(("\0"):rep(-cut * w.block)) end
        local skip = math.max(0, cut) * w.block
        for s in W.pieces(w.path, w.at + skip, w.size - skip) do coroutine.yield(s) end
      end
      coroutine.yield(x[3])
    end
  end)
  return function()
    local ok, s = coroutine.resume(job)
    if not ok then error(s, 0) end
    return s
  end, nil, nil, setmetatable({}, { __close = function() coroutine.close(job) end })
end

return W
