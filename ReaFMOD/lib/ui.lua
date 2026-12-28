-- @noindex
-- The window. It only shows and edits what core.lua holds.
local r = reaper
package.path = r.ImGui_GetBuiltinPath() .. "/?.lua;" .. package.path
local ImGui = require "imgui" "0.9"
local C, words, session = require "core", require "words", require "session"
local U = {}

local ctx = ImGui.CreateContext("ReaFMOD")
local font, bold, mono = ImGui.CreateFont("sans-serif", 14), ImGui.CreateFont("sans-serif", 14, ImGui.FontFlags_Bold), ImGui.CreateFont("monospace", 14)
ImGui.Attach(ctx, font) ImGui.Attach(ctx, bold) ImGui.Attach(ctx, mono)

local K = { -- colours, close to FMOD Studio's own
  window = 0x424846FF, bar = 0x2C302FFF, black = 0x000000FF, row = 0x4D4D4DFF, deep = 0x1B1B1BFF, field = 0x262626FF, line = 0x3B3B3BFF, track = 0x5A5A5AFF, lane = 0x444444FF, grid = 0x3A3A3AFF,
  text = 0xFFFFFFFF, dim = 0xC4C7C6FF, yellow = 0xFCD13AFF, blue = 0x7FD8FFFF, green = 0x4DDC6AFF, red = 0xFF8A7AFF, marker = 0xE2E2E2FF, loop = 0x38A5E8FF, curve = 0xFF4D5EFF, button = 0x191919FF, edge = 0x8D8D8DFF, hover = 0x3F6FA8FF,
}
local COLOR = { SingleSound = 0x3F8CF0FF, MultiSound = 0x37E3B4FF, SoundScatterer = 0x55E42FFF, ProgrammerSound = 0xEE3CB8FF }

local add, open, wild, focus, dirty_at, examples, find = nil, {}, nil, nil, nil, nil, ""

local function dim(color, by) return color & 0xFFFFFF00 | math.floor((color & 0xFF) * by) end
local function shade(color) local function c(s) return math.floor((color >> s & 0xFF) * .34 + 0x2C * .66) << s end return c(24) | c(16) | c(8) | 0xFF end
-- Text in the middle of a line that is h high
local function middle(y, h) return y + (h - ImGui.GetTextLineHeight(ctx)) / 2 end
local count = words.count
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
local function is_setting(row) return row.t == "only" or row.t:find("^%a+:") ~= nil end

local function choice_type(row) -- boxes that name something that is already in FMOD
  if row.t == "folder" then return "folder" end
  if row.to then return row.to end
  if row.t == "ParameterProxy" or row.t == "ParameterCondition" or row.t:find("^auto:") then return "ParameterProxy" end
  local k = (C.types or {})[row.t] or {}
  return k.aims or k.moves and "moves" or nil
end

local function insert(row, s)
  if row.t == "folder" and row.v ~= "" and not row.v:find("[/$]$") then row.v = row.v .. "/" end
  row.v = row.v:find("%$$") and row.v:sub(1, -2) .. s or (is_setting(row) and not row.t:find("^auto:") and row.t ~= "only") and s or row.v .. s
  edited()
end

