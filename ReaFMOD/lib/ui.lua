-- @noindex
-- The window. It only shows and edits what core.lua holds.
local r = reaper
package.path = r.ImGui_GetBuiltinPath() .. "/?.lua;" .. package.path
local ImGui = require "imgui" "0.9"
local C, words, session, list_for, plan = require "core", require "words", require "session", require "list", require "plan"
local U = {}

local ctx = ImGui.CreateContext("ReaFMOD")
local font, bold, mono = ImGui.CreateFont("sans-serif", 14), ImGui.CreateFont("sans-serif", 14, ImGui.FontFlags_Bold), ImGui.CreateFont("monospace", 14)
ImGui.Attach(ctx, font) ImGui.Attach(ctx, bold) ImGui.Attach(ctx, mono)
local to_end = ImGui.CreateFunctionFromEEL("CursorPos = strlen(#Buf); SelectionStart = CursorPos; SelectionEnd = CursorPos;") -- the text goes on where it ends
ImGui.Attach(ctx, to_end)

local K = { -- colours, close to FMOD Studio's own
  window = 0x424846FF, bar = 0x2C302FFF, black = 0x000000FF, row = 0x4D4D4DFF, deep = 0x1B1B1BFF, field = 0x262626FF, line = 0x3B3B3BFF, track = 0x5A5A5AFF, lane = 0x444444FF, grid = 0x3A3A3AFF,
  text = 0xFFFFFFFF, dim = 0xC4C7C6FF, yellow = 0xFCD13AFF, blue = 0x7FD8FFFF, green = 0x4DDC6AFF, red = 0xFF8A7AFF, orange = 0xF5AD68FF, grey = 0xA6ACA9FF, marker = 0xE2E2E2FF, loop = 0x38A5E8FF, curve = 0xFF4D5EFF, button = 0x191919FF, edge = 0x8D8D8DFF, hover = 0x3F6FA8FF,
}
local COLOR = { SingleSound = 0x3F8CF0FF, MultiSound = 0x37E3B4FF, SoundScatterer = 0x55E42FFF, ProgrammerSound = 0xEE3CB8FF }

local add, open, focus, dirty_at = nil, {}, nil, nil
local box -- the box somebody types in, with its list: { id, q = what is typed, nil before the first key, at = the line that Enter takes, top, bottom }
local go_on -- the box where the text goes on after a choice

local function dim(color, by) return color & 0xFFFFFF00 | math.floor((color & 0xFF) * by) end
local function shade(color) local function c(s) return math.floor((color >> s & 0xFF) * .34 + 0x2C * .66) << s end return c(24) | c(16) | c(8) | 0xFF end
-- Text in the middle of a line that is h high
local function middle(y, h) return y + (h - ImGui.GetTextLineHeight(ctx)) / 2 end
local count = words.count
-- A line to choose. Its text is drawn separately, with more next to it
local function choice(label, width, h)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0)
  local hit = ImGui.Selectable(ctx, label, false, 0, width, h)
  ImGui.PopStyleColor(ctx)
  return hit
end
local TOP = "Top level" -- of FMOD's Events browser, when the Event Folder is empty
local function edited() dirty_at, C.unsaved = r.time_precise(), true C.status = nil C.changed() end

local TUTORIALS = "https://github.com/thareeqroshan/ReaFMOD/blob/main/docs/README.md"
local function open_page(url)
  if r.CF_ShellExecute then return r.CF_ShellExecute(url) end -- from SWS, when it is there
  local on = r.GetOS()
  local how = on:find("^Win") and 'cmd.exe /C start "" "%s"' or (on:find("OSX") or on:find("macOS")) and '/usr/bin/open "%s"' or '/usr/bin/env xdg-open "%s"'
  r.ExecProcess(how:format(url), -1)
end

-- ---------- icons, drawn after FMOD's ----------

local function icon_kind(t)
  local k = (C.types or {})[t] or {}
  if t == "folder" then return "folder" end
  if t == "Event" or t == "Snapshot" then return "event" end
  if k.track or t:find("Track$") then return "track" end
  if k.inst or t:find("Sound$") or t == "SoundScatterer" then return "inst" end
  if k.logic == "region" or t:find("Region$") then return "loop" end
  if k.logic or t:find("Marker$") or t:find("Point$") then return "marker" end
  if t:find("^Parameter") or t:find("^auto:") or t:find("Modulator$") then return "curve" end
  if t:find("Effect$") then return "fx" end
  return "dial"
end

local function icon(kind, x, y)
  local d, grey, k = ImGui.GetWindowDrawList(ctx), 0x8F8F8FFF, K.black
  local function box(a, b, c, e, col, round) ImGui.DrawList_AddRectFilled(d, x + a, y + b, x + c, y + e, col, round or 0) ImGui.DrawList_AddRect(d, x + a, y + b, x + c, y + e, k, round or 0) end
  local function line(a, b, c, e, col, w) ImGui.DrawList_AddLine(d, x + a, y + b, x + c, y + e, col or k, w or 1.3) end
  if kind == "event" then box(1, 3, 17, 15, grey, 3) ImGui.DrawList_AddTriangleFilled(d, x + 4, y + 6, x + 8, y + 9, x + 4, y + 12, k) line(10, 6.5, 14.5, 6.5) line(10, 9, 14.5, 9) line(10, 11.5, 14.5, 11.5)
  elseif kind == "folder" then ImGui.DrawList_AddRectFilled(d, x + 1, y + 3, x + 8, y + 8, grey, 1.5) box(1, 5, 17, 15, grey, 1.5) line(1.5, 7.5, 16.5, 7.5, 0x5A5A5AFF, 1)
  elseif kind == "track" then box(1, 4, 17, 14, grey, 1.5) line(3, 9, 5, 9) line(5, 9, 6.5, 6) line(6.5, 6, 8.5, 12) line(8.5, 12, 10, 8) line(10, 8, 11, 9) line(11, 9, 15, 9)
  elseif kind == "inst" then box(1, 4, 17, 14, 0x1E6D57FF) ImGui.DrawList_AddRectFilled(d, x + 2, y + 5, x + 16, y + 8.5, COLOR.MultiSound)
  elseif kind == "loop" then box(1, 5, 17, 13, K.loop) ImGui.DrawList_AddTriangleFilled(d, x + 2, y + 5.5, x + 6, y + 9, x + 2, y + 12.5, k) ImGui.DrawList_AddTriangleFilled(d, x + 16, y + 5.5, x + 12, y + 9, x + 16, y + 12.5, k)
  elseif kind == "marker" then line(3.5, 3, 3.5, 16, K.marker, 1.6) ImGui.DrawList_AddRectFilled(d, x + 4, y + 3, x + 15, y + 9, K.marker)
  elseif kind == "curve" then box(1.5, 2, 16.5, 16, grey) ImGui.DrawList_AddBezierCubic(d, x + 3.5, y + 13, x + 9, y + 13, x + 9, y + 5, x + 14.5, y + 5, k, 1.6)
  elseif kind == "fx" then box(1.5, 3, 16.5, 15, grey, 1.5) for i, h in ipairs { 8, 11, 7 } do line(i * 4 + 1, 5.5, i * 4 + 1, 12.5) line(i * 4 - .5, h, i * 4 + 2.5, h, k, 2) end
  else ImGui.DrawList_AddCircle(d, x + 9, y + 9, 6, K.dim, 0, 1.6) line(9, 9, 12, 5, K.dim, 1.6) end
end

local function put_icon(t)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  icon(icon_kind(t), x, y + (ImGui.GetFrameHeight(ctx) - 18) / 2)
  ImGui.Dummy(ctx, 18, ImGui.GetFrameHeight(ctx))
end

local function text(s, color, f)
  if f then ImGui.PushFont(ctx, f) end
  ImGui.TextColored(ctx, color or K.text, s)
  if f then ImGui.PopFont(ctx) end
end

