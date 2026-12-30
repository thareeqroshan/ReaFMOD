-- @noindex
-- The window. It only shows and edits what core.lua holds.
local r = reaper
package.path = r.ImGui_GetBuiltinPath() .. "/?.lua;" .. package.path
local ImGui = require "imgui" "0.9"
local C, words, session, list_for, plan, report = require "core", require "words", require "session", require "list", require "plan", require "report"
local U = {}

local ctx = ImGui.CreateContext("ReaFMOD")
local font, bold, mono = ImGui.CreateFont("sans-serif", 14), ImGui.CreateFont("sans-serif", 14, ImGui.FontFlags_Bold), ImGui.CreateFont("monospace", 14)
ImGui.Attach(ctx, font) ImGui.Attach(ctx, bold) ImGui.Attach(ctx, mono)
local to_end = ImGui.CreateFunctionFromEEL("CursorPos = strlen(#Buf); SelectionStart = CursorPos; SelectionEnd = CursorPos;") -- the text goes on where it ends
local to_name = ImGui.CreateFunctionFromEEL("InputTextCallback_DeleteChars(0, folder);") -- takes the folder out of a name
-- A long line goes on in the next one, after a space. ReaImGui does not do that by itself
local wrap = ImGui.CreateFunctionFromEEL([[
  i = start = 0; space = -1;
  while (i < strlen(#Buf)) (
    c = str_getchar(#Buf, i);
    c == 10 ? (start = i + 1; space = -1) : c == 32 ? (space = i);
    c != 32 && i - start >= columns && space >= 0 ? (InputTextCallback_InsertChars(space + 1, "\n"); start = space + 2; space = -1; i += 1);
    i += 1;
  );
]])
ImGui.Attach(ctx, to_end) ImGui.Attach(ctx, to_name) ImGui.Attach(ctx, wrap)

local K = { -- colours, close to FMOD Studio's own. Every text has a contrast of 4.5 or more, also under the mouse
  window = 0x424846FF, bar = 0x2C302FFF, black = 0x000000FF, row = 0x3C3C3CFF, over = 0x434343FF, deep = 0x1B1B1BFF, field = 0x262626FF, front = 0x4A504DFF, mark = 0x2F3D49FF, track = 0x5A5A5AFF, lane = 0x444444FF, grid = 0x3A3A3AFF,
  text = 0xFFFFFFFF, dim = 0xC4C7C6FF, yellow = 0xFCD13AFF, blue = 0x7FD8FFFF, green = 0x4DDC6AFF, red = 0xFF9485FF, orange = 0xF5AD68FF, grey = 0xAEB4B1FF, marker = 0xE2E2E2FF, loop = 0x38A5E8FF, curve = 0xFF4D5EFF, button = 0x191919FF, edge = 0x8D8D8DFF, hover = 0x3F6FA8FF,
}
local COLOR = { SingleSound = 0x3F8CF0FF, MultiSound = 0x37E3B4FF, SoundScatterer = 0x55E42FFF, ProgrammerSound = 0xEE3CB8FF }

local WIDTH, HEIGHT = 760, 700 -- of a new window
local add, open, focus, dirty_at = nil, {}, nil, nil
local box -- the box somebody types in, with its list: { id, folder = it is the folder in front of the name, own = a folder was typed in the name, q = what is typed, nil before the first key, open = the folders somebody opened or closed, was = the text of the row before that, at = the line that Enter takes, top, bottom }
local go_on, moved -- the name where the text goes on after a choice, and the one with a folder in it that went to the front
local editing, typed -- the name with the cursor, and the name somebody typed in and did not leave yet

local function dim(color, by) return color & 0xFFFFFF00 | math.floor((color & 0xFF) * by) end
local function shade(color) local function c(s) return math.floor((color >> s & 0xFF) * .34 + 0x2C * .66) << s end return c(24) | c(16) | c(8) | 0xFF end
-- Text in the middle of a line that is h high
local function middle(y, h) return y + (h - ImGui.GetTextLineHeight(ctx)) / 2 end
local count = words.count
-- What fn gives, remembered until there is something new: the window is drawn 30 times a second, and in a big project some things take a while
local kept, news = {}, nil
local function once(key, fn)
  if news ~= C.news then kept, news = {}, C.news end
  if not kept[key] then kept[key] = { fn() } end
  return table.unpack(kept[key])
end
-- A line to choose. Its text is drawn separately, with more next to it
local function choice(label, width, h)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0)
  local hit = ImGui.Selectable(ctx, label, false, 0, width, h)
  ImGui.PopStyleColor(ctx)
  return hit
end
local function edited() dirty_at, C.unsaved = r.time_precise(), true C.status = nil C.changed() end

local DOCS = "https://github.com/thareeqroshan/ReaFMOD/blob/main/docs/"
local function open_page(url)
  if r.CF_ShellExecute then return r.CF_ShellExecute(url) end -- from SWS, when it is there
  local on = r.GetOS()
  local how = on:find("^Win") and 'cmd.exe /C start "" "%s"' or (on:find("OSX") or on:find("macOS")) and '/usr/bin/open "%s"' or '/usr/bin/env xdg-open "%s"'
  r.ExecProcess(how:format(url), -1)
end

-- ---------- icons, drawn after FMOD's ----------

-- kind: icon in words.lua
local function icon(kind, x, y)
  local d, grey, k = ImGui.GetWindowDrawList(ctx), 0x8F8F8FFF, K.black
  local function box(a, b, c, e, col, round) ImGui.DrawList_AddRectFilled(d, x + a, y + b, x + c, y + e, col, round or 0) ImGui.DrawList_AddRect(d, x + a, y + b, x + c, y + e, k, round or 0) end
  local function line(a, b, c, e, col, w) ImGui.DrawList_AddLine(d, x + a, y + b, x + c, y + e, col or k, w or 1.3) end
  if kind == "event" then box(1, 3, 17, 15, grey, 3) ImGui.DrawList_AddTriangleFilled(d, x + 4, y + 6, x + 8, y + 9, x + 4, y + 12, k) line(10, 6.5, 14.5, 6.5) line(10, 9, 14.5, 9) line(10, 11.5, 14.5, 11.5)
  elseif kind == "timeline" then box(1, 3, 17, 15, grey, 1.5) line(1.5, 7, 16.5, 7) line(5, 4, 5, 7) line(9, 4, 9, 7) line(13, 4, 13, 7) line(7, 7, 7, 14.5, K.black, 1.6)
  elseif kind == "actions" then box(1, 3, 17, 15, grey, 1.5) for i = 0, 2 do ImGui.DrawList_AddRectFilled(d, x + 4, y + 5 + i * 3.2, x + 14, y + 7 + i * 3.2, k) end
  elseif kind == "folder" then ImGui.DrawList_AddRectFilled(d, x + 1, y + 3, x + 8, y + 8, grey, 1.5) box(1, 5, 17, 15, grey, 1.5) line(1.5, 7.5, 16.5, 7.5, 0x5A5A5AFF, 1)
  elseif kind == "track" then box(1, 4, 17, 14, grey, 1.5) line(3, 9, 5, 9) line(5, 9, 6.5, 6) line(6.5, 6, 8.5, 12) line(8.5, 12, 10, 8) line(10, 8, 11, 9) line(11, 9, 15, 9)
  elseif kind == "inst" then box(1, 4, 17, 14, 0x1E6D57FF) ImGui.DrawList_AddRectFilled(d, x + 2, y + 5, x + 16, y + 8.5, COLOR.MultiSound)
  elseif kind == "loop" then box(1, 5, 17, 13, K.loop) ImGui.DrawList_AddTriangleFilled(d, x + 2, y + 5.5, x + 6, y + 9, x + 2, y + 12.5, k) ImGui.DrawList_AddTriangleFilled(d, x + 16, y + 5.5, x + 12, y + 9, x + 16, y + 12.5, k)
  elseif kind == "marker" then line(3.5, 3, 3.5, 16, K.marker, 1.6) ImGui.DrawList_AddRectFilled(d, x + 4, y + 3, x + 15, y + 9, K.marker)
  elseif kind == "curve" then box(1.5, 2, 16.5, 16, grey) ImGui.DrawList_AddBezierCubic(d, x + 3.5, y + 13, x + 9, y + 13, x + 9, y + 5, x + 14.5, y + 5, k, 1.6)
  else ImGui.DrawList_AddCircle(d, x + 9, y + 9, 6, K.dim, 0, 1.6) line(9, 9, 12, 5, K.dim, 1.6) end
end

local function arrow(d, x, y, is_open, color) -- in front of what can be opened
  if is_open then ImGui.DrawList_AddTriangleFilled(d, x + 3, y + 5, x + 11, y + 5, x + 7, y + 11, color) else ImGui.DrawList_AddTriangleFilled(d, x + 5, y + 3, x + 11, y + 7, x + 5, y + 11, color) end
end

local function put_icon(t)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  icon(words.rows[t].icon, x, y + (ImGui.GetFrameHeight(ctx) - 18) / 2)
  ImGui.Dummy(ctx, 18, ImGui.GetFrameHeight(ctx))
end

local function text(s, color, f)
  if f then ImGui.PushFont(ctx, f) end
  ImGui.TextColored(ctx, color or K.text, s)
  if f then ImGui.PopFont(ctx) end
end

-- Text cut off with "…" so nothing runs over its neighbour. The full text shows when pointing at it.
local function cut(s, width)
  if ImGui.CalcTextSize(ctx, s) <= width then return s end
  while #s > 0 and ImGui.CalcTextSize(ctx, s .. "…") > width do s = s:sub(1, (utf8.offset(s, -1) or 1) - 1) end
  return s .. "…"
end
local function fit(s, width, color, f)
  if f then ImGui.PushFont(ctx, f) end
  local shown = cut(s, width)
  ImGui.TextColored(ctx, color or K.text, shown)
  if f then ImGui.PopFont(ctx) end
  if shown ~= s and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, s) end
