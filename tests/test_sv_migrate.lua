-- SavedVariables migration: a 1.0.x table keeps module switches, box settings and dock position.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local check = W.check
FrostMageSuiteDB = {
  schema = 1,
  modules = { WaterBill = false, ConeOfPlenty = true, HoldTheWeather = true },
  config = {
    ConeOfPlenty = { settings = { threshold = 3 }, sound = true,
      suite = { point = "TOP", relPoint = "TOP", x = 11, y = 22, scale = 1.2, locked = false, stamp = 50 } },
    HoldTheWeather = { suite = { point = "TOP", relPoint = "TOP", x = 11, y = 22, scale = 1.2, locked = false, stamp = 50 } },
  },
}
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(2)
local Suite, FS = FrostMageSuite, _G.FrostSuite_1_0
check(FrostMageSuiteDB.schema == 2, "migrated to schema 2")
check(FrostMageSuiteDB.mode == "auto" and type(FrostMageSuiteDB.hud) == "table", "mode and hud defaults filled in")
check(FrostMageSuiteDB.modules.WaterBill == false and not Suite.IsRunning("WaterBill"), "saved Water Bill off kept")
check(FrostMageSuiteDB.config.ConeOfPlenty.settings.threshold == 3 and FS.rows.ConeOfPlenty.db.sound == true, "Cone of Plenty threshold and sound kept")
local s = FS.Suite()
check(s.point == "TOP" and s.x == 11 and s.y == 22 and s.scale == 1.2 and s.locked == false, "dock position, scale and lock kept")
check(#ns.Core.errors == 0, "no Lua errors during migration")
-- newer schema than this version: keep data, don't wipe
local kept, ok = ns.Core.Migrate({ schema = 9, modules = { WaterBill = false }, config = { ConeOfPlenty = { settings = { threshold = 2 } } } }, {}, 2)
check(ok == false and kept.schema == 9 and kept.modules.WaterBill == false and kept.config.ConeOfPlenty.settings.threshold == 2,
  "newer schema keeps existing settings")
W.done("FrostMageSuite saved variables migration")
