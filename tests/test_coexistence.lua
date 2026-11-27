-- Frost Mage Suite: standalone coexistence. While a box's standalone addon is loaded, the suite's copy of that box is paused:
-- no events, no timers, no box of its own, no glow, sound or chat line, and the standalone's box and SavedVariables stay
-- exactly as the standalone made them. Covers a standalone loaded before the suite (the usual case: the TOC lists all seven
-- as OptionalDeps), one loading later (load on demand) in either event order, and all seven loaded at once.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local S = W.S
local check = W.check
local function frameWants(event) for _, f in ipairs(W.frames) do if f.events[event] then return f end end return nil end

-- Two standalones loaded first: their FrostSuite-1.0 copy (same MINOR) and their own rows and SavedVariables.
W.loaded = { ConeOfPlenty = true, WaterBill = true }
assert(loadfile("Libs/FrostSuite/FrostSuite.lua"))("ConeOfPlenty", {})
local FS = _G.FrostSuite_1_0
local standaloneSlash = {}
local coneDB = { settings = { threshold = 4 } }
local coneOpts = { title = "Cone of Plenty", slash = function(msg) standaloneSlash[#standaloneSlash + 1] = msg end, help = "at 1-5" }
FS.Register("ConeOfPlenty", coneDB, coneOpts)
local frameCount = #W.frames
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(3)
local Suite = FrostMageSuite

local cone = Suite.ListModules()[3]
check(cone.id == "ConeOfPlenty" and cone.status == "paused_standalone" and cone.statusText == "Paused - standalone loaded"
  and cone.pausedByStandalone and cone.enabled and not cone.running and cone.standaloneAddon == "ConeOfPlenty", "Cone of Plenty: paused (standalone loaded), switch kept on")
check(Suite.IsPausedByStandalone("cone") and Suite.GetModuleStatus("WaterBill") == "paused_standalone", "Water Bill paused too")
check(FS.rows.ConeOfPlenty.db == coneDB and FS.rows.ConeOfPlenty.opts == coneOpts, "the standalone's box keeps its own db and options")
check(FrostMageSuiteDB.config.ConeOfPlenty == nil and FrostMageSuiteDB.config.WaterBill == nil, "no suite settings made for paused boxes")
check(FS.rows.WaterBill == nil, "no Water Bill box built by the suite")
local tips = ""
for _, t in ipairs(ns.Hub.tooltips) do tips = tips .. t.name .. "," end
check(not tips:find("FrostMageSuite:WaterBill", 1, true) and tips:find("FrostMageSuite:ScrollCall", 1, true), "no Water Bill tooltip from the suite (Scroll Call's is there)")
check(frameWants("TRAIT_CONFIG_UPDATED") == nil and frameWants("AUCTION_HOUSE_SHOW") == nil and frameWants("MAIL_SHOW") == nil,
  "events only those two boxes use are never registered")
check(Suite.IsRunning("HoldTheWeather") and Suite.IsRunning("ScrollCall") and Suite.CountActive() == 5, "the other five run")
local eventFrames = 0
for i = frameCount + 1, #W.frames do if W.frames[i].scripts.OnEvent then eventFrames = eventFrames + 1 end end
check(eventFrames == 4, "one event frame for all modules, plus the core's, the startup self-check's and the /frost panel's combat watch (" .. eventFrames .. ")")

-- /frost words for a paused box reach the standalone; the suite never answers for it.
W.slash("/frost", "cone at 3")
check(standaloneSlash[1] == "at 3" and coneDB.settings.threshold == 4, "/frost cone at 3 goes to the standalone's own handler")
W.prints = {}
W.slash("/frost", "on cone")
check(W.printed("the standalone ConeOfPlenty addon is loaded, so this copy stays paused") and not Suite.IsRunning("cone"), "/frost on cone: stays paused, says why")
W.prints = {}
W.slash("/frost", "status")
check(W.printed("Cone of Plenty (/frost cone): Paused - standalone loaded (ConeOfPlenty)") and W.printed("5/7 active"), "/frost status shows the pause")
Suite.SetAllEnabled(false)
check(FrostMageSuiteDB.modules.ConeOfPlenty == true and FrostMageSuiteDB.modules.HoldTheWeather == false, "All Off leaves paused boxes' switches alone")
Suite.SetAllEnabled(true)
W.slash("/frost", "off cone")
check(FrostMageSuiteDB.modules.ConeOfPlenty == false and Suite.GetModuleStatus("cone") == "paused_standalone", "a paused box can still be switched off for later")
W.slash("/frost", "on cone")

-- Casts the paused box would react to: nothing from the suite.
W.talents = { [11180] = { 5, 5 } }; W.target = "mob"
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
for _ = 1, 6 do S.cast(25304) end
check(Suite.Module("ConeOfPlenty").count == 0 and FS.Glowing() ~= "ConeOfPlenty" and #W.sounds == 0, "paused Cone of Plenty: no count, no glow, no sound")
W.combat = false; W.fire("PLAYER_REGEN_ENABLED"); W.advance(3)

-- A standalone loading after the suite (load on demand), standalone first: the suite stops and leaves its box alone.
local HW = Suite.Module("HoldTheWeather")
check(Suite.IsRunning("HoldTheWeather") and frameWants("UNIT_SPELLCAST_CHANNEL_START") ~= nil, "Hold the Weather running before")
W.loaded.HoldTheWeather = true
local hwDB, hwOpts = {}, { title = "Hold the Weather", slash = function() end }
FS.Register("HoldTheWeather", hwDB, hwOpts)       -- the standalone's ADDON_LOADED runs first
W.fire("ADDON_LOADED", "HoldTheWeather")
check(not Suite.IsRunning("HoldTheWeather") and Suite.GetModuleStatus("weather") == "paused_standalone", "paused the moment the standalone loads")
check(FS.rows.HoldTheWeather.opts == hwOpts and FS.rows.HoldTheWeather.db == hwDB, "the standalone's box keeps its db and options")
check(frameWants("UNIT_SPELLCAST_CHANNEL_START") == nil, "its channel events unregistered")
W.sounds = {}; FS.lastSound = -100
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
S.cast(10230); S.channelStart(10187)
check(not HW.warning and FS.Glowing() ~= "HoldTheWeather" and #W.sounds == 0, "Nova + Blizzard: no warning, glow or sound from the suite copy")
S.channelStop(10187)
W.combat = false; W.fire("PLAYER_REGEN_ENABLED"); W.advance(10)

-- ... and suite first: the box hides, then the standalone takes it over.
check(Suite.IsRunning("ScrollCall"), "Scroll Call running before")
W.loaded.ScrollCall = true
W.fire("ADDON_LOADED", "ScrollCall")             -- the suite hears it before the standalone registers
check(not Suite.IsRunning("ScrollCall") and FS.rows.ScrollCall.state == "hidden" and FS.rows.ScrollCall.opts.help:find("off", 1, true), "suite copy stopped and hidden")
local scDB, scOpts = {}, { title = "Scroll Call", slash = function() end }
FS.Register("ScrollCall", scDB, scOpts)
check(FS.rows.ScrollCall.opts == scOpts and FS.rows.ScrollCall.db == scDB, "the standalone then owns the box")
check(#ns.Core.errors == 0, "no Lua errors while pausing")

-- All seven standalones loaded: the suite stays out of the way completely.
for _, id in ipairs(Suite.ORDER) do W.loaded[id] = true; W.fire("ADDON_LOADED", id) end
check(next(Suite.registered) == nil and frameWants("UNIT_AURA") == nil and frameWants("UNIT_SPELLCAST_SUCCEEDED") == nil
  and frameWants("BAG_UPDATE_DELAYED") == nil, "all seven paused: no module events registered at all")
local anyRunning = false
for _, m in ipairs(Suite.ListModules()) do anyRunning = anyRunning or m.running or m.status ~= "paused_standalone" end
check(not anyRunning and Suite.CountActive() == 0, "all seven paused")
W.slash("/frost", "on all")
check(Suite.CountActive() == 0, "/frost on all can't unpause them")
W.prints = {}
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
for _, id in ipairs({ 25304, 10230, 400640, 13033, 2136, 1296017 }) do S.cast(id) end
S.channelStart(10187); S.channelStop(10187)
W.advance(5); W.combat = false; W.fire("PLAYER_REGEN_ENABLED"); W.advance(5)
check(#W.prints == 0 and #W.sounds == 0, "a whole fight: no chat line, no sound from the suite")
check(#ns.Core.errors == 0, "no Lua errors")
W.done("FrostMageSuite coexistence")
