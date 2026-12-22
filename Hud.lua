-- Frost Mage Suite HUD: raid cooldowns, out-of-combat prep, leveling freeze/kite cues and a drink reminder.
-- One compact frame, built once at load. Mode Auto / Raid / Leveling picks which lines show. Cooldown labels
-- appear only for spells this Mage actually knows. Secret values are treated as unknown.
-- Never casts, targets or moves. Written from scratch (MIT).
local _, ns = ...
local C, Core, FS, Suite = ns.Compat, ns.Core, ns.FrostSuite, ns.Suite
local L = Core.L

local H = { castUntil = {}, frostUntil = {} }
ns.Hud = H

H.COLD_SNAP = 12472
H.EVOCATION = 12051
H.ICY_VEINS = 425121
H.ICE_BLOCK = 11958
H.COUNTERSPELL = 2139
H.NOVA = { [122] = true, [865] = true, [6131] = true, [10230] = true }
H.CONE = { [120] = true, [8492] = true, [10159] = true, [10160] = true, [10161] = true }
H.FROZEN = { 122, 865, 6131, 10230, 12494 }
H.INTELLECT = { 1459, 1460, 1461, 10156, 10157, 23028 }
H.ARMOR = { 168, 7300, 7301, 7302, 7320, 10219, 10220, 6117, 22782, 22783 }
H.CONJURE_GEM = { [759] = true, [3552] = true, [10053] = true, [10054] = true }
H.GEMS = { 5514, 5513, 8007, 8008 }
H.WATER = { 5350, 2288, 2136, 3772, 8077, 8078, 8079, 231778 }
H.BARRIER = { [11426] = true, [13031] = true, [13032] = true, [13033] = true }
H.CD = {
  { key = "cs", id = H.COLD_SNAP, label = "CS", seconds = 600, talent = true },
  { key = "iv", id = H.ICY_VEINS, label = "IV", seconds = 180, frost = true },
  { key = "ib", id = H.ICE_BLOCK, label = "IB", seconds = 300, frost = true, talent = true },
  { key = "ev", id = H.EVOCATION, label = "Ev", seconds = 480 },
  { key = "kick", id = H.COUNTERSPELL, label = "Kick", seconds = 30 },
}
H.NOVA_CD, H.BARRIER_CD = 25, 30
H.DRINK_MANA = 0.40
H.WIDTH, H.HEIGHT = 240, 52

local frame, head, line1, line2
local ticking = false
local db

local function now() return C.Clock() end
local function mage() return FS.IsMage() end

local function knows(id)
  local SB = C_SpellBook
  if not (SB and type(SB.IsSpellKnown) == "function") then return nil end
  local ok, v = pcall(SB.IsSpellKnown, id)
  if not ok or C.IsSecret(v) then return nil end
  return v == true
end
local function knowsAny(set)
  if type(set) ~= "table" then return knows(set) end
  local unknown = false
  for id in pairs(set) do
    local k = knows(id)
    if k == true then return true end
    if k == nil then unknown = true end
  end
  if unknown then return nil end
  return false
end
-- Show a cooldown when the spell is known, or when the client cannot say (same rule as the boxes).
local function showSpell(id) return knows(id) ~= false end

function H.DB() return db end

local function hud()
  db = db or (Suite and FrostMageSuiteDB)
  if type(db) ~= "table" then return {} end
  db.hud = type(db.hud) == "table" and db.hud or {}
  return db.hud
end

function H.Enabled()
  local t = hud()
  return t.enabled ~= false
end

function H.Flag(name)
  local t = hud()
  return t[name] ~= false
end

function Suite.GetMode()
  local m = FrostMageSuiteDB and FrostMageSuiteDB.mode
  if m == "raid" or m == "leveling" or m == "auto" then return m end
  return "auto"
end

function Suite.ResolvedMode()
  local m = Suite.GetMode()
  if m == "raid" or m == "leveling" then return m end
  local raid = IsInRaid and IsInRaid() == true
  local group = IsInGroup and IsInGroup() == true
  return (raid or group) and "raid" or "leveling"
end

function Suite.SetMode(mode)
  mode = tostring(mode or ""):lower()
  if mode ~= "auto" and mode ~= "raid" and mode ~= "leveling" then return false end
  if not FrostMageSuiteDB then return false end
  FrostMageSuiteDB.mode = mode
  H.Update()
  if ns.Panel and ns.Panel.IsShown and ns.Panel.IsShown() then ns.Panel.Refresh() end
  return true
end

