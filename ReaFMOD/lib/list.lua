-- @noindex
-- What the list under a box offers: things that are in FMOD, wildcards with what they give, and the typed text as a new name.
-- No window in here, only the choice of what to show.
local plan = require "plan"
local L = {}

local function has(s, part) return s:lower():find(part:lower(), 1, true) ~= nil end
function L.some(list) return table.concat(list, ", ", 1, math.min(3, #list)) .. (#list > 3 and ", …" or "") end

-- What a text with wildcards gives, for every file or marker, each result once
function L.results(text, env)
  local out, seen = {}, {}
  local function add(s) if s ~= "" and not s:find("%$%a") and not seen[s] then seen[s] = true out[#out + 1] = s end end
  if env.markers then 
    local regions = text:find("$region", 1, true) ~= nil
    for _, m in ipairs(env.markers) do if (m.region == true) == regions then add(plan.for_marker(m)(text)) end end
    return out
  end
  for _, f in ipairs(env.files or {}) do
    add((text:gsub("%$%a+", function(x) for i = #x, 2, -1 do local s = f.w[x:sub(1, i):lower()] if s then return s .. x:sub(i + 1) end end end)))
  end
  return out
end

-- row, and q: what is typed. Nothing typed yet: q is nil.
-- env: wild = wildcards that work here, special = { { wildcard, what it means } }, files or markers = what they are filled in with,
--   names = what FMOD has: { { n = name, h = hint, l = labels } }, new = a name that is not there can be made,
--   number, yesno = what kind of value the box takes, title = heading over the names, gives, why = what the row gives now, or why it cannot,
--   single = lists of files, when each of them has to give the same one thing
-- Returns sections: { title, items = { { label, text = for the box, hint, new, more = the text goes on } }, rest } or { title, gives } or { says }
function L.list(row, q, env)
  local out, cond, labels = {}, row.t == "ParameterCondition" or row.t == "link:parameter", row.t == "set:enumerationLabels"
  local pre, t, parameter = "", q or "", nil
  if cond then
    local a, b = (q or row.v):match("^(.-=%s*)(.*)$")
    if a then pre, t, parameter = a:match("%s$") and a or a .. " ", q and b or "", a:match("^%s*(.-)%s*=") end
  elseif labels then local a, b = t:match("^(.*,%s*)(.-)$") if a then pre, t = a, b end end
  local function put(title, items, rest) if #items > 0 then out[#out + 1] = { title = title, items = items, rest = rest } end end

  local partial = t:match("%$%a*$")
  local before, exact, longer = partial and t:sub(1, #t - #partial) or t, false, {}
  local function wildcard(w, hint) return { label = before .. w, text = pre .. before .. w, hint = hint or L.some(L.results(before .. w, env)) } end
  for _, x in ipairs(env.special or {}) do
    if before == "" and (not partial or x[1]:sub(1, #partial) == partial:lower()) then if x[1] == partial then exact = true else longer[#longer + 1] = wildcard(x[1], x[2]) end end
  end
  local function fits(w) -- can this box use it?
    if not env.markers and env.files and env.files[1] and env.files[1].w[w] == nil then return true end -- REAPER was not asked yet
    if #L.results(w, env) == 0 then return partial ~= nil and not (env.number or env.yesno) end
    if env.number or env.yesno then for _, s in ipairs(L.results(before .. w, env)) do if not s:find(env.number and "^%s*[-+]?[%d.,]+%s*$" or "^o[nf]f?$") then return false end end end
    for _, files in ipairs(env.single or {}) do if #L.results(w, { files = files }) > 1 then return false end end
    return true
  end
  local open_end = before == "" or partial or before:find("[^%w]$") and not (env.number or env.yesno) -- "Step-" can go on with a wildcard, "Step" is still being typed
  for _, w in ipairs(env.wild or {}) do
    if partial and w == partial:lower() then exact = true
    elseif open_end and (not partial or w:sub(1, #partial) == partial:lower()) and fits(w) then longer[#longer + 1] = wildcard(w) end
  end
  if not q and (env.why or row.v:find("$", 1, true) and env.gives and #env.gives > 0) then -- opened again: first what is in the box
    if env.why then out[1] = { says = env.why } else
      local n = #env.gives
      out[1] = { title = env.number and "Value" or "Gives", gives = n > 5 and table.move(env.gives, 1, 4, 1, {}) or env.gives, rest = n > 5 and ("%d more"):format(n - 4) or nil }
    end
  end
  if t:find("$", 1, true) then
    if not partial or exact or #longer == 0 then
      if env.why then out[1] = { says = env.why } elseif env.gives and #env.gives > 0 then out[1] = { title = env.number and "Value" or "Gives", gives = env.gives } end
    end
    if partial then put("From REAPER", longer) end
    return out
  end

  local names, title = env.names or {}, env.title
  if cond and parameter or labels then
    local p = parameter or env.parameter
    names, title = {}, "Labels of " .. tostring(p) .. " in FMOD"
    for _, x in ipairs(env.names or {}) do if x.n == p then for i, l in ipairs(x.l or {}) do names[i] = { n = l } end end end
  end
  local found, there, limit = {}, false, t == "" and 8 or 30
  for _, x in ipairs(names) do
    there = there or x.n:lower() == t:lower()
    if has(x.n, t) then found[#found + 1] = { label = x.n, text = pre .. (x.text or x.n) .. (cond and not parameter and " = " or ""), hint = x.h or "", more = cond and not parameter } end
  end
  for i = 2, #found do if found[i].label:lower() == t:lower() then table.insert(found, 1, table.remove(found, i)) end end
  local rest = #found - limit
  for i = #found, limit + 1, -1 do found[i] = nil end
  local function in_fmod() put(title, found, rest > 0 and ("%d more. Type to find them."):format(rest) or nil) end
  local function from_reaper() put("From REAPER", longer) end
  if (cond and parameter or labels) and t == "" then
    from_reaper() in_fmod()
    if parameter and row.t == "link:parameter" then put(nil, { { label = "Whole range", text = parameter, hint = "every sound covers all of it" } }) end
    return out
  end
  if env.yesno then for _, x in ipairs { "on", "off" } do if has(x, t) then found[#found + 1] = { label = x, text = x, hint = "" } end end in_fmod() from_reaper() return out end
  in_fmod()
  if t:find("%S") and not there and not env.number then
    if env.new then put(nil, { { label = "New: " .. t, text = pre .. t .. (cond and not parameter and " = " or ""), hint = cond and not parameter and "makes a new parameter" or "", new = true, more = cond and not parameter } })
    elseif env.names and #found == 0 then out[#out + 1] = { says = ('FMOD has nothing called "%s".'):format(t) } end
  end
  from_reaper()
  return out
end

return L
