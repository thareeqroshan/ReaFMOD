-- @noindex
-- Small JSON reader and writer. Output is plain ASCII, so it survives being cut into pieces.
local J = {}

local esc = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function unicode(s)
  if not utf8.len(s) then return (s:gsub("[\128-\255]", "?")) end
  return (s:gsub(utf8.charpattern, function(ch)
    if #ch == 1 then return nil end
    local n = utf8.codepoint(ch)
    if n < 0x10000 then return ("\\u%04x"):format(n) end
    n = n - 0x10000
    return ("\\u%04x\\u%04x"):format(0xD800 + (n >> 10), 0xDC00 + (n & 0x3FF))
  end))
end

function J.quote(s)
  if not s:find('[%c"\\\127-\255]') then return '"' .. s .. '"' end
  s = s:gsub('[%c"\\\127]', function(c) return esc[c] or ("\\u%04x"):format(c:byte()) end)
  if s:find("[\128-\255]") then s = unicode(s) end
  return '"' .. s .. '"'
end

J.empty_array = setmetatable({}, { __name = "array" })

function J.encode(v)
  local t = type(v)
  if t == "string" then return J.quote(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    return math.type(v) == "integer" and tostring(v) or ("%.14g"):format(v)
  end
  if t == "boolean" then return tostring(v) end
  if t ~= "table" then return "null" end
  local out = {}
  if v == J.empty_array or #v > 0 then
    for i = 1, #v do out[i] = J.encode(v[i]) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  for k, x in pairs(v) do out[#out + 1] = J.quote(tostring(k)) .. ":" .. J.encode(x) end
  table.sort(out)
  return "{" .. table.concat(out, ",") .. "}"
end

local unesc = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

function J.decode(s)
  local i = 1
  local value
  local function skip() i = s:find("[^ \t\r\n]", i) or #s + 1 end
  local function fail() error("bad JSON at " .. i, 0) end
  local function str()
    local out, from = {}, i + 1
    while true do
      local a = s:find('["\\]', from)
      if not a then fail() end
      out[#out + 1] = s:sub(from, a - 1)
      if s:sub(a, a) == '"' then i = a + 1 return table.concat(out) end
      local c = s:sub(a + 1, a + 1)
      if c == "u" then
        local n = tonumber(s:sub(a + 2, a + 5), 16) or 63
        from = a + 6
        if n >= 0xD800 and n < 0xDC00 and s:sub(from, from + 1) == "\\u" then
          n = 0x10000 + ((n - 0xD800) << 10) + ((tonumber(s:sub(from + 2, from + 5), 16) or 0xDC00) - 0xDC00)
          from = from + 6
        end
        out[#out + 1] = utf8.char(n)
      else out[#out + 1] = unesc[c] or c from = a + 2 end
    end
  end
  function value()
    skip()
    local c = s:sub(i, i)
    if c == '"' then return str() end
    if c == "{" then
      local t = {} i = i + 1 skip()
      if s:sub(i, i) == "}" then i = i + 1 return t end
      while true do
        skip() local k = str() skip()
        if s:sub(i, i) ~= ":" then fail() end
        i = i + 1 t[k] = value() skip()
        c = s:sub(i, i) i = i + 1
        if c == "}" then return t elseif c ~= "," then fail() end
      end
    end
    if c == "[" then
      local t = {} i = i + 1 skip()
      if s:sub(i, i) == "]" then i = i + 1 return t end
      while true do
        t[#t + 1] = value() skip()
        c = s:sub(i, i) i = i + 1
        if c == "]" then return t elseif c ~= "," then fail() end
      end
    end
    for word, v in pairs { ["true"] = true, ["false"] = false } do
      if s:sub(i, i + #word - 1) == word then i = i + #word return v end
    end
    if s:sub(i, i + 3) == "null" then i = i + 4 return nil end
    local a, b = s:find("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
    if not a then fail() end
    i = b + 1
    return tonumber(s:sub(a, b))
  end
  return value()
end

return J