-- ---------- bag counts ----------
local function bagCount(ids)
  local want = {}
  for _, id in ipairs(ids) do want[id] = true end
  local n = 0
  local CC = C_Container
  if CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo then
    for bag = 0, (NUM_BAG_SLOTS or 4) do
      local slots = C.SafeNumber(FS.Call(CC.GetContainerNumSlots, bag)) or 0
      for slot = 1, slots do
        local info = FS.Call(CC.GetContainerItemInfo, bag, slot)
        local id = type(info) == "table" and C.SafeNumber(info.itemID)
        if id and want[id] then n = n + (C.SafeNumber(info.stackCount) or 1) end
      end
    end
    return n
  end
  if C_Item and type(C_Item.GetItemCount) == "function" then
    for _, id in ipairs(ids) do
      local c = C.SafeNumber(FS.Call(C_Item.GetItemCount, id))
      if c then n = n + c end
    end
    return n
  end
  return nil
end
function H.WaterCount() return bagCount(H.WATER) end
function H.GemCount() return bagCount(H.GEMS) end

-- ---------- auras: only when readable ----------
local function auraUp(ids)
  local anyReadable, up = false, false
  for _, id in ipairs(ids) do
    local a, ok = FS.ReadAura("player", id)
    if ok then
      anyReadable = true
      if a then up = true end
    end
  end
  if not anyReadable then return nil end
  return up
end
function H.HasIntellect() return auraUp(H.INTELLECT) end
function H.HasArmor() return auraUp(H.ARMOR) end

function H.TargetFrozen()
  if UnitExists and not UnitExists("target") then return nil end
  local anyReadable, up = false, false
  for _, id in ipairs(H.FROZEN) do
    local a, ok = FS.ReadAura("target", id)
    if ok then
      anyReadable = true
      if a then up = true end
    end
  end
  if not anyReadable then return nil end
  return up
end

function H.BarrierUp()
  local anyReadable, up = false, false
  for id in pairs(H.BARRIER) do
    local a, ok = FS.ReadAura("player", id)
    if ok then
      anyReadable = true
      if a then up = true end
    end
  end
  if up then return true end
  local untilT = H.frostUntil.barrier
  if untilT and now() < untilT then return true end
  if not anyReadable and not untilT then return nil end
  return false
end

-- ---------- cooldowns: client numbers when plain, else the timer from our own cast ----------
local function apiLeft(id)
  local fn = GetSpellCooldown
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, id)
  if not ok then return nil end
  local start, duration
  if type(a) == "table" then
    if C.IsSecret(a) then return nil end
    start, duration = C.SafeNumber(a.startTime), C.SafeNumber(a.duration)
  else
    start, duration = C.SafeNumber(a), C.SafeNumber(b)
  end
  if not (start and duration) then return nil end
  if duration <= 1.6 then return 0 end -- GCD only
  local left = start + duration - now()
  if left < 0 then return 0 end
  return left
end

function H.CdLeft(id, store)
  local api = apiLeft(id)
  if api ~= nil then return api end
  local untilT = store and store[id]
  if not untilT then return 0 end
  local left = untilT - now()
  if left <= 0 then store[id] = nil; return 0 end
  return left
end

local function startCd(id, seconds, frost)
  H.castUntil[id] = now() + seconds
  if frost then H.frostUntil[id] = H.castUntil[id] end
end

function H.OnColdSnap()
  H.castUntil[H.COLD_SNAP] = now() + 600
  for _, spec in ipairs(H.CD) do
    if spec.frost and spec.id ~= H.COLD_SNAP then H.castUntil[spec.id] = nil; H.frostUntil[spec.id] = nil end
  end
  for id in pairs(H.NOVA) do H.frostUntil[id] = nil end
  H.frostUntil.barrier = nil
  H.frostUntil.nova = nil
end

function H.OnCast(spellID)
  if spellID == H.COLD_SNAP then H.OnColdSnap(); return true end
  for _, spec in ipairs(H.CD) do
    if spec.id == spellID then startCd(spellID, spec.seconds, spec.frost); return true end
  end
  if H.NOVA[spellID] then H.frostUntil.nova = now() + H.NOVA_CD; return true end
  if H.BARRIER[spellID] then H.frostUntil.barrier = now() + H.BARRIER_CD; return true end
  return false
end

local function fmt(sec)
  sec = math.ceil(sec or 0)
  if sec <= 0 then return L["ready"] end
  if sec >= 60 then return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end
  return ("%ds"):format(sec)
end

