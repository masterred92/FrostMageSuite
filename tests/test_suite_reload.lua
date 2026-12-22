-- Frost Mage Suite: saved switches and settings across a /reload, and saved variables in a bad shape.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local check = W.check
FrostMageSuiteDB = { schema = 1, modules = { WaterBill = false, ConeOfPlenty = true },
  config = { ConeOfPlenty = { settings = { threshold = 3 }, sound = true }, ShatterHappens = "garbage" } }
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(3)
local Suite, FS = FrostMageSuite, _G.FrostSuite_1_0
check(not Suite.IsEnabled("WaterBill") and not Suite.IsRunning("WaterBill") and FS.rows.WaterBill == nil, "saved off: Water Bill stays off, no box built")
check(FrostMageSuiteDB.modules.HoldTheWeather == true and Suite.IsRunning("HoldTheWeather"), "a box missing from the saved switches defaults to on")
check(FrostMageSuiteDB.config.ConeOfPlenty.settings.threshold == 3 and FS.rows.ConeOfPlenty.db.sound == true, "saved module settings kept")
check(FrostMageSuiteDB.schema == 2 and FrostMageSuiteDB.mode == "auto" and type(FrostMageSuiteDB.hud) == "table",
  "schema 1 saved variables migrate to schema 2 without losing box settings")
check(type(FrostMageSuiteDB.config.ShatterHappens) == "table" and Suite.IsRunning("ShatterHappens"), "a broken module table is replaced, the box runs")
check(#ns.Core.errors == 0, "no Lua errors")
W.prints = {}
W.slash("/frost", "on water")
check(Suite.IsRunning("WaterBill") and FrostMageSuiteDB.modules.WaterBill == true, "turned on after login: runs now")
check(#ns.Core.errors == 0, "no Lua errors turning a box on after login")
W.done("FrostMageSuite reload")
