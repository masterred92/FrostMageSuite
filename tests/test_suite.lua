-- Frost Mage Suite: the shared core. Defaults, the module registry API the /frost panel uses, turning boxes off and on
-- (events, boxes, timers and tooltips follow), combat safety, /frost commands, reset, panel hook and callbacks.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local S = W.S
local check = W.check
local before = {}
for k in pairs(_G) do before[k] = true end
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(3)
local Suite, FS = FrostMageSuite, _G.FrostSuite_1_0
local IDS = { "HoldTheWeather", "EightSecondArgument", "ConeOfPlenty", "BarrierReef", "ShatterHappens", "WaterBill", "ScrollCall" }
local function noErrors(label) check(#ns.Core.errors == 0, label .. ": no Lua errors" .. (ns.Core.errors[1] and (" (" .. ns.Core.errors[1].where .. ": " .. ns.Core.errors[1].msg .. ")") or "")) end
local function frameWants(event) for _, f in ipairs(W.frames) do if f.events[event] then return true end end return false end
local function printed(s) return W.printed(s) end

-- 1. A fresh install: all seven on, one saved-variables table, nothing else in the global namespace.
check(Suite == ns.Suite and type(FrostMageSuiteDB) == "table" and FrostMageSuiteDB.schema == 1, "FrostMageSuiteDB created at schema 1")
local allOn = true
for _, id in ipairs(IDS) do allOn = allOn and FrostMageSuiteDB.modules[id] == true and Suite.IsEnabled(id) and Suite.IsRunning(id) end
check(allOn, "all seven modules enabled and running by default")
local list = Suite.ListModules()
local order = {}
for i, m in ipairs(list) do order[i] = m.id end
check(#list == 7 and table.concat(order, ",") == table.concat(IDS, ","), "ListModules: seven, in dock order")
local m3 = list[3]
check(m3.id == "ConeOfPlenty" and m3.name == "Cone of Plenty" and m3.desc == "Counts Winter's Chill stacks for Cone of Cold."
  and m3.cmd == "cone" and m3.alias == "cop" and m3.icon == 135852 and m3.status == "enabled" and m3.statusText == "Active"
  and m3.enabled == true and m3.running == true and m3.pausedByStandalone == false and m3.standaloneAddon == "ConeOfPlenty"
  and m3.pending == false and m3.order == 3, "ListModules entry carries id, name, desc, cmd, alias, icon, status and flags")
check(#FS.order == 7, "seven boxes in the FrostSuite dock")
local added = {}
for k in pairs(_G) do if not before[k] then added[#added + 1] = k end end
table.sort(added)
check(table.concat(added, ",") == "FrostMageSuite,FrostMageSuiteDB,FrostMageSuitePanel,FrostSuiteAnchor,FrostSuite_1_0,KennyAddonsHub,SLASH_FROSTSUITE1,SLASH_FROSTSUITE2",
  "globals added: only the suite, its saved variables, its /frost panel frame and the shared Frost Suite / Kenny hub tables (" .. table.concat(added, ",") .. ")")
local standaloneDB = false
for _, id in ipairs(IDS) do if _G["Kenny" .. id .. "DB"] ~= nil or _G["Kenny" .. id] ~= nil then standaloneDB = true end end
check(not standaloneDB, "never writes a standalone addon's SavedVariables or global table")
local slashKeys = {}
for k in pairs(SlashCmdList) do slashKeys[#slashKeys + 1] = k end
check(#slashKeys == 1 and slashKeys[1] == "FROSTSUITE" and SLASH_FROSTSUITE1 == "/frost" and SLASH_FROSTSUITE2 == "/frostsuite",
  "one slash entry: the shared /frost and /frostsuite (no per-box commands)")
check(SlashCmdList.FROSTSUITE == Suite.Slash, "/frost is answered by the suite")
local stores = true
for _, id in ipairs(IDS) do stores = stores and type(FrostMageSuiteDB.config[id]) == "table" and FS.rows[id].db == FrostMageSuiteDB.config[id] end
check(stores, "each box keeps its settings in FrostMageSuiteDB.config[id]")
noErrors("fresh install")

-- 2. Names: id, display name, /frost word and initials, any case.
check(Suite.Resolve("cone") == "ConeOfPlenty" and Suite.Resolve("Cone of Plenty") == "ConeOfPlenty" and Suite.Resolve("COP") == "ConeOfPlenty"
  and Suite.Resolve("coneofplenty") == "ConeOfPlenty", "cone / Cone of Plenty / COP / coneofplenty")
check(Suite.Resolve("htw") == "HoldTheWeather" and Suite.Resolve("esa") == "EightSecondArgument" and Suite.Resolve("br") == "BarrierReef"
  and Suite.Resolve("sh") == "ShatterHappens" and Suite.Resolve("wb") == "WaterBill" and Suite.Resolve("sc") == "ScrollCall", "initials for all seven")
check(Suite.Resolve("lance") == "EightSecondArgument" and Suite.Resolve("Water Bill") == "WaterBill" and Suite.Resolve("nope") == nil
  and Suite.Resolve("") == nil and Suite.GetModuleStatus("nope") == nil and Suite.SetEnabled("nope", false) == false, "unknown names are refused")

-- 3. Off: no events, no box, no timers, no glow; the switch is saved.
local CP = Suite.Module("ConeOfPlenty")
W.talents = { [11180] = { 5, 5 } }; W.target = "mob"
W.fire("TRAIT_CONFIG_UPDATED")
local updates = 0
local realUpdate = CP.Update
CP.Update = function(...) updates = updates + 1; return realUpdate(...) end
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
S.cast(25304)   -- Frostbolt: counted, and a 1 s timer is scheduled
check(CP.count == 1, "on: Frostbolt counted")
W.combat = false   -- turning a box off works any time; this one is out of combat
local seen = {}
Suite.RegisterCallback(function(id, status) seen[#seen + 1] = tostring(id) .. "=" .. tostring(status) end)
local bad = function() error("panel bug") end
Suite.RegisterCallback(bad)
check(Suite.SetEnabled("ConeOfPlenty", false) == true, "SetEnabled(off) accepted")
check(Suite.GetModuleStatus("ConeOfPlenty") == "disabled" and not Suite.IsEnabled("cone") and not Suite.IsRunning("cone")
  and FrostMageSuiteDB.modules.ConeOfPlenty == false, "off: status disabled, switch saved as false")
check(seen[1] == "ConeOfPlenty=disabled", "callback told: ConeOfPlenty=disabled")
check(#ns.Core.errors == 1 and ns.Core.errors[1].where == "callback", "a failing callback is caught and recorded, nothing else breaks")
ns.Core.errors = {}
Suite.UnregisterCallback(bad)
FS.Layout()
check(FS.rows.ConeOfPlenty.state == "hidden" and not FS.rows.ConeOfPlenty.shown, "off: the box takes no slot")
check(not frameWants("TRAIT_CONFIG_UPDATED") and Suite.registered.TRAIT_CONFIG_UPDATED == nil, "off: its own events unregistered")
check(frameWants("UNIT_SPELLCAST_SUCCEEDED"), "events other boxes still need stay registered")
updates = 0
W.advance(5)
for _ = 1, 6 do S.cast(25304) end
check(updates == 0 and CP.count == 0, "off: its timers dropped and casts ignored (no paint, no count)")
check(FS.Glowing() ~= "ConeOfPlenty" and #W.sounds == 0, "off: no glow, no sound")
W.prints = {}
W.slash("/frost", "cone at 3")
check(printed("Cone of Plenty is off. Type /frost on cone"), "/frost cone ... while off says how to turn it on")

-- 4. On again: events, box and login refresh come back.
W.prints = {}
W.slash("/frost", "on cop")
check(Suite.IsRunning("ConeOfPlenty") and FrostMageSuiteDB.modules.ConeOfPlenty == true and printed("Cone of Plenty: Active"), "/frost on cop: running, saved, confirmed")
check(frameWants("TRAIT_CONFIG_UPDATED") and FS.rows.ConeOfPlenty.state ~= "hidden", "on: events back, box back")
W.slash("/frost", "cone at 3")
check(FrostMageSuiteDB.config.ConeOfPlenty.settings.threshold == 3, "/frost cone at 3 reaches the module again")
noErrors("off and on")

-- 5. Combat: turning on waits for the end of the fight, turning off is immediate.
W.slash("/frost", "off reef")
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
W.prints = {}
W.slash("/frost", "on reef")
local br = Suite.ListModules()[4]
check(br.id == "BarrierReef" and br.enabled and br.status == "enabled" and br.pending and not br.running, "in combat: switch saved, box waits (pending)")
check(printed("Barrier Reef turns on after combat."), "says it turns on after combat")
check(FS.rows.BarrierReef.state == "hidden", "no box built mid-fight")
W.slash("/frost", "off scroll")
check(not Suite.IsRunning("ScrollCall"), "in combat: off is immediate")
W.prints = {}
W.slash("/frost", "reset")
check(printed("Frost Mage Suite waits until combat ends.") and FrostMageSuiteDB.modules.ScrollCall == false, "in combat: /frost reset refused")
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
check(Suite.IsRunning("BarrierReef") and not Suite.ListModules()[4].pending, "after combat: the pending box turns on")
W.advance(3)
noErrors("combat toggles")

-- 6. Status and panel hook.
W.prints = {}
W.slash("/frost", "status")
check(#W.prints == 8 and W.prints[1]:find("6/7 active", 1, true) and printed("Scroll Call (/frost scroll): Off")
  and printed("Hold the Weather (/frost weather): Active"), "/frost status: one line per box")
check(Suite.HasPanel(), "Panel.lua registers the /frost panel")
local panelHandler = ns.Panel.Toggle_Panel
Suite.RegisterPanelHandler(nil)
W.prints = {}
W.slash("/frost", "")
check(printed("6/7 active") and printed("/frost on|off <box>"), "/frost with no panel prints the status")
local opened = 0
Suite.RegisterPanelHandler(function() opened = opened + 1 end)
W.prints = {}
W.slash("/frost", "")
check(opened == 1 and #W.prints == 0 and Suite.HasPanel(), "/frost opens the registered panel")
Suite.RegisterPanelHandler(function() error("panel broke") end)
W.prints = {}
W.slash("/frost", "")
check(printed("6/7 active") and ns.Core.errors[1] and ns.Core.errors[1].where == "panel", "a failing panel falls back to the status")
ns.Core.errors = {}
Suite.RegisterPanelHandler(nil)
check(not Suite.HasPanel(), "panel handler cleared")
Suite.RegisterPanelHandler(panelHandler)
W.prints = {}
W.slash("/frost", "on bogus")
check(printed("no box called 'bogus'"), "unknown box named")
W.prints = {}
W.slash("/frost", "help")
check(printed("/frost status | on <box>") and printed("/frost lock | unlock") and printed("/frost cone at 1-5"), "/frost help: suite words, dock words, box words")
W.prints = {}
W.slash("/frost", "frobnicate")
check(printed("/frost lock | unlock"), "other words go to the shared FrostSuite router")
W.prints = {}
W.slash("/frost", "debug")
check(printed("KennyShared " .. ns.Core.LIB_VERSION) and printed("Cone of Plenty:") and printed("FrostSuite-1.0 r"), "/frost debug: self-check, dock and each box")
W.slash("/frost", "lock")
check(FS.IsLocked(), "/frost lock still reaches the dock")
W.slash("/frost", "unlock")

-- 7. All on / all off (the panel's footer) and Reset Positions.
W.slash("/frost", "off all")
local none = true
for _, id in ipairs(IDS) do none = none and not Suite.IsRunning(id) and FrostMageSuiteDB.modules[id] == false end
FS.Layout()
check(none and FS.top == nil, "/frost off all: every box off, the dock is empty")
check(next(Suite.registered) == nil and not frameWants("UNIT_AURA") and not frameWants("BAG_UPDATE_DELAYED"), "all off: no module events at all")
seen = {}
check(Suite.SetAllEnabled(true) and Suite.CountActive() == 7 and seen[#seen] == "nil=nil", "SetAllEnabled(true): seven active, callback told (id nil)")
FS.SetScale(1.3); FS.SetLocked(false)
FS.SaveSuite({ point = "TOP", relPoint = "TOP", x = 5, y = 6 })
Suite.ResetPositions()
local s = FS.Suite()
check(s.point == "TOPLEFT" and s.relPoint == "CENTER" and s.x == 220 and s.y == 160 and s.scale == 1.0 and s.locked == true,
  "ResetPositions: default spot, scale 1.0, locked")

-- 8. /frost reset: every box on, settings back to default, dock back to its spot.
W.slash("/frost", "cone at 2"); W.slash("/frost", "off water"); W.slash("/frost", "off lance")
FS.SaveSuite({ point = "TOP", relPoint = "TOP", x = 5, y = 6, scale = 1.2 })
W.prints = {}
W.slash("/frost", "reset")
local fresh = true
for _, id in ipairs(IDS) do fresh = fresh and FrostMageSuiteDB.modules[id] == true and Suite.IsRunning(id) end
check(fresh and printed("Frost Mage Suite reset"), "/frost reset: all seven on again")
check(FrostMageSuiteDB.config.ConeOfPlenty.settings.threshold == nil and FS.rows.ConeOfPlenty.db == FrostMageSuiteDB.config.ConeOfPlenty,
  "/frost reset: module settings back to default, boxes use the new tables")
s = FS.Suite()
check(s.point == "TOPLEFT" and s.x == 220 and s.y == 160, "/frost reset: dock back to the default spot")
FS.SaveSuite({ point = "TOP", relPoint = "TOP", x = 5, y = 6 })
W.slash("/frost", "cone at 4")
W.slash("/frost", "reset position")
check(FS.Suite().point == "TOPLEFT" and FrostMageSuiteDB.config.ConeOfPlenty.settings.threshold == 4, "/frost reset position: only the dock moves")

-- 9. Tooltips from Water Bill and Scroll Call go quiet while their box is off.
local hub = ns.Hub
local names = {}
for _, t in ipairs(hub.tooltips) do names[#names + 1] = t.name end
check(table.concat(names, ","):find("FrostMageSuite:WaterBill", 1, true) and table.concat(names, ","):find("FrostMageSuite:ScrollCall", 1, true),
  "one tooltip provider each for Water Bill and Scroll Call")
W.items = { [8079] = { name = "Conjured Crystal Water", sellPrice = 0 }, [211780] = { name = "Scroll: Test", sellPrice = 15 } }
local lines = 0
local tt = { AddLine = function() lines = lines + 1 end, AddDoubleLine = function() lines = lines + 1 end }
Suite.SetEnabled("water", false); Suite.SetEnabled("scroll", false)
hub.RunTooltips(tt, { id = 8079 }); hub.RunTooltips(tt, { id = 211780 })
check(lines == 0, "off: no tooltip lines")
Suite.SetEnabled("water", true); Suite.SetEnabled("scroll", true)
noErrors("tooltips")

-- 10. Every box turned off and on again in one session keeps working, and nothing in the suite plays the game.
for _, id in ipairs(IDS) do Suite.SetEnabled(id, false); Suite.SetEnabled(id, true) end
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
for _, id in ipairs({ 25304, 10187, 10230, 400640, 13033, 2136, 1296017 }) do S.cast(id) end
W.advance(3); W.combat = false; W.fire("PLAYER_REGEN_ENABLED"); W.advance(3)
noErrors("off and on for all seven, then a fight")
for _, f in ipairs({ "Suite.lua", "Init.lua", "Modules/HoldTheWeather.lua", "Modules/EightSecondArgument.lua", "Modules/ConeOfPlenty.lua",
  "Modules/BarrierReef.lua", "Modules/ShatterHappens.lua", "Modules/WaterBill.lua", "Modules/ScrollCall.lua" }) do
  local src = io.open(f):read("*a")
  check(not src:find("CastSpell") and not src:find("TargetUnit") and not src:find("MoveForward") and not src:find("UseAction")
    and not src:find("SpellStopCasting") and not src:find("RunMacro"), f .. ": casts, targets or moves nothing")
  check(not src:find("%.ogg") and not src:find("%.mp3") and not src:find("Interface\\\\AddOns\\\\FrostMageSuite"), f .. ": no custom audio files")
end
W.done("FrostMageSuite core")
