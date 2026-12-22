-- Frost Mage Suite: the seven Frost Suite boxes in one addon. This file is the shared layer every module uses: one module
-- registry, one event frame, one timer guard, one saved-variables table (FrostMageSuiteDB) and the /frost commands.
-- The dock, glow rule and sounds come from Libs/FrostSuite (FrostSuite-1.0, the same copy the standalone addons embed), so a
-- box looks and behaves the same whether it comes from this addon or from its standalone addon.
-- Standalone coexistence: while the standalone addon of a module is loaded (ConeOfPlenty, HoldTheWeather, ...), that module
-- is paused: it registers no events, starts no timers, builds no box and makes no glow, sound or chat line; the standalone
-- keeps its own box and its own SavedVariables. Nothing here reads or writes a standalone's SavedVariables.
-- Written from scratch (MIT).
local ADDON, ns = ...
local C, Core, FS = ns.Compat, ns.Core, ns.FrostSuite
local L = Core.L

local S = { modules = {}, callbacks = {} }
FrostMageSuite = S
ns.Suite = S

-- Panel and /frost status order = the dock order (FS.ADDONS order, which is also the glow priority).
S.ORDER = { "HoldTheWeather", "EightSecondArgument", "ConeOfPlenty", "BarrierReef", "ShatterHappens", "WaterBill", "ScrollCall" }
S.ENABLED, S.DISABLED, S.PAUSED = "enabled", "disabled", "paused_standalone"
S.STATUS_TEXT = { enabled = L["Active"], disabled = L["Off"], paused_standalone = L["Paused - standalone loaded"] }
local SCHEMA = 2
local migrations = {}
-- Schema 2 adds mode (auto/raid/leveling) and HUD toggles. Existing module switches, box settings and dock
-- positions are left untouched so a 1.0.x SavedVariables table keeps every choice.
migrations[2] = function(saved)
  saved = type(saved) == "table" and saved or {}
  if saved.mode ~= "raid" and saved.mode ~= "leveling" and saved.mode ~= "auto" then saved.mode = "auto" end
  saved.hud = type(saved.hud) == "table" and saved.hud or {}
  return saved
end
local db                -- FrostMageSuiteDB after ADDON_LOADED
local evFrame           -- the one frame every module's events arrive on
local panelHandler

local function say(msg) Core.Print(msg) end
function S.InCombat() return C.InCombat() end

-- ---------- standalone detection ----------
local function addonLoaded(name)
  local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
  if type(fn) ~= "function" then return false end
  local ok, loaded = pcall(fn, name)
  return ok and loaded == true
end

-- ---------- registry ----------
-- def = { name, desc, impl, EVENTS = { "EVENT", ... }, UNITS = { EVENT = { "player", ... } }, handlers = { EVENT = fn },
--         attach = function(store) (build the box, read settings), detach = function() (clear in-flight state),
--         gate = function() -> false to skip events (a preview owns the box), required = {...}, optional = {...},
--         debugLines = function() -> { lines } }
function S.RegisterModule(id, def)
  assert(type(id) == "string" and FS.ADDONS[id], "Frost Mage Suite: unknown module " .. tostring(id))
  assert(not S.modules[id], "Frost Mage Suite: module registered twice: " .. id)
  local spec = FS.ADDONS[id]
  local name = def.name or id
  local alias = name:gsub("(%a)%a*%s*", "%1"):lower()   -- "Cone of Plenty" -> "cop"
  S.modules[id] = { id = id, def = def, name = name, desc = def.desc or "", cmd = spec.cmd, alias = alias, icon = spec.icon,
    standalone = id, running = false, epoch = 0 }
  return S.modules[id]
end
function S.Module(id) local m = S.modules[id]; return m and m.def.impl end

