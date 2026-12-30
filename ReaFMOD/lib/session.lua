-- @noindex
-- Reads what REAPER is about to render. REAPER's render settings decide which files exist,
-- and REAPER itself fills in every wildcard, so names always match what it would write.
local r = reaper
local S = {}

S.audio = { wav = true, aif = true, aiff = true, flac = true, ogg = true, mp3 = true, mp2 = true }
S.sources = {
  [0] = "Master mix", [1] = "Master mix + stems", [2] = "Stems (selected tracks)", [3] = "Stems (selected tracks)",
  [8] = "Region render matrix", [32] = "Selected media items", [64] = "Selected media items via master", [128] = "Selected tracks via master",
}

local function str(k, v) local _, s = r.GetSetProjectInfo_String(0, k, v or "", v ~= nil) return s end
local function num(k, v) return r.GetSetProjectInfo(0, k, v or 0, v ~= nil) end
S.str, S.num = str, num

-- All of REAPER's render settings but the folder, because the files go into FMOD. new: settings to change first
local numbers = { "RENDER_SETTINGS", "RENDER_BOUNDSFLAG", "RENDER_STARTPOS", "RENDER_ENDPOS", "RENDER_CHANNELS", "RENDER_SRATE", "RENDER_TAILFLAG", "RENDER_TAILMS", "RENDER_ADDTOPROJ", "RENDER_DITHER",
  "RENDER_NORMALIZE", "RENDER_NORMALIZE_TARGET", "RENDER_BRICKWALL", "RENDER_FADEIN", "RENDER_FADEOUT", "RENDER_FADEINSHAPE", "RENDER_FADEOUTSHAPE", "RENDER_PADSTART", "RENDER_PADEND", "RENDER_TRIMSTART", "RENDER_TRIMEND", "RENDER_DELAY" }
local texts = { "RENDER_PATTERN", "RENDER_FORMAT", "RENDER_FORMAT2" }
function S.settings(new)
  local out = {}
  for _, k in ipairs(numbers) do out[k] = num(k, new and new[k]) end
  for _, k in ipairs(texts) do out[k] = str(k, new and new[k]) end
  if new then return S.settings() end
  if num("PROJECT_SRATE_USE") == 1 and out.RENDER_SRATE == num("PROJECT_SRATE") then out.RENDER_SRATE = 0 end -- the project's own: REAPER writes it as 0 after a render
  if out.RENDER_BOUNDSFLAG ~= 0 then out.RENDER_STARTPOS, out.RENDER_ENDPOS = nil, nil end -- they only count for a custom time range
  return out
end

function S.staging() return r.GetResourcePath():gsub("\\", "/") .. "/ReaFMOD render" end

