-- @noindex
-- FMOD's own words for things its scripting API spells differently. This is only spelling:
-- anything that is not in here still works, and shows FMOD's internal name with spaces.
local W = {}

W.types = {
  GroupTrack = "Audio Track", ReturnTrack = "Return Track", NamedMarker = "Destination Marker", LoopRegion = "Loop Region", ParameterProxy = "Parameter",
  ParameterCondition = "Parameter Condition", EventCondition = "Event Condition", SoundScatterer = "Scatterer Instrument", SnapshotModule = "Snapshot Instrument",
  PluginSound = "Plug-in Instrument", AudioTableSound = "Audio Table Instrument", MixerGroup = "Group Bus", MixerReturn = "Return Bus", MixerVCA = "VCA",
  MixerSend = "Send", ParameterPreset = "Parameter", ThreeEQEffect = "3-EQ", ParamEqEffect = "Parametric EQ", MultibandEqEffect = "Multiband EQ", SFXReverbEffect = "Reverb",
  ITEchoEffect = "IT Echo", PluginEffect = "Plug-in Effect", ProxyEffect = "Preset Effect", LFOModulator = "LFO", ADSRModulator = "AHDSR", RandomizerModulator = "Random", AutopitchModulator = "Autopitch",
}
W.settings = {
  start = "Position", maxVoices = "Max Instances", voiceStealing = "Stealing", triggerCooldown = "Cooldown", isPersistent = "Persistent", maximumDistance = "Max Distance",
  minimumDistance = "Min Distance", dopplerEnabled = "Doppler", dopplerScale = "Doppler Scale", snapshotIntensity = "Intensity", triggerProbability = "Probability",
  triggerProbabilityEnabled = "Probability On", playlistMode = "Playlist Selection Mode", looping = "Loop", isAsync = "Async", isCutoff = "Cut", quantizationInterval = "Quantization Interval",
  minimumTimeDelay = "Min Delay Interval", maximumTimeDelay = "Max Delay Interval", initialValue = "Initial Value", isGlobal = "Global", isReadOnly = "Read-only", isHeld = "Hold Value",
  enumerationLabels = "Labels", parameterType = "Parameter Type",
  root = "Root Pitch", pitchAtMinimum = "Min Pitch", lowGain = "Low", midGain = "Mid", highGain = "High",
}
W.links = { audioFile = "Audio File", placeholder = "Placeholder Asset", referenceableData = "Impulse Response", commandTarget = "Command Target", mixerReturn = "Return Bus", banks = "Bank", output = "Output Bus", parameter = "Parameter Sheet", tags = "Tag", preset = "Preset" }

-- FMOD keeps these in the same list, but they belong to its own window or to profiling
W.hidden = { "^Profiler", "^Sandbox", "^Transition%a+Sound$", "^Transition%a+Curve$", "EffectChain$", "^ControlSurface", "^SnapshotProperty$", "^SnapshotTrack$", "^ActionSheet$", "^Automat", "FadeCurve", "^Playlist", "^PlayPercentage$", "^FadeCurve$", "^MixerBusFader$", "^MixerBusPanner$", "^MasterTrack$", "^Platform$", "^UserProperty$", "Folder$",
  "^EventMixer", "^MixerInput$", "^MixerMaster$", "^SnapshotList$", "^Timeline$", "^MarkerTrack$", "^ParameterProperty$", "^AudioTable$", "^EffectPreset$", "^MixerPort$" }
W.hidden_settings = { "^ui", "^derived", "^isDefault$", "^cursorPosition$", "^name$", "^color$", "^note$", "^timelocked", "^offsetSource$", "^isExposed", "^streaming$", "^nameOfPropertyBeingModulated$", "^isProxyEnabled$" }

-- Shown first under + Add. Everything else is one search away.
W.first = {
  Event = { "GroupTrack", "ParameterCondition", "link:parameter", "NamedMarker", "LoopRegion", "link:output", "link:banks", "MultiSound", "ParameterProxy", "set:start" },
  track = { "crossfade", "ParameterCondition", "link:parameter", "auto:volume", "set:volume", "set:start", "MultiSound", "SoundScatterer", "ProgrammerSound", "ThreeEQEffect", "MixerSend" },
  inst = { "crossfade", "link:parameter", "set:start", "set:volume", "set:pitch", "ParameterCondition", "auto:volume", "set:playlistMode", "set:looping" },
  logic = { "ParameterCondition", "set:triggerProbability", "set:quantizationInterval", "set:position" },
  other = { "set:volume", "set:minimum", "set:maximum", "set:initialValue" },
  -- A Parameter row: at the start, once it has labels, and once it has a range
  parameter = { "set:enumerationLabels", "set:minimum", "set:maximum", "set:initialValue", "set:seekSpeed", "set:isGlobal", "set:isHeld", "set:parameterType", "set:isReadOnly" },
  labeled = { "set:initialValue", "set:isGlobal", "set:isHeld", "set:isReadOnly", "set:seekSpeed" },
  ranged = { "set:minimum", "set:maximum", "set:initialValue", "set:seekSpeed", "set:isGlobal", "set:isHeld", "set:parameterType", "set:isReadOnly" },
}
-- Labels decide the type and the range of a parameter, so these would do nothing next to them
W.decided = { ["set:enumerationLabels"] = { "set:parameterType", "set:minimum", "set:maximum" } }

