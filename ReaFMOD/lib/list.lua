-- @noindex
-- What the list under a box offers: things that are in FMOD, wildcards with what they give, and the typed text as a new name.
-- The folder in front of a name has its own list, with folders only. No window in here, only the choice of what to show.
local plan, words = require "plan", require "words"
local tidy, leaf, dir, join = words.tidy, words.leaf, words.dir, words.join
local L = {}

local function has(s, part) return s:lower():find(part:lower(), 1, true) ~= nil end
local function wild(s) return s:find("$", 1, true) ~= nil end
function L.some(list) return table.concat(list, ", ", 1, math.min(3, #list)) .. (#list > 3 and ", …" or "") end

-- What a text with wildcards gives, for every file or marker, each result once
function L.results(text, env)
  local out, seen = {}, {}
  local function add(s) if s ~= "" and not s:find("%$%a") and not seen[s] then seen[s] = true out[#out + 1] = s end end
  if env.markers then
    for _, m in ipairs(env.markers) do if (m.region == true) == plan.of_regions(text) then add(plan.for_marker(m, env.wild)(text)) end end
    return out
  end
  for _, f in ipairs(env.files or {}) do
    add((text:gsub("%$%a+", function(x) for i = #x, 2, -1 do local s = f.w[x:sub(1, i):lower()] if s then return s .. x:sub(i + 1) end end end)))
  end
  return out
end

-- The thing in FMOD with this name. folder: the one somebody chose, or nothing. Then it can be in any folder, but the one of the event comes first
local function known(name, folder, env)
  local other
  name = name:lower()
  for _, x in ipairs(env.names or {}) do if not x.folder and leaf(x.n):lower() == name then
    if dir(x.n):lower() == (folder or env.home):lower() then return x end
    other = other or x
  end end
  return not folder and other or nil
end
-- The folder that somebody chose. In front of a bus or a bank "" is only where it starts, and many events have the same name, so each is only in its own
local function chosen(row, folder) return (folder ~= "" or row.t == "Event" or words.rows[row.t].names == "parameter") and folder or nil end

-- What the row says when somebody is done with its name: what is in FMOD is used where it is, and something new stays in the folder of the box.
-- A parameter without a folder needs none for that
function L.done(row, env)
  local folder, text = words.split(row)
  local name, rest = text, ""
  if row.t == "condition" then name, rest = text:match("^(.-)(%s*=.*)$") name, rest = name or text, rest or "" end
  if not env.home or env.parameter or not name:find("%S") then return row.v end
  for _, n in ipairs(wild(name) and L.results(name, env) or { name }) do
    local x = known(n, chosen(row, folder), env)
    if x then return join(row, folder and dir(x.n), (wild(name) and name or leaf(x.n)) .. rest) end
  end
  return join(row, folder, text)
end

-- The wildcards that can go on where a text ends. use(w): can this box use it? special: { { wildcard, what it means } }
-- Returns the items, the wildcard that is only half typed, and if it is one as it is
local function wildcards(t, env, use, item)
  local partial, exact, out = t:match("%$%a*$"), false, {}
  local before = partial and t:sub(1, #t - #partial) or t
  for _, x in ipairs(env.special or {}) do
    if before == "" and (not partial or x[1]:sub(1, #partial) == partial:lower()) then if x[1] == partial then exact = true else out[#out + 1] = item(x[1], x[2]) end end
  end
  for _, w in ipairs(env.wild or {}) do
    if partial and w == partial:lower() then exact = true
    elseif (not partial or w:sub(1, #partial) == partial:lower()) and use(w, before) then out[#out + 1] = item(before .. w, L.some(L.results(before .. w, env))) end
  end
  return out, partial, exact
end

-- row, and q: what is typed in the box, without the folder. Nothing typed yet: q is nil.
-- env: wild = wildcards that work here, special = { { wildcard, what it means } }, files or markers = what they are filled in with,
--   names = what FMOD has: { { n = name, l = labels, now = selected in FMOD, folder } }, title = heading over them. A name that is not there can be made
--   home = these names are in folders, and this is the one of the event. A folder ends with "/": "Vehicles/"
--   parameter = the text of the sheet this box needs a value for, number = the box takes a number, gives, why = what the row gives now, or why it cannot,
--   single = lists of files, when each of them has to give the same one thing
-- Returns sections: { title, items, rest, can = the typed text is finished without these } or { title, gives } or { says }. An item is { label, text = what the row says then, hint, at = a folder that
--   ends the hint, new, folder, deep = how many folders it is in, open = false or true for a folder with others in it, path = its key in env.open,
--   on = it is what the row says, more = the text goes on }
function L.list(row, q, env)
  local out, cond, choices = {}, row.t == "condition", words.rows[row.t].choices
  if choices then
    for _, x in ipairs(choices) do if not q or x:lower():find(q:lower(), 1, true) == 1 then out[#out + 1] = { label = x, text = x, hint = "" } end end
    return { { items = out } }
  end
  local folder, text = words.split(row)
  local at = folder or env.home -- where something new goes
  local pre, t, parameter = "", q or "", env.parameter
  if cond then
    local a, b = (q or text):match("^(.-=%s*)(.*)$")
    if a then
      pre, t, parameter = a:match("%s$") and a or a .. " ", q and b or "", a:match("^%s*(.-)%s*=")
      if folder then parameter = folder .. "/" .. parameter end
    end
  end
  local function put(title, items, rest) if #items > 0 then out[#out + 1] = { title = title, items = items, rest = rest } end end

  -- "Step-" can go on with a wildcard, "Step" is still being typed. Behind "Surface " comes the =
  local open_end = t == "" or t:find("%$%a*$") or t:find("[^%w]$") and not env.number and not (cond and not parameter and t:find("%s$"))
  local function use(w, before)
    if not open_end then return false end
    if #L.results(w, env) == 0 then return t:find("%$%a*$") ~= nil and not env.number end
    if env.number then for _, s in ipairs(L.results(before .. w, env)) do if not s:find("^%s*[-+]?[%d.,]+%s*$") then return false end end end
    for _, files in ipairs(env.single or {}) do if #L.results(w, { files = files }) > 1 then return false end end
    return true
  end
  local longer, partial, exact = wildcards(t, env, use, function(s, hint) return { label = s, text = join(row, folder, pre .. s), hint = hint } end)
  local function from_reaper() -- "$tr" needs one of these, and Enter takes the first. "$track" is finished: it can go on, but Enter keeps it
    put("From REAPER", longer)
    if #longer > 0 then out[#out].can = t ~= "" and (not partial or exact) end
  end
  if not q and (env.why or wild(text) and env.gives and #env.gives > 0) then -- opened again: first what is in the box
    if env.why then out[1] = { says = env.why } else
      local n = #env.gives
      out[1] = { title = env.number and "Value" or "Gives", gives = n > 5 and table.move(env.gives, 1, 4, 1, {}) or env.gives, rest = n > 5 and ("%d more"):format(n - 4) or nil }
    end
  end
  if wild(t) then
    if not partial or exact or #longer == 0 then
      if env.why then out[1] = { says = env.why } elseif env.gives and #env.gives > 0 then out[1] = { title = env.number and "Value" or "Gives", gives = env.gives } end
    end
    from_reaper()
    return out
  end

  local typed, paths, names, title = t:find("%S") ~= nil, at and not parameter, env.names or {}, env.title
  local more = cond and not parameter -- after the parameter comes its value
  if parameter then
    local into, name = words.split { t = "sheet", v = parameter }
    local p = known(name, into, env)
    names, title = {}, "Labels of " .. name
    for i, l in ipairs(p and p.l or {}) do names[i] = { n = l } end
  end
  local one = nil
  if paths then one = known(typed and t or (text:match("^(.-)%s*=") or text), chosen(row, folder), env)
  else for _, x in ipairs(names) do if x.n:lower() == t:lower() then one = x end end end

  local best, near, others = {}, {}, {} -- first what is typed, then what is selected in FMOD, and what is in the same folder
  for _, x in ipairs(names) do if not x.folder and (not typed or has(paths and leaf(x.n) or x.n, t)) then
    local list = (typed and x == one or x.now) and best or paths and dir(x.n) == at and near or others
    table.insert(list, typed and x == one and 1 or #list + 1, x)
  end end
  local found, limit = table.move(others, 1, #others, #best + #near + 1, table.move(near, 1, #near, #best + 1, best)), typed and 30 or 8
  local rest = #found - limit
  for i = #found, limit + 1, -1 do found[i] = nil end
  for i, x in ipairs(found) do
    if paths then
      local d, name = dir(x.n), leaf(x.n)
      found[i] = { label = name, text = join(row, d, name .. (more and " = " or "")), hint = x.now and "selected in FMOD" or d ~= "" and "in " or "", at = not x.now and d ~= "" and d or nil, on = not typed and x == one or nil, more = more }
    else found[i] = { label = x.n, text = join(row, folder, pre .. x.n), hint = "" } end
  end
  if typed and not one and env.names and not (parameter and tonumber(t)) then -- what is typed comes first: Enter takes it as it is
    put(nil, { { label = t, text = join(row, folder, pre .. t .. (more and " = " or "")), hint = "New", new = true, more = more } })
  end
  if parameter and not typed then from_reaper() longer = {} end
  put(title, found, rest > 0 and ("%d more. Type to find them."):format(rest) or nil)
  from_reaper()
  return out
end

-- The list under the folder of a box, for the same env. Buses are in buses, everything else is in folders. It is a tree, and typing searches all of it.
-- env.open = { [path] = true or false }, what somebody opened or closed. Before that, the way to the folder of the row and to the one selected in FMOD is open.
function L.folders(row, q, env)
  local out, folder, text = {}, words.split(row)
  local bus, follows = row.t == "output", words.rows[row.t].names == "parameter" and env.home ~= ""
  local more = not text:find("[^%s=]") -- the name comes next
  local function item(label, path, hint, at) return { label = label, text = join(row, path, text), hint = hint or "", at = at, folder = true, more = more } end
  local function put(title, items, rest) if #items > 0 then out[#out + 1] = { title = title, items = items, rest = rest } end end
  local t = q and tidy(q):gsub("/$", "") or ""

  if wild(t) then
    local longer, partial, exact = wildcards(t, env, function() return true end, function(s, hint) return item(s, s, hint) end)
    if env.why and #longer == 0 then return { { says = env.why } } end
    if not partial or exact then put(nil, { item(t, t, L.some(L.results(t, env))) }) end
    put("From REAPER", longer)
    return out
  end
  local all = {}
  for _, x in ipairs(env.names or {}) do if x.folder or bus and x.n ~= words.master then
    local n = x.n:gsub("/$", "")
    local o = item(leaf(n), n, x.now and "selected in FMOD" or "")
    all[#all + 1] = { n = n, o = o }
    o.deep = select(2, n:gsub("/", ""))
  end end

  if t == "" then
    local x = follows and known(text:match("^(.-)%s*=") or text, nil, env)
    local used = x and dir(x.n):lower() ~= env.home:lower() and dir(x.n) or nil -- the parameter is in FMOD, and not where its event is
    local here, now, shut, items = (folder or used or env.home):lower() .. "/", "", nil, {}
    local same = follows and here == env.home:lower() .. "/" or nil
    if follows then items[1] = item("Same as the event", used and env.home or nil, env.home) items[1].on = same end
    items[#items + 1] = item(bus and words.master or words.none, "")
    items[#items].on = here == "/" or nil
    for _, x in ipairs(all) do if x.o.hint ~= "" then now = x.n:lower() end end
    for i, x in ipairs(all) do -- each one is followed by what is in it
      local path, after = x.n:lower() .. "/", all[i + 1]
      if not shut or path:sub(1, #shut) ~= shut then
        shut = nil
        if after and after.n:lower():sub(1, #path) == path then
          x.o.path, x.o.open = path, (env.open or {})[path]
          if x.o.open == nil then x.o.open = here:sub(1, #path) == path or now:sub(1, #path) == path end
          if not x.o.open then shut = path end
        end
        x.o.on = not same and path == here or nil
        if not follows or x.n ~= env.home or x.o.path then items[#items + 1] = x.o end -- not twice
      end
    end
    put(nil, items, bus and "Type to search, or for a new bus" or "Type to search, or for a new folder")
    return out
  end
  local found, one = {}, nil
  for _, x in ipairs(all) do
    local d = dir(x.n)
    x.o.deep, x.o.hint, x.o.at = nil, x.o.hint ~= "" and x.o.hint or d ~= "" and "in " or "", x.o.hint == "" and d ~= "" and d or nil
    if x.n:lower() == t:lower() then one = x.o table.insert(found, 1, x.o) elseif has(t:find("/") and x.n or leaf(x.n), t) then found[#found + 1] = x.o end
  end
  for i = #found, 31, -1 do found[i] = nil end
  if not one then
    local o = item(leaf(t), t, dir(t) ~= "" and "New in " or "New", dir(t) ~= "" and dir(t) or nil)
    o.new = true
    put(nil, { o })
  end
  put("In FMOD", found)
  return out
end

return L