end

-- A path that is too long loses folders from the front, because its end says the most: "…/Footsteps/Surface". What is left can still be too long:
-- a name is cut at its front, a folder at its end
local function short(s, width, folder)
  local function fits(x) return ImGui.CalcTextSize(ctx, x) <= width end
  if fits(s) then return s end
  local rest = s:match("^[^=/]*/(.*)$") -- not a "/" in the value of a condition
  while rest do
    if fits("…/" .. rest) then return "…/" .. rest end
    s, rest = rest, rest:match("^[^=/]*/(.*)$")
  end
  if folder or s:find("=") then return cut(s, width) end
  while s ~= "" and not fits("…" .. s) do s = s:sub(utf8.offset(s, 2) or 2) end
  return "…" .. s
end

local function small(label, tip, color, width)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0) ImGui.PushStyleColor(ctx, ImGui.Col_Text, color or K.text) ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 0, 4)
  local hit = ImGui.Button(ctx, label, width or 24, 0)
  ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx, 2)
  if tip and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, tip) end
  return hit
end

local function yellow_button(label, width)
  ImGui.PushStyleColor(ctx, ImGui.Col_Button, K.yellow) ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, 0xFFDF6BFF) ImGui.PushStyleColor(ctx, ImGui.Col_ButtonActive, 0xE5BC2BFF) ImGui.PushStyleColor(ctx, ImGui.Col_Text, K.black) ImGui.PushFont(ctx, bold)
  local hit = ImGui.Button(ctx, label, width, 34)
  ImGui.PopFont(ctx) ImGui.PopStyleColor(ctx, 4)
  return hit
end

-- ---------- rows ----------

local function kind(row) return words.rows[row.t] end

-- What the rows above this one say about it: the row of its sheet, the marker or region it belongs to, and the texts of these rows
local function above(row)
  local function go(rows, sheet, logic, texts)
    for _, x in ipairs(rows) do
      local a, b = kind(x).sheet and x or sheet, kind(x).logic and x or logic
      if x == row then return true, a, b, texts end
      local out = { go(x.rows, a, b, texts .. " " .. x.v) }
      if out[1] then return table.unpack(out, 1, 4) end
    end
  end
  return select(2, go(C.rows, nil, nil, ""))
end

-- Somebody is still typing here: "$tr", "Surf", "Surface =", "Shared/" and an empty box are not finished, so they are no mistake yet
local function unfinished(row)
  if not box or box.id ~= row.id then return false end
  local v = box.folder and box.q or row.v
  local w = v:match("%$%a*$")
  return w ~= nil and session.starts(w) or row.v:find("[=/]%s*$") ~= nil or not row.v:find("%S") or row.t == "condition" and box.q ~= nil and not row.v:find("=")
end

