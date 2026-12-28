-- @noindex
-- Reads and shortens WAV files, so an instrument can start where its sound starts.
local W = {}

local SILENCE = 10 ^ (-96 / 20)

-- Returns { rate, channels, bits, float, block, frames, chunks = { {id, body} }, data = index of the audio chunk }
function W.parse(s)
  local id = s:sub(1, 4)
  if (id ~= "RIFF" and id ~= "RF64") or s:sub(9, 12) ~= "WAVE" then return nil end
  local w, i, big = { chunks = {}, id = id }, 13, nil
  while i + 7 <= #s do
    local ck, n = s:sub(i, i + 3), string.unpack("<I4", s, i + 4)
    if ck == "ds64" then big = string.unpack("<I8", s, i + 16) end
    if ck == "data" and n == 0xFFFFFFFF then n = big or #s - i - 7 end
    n = math.min(n, #s - i - 7)
    w.chunks[#w.chunks + 1] = { ck, s:sub(i + 8, i + 7 + n) }
    if ck == "fmt " then
      local tag, ch, rate, _, block, bits = string.unpack("<I2I2I4I4I2I2", s, i + 8)
      if tag == 0xFFFE and n >= 26 then tag = string.unpack("<I2", s, i + 32) end
      w.channels, w.rate, w.block, w.bits, w.float = ch, rate, block, bits, tag == 3
      if tag ~= 1 and tag ~= 3 then return nil end
    elseif ck == "data" then w.data = #w.chunks end
    i = i + 8 + n + n % 2
  end
  if not (w.rate and w.data and w.block > 0) then return nil end
  w.frames = #w.chunks[w.data][2] // w.block
  return w
end

-- First frame that can be heard. 0 when unsure, which only means nothing is cut.
function W.first_sound(w)
  local d, bytes = w.chunks[w.data][2], w.bits // 8
  if bytes < 2 then return 0 end
  local i = d:find("[^\0]")
  if not i then return w.frames end
  local fmt, full
  if w.float then fmt, full = bytes == 8 and "<d" or "<f", 1 else fmt, full = "<i" .. bytes, 2 ^ (w.bits - 1) end
  local limit = SILENCE * full
  for p = (i - 1) // w.block * w.block + 1, w.frames * w.block, w.block do
    for c = 0, w.channels - 1 do
      local v = string.unpack(fmt, d, p + c * bytes)
      if v > limit or v < -limit then return (p - 1) // w.block end
    end
  end
  return w.frames
end

-- Removes frames from the start, or adds silence there when the number is negative. Loop points and cues move along.
function W.shift(w, cut)
  local out = {}
  for i, ck in ipairs(w.chunks) do
    local id, body = ck[1], ck[2]
    if i == w.data then
      body = cut >= 0 and body:sub(cut * w.block + 1) or ("\0"):rep(-cut * w.block) .. body
    elseif id == "cue " and #body >= 4 then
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
      out[#out + 1] = id .. string.pack("<I4", #body) .. body .. (#body % 2 == 1 and "\0" or "")
    end
  end
  local all = table.concat(out)
  return "RIFF" .. string.pack("<I4", #all + 4) .. "WAVE" .. all
end

return W