-- Known cooldowns only. Unknown / unlearned spells never appear.
function H.CooldownLine()
  local parts = {}
  for _, spec in ipairs(H.CD) do
    if showSpell(spec.id) then
      parts[#parts + 1] = spec.label .. " " .. fmt(H.CdLeft(spec.id, H.castUntil))
    end
  end
  if knowsAny(H.CONJURE_GEM) ~= false then
    local gems = H.GemCount()
    parts[#parts + 1] = L["Gem"] .. " " .. (gems == nil and "?" or tostring(gems))
  end
  return table.concat(parts, "  ")
end

function H.KnownCooldowns()
  local out = {}
  for _, spec in ipairs(H.CD) do
    if showSpell(spec.id) then out[#out + 1] = spec.key end
  end
  if knowsAny(H.CONJURE_GEM) ~= false then out[#out + 1] = "gem" end
  return out
end

-- ---------- prep / kite / drink ----------
function H.PrepMissing()
  if C.InCombat() then return {} end
  local miss = {}
  local intel = H.HasIntellect()
  if intel == false then miss[#miss + 1] = L["Arcane Intellect"] end
  local armor = H.HasArmor()
  if armor == false then miss[#miss + 1] = L["armor"] end
  if knowsAny(H.CONJURE_GEM) == true then
    local gems = H.GemCount()
    if gems == 0 then miss[#miss + 1] = L["Mana Gem"] end
  end
  return miss
end

function H.PrepLine()
  local miss = H.PrepMissing()
  if #miss == 0 then return nil end
  return L["Missing:"] .. " " .. table.concat(miss, ", ")
end

function H.KiteLine()
  local bits = {}
  local frozen = H.TargetFrozen()
  if frozen == true then bits[#bits + 1] = L["FROZEN"] end
  if knowsAny(H.NOVA) ~= false then
    local novaLeft = H.frostUntil.nova and math.max(0, H.frostUntil.nova - now()) or 0
    if frozen ~= true then bits[#bits + 1] = novaLeft > 0 and (L["Nova"] .. " " .. fmt(novaLeft)) or L["NOVA READY"] end
  end
  if knowsAny(H.CONE) ~= false and frozen == true then bits[#bits + 1] = L["CONE"] end
  if knowsAny(H.BARRIER) ~= false then
    local up = H.BarrierUp()
    if up == false then
      local left = H.frostUntil.barrier and math.max(0, H.frostUntil.barrier - now()) or 0
      bits[#bits + 1] = left > 0 and (L["Barrier"] .. " " .. fmt(left)) or L["BARRIER DOWN"]
    elseif up == true then
      bits[#bits + 1] = L["BARRIER UP"]
    end
  end
  if #bits == 0 then return nil end
  return table.concat(bits, " · ")
end

local function manaFrac()
  if not (UnitPower and UnitPowerMax) then return nil end
  local cur = C.SafeNumber(FS.Call(UnitPower, "player", 0))
  local max = C.SafeNumber(FS.Call(UnitPowerMax, "player", 0))
  if not (cur and max and max > 0) then return nil end
  return cur / max
end
function H.ManaFrac() return manaFrac() end

function H.DrinkLine()
  if C.InCombat() then return nil end
  local water = H.WaterCount()
  local mana = manaFrac()
  local low = mana ~= nil and mana <= H.DRINK_MANA
  if water == nil and not low then return nil end
  local bits = {}
  if water ~= nil then bits[#bits + 1] = (L["Water"] .. " %d"):format(water) end
  if low then bits[#bits + 1] = L["drink"] end
  if water == 0 then bits[#bits + 1] = L["conjure water"] end
  if #bits == 0 then return nil end
  return table.concat(bits, " · ")
end

-- ---------- paint ----------
local function anyCdRunning()
  for _, spec in ipairs(H.CD) do
    if H.CdLeft(spec.id, H.castUntil) > 0 then return true end
  end
  if H.frostUntil.nova and H.frostUntil.nova > now() then return true end
  if H.frostUntil.barrier and H.frostUntil.barrier > now() then return true end
  return false
end

local function schedule()
  if ticking or not frame or not frame:IsShown() then return end
  if not anyCdRunning() then return end
  ticking = true
  C_Timer.After(0.5, function() ticking = false; H.Update() end)
end

function H.Update()
  if not frame then return end
  db = FrostMageSuiteDB
  if not (mage() and H.Enabled()) then frame:Hide(); return end
  local mode = Suite.ResolvedMode()
  local raid = mode == "raid"
  local a, b
  if raid then
    if H.Flag("cds") then a = H.CooldownLine() end
    if H.Flag("prep") then b = H.PrepLine() end
  else
    if H.Flag("kite") then a = H.KiteLine() end
    if H.Flag("drink") then b = H.DrinkLine() end
  end
  if (not a or a == "") and (not b or b == "") then frame:Hide(); return end
  local modeLabel = Suite.GetMode() == "auto" and (L["Auto"] .. " · " .. (raid and L["Raid"] or L["Leveling"]))
    or (raid and L["Raid"] or L["Leveling"])
  head:SetText(modeLabel)
  line1:SetText(a or "")
  line2:SetText(b or "")
  frame:Show()
  H.mode, H.line1, H.line2 = mode, a, b
  schedule()
end

function H.SetEnabled(on)
  hud().enabled = on and true or false
  H.Update()
  return true
end

function H.SetFlag(name, on)
  if name ~= "cds" and name ~= "prep" and name ~= "kite" and name ~= "drink" then return false end
  hud()[name] = on and true or false
  H.Update()
  return true
end

function H.Slash(rest)
  rest = tostring(rest or ""):lower()
  local cmd, arg = rest:match("^(%S*)%s*(.-)$")
  if cmd == "" then
    Core.Print((L["HUD %s, mode %s (%s)"]):format(H.Enabled() and L["on"] or L["off"], Suite.GetMode(), Suite.ResolvedMode()))
    Core.Print("/frost hud on|off | cds on|off | prep on|off | kite on|off | drink on|off")
    return
  end
  if cmd == "on" or cmd == "off" then
    H.SetEnabled(cmd == "on"); Core.Print(L["HUD"] .. " " .. cmd); return
  end
  if (cmd == "cds" or cmd == "prep" or cmd == "kite" or cmd == "drink") and (arg == "on" or arg == "off") then
    H.SetFlag(cmd, arg == "on"); Core.Print(cmd .. " " .. arg); return
  end
  Core.Print("/frost hud on|off | cds on|off | prep on|off | kite on|off | drink on|off")
end

function H.DebugLines()
  return {
    ("mode: %s (saved %s), HUD %s"):format(Suite.ResolvedMode(), Suite.GetMode(), H.Enabled() and "on" or "off"),
    ("cooldowns shown: %s"):format(table.concat(H.KnownCooldowns(), ", ")),
    ("prep: %s"):format(H.PrepLine() or "clear"),
    ("kite: %s"):format(H.KiteLine() or "-"),
    ("drink: %s"):format(H.DrinkLine() or "-"),
  }
end

-- ---------- build once ----------
local function build()
  if frame then return frame end
  frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  frame:SetSize(H.WIDTH, H.HEIGHT)
  frame:SetPoint("TOPLEFT", UIParent, "CENTER", 220, 100)
  frame:SetClampedToScreen(true)
  frame:SetBackdrop({ bgFile = FS.C.BG, edgeFile = FS.C.BORDER, edgeSize = FS.C.EDGE,
    insets = { left = FS.C.INSET, right = FS.C.INSET, top = FS.C.INSET, bottom = FS.C.INSET } })
  frame:SetBackdropColor(0.04, 0.08, 0.16, 0.92)
  frame:SetBackdropBorderColor(0.41, 0.80, 0.94, 1)
  head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  head:SetPoint("TOPLEFT", frame, "TOPLEFT", 9, -6)
  head:SetTextColor(0.75, 0.94, 1.00)
  line1 = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  line1:SetPoint("TOPLEFT", frame, "TOPLEFT", 9, -20)
  line1:SetPoint("RIGHT", frame, "RIGHT", -9, 0)
  line1:SetJustifyH("LEFT"); line1:SetWordWrap(false)
  line2 = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  line2:SetPoint("TOPLEFT", frame, "TOPLEFT", 9, -34)
  line2:SetPoint("RIGHT", frame, "RIGHT", -9, 0)
  line2:SetJustifyH("LEFT"); line2:SetWordWrap(false)
  frame:Hide()
  H.frame, H.head, H.line1fs, H.line2fs = frame, head, line1, line2
  return frame
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("SPELLS_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("UNIT_AURA")
ev:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
ev:RegisterEvent("UNIT_POWER_UPDATE")
ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    if unit == "player" and not C.IsSecret(spellID) then H.OnCast(spellID) end
    H.Update()
    return
  end
  if event == "UNIT_AURA" or event == "UNIT_POWER_UPDATE" then
    if unit == "player" or unit == "target" then H.Update() end
    return
  end
  if event == "PLAYER_LOGIN" then db = FrostMageSuiteDB end
  H.Update()
end)

build()
H.Update()