-- Everything the list under this box needs to know, see list.lua
local function around(row)
  local env, names, sheet, logic, texts = { number = row.t == "position" and not row.place or row.t == "crossfade" }, kind(row).names, above(row)
  if row.place then
    names, env.parameter = "parameter", sheet.v
  end
  env.gives, env.why = table.move(C.gives(row), 1, #C.gives(row), 1, {}), not unfinished(row) and select(2, C.wrong(row)) or nil
  if row.t == "crossfade" or kind(row).choices then return env end
  if logic then
    env.markers = C.session and C.session.markers or {}
    env.wild = logic.t == "TempoMarker" and {} or kind(logic).wild
    if logic.t == "TempoMarker" then env.special = { { "$tempo", "REAPER's tempo and time signature" } } end
  else
    env.wild, env.files = session.wildcards, {}
    for _, files in ipairs(row.from and #row.from > 0 and row.from or { C.session and C.session.files or {} }) do for _, f in ipairs(files) do if #env.files < 200 then env.files[#env.files + 1] = f end end end
    if row.t == "position" and not row.place then env.special = { { "$position", "same as in the region" }, { "$start", "same as in the project" } } end
    if row.t == "output" or row.t == "bank" then env.single = row.from end
  end
  -- What the rows above split by comes first: in a track called $region, a condition most likely wants $region too
  local first, others = {}, {}
  for _, w in ipairs(env.wild) do local list = (texts or ""):find(w .. "%f[%A]") and first or others list[#list + 1] = w end
  env.wild = table.move(others, 1, #others, #first + 1, first)
  if not names then return env end

  if words.paths[names] then
    env.home, env.title, env.names = C.home(row.place and sheet or row), "In FMOD", C.choices(names)
    if row.t ~= "condition" and not row.place and not (words.split(row) or ""):find("$", 1, true) then -- the folder is in front of the name already
      for i, g in ipairs(env.gives) do env.gives[i] = { n = words.leaf(g.n), s = g.s, on = g.on } end
    end
  else -- these names are in the event
    local event, name = C.event_of(row)
    env.title, env.names = "In " .. (name or "FMOD"), C.choices(names, event)
  end
  return env
end

local function done(row) row.v, typed = list_for.done(row, around(row)), nil end -- nobody types in it any more

local function show(row, q, folder) box = { id = row.id, q = q, folder = folder, was = row.v, at = 0, open = {}, moved = folder } add = nil C.ask_names() end
U.show = show
function U.close() -- for the tests, as when somebody clicks somewhere else
  plan.each(C.rows, function(row) if row.id == typed then done(row) edited() end end)
  box, go_on, focus = nil, nil, nil
end
function U.focus(row) focus = row.id end
function U.folder(row) show(row, nil, true) focus = box end
function U.listed() -- what the open list says, for the tests
  local out = {}
  for _, s in ipairs(box and box.shown or {}) do
    if s.says then out[#out + 1] = { "!", s.says } end
    if s.title then out[#out + 1] = { "#", s.title } end
    for _, g in ipairs(s.gives or {}) do out[#out + 1] = { "=", g.n, g.s } end
    for _, x in ipairs(s.items or {}) do out[#out + 1] = { ">", ("  "):rep(x.deep or 0) .. (x.open and "- " or x.open == false and "+ " or "") .. x.label .. (x.folder and "/" or ""), x.hint .. (x.at or "") } end
  end
  return out
end

-- The list under the box. Enter takes the marked line, the arrow keys move the mark.
local function suggestions(row, x0, name_w, enter)
  local items, lines, h = {}, 0, 23
  local sections = once(table.concat({ row.id, row.v, box.q or "\0", box.folder and "folders" or "list" }, "\1"), function()
    local env = around(row)
    env.open = box.open
    return list_for[box.folder and "folders" or "list"](row, box.q, env)
  end)
  local inner = ImGui.GetContentRegionAvail(ctx) - name_w - 40
  box.shown = sections
  for _, s in ipairs(sections) do
    if s.says then s.high = math.ceil(select(2, ImGui.CalcTextSize(ctx, s.says, nil, nil, false, inner)) / 18) end
    lines = lines + (s.title and 1 or 0) + (s.high or 0) + (s.rest and 1 or 0) + #(s.gives or {}) + #(s.items or {})
    for _, x in ipairs(s.items or {}) do items[#items + 1], s.tree = x, s.tree or x.path end
  end
  if box.at == 0 and box.q and box.q:find("[^/%s]%s*$") and sections[1] and sections[1].items and not sections[1].can then box.at = 1 end -- something was typed: the first line is the one
  local at, first = box.at, 0
  for i, x in ipairs(items) do if at == 0 and x.on then at, first = i, 1 end end -- the arrow keys go on from the folder that the row has
  if ImGui.IsKeyPressed(ctx, ImGui.Key_DownArrow) then at = math.min(#items, at + 1) box.at, box.moved = at, true end
  if ImGui.IsKeyPressed(ctx, ImGui.Key_UpArrow) then at = math.max(first, at - 1) box.at, box.moved = at, true end
  local pick, marked = enter and items[box.at] or nil, items[at]
  if marked and marked.path and ImGui.IsKeyPressed(ctx, marked.open and ImGui.Key_LeftArrow or ImGui.Key_RightArrow) then box.open[marked.path], news = not marked.open, nil end
  if lines == 0 then if enter then box = nil end return end
  ImGui.SetCursorPosX(ctx, x0 + name_w)
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, K.deep) ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 0, 0)
  if ImGui.BeginChild(ctx, "list", -4, math.min(12.5, lines) * h + 10) then
    ImGui.SetCursorPosY(ctx, 5)
    local width, d, n = ImGui.GetContentRegionAvail(ctx), ImGui.GetWindowDrawList(ctx), 0
    local function row_of(s, color, f, right, right_color, left)
      local x, y = ImGui.GetCursorScreenPos(ctx)
      local rw = right and right ~= "" and math.min(ImGui.CalcTextSize(ctx, right), width * .6) or 0
      local room = width - (rw > 0 and rw + 20 or 10)
      left = left or 10
      if f == mono then ImGui.PushFont(ctx, mono) s = short(s, room - left) ImGui.PopFont(ctx) end
      ImGui.DrawList_PushClipRect(d, x, y, x + room, y + h, true)
      ImGui.DrawList_AddTextEx(d, f or font, 14, x + left, middle(y, h) + (f == mono and 3 or 0), color, s)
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
        row_of(g.n ~= "" and g.n or "(no name)", K.text, mono, kind(row).names and g.s and (g.s == "new" and "New" or g.s == "gone" and "removed in FMOD" or g.on and "already on " .. g.on or "in FMOD") or "", g.s == "new" and K.blue or K.grey)
        ImGui.Dummy(ctx, 1, h)
      end
      for _, x in ipairs(s.items or {}) do
        n = n + 1
        local cx, cy = ImGui.GetCursorScreenPos(ctx)
        if n == box.at or x.on and box.at == 0 then ImGui.DrawList_AddRectFilled(d, cx + 3, cy, cx + width - 3, cy + h, K.mark, 3) if box.moved then ImGui.SetScrollHereY(ctx, .5) box.moved = nil end end
        local left = 10 + (x.deep or 0) * 16 + (s.tree and 16 or 0)
        if x.path then -- the arrow opens it, the name takes it
          if ImGui.InvisibleButton(ctx, "Open " .. x.label .. "##" .. n, left - 2, h) then box.open[x.path], box.at, focus, news = not x.open, 0, box, nil end
          arrow(d, cx + left - 17, cy + 4, x.open, ImGui.IsItemHovered(ctx) and K.text or K.dim)
          ImGui.SameLine(ctx, 0, 0)
        end
        if choice(x.label .. "##" .. n, x.path and width - left + 2 or width, h) then pick = x end
        ImGui.SetCursorScreenPos(ctx, cx, cy) -- the text goes over the colour that the line has under the mouse
        if x.folder then icon("folder", cx + left, cy + 2) end
        row_of(x.label, x.new and K.blue or K.text, x.new and bold or nil, x.hint .. (x.at and short(x.at, width * .55 - ImGui.CalcTextSize(ctx, x.hint)) or ""), nil, x.folder and left + 25 or left)
        ImGui.SetCursorScreenPos(ctx, cx, cy + h)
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
    if pick.more then
      local _, name = words.split(row)
      show(row, not box.folder and name or nil)
      focus, go_on = row.id, row.id
    else
      if not box.folder then done(row) end
      box = nil
    end
    edited()
  elseif enter then box = nil end
end

-- m: { t = what it is, n = its name in the list, v = the text for its box when it was found in FMOD, more = the text goes on }
local function add_row(parent, m)
  local row, list = C.row(m.t, m.v or words.rows[m.t].v), parent and parent.rows or C.rows
  local last = list[#list]
  list[#list + 1] = row
  if m.t == "Event" and not m.v and last then row.v = words.join(row, (words.split(last)), row.v) -- next to the last event
  elseif not m.v then done(row) end
  add = nil
  local sheet = above(row)
  if sheet and sheet.t == "sheet" and (kind(row).inst or m.t == "position") then -- on a parameter sheet it needs a place, and only you know which one
    if kind(row).inst then row.rows[1] = C.row("position") row = row.rows[1] else row.v = "" end
  end
  if kind(row).plain or kind(row).inst then -- nothing you have to type
  elseif not m.v or m.more then show(row, m.v and select(2, words.split(row))) focus, go_on = row.id, m.more and row.id or nil end -- found in FMOD: the row is done
  edited()
end

-- Things in FMOD that a new row could name, for the search in + Add: "foot" finds the bus SFX/Footsteps, and Surface its condition
local function existing(list, q)
  local out = {}
  for _, m in ipairs(list) do
    local names, n = words.rows[m.t].names, 0
    local parameter = m.t == "condition"
    if parameter or m.t == "sheet" or names == "bus" or names == "bank" or names == "Event" then
      for _, x in ipairs(C.choices(names) or {}) do if n < 5 and not x.folder and x.n:lower():find(q, 1, true) then
        n = n + 1
        out[#out + 1] = { t = m.t, n = m.n, name = x.n, v = words.join(words.rows[m.t], words.dir(x.n), words.leaf(x.n) .. (parameter and " = " or "")), more = parameter }
      end end
    end
  end
  return out
end

-- Nothing in + Add has this name. Which row has it in its own +?
local function elsewhere(q, target)
  local hosts, found, seen = {}, nil, {}
  local function go(t)
    if seen[t] then return end
    seen[t] = true
    for _, x in ipairs(words.rows[t].add or {}) do
      if not found and words.rows[x].n:lower():find(q, 1, true) then found = x end
      go(x)
    end
  end
  go("Event")
  if not found then return "Nothing found" end
  seen = {}
  local function host(t)
    for _, x in ipairs(words.rows[t].add or {}) do if x == found then
      local n = words.rows[t].inst and "instrument" or words.rows[t].n
      if not seen[n] then seen[n] = true hosts[#hosts + 1] = n end
      if target and target.t == t then found = nil return end
    end end
  end
  local name = words.rows[found].n
  for _, t in ipairs { "Event", "timeline", "sheet", "ActionSheet", "GroupTrack", "SingleSound", "MultiSound", "SoundScatterer", "ProgrammerSound", "LoopRegion" } do if found then host(t) end end
  if not found then return name .. " is there already" end
  return ("%s is in the + of %s %s row"):format(name, hosts[1]:find("^[AEIOUi]") and "an" or "a", table.concat(hosts, " or "))
end

-- The list behind +. For the big button it is everything for the last event, plus another event.
local function add_panel(parent)
  local target, list = parent, {}
  if not parent then for _, x in ipairs(C.rows) do target = x end end
  for i, x in ipairs(target and words.menu(target, (above(target))) or {}) do list[i] = { t = x.t, n = x.n } end
  if not parent then list[#list + 1] = { t = "Event", n = target and "Another Event" or "Event" } end
  local function into(m) return m.t ~= "Event" and target or nil end
  local q, shown = (add.q or ""):lower(), {}
  for _, m in ipairs(list) do if m.n:lower():find(q, 1, true) then shown[#shown + 1] = m end end
  local there, width = q ~= "" and existing(list, q) or {}, ImGui.GetContentRegionAvail(ctx)
  local wide = 0 for _, m in ipairs(list) do wide = math.max(wide, ImGui.CalcTextSize(ctx, m.n) + 40) end
  local columns = math.max(1, (width - 10) // (wide + 6))
  local rows_there = math.min(8, #there)
  local high = rows_there > 0 and rows_there * 25 + 30 or 0
  local lines = math.max(#there == 0 and 1 or 0, math.ceil(#shown / columns))
  ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, 0x333333FF)
  if ImGui.BeginChild(ctx, "add", 0, 52 + high + lines * 34) then
    ImGui.SetCursorPos(ctx, 8, 8)
    ImGui.SetNextItemWidth(ctx, -36)
    if add.fresh then ImGui.SetKeyboardFocusHere(ctx) add.fresh = nil end
    ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, K.deep)
    add.q = select(2, ImGui.InputTextWithHint(ctx, "##q", "Search, also for names in FMOD", add.q or ""))
    local enter = ImGui.IsItemDeactivated(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
    ImGui.PopStyleColor(ctx)
    ImGui.SameLine(ctx, 0, 2)
    local close, pick = small("×", "Close"), nil
    local w = (width - 16 - (columns - 1) * 6) / columns
    for i, m in ipairs(shown) do
      ImGui.SetCursorPos(ctx, 8 + (i - 1) % columns * (w + 6), 44 + (i - 1) // columns * 34)
      ImGui.PushStyleVar(ctx, ImGui.StyleVar_ButtonTextAlign, 0, .5) ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 30, 6)
      local x, y = ImGui.GetCursorScreenPos(ctx)
      if ImGui.Button(ctx, m.n, w, 28) then pick = m end
      icon(words.rows[m.t].icon, x + 7, y + 5)
      ImGui.PopStyleVar(ctx, 2)
    end
    if rows_there > 0 then
      local d, top = ImGui.GetWindowDrawList(ctx), 44 + lines * 34
      ImGui.SetCursorPos(ctx, 14, top) text("In FMOD", K.grey)
      for i = 1, rows_there do
        local m = there[i]
        ImGui.SetCursorPos(ctx, 8, top - 4 + i * 25)
        local x, y = ImGui.GetCursorScreenPos(ctx)
        if choice(m.name .. "##there" .. i, width - 16, 24) then pick = m end
        icon(words.rows[m.t].icon, x + 6, y + 3)
        local w = ImGui.CalcTextSize(ctx, m.n)
        ImGui.DrawList_AddTextEx(d, bold, 14, x + 32, middle(y, 24), K.text, short(m.name, (width - 70 - w) * .92)) -- bold is wider
        ImGui.DrawList_AddText(d, x + width - 26 - w, middle(y, 24), K.grey, m.n)
      end
    end
    if #shown == 0 and #there == 0 then ImGui.SetCursorPos(ctx, 10, 48) fit(elsewhere(q, target), width - 20, K.dim) end
    if enter then pick = pick or shown[1] or there[1] end
    if pick then add_row(into(pick), pick) elseif close or ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then add = nil end
    ImGui.EndChild(ctx) -- only when it was open: in a very small docker it is not
  end
  ImGui.PopStyleColor(ctx)
end

-- The end of a row: what is wrong with it, or what it gives. "3 new", "+ wood", "in FMOD"
local function mark(row)
  local short, why = C.wrong(row)
  if short then return short, K.red, why end
  if kind(row).plain or not C.session or #C.session.files == 0 and not select(2, above(row)) then return end
  if row.t == "only" then return count(row.count or 0, "file"), (row.count or 0) == 0 and K.yellow or K.dim end
  local noun = row.t == "volume" and "curve" or kind(row).n:match("%S+$"):lower()
  if row.whole then return "whole range", K.dim, ("Every sound covers all of %s, so they play together. A Position gives each one its place."):format(words.leaf(row.v)) end
  if row.count == 0 then return "0 " .. words.plural(noun), K.yellow end
  if not kind(row).names and not row.place then return end
  local gives, new = C.gives(row), {}
  if #gives == 0 then return end
  if not C.look or not gives[1].s then if row.v:find("$", 1, true) or #gives > 1 then return count(#gives, noun), K.dim end return end
  local on, gone = nil, {}
  for _, g in ipairs(gives) do
    if g.s == "new" then new[#new + 1] = g.n elseif g.s == "gone" then gone[#gone + 1] = g.n end
    on = on or g.on
  end
  local function names(list) return table.concat(list, ", ", 1, math.min(20, #list)) .. (#list > 20 and ", …" or "") end
  if #new == 0 and on then return #gives > 1 and "other names" or "other name", K.grey, "These sounds are already in this event, on " .. on .. "." end
  if #gone == #gives then return "removed", K.grey, "You removed this in FMOD Studio, so a render does not make it again." end
  if #new == 0 then return #gives > 1 and #gives - #gone .. " in FMOD" or "in FMOD", K.grey, #gone > 0 and "You removed these in FMOD Studio, so a render does not make them again: " .. names(gone) or nil end
  if #new == #gives then return #new > 1 and #new .. " new" or "New", K.blue, #new > 1 and names(new) or nil end
  if row.t == "condition" or row.place then return "+ " .. list_for.some(new), K.blue, names(new) end
  return #new .. " new", K.blue, names(new)
end

-- The folder in front of a name. A click opens the list of folders, and there it can be typed too. Grey: nobody chose it. A bus goes into the
-- master bus, and a parameter is where FMOD has it, or a new one where its event is. Returns its width
local function front(row, x, y, width, tall)
  local folder, name = words.split(row)
  local home, bus, open_here, follows = C.home(row), row.t == "output", box and box.id == row.id and box.folder, not folder
  folder = folder or C.gives(row).folder or home
  local says = folder == "" and bus and words.master or folder
  local shown = short(says, width * .5 - 34, true)
  if shown == "…" then shown = "" end -- no room: only the icon
  local w = open_here and width * .65 or 30 + (shown ~= "" and ImGui.CalcTextSize(ctx, shown) + 4 or 0)
  local d = ImGui.GetWindowDrawList(ctx)
  ImGui.DrawList_AddRectFilled(d, x, y, x + w, y + tall, open_here and K.hover or K.front, 4, ImGui.DrawFlags_RoundCornersLeft)
  icon(bus and "dial" or "folder", x + 6, y + (tall - 18) / 2)
  if open_here then
    ImGui.SetCursorScreenPos(ctx, x + 26, y)
    ImGui.SetNextItemWidth(ctx, w - 26)
    if focus == box then ImGui.SetKeyboardFocusHere(ctx) focus = nil end
    ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 2, (tall - ImGui.GetTextLineHeight(ctx)) / 2) ImGui.PushStyleColor(ctx, ImGui.Col_TextSelectedBg, 0x00000066) ImGui.PushStyleColor(ctx, ImGui.Col_TextDisabled, 0xFFFFFFD0)
    local changed, v = ImGui.InputTextWithHint(ctx, "##folder", bus and "Bus" or "Folder", box.q or folder, ImGui.InputTextFlags_AutoSelectAll)
    ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx, 2)
    if changed then
      box.q, box.at, row.v = v, 0, words.join(row, words.tidy(v):gsub("/$", ""), name)
      edited()
    end
    if ImGui.IsItemDeactivated(ctx) then
      if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then row.v, box = box.was, nil edited()
      elseif ImGui.IsKeyPressed(ctx, ImGui.Key_Tab) then box = nil
      else box.enter = ImGui.IsKeyPressed(ctx, ImGui.Key_Enter) end
    end
  else
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0) ImGui.PushStyleColor(ctx, ImGui.Col_Button, 0) ImGui.PushStyleColor(ctx, ImGui.Col_ButtonHovered, 0xFFFFFF22)
    if ImGui.Button(ctx, bus and "Bus##front" or "Folder##front", w, tall) then U.folder(row) end
    ImGui.PopStyleColor(ctx, 3)
    local over = ImGui.IsItemHovered(ctx)
    if over then ImGui.SetTooltip(ctx, says == "" and words.none or follows and says .. (folder == home and ", same as the event" or ", where it is in FMOD") or says) end
    ImGui.DrawList_AddText(d, x + 28, middle(y, tall), (follows or folder == "") and not over and K.dim or K.text, shown)
  end
  return w
end

local function end_width(full) return math.max(68, math.min(112, full * .16)) end -- of what a row gives, before its + and ×

-- Icon, name, box, and what it gives. Every line above "+ Add" is one of these. While somebody types, the list is under it.
local function line(row, level)
  local full, x0, y0 = ImGui.GetContentRegionAvail(ctx), ImGui.GetCursorPosX(ctx), ImGui.GetCursorPosY(ctx)
  local name_w, right, tall = math.min(256, full * .35), end_width(full) + 24 + 24 + 10, ImGui.GetFrameHeight(ctx)
  local sx, sy = ImGui.GetCursorScreenPos(ctx)
  local near = ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_AllowWhenBlockedByActiveItem) and ImGui.IsMouseHoveringRect(ctx, sx, sy - 2, sx + full, sy + tall + 3)
  if near then ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), sx - 2, sy - 2, sx + full + 2, sy + tall + 3, K.over, 4) end
  ImGui.SetCursorPosX(ctx, x0 + 8 + level * 16)
  put_icon(row.t)
  ImGui.SameLine(ctx, 0, 7) ImGui.AlignTextToFramePadding(ctx)
  fit(kind(row).n, name_w - level * 16 - 36, K.text, bold)
  local at = { x0 = x0, y0 = y0, full = full, name_w = name_w, quiet = near and K.text or 0xACACACFF, top = sy }
  if kind(row).plain then return at end
  ImGui.SameLine(ctx, x0 + name_w)
  local bx, by = ImGui.GetCursorScreenPos(ctx)
  local bw, fw = full - name_w - right, 0
  ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), bx, by, bx + bw, by + tall, K.field, 4)
  ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, 0)
  if words.paths[kind(row).names] then fw = front(row, bx, by, bw, tall) ImGui.SameLine(ctx) end
  local folder, name = words.split(row)
  ImGui.SetCursorScreenPos(ctx, bx + fw, by + 4) -- this font sits higher than the other one, so its text goes 2 lower
  ImGui.PushFont(ctx, mono)
  local pad = (tall - ImGui.GetTextLineHeight(ctx)) / 2 - 2
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 8, pad)
  ImGui.SetNextItemWidth(ctx, bw - fw)
  if focus == row.id then ImGui.SetKeyboardFocusHere(ctx) focus = nil end
  local hint = kind(row).inst and "Name (optional)" or kind(row).names and "Type or choose" or row.t == "crossfade" and "How far into the next sound" or row.place and "Where on this sheet" or "Type a value"
  local fn = moved == row.id and to_name or go_on == row.id and to_end or nil
  local seen = editing == row.id and name or short(name, bw - fw - 16)
  if seen ~= name then ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0) end
  local changed, v = ImGui.InputTextWithHint(ctx, "##v", hint, name, fn and ImGui.InputTextFlags_CallbackAlways or 0, fn)
  local active, left, entered = ImGui.IsItemActive(ctx), ImGui.IsItemDeactivated(ctx), ImGui.IsItemActivated(ctx)
  editing, moved = active and row.id or editing ~= row.id and editing or nil, moved ~= row.id and moved or nil
  if seen ~= name then
    ImGui.PopStyleColor(ctx)
    if entered then go_on = row.id end -- to the end, where it says the most
    if not active then ImGui.DrawList_AddText(ImGui.GetWindowDrawList(ctx), bx + fw + 8, by + 4 + pad, K.text, seen) end
  end
  ImGui.PopStyleVar(ctx) ImGui.PopFont(ctx) ImGui.PopStyleColor(ctx)
  if seen ~= name and not active and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, name) end
  if active and go_on == row.id and not entered and not ImGui.IsMouseDown(ctx, 0) then go_on = nil end
  if entered and not (box and box.id == row.id and not box.folder) then show(row) end
  if changed then
    local into, rest = words.typed(row, v, C.home(row), box and box.own)
    if rest ~= v then -- a folder was typed, and goes to the front
      if active then moved = row.id ImGui.Function_SetValue(to_name, "folder", #v - #rest) end
      if box then box.own = true end
    end
    row.v, typed = words.join(row, into, rest), row.id edited()
    if box and box.id == row.id then box.q, box.at = rest, 0 end
  end
  if left and typed == row.id then
    if ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then row.v, typed = box and box.was or row.v, nil else done(row) end
    edited()
  end
  local open_here = box and box.id == row.id
  local enter = open_here and (box.enter or not box.folder and left and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter))
  if open_here and left and (ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) or ImGui.IsKeyPressed(ctx, ImGui.Key_Tab)) then box, open_here = nil, false end
  local typing = unfinished(row)
  local label, color, more = mark(row)
  if color == K.red and not typing then ImGui.DrawList_AddRect(ImGui.GetWindowDrawList(ctx), bx, by, bx + bw, by + tall, K.red, 4, 0, 1.5) end
  if label and not typing then
    ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, x0 + full - right + 8, y0 - math.max(0, pad - 5)) ImGui.AlignTextToFramePadding(ctx) fit(label, right - 64, color)
    if more and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, more) end
  end
  at.enter, at.top, at.open = enter, by, open_here
  return at
end

local reach -- the lower and upper end of a list that just opened
local function into_view(o, top) -- all of it should be seen, also when its row is at the bottom of the window
  local y = ImGui.GetCursorPosY(ctx)
  if o and o.y ~= y then o.y = y reach = { select(2, ImGui.GetCursorScreenPos(ctx)), top } end
end

local function list_under(row, at) -- after the buttons at the end of the row
  if not at.open or not box then return end
  box.top = at.top
  box.bottom = select(2, ImGui.GetCursorScreenPos(ctx))
  suggestions(row, at.x0, at.name_w, at.enter)
  into_view(box, at.top)
end

local function rows(list, level)
  local remove
  for i, row in ipairs(list) do
    ImGui.PushID(ctx, row.id)
    local at = line(row, level)
    if kind(row).add then
      ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, at.x0 + at.full - 52, at.y0)
      if small("+", "Add to this " .. kind(row).n, at.quiet) then add = not (add and add.id == row.id) and { id = row.id, fresh = true } or nil box = nil C.ask_names() end
    end
    ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, at.x0 + at.full - 27, at.y0)
    if small("×", "Remove", at.quiet) then remove = i end
    list_under(row, at)
    if add and add.id == row.id then add_panel(row) into_view(add, at.top) end
    ImGui.PopID(ctx)
    rows(row.rows, level + 1)
  end
  if remove then table.remove(list, remove) add, box = nil, nil edited() end
end

-- ---------- preview ----------

local function bare(s) return (s:gsub("^[^=]*/", "")) end -- "Player/Surface = grass" without the folder

local function get(n, k) for _, s in ipairs(n.set) do if s.k == k then return s.v end end return 0 end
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
    if s == "gone" and x ~= n then out[#out + 1] = (x.n or words.rows[x.t].n) .. " stays removed" end
    if deep then for _, c in ipairs(x["in"]) do go(c) end end
  end
  go(n)
  return out
end

-- A parameter in words: its labels with the new ones in blue, or its range
local function parameter_words(e, n)
  local _, l = C.state(n)
  local fresh, out = l and l.made and K.blue or K.text, { { words.leaf(n.n) .. ": ", K.dim } }
  local new = {} for _, x in ipairs(l and l.add or {}) do new[x] = true end
  local labels, lo, hi = C.scale(e, n.n)
  for i, x in ipairs(labels or {}) do
    if i > 1 then out[#out + 1] = { ", ", K.dim } end
    if i > 6 and #labels > 7 then out[#out] = { (" and %d more"):format(#labels - 6), K.dim } break end
    out[#out + 1] = { x, new[x] and K.blue or K.text }
  end
  if not labels then
    local range = l and l.set and l.set.range
    if range then out[2] = { range.from .. " → " .. range.to, K.orange }
    elseif (n.needs.from or n.needs.lo) and (not l or l.made) then out[2] = { seconds(lo) .. " to " .. seconds(hi), fresh }
    else out[1] = { "Parameter: ", K.dim } out[2] = { words.leaf(n.n), fresh } end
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
  local marks, loops, chips, sheets, on = {}, {}, {}, { "" }, { [""] = {} } -- on: { track, its instruments there } for the Timeline and every parameter sheet, and the instruments of an Action Sheet
  for _, n in ipairs(e["in"]) do
    if n.t == "GroupTrack" then
      local lists = {}
      for _, m in ipairs(n["in"]) do if words.rows[m.t].inst then
        local s = m.on and m.on.p or ""
        if not on[s] then on[s] = {} sheets[#sheets + 1] = s end
        if not lists[s] then lists[s] = {} table.insert(on[s], { n, lists[s] }) end
        table.insert(lists[s], m)
      end end
      if not next(lists) then table.insert(on[""], { n, {} }) end
    elseif n.t == "ActionSheet" then
      sheets[#sheets + 1], on[n] = n, {}
      for i, m in ipairs(n["in"]) do on[n][i] = { m, { m } } end
    elseif n.t == "LoopRegion" then loops[#loops + 1] = n
    elseif n.t == "parameter" then chips[#chips + 1] = parameter_words(e, n)
    else marks[#marks + 1] = n end
  end
  local state, mine = C.state(e)
  for _, s in ipairs(e.set) do
    local change = mine and mine.set and mine.set[s.k]
    local value = change and state ~= "new" and change.from ~= "" and shown(change.from) .. " → " .. s.v or s.v
    chips[#chips + 1] = { { s.l .. ": ", K.dim }, { value, (state == "new" or change and (change.isNew or change.from == "")) and K.blue or change and K.orange or K.dim } }
  end
  for _, k in ipairs(mine and mine.kept or {}) do chips[#chips + 1] = { { "keeps your " .. k, K.text } } end
  local d, all = ImGui.GetWindowDrawList(ctx), ImGui.GetContentRegionAvail(ctx) - 8
  local side = state and math.min(150, all * .24) or 0 -- what will happen to each line
  local full, head = all - side, math.min(130, all * .22)
  for _, sheet in ipairs(sheets) do
    local lanes, min, max, names, first, last = on[sheet], 0, 0, nil, 0, 0
    local listed = type(sheet) == "table" -- a playlist: nothing has a place on it
    if sheet ~= "" and not listed then names, first, last = C.scale(e, sheet) min, max = first or 0, names and #names or last end -- its labels, or its range
    for _, lane in ipairs(lanes) do for _, m in ipairs(lane[2]) do
      if m.on then
        local a, b, fade, cross = C.spot(m, names, first, last)
        m.x, m.w, m.fades = a, b - a, { fade, cross }
      elseif listed then m.x, m.w = 0, 1
      else m.x, m.w = get(m, "start"), get(m, "length") if m.w == 0 then m.w = 1 end end
      min, max = math.min(min, m.x), math.max(max, m.x + m.w)
    end end
    local logic = sheet == "" and (#marks > 0 or #loops > 0)
    if logic then for _, m in ipairs(marks) do max = math.max(max, get(m, "position")) end for _, m in ipairs(loops) do max = math.max(max, get(m, "position") + get(m, "length")) end end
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
        if not dark and not listed then local v = zero while v < max do if v > min then ImGui.DrawList_AddLine(d, X(v), y, X(v), y + h, K.grid) end v = v + step end end
        ImGui.DrawList_AddLine(d, x0, y, x0 + full, y, K.black)
        ImGui.DrawList_PushClipRect(d, x0, y, x0 + head - 4, y + h, true)
        ImGui.DrawList_AddTextEx(d, bold, 14, x0 + 8, middle(y, h), K.text, name)
        ImGui.DrawList_PopClipRect(d)
      end
      line(sheet == "" and "Timeline" or listed and "Action Sheet" or words.leaf(sheet), 24, true)
      if listed then
        local how = sheet.row and sheet.row.v or ""
        ImGui.DrawList_AddText(d, lane_x + 3, middle(y, 24), K.dim, how) tell({ sheet }, 24)
      end
      local v = zero while not listed and v <= max + 1e-9 do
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
          local a, b = X(get(m, "position")), X(get(m, "position") + get(m, "length"))
          ImGui.DrawList_AddRectFilled(d, a, y + 3, math.max(a + 2, b - 1), y + 21, K.loop, 2)
          local label = m.n or ""
          for _, c in ipairs(m["in"]) do if c.t == "condition" then label = label .. " · " .. bare(c.n) end end
          ImGui.DrawList_PushClipRect(d, a, y, math.max(a + 2, b - 3), y + 24, true) ImGui.DrawList_AddTextEx(d, bold, 13, a + 4, middle(y, 25), K.black, label) ImGui.DrawList_PopClipRect(d)
        end
        y = y + 24
      end
      if #marks > 0 and logic then
        line("Markers", 24, true) tell(marks, 24)
        for _, m in ipairs(marks) do
          local a = X(get(m, "position"))
          ImGui.DrawList_AddLine(d, a, y + 4, a, y + 20, K.marker)
          if #marks < 9 then ImGui.DrawList_AddText(d, a + 3, middle(y, 24), K.text, m.n or "") end
        end
        if #marks >= 9 then local s = count(#marks, "marker") local w = ImGui.CalcTextSize(ctx, s) ImGui.DrawList_AddRectFilled(d, x0 + full - w - 14, y + 2, x0 + full - 2, y + 22, 0x0B0B0BFF) ImGui.DrawList_AddText(d, x0 + full - w - 8, middle(y, 24), K.text, s) end
        y = y + 24
      end
      for i, lane in ipairs(lanes) do
        local t = lane[1]
        if i > 24 then line(("and %d more"):format(#lanes - 24), 24, true) y = y + 24 break end
        line(listed and "" or t.n, 40) tell({ t }, 40)
        local tags, used = {}, lane_x -- used: where the last text of an instrument ends
        for _, m in ipairs(t["in"]) do if m.t == "volume" then
          ImGui.DrawList_AddBezierCubic(d, lane_x, y + 36, lane_x + lane_w * .5, y + 34, lane_x + lane_w * .6, y + 21, x0 + full, y + 20, K.curve, 2)
          tags[#tags + 1] = bare(m.n)
        end end
        for _, m in ipairs(lane[2]) do
          local a, b, col = X(m.x), X(m.x + m.w), COLOR[m.t]
          b = math.max(a + 3, b - 1)
          ImGui.DrawList_AddRectFilled(d, a, y + 3, b, y + 38, shade(col), 3)
          ImGui.DrawList_AddRectFilled(d, a, y + 3, b, y + 19, col, 3)
          ImGui.DrawList_AddRect(d, a, y + 3, b, y + 38, K.black, 3)
          ImGui.DrawList_PushClipRect(d, a, y, b - 2, y + 40, true)
          local tx = (m.on and X(m.x + m.fades[1]) or a) + 5 -- next to the crossfade
          ImGui.DrawList_AddTextEx(d, bold, 13, tx, middle(y + 3, 17), K.black, (m.n or "") ~= "" and m.n or m.files and #m.files == 1 and m.files[1].f:match("([^/]*)%.%w+$") or words.rows[m.t].n) -- as FMOD calls it
          local holds = not m.files and "Placeholder" or #m.files == 1 and "1 sound" or #m.files .. " in playlist"
          ImGui.DrawList_AddTextEx(d, font, 13, tx, middle(y + 19, 20), K.text, holds)
          used = math.max(used, math.min(b, tx + ImGui.CalcTextSize(ctx, holds)))
          ImGui.DrawList_PopClipRect(d)
          for _, c in ipairs(m["in"]) do tags[#tags + 1] = bare(c.n) end
        end
        for _, m in ipairs(lane[2]) do for i, f in ipairs(m.on and m.fades or {}) do if f > 0 then -- crossfades, on top of both sounds
          local from, to = i == 1 and X(m.x) or X(m.x + m.w - f), i == 1 and X(m.x + f) or X(m.x + m.w)
          ImGui.DrawList_AddLine(d, from, y + (i == 1 and 37 or 4), to, y + (i == 1 and 4 or 37), K.black, 1.6)
        end end end
        if #tags > 0 then
          local whole, room = table.concat(tags, ", "), math.max(24, x0 + full - 18 - used)
          local s = whole
          if ImGui.CalcTextSize(ctx, s) > room then -- a narrow window: only the values
            for i, t in ipairs(tags) do tags[i] = t:gsub("^.- = ", "") end
            s = cut(table.concat(tags, ", "), room)
            if ImGui.IsWindowHovered(ctx) and ImGui.IsMouseHoveringRect(ctx, x0, y, x0 + full, y + 40) then ImGui.SetTooltip(ctx, whole) end
          end
          local w = ImGui.CalcTextSize(ctx, s)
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

local function event(e, name, first)
  ImGui.PushID(ctx, e.k)
  local x, y = ImGui.GetCursorScreenPos(ctx)
  local full, h = ImGui.GetContentRegionAvail(ctx), 32
  local is_open = open[e.k] if is_open == nil then is_open = first end
  if not is_open and not ImGui.IsRectVisible(ctx, full, h) then ImGui.Dummy(ctx, full, h) ImGui.PopID(ctx) return end -- scrolled away
  if ImGui.InvisibleButton(ctx, "##open", full, h) then open[e.k] = not is_open end
  local d = ImGui.GetWindowDrawList(ctx)
  ImGui.DrawList_AddRectFilled(d, x, y, x + full, y + h - 1, ImGui.IsItemHovered(ctx) and K.over or K.row)
  arrow(d, x + 6, y + 8, is_open, K.dim)
  icon("event", x + 24, y + 6)
  local label, color = "", K.dim
  local s = C.state(e)
  if s == "ask" then label, color = "Two events have this name", K.red
  elseif s then label, color = STATE[s][1], STATE[s][2] end
  local w = ImGui.CalcTextSize(ctx, label)
  ImGui.DrawList_AddTextEx(d, bold, 14, x + full - w - 14, middle(y, h), color, label)
  ImGui.DrawList_PushClipRect(d, x, y, x + full - w - 24, y + h, true)
  ImGui.DrawList_AddTextEx(d, bold, 14, x + 48, middle(y, h), K.text, name)
  ImGui.DrawList_PopClipRect(d)
  if is_open then ImGui.Dummy(ctx, 1, 4) ImGui.Indent(ctx, 8) timeline(e) ImGui.Unindent(ctx, 8) end
  ImGui.PopID(ctx)
end

-- What you will get, in the folders where it will be, like FMOD's Events browser
local function folders_of()
  local folders, by = {}, {}
  for _, e in ipairs(C.nodes) do
    local _, l = C.state(e)
    local path, name = (l and l.path or e.n):match("^(.-)/?([^/]*)$")
    if not by[path] then by[path] = { path = path } folders[#folders + 1] = by[path] end
    local f = by[path]
    f.new = f.new or l and l.folder
    f[#f + 1] = { e, name }
  end
  return folders
end
local function events()
  local folders, n, most = once("events", folders_of), 0, 1000
  for _, f in ipairs(folders) do
    if n == most then break end
    local deep = (f.path ~= "" or #folders > 1) and 22 or 0 -- events at the top level need no heading
    if deep > 0 then
      local x, y = ImGui.GetCursorScreenPos(ctx)
      local d, full = ImGui.GetWindowDrawList(ctx), ImGui.GetContentRegionAvail(ctx)
      icon("folder", x + 6, y + 4)
      ImGui.DrawList_AddTextEx(d, bold, 14, x + 31, middle(y, 26), K.text, f.path == "" and words.none or f.path)
      if f.new then ImGui.DrawList_AddTextEx(d, bold, 14, x + full - ImGui.CalcTextSize(ctx, "New") - 14, middle(y, 26), K.blue, "New") end
      ImGui.Dummy(ctx, full, 24)
      ImGui.Indent(ctx, deep)
    end
    for _, x in ipairs(f) do
      if n == most then break end
      n = n + 1
      event(x[1], x[2], n == 1)
    end
    if deep > 0 then ImGui.Unindent(ctx, deep) end
  end
  if #C.nodes > n then text(("and %d more events"):format(#C.nodes - n), K.dim) end
end

-- ---------- the window ----------

-- In REAPER's docker or not. ReaImGui remembers it for the next time
local into, place -- the docker to go into, 0 for none, and where the window was before that: { x, y, width, height }
local function dock_button()
  if ImGui.IsWindowDocked(ctx) then
    if small("Undock", "Make it a window of its own", K.dim, 56) then
      r.SetExtState("ReaFMOD", "docker", tostring(ImGui.GetWindowDockID(ctx)), true)
      into = 0
    end
  elseif small("Dock", "Put it into REAPER's docker", K.dim, 56) then
    local x, y = ImGui.GetWindowPos(ctx)
    into, place = math.tointeger(tonumber(r.GetExtState("ReaFMOD", "docker"))) or -1, { x, y, ImGui.GetWindowSize(ctx) }
  end
end
local function go_there() -- before the window is drawn again
  if not into then return end
  ImGui.SetNextWindowDockID(ctx, into)
  if into == 0 and place then ImGui.SetNextWindowPos(ctx, place[1], place[2]) ImGui.SetNextWindowSize(ctx, place[3], place[4])
  elseif into == 0 then -- it was in the docker from the start
    local x, y = ImGui.Viewport_GetCenter(ImGui.GetMainViewport(ctx))
    ImGui.SetNextWindowPos(ctx, x, y, nil, .5, .5) ImGui.SetNextWindowSize(ctx, WIDTH, HEIGHT)
  end
  into = nil
end

-- ---------- a report for GitHub ----------

local form -- the one that is open: { feature = true or nil, title, what, on = { [name of a part] = true }, fresh, sent, key, text, url, over }
local function new_form(feature, title) form = { feature = feature, title = title or "", what = "", on = { Versions = true, Log = not feature or nil }, fresh = true } box, add = nil, nil end

local function help_button()
  local x, y = ImGui.GetCursorScreenPos(ctx)
  if small("Help", nil, K.dim, 44) then ImGui.OpenPopup(ctx, "help") end
  ImGui.SetNextWindowPos(ctx, x + 48, y + 26, nil, 1, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, K.deep) ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 10, 8)
  if ImGui.BeginPopup(ctx, "help") then
    if ImGui.Selectable(ctx, "Tutorials") then open_page(DOCS .. "README.md") end
    if ImGui.Selectable(ctx, "Troubleshooting") then open_page(DOCS .. "help.md") end
    ImGui.Separator(ctx)
    if ImGui.Selectable(ctx, "Report a problem…") then new_form() end
    if ImGui.Selectable(ctx, "Request a feature…") then new_form(true) end
    ImGui.Separator(ctx)
    text("ReaFMOD " .. report.version, K.grey)
    ImGui.EndPopup(ctx)
  end
  ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx)
end

local function draw_form(full)
  local f, room = form, select(2, ImGui.GetContentRegionAvail(ctx))
  local key = table.concat({ f.title, f.what, C.news, #C.log }, "\0")
  for _, p in ipairs(report.parts) do key = key .. (f.on[p.n] and "1" or "0") end
  if f.key ~= key then
    f.key = key
    f.text, f.url, f.over = report.make(f.title, f.what:gsub(" \n", " "):match("^%s*(.-)%s*$"), f.on) -- without the ends of lines that wrap made
  end
  local it = f.feature and "request" or "report"
  local says, color = ("Your %s opens in your browser. Nothing is sent until you submit it there. Issues on GitHub are public and require an account."):format(it), K.dim
  if f.over > 0 then says, color = ("%d characters over GitHub's limit. Shorten the description or attach less."):format(f.over), K.red
  elseif f.sent then says, color = ("Your %s is open in your browser. Submit it on GitHub to send it."):format(it), K.green end
  local foot = math.max(52, 16 + select(2, ImGui.CalcTextSize(ctx, says, nil, nil, false, full - 294)))
  if ImGui.BeginChild(ctx, "form", 0, room - foot) then
    ImGui.Indent(ctx, 10)
    local w = ImGui.GetContentRegionAvail(ctx) - 10
    text(f.feature and "Request a feature" or "Report a problem", K.text, bold)
    ImGui.SetNextItemWidth(ctx, w)
    if f.fresh then ImGui.SetKeyboardFocusHere(ctx) f.fresh = nil end
    f.title = select(2, ImGui.InputTextWithHint(ctx, "##title", "Title", f.title))
    ImGui.Dummy(ctx, 1, 2)
    text(f.feature and "What would you like to do?" or "What happened, and what did you expect?", K.dim)
    ImGui.PushFont(ctx, mono)
    ImGui.Function_SetValue(wrap, "columns", (w - 34) // ImGui.CalcTextSize(ctx, "0"))
    f.what = select(2, ImGui.InputTextMultiline(ctx, "##what", f.what, w, 110, ImGui.InputTextFlags_CallbackEdit, wrap))
    ImGui.PopFont(ctx)
    ImGui.Dummy(ctx, 1, 2)
    text("Attach", K.text, bold)
    for _, p in ipairs(report.parts) do
      local hit, on = ImGui.Checkbox(ctx, p.n, f.on[p.n] or false)
      if hit then f.on[p.n] = on or nil end
      ImGui.SameLine(ctx, 150) ImGui.AlignTextToFramePadding(ctx) fit(p.says, w - 140, K.grey)
    end
    if f.text ~= "" then
      ImGui.Dummy(ctx, 1, 2)
      text("Preview", K.text, bold)
      ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, K.deep)
      if ImGui.BeginChild(ctx, "preview", w, math.max(140, select(2, ImGui.GetContentRegionAvail(ctx)) - 4), ImGui.ChildFlags_Border) then
        ImGui.PushTextWrapPos(ctx, 0) text(f.text:gsub("%*%*([%w ]+)%*%*\n```text\n", "%1\n"):gsub("\n```", ""), K.dim, mono) ImGui.PopTextWrapPos(ctx)
        ImGui.EndChild(ctx)
      end
      ImGui.PopStyleColor(ctx)
    end
    ImGui.Unindent(ctx, 10)
    ImGui.EndChild(ctx)
  end
  ImGui.Dummy(ctx, 1, 2) ImGui.Indent(ctx, 10)
  local y = ImGui.GetCursorPosY(ctx)
  ImGui.PushTextWrapPos(ctx, full - 274) text(says, color) ImGui.PopTextWrapPos(ctx) ImGui.Unindent(ctx, 10)
  ImGui.SetCursorPos(ctx, full - 252, y + 4)
  if ImGui.Button(ctx, f.sent and "Close" or "Cancel", 80, 34) then form = nil end
  ImGui.SameLine(ctx, 0, 8)
  ImGui.BeginDisabled(ctx, f.over > 0 or not f.title:find("%S"))
  if yellow_button("Continue on GitHub", 156) then f.sent = true open_page(f.url) end
  ImGui.EndDisabled(ctx)
end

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
  fit(s, full - 226, ok and K.text or more and K.yellow or K.dim)
  if ok then ImGui.SameLine(ctx, 0, 8) text(more, K.grey) end
  ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, full - 104, top - 4) dock_button()
  ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, full - 44, top - 4)
  help_button()
  if lines > 0 then
    ImGui.SetCursorPosY(ctx, top + h + 5) ImGui.Indent(ctx, 16)
    ImGui.PushTextWrapPos(ctx, full - 10) text(more, K.dim) ImGui.PopTextWrapPos(ctx)
    ImGui.Unindent(ctx, 16)
  end
  ImGui.Unindent(ctx, 10)
  ImGui.SetCursorPosY(ctx, top + h + lines + 14)
  return ok or not more
end

-- The preset that is open, and behind it the list of all of them
local presets, naming -- what the open list shows, and the name somebody types for a new one: { v, fresh }
local function preset_list(width)
  local d = ImGui.GetWindowDrawList(ctx)
  local function line(label, on, hint, w)
    local x, y = ImGui.GetCursorScreenPos(ctx)
    local hit = choice(label, w or width, 24)
    if on then ImGui.DrawList_AddLine(d, x + 7, y + 12, x + 11, y + 16, K.text, 1.8) ImGui.DrawList_AddLine(d, x + 11, y + 16, x + 18, y + 7, K.text, 1.8) end
    local room = width - 34 - (hint and ImGui.CalcTextSize(ctx, hint) + 34 or 0)
    local says = cut(label, room)
    if says ~= label and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, label) end
    ImGui.DrawList_AddText(d, x + 26, middle(y, 24), K.text, says)
    if hint then ImGui.DrawList_AddText(d, x + width - 34 - ImGui.CalcTextSize(ctx, hint), middle(y, 24), K.grey, hint) end
    if hit then ImGui.CloseCurrentPopup(ctx) end
    return hit
  end
  local open_one
  if line("No preset", not C.preset) then C.choose(nil) end
  for i, p in ipairs(presets) do
    ImGui.PushID(ctx, i)
    if p.open then open_one = p end
    local other = p.saved and not p.open
    if line(p.n, p.open, not p.saved and "only in this project" or p.differs and "changed in this project" or nil, other and width - 26) then C.choose(p.n) end
    if other then
      local y = ImGui.GetCursorPosY(ctx)
      ImGui.SameLine(ctx, 0, 2) ImGui.SetCursorPosY(ctx, y - 29)
      local hit = small("×", "Delete this preset", K.grey)
      ImGui.SetCursorPosY(ctx, y)
      if hit then
        r.defer(function() if r.MB(("Delete the preset %s?\n\nIt will be gone in all your projects. Nothing changes in FMOD."):format(p.n), "ReaFMOD", 1) == 1 then C.forget(p.n) end end)
        ImGui.CloseCurrentPopup(ctx)
      end
    end
    ImGui.PopID(ctx)
  end
  ImGui.Separator(ctx)
  if line("Save as new preset…") then naming = { v = open_one and not open_one.saved and C.preset or "", fresh = true } end
  if open_one and open_one.saved and open_one.differs and line("Go back to the saved preset") then C.choose(C.preset, true) end
end

local function preset(full)
  local y, tall = ImGui.GetCursorPosY(ctx), ImGui.GetFrameHeight(ctx)
  local left, right = math.min(256, (full - 22) * .35) + 20, math.max(130, end_width(full) + 58) -- like the boxes of the rows, with room for Save
  local w = full - left - right
  ImGui.AlignTextToFramePadding(ctx) text("Preset", K.text, bold)
  ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, left, y)
  ImGui.BeginDisabled(ctx, C.busy)
  if naming then
    ImGui.SetNextItemWidth(ctx, w)
    if naming.fresh then ImGui.SetKeyboardFocusHere(ctx) naming.fresh = nil end
    naming.v = select(2, ImGui.InputTextWithHint(ctx, "##name", "Name of the preset", naming.v))
    local enter, escape = ImGui.IsItemDeactivated(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter), ImGui.IsItemDeactivated(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Escape)
    local name, there = naming.v:match("^%s*(.-)%s*$"), false
    for _, p in ipairs(presets) do there = there or p.saved and p.n == name end
    ImGui.SameLine(ctx, 0, 8)
    ImGui.BeginDisabled(ctx, name == "")
    if ImGui.Button(ctx, there and "Replace" or "Save", 90, 0) or enter and name ~= "" and not there then C.keep(name) naming = nil
    elseif enter then naming.fresh = true end -- only the button replaces a preset
    ImGui.EndDisabled(ctx) ImGui.SameLine(ctx, 0, 4)
    if small("×", "Cancel") or escape then naming = nil end
  else
    local x, sy = ImGui.GetCursorScreenPos(ctx)
    ImGui.PushStyleColor(ctx, ImGui.Col_Text, 0)
    local pressed = ImGui.Button(ctx, "Preset", w, 0)
    ImGui.PopStyleColor(ctx)
    local says = cut(C.preset or "No preset", w - 36)
    if C.preset and says ~= C.preset and ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, C.preset) end
    if pressed then presets = C.presets() if presets then ImGui.OpenPopup(ctx, "presets") end end
    local d = ImGui.GetWindowDrawList(ctx)
    ImGui.DrawList_AddText(d, x + 8, middle(sy, tall), C.preset and K.text or K.grey, says)
    ImGui.DrawList_AddTriangleFilled(d, x + w - 20, sy + tall / 2 - 2, x + w - 10, sy + tall / 2 - 2, x + w - 15, sy + tall / 2 + 4, K.dim)
    if C.preset and C.differs() then
      ImGui.SameLine(ctx, 0, 8)
      if ImGui.Button(ctx, "Save", 90, 0) then C.keep(C.preset) end
      if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, ("You changed %s in this project. Save the rows and the render settings for all your projects."):format(C.preset)) end
    end
    ImGui.SetNextWindowPos(ctx, x, sy + tall + 2)
    ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, K.deep) ImGui.PushStyleVar(ctx, ImGui.StyleVar_WindowPadding, 4, 5)
    if ImGui.BeginPopup(ctx, "presets") then preset_list(math.max(w, 314) - 8) ImGui.EndPopup(ctx) end
    ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx)
  end
  ImGui.EndDisabled(ctx)
  ImGui.SetCursorPosY(ctx, y + tall + 8)
end

local function notes()
  local seen, out = {}, {}
  local function note(s, color) if not seen[s] then seen[s] = true out[#out + 1] = { s, color } end end
  plan.each(C.rows, function(row) -- not about a text that somebody is typing, or that has changed since
    local _, why = C.wrong(row)
    if why and unfinished(row) then seen[why] = true elseif row.bad and row.read ~= row.v then seen[row.why] = true end
  end)
  for _, s in ipairs(C.problems or {}) do note(s, K.red) end
  if C.status and C.status.bad then for _, s in ipairs(C.result and C.result.problems or {}) do note(s, K.red) end end
  if C.look then
    for _, s in ipairs(C.look.problems or {}) do note(s, K.red) end
    local by, order = {}, {}
    for _, x in ipairs(C.look.shared or {}) do if not by[x[2]] then by[x[2]] = true order[#order + 1] = x[2] end end
    if #order > 0 then note(("These files are also used by %s%s, which will get the new audio too."):format(table.concat(order, ", ", 1, math.min(3, #order)), #order > 3 and (" and %d more events"):format(#order - 3) or ""), K.yellow) end
    for _, e in ipairs(C.nodes) do for _, n in ipairs(e["in"]) do
      local _, l = C.state(n)
      if l and l.used and #l.used > 0 then
        local w = l.add and (#l.add == 1 and "a new label" or "new labels") or "a change"
        note(("%s gets %s. It is also used by %s."):format(words.leaf(n.n), w, #l.used > 3 and ("%s, %s and %d more events"):format(l.used[1], l.used[2], #l.used - 2) or table.concat(l.used, ", ")), K.yellow)
      end
    end end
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
  return once("expect", C.expect), K.text
end

local function body()
  local full = ImGui.GetContentRegionAvail(ctx)
  local there = connection()
  if form then return draw_form(full) end
  ImGui.Indent(ctx, 10) preset(full) ImGui.Unindent(ctx, 10)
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
  ImGui.BeginDisabled(ctx, C.busy)
  if ImGui.Button(ctx, "Render settings…", 130, 0) then r.defer(function() r.Main_OnCommand(40015, 0) end) end
  ImGui.EndDisabled(ctx)
  ImGui.Unindent(ctx, 10) ImGui.Dummy(ctx, 1, 4)

  local room = select(2, ImGui.GetContentRegionAvail(ctx))
  local list = box and notes() or once("notes", notes) -- somebody is typing: a row that is not finished says nothing yet
  local line, color = summary()
  local mistake = C.status and C.status.text:match("^Something went wrong in ReaFMOD: ([^\n]*)")
  local right = mistake and 250 or 158 -- the buttons at the bottom
  local foot = math.max(52, 16 + select(2, ImGui.CalcTextSize(ctx, line, nil, nil, false, full - right - 32))) + math.min(4, #list) * ImGui.GetTextLineHeightWithSpacing(ctx)
  if ImGui.BeginChild(ctx, "scroll", 0, room - foot) then
    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, K.row) ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 6, 5)
    if ImGui.BeginChild(ctx, "rows", 0, 0, ImGui.ChildFlags_AutoResizeY and (ImGui.ChildFlags_Border | ImGui.ChildFlags_AutoResizeY) or 0) then
      ImGui.BeginDisabled(ctx, C.busy)
      rows(C.rows, 0)
      if add and add.id == 0 then add_panel(nil) into_view(add)
      elseif ImGui.Button(ctx, "+ Add", -1, 30) then add, box = { id = 0, fresh = true }, nil C.ask_names() end
      ImGui.EndDisabled(ctx)
      ImGui.EndChild(ctx)
    end
    ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx)
    if reach then
      local top = select(2, ImGui.GetWindowPos(ctx))
      local down = math.min(reach[1] + 6 - top - ImGui.GetWindowHeight(ctx), (reach[2] or math.huge) - top - 4)
      if down > 0 then ImGui.SetScrollY(ctx, ImGui.GetScrollY(ctx) + down) end
      reach = nil
    end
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

  ImGui.Indent(ctx, 10)
  for i = 1, #list > 4 and 3 or #list do fit(list[i][1], full - 20, list[i][2]) end
  if #list > 4 then
    text(("and %d more"):format(#list - 3), K.dim)
    if ImGui.IsItemHovered(ctx) then
      local more = {} for i = 4, #list do more[i - 3] = list[i][1] end
      ImGui.SetTooltip(ctx, table.concat(more, "\n", 1, math.min(20, #more)))
    end
  end
  ImGui.Unindent(ctx, 10)
  ImGui.Dummy(ctx, 1, 2) ImGui.Indent(ctx, 10)
  local fy = ImGui.GetCursorPosY(ctx)
  ImGui.PushTextWrapPos(ctx, full - right - 22) ImGui.SetCursorPosY(ctx, fy + 2) text(line, color) ImGui.PopTextWrapPos(ctx)
  ImGui.Unindent(ctx, 10)
  ImGui.SetCursorPos(ctx, full - right, fy)
  if mistake then
    if ImGui.Button(ctx, "Report…", 84, 34) then new_form(nil, mistake) end
    ImGui.SameLine(ctx, 0, 8)
  end
  local ready = C.can_render()
  ImGui.BeginDisabled(ctx, not ready)
  if yellow_button("Render to FMOD", 150) then if C.unsaved then C.save() end C.render() end
  ImGui.EndDisabled(ctx)
end

local shown_rows, was_over, was_front -- the rows in the last picture, and if the mouse and the keyboard were in the window then
function U.frame()
  if shown_rows ~= C.rows then shown_rows, box, add, naming, focus, go_on, moved, editing, typed = C.rows, nil end -- another project or preset: nothing goes on from the old rows
  ImGui.SetNextWindowSize(ctx, WIDTH, HEIGHT, ImGui.Cond_FirstUseEver)
  go_there()
  ImGui.SetNextWindowSizeConstraints(ctx, 480, 320, 4000, 4000)
  local colors = { { ImGui.Col_WindowBg, K.window }, { ImGui.Col_TitleBg, K.bar }, { ImGui.Col_TitleBgActive, K.bar }, { ImGui.Col_FrameBg, K.field }, { ImGui.Col_FrameBgHovered, 0x303030FF }, { ImGui.Col_FrameBgActive, 0x303030FF }, { ImGui.Col_Button, K.button }, { ImGui.Col_ButtonHovered, 0x3A3A3AFF }, { ImGui.Col_ButtonActive, 0x555555FF }, { ImGui.Col_Border, K.black }, { ImGui.Col_Text, K.text }, { ImGui.Col_TextDisabled, 0x9A9A9AFF }, { ImGui.Col_HeaderHovered, 0x3A3A3AFF }, { ImGui.Col_HeaderActive, 0x555555FF }, { ImGui.Col_ScrollbarBg, 0 }, { ImGui.Col_TextSelectedBg, 0x3F6FA8FF } }
  for _, c in ipairs(colors) do ImGui.PushStyleColor(ctx, c[1], c[2]) end
  local vars = { { ImGui.StyleVar_WindowPadding, 10, 6 }, { ImGui.StyleVar_FramePadding, 8, 5 }, { ImGui.StyleVar_FrameRounding, 4 }, { ImGui.StyleVar_ChildRounding, 5 }, { ImGui.StyleVar_WindowRounding, 7 }, { ImGui.StyleVar_ItemSpacing, 6, 4 }, { ImGui.StyleVar_PopupRounding, 5 } }
  for _, v in ipairs(vars) do ImGui.PushStyleVar(ctx, v[1], v[2], v[3]) end
  ImGui.PushFont(ctx, font)
  local visible, is_open = ImGui.Begin(ctx, "ReaFMOD", true, ImGui.WindowFlags_NoCollapse)
  if visible then
    local over, front = ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_RootAndChildWindows | ImGui.HoveredFlags_AllowWhenBlockedByActiveItem), ImGui.IsWindowFocused(ctx, ImGui.FocusedFlags_RootAndChildWindows)
    if over and not was_over or front and not was_front then C.again() end
    was_over, was_front = over, front
    body()
    ImGui.End(ctx)
  end
  ImGui.PopFont(ctx)
  ImGui.PopStyleVar(ctx, #vars) ImGui.PopStyleColor(ctx, #colors)
  if C.unsaved and (not is_open or r.time_precise() - dirty_at > .6) then C.save() end
  return is_open
end

return U