-- Text cut off with "…" so nothing runs over its neighbour. The full text shows when pointing at it.
local function fit(s, width, color, f)
  if f then ImGui.PushFont(ctx, f) end
  local shown = s
  if ImGui.CalcTextSize(ctx, s) > width then
    while #shown > 0 and ImGui.CalcTextSize(ctx, shown .. "…") > width do shown = shown:sub(1, (utf8.offset(shown, -1) or 1) - 1) end
    shown = shown .. "…"
  end
  ImGui.TextColored(ctx, color or K.text, shown)
  if f then ImGui.PopFont(ctx) end
  if shown ~= s and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, s) end
end

local function small(label, tip, color, width)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0) ImGui.PushStyleColor(ctx, ImGui.Col_Text, color or K.text) ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 0, 4)
  local hit = ImGui.Button(ctx, label, width or 24, 0)
  ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx, 2)
  if tip and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, tip) end
  return hit
end

-- ---------- rows ----------

local function row_kind(row)
  if not row then return "" end
  local k = (C.types or {})[row.t] or {}
  return row.t == "Event" and "Event" or k.track and "track" or k.inst and "inst" or k.logic and "logic" or "other"
end
local function is_setting(row) return row.t == "only" or row.t == "crossfade" or row.t:find("^%a+:") ~= nil end

