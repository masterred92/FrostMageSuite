-- Frost Mage Suite: all seven real boxes in one FrostSuite-1.0 dock (the library's own checks live in frost-suite-lib and the
-- standalone repos; this is the bundle's view of it): dock order, combat heights, utility boxes in combat, one glow at a
-- time across real boxes, one sound per 4 s, the shared position saved in every box's settings, and a busy fight.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local S = W.S
local check = W.check
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(3)
local Suite, FS = FrostMageSuite, _G.FrostSuite_1_0
local MINOR = tonumber(io.open("Libs/FrostSuite/VERSION"):read("*l"))
check(FS.minor == MINOR, "FrostSuite-1.0 installed at its MINOR (r" .. MINOR .. ")")
check(table.concat(FS.order, ",") == table.concat(Suite.ORDER, ","), "dock order = panel order = FS.ADDONS order")
FS.Layout()
local prev, chain = "anchor", true
for _, key in ipairs(FS.order) do
  local r = FS.rows[key]
  if FS.Visible(r) then chain = chain and r.after == prev; prev = key end
end
check(chain, "visible boxes chain top to bottom")

-- Combat: the five combat boxes stay, Water Bill and Scroll Call step aside, heights frozen until 2 s after.
W.talents = { [11180] = { 5, 5 } }; W.target = "mob"
W.fire("TRAIT_CONFIG_UPDATED")
W.combat = true; W.fire("PLAYER_REGEN_DISABLED")
check(FS.rows.WaterBill.after == nil and FS.rows.ScrollCall.after == nil and not FS.rows.WaterBill.shown, "utility boxes hidden in combat")
check(FS.rows.HoldTheWeather.after == "anchor" and FS.rows.HoldTheWeather.shown, "Hold the Weather on top in combat")

-- One glow across real boxes: Cone of Plenty's CONE NOW pulse, then Hold the Weather takes the glow.
W.sounds = {}; FS.lastSound = -100
for _ = 1, 5 do S.cast(25304) end
check(Suite.Module("ConeOfPlenty").state == "cone" and FS.Glowing() == "ConeOfPlenty", "CONE NOW pulses")
check(#W.sounds == 0, "Cone of Plenty's sound is off by default")
S.cast(10230); S.channelStart(10187)
check(Suite.Module("HoldTheWeather").warning and FS.Glowing() == "HoldTheWeather" and FS.rows.ConeOfPlenty.glow.alpha == 0,
  "HOLD THE WEATHER! takes the glow from Cone of Plenty")
check(#W.sounds == 1 and W.sounds[1][1] == 569310, "one in-game sound (Frost Nova end, FileDataID 569310)")
S.channelStop(10187)
S.cast(13033)   -- Ice Barrier: Barrier Reef wants to pulse too
check(#W.sounds == 1, "no second suite sound within 4 s")
for _, id in ipairs({ 400640, 2136, 25304, 10161, 1296017 }) do S.cast(id) end
S.gain(400669, 1, 15); S.glow(400640, true); S.cast(400640); S.glow(400640, false)
W.advance(4)
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
check(FS.rows.WaterBill.after == nil, "utility boxes still hidden right after combat")
W.advance(3)
check(#ns.Core.errors == 0, "a busy fight with all seven boxes: no Lua errors" .. (ns.Core.errors[1] and (" (" .. ns.Core.errors[1].where .. ": " .. ns.Core.errors[1].msg .. ")") or ""))

-- The shared position, lock and scale are written into every box's settings in FrostMageSuiteDB.
W.now = W.now + 100
W.slash("/frost", "lock"); W.slash("/frost", "scale 1.2")
local all = true
for _, id in ipairs(Suite.ORDER) do
  local s = FrostMageSuiteDB.config[id].suite
  all = all and type(s) == "table" and s.locked == true and s.scale == 1.2
end
check(all and FS.IsLocked(), "lock and scale saved in every box's settings")
W.slash("/frost", "unlock"); W.slash("/frost", "scale 1")
W.done("FrostMageSuite dock")
