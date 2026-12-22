-- Cone of Plenty: a Winter's Chill counter for Frost Mages on WoW: Forever.
-- Frost Mage Suite module: the standalone ConeOfPlenty 1.0.1 logic, unchanged apart from its wiring. Suite.lua owns the events,
-- timers, saved settings (FrostMageSuiteDB.config.ConeOfPlenty) and the pause when the standalone ConeOfPlenty addon is loaded.
-- Written from scratch (MIT).
--
-- Why: Winter's Chill on Forever is a Cone of Cold setup, not a crit debuff. Client tooltip (talent 11180): Frostbolt and
-- Fingers of Frost empowered Ice Lance have a "$m2%" chance to apply Winter's Chill (debuff 12579). $m2 per rank comes from
-- the talent's effect-points curve in the 70862 game data (TraitDefinition 135293 -> TraitDefinitionEffectPoints effect 1 ->
-- Curve 83063: ranks 1-5 = 20/40/60/80/100), so 5/5 = 100% per cast, a miss aside. The tooltip goes on: "increasing the
-- target's damage taken from your next Cone of Cold by 20% and it gains an additional 7% of your spell damage, stacking up to
-- 5 times." The question in the moment is "dump Cone of Cold now, or keep stacking?":
--   SCOOP 3/5   building           CONE NOW   at 5 (or your threshold)           CHANCE ONLY   can't know the stacks
--
-- How it knows the stacks (picked at runtime, never guessed; /frost cone debug prints it, and records whether the debuff on
-- your target was readable out of combat and in combat - the readability test the build brief asked for):
--   "aura":   Winter's Chill on your target can be read right now (never-secret, or the client says it isn't secret).
--             Its applications are the stacks.
--   "casts":  otherwise, only when the talent is 5/5 (100% apply): your own successful Frostbolt casts, and Ice Lance casts
--             made while Fingers of Frost was visibly up (buff read or the game's Ice Lance spell alert), on the current
--             target, capped at 5. Reset on Cone of Cold, target change, or 15 s without a new stack (the debuff's duration,
--             SpellMisc DurationIndex 8 = 15000 ms). Labelled "counting casts": a miss can't be seen.
--   "chance": talent below 5/5 (or its rank can't be read): CHANCE ONLY, no stack count at all.
--   "none":   the client hides your casts and the stacks: the box says so.
-- Spell IDs: SpellName + SkillLineAbility + SpellEffect (11180 triggers 12579), builds 1.60.1.70862 and 70888.
local _, ns = ...
local C, Core, FS, Suite = ns.Compat, ns.Core, ns.FrostSuite, ns.Suite
local L = Core.L

local CP = {}
ns.CP = CP
local KEY = "ConeOfPlenty"
local After = Suite.Timer(KEY) -- C_Timer.After that only fires while this module runs

CP.TALENT, CP.DEBUFF = 11180, 12579
CP.MAX, CP.DEBUFF_SECONDS = 5, 15
CP.CONE = { [120] = 1, [8492] = 2, [10159] = 3, [10160] = 4, [10161] = 5 }
CP.FROSTBOLT = { [116] = 1, [205] = 2, [837] = 3, [7322] = 4, [8406] = 5, [8407] = 6, [8408] = 7, [10179] = 8, [10180] = 9,
  [10181] = 10, [25304] = 11 }
CP.LANCE = { [1312002] = 1, [400640] = 2, [1240044] = 3, [1240045] = 4, [1240046] = 5, [1240047] = 6 }
CP.FINGERS = { 400669, 400670 }
-- Cone of Cold: SpellLevels.BaseLevel 26 (spell 120); Winter's Chill: talent 11180, Talent TierID 5 = level 35 (10 + 5 x 5),
-- build 1.60.1.71037.
CP.NEEDS = { { name = L["Cone of Cold"], level = 26, spells = CP.CONE },
  { name = L["Winter's Chill"], level = 35, spells = { [CP.TALENT] = true }, talent = true } }
CP.DEFAULTS = { threshold = 5 }

local db, settings, row
CP.count, CP.lastStack = 0, nil
CP.rank, CP.maxRank = nil, nil
CP.lit = {}
CP.hiddenEvents, CP.plainCasts = 0, 0
CP.known = true
CP.mode = "chance"
CP.state = "idle"
local gen = 0

local function now() return C.Clock() end
local function hasTarget() return not UnitExists or UnitExists("target") == true end

-- ---------- detection ----------
function CP.CastsHidden()
  if CP.uncertainAt and now() - CP.uncertainAt >= CP.DEBUFF_SECONDS then CP.uncertainAt = nil end
  return CP.uncertainAt ~= nil
end
-- Record the readability test result for the context we're in (only with a target to read).
function CP.RecordReadability(readable)
  if not (db and hasTarget()) then return end
  db.readable = db.readable or {}
  db.readable[C.InCombat() and "combat" or "outOfCombat"] = readable and true or false
end
function CP.EvaluateMode()
  local readable = FS.AuraReadableNow(CP.DEBUFF, "target")
  CP.RecordReadability(readable)
  if readable then CP.mode = "aura"
  elseif CP.rank and CP.maxRank and CP.rank >= CP.maxRank and CP.maxRank > 0 then
    CP.mode = CP.CastsHidden() and "none" or "casts"
  else CP.mode = "chance" end
  return CP.mode
end

function CP.ReadRank()
  if C.InCombat() then return end -- talents only re-read out of combat
  local r, m = FS.TalentRank(CP.TALENT)
  CP.rank, CP.maxRank = r, m
  local talent
  if r == nil then talent = FS.KnowsAny({ [CP.TALENT] = true }) ~= false else talent = r > 0 end
  -- a Mage without Cone of Cold or the talent yet: CP.need names the first one missing (the box says when)
  CP.need = nil
  if FS.IsMage() then CP.need = FS.Missing({ CP.NEEDS[1] }) or ((not talent) and CP.NEEDS[2] or nil) end
  CP.known = FS.IsMage() and CP.need == nil
  if CP.known then FS.Learned(KEY) end
end

function CP.FingersUp()
  for _, id in ipairs(CP.FINGERS) do
    local a, ok = FS.ReadAura("player", id)
    if ok and a then return true end
  end
  if C_SpellActivationOverlay then
    for id in pairs(CP.LANCE) do
      if CP.lit[id] or FS.Call(C_SpellActivationOverlay.IsSpellOverlayed, id) == true then return true end
    end
  end
  return false
end

-- Remaining Winter's Chill duration in seconds, or nil when it can't be known.
function CP.Remain()
  if CP.mode == "aura" then
    if not hasTarget() then return nil end
    local a, ok = FS.ReadAura("target", CP.DEBUFF)
    if not (ok and a) then return nil end
    local exp = FS.AuraField(a, "expirationTime")
    if exp and exp > now() then return exp - now() end
    return nil
  elseif CP.mode == "casts" and CP.lastStack then
    local left = CP.DEBUFF_SECONDS - (now() - CP.lastStack)
    if left > 0 then return left end
  end
  return nil
end

-- Stacks now: a number, or nil when they can't be known.
function CP.Stacks()
  if CP.mode == "aura" then
    if not hasTarget() then return 0 end
    local a, ok = FS.ReadAura("target", CP.DEBUFF)
    if not ok then return nil end
    if not a then return 0 end
    local apps = FS.AuraField(a, "applications")
    if apps == nil then return nil end -- secret or missing: the count is unknown, never a guessed 1
    if apps == 0 then apps = 1 end     -- 0 = a single application on a non-stacked aura
    return math.min(CP.MAX, apps)
  elseif CP.mode == "casts" then
    if CP.lastStack and now() - CP.lastStack > CP.DEBUFF_SECONDS then CP.count, CP.lastStack = 0, nil end
    return CP.count
  end
  return nil
end

-- ---------- state ----------
local function schedule()
  gen = gen + 1
  local mine = gen
  After(1, function() if mine == gen then CP.Update() end end)
end

function CP.Update()
  CP.EvaluateMode()
  local n = CP.Stacks()
  local old = CP.state
  if not CP.known then CP.state = "hidden"
  elseif CP.mode == "none" then CP.state = "none"
  elseif n == nil then CP.state = "chance"
  elseif n >= (settings and settings.threshold or 5) then CP.state = "cone"
  elseif n > 0 then CP.state = "scoop"
  else CP.state = "idle" end
  CP.stacks = n
  CP.remain = CP.Remain()
  if CP.state == "cone" and old ~= "cone" then
    if FS.RequestFlash(KEY, "PULSE") then FS.PlaySound(KEY) end
  end
  if row then CP.Paint() end
  if (CP.mode == "casts" and CP.count > 0) or (CP.mode == "none" and CP.uncertainAt)
    or (CP.remain and CP.remain > 0) then schedule() end
  return CP.state
end

function CP.Paint()
  local s, n = CP.state, CP.stacks
  if s == "hidden" then
    if CP.need then FS.NotYet(KEY, CP.need) else FS.State(KEY, "hidden") end
    return
  end
  FS.ClearLines(KEY)
  local tag = CP.mode == "casts" and L["counting casts"] or ""
  local remain = CP.remain and CP.remain > 0 and (("%d s"):format(math.ceil(CP.remain))) or ""
  if remain ~= "" then tag = tag == "" and remain or (tag .. " · " .. remain) end
  if s == "none" then
    FS.Headline(KEY, ""); FS.Bar(KEY, nil); FS.Status(KEY, L["can't see your casts here"], "Mist"); FS.State(KEY, "idle")
  elseif s == "chance" then
    FS.Headline(KEY, L["CHANCE ONLY"], "Mist"); FS.Bar(KEY, nil)
    FS.Status(KEY, CP.mode == "aura" and L["stack count hidden"] or (CP.rank == nil and L["talent rank hidden"] or ("%d/%d"):format(CP.rank, CP.maxRank or 5)), "Mist")
    FS.State(KEY, C.InCombat() and "active" or "idle")
  elseif s == "cone" then
    FS.Headline(KEY, L["CONE NOW"], "ScoopBlue"); FS.Bar(KEY, 1, "ScoopBlue"); FS.Status(KEY, tag, "Mist"); FS.State(KEY, "active")
  elseif s == "scoop" then
    FS.Headline(KEY, (L["SCOOP %d/%d"]):format(n, CP.MAX), "ScoopBlue"); FS.Bar(KEY, n / CP.MAX, "ScoopBlue")
    FS.Status(KEY, tag, "Mist"); FS.State(KEY, "active")
  else
    FS.Headline(KEY, ""); FS.Bar(KEY, nil)
    local zero = ("0/%d"):format(CP.MAX)
    FS.Status(KEY, tag == "" and zero or (C.InCombat() and tag or (zero .. " · " .. tag)), "Mist")
    FS.State(KEY, C.InCombat() and "active" or "idle")
  end
end

-- ---------- events ----------
function CP.OnSpellcast(unit, _, spellID)
  if unit ~= "player" then return end
  if C.IsSecret(spellID) then
    CP.hiddenEvents = CP.hiddenEvents + 1
    if hasTarget() then CP.count, CP.lastStack, CP.uncertainAt = 0, nil, now() end
    return CP.Update()
  end
  if CP.CONE[spellID] then
    CP.plainCasts = CP.plainCasts + 1
    CP.count, CP.lastStack, CP.uncertainAt = 0, nil, nil
  elseif CP.FROSTBOLT[spellID] or CP.LANCE[spellID] then
    CP.plainCasts = CP.plainCasts + 1
    -- Ice Lance only counts when Fingers of Frost was visibly up as it was cast (FoF-empowered)
    if hasTarget() and (CP.FROSTBOLT[spellID] or CP.FingersUp()) then
      if CP.CastsHidden() then CP.uncertainAt = now()
      elseif CP.mode == "casts" then CP.count, CP.lastStack = math.min(CP.MAX, CP.count + 1), now() end
    end
    if CP.LANCE[spellID] then CP.lit[spellID] = nil end
  else
    return
  end
  CP.Update()
end

function CP.OnTargetChanged() CP.count, CP.lastStack, CP.uncertainAt = 0, nil, nil; CP.Update() end

function CP.OnGlow(show, spellID)
  if C.IsSecret(spellID) or not CP.LANCE[spellID] then return end
  CP.lit[spellID] = show or nil
end

local function yn(v) if v == nil then return "not checked yet" end return v and "yes" or "no" end
function CP.DetectionLines()
  CP.EvaluateMode()
  local r = db and db.readable or {}
  return {
    ("stacks: %s  (aura = Winter's Chill on your target read, casts = counting your casts at 5/5, chance = CHANCE ONLY, none = hidden)"):format(CP.mode),
    ("readability test, Winter's Chill (%d) on your target: out of combat %s, in combat %s"):format(CP.DEBUFF, yn(r.outOfCombat), yn(r.combat)),
    ("  aura secrecy %s (0 = never secret), readable right now: %s, target: %s"):format(tostring(FS.AuraSecrecy(CP.DEBUFF)),
      tostring(FS.AuraReadableNow(CP.DEBUFF, "target")), tostring(hasTarget())),
    ("Winter's Chill talent: %s/%s%s"):format(tostring(CP.rank), tostring(CP.maxRank), CP.rank == nil and " (rank can't be read: CHANCE ONLY)" or ""),
    ("stacks now: %s, remain: %s, counted: %d, threshold: %d, state: %s"):format(tostring(CP.stacks), tostring(CP.remain and math.ceil(CP.remain)), CP.count, settings and settings.threshold or 5, CP.state),
    ("cast events: %d plain, %d hidden; secret restrictions: %s, in combat: %s"):format(CP.plainCasts, CP.hiddenEvents,
      tostring(FS.Restricted()), tostring(C.InCombat())),
  }
end

function CP.Slash(msg)
  local cmd, a = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  if cmd == "at" and tonumber(a) and tonumber(a) >= 1 and tonumber(a) <= 5 then
    settings.threshold = math.floor(tonumber(a)); Core.Print(L["CONE NOW at"] .. " " .. settings.threshold); CP.Update()
  elseif cmd == "sound" and (a == "on" or a == "off") then db.sound = a == "on"; Core.Print(L["sound:"] .. " " .. a)
  elseif cmd == "debug" then for _, l in ipairs(CP.DetectionLines()) do Core.Print(l) end
  else Core.Print("/frost cone at 1-5 | sound on|off | debug") end
end

-- ---------- wiring ----------

-- ---------- wiring: Suite.lua registers these events on its one frame while the module runs ----------
local function refresh() CP.ReadRank(); CP.Update() end
Suite.RegisterModule(KEY, {
  impl = CP, name = L["Cone of Plenty"], desc = L["Counts Winter's Chill stacks for Cone of Cold."],
  EVENTS = { "PLAYER_LOGIN", "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED", "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_AURA" },
  UNITS = { UNIT_SPELLCAST_SUCCEEDED = { "player" }, UNIT_AURA = { "target" } },
  handlers = {
    PLAYER_LOGIN = refresh, SPELLS_CHANGED = refresh, TRAIT_CONFIG_UPDATED = refresh, PLAYER_REGEN_ENABLED = refresh,
    PLAYER_REGEN_DISABLED = function() CP.Update() end,
    PLAYER_TARGET_CHANGED = CP.OnTargetChanged,
    UNIT_AURA = function(unit) if unit == "target" then CP.Update() end end,
    UNIT_SPELLCAST_SUCCEEDED = CP.OnSpellcast,
    SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = function(id) CP.OnGlow(true, id) end,
    SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = function(id) CP.OnGlow(false, id) end,
  },
  attach = function(store)
    db = store
    settings = Core.Settings(db.settings, CP.DEFAULTS)
    row = FS.Register(KEY, db, { title = L["Cone of Plenty"], slash = CP.Slash, help = "at 1-5 | sound on|off | debug",
      debug = Suite.Debugger(KEY), refresh = refresh })
    Core.SafeCall(KEY .. " refresh", refresh)
  end,
  detach = function() CP.count, CP.lastStack, CP.uncertainAt, CP.lit, CP.state = 0, nil, nil, {}, "idle" end,
  required = { "C_Timer.After" },
  optional = { "C_UnitAuras.GetUnitAuraBySpellID", "C_Secrets.HasSecretRestrictions", "C_Secrets.GetSpellAuraSecrecy",
    "C_Secrets.ShouldSpellAuraBeSecret", "C_ClassTalents.GetActiveConfigID", "C_Traits.GetTreeNodes", "C_Traits.GetNodeInfo",
    "C_Traits.GetEntryInfo", "C_Traits.GetDefinitionInfo", "C_SpellActivationOverlay.IsSpellOverlayed", "C_SpellBook.IsSpellKnown" },
  debugLines = function() return CP.DetectionLines() end,
})