-- Every path in RENDER_TARGETS starts with the folder. Names may contain ";", so cut at the folder and not at ";".
local function targets(folder)
  local t, out, from = str("RENDER_TARGETS"):gsub("\\", "/"), {}, 1
  if t == "" then return out end
  local head = folder .. "/"
  while true do
    local a, b = t:find(head, from, true)
    if not a then break end
    local n = t:find(";" .. head, b, true)
    out[#out + 1] = t:sub(b + 1, n and n - 1 or #t)
    if not n then break end
    from = n
  end
  return out
end

-- Text that changes when anything that decides the files changes. Reading it does not touch the project.
-- files: its second value, when they cannot have changed since then. With many files REAPER needs a moment to list them
function S.fingerprint(files)
  files = files or str("RENDER_TARGETS")
  return table.concat({ files, str("RENDER_PATTERN"), num("RENDER_SETTINGS"), num("RENDER_BOUNDSFLAG"), num("RENDER_NORMALIZE"), r.GetProjectStateChangeCount(0) }, "|"), files
end

-- "1-02.500" as REAPER writes $start in a file name, in seconds
local function seconds(s)
  local sign = s:sub(1, 1) == "-" and -1 or 1
  local total = 0
  for part in s:gsub("^-", ""):gmatch("[%d.]+") do total = total * 60 + (tonumber(part) or 0) end
  return total * sign
end

local function nearest(list, t, field)
  local best, d
  for _, x in ipairs(list) do local e = math.abs(x[field] - t) if not d or e < d then best, d = x, e end end
  if best and d < 0.002 then return best end
end

function S.markers()
  local out, i = {}, 0
  while true do
    local ok, is_region, pos, fin, name, number = r.EnumProjectMarkers3(0, i)
    if ok == 0 then break end
    local _, guid = r.GetSetProjectInfo_String(0, "MARKER_GUID:" .. i, "", false)
    out[#out + 1] = { region = is_region, start = pos, stop = is_region and fin or pos, name = name, number = number, guid = guid ~= "" and guid or tostring(number) }
    i = i + 1
  end
  return out
end

-- REAPER's tempo map, or just the project tempo when there are no tempo markers
function S.tempos()
  local out, num, den = {}, 4, 4
  for i = 0, r.CountTempoTimeSigMarkers(0) - 1 do
    local ok, pos, _, _, bpm, n, d = r.GetTempoTimeSigMarker(0, i)
    if ok then
      if n > 0 then num, den = n, d end
      out[#out + 1] = { tempo = bpm, start = pos, stop = pos, num = num, den = den, guid = "tempo" .. i }
    end
  end
  if #out == 0 then
    local n, d, bpm = r.TimeMap_GetTimeSigAtTime(0, 0)
    out[1] = { tempo = bpm, start = 0, stop = 0, num = n, den = d, guid = "tempo0" }
  end
  return out
end

-- texts: every box that contains a wildcard. Each file gets w[text] = what REAPER makes of it.
function S.read(texts)
  local settings, pattern, folder = math.floor(num("RENDER_SETTINGS")), str("RENDER_PATTERN"), str("RENDER_FILE")
  local base = S.staging() .. "/x"
  local s = { pattern = pattern, source = S.sources[settings & 0xEB] or "Custom", files = {}, markers = S.markers(), tempos = S.tempos(), trims_start = math.floor(num("RENDER_NORMALIZE")) & 16384 ~= 0 }
  local own = pattern ~= "" and pattern or "$project"
  local lists = {}
  r.PreventUIRefresh(1)
  local ok, err = pcall(function()
    str("RENDER_FILE", base)
    str("RENDER_PATTERN", own)
    lists.file = targets(base)
    -- All of them in one question, because REAPER needs a moment for each. "=" marks the ends, so spaces and empty names survive.
    -- REAPER cuts a path after 2,000 characters. Then something is missing, and the list goes in two halves
    local function resolve(all)
      str("RENDER_PATTERN", "=" .. table.concat(all, "=/@@/=") .. "=/@@/" .. own)
      local found, half = {}, #all // 2
      for i, x in ipairs(targets(base)) do
        found[i] = {}
        for v in x:gmatch("=(.-)=/@@/") do table.insert(found[i], (v:gsub("//+", "/"))) end
        if #found[i] < #all and half > 0 then resolve { table.unpack(all, 1, half) } resolve { table.unpack(all, half + 1) } return end
      end
      for k, text in ipairs(all) do lists[text] = {} for i, x in ipairs(found) do lists[text][i] = x[k] end end
    end
    resolve { "$start", "$length", "$tracknumber", "$regionnumber", table.unpack(texts or {}) }
  end)
  str("RENDER_PATTERN", pattern)
  str("RENDER_FILE", folder)
  r.PreventUIRefresh(-1)
  if not ok then error(err, 0) end

  local regions, items, starts = {}, {}, {}
  for _, m in ipairs(s.markers) do if m.region then regions[#regions + 1] = m end end
  local by_items = settings & 96 ~= 0
  if by_items then
    for i = 0, r.CountSelectedMediaItems(0) - 1 do
      local it = r.GetSelectedMediaItem(0, i)
      items[#items + 1] = { start = r.GetMediaItemInfo_Value(it, "D_POSITION"), track = math.floor(r.GetMediaTrackInfo_Value(r.GetMediaItemTrack(it), "IP_TRACKNUMBER")), guid = r.BR_GetMediaItemGUID and r.BR_GetMediaItemGUID(it) or select(2, r.GetSetMediaItemInfo_String(it, "GUID", "", false)) }
    end
  end
  for i, file in ipairs(lists.file) do
    local ext = (file:match("%.(%w+)$") or ""):lower()
    if S.audio[ext] then
      local f = { file = file, wav = ext == "wav", w = {} }
      for _, text in ipairs(texts or {}) do f.w[text] = lists[text][i] or "" end
      local track = tonumber(lists["$tracknumber"][i]) or 0
      local tr = track > 0 and r.GetTrack(0, track - 1)
      f.start = seconds(lists["$start"][i] or "0")
      local region, number = nil, tonumber(lists["$regionnumber"][i])
      if number then for _, m in ipairs(regions) do if m.number == number and m.start <= f.start + 0.002 and m.stop >= f.start - 0.002 then region = m end end end
      local src
      if by_items then
        local mine = {}
        for _, it in ipairs(items) do if it.track == track then mine[#mine + 1] = it end end
        local it = nearest(mine, f.start, "start")
        if it then f.start, src = it.start, it.guid end
      elseif region then
        f.start = region.start
        src = region.guid
      end
      -- which part of the REAPER project this file is, no matter what it is called
      f.src = (src or "") .. (not by_items and tr and r.GetTrackGUID(tr) or "")
      if f.src == "" then f.src = file end
      f.offset = region and f.start - region.start or 0
      -- Good guesses for the preview. Rendering replaces them with what is really in the file.
      f.length = seconds(lists["$length"][i] or "0")
      f.guess = 0
      if region and tr and not by_items then
        if not starts[tr] then
          starts[tr] = {}
          for k = 0, r.CountTrackMediaItems(tr) - 1 do
            local it = r.GetTrackMediaItem(tr, k)
            local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
            starts[tr][k + 1] = { p, p + r.GetMediaItemInfo_Value(it, "D_LENGTH") }
          end
        end
        for _, p in ipairs(starts[tr]) do if p[2] > region.start + 1e-6 and p[1] < region.stop then f.guess = math.max(0, p[1] - region.start) break end end
      end
      f.stop = region and not by_items and region.stop or f.start
      s.files[#s.files + 1] = f
    end
  end
  return s
end

-- The wildcards the lists show. REAPER has more, and they all work.
S.wildcards = { "$track", "$region", "$regionnumber", "$parenttrack", "$tracknumber", "$item", "$itemnumber", "$marker", "$project", "$filenumber" }
-- More of them, only to know that "$aut" is somebody typing $author and no mistake
local more = " $author $title $trackslashes $folders $markernumber $tempo $timesignature $fx $itemnotes $takemarker $timelineorder $timelinetrackorder $filecount $note $natural $velocity $format $samplerate $sampleformat $bitrate $channels $start $startbeats $starttimeline $startframes $end $endbeats $endtimeline $endframes $length $lengthbeats $lengthframes $position $date $datetime $year $year2 $month $monthname $day $dayname $hour $hour12 $ampm $minute $second $user $computer $namecount $peak $crest $lufs"
function S.starts(part) return ((" " .. table.concat(S.wildcards, " ")) .. more):find(" " .. part:lower(), 1, true) ~= nil end

return S