-- "cone", "Cone of Plenty", "coneofplenty", "cop", "ConeOfPlenty" -> "ConeOfPlenty"
local function squash(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
function S.Resolve(name)
  local q = squash(name)
  if q == "" then return nil end
  for _, id in ipairs(S.ORDER) do
    local m = S.modules[id]
    if m and (q == squash(id) or q == squash(m.name) or q == m.cmd or q == m.alias) then return id end
  end
  return nil
end

-- ---------- state ----------
function S.IsEnabled(id)
  id = S.Resolve(id)
  if not id then return false end
  local mods = db and db.modules
  return not (type(mods) == "table" and mods[id] == false)
end
function S.IsPausedByStandalone(id)
  id = S.Resolve(id)
  return id ~= nil and addonLoaded(S.modules[id].standalone)
end
function S.GetModuleStatus(id)
  id = S.Resolve(id)
  if not id then return nil end
  if S.IsPausedByStandalone(id) then return S.PAUSED end
  return S.IsEnabled(id) and S.ENABLED or S.DISABLED
end
function S.IsRunning(id) local m = S.modules[S.Resolve(id) or ""]; return m ~= nil and m.running end
function S.ListModules()
  local out = {}
  for i, id in ipairs(S.ORDER) do
    local m = S.modules[id]
    if m then
      local status = S.GetModuleStatus(id)
      out[#out + 1] = { id = id, order = i, name = m.name, desc = m.desc, cmd = m.cmd, alias = m.alias, icon = m.icon,
        status = status, statusText = S.STATUS_TEXT[status], enabled = S.IsEnabled(id), running = m.running,
        pausedByStandalone = status == S.PAUSED, standaloneAddon = m.standalone, pending = m.pending == true }
    end
  end
  return out
end
function S.CountActive()
  local n, total = 0, 0
  for _, m in ipairs(S.ListModules()) do total = total + 1; if m.status == S.ENABLED then n = n + 1 end end
  return n, total
end

-- UI hook: fn(id, status) after a module changes state (toggle, pause, reset; id is nil for "all of them").
function S.RegisterCallback(fn) if type(fn) == "function" then S.callbacks[#S.callbacks + 1] = fn end end
function S.UnregisterCallback(fn) for i = #S.callbacks, 1, -1 do if S.callbacks[i] == fn then table.remove(S.callbacks, i) end end end
local function notify(id)
  for _, fn in ipairs(S.callbacks) do Core.SafeCall("callback", fn, id, id and S.GetModuleStatus(id)) end
end

-- ---------- events: one frame, registered only for what running modules need ----------
local function has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end
function S.RefreshEvents()
  if not evFrame then return end
  local want, units = {}, {}
  for _, id in ipairs(S.ORDER) do
    local m = S.modules[id]
    if m and m.running then
      for _, e in ipairs(m.def.EVENTS or {}) do
        want[e] = true
        local u = m.def.UNITS and m.def.UNITS[e]
        if u and units[e] ~= false then
          units[e] = units[e] or {}
          for _, x in ipairs(u) do if not has(units[e], x) then units[e][#units[e] + 1] = x end end
        else
          units[e] = false   -- a module that wants every unit
        end
      end
    end
  end
  for e in pairs(S.registered or {}) do if not want[e] then evFrame:UnregisterEvent(e) end end
  for e in pairs(want) do
    local u = units[e]
    if u and #u <= 2 then evFrame:RegisterUnitEvent(e, u[1], u[2]) else evFrame:RegisterEvent(e) end
  end
  S.registered = want
end
local function dispatch(m, event, ...)
  local h = m.def.handlers and m.def.handlers[event]
  if not h then return end
  local units = m.def.UNITS and m.def.UNITS[event]
  if units and not has(units, (...)) then return end
  if m.def.gate and not m.def.gate() then return end
  Core.SafeCall(m.id .. " " .. event, h, ...)
end
local function onModuleEvent(_, event, ...)
  for _, id in ipairs(S.ORDER) do
    local m = S.modules[id]
    if m and m.running then dispatch(m, event, ...) end
  end
end

-- C_Timer.After for a module: the callback runs only while the module still runs the same session, so turning it off, a
-- standalone taking over, or off-and-on again drops every timer it started before.
function S.Timer(id)
  return function(delay, fn)
    local m = S.modules[id]
    local epoch = m and m.epoch
    C_Timer.After(delay, function()
      local cur = S.modules[id]
      if cur and cur.running and cur.epoch == epoch then Core.SafeCall(id .. " timer", fn) end
    end)
  end
end
-- A tooltip (or other outside callback) that does nothing while the module isn't running.
function S.Guard(id, fn)
  return function(...) if S.IsRunning(id) then return fn(...) end end
end
-- The box's line under /frost debug: this module's own detection lines.
function S.Debugger(id)
  return function()
    local m = S.modules[id]
    local ok, lines = pcall(m.def.debugLines or function() return {} end)
    FS.Print(m.name .. ":")
    for _, l in ipairs(ok and lines or { "debug error: " .. tostring(lines) }) do FS.Print("  " .. tostring(l)) end
  end
end

-- ---------- lifecycle ----------
local function store(id)
  db.config = type(db.config) == "table" and db.config or {}
  local t = type(db.config[id]) == "table" and db.config[id] or {}
  t.settings = type(t.settings) == "table" and t.settings or {}
  db.config[id] = t
  return t
end
-- An off box stays in FrostSuite's dock table (the library has no unregister) but is hidden and takes no slot, and its
-- /frost word says how to turn it back on.
local function offOpts(m)
  return { title = m.name, help = "(" .. L["off"] .. ": /frost on " .. m.cmd .. ")",
    slash = function() say((L["%s is off. Type /frost on %s"]):format(m.name, m.cmd)) end }
end
local function attach(m)
  m.epoch, m.running, m.pending = m.epoch + 1, true, nil
  local ok = Core.SafeCall(m.id .. " attach", m.def.attach, store(m.id))
  m.opts = FS.rows[m.id] and FS.rows[m.id].opts
  if not ok then m.running = false end
  S.RefreshEvents()
  if m.running and S.loggedIn then dispatch(m, "PLAYER_LOGIN") end   -- turned on after login: its login refresh now
end
local function detach(m)
  m.epoch, m.running, m.pending = m.epoch + 1, false, nil
  if m.def.detach then Core.SafeCall(m.id .. " detach", m.def.detach) end
  local r = FS.rows[m.id]
  if r and m.opts and r.opts == m.opts then   -- still our box (a standalone that took the row over keeps it as it is)
    FS.EndFlash(m.id)
    r.opts = offOpts(m)
    FS.State(m.id, "hidden")
  end
  m.opts = nil
  S.RefreshEvents()
end
-- Brings one module in line with its switch and the standalone check. Once the game is running, turning a box on waits for
-- the end of combat (no box is built mid-fight); turning off and pausing happen at once, so nothing ever doubles up.
function S.Apply(id)
  local m = S.modules[id]
  if not (m and db) then return end
  local want = S.IsEnabled(id) and not S.IsPausedByStandalone(id)
  if want and not m.running then
    if S.loggedIn and C.InCombat() then m.pending = true else attach(m) end
  elseif not want then
    m.pending = nil
    if m.running then detach(m) end
  end
end
function S.ApplyAll() for _, id in ipairs(S.ORDER) do S.Apply(id) end end

-- Saved at once (FrostMageSuiteDB.modules[id]); a paused module keeps its switch for when the standalone is gone.
function S.SetEnabled(id, enabled)
  id = S.Resolve(id)
  if not (id and db) then return false end
  db.modules[id] = enabled and true or false
  S.Apply(id)
  notify(id)
  return true
end
-- The panel's All On / All Off: every module that isn't paused by its standalone.
function S.SetAllEnabled(enabled)
  if not db then return false end
  for _, id in ipairs(S.ORDER) do
    if S.modules[id] and not S.IsPausedByStandalone(id) then db.modules[id] = enabled and true or false; S.Apply(id) end
  end
  notify(nil)
  return true
end
-- The panel's Reset Positions: the dock back to its default spot at scale 1.0, locked.
function S.ResetPositions()
  local p = FS.C.DEFAULT_POINT
  FS.SaveSuite({ point = p[1], relPoint = p[2], x = p[3], y = p[4], scale = 1.0, locked = true })
  say(L["boxes moved back to the default spot"])
  return true
end
-- Back to a fresh install: every module on, every module setting at its default, the dock at its default spot.
function S.Reset()
  if C.InCombat() then say(L["Frost Mage Suite waits until combat ends."]); return false end
  for _, id in ipairs(S.ORDER) do local m = S.modules[id]; if m and m.running then detach(m) end end
  db.modules, db.config = {}, {}
  for _, id in ipairs(S.ORDER) do db.modules[id] = true end
  db.mode, db.hud = "auto", {}
  S.ApplyAll()
  FS.ResetPosition()
  if ns.Hud and ns.Hud.Update then ns.Hud.Update() end
  notify(nil)
  return true
end

-- ---------- panel hook (the /frost panel registers here) ----------
function S.RegisterPanelHandler(fn) panelHandler = type(fn) == "function" and fn or nil end
function S.HasPanel() return panelHandler ~= nil end
function S.StatusLines()
  local n, total = S.CountActive()
  local lines = { ("Frost Mage Suite %s: %d/%d %s"):format(Core.Version(), n, total, L["active"]) }
  lines[#lines + 1] = ("  %s: %s (%s)"):format(L["mode"], S.GetMode and S.GetMode() or "auto", S.ResolvedMode and S.ResolvedMode() or "leveling")
  for _, m in ipairs(S.ListModules()) do
    local text = m.statusText
    if m.pausedByStandalone then text = text .. " (" .. m.standaloneAddon .. ")" end
    if m.pending then text = text .. ", " .. L["turns on after combat"] end
    lines[#lines + 1] = ("  %s (/frost %s): %s"):format(m.name, m.cmd, text)
  end
  return lines
end
function S.PrintStatus() for _, l in ipairs(S.StatusLines()) do say(l) end end
function S.OpenPanel()
  if panelHandler and Core.SafeCall("panel", panelHandler) then return true end
  S.PrintStatus()
  say("/frost on|off <box> | status | reset | help")
  return false
end

-- ---------- /frost: the suite's words; every other word goes to the shared FrostSuite router ----------
function S.Help()
  say("/frost: " .. L["the Frost Mage Suite panel (or this status)"])
  say("/frost status | on <box> | off <box> | on all | off all | reset | reset position")
  say("/frost mode auto|raid|leveling | hud on|off")
  say("  " .. L["<box> is a box's name, its /frost word or its initials, e.g. cone, Cone of Plenty or cop"])
  FS.Slash("help")   -- the dock's own words and each box's /frost <word>
end
local function toggle(on, arg)
  if arg == "all" then
    S.SetAllEnabled(on)
    say(on and L["all boxes on (except paused ones)"] or L["all boxes off"])
    return
  end
  local id = S.Resolve(arg)
  if not id then say((L["no box called '%s'. /frost status lists them."]):format(arg)); return end
  local m = S.modules[id]
  S.SetEnabled(id, on)
  local st = S.GetModuleStatus(id)
  if st == S.PAUSED then say((L["%s: the standalone %s addon is loaded, so this copy stays paused."]):format(m.name, m.standalone))
  elseif m.pending then say((L["%s turns on after combat."]):format(m.name))
  else say(m.name .. ": " .. S.STATUS_TEXT[st]) end
end
function S.Slash(msg)
  msg = tostring(msg or "")
  local cmd, rest = msg:lower():match("^%s*(%S*)%s*(.-)%s*$")
  if cmd == "" then S.OpenPanel()
  elseif cmd == "status" then S.PrintStatus()
  elseif cmd == "on" or cmd == "off" then toggle(cmd == "on", rest)
  elseif cmd == "reset" and rest == "position" then FS.Slash("reset")
  elseif cmd == "reset" then if S.Reset() then say(L["Frost Mage Suite reset: every box on, settings and position back to default."]) end
  elseif cmd == "help" then S.Help()
  elseif cmd == "mode" then
    if rest == "" then say((L["mode: %s (%s)"]):format(S.GetMode(), S.ResolvedMode()))
    elseif S.SetMode(rest) then say((L["mode: %s (%s)"]):format(S.GetMode(), S.ResolvedMode()))
    else say("/frost mode auto|raid|leveling") end
  elseif cmd == "hud" then if ns.Hud and ns.Hud.Slash then ns.Hud.Slash(rest) else say("/frost hud on|off") end
  elseif cmd == "debug" then Core.PrintDebug(); FS.Slash("debug"); if ns.Hud and ns.Hud.DebugLines then for _, l in ipairs(ns.Hud.DebugLines()) do say(l) end end
  else FS.Slash(msg) end
end
-- /frost and /frostsuite belong to FrostSuite-1.0 (one registration shared by every Frost Suite addon). The suite answers
-- them and hands every other word to FrostSuite's router; it registers no slash command of its own.
local function claimSlash() SlashCmdList.FROSTSUITE = S.Slash end
claimSlash()

-- ---------- startup ----------
evFrame = CreateFrame("Frame")
evFrame:SetScript("OnEvent", onModuleEvent)
local core = CreateFrame("Frame")
core:RegisterEvent("ADDON_LOADED")
core:RegisterEvent("PLAYER_LOGIN")
core:RegisterEvent("PLAYER_REGEN_ENABLED")
core:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name == ADDON then
      db = Core.Migrate(FrostMageSuiteDB, migrations, SCHEMA)
      FrostMageSuiteDB = db
      db.modules = type(db.modules) == "table" and db.modules or {}
      for _, id in ipairs(S.ORDER) do if db.modules[id] == nil then db.modules[id] = true end end
      db.config = type(db.config) == "table" and db.config or {}
      if db.mode ~= "raid" and db.mode ~= "leveling" and db.mode ~= "auto" then db.mode = "auto" end
      db.hud = type(db.hud) == "table" and db.hud or {}
      S.ApplyAll()
      if ns.Hud and ns.Hud.Update then ns.Hud.Update() end
    elseif db then   -- a standalone loading after us (load on demand): its module pauses at once
      for _, id in ipairs(S.ORDER) do
        local m = S.modules[id]
        if m and m.standalone == name then claimSlash(); S.Apply(id); notify(id) end
      end
    end
  elseif event == "PLAYER_LOGIN" then
    S.loggedIn = true
    claimSlash()   -- in case a newer FrostSuite-1.0 copy registered /frost again after us
    S.ApplyAll()
  elseif event == "PLAYER_REGEN_ENABLED" then
    for _, id in ipairs(S.ORDER) do
      local m = S.modules[id]
      if m and m.pending then S.Apply(id); notify(id) end
    end
  end
end)

function S.DebugLines()
  local lines = S.StatusLines()
  local n = 0
  for _ in pairs(S.registered or {}) do n = n + 1 end
  lines[#lines + 1] = ("events registered: %d, FrostSuite-1.0 r%d"):format(n, FS.minor or 0)
  if ns.Hud and ns.Hud.DebugLines then for _, l in ipairs(ns.Hud.DebugLines()) do lines[#lines + 1] = l end end
  return lines
end

-- Startup self-check over every module's APIs, and one first-run line for the whole suite (Init.lua calls this last).
local function union(field, skip)
  local out, seen = {}, {}
  for k in pairs(skip or {}) do seen[k] = true end
  for _, id in ipairs(S.ORDER) do
    local m = S.modules[id]
    for _, n in ipairs(m and m.def[field] or {}) do if not seen[n] then seen[n] = true; out[#out + 1] = n end end
  end
  return out
end
function S.Setup()
  local required = union("required")
  local req = {}
  for _, n in ipairs(required) do req[n] = true end
  Core.Setup({ cmd = "/frost", required = required, optional = union("optional", req),
    db = function() return db end,
    firstRun = { L["Frost Mage Suite is ready: seven Frost Mage boxes in one addon. /frost opens the panel, /frost off <box> turns one off."] },
    debugLines = S.DebugLines })
end
