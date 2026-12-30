-- @noindex
-- Puts together the text for a report on GitHub. Nothing is sent from here: GitHub opens in the browser with the text in it.
local r = reaper
local C, words = require "core", require "words"
local R = {}

local ISSUES = "https://github.com/thareeqroshan/ReaFMOD/issues/new"
local MOST = 4400 -- characters in the address. With more, GitHub forgets the text of somebody who has to log in first

local function read_version()
  local f = io.open(debug.getinfo(1, "S").source:match("@(.*[\\/])") .. "../ReaFMOD.lua", "rb")
  local s = f and f:read("a") or ""
  if f then f:close() end
  return s:match("@version (%S+)") or "?"
end
R.version = read_version()

-- The name of the person is in the path of their home folder
local function without_home(s)
  local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
  if home == "" then return s end
  for _, path in ipairs { home, (home:gsub("\\", "/")) } do
    local from, a, b = 1, s:lower():find(path:lower(), 1, true)
    while a do s, from = s:sub(1, a - 1) .. "~" .. s:sub(b + 1), a + 1 a, b = s:lower():find(path:lower(), from, true) end
  end
  return s
end

local function rows()
  local out = {}
  local function go(list, deep)
    for _, row in ipairs(list) do
      local name = ("  "):rep(deep) .. words.rows[row.t].n
      out[#out + 1] = row.v == "" and name or ("%-26s  %s"):format(name, row.v)
      go(row.rows, deep + 1)
    end
  end
  go(C.rows, 0)
  return out
end

local function files()
  local out, all = {}, C.session and C.session.files or {}
  for i = 1, math.min(20, #all) do out[i] = all[i].file end
  if #all > 20 then out[21] = ("and %d more"):format(#all - 20) end
  return out
end

-- What somebody can attach, in the order of the text. lines: a list of texts
R.parts = {
  { n = "Versions", says = "ReaFMOD, REAPER, ReaImGui, FMOD Studio and operating system", lines = function()
    return { "ReaFMOD " .. R.version, "REAPER " .. r.GetAppVersion(), "ReaImGui " .. select(3, r.ImGui_GetVersion()), "FMOD Studio " .. (C.fmod and C.fmod.version or "(not connected)"), r.GetOS() }
  end },
  { n = "Rows", says = "Your rows, including names", lines = rows },
  { n = "Render settings", says = "Source, file name and number of files", lines = function()
    local s = C.session
    return { s and s.source or "", s and s.pattern or "", words.count(#(s and s.files or {}), "file") }
  end },
  { n = "File names", says = "The first 20 files to render", lines = files },
  { n = "Log", says = "Activity and messages since you opened ReaFMOD", lines = function() return C.log end },
}

local function encode(s) return (s:gsub("[^%w%-_%.~ /:$,=@!*()]", function(c) return ("%%%02X"):format(c:byte()) end):gsub(" ", "+")) end
local function address(title, body) return ("%s?title=%s&body=%s"):format(ISSUES, encode(title), encode(body)) end

-- on: { [name of a part] = true }. Returns the text of the parts, the address with everything, and how many characters are too many.
-- The oldest lines of the log are left out when it is too long, and the text says so. Nothing else is cut
function R.make(title, what, on)
  local function attached(skip)
    local out = {}
    for _, p in ipairs(R.parts) do if on[p.n] then
      local lines = p.lines()
      if p.n == "Log" and skip > 0 then lines = { ("(%d earlier lines omitted)"):format(skip), table.unpack(lines, skip + 1) } end
      if #lines > 0 then out[#out + 1] = ("**%s**\n```text\n%s\n```"):format(p.n, table.concat(lines, "\n")) end
    end end
    return without_home(table.concat(out, "\n\n"))
  end
  local function whole(s) return address(title, what .. (what ~= "" and s ~= "" and "\n\n" or "") .. s) end
  local low, high = 0, on.Log and #C.log or 0
  while low < high do
    local half = (low + high) // 2
    if #whole(attached(half)) > MOST then low = half + 1 else high = half end
  end
  local text = attached(low)
  local url = whole(text)
  return text, url, math.max(0, #url - MOST)
end

return R