-- An LFO, AHDSR or Random moves one of the settings of the row it sits in
local function movable(parent)
  local out = {}
  if not parent then return out end
  local menu = C.menu(parent.t)
  if not menu then C.ask_menu(parent.t) return out end
  for _, s in ipairs(menu.set or {}) do if s[4] == true then out[#out + 1] = words.setting(s[1]) end end
  local first = { Volume = "1", Pitch = "2" }
  table.sort(out, function(a, b) return (first[a] or a) < (first[b] or b) end)
  return out
end

-- What a box can name: a type in FMOD, or nothing for a number or a filter
local function names_of(row)
  if row.t == "folder" then return "folder" end
  if row.t:find("^Parameter[PC]") or row.t:find("^auto:") or row.t == "set:enumerationLabels" or row.t == "link:parameter" then return "ParameterProxy" end
  if row.to then return row.to end
  if is_setting(row) then return nil end
  local k = (C.types or {})[row.t] or {}
  return k.aims or not k.moves and row.t or nil
end

local function logic_of(row) -- the marker or region row this one is, or sits in
  local function go(rows, over)
    for _, x in ipairs(rows) do
      local at = ((C.types or {})[x.t] or {}).logic and x or over
      if x == row then return at or false end
      local hit = go(x.rows, at) if hit ~= nil then return hit end
    end
  end
  return go(C.rows) or nil
end

-- Somebody is still typing here: "$tr", "Surface =" and an empty box are not finished, so they are no mistake yet
local function unfinished(row)
  if not box or box.id ~= row.id then return false end
  local w = row.v:match("%$%a*$")
  return w ~= nil and session.starts(w) or row.v:find("=%s*$") ~= nil or not row.v:find("%S")
end

-- Everything the list under this box needs to know, see list.lua
local function around(row, parent)
  local k, env = (C.types or {})[row.t] or {}, {}
  env.gives, env.why = C.gives(row), not unfinished(row) and select(2, C.wrong(row)) or nil
  local logic = logic_of(row)
  if logic then
    env.markers = C.session and C.session.markers or {}
    env.wild = logic.t == "TempoMarker" and {} or ((C.types or {})[logic.t] or {}).logic == "region" and { "$region", "$regionnumber" } or { "$marker", "$markernumber", "$region", "$regionnumber" }
    if logic.t == "TempoMarker" then env.special = { { "$tempo", "REAPER's tempo and time signature" } } end
  else
    env.wild, env.files = session.wildcards, {}
    for _, files in ipairs(row.from or { C.session and C.session.files or {} }) do for _, f in ipairs(files) do if #env.files < 200 then env.files[#env.files + 1] = f end end end
  end
  -- What the row above splits by comes first: in a track called $region, a condition most likely wants $region too
  local above = parent and parent.v or ""
  if parent and parent.t == "Event" then for _, x in ipairs(parent.rows) do if row_kind(x) == "track" then above = x.v break end end end
  local first, others = {}, {}
  for _, w in ipairs(env.wild) do local list = above:find(w .. "%f[%A]") and first or others list[#list + 1] = w end
  env.wild = table.move(others, 1, #others, #first + 1, first)
  local key = row.t:match("^set:(.+)$")
  if row.t == "crossfade" then env.wild, env.number = {}, true return env end
  if row.t ~= "link:parameter" and row.t:find("^%a+:") and not row.t:find("^auto:") and key ~= "enumerationLabels" and not logic then env.single = row.from end
  if key and key ~= "enumerationLabels" then
    local kind = "Double"
    for _, s in ipairs(parent and (C.menu(parent.t) or {}).set or {}) do if s[1] == key then kind = s[2] end end
    env.yesno, env.number = kind:find("Bool") ~= nil, kind:find("Double") ~= nil or kind:find("Float") ~= nil or kind:find("Int") ~= nil
    env.title = row.n
    if key == "start" then env.special = { { "$position", "same as in the region" }, { "$start", "same as in the project" } } end
    if key == "length" then env.special = { { "$length", "length of the file" } } end
    return env
  end
  if k.moves then
    env.names, env.title, env.wild = {}, "What it moves", {}
    for i, n in ipairs(movable(parent)) do env.names[i] = { n = n } end
    return env
  end
  local t = names_of(row)
  if not t then return env end
  local event, event_name = C.event_of(row)
  if row.t == "Event" then event = nil end
  C.ask_choices(t, event)
  local got = C.choices(t, event)
  env.new, env.title = got ~= nil and (not k.aims or k.makes == true), words.plural(k.aims and words.type(k.aims) or t == "ParameterProxy" and "Parameter" or row.n or row.t) .. " in " .. (event_name and not (k.root or k.aims or row.to or t == "ParameterProxy") and event_name:match("[^/]*$") or "FMOD")
  if row.t:find("^link:") and row.t ~= "link:parameter" then for _, l in ipairs(parent and (C.menu(parent.t) or {}).links or {}) do if "link:" .. l[1] == row.t and l[3] == false then env.new = false end end end
  if t == "folder" then
    env.title, env.names = "Folders in FMOD", {}
    for _, n in ipairs(got and got.all or {}) do table.insert(env.names, got.selected == n and 1 or #env.names + 1, { n = n, h = got.selected == n and "selected in FMOD" or "" }) end
    if #env.names > 0 then env.names[#env.names + 1] = { n = TOP, text = "" } end
  elseif got then
    env.names, env.parameter = {}, parent and parent.v
    local folder = row.t == "Event" and C.folder.v:gsub("^%s*event:/", ""):gsub("[/%s]+$", "") or ""
    for i, x in ipairs(got) do
      local n = { n = x.n, h = x.near == 2 and "selected in FMOD" or x.h, l = x.l }
      if folder ~= "" then -- an event in the Event Folder has a short name, any other one its whole path
        if x.n:sub(1, #folder + 1):lower() == folder:lower() .. "/" then n.n = x.n:sub(#folder + 2) else n.text = "event:/" .. x.n end
      end
      env.names[i] = n
    end
  end
  return env
end

local function show(row, q) box = { id = row.id, q = q, at = 0 } add = nil end
U.show = show
function U.close() box, go_on, focus = nil, nil, nil end
function U.focus(row) focus = row.id end
function U.listed() -- what the open list says, for the tests
  local out = {}
  for _, s in ipairs(box and box.shown or {}) do
    if s.says then out[#out + 1] = { "!", s.says } end
    if s.title then out[#out + 1] = { "#", s.title } end
    for _, g in ipairs(s.gives or {}) do out[#out + 1] = { "=", g.n, g.s } end
    for _, x in ipairs(s.items or {}) do out[#out + 1] = { ">", x.label, x.hint } end
  end
  return out
end

-- The list under the box. Enter takes the marked line, the arrow keys move the mark.
local function suggestions(row, parent, x0, name_w, enter)
  local sections, items, lines, h = list_for.list(row, box.q, around(row, parent)), {}, 0, 23
  local inner = ImGui.GetContentRegionAvail(ctx) - name_w - 40
  box.shown = sections
  for _, s in ipairs(sections) do
    if s.says then s.high = math.ceil(select(2, ImGui.CalcTextSize(ctx, s.says, nil, nil, false, inner)) / 18) end
    lines = lines + (s.title and 1 or 0) + (s.high or 0) + (s.rest and 1 or 0) + #(s.gives or {}) + #(s.items or {})
    for _, x in ipairs(s.items or {}) do items[#items + 1] = x end
  end
  if box.at == 0 and box.q and box.q ~= "" and sections[1] and sections[1].items then box.at = 1 end -- something was typed: the first line is the one
  if ImGui.IsKeyPressed(ctx, ImGui.Key_DownArrow) then box.at = math.min(#items, box.at + 1) box.moved = true end
  if ImGui.IsKeyPressed(ctx, ImGui.Key_UpArrow) then box.at = math.max(0, box.at - 1) box.moved = true end
  local pick = enter and items[box.at] or nil
  if lines == 0 then if enter then box = nil end return end
  ImGui.SetCursorPosX(ctx, x0 + name_w)
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, K.deep) ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 0, 0)
  local _, top = ImGui.GetCursorScreenPos(ctx)
  if ImGui.BeginChild(ctx, "list", -4, math.min(12.5, lines) * h + 10) then
    ImGui.SetCursorPosY(ctx, 5)
    local width, d, n = ImGui.GetContentRegionAvail(ctx), ImGui.GetWindowDrawList(ctx), 0
    local function row_of(s, color, f, right, right_color)
      local x, y = ImGui.GetCursorScreenPos(ctx)
      local rw = right and right ~= "" and math.min(ImGui.CalcTextSize(ctx, right), width * .6) or 0
      ImGui.DrawList_PushClipRect(d, x, y, x + width - (rw > 0 and rw + 20 or 10), y + h, true)
      ImGui.DrawList_AddTextEx(d, f or font, 14, x + 10, middle(y, h) + (f == mono and 3 or 0), color, s)
      ImGui.DrawList_PopClipRect(d)
      if rw > 0 then ImGui.DrawList_PushClipRect(d, x + width - rw - 10, y, x + width - 8, y + h, true) ImGui.DrawList_AddText(d, x + width - rw - 10, middle(y, h), right_color or K.grey, right) ImGui.DrawList_PopClipRect(d) end
    end
    for _, s in ipairs(sections) do
      if s.title then row_of(s.title, K.grey) ImGui.Dummy(ctx, 1, h) end
      if s.says then
        local y = ImGui.GetCursorPosY(ctx)
        ImGui.SetCursorPos(ctx, 10, y + 3) ImGui.PushTextWrapPos(ctx, 10 + inner) text(s.says, K.red) ImGui.PopTextWrapPos(ctx) ImGui.SetCursorPos(ctx, 0, y) ImGui.Dummy(ctx, 1, s.high * h)
      end
      for _, g in ipairs(s.gives or {}) do
        row_of(g.n ~= "" and g.n or "(no name)", K.text, mono, names_of(row) and g.s and (g.s == "new" and "New" or g.s == "gone" and "removed in FMOD" or g.on and "already on " .. g.on or "in FMOD") or "", g.s == "new" and K.blue or K.grey)
        ImGui.Dummy(ctx, 1, h)
      end
      for _, x in ipairs(s.items or {}) do
        n = n + 1
        local cx, cy = ImGui.GetCursorScreenPos(ctx)
        if n == box.at then ImGui.DrawList_AddRectFilled(d, cx + 3, cy, cx + width - 3, cy + h, 0x3A4A57FF, 3) if box.moved then ImGui.SetScrollHereY(ctx, .5) box.moved = nil end end
        row_of(x.label, x.new and K.blue or K.text, x.new and bold or nil, x.hint)
        if choice(x.label .. "##" .. n, width, h) then pick = x end
      end
      if s.rest then row_of(s.rest, K.grey) ImGui.Dummy(ctx, 1, h) end
    end
    ImGui.EndChild(ctx)
  end
  ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx)
  local _, bottom = ImGui.GetCursorScreenPos(ctx)
  box.bottom = bottom
  if pick then
    row.v = pick.text
    if pick.more then show(row, pick.text) focus, go_on = row.id, row.id else box = nil end
    edited()
  elseif enter then box = nil end
end

local function add_row(parent, m)
  local name = words.name(m.t)
  local row = C.row(m.t, name, words.start[m.t] or (is_setting { t = m.t } and "" or name), nil, m.to)
  if ((C.types or {})[m.t] or {}).moves then
    local can, start = movable(parent), nil
    for _, n in ipairs(can) do if n == row.v then start = n end end
    row.v = start or can[1] or row.v
  end
  local list = parent and parent.rows or C.rows
  list[#list + 1] = row
  if m.v then row.v = m.v end
  add, focus = nil, row.id
  show(row, m.v)
  if m.v and not m.more then box, focus = nil, nil end -- found in FMOD: the row is done
  if m.more then go_on = row.id end
  edited()
end

-- Things in FMOD that a new row could name, for the search in + Add: "foot" finds the bus SFX/Footsteps, and Surface its condition
local function existing(list, q)
  local out, event = {}, nil
  for _, m in ipairs(list) do
    local k = (C.types or {})[m.t] or {}
    local t = (m.t == "ParameterCondition" or m.t == "link:parameter") and "ParameterProxy" or m.t:find("^link:") and m.to or k.aims ~= "Plugin" and k.aims or m.n == "Another Event" and "Event" or nil
    if t then
      if m.into and not event then event = C.event_of(m.into) end
      local id = m.into and event or nil
      if not C.choices(t, id) then C.ask_choices(t, id) end
      local n = 0
      for _, x in ipairs(C.choices(t, id) or {}) do if n < 5 and x.n:lower():find(q, 1, true) then
        n = n + 1
        local more = m.t == "ParameterCondition" or m.t == "link:parameter"
        out[#out + 1] = { t = m.t, n = m.n, to = m.to, into = m.into, name = x.n, v = more and x.n .. " = " or m.t == "Event" and "event:/" .. x.n or x.n, more = more }
      end end
    end
  end
  return out
end

-- The list behind +. For the big button it is everything for the last event, plus another event.
local function add_panel(parent)
  local target = parent
  if not parent then for _, x in ipairs(C.rows) do if x.t == "Event" then target = x end end end
  local kind, type = row_kind(target), target and target.t or ""
  local menu, root = C.menu(type), nil
  C.ask_menu(type)
  if not parent then root = C.menu("") if menu then C.ask_menu("") end end
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0x333333FF)
  local list = {}
  if menu and (parent or root) then
    list = words.menu(type, kind, menu, target and target.rows)
    for _, m in ipairs(list) do m.into = target end
    if not parent then
      local more = words.menu("", "root", root)
      table.sort(more, function(a, b) return (a.t == "Event" and "" or a.n) < (b.t == "Event" and "" or b.n) end)
      local here = {} for _, m in ipairs(list) do here[m.n] = true end
      for i, m in ipairs(more) do m.n = m.t == "Event" and "Another Event" or here[m.n] and "New " .. m.n or m.n -- the event has a Bank, the project gets a New Bank
        if i == 1 then table.insert(list, math.min(8, #list + 1), m) else list[#list + 1] = m end end
    end
  end
  local q, shown = (add.q or ""):lower(), {}
  for _, m in ipairs(list) do if q == "" or m.n:lower():find(q, 1, true) then shown[#shown + 1] = m end end
  local limit, width = q == "" and 8 or 16, ImGui.GetContentRegionAvail(ctx)
  local columns = math.max(1, math.floor(width / 165))
  local there = q ~= "" and existing(list, q) or {}
  local rows_there = math.min(8, #there)
  local high = rows_there > 0 and rows_there * 25 + 30 or 0
  local lines = math.max(#there == 0 and 1 or 0, math.ceil(math.min(#shown, limit) / columns))
  if ImGui.BeginChild(ctx, "add", 0, 52 + high + lines * 34) then
    ImGui.SetCursorPos(ctx, 8, 8)
    ImGui.SetNextItemWidth(ctx, -36)
    if add.fresh then ImGui.SetKeyboardFocusHere(ctx) add.fresh = nil end
    local enter
    ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, K.deep)
    add.q = select(2, ImGui.InputTextWithHint(ctx, "##q", #list > 0 and "Search, also for names in FMOD" or "", add.q or ""))
    enter = ImGui.IsItemDeactivated(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
    ImGui.PopStyleColor(ctx)
    ImGui.SameLine(ctx, 0, 2)
    local close = small("×", "Close")
    local w = (width - 16 - (columns - 1) * 6) / columns
    for i = 1, add and math.min(#shown, limit) or 0 do
      local m = shown[i]
      ImGui.SetCursorPos(ctx, 8 + (i - 1) % columns * (w + 6), 44 + (i - 1) // columns * 34)
      ImGui.PushStyleVar(ctx, ImGui.StyleVar_ButtonTextAlign, 0, .5) ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 30, 6)
      local x, y = ImGui.GetCursorScreenPos(ctx)
      if ImGui.Button(ctx, m.n .. "##" .. m.t, w, 28) or (enter and i == 1) then enter = false add_row(m.into, m) end
      icon(icon_kind(m.t), x + 7, y + 5)
      ImGui.PopStyleVar(ctx, 2)
      if not add then break end
    end
    if add and rows_there > 0 then
      local d = ImGui.GetWindowDrawList(ctx)
      local top = 44 + lines * 34
      ImGui.SetCursorPos(ctx, 14, top) text("In FMOD", K.grey)
      for i = 1, rows_there do
        local m = there[i]
        ImGui.SetCursorPos(ctx, 8, top - 4 + i * 25)
        local x, y = ImGui.GetCursorScreenPos(ctx)
        if choice(m.name .. "##there" .. i, width - 16, 24) or (enter and i == 1 and #shown == 0) then enter = false add_row(m.into, m) end
        icon(icon_kind(m.t), x + 6, y + 3)
        ImGui.DrawList_AddTextEx(d, bold, 14, x + 32, middle(y, 24), K.text, m.name)
        local w = ImGui.CalcTextSize(ctx, m.n) ImGui.DrawList_AddText(d, x + width - 26 - w, middle(y, 24), K.grey, m.n)
        if not add then break end
      end
    end
    if add and #shown == 0 and #there == 0 then
      local why = #list > 0 and "Nothing found" or not C.link() and "Open your project in FMOD Studio first" or nil -- the list itself takes a moment, the very first time
      if why then ImGui.SetCursorPos(ctx, 10, 48) text(why, K.dim) end
    end
    if close or ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then add = nil end
    ImGui.EndChild(ctx) -- only when it was open: in a very small docker it is not
  end
  ImGui.PopStyleColor(ctx)
end

-- The end of a row: what is wrong with it, or what it gives. "3 new", "+ wood", "in FMOD"
local function mark(row)
  local short, why = C.wrong(row)
  if short then return short, K.red, why end
  if row.t == "folder" or not C.session or #C.session.files == 0 and not logic_of(row) then return end
  if row.t == "only" then return count(row.count or 0, "file"), (row.count or 0) == 0 and K.yellow or K.dim end
  local noun = (row.t:find("^auto:") and "curve" or (row.n or row.t):match("%S+$")):lower()
  if row.t == "link:parameter" and row.from and #row.from > 1 and not plan.valued(row) and not row.placed then
    return "whole range", K.dim, ("Every sound covers all of %s, so they play together. %s = $region gives each one its place."):format(row.v, row.v)
  end
  if row.count == 0 then return "0 " .. words.plural(noun), K.yellow end
  if not names_of(row) then return end
  local gives, new = C.gives(row), {}
  if #gives == 0 then return end
  if not C.look or not gives[1].s then if row.v:find("$", 1, true) or #gives > 1 then return count(#gives, noun), K.dim end return end
  local on
  for _, g in ipairs(gives) do if g.s == "new" then new[#new + 1] = g.n end on = on or g.on end
  if #new == 0 and on then return #gives > 1 and "other names" or "other name", K.grey, "These sounds are already in this event, on " .. on .. "." end
  if #new == 0 then return #gives > 1 and #gives .. " in FMOD" or "in FMOD", K.grey end
  if #new == #gives then return #new > 1 and #new .. " new" or "New", K.blue, #new > 1 and table.concat(new, ", ", 1, math.min(20, #new)) or nil end
  if row.t == "ParameterCondition" or row.t == "link:parameter" or row.t == "set:enumerationLabels" then return "+ " .. table.concat(new, ", "), K.blue end
  return #new .. " new", K.blue, table.concat(new, ", ", 1, math.min(20, #new))
end

-- Icon, name, box, and what it gives. Every line above "+ Add" is one of these. While somebody types, the list is under it.
local function line(row, level, parent)
  local full, x0, y0 = ImGui.GetContentRegionAvail(ctx), ImGui.GetCursorPosX(ctx), ImGui.GetCursorPosY(ctx)
  local name_w, right, tall = math.min(230, full * .33), 112 + 24 + 24 + 10, ImGui.GetFrameHeight(ctx)
  local sx, sy = ImGui.GetCursorScreenPos(ctx)
  local near = ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_AllowWhenBlockedByActiveItem) and ImGui.IsMouseHoveringRect(ctx, sx, sy - 2, sx + full, sy + tall + 3)
  if near then ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), sx - 2, sy - 2, sx + full + 2, sy + tall + 3, 0x585858FF, 4) end
  ImGui.SetCursorPosX(ctx, x0 + 8 + level * 16)
  put_icon(row.t)
  ImGui.SameLine(ctx, 0, 7) ImGui.AlignTextToFramePadding(ctx)
  fit(row.n or row.t, name_w - level * 16 - 36, K.text, bold)
  ImGui.SameLine(ctx, x0 + name_w)
  local bx, by = ImGui.GetCursorScreenPos(ctx)
  local bw = full - name_w - right
  ImGui.PushFont(ctx, mono)
  local pad = (tall - ImGui.GetTextLineHeight(ctx)) / 2
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 8, pad)
  ImGui.SetNextItemWidth(ctx, bw)
  if focus == row.id then ImGui.SetKeyboardFocusHere(ctx) focus = nil end
  local hint = row.t == "folder" and TOP or names_of(row) and "Type or choose" or row.t == "crossfade" and "How far into the next sound" or is_setting(row) and "Type a value" or "Type a name"
  local flags = go_on == row.id and ImGui.InputTextFlags_CallbackAlways or 0
  local changed, v = ImGui.InputTextWithHint(ctx, row.t == "folder" and "##folder" or "##v", hint, row.v, flags, flags ~= 0 and to_end or nil)
  ImGui.PopStyleVar(ctx) ImGui.PopFont(ctx)
  local active, left = ImGui.IsItemActive(ctx), ImGui.IsItemDeactivated(ctx)
  if active and go_on == row.id then go_on = nil end
  if ImGui.IsItemActivated(ctx) and not (box and box.id == row.id) then show(row) end
  if changed then
    row.v = v edited()
    if box and box.id == row.id then box.q, box.at = v, 0 end
  end
  local open_here = box and box.id == row.id
  local enter = open_here and left and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
  if open_here and left and (ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) or ImGui.IsKeyPressed(ctx, ImGui.Key_Tab)) then box, open_here = nil, false end
  local typing = unfinished(row)
  local label, color, more = mark(row)
  if color == K.red and not typing then ImGui.DrawList_AddRect(ImGui.GetWindowDrawList(ctx), bx, by, bx + bw, by + tall, K.red, 4, 0, 1.5) end
  if label and not typing then
    ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, x0 + full - right + 8, y0 - math.max(0, pad - 5)) ImGui.AlignTextToFramePadding(ctx) fit(label, 106, color)
    if more and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, more) end
  end
  return { x0 = x0, y0 = y0, full = full, name_w = name_w, quiet = near and K.text or 0xACACACFF, enter = enter, top = by, open = open_here }
end

local function list_under(row, parent, at) -- after the buttons at the end of the row
  if not at.open or not box then return end
  box.top = at.top
  box.bottom = select(2, ImGui.GetCursorScreenPos(ctx))
  suggestions(row, parent, at.x0, at.name_w, at.enter)
end

local function rows(list, level, parent)
  local remove
  for i, row in ipairs(list) do
    ImGui.PushID(ctx, row.id)
    local at = line(row, level, parent)
    if not is_setting(row) then
      ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, at.x0 + at.full - 52, at.y0)
      if small("+", "Add to this " .. (row.n or ""), at.quiet) then add = not (add and add.id == row.id) and { id = row.id, fresh = true } or nil box = nil end
    end
    ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, at.x0 + at.full - 27, at.y0)
    if small("×", "Remove", at.quiet) then remove = i end
    list_under(row, parent, at)
    if add and add.id == row.id then add_panel(row) end
    ImGui.PopID(ctx)
    rows(row.rows, level + 1, row)
  end
  if remove then table.remove(list, remove) add, box = nil, nil edited() end
end

-- ---------- preview ----------

local function get(n, k) for _, s in ipairs(n.set) do if s.k == k then return s.v, s end end end
local function num(n, k) return tonumber((get(n, k))) end
local function seconds(v) return (("%.3f"):format(v):gsub("0+$", ""):gsub("%.$", "")) end

-- The state of a line, in the words and colours of ReaWwise's preview
local STATE = { new = { "New", K.blue }, up = { "Updated", K.orange }, same = { "No change", K.grey }, gone = { "Removed in FMOD", K.grey } }

local function shown(v) return type(v) == "number" and seconds(v) or type(v) == "boolean" and (v and "on" or "off") or tostring(v) end
-- What a row changes on something that is there, and what stays because somebody changed it in FMOD
local function remarks(n, deep)
  local out = {}
  local function go(x)
    local s, l = C.state(x)
    if not l or s == "new" then return end
    if l.on and #l.on > 0 then out[#out + 1] = "already on " .. list_for.some(l.on) end
    for _, k in ipairs(l.kept or {}) do out[#out + 1] = "keeps your " .. k end
    local changes = {}
    for _, c in pairs(l.set or {}) do if not c.auto then changes[#changes + 1] = c.l == "Name" and "was " .. shown(c.from) or c.from == "" and ("%s: %s"):format(c.l, shown(c.to)) or ("%s: %s → %s"):format(c.l, shown(c.from), shown(c.to)) end end
    table.sort(changes)
    table.move(changes, 1, #changes, #out + 1, out)
    if l.more then out[#out + 1] = "+ " .. count(l.more, "sound") end
    if s == "gone" and x ~= n then out[#out + 1] = (x.n or x.l or "") .. " stays removed" end
    if deep then for _, c in ipairs(x["in"]) do go(c) end end
  end
  go(n)
  return out
end

-- A parameter in words: its labels with the new ones in blue, or its range
local function parameter_words(n)
  local s, l = C.state(n)
  local out, listed, old = { { n.n .. ": ", K.dim } }, {}, {}
  local function add(x, color) if not listed[x] then listed[x] = true if #out > 1 then out[#out + 1] = { ", ", K.dim } end out[#out + 1] = { x, color } end end
  local fresh = l and l.made and K.blue or K.text
  for _, x in ipairs(l and l.has or {}) do add(x, K.text) end
  for _, x in ipairs(l and l.add or {}) do add(x, K.blue) end
  if not l then
    for _, v in ipairs(n.set) do if v.k == "enumerationLabels" then for _, x in ipairs(v.v) do add(x, K.text) end end end
    for _, x in ipairs(n.needs and n.needs.labels or {}) do add(x, K.text) end
  end
  if #out > 13 then local more = (#out - 12) // 2 for i = #out, 13, -1 do out[i] = nil end out[#out + 1] = { (" and %d more"):format(more), K.dim } end
  if #out == 1 then
    local q, range = n.needs or {}, l and l.set and l.set.range
    local lo, hi = num(n, "minimum") or q.from or q.lo and math.min(0, q.lo), num(n, "maximum") or q.far or q.hi
    if range then out[2] = { range.from .. " → " .. range.to, K.orange }
    elseif lo and hi and (not l or l.made) then out[2] = { seconds(lo) .. " to " .. seconds(hi), fresh }
    else out[1] = { "Parameter: ", K.dim } out[2] = { n.n, fresh } end
  end
  for _, r in ipairs(remarks(n)) do if not r:find("^Range") then out[#out + 1] = { "  " .. r, r:find("^keeps") and K.dim or K.orange } end end
  return out
end

-- Short texts next to each other, on as many lines as they need. Each is a list of { text, colour }.
local function flow(chips)
  local full, x = ImGui.GetContentRegionAvail(ctx), 0
  for i, chip in ipairs(chips) do
    local w = 0
    for _, p in ipairs(chip) do w = w + ImGui.CalcTextSize(ctx, p[1]) end
    if i > 1 and x + 26 + w <= full then ImGui.SameLine(ctx, 0, 9) text("·", K.grey) ImGui.SameLine(ctx, 0, 9) x = x + 26 else x = 0 end
    if w > full then -- too long for one line
      local s = {} for j, p in ipairs(chip) do s[j] = p[1] end
      fit(table.concat(s), full, K.dim)
    else for j, p in ipairs(chip) do if j > 1 then ImGui.SameLine(ctx, 0, 0) end text(p[1], p[2]) end end
    x = x + w
  end
end

local function timeline(e)
  local tracks, marks, loops, chips, sheets = {}, {}, {}, {}, { "" }
  for _, n in ipairs(e["in"]) do
    local k, s = (C.types or {})[n.t] or {}, C.state(n)
    if k.track or n.t == "GroupTrack" then tracks[#tracks + 1] = n
    elseif k.logic == "region" or n.t == "LoopRegion" then loops[#loops + 1] = n
    elseif k.logic or n.t == "NamedMarker" then marks[#marks + 1] = n
    elseif n.t == "ParameterProxy" then chips[#chips + 1] = parameter_words(n)
    else chips[#chips + 1] = { { (n.l or n.t) .. ": ", K.dim }, { n.n or "", s == "new" and K.blue or K.dim } } end
  end
  local mine = select(2, C.state(e))
  for _, s in ipairs(e.set) do
    local change = mine and mine.set and mine.set[s.k]
    local value = shown(s.v)
    if change and C.state(e) ~= "new" and change.from ~= "" then value = shown(change.from) .. " → " .. value end
    chips[#chips + 1] = { { (s.l or s.k) .. ": ", K.dim }, { value, (C.state(e) == "new" or change and (change.isNew or change.from == "")) and K.blue or change and K.orange or K.dim } }
  end
  for _, k in ipairs(mine and mine.kept or {}) do chips[#chips + 1] = { { "keeps your " .. k, K.text } } end
  for _, t in ipairs(tracks) do
    t.sheet = ""
    for _, m in ipairs(t["in"]) do local p = get(m, "parameter") if p and tostring(p):lower() ~= "timeline" then t.sheet = tostring(p) local seen for _, x in ipairs(sheets) do seen = seen or x == t.sheet end if not seen then sheets[#sheets + 1] = t.sheet end end end
  end
  local d, all = ImGui.GetWindowDrawList(ctx), ImGui.GetContentRegionAvail(ctx) - 8
  local side = C.state(e) and math.min(150, all * .24) or 0 -- what will happen to each line
  local full, head = all - side, math.min(130, all * .22)
  for _, sheet in ipairs(sheets) do
    local lanes, min, max, names, first, last = {}, 0, 0, nil, nil, nil
    if sheet ~= "" then names, first, last = C.scale(e, sheet) end -- its labels, or its range
    for _, t in ipairs(tracks) do if t.sheet == sheet then
      lanes[#lanes + 1] = t
      for _, m in ipairs(t["in"]) do if m.files or ((C.types or {})[m.t] or {}).inst then
        m.x, m.fades = num(m, "start") or 0, nil
        local len = num(m, "length") or sheet == "" and 1 or 0
        m.w, m.rest = len, sheet ~= "" and len == 0 -- no length on a parameter sheet: it goes on to the end
        if m.on then
          local a, b, fade, cross = C.spot(m, names, last)
          m.x = num(m, "start") or a
          if m.rest then m.w, m.rest = math.max(0, b - m.x), false end
          m.fades = { fade, cross }
        end
        max = math.max(max, m.x + m.w)
      end end
    end end
    if names then min, max = 0, math.max(max, #names)
    elseif sheet ~= "" then min = math.min(first or 0, max) max = math.max(max, last or 0) end
    if sheet ~= "" then for _, n in ipairs(e["in"]) do if n.t == "ParameterProxy" and n.n == sheet then max = math.max(max, num(n, "maximum") or n.needs and n.needs.far or 0) end end
      for _, t in ipairs(lanes) do for _, m in ipairs(t["in"]) do if m.rest then if max <= m.x then max = m.x > 0 and m.x * 1.25 or 1 end end end end
      for _, t in ipairs(lanes) do for _, m in ipairs(t["in"]) do if m.rest then m.w = max - m.x end end end end
    local logic = sheet == "" and (#marks > 0 or #loops > 0)
    if logic then for _, m in ipairs(marks) do max = math.max(max, num(m, "position") or 0) end for _, m in ipairs(loops) do max = math.max(max, (num(m, "position") or 0) + (num(m, "length") or 0)) end end
    if #lanes > 0 or logic then
      if max <= min then max = min + 1 end
      local step = (max - min) / 5
      for _, s in ipairs { .01, .02, .05, .1, .2, .5, 1, 2, 5, 10, 20, 30, 60, 120, 300, 600, 1000, 2000, 5000 } do if (max - min) / s <= 6 then step = s break end end
      if names then step = math.max(1, math.ceil(#names / 12)) end
      local zero = math.ceil(min / step - 1e-6) * step
      local x0, y = ImGui.GetCursorScreenPos(ctx)
      local top, lane_x, lane_w = y, x0 + head, full - head
      local function X(v) return lane_x + (v - min) / (max - min) * lane_w * .97 end
      local function tell(list, h) -- the state of a line, or of all loop regions or markers together
        local new, up, first = 0, false, C.state(list[1])
        for _, n in ipairs(list) do local s = C.state(n) if s == "new" then new = new + 1 elseif s == "up" then up = true end end
        local s = #list == 1 and STATE[first] or new > 0 and { #list == new and "New" or new .. " new", K.blue } or STATE[up and "up" or "same"]
        if side == 0 or not s then return end
        local notes = {}
        for _, n in ipairs(list) do table.move(remarks(n, true), 1, 99, #notes + 1, notes) end
        local two = #notes > 0 and h >= 38
        ImGui.DrawList_PushClipRect(d, x0 + full + 6, y, x0 + all, y + h, true)
        ImGui.DrawList_AddTextEx(d, bold, 14, x0 + full + 10, two and y + 3 or middle(y, h), s[2], s[1])
        if two then ImGui.DrawList_AddTextEx(d, font, 13, x0 + full + 10, y + 21, K.dim, notes[1] .. (#notes > 1 and " …" or "")) end
        ImGui.DrawList_PopClipRect(d)
        if #notes > 0 and ImGui.IsWindowHovered(ctx) and ImGui.IsMouseHoveringRect(ctx, x0 + full, y, x0 + all, y + h) then ImGui.SetTooltip(ctx, table.concat(notes, "\n", 1, math.min(12, #notes))) end
      end
      local function line(name, h, dark)
        ImGui.DrawList_AddRectFilled(d, x0, y, x0 + head, y + h, dark and 0x0B0B0BFF or K.track)
        ImGui.DrawList_AddRectFilled(d, lane_x, y, x0 + full, y + h, dark and 0x0B0B0BFF or K.lane)
        if not dark then local v = zero while v < max do if v > min then ImGui.DrawList_AddLine(d, X(v), y, X(v), y + h, K.grid) end v = v + step end end
        ImGui.DrawList_AddLine(d, x0, y, x0 + full, y, K.black)
        ImGui.DrawList_PushClipRect(d, x0, y, x0 + head - 4, y + h, true)
        ImGui.DrawList_AddTextEx(d, bold, 14, x0 + 8, middle(y, h), K.text, name)
        ImGui.DrawList_PopClipRect(d)
      end
      line(sheet == "" and "Timeline" or sheet, 24, true)
      local v = zero while v <= max + 1e-9 do
        local label = names and (names[math.floor(v + 1.5)] or "") or seconds(v)
        if names then
          ImGui.DrawList_PushClipRect(d, X(v), y, X(v + step) - 4, y + 24, true) ImGui.DrawList_AddText(d, X(v) + 3, middle(y, 24), K.dim, label) ImGui.DrawList_PopClipRect(d)
        elseif X(v) + 3 + ImGui.CalcTextSize(ctx, label) < x0 + full then ImGui.DrawList_AddText(d, X(v) + 3, middle(y, 24), K.dim, label) end -- never half a number at the edge
        v = v + step
      end
      y = y + 24
      if #loops > 0 and logic then
        line("Loop Regions", 24, true) tell(loops, 24)
        for _, m in ipairs(loops) do
          local a, b = X(num(m, "position") or 0), X((num(m, "position") or 0) + (num(m, "length") or 0))
          ImGui.DrawList_AddRectFilled(d, a, y + 3, math.max(a + 2, b - 1), y + 21, K.loop, 2)
          local label = m.n or ""
          for _, c in ipairs(m["in"]) do if c.n and c.t:find("Condition$") then label = label .. " · " .. c.n end end
          ImGui.DrawList_PushClipRect(d, a, y, math.max(a + 2, b - 3), y + 24, true) ImGui.DrawList_AddTextEx(d, bold, 13, a + 4, middle(y, 25), K.black, label) ImGui.DrawList_PopClipRect(d)
        end
        y = y + 24
      end
      if #marks > 0 and logic then
        line("Markers", 24, true) tell(marks, 24)
        for _, m in ipairs(marks) do
          local a = X(num(m, "position") or 0)
          ImGui.DrawList_AddLine(d, a, y + 4, a, y + 20, K.marker)
          if #marks < 9 then ImGui.DrawList_AddText(d, a + 3, middle(y, 24), K.text, m.n or "") end
        end
        if #marks >= 9 then local s = count(#marks, "marker") local w = ImGui.CalcTextSize(ctx, s) ImGui.DrawList_AddRectFilled(d, x0 + full - w - 14, y + 2, x0 + full - 2, y + 22, 0x0B0B0BFF) ImGui.DrawList_AddText(d, x0 + full - w - 8, middle(y, 24), K.text, s) end
        y = y + 24
      end
      for i, t in ipairs(lanes) do
        if i > 24 then line(("and %d more tracks"):format(#lanes - 24), 24, true) y = y + 24 break end
        line(t.n or "", 40) tell({ t }, 40)
        local tags = {}
        for _, m in ipairs(t["in"]) do
          if m.x then
            local a, b, col = X(m.x), X(m.x + m.w), COLOR[m.t] or 0xC9A14AFF
            b = math.max(a + 3, b - 1)
            ImGui.DrawList_AddRectFilled(d, a, y + 3, b, y + 38, shade(col), 3)
            ImGui.DrawList_AddRectFilled(d, a, y + 3, b, y + 19, col, 3)
            ImGui.DrawList_AddRect(d, a, y + 3, b, y + 38, K.black, 3)
            local n = m.files and #m.files or 0
            local s = m.files and (n == 1 and "1 sound" or n .. " in playlist") or "Placeholder"
            ImGui.DrawList_PushClipRect(d, a, y, b - 2, y + 40, true)
            ImGui.DrawList_AddTextEx(d, bold, 13, a + 5, middle(y + 3, 17), K.black, m.auto and words.type(m.t) or m.l or words.type(m.t))
            ImGui.DrawList_AddTextEx(d, font, 13, a + 5, middle(y + 19, 20), K.text, s)
            ImGui.DrawList_PopClipRect(d)
          elseif m.t:find("^auto:") then
            ImGui.DrawList_AddBezierCubic(d, lane_x, y + 36, lane_x + lane_w * .5, y + 34, lane_x + lane_w * .6, y + 21, x0 + full, y + 20, K.curve, 2)
            tags[#tags + 1] = m.n
          else tags[#tags + 1] = m.l or m.t end
          for _, c in ipairs(m["in"]) do if c.t:find("Condition$") and c.n then tags[#tags + 1] = c.n end end
        end
        for _, m in ipairs(t["in"]) do for i, f in ipairs(m.x and m.fades or {}) do if f > 0 then -- crossfades, on top of both sounds
          local from, to = i == 1 and X(m.x) or X(m.x + m.w - f), i == 1 and X(m.x + f) or X(m.x + m.w)
          ImGui.DrawList_AddLine(d, from, y + (i == 1 and 37 or 4), to, y + (i == 1 and 4 or 37), K.black, 1.6)
        end end end
        if #tags > 0 then
          local s = table.concat(tags, ", ") local w = ImGui.CalcTextSize(ctx, s)
          ImGui.DrawList_AddRectFilled(d, x0 + full - w - 14, y + 21, x0 + full - 3, y + 38, 0x1B1B1BE0, 3) ImGui.DrawList_AddText(d, x0 + full - w - 8, middle(y + 21, 17), K.text, s)
        end
        y = y + 40
      end
      ImGui.DrawList_AddRect(d, x0, top, x0 + full, y, K.black, 3)
      ImGui.Dummy(ctx, full, y - top + 6)
    end
  end
  if #chips > 0 then flow(chips) ImGui.Dummy(ctx, 1, 3) end
end

-- One line for an event, or for something else the rows make. Its name can start with folders.
local function thing(e, state, name, first)
  ImGui.PushID(ctx, e.k)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local full, h = ImGui.GetContentRegionAvail(ctx), 32
  local is_open = open[e.k] if is_open == nil then is_open = first end
  if ImGui.InvisibleButton(ctx, "##open", full, h) then open[e.k] = not is_open end
  local d = ImGui.GetWindowDrawList(ctx)
  ImGui.DrawList_AddRectFilled(d, x, y, x + full, y + h - 1, ImGui.IsItemHovered(ctx) and 0x5A5A5AFF or K.row)
  if e.t == "Event" then
    if is_open then ImGui.DrawList_AddTriangleFilled(d, x + 9, y + 13, x + 17, y + 13, x + 13, y + 19, K.dim) else ImGui.DrawList_AddTriangleFilled(d, x + 11, y + 11, x + 17, y + 15, x + 11, y + 19, K.dim) end
  end
  icon(icon_kind(e.t), x + 24, y + 6)
  local label, color = "", K.dim
  local s = C.state(e)
  if s == "ask" then label, color = e.t == "Event" and "Two events have this name" or "Which one? Type the folder too", K.red
  elseif s then label, color = STATE[s][1], STATE[s][2] end
  local w = ImGui.CalcTextSize(ctx, label)
  ImGui.DrawList_AddTextEx(d, bold, 14, x + full - w - 14, middle(y, h), color, label)
  ImGui.DrawList_PushClipRect(d, x, y, x + full - w - 24, y + h, true)
  local folder, last = name:match("^(.-)([^/]*)$")
  local fw = ImGui.CalcTextSize(ctx, folder)
  ImGui.DrawList_AddText(d, x + 48, middle(y, h), K.dim, folder)
  ImGui.DrawList_AddTextEx(d, bold, 14, x + 48 + fw + (fw > 0 and 2 or 0), middle(y, h), K.text, last)
  ImGui.DrawList_PopClipRect(d)
  if is_open and e.t == "Event" then ImGui.Dummy(ctx, 1, 4) ImGui.Indent(ctx, 8) timeline(e) ImGui.Unindent(ctx, 8) end
  ImGui.PopID(ctx)
end

-- What you will get, in the folders where it will be, like FMOD's Events browser
local function events()
  local look = C.look and C.look.events or {}
  local folders, by, rest = {}, {}, {}
  for _, e in ipairs(C.nodes) do
    local state = look[e.k]
    if e.t == "Event" then
      local path, name = (state and state.path or e.n):match("^(.-)/?([^/]*)$")
      if not by[path] then by[path] = { path = path } folders[#folders + 1] = by[path] end
      local f = by[path]
      f.new = f.new or state and state.newFolder
      f[#f + 1] = { e, state, name }
    else rest[#rest + 1] = { e, state, state and state.path or e.n } end
  end
  local n = 0
  for _, f in ipairs(folders) do
    if n >= 300 then break end
    local deep = (f.path ~= "" or #folders > 1) and 22 or 0 -- events at the top level need no heading
    if deep > 0 then
      local x, y = ImGui.GetCursorScreenPos(ctx)
      local d, full = ImGui.GetWindowDrawList(ctx), ImGui.GetContentRegionAvail(ctx)
      icon("folder", x + 6, y + 4)
      ImGui.DrawList_AddTextEx(d, bold, 14, x + 31, middle(y, 26), K.text, f.path == "" and TOP or f.path)
      if f.new then ImGui.DrawList_AddTextEx(d, bold, 14, x + full - ImGui.CalcTextSize(ctx, "New") - 14, middle(y, 26), K.blue, "New") end
      ImGui.Dummy(ctx, full, 24)
      ImGui.Indent(ctx, deep)
    end
    for _, x in ipairs(f) do
      n = n + 1
      if n > 300 then text(("and %d more"):format(#C.nodes - 300), K.dim) break end
      thing(x[1], x[2], x[3], n == 1)
    end
    if deep > 0 then ImGui.Unindent(ctx, deep) end
  end
  for i, x in ipairs(rest) do if i > 100 then break end thing(x[1], x[2], x[3], false) end
end

-- ---------- the window ----------

-- The first line: is FMOD Studio there, with which project, and if not, what to do
local function connection()
  local ok, s, more = C.link()
  local full, d, h = ImGui.GetContentRegionAvail(ctx), ImGui.GetWindowDrawList(ctx), ImGui.GetTextLineHeight(ctx)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local wx, wy = ImGui.GetWindowPos(ctx)
  local lines = not ok and more and select(2, ImGui.CalcTextSize(ctx, more, nil, nil, false, full - 36)) + 5 or 0
  ImGui.DrawList_PushClipRect(d, wx, wy, wx + ImGui.GetWindowWidth(ctx), y + h + lines + 7, false) -- one bar with the title
  ImGui.DrawList_AddRectFilled(d, wx + 1, y - 7, wx + ImGui.GetWindowWidth(ctx) - 1, y + h + lines + 7, K.bar)
  ImGui.DrawList_PopClipRect(d)
  ImGui.Indent(ctx, 10)
  local top = ImGui.GetCursorPosY(ctx)
  if ok then ImGui.DrawList_AddCircleFilled(d, x + 15, y + h / 2 + 1, 4.5, K.green) else ImGui.DrawList_AddCircle(d, x + 15, y + h / 2 + 1, 4, more and K.yellow or K.edge, 0, 1.8) end
  ImGui.Dummy(ctx, 10, h) ImGui.SameLine(ctx, 0, 6)
  fit(s, full - 170, ok and K.text or more and K.yellow or K.dim)
  if ok then ImGui.SameLine(ctx, 0, 8) text(more, K.edge) end
  ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, full - 44, top - 4)
  if small("Help", "Tutorials and answers", K.dim, 44) then open_page(TUTORIALS) end
  if lines > 0 then
    ImGui.SetCursorPosY(ctx, top + h + 5) ImGui.Indent(ctx, 16)
    ImGui.PushTextWrapPos(ctx, full - 10) text(more, K.dim) ImGui.PopTextWrapPos(ctx)
    ImGui.Unindent(ctx, 16)
  end
  ImGui.Unindent(ctx, 10)
  ImGui.SetCursorPosY(ctx, top + h + lines + 14)
  return ok or not more
end

local function notes()
  local seen, out = {}, {}
  local function note(s, color) if not seen[s] then seen[s] = true out[#out + 1] = { s, color } end end
  if box then plan.each(C.rows, function(row) if unfinished(row) then local _, why = C.wrong(row) if why then seen[why] = true end end end) end
  for _, s in ipairs(C.problems or {}) do note(s, K.red) end
  if C.status and C.status.bad then for _, s in ipairs(C.result and C.result.problems or {}) do note(s, K.red) end end
  if C.look then
    for _, s in ipairs(C.look.problems or {}) do note(s, K.red) end
    for _, e in ipairs(C.nodes) do for _, n in ipairs(e["in"]) do
      local _, l = C.state(n)
      if l and l.used and #l.used > 0 then
        local w = l.add and (#l.add == 1 and "a new label" or "new labels") or "a change"
        note(("%s gets %s. It is also used by %s."):format(n.n, w, #l.used > 3 and ("%s, %s and %d more events"):format(l.used[1], l.used[2], #l.used - 2) or table.concat(l.used, ", ")), K.yellow)
      end
    end end
    local by, order = {}, {}
    for _, x in ipairs(C.look.shared or {}) do if not by[x[2]] then by[x[2]] = 0 order[#order + 1] = x[2] end by[x[2]] = by[x[2]] + 1 end
    if #order > 0 then note(("These files are also used by %s%s, which will get the new audio too."):format(table.concat(order, ", ", 1, math.min(3, #order)), #order > 3 and (" and %d more events"):format(#order - 3) or ""), K.yellow) end
  end
  return out
end

local function summary()
  if C.busy then return (C.progress or "Working") .. "…", K.text end
  local ok, why, said = C.can_render()
  if C.status and (ok or C.status.bad) then return C.status.text, C.status.bad and K.red or K.green end
  if not ok then
    local typing = false
    plan.each(C.rows, function(row) typing = typing or unfinished(row) end)
    return (said or typing) and "" or why, K.dim
  end
  return C.expect(), K.text
end

local function body()
  local full = ImGui.GetContentRegionAvail(ctx)
  local there = connection()
  -- what REAPER renders
  local s = C.session
  local n, y = s and #s.files or 0, ImGui.GetCursorPosY(ctx)
  ImGui.Indent(ctx, 10)
  text(n == 0 and "No files from REAPER" or count(n, "file") .. " from REAPER", K.text, bold)
  if n == 0 and #C.nodes == 0 then fit("Press Render settings… and choose what to render.", full - 170, K.yellow)
  else
    text(s and s.source or "", K.dim) ImGui.SameLine(ctx, 0, 12)
    ImGui.SetCursorPosY(ctx, ImGui.GetCursorPosY(ctx) + 3) -- on one line with the text before it
    fit(s and (s.pattern ~= "" and s.pattern or "(project name)") or "", full - 180 - ImGui.CalcTextSize(ctx, s and s.source or ""), K.dim, mono)
  end
  ImGui.SetCursorPos(ctx, full - 138, y + 5)
  if ImGui.Button(ctx, "Render settings…", 130, 0) then r.defer(function() r.Main_OnCommand(40015, 0) end) end
  ImGui.Unindent(ctx, 10) ImGui.Dummy(ctx, 1, 4)

  local room = select(2, ImGui.GetContentRegionAvail(ctx))
  local list = notes()
  local foot = 52 + math.min(4, #list) * ImGui.GetTextLineHeightWithSpacing(ctx)
  if ImGui.BeginChild(ctx, "scroll", 0, room - foot) then
    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, K.row) ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 6, 5)
    if ImGui.BeginChild(ctx, "rows", 0, 0, ImGui.ChildFlags_AutoResizeY and (ImGui.ChildFlags_Border | ImGui.ChildFlags_AutoResizeY) or 0) then
      ImGui.PushID(ctx, "folder") list_under(C.folder, nil, line(C.folder, 0)) ImGui.PopID(ctx)
      rows(C.rows, 0)
      if add and add.id == 0 then add_panel(nil)
      elseif ImGui.Button(ctx, "+ Add", -1, 30) then add, box = { id = 0, fresh = true }, nil end
      ImGui.EndChild(ctx)
    end
    ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx)
    if box and ImGui.IsMouseClicked(ctx, 0) then -- a click anywhere else closes the list
      local _, my = ImGui.GetMousePos(ctx)
      if my < (box.top or my) - 2 or my > (box.bottom or my) + 2 then box = nil end
    end
    ImGui.Dummy(ctx, 1, 2)
    if #C.nodes > 0 then ImGui.Indent(ctx, 6) text("Preview", K.text, bold) ImGui.Unindent(ctx, 6) ImGui.Dummy(ctx, 1, 1) end
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local width = ImGui.GetContentRegionAvail(ctx)
    events()
    if not there then -- the rows still work without FMOD, but this is not certain yet
      local _, below = ImGui.GetCursorScreenPos(ctx)
      ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), x, y, x + width, below, dim(K.window, .6))
    end
    ImGui.EndChild(ctx)
  end

  for i = 1, math.min(4, #list) do ImGui.Indent(ctx, 10) fit(i == 4 and #list > 4 and ("and %d more"):format(#list - 3) or list[i][1], full - 20, list[i][2]) ImGui.Unindent(ctx, 10) end
  local line, color = summary()
  ImGui.Dummy(ctx, 1, 2) ImGui.Indent(ctx, 10)
  local fy = ImGui.GetCursorPosY(ctx)
  ImGui.PushTextWrapPos(ctx, full - 180) ImGui.SetCursorPosY(ctx, fy + 2) text(line, color) ImGui.PopTextWrapPos(ctx)
  ImGui.Unindent(ctx, 10)
  ImGui.SetCursorPos(ctx, full - 158, fy)
  local ready = C.can_render()
  ImGui.BeginDisabled(ctx, not ready)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, K.yellow) ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, 0xFFDF6BFF) ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, 0xE5BC2BFF) ImGui.PushStyleColor(ctx, ImGui.Col_Text, K.black) ImGui.PushFont(ctx, bold)
  if ImGui.Button(ctx, "Render to FMOD", 150, 34) then if C.unsaved then C.save() end C.render() end
  ImGui.PopFont(ctx) ImGui.PopStyleColor(ctx, 4) ImGui.EndDisabled(ctx)
end

function U.frame()
  C.help(box ~= nil)
  ImGui.SetNextWindowSize(ctx, 760, 700, ImGui.Cond_FirstUseEver)
  ImGui.SetNextWindowSizeConstraints(ctx, 480, 320, 4000, 4000)
  local colors = { { ImGui.Col_WindowBg, K.window }, { ImGui.Col_TitleBg, K.bar }, { ImGui.Col_TitleBgActive, K.bar }, { ImGui.Col_FrameBg, K.field }, { ImGui.Col_FrameBgHovered, 0x303030FF }, { ImGui.Col_FrameBgActive, 0x303030FF }, { ImGui.Col_Button, K.button }, { ImGui.Col_ButtonHovered, 0x3A3A3AFF }, { ImGui.Col_ButtonActive, 0x555555FF }, { ImGui.Col_Border, K.black }, { ImGui.Col_Text, K.text }, { ImGui.Col_HeaderHovered, K.hover }, { ImGui.Col_Header, K.hover }, { ImGui.Col_ScrollbarBg, 0 }, { ImGui.Col_TextSelectedBg, 0x3F6FA8FF } }
  for _, c in ipairs(colors) do ImGui.PushStyleColor(ctx, c[1], c[2]) end
  local vars = { { ImGui.StyleVar_WindowPadding, 10, 6 }, { ImGui.StyleVar_FramePadding, 8, 5 }, { ImGui.StyleVar_FrameRounding, 4 }, { ImGui.StyleVar_ChildRounding, 5 }, { ImGui.StyleVar_WindowRounding, 7 }, { ImGui.StyleVar_ItemSpacing, 6, 4 }, { ImGui.StyleVar_PopupRounding, 5 } }
  for _, v in ipairs(vars) do ImGui.PushStyleVar(ctx, v[1], v[2], v[3]) end
  ImGui.PushFont(ctx, font)
  local visible, is_open = ImGui.Begin(ctx, "ReaFMOD", true, ImGui.WindowFlags_NoCollapse)
  if visible then body() ImGui.End(ctx) end
  ImGui.PopFont(ctx)
  ImGui.PopStyleVar(ctx, #vars) ImGui.PopStyleColor(ctx, #colors)
  if C.unsaved and r.time_precise() - dirty_at > .6 then C.save() end
  return is_open
end

return U
