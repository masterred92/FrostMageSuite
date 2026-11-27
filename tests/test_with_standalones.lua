-- Frost Mage Suite next to the REAL standalone addons (sibling checkouts ../HoldTheWeather and ../ConeOfPlenty, when present):
-- each standalone keeps its box and SavedVariables, the suite pauses those two boxes and runs the other five, and a fight
-- gives exactly one warning, one glow and one sound. Skipped when the sibling checkouts aren't there (CI checks out one repo).
package.path = "tests/?.lua;" .. package.path
local function exists(p) local f = io.open(p, "r"); if f then f:close() return true end return false end
if not (exists("../HoldTheWeather/HoldTheWeather.toc") and exists("../ConeOfPlenty/ConeOfPlenty.toc")) then
  print("FrostMageSuite with standalones: SKIP (no sibling standalone checkouts)")
  os.exit(0)
end
local W = require("mock_wow"); W.install()
local S = W.S
local check = W.check
W.loaded = { HoldTheWeather = true, ConeOfPlenty = true }
local hwNS = W.loadAddon("../HoldTheWeather", "HoldTheWeather")   -- OptionalDeps: standalones load first
local cpNS = W.loadAddon("../ConeOfPlenty", "ConeOfPlenty")
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(3)
local Suite, FS = FrostMageSuite, _G.FrostSuite_1_0

check(Suite.GetModuleStatus("HoldTheWeather") == "paused_standalone" and Suite.GetModuleStatus("ConeOfPlenty") == "paused_standalone", "both paused")
check(FS.rows.HoldTheWeather.db == KennyHoldTheWeatherDB and FS.rows.ConeOfPlenty.db == KennyConeOfPlentyDB, "the standalones own their boxes")
check(FrostMageSuiteDB.config.HoldTheWeather == nil and FrostMageSuiteDB.config.ConeOfPlenty == nil, "no suite copies of their settings")
check(#FS.order == 7 and Suite.CountActive() == 5, "one dock: two standalone boxes plus five suite boxes")
local channelFrames = 0
for _, f in ipairs(W.frames) do if f.events.UNIT_SPELLCAST_CHANNEL_START then channelFrames = channelFrames + 1 end end
check(channelFrames == 1, "Blizzard channel events: only the standalone listens")

-- A Nova + Blizzard self-break in combat: one warning, one glow, one sound.
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
S.cast(10230); S.channelStart(10187)
check(hwNS.HW.warning and FS.Glowing() == "HoldTheWeather" and #W.sounds == 1, "one warning, one glow, one sound")
check(not Suite.Module("HoldTheWeather").warning, "the suite copy stays quiet")
S.channelStop(10187)
W.combat = false; W.fire("PLAYER_REGEN_ENABLED"); W.advance(10)

-- /frost words: the paused boxes reach their standalone, the others reach the suite.
W.slash("/frost", "cone at 3")
check(KennyConeOfPlentyDB.settings.threshold == 3, "/frost cone at 3 sets the standalone's threshold")
W.slash("/frost", "reef sound off")
check(FrostMageSuiteDB.config.BarrierReef.sound == false, "/frost reef sound off sets the suite's Barrier Reef")
check(#ns.Core.errors == 0 and #hwNS.Core.errors == 0 and #cpNS.Core.errors == 0, "no Lua errors in any of the three addons")
W.done("FrostMageSuite with standalones")