-- An LFO, AHDSR or Random moves one of the settings of the row it sits in
local function movable(parent)
  local out = {}
  if not parent then return out end
  local menu = C.menu(parent.t)
  if not menu then C.ask_menu(parent.t) return out end
  for _, s in ipairs(menu.set or {}) do if s[4] == true then out[#out + 1] = words.setting(s[1]) end end
  table.sort(out)
  return out
end

local function wildcard_popup(row, parent)
  ImGui.PushStyleColor(ctx, ImGui.Col_PopupBg, K.deep)
  if ImGui.BeginPopup(ctx, "wild" .. row.id) then
    local function item(w, v)
      if ImGui.Selectable(ctx, w .. "##w", false, 0, 330) then insert(row, w) end
      if v then ImGui.SameLine(ctx, 150) ImGui.BeginGroup(ctx) fit(v, 175, K.dim) ImGui.EndGroup(ctx) end
    end
    local t = choice_type(row)
    if t then
      if t ~= "moves" then C.ask_choices(t) end
      local list = t == "moves" and movable(parent) or C.choices(t)
      local function choose(n, label, hint, id)
        if ImGui.Selectable(ctx, label .. "##" .. id, false, 0, 330) then row.v = row.t == "ParameterCondition" and n .. " = " or n edited() end
        if hint then ImGui.SameLine(ctx, 330 - ImGui.CalcTextSize(ctx, hint)) text(hint, K.dim) end
      end
      if t == "folder" then
        local got = list or {} list = got.all
        text("Folders in FMOD", K.dim)
        if got.selected and got.selected ~= "" then choose(got.selected, got.selected, "selected in FMOD", "now") end
        choose("", TOP, nil, "top")
      elseif list then text(#list > 0 and "In FMOD" or "None in FMOD yet", K.dim) end
      if list and #list > 0 then
        if #list > 12 then ImGui.SetNextItemWidth(ctx, 330) find = select(2, ImGui.InputTextWithHint(ctx, "##find", "Search", find)) end
        local seen, n, q = {}, 0, find:lower()
        for i, s in ipairs(list) do if not seen[s] and (q == "" or s:lower():find(q, 1, true)) then
          seen[s], n = true, n + 1
          if n > 20 then text("Search to find more", K.dim) break end
          choose(s, s, nil, "c" .. i)
        end end
      end
      if t == "folder" or list and #list > 0 then ImGui.Separator(ctx) end
    end
    text("Wildcards", K.dim)
    local kind = ((C.types or {})[row.t] or {}).logic
    if row.t == "set:start" then item("$position", "same as in the region") item("$start", "same as in the project") end
    if row.t == "set:length" then item("$length", "length of the file") end
    if row.t == "TempoMarker" then item("$tempo", "REAPER's tempo markers") end
    if kind and row.t ~= "TempoMarker" then
      if kind == "marker" then item("$marker", "every marker") end
      item("$region", "every region")
      item("$regionnumber")
    elseif not kind then for _, e in ipairs(examples or {}) do item(e[1], e[2]) end end
    ImGui.EndPopup(ctx)
  end
  ImGui.PopStyleColor(ctx)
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
  add, focus = nil, row.id
  edited()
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
  local lines = math.max(1, math.ceil(math.min(#shown, limit) / columns))
  if ImGui.BeginChild(ctx, "add", 0, 52 + lines * 34) then
    ImGui.SetCursorPos(ctx, 8, 8)
    ImGui.SetNextItemWidth(ctx, -36)
    if add.fresh then ImGui.SetKeyboardFocusHere(ctx) add.fresh = nil end
    local enter
    ImGui.PushStyleColor(ctx, ImGui.Col_FrameBg, K.deep)
    add.q = select(2, ImGui.InputTextWithHint(ctx, "##q", #list > 0 and "Search for more" or "", add.q or ""))
    enter = ImGui.IsItemDeactivated(ctx) and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
    ImGui.PopStyleColor(ctx)
    ImGui.SameLine(ctx, 0, 2)
    local close = small("×", "Close")
    local w = (width - 16 - (columns - 1) * 6) / columns
    for i = 1, math.min(#shown, limit) do
      local m = shown[i]
      ImGui.SetCursorPos(ctx, 8 + (i - 1) % columns * (w + 6), 44 + (i - 1) // columns * 34)
      ImGui.PushStyleVar(ctx, ImGui.StyleVar_ButtonTextAlign, 0, .5) ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 30, 6)
      local x, y = ImGui.GetCursorScreenPos(ctx)
      if ImGui.Button(ctx, m.n .. "##" .. m.t, w, 28) or (enter and i == 1) then enter = false add_row(m.into, m) end
      icon(icon_kind(m.t), x + 7, y + 5)
      ImGui.PopStyleVar(ctx, 2)
      if not add then break end
    end
    if add and #shown == 0 then
      local why = #list > 0 and "Nothing found" or not C.link() and "Open your project in FMOD Studio first" or nil -- the list itself takes a moment, the very first time
      if why then ImGui.SetCursorPos(ctx, 10, 48) text(why, K.dim) end
    end
    if close or ImGui.IsKeyPressed(ctx, ImGui.Key_Escape) then add = nil end
    ImGui.EndChild(ctx) -- only when it was open: in a very small docker it is not
  end
  ImGui.PopStyleColor(ctx)
end

-- Icon, name, box and the button that helps to fill it. Every line above "+ Add" is one of these.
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
  ImGui.DrawList_AddRectFilled(ImGui.GetWindowDrawList(ctx), bx, by, bx + full - name_w - right, by + tall, K.field, 4) -- the box and its ▾ are one piece
  ImGui.PushFont(ctx, mono)
  local pad = (tall - ImGui.GetTextLineHeight(ctx)) / 2
  ImGui.PushStyleVar(ctx, ImGui.StyleVar_FramePadding, 8, pad)
  ImGui.SetNextItemWidth(ctx, full - name_w - right - 26)
  if focus == row.id then ImGui.SetKeyboardFocusHere(ctx) focus = nil end
  local hint = row.t == "folder" and TOP or choice_type(row) and "Choose…" or is_setting(row) and "Type a value" or "Type a name"
  local changed, v = ImGui.InputTextWithHint(ctx, row.t == "folder" and "##folder" or "##v", hint, row.v)
  ImGui.PopStyleVar(ctx) ImGui.PopFont(ctx)
  if changed then
    if v:find("%$$") and #v > #row.v then wild = row.id end -- typing $ opens the list
    row.v = v edited()
  end
  ImGui.SameLine(ctx, 0, 0)
  ImGui.PushStyleColor(ctx, ImGui.Col_Text, K.dim) ImGui.PushStyleColor(ctx, ImGui.Col_Button, K.field)
  if ImGui.Button(ctx, "▾", 26, tall) or wild == row.id then wild, find = nil, "" examples = session.examples() C.changed() ImGui.OpenPopup(ctx, "wild" .. row.id) end
  ImGui.PopStyleColor(ctx, 2)
  if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, row.t == "folder" and "Choose a folder" or choice_type(row) and "Choose from FMOD, or a wildcard" or "Wildcards") end
  if row.bad then -- the message is at the bottom, this shows which row it is about
    ImGui.DrawList_AddRect(ImGui.GetWindowDrawList(ctx), bx, by, bx + full - name_w - right, by + tall, K.red, 4, 0, 1.5)
  end
  wildcard_popup(row, parent)
  return x0, y0, full, right, pad, near and K.text or 0xACACACFF
end

local function rows(list, level, parent)
  local remove
  for i, row in ipairs(list) do
    ImGui.PushID(ctx, row.id)
    local x0, y0, full, right, pad, quiet = line(row, level, parent)
    if row.count and C.session and #C.session.files > 0 and (row.t == "only" or row.v:find("$", 1, true) or row.t == "Event" and row.count > 1) then
      local label = row.t == "only" and count(row.count, "file") or count(row.count, row.t:find("^auto:") and "curve" or (row.n or row.t):match("%S+$"):lower())
      ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, x0 + full - right + 8, y0 - math.max(0, pad - 5)) ImGui.AlignTextToFramePadding(ctx) fit(label, 104, row.count == 0 and K.yellow or K.dim)
    end
    if not is_setting(row) then
      ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, x0 + full - 52, y0)
      if small("+", "Add to this " .. (row.n or ""), quiet) then add = not (add and add.id == row.id) and { id = row.id, fresh = true } or nil end
    end
    ImGui.SameLine(ctx) ImGui.SetCursorPos(ctx, x0 + full - 27, y0)
    if small("×", "Remove", quiet) then remove = i end
    if add and add.id == row.id then add_panel(row) end
    ImGui.PopID(ctx)
    rows(row.rows, level + 1, row)
  end
  if remove then table.remove(list, remove) add = nil edited() end
end

-- ---------- preview ----------

local function get(n, k) for _, s in ipairs(n.set) do if s.k == k then return s.v, s end end end
local function num(n, k) return tonumber((get(n, k))) end
local function seconds(v) return (("%.3f"):format(v):gsub("0+$", ""):gsub("%.$", "")) end

local function timeline(e)
  local tracks, marks, loops, chips, sheets = {}, {}, {}, {}, { "" }
  for _, n in ipairs(e["in"]) do
    local k = (C.types or {})[n.t] or {}
    if k.track or n.t == "GroupTrack" then tracks[#tracks + 1] = n
    elseif k.logic == "region" or n.t == "LoopRegion" then loops[#loops + 1] = n
    elseif k.logic or n.t == "NamedMarker" then marks[#marks + 1] = n
    else chips[#chips + 1] = (n.l or n.t) .. ": " .. (n.n or "") end
  end
  for _, s in ipairs(e.set) do chips[#chips + 1] = (s.l or s.k) .. ": " .. tostring(s.v) end
  for _, t in ipairs(tracks) do
    t.sheet = ""
    for _, m in ipairs(t["in"]) do local p = get(m, "parameter") if p and tostring(p):lower() ~= "timeline" then t.sheet = tostring(p) local seen for _, x in ipairs(sheets) do seen = seen or x == t.sheet end if not seen then sheets[#sheets + 1] = t.sheet end end end
  end
  local d, full = ImGui.GetWindowDrawList(ctx), ImGui.GetContentRegionAvail(ctx) - 8
  local head = math.min(130, full * .25)
  for _, sheet in ipairs(sheets) do
    local lanes, max = {}, 0
    for _, t in ipairs(tracks) do if t.sheet == sheet then
      lanes[#lanes + 1] = t
      for _, m in ipairs(t["in"]) do if m.files or ((C.types or {})[m.t] or {}).inst then
        m.x = num(m, "start") or 0
        local _, start = get(m, "start")
        local len = num(m, "length") or sheet == "" and 1 or 0
        if start and start.pending and m.position then len = math.max(.01, len - m.x) end
        m.w, m.rest = len, sheet ~= "" and len == 0 -- no length on a parameter sheet: it goes on to the end
        max = math.max(max, m.x + m.w)
      end end
    end end
    if sheet ~= "" then for _, n in ipairs(e["in"]) do if n.t == "ParameterProxy" and n.n == sheet then max = math.max(max, num(n, "maximum") or 0) end end
      for _, t in ipairs(lanes) do for _, m in ipairs(t["in"]) do if m.rest then if max <= m.x then max = m.x > 0 and m.x * 1.25 or 1 end end end end
      for _, t in ipairs(lanes) do for _, m in ipairs(t["in"]) do if m.rest then m.w = max - m.x end end end end
    local logic = sheet == "" and (#marks > 0 or #loops > 0)
    if logic then for _, m in ipairs(marks) do max = math.max(max, num(m, "position") or 0) end for _, m in ipairs(loops) do max = math.max(max, (num(m, "position") or 0) + (num(m, "length") or 0)) end end
    if #lanes > 0 or logic then
      if max <= 0 then max = 1 end
      local step = max / 5
      for _, s in ipairs { .01, .02, .05, .1, .2, .5, 1, 2, 5, 10, 20, 30, 60, 120, 300, 600, 1000, 2000, 5000 } do if max / s <= 6 then step = s break end end
      local x0, y = ImGui.GetCursorScreenPos(ctx)
      local top, lane_x, lane_w = y, x0 + head, full - head
      local function X(v) return lane_x + v / max * lane_w * .97 end
      local function line(name, h, dark)
        ImGui.DrawList_AddRectFilled(d, x0, y, x0 + head, y + h, dark and 0x0B0B0BFF or K.track)
        ImGui.DrawList_AddRectFilled(d, lane_x, y, x0 + full, y + h, dark and 0x0B0B0BFF or K.lane)
        if not dark then local v = step while v < max do ImGui.DrawList_AddLine(d, X(v), y, X(v), y + h, K.grid) v = v + step end end
        ImGui.DrawList_AddLine(d, x0, y, x0 + full, y, K.black)
        ImGui.DrawList_PushClipRect(d, x0, y, x0 + head - 4, y + h, true)
        ImGui.DrawList_AddTextEx(d, bold, 14, x0 + 8, middle(y, h), K.text, name)
        ImGui.DrawList_PopClipRect(d)
      end
      line(sheet == "" and "Timeline" or sheet, 24, true)
      local v = 0 while v <= max + 1e-9 do
        local label = seconds(v)
        if X(v) + 3 + ImGui.CalcTextSize(ctx, label) < x0 + full then ImGui.DrawList_AddText(d, X(v) + 3, middle(y, 24), K.dim, label) end -- never half a number at the edge
        v = v + step
      end
      y = y + 24
      if #loops > 0 and logic then
        line("Loop Regions", 24, true)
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
        line("Markers", 24, true)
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
        line(t.n or "", 40)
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
        end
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
  if #chips > 0 then
    ImGui.PushTextWrapPos(ctx, 0) text(table.concat(chips, "   ·   "), K.dim) ImGui.PopTextWrapPos(ctx)
  end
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
  if state then
    if state.state == "new" then label, color = "New", K.blue
    elseif state.state == "old" then label, color = "New audio", K.dim
    else label, color = e.t == "Event" and "Two events have this name" or "Which one? Type the folder too", K.red end
    if e.t ~= "Event" and state.state == "old" then label = "" end
  end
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
  for _, s in ipairs(C.problems or {}) do note(s, K.red) end
  if C.status and C.status.bad then for _, s in ipairs(C.result and C.result.problems or {}) do note(s, K.red) end end
  if C.look then
    for _, s in ipairs(C.look.problems or {}) do note(s, K.red) end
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
  if not ok then return said and "" or why, K.dim end
  local new, old, t = {}, 0, {}
  for _, n in ipairs(C.nodes) do local x = C.look and C.look.events[n.k] if x and x.state == "new" then new[#new + 1] = n elseif x and x.state == "old" and n.t == "Event" then old = old + 1 end end
  if #new > 0 then t[1] = words.tally(new, "new ") end
  if old > 0 then t[#t + 1] = count(old, "event") .. (old == 1 and " gets" or " get") .. " new audio" end
  return table.concat(t, ", "), K.text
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
  local foot = 52 + math.min(4, #list) * 20
  if ImGui.BeginChild(ctx, "scroll", 0, room - foot) then
    ImGui.PushStyleColor(ctx, ImGui.Col_ChildBg, K.row) ImGui.PushStyleVar(ctx, ImGui.StyleVar_ItemSpacing, 6, 5)
    if ImGui.BeginChild(ctx, "rows", 0, 0, ImGui.ChildFlags_AutoResizeY and (ImGui.ChildFlags_Border | ImGui.ChildFlags_AutoResizeY) or 0) then
      ImGui.PushID(ctx, "folder") line(C.folder, 0) ImGui.PopID(ctx)
      rows(C.rows, 0)
      if add and add.id == 0 then add_panel(nil)
      elseif ImGui.Button(ctx, "+ Add", -1, 30) then add = { id = 0, fresh = true } end
      ImGui.EndChild(ctx)
    end
    ImGui.PopStyleVar(ctx) ImGui.PopStyleColor(ctx)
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