-- What a new row starts with
W.start = {
  Event = "$region", Snapshot = "$region", GroupTrack = "$track", NamedMarker = "$marker", LoopRegion = "$region", TransitionRegion = "$region", TempoMarker = "$tempo",
  ["set:start"] = "$position", ["auto:volume"] = "$track_Volume", only = "*",
  EventSound = "", SnapshotModule = "", MixerSend = "", ProxyEffect = "", PluginEffect = "", PluginSound = "", ParameterProxy = "", ParameterCondition = "",
  LFOModulator = "Volume", ADSRModulator = "Volume", RandomizerModulator = "Pitch", AutopitchModulator = "Pitch", SeekModulator = "Volume", SidechainModulator = "Volume", SpectralSidechainModulator = "Volume",
}

local function spaced(s)
  s = s:gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2")
  return s:sub(1, 1):upper() .. s:sub(2)
end

local function hidden(list, s) for _, p in ipairs(list) do if s:find(p) then return true end end return false end

function W.type(t)
  if W.types[t] then return W.types[t] end
  local a = t:match("^(.+)Sound$") if a then return spaced(a) .. " Instrument" end
  a = t:match("^(.+)Effect$") or t:match("^(.+)Modulator$")
  return spaced(a or t)
end
function W.setting(k) return W.settings[k] or spaced(k) end
-- The other way around: "Probability" is triggerProbability. One word can be several settings: Intensity of an event
-- is snapshotIntensity, and that of a Snapshot Instrument is intensity.
function W.keys(name)
  local out = {}
  for k, n in pairs(W.settings) do if n:lower() == name:lower() then out[#out + 1] = k end end
  table.sort(out)
  table.insert(out, 1, name)
  return out
end

function W.name(t)
  local kind, key = t:match("^(%a+):(.+)$")
  if t == "only" then return "Only files named" end
  if t == "crossfade" then return "Crossfade" end
  if kind == "set" then return W.setting(key) end
  if kind == "link" then return W.links[key] or spaced(key) end
  if kind == "auto" then return W.setting(key) .. " Automation" end
  return W.type(t)
end

function W.plural(w) return w .. (w:find("s$") and "es" or "s") end
function W.count(n, w) return n .. " " .. (n == 1 and w or W.plural(w)) end
-- "2 new events, 1 new Group Bus". list holds { t = type, l = label }
function W.tally(list, before)
  local by, order = {}, {}
  for _, x in ipairs(list) do
    local w = x.t == "Event" and "event" or x.l or W.type(x.t)
    if not by[w] then by[w] = 0 table.insert(order, x.t == "Event" and 1 or #order + 1, w) end
    by[w] = by[w] + 1
  end
  for i, w in ipairs(order) do order[i] = W.count(by[w], before .. w) end
  return table.concat(order, ", ")
end

-- The + Add list for one kind of row, from what FMOD said (see menu() in fmod.js).
-- rows is what the row already has: a setting is there once, so it is not offered again.
function W.menu(type, kind, menu, rows)
  local all, seen, has, off = {}, {}, {}, {}
  local sheet = false
  for _, c in ipairs(rows or {}) do
    has[c.t] = true
    if c.t:find("^set:") or c.t:find("^link:") or c.t == "crossfade" then off[c.t] = true end
    sheet = sheet or c.t == "link:parameter" and c.v and c.v:find("=", 1, true) ~= nil
    for _, t in ipairs(W.decided[c.t] or {}) do off[t] = true end
  end
  local function add(t, to)
    if off[t] then return end
    local n = W.name(t)
    if not seen[n] then seen[n] = true all[#all + 1] = { t = t, n = n, to = to } end
  end
  for _, t in ipairs(menu.inside or {}) do if not hidden(W.hidden, t) then add(t) end end
  for _, l in ipairs(menu.links or {}) do add("link:" .. l[1], l[2]) end
  for _, s in ipairs(menu.set or {}) do if not hidden(W.hidden_settings, s[1]) then add("set:" .. s[1]) end end
  if type == "Event" or kind == "track" then add("set:start") add("ParameterCondition") add("link:parameter", "Parameter") end -- for all instruments in it
  if sheet then add("crossfade") end
  if type ~= "" and kind ~= "logic" then add("only") end
  for _, s in ipairs(menu.set or {}) do if s[4] == true and not hidden(W.hidden_settings, s[1]) then add("auto:" .. s[1]) end end
  local first = W.first[type] or W.first[kind] or W.first.other
  if W.type(type) == "Parameter" then first = has["set:enumerationLabels"] and W.first.labeled or (has["set:minimum"] or has["set:maximum"]) and W.first.ranged or W.first.parameter end
  local rank = {}
  for i, t in ipairs(first) do rank[t] = i end
  table.sort(all, function(a, b)
    local x, y = rank[a.t] or 99, rank[b.t] or 99
    if x ~= y then return x < y end
    return a.n < b.n
  end)
  return all
end

return W
