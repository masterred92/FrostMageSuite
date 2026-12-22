-- Frost Mage Suite: Winter's Chill duration, known-spell cooldown filtering, Auto/Raid/Leveling mode,
-- out-of-combat prep, leveling kite/drink cues, and SavedVariables migration that keeps old settings.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local S = W.S
local check = W.check

-- Mana APIs are optional in the mock client; the HUD nil-guards them, and these tests supply plain numbers.
local mana, manaMax = 1000, 4000
UnitPower = function() return mana end
UnitPowerMax = function() return manaMax end

local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(1)
local Suite, Hud, CP = FrostMageSuite, ns.Hud, ns.Suite.Module("ConeOfPlenty")
local function noErrors(label)
  check(#ns.Core.errors == 0, label .. ": no Lua errors" .. (ns.Core.errors[1] and (" (" .. ns.Core.errors[1].where .. ": " .. ns.Core.errors[1].msg .. ")") or ""))
end

-- 1. Fresh install defaults: schema 2, mode auto, HUD on, existing boxes still on.
check(FrostMageSuiteDB.schema == 2 and FrostMageSuiteDB.mode == "auto" and type(FrostMageSuiteDB.hud) == "table",
  "fresh install: schema 2, mode auto, hud table")
check(Suite.GetMode() == "auto" and Suite.ResolvedMode() == "leveling", "solo Auto resolves to leveling")
check(Hud.Enabled() and Hud.frame ~= nil, "HUD built and on by default")

-- 2. Mode switching: slash, panel, Auto follows group state.
W.prints = {}
W.slash("/frost", "mode raid")
check(Suite.GetMode() == "raid" and Suite.ResolvedMode() == "raid" and FrostMageSuiteDB.mode == "raid", "/frost mode raid")
W.slash("/frost", "mode leveling")
check(Suite.ResolvedMode() == "leveling", "/frost mode leveling")
W.slash("/frost", "mode auto")
W.group.inRaid = true
W.fire("GROUP_ROSTER_UPDATE")
check(Suite.GetMode() == "auto" and Suite.ResolvedMode() == "raid", "Auto + raid group: raid")
W.group.inRaid, W.group.inGroup = false, true
W.fire("GROUP_ROSTER_UPDATE")
check(Suite.ResolvedMode() == "raid", "Auto + party: raid")
W.group.inGroup = false
W.fire("GROUP_ROSTER_UPDATE")
check(Suite.ResolvedMode() == "leveling", "Auto + solo: leveling")
W.slash("/frost", "mode nope")
check(Suite.GetMode() == "auto" and W.printed("/frost mode auto|raid|leveling"), "unknown mode refused")
ns.Panel.Toggle_Panel()
check(ns.Panel.SetMode("raid") and Suite.GetMode() == "raid", "panel Raid button sets raid mode")
ns.Panel.SetMode("auto")
ns.Panel.Toggle_Panel()
noErrors("mode switching")

-- 3. Winter's Chill parsing: stacks and remaining duration; secret expiration stays unknown.
W.talents = { [11180] = { 5, 5 } }; W.target = "mob"
S.never[12579] = true
W.fire("TRAIT_CONFIG_UPDATED")
S.unitGain("target", 12579, 4, 12)
check(CP.stacks == 4 and CP.remain and CP.remain > 11 and CP.remain <= 12, "Winter's Chill 4 stacks, ~12 s remain")
S.unit.target[12579].expirationTime = nil
W.fire("UNIT_AURA", "target", {})
check(CP.stacks == 4 and CP.Remain() == nil, "missing expiration: duration unknown, stacks still read")
local secretExp = {}; W.secret[secretExp] = true
S.unit.target[12579].expirationTime = secretExp
W.fire("UNIT_AURA", "target", {})
check(CP.Remain() == nil, "secret expiration: duration unknown, never guessed")
S.unitDrop("target", 12579)
check(CP.stacks == 0 and CP.Remain() == nil, "debuff gone: 0 stacks, no duration")
-- applications 0 on a present aura still counts as 1 (existing rule)
S.unitGain("target", 12579, 0, 15)
check(CP.stacks == 1, "applications 0 on a present Winter's Chill: 1 stack")
S.unitDrop("target", 12579)
noErrors("winter's chill parsing")

-- 4. Dynamic cooldown filtering: unlearned spells never appear.
W.known = { [425121] = true, [12051] = true } -- Icy Veins + Evocation only
Suite.SetMode("raid")
Hud.Update()
local shown = table.concat(Hud.KnownCooldowns(), ",")
check(shown:find("iv", 1, true) and shown:find("ev", 1, true) and not shown:find("cs", 1, true)
  and not shown:find("ib", 1, true) and not shown:find("kick", 1, true),
  "low-level known set: Icy Veins and Evocation only (" .. shown .. ")")
check(Hud.line1 and Hud.line1:find("IV", 1, true) and Hud.line1:find("Ev", 1, true) and not Hud.line1:find("CS", 1, true),
  "raid HUD lists only known cooldowns")
W.known = nil -- knows everything
Hud.OnCast(12472) -- Cold Snap starts its own 10 min timer
Hud.OnCast(425121)
Hud.Update()
check(Hud.CdLeft(425121, Hud.castUntil) > 100, "Icy Veins cooldown started from the cast")
Hud.OnCast(12472)
check(Hud.CdLeft(425121, Hud.castUntil) == 0, "Cold Snap clears Icy Veins")
check(Hud.CdLeft(12472, Hud.castUntil) > 500, "Cold Snap itself stays on cooldown")
-- secret GetSpellCooldown falls back to the cast timer
GetSpellCooldown = function() local v = {}; W.secret[v] = true; return { startTime = v, duration = v } end
Hud.OnCast(2139)
check(Hud.CdLeft(2139, Hud.castUntil) > 20, "secret cooldown API: cast timer used")
GetSpellCooldown = function() return { startTime = W.clock, duration = 30, isEnabled = true, isActive = true } end
check(Hud.CdLeft(2139, Hud.castUntil) > 20, "plain SpellCooldownInfo is used when the client returns it")
GetSpellCooldown = nil
noErrors("cooldown filtering")

-- 5. Out-of-combat prep: missing intellect / armor / gem; hidden in combat; unreadable auras stay silent.
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
S.install(W)
W.bags = { [0] = {} }
Hud.Update()
local miss = table.concat(Hud.PrepMissing(), ",")
check(miss:find("Arcane Intellect", 1, true) and miss:find("armor", 1, true) and miss:find("Mana Gem", 1, true),
  "OOC prep lists missing intellect, armor and mana gem")
check(Hud.PrepLine() and Hud.PrepLine():find("Missing:", 1, true), "prep line shown out of combat")
S.gain(1459, 0, 1800); S.gain(7302, 0, 1800)
W.bags = { [0] = { [1] = { 5514, 1 } } }
W.fire("BAG_UPDATE_DELAYED")
check(#Hud.PrepMissing() == 0 and Hud.PrepLine() == nil, "intellect, Ice Armor and a Mana Agate: prep clear")
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
check(#Hud.PrepMissing() == 0 and Hud.PrepLine() == nil, "prep hidden in combat")
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
S.always[1459] = true; S.always[1460] = true; S.always[1461] = true; S.always[10156] = true; S.always[10157] = true; S.always[23028] = true
-- force unreadable by making every intellect aura always secret
Hud.Update()
check(Hud.HasIntellect() == nil, "always-secret intellect: unknown, not reported missing")
S.install(W)
noErrors("prep check")

-- 6. Leveling kite cues and drink reminder.
Suite.SetMode("leveling")
W.target = "mob"
S.never[122] = true; S.never[12494] = true
S.unitGain("target", 122, 0, 8)
Hud.Update()
check(Hud.TargetFrozen() == true and Hud.KiteLine() and Hud.KiteLine():find("FROZEN", 1, true), "frozen target: FROZEN cue")
S.unitDrop("target", 122)
Hud.OnCast(10230)
Hud.Update()
check(Hud.KiteLine() and (Hud.KiteLine():find("Nova", 1, true) or Hud.KiteLine():find("NOVA", 1, true)), "Frost Nova cooldown shown for kiting")
W.bags = { [0] = { [1] = { 8079, 8 } } }
mana, manaMax = 800, 4000
W.combat = false; W.fire("PLAYER_REGEN_ENABLED"); W.fire("BAG_UPDATE_DELAYED")
local drink = Hud.DrinkLine()
check(drink and drink:find("Water 8", 1, true) and drink:find("drink", 1, true), "low mana OOC: water count and drink reminder")
mana = 4000
Hud.Update()
check(Hud.DrinkLine() and Hud.DrinkLine():find("Water 8", 1, true) and not Hud.DrinkLine():find("drink", 1, true),
  "full mana: water count, no drink reminder")
W.bags = { [0] = {} }
Hud.Update()
check(Hud.DrinkLine() and Hud.DrinkLine():find("Water 0", 1, true) and Hud.DrinkLine():find("conjure water", 1, true),
  "no water: conjure reminder")
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
check(Hud.DrinkLine() == nil, "drink reminder hidden in combat")
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
noErrors("leveling cues")

-- 7. HUD toggles.
W.slash("/frost", "hud off")
check(not Hud.Enabled() and not Hud.frame:IsShown(), "/frost hud off hides the HUD")
W.slash("/frost", "hud on")
check(Hud.Enabled(), "/frost hud on")
W.slash("/frost", "hud kite off")
check(Hud.Flag("kite") == false, "/frost hud kite off")
W.slash("/frost", "hud kite on")
noErrors("hud toggles")

-- 8. Combat lockdown: mode slash still records the choice; panel refuses; HUD text may update.
ns.Panel.Toggle_Panel()
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
check(ns.Panel.SetMode("raid") == false, "panel mode change refused in combat")
W.slash("/frost", "mode raid")
check(Suite.GetMode() == "raid", "/frost mode still saves in combat")
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
ns.Panel.Toggle_Panel()
noErrors("combat mode")

W.done("FrostMageSuite raid and leveling")
