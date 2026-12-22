-- Frost Mage Suite: the /frost checkbox panel (Panel.lua). Rendering in dock order, each row's checkbox / icon / name /
-- description / pill, toggles (checkbox and row click), All On / All Off, Reset Positions, combat lockdown (controls
-- disabled, amber subtitle, zero layout calls while in combat, back after PLAYER_REGEN_ENABLED), a row paused by its
-- standalone addon, fonts and 12 pt FRIZQT widths against the spec's columns, and /frost opening and closing the panel.
package.path = "tests/?.lua;" .. package.path
local W = require("mock_wow"); W.install()
local check = W.check
local FRIZ = dofile("tests/friz12_widths.lua")

-- Record what the panel does to its widgets: layout calls (counted against combat), enabled state, colours, fonts.
local LAYOUT = { "SetPoint", "ClearAllPoints", "SetSize", "SetWidth", "SetHeight", "SetScale", "SetParent", "SetAllPoints" }
local layoutCalls, combatLayout = 0, {}
local function inPanel(w)   -- the panel frame or anything created on it (the HUD dock has its own combat rules)
  for _ = 1, 20 do
    if not w then return false end
    if w.name == "FrostMageSuitePanel" then return true end
    w = w.parent or w.owner
  end
  return false
end
local function instrument(w, font)
  w.enabled_ = true
  w.font = font
  for _, m in ipairs(LAYOUT) do
    local orig = getmetatable(w).__index(w, m)
    rawset(w, m, function(self, ...)
      if inPanel(self) then
        layoutCalls = layoutCalls + 1
        if W.combat then combatLayout[#combatLayout + 1] = m end
      end
      if m == "SetSize" then self.w, self.h = ... elseif m == "SetWidth" then self.w = ... end
      return orig(self, ...)
    end)
  end
  rawset(w, "Enable", function(self) self.enabled_ = true end)
  rawset(w, "Disable", function(self) self.enabled_ = false end)
  rawset(w, "IsEnabled", function(self) return self.enabled_ end)
  rawset(w, "SetTextColor", function(self, r, g, b) self.color = { r, g, b } end)
  rawset(w, "SetDesaturated", function(self, v) self.desat = v and true or false end)
  rawset(w, "SetTexture", function(self, v) self.texture = v end)
  rawset(w, "SetWordWrap", function(self, v) self.wrap = v end)
  rawset(w, "SetJustifyH", function(self, v) self.justify = v end)
  rawset(w, "SetBackdropColor", function(self, r, g, b, a) self.bg = { r, g, b, a } end)
  rawset(w, "RegisterForDrag", function(self, b) self.drag = b end)
  rawset(w, "StartMoving", function(self) self.moving = true end)
  for _, k in ipairs({ "CreateFontString", "CreateTexture" }) do
    local orig = getmetatable(w).__index(w, k)
    rawset(w, k, function(self, name, layer, tmpl)
      local c = orig(self, name, layer, tmpl); instrument(c, tmpl); c.kind, c.owner = k, self; return c end)
  end
  return w
end
local mockCreate = CreateFrame
CreateFrame = function(kind, name, parent, tmpl)
  local f = instrument(mockCreate(kind, name, parent, tmpl))
  f.kind, f.template = kind, tmpl
  return f
end
UISpecialFrames = {}
local sounds = {}
SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 }
PlaySound = function(id) sounds[#sounds + 1] = id end

W.loaded = { BarrierReef = true }   -- the standalone Barrier Reef is installed: its row is paused
local ns = W.loadAddon(".", "FrostMageSuite")
W.fire("PLAYER_LOGIN"); W.advance(3)
local Suite, P = FrostMageSuite, ns.Panel
local IDS = { "HoldTheWeather", "EightSecondArgument", "ConeOfPlenty", "BarrierReef", "ShatterHappens", "WaterBill", "ScrollCall" }
local function noErrors(label) check(#ns.Core.errors == 0, label .. ": no Lua errors" .. (ns.Core.errors[1] and (" (" .. ns.Core.errors[1].where .. ": " .. ns.Core.errors[1].msg .. ")") or "")) end
local function near(c, hex) local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
  return c and math.abs(c[1] - r) < 0.01 and math.abs(c[2] - g) < 0.01 and math.abs(c[3] - b) < 0.01 end
local function width(s)
  local w, missing = 0, 0
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|")
  for ch in s:gmatch(".") do if FRIZ[ch] then w = w + FRIZ[ch] else w = w + 7; missing = missing + 1 end end
  return w, missing
end
local function open() if not P.IsShown() then W.slash("/frost", "") end end

-- 1. Built once at load, hidden, Escape-closable, wired to the suite.
local f = P.frame
check(f and f:GetName() == "FrostMageSuitePanel" and FrostMageSuitePanel == f and not f:IsShown(), "panel built at load, named, hidden")
check(UISpecialFrames[1] == "FrostMageSuitePanel", "registered in UISpecialFrames so Escape closes it")
check(f.w == 580 and f.h == 488 and f.template == "BackdropTemplate", "580 x 488 backdrop frame")
check(Suite.HasPanel() and #Suite.callbacks >= 1, "RegisterPanelHandler and RegisterCallback are wired")
check(f.events.PLAYER_REGEN_DISABLED and f.events.PLAYER_REGEN_ENABLED, "the panel hears combat start and end")
check(P.icon.texture == "Interface\\AddOns\\FrostMageSuite\\Media\\icon" and P.icon.w == 28, "header shows the suite's own 28 px icon")
check(P.head.drag == "LeftButton", "drag the header to move it")
local toc = io.open("FrostMageSuite.toc"):read("*a")
check(toc:find("## IconTexture: Interface\\AddOns\\FrostMageSuite\\Media\\icon", 1, true) ~= nil, "TOC IconTexture is the suite icon")
check(toc:find("\nPanel.lua\nInit.lua", 1, true) ~= nil, "Panel.lua is in the TOC, before Init.lua")
local t = io.open("Media/icon.tga", "rb"); local hdr = t:read(18); t:close()
check(hdr:byte(3) == 2 and hdr:byte(13) + hdr:byte(14) * 256 == 64 and hdr:byte(15) + hdr:byte(16) * 256 == 64 and hdr:byte(17) == 32,
  "Media/icon.tga: uncompressed true-colour, 64 x 64, 32 bpp")
local layoutAtLoad = layoutCalls
check(layoutAtLoad > 60, "layout calls are counted (" .. layoutAtLoad .. " at load)")
noErrors("load")

-- 2. /frost opens it, /frost again closes it; /frostsuite does the same.
W.prints = {}
W.slash("/frost", "")
check(P.IsShown() and #W.prints == 0, "/frost opens the panel (no chat spam)")
W.slash("/frost", "")
check(not P.IsShown(), "/frost again closes it")
W.slash("/frostsuite", "")
check(P.IsShown(), "/frostsuite opens it too")
check(SLASH_FROSTSUITE1 == "/frost" and SLASH_FROSTSUITE2 == "/frostsuite" and SLASH_FROSTSUITE3 == nil, "only /frost and /frostsuite")
local slashKeys = 0
for _ in pairs(SlashCmdList) do slashKeys = slashKeys + 1 end
check(slashKeys == 1, "no extra slash command")

-- 3. Rendering: seven rows in dock order, 5 active + 1 paused (+ one we turn off below), geometry from the spec.
check(#P.rows == 7, "seven rows")
local okOrder, okGeo, okFonts = true, true, true
for i, row in ipairs(P.rows) do
  okOrder = okOrder and row.module.id == IDS[i]
  local pt = row.points[1]
  okGeo = okGeo and row.w == 548 and row.h == 44 and pt[4] == 16 and pt[5] == -72 - (i - 1) * 48
    and row.check.w == 26 and row.check.template == "UICheckButtonTemplate" and row.icon.w == 24
    and row.name.w == 292 and row.desc.w == 292 and row.desc.wrap == false and row.pill.w == 168 and row.pill.h == 22
    and row.name.points[1][4] == 72 and row.check.points[1][4] == 8 and row.icon.points[1][4] == 40
  okFonts = okFonts and row.name.font == "GameFontNormal" and row.desc.font == "GameFontHighlight" and row.pill.text.font == "GameFontHighlight"
end
check(okOrder, "rows follow the dock order")
check(okGeo, "row geometry: 548 x 44, 4 px gaps from y -72, checkbox 26 at x 8, icon 24 at x 40, text 292 at x 72, pill 168 x 22")
check(P.rows[7].points[1][5] - 44 == -404, "last row ends at y -404 (above the footer divider at -412)")
check(okFonts and P.title.font == "GameFontNormalLarge" and P.subtitle.font == "GameFontHighlight" and P.summary.font == "GameFontHighlight",
  "Blizzard font objects only, 12 pt or larger")
local r1 = P.rows[1]
check(r1.name:GetText() == "Hold the Weather" and r1.desc:GetText() == "Warns before Blizzard breaks your Frost Nova."
  and r1.icon.texture == 135848 and r1.pill.text:GetText() == "Active" and r1.check:GetChecked() and r1.check:IsEnabled(),
  "an active row: name, description, icon, Active pill, checked and clickable")
check(near(r1.name.color, "bfefff") and near(r1.desc.color, "ffffff") and near(r1.pill.text.color, "7fffd4"), "active colours (FrostTitle, Snow, ActiveMint)")
check(P.title:GetText() == "Frost Mage Suite" and P.subtitle:GetText() == "Pick which Frost helpers are on. All 7 start on."
  and near(P.subtitle.color, "bcd3e6"), "header title and subtitle")
check(P.summary:GetText() == "6 of 7 active  ||  /frost" and near(P.summary.color, "ffd100"), "footer summary counts active boxes")
check(P.allOn:GetText() == "All On" and P.allOff:GetText() == "All Off" and P.reset:GetText() == "Reset Positions"
  and P.allOn.w == 86 and P.allOff.w == 86 and P.reset.w == 132 and P.allOff.points[1][4] == 16 + 94 and P.reset.points[1][4] == 16 + 188,
  "footer buttons and widths")
check(P.modeAuto:GetText() == "Auto" and P.modeRaid:GetText() == "Raid" and P.modeLevel:GetText() == "Leveling"
  and P.modeAuto.w == 70 and P.modeRaid.w == 70 and P.modeLevel.w == 90, "mode buttons Auto / Raid / Leveling")

-- 4. Standalone-paused row.
local br = P.rows[4]
check(br.module.id == "BarrierReef" and br.state == "paused" and br.pill.text:GetText() == "Paused - standalone loaded"
  and not br.check:IsEnabled() and not br.check:GetChecked() and br.icon.desat and near(br.pill.text.color, "ffd166")
  and near(br.name.color, "bcd3e6"), "paused row: amber pill, checkbox disabled and clear, icon greyed, Mist text")
GameTooltip.text_ = nil
local added = {}
rawset(GameTooltip, "AddLine", function(_, s) added[#added + 1] = s end)
br:GetScript("OnEnter")(br)
check(added[1] == "Standalone BarrierReef is loaded. Disable it at the character screen to use the suite copy.", "paused row tooltip says how to use the suite copy")
br.check:GetScript("OnClick")(br.check)
br:GetScript("OnClick")(br)
check(Suite.GetModuleStatus("BarrierReef") == "paused_standalone" and FrostMageSuiteDB.modules.BarrierReef == true, "clicking a paused row changes nothing")

-- 5. Toggles: the checkbox and a click anywhere on the row.
local cone = P.rows[3]
cone.check:SetChecked(false); cone.check:GetScript("OnClick")(cone.check)
check(not Suite.IsEnabled("ConeOfPlenty") and not Suite.IsRunning("ConeOfPlenty") and cone.pill.text:GetText() == "Off"
  and not cone.check:GetChecked() and cone.state == "off" and near(cone.pill.text.color, "bcd3e6") and near(cone.desc.color, "bcd3e6"),
  "unchecking turns the box off: Off pill, Mist text")
check(P.summary:GetText() == "5 of 7 active  ||  /frost", "summary follows")
check(sounds[#sounds] == 857, "Blizzard checkbox-off click sound")
cone:GetScript("OnClick")(cone)
check(Suite.IsRunning("ConeOfPlenty") and cone.pill.text:GetText() == "Active" and cone.check:GetChecked() and sounds[#sounds] == 856,
  "clicking the row turns it back on")
Suite.SetEnabled("water", false)
check(P.rows[6].pill.text:GetText() == "Off" and P.summary:GetText() == "5 of 7 active  ||  /frost", "a change from /frost off updates the open panel")
noErrors("toggles")

-- 6. All On / All Off skip the paused row.
P.allOff:GetScript("OnClick")(P.allOff)
local allOff = true
for i, row in ipairs(P.rows) do if i ~= 4 then allOff = allOff and row.pill.text:GetText() == "Off" and not row.check:GetChecked() end end
check(allOff and Suite.CountActive() == 0 and br.pill.text:GetText() == "Paused - standalone loaded", "All Off: every box off, paused row untouched")
check(P.summary:GetText() == "0 of 7 active  ||  /frost", "summary 0 of 7")
P.allOn:GetScript("OnClick")(P.allOn)
local allOn = true
for i, row in ipairs(P.rows) do if i ~= 4 then allOn = allOn and row.pill.text:GetText() == "Active" and row.check:GetChecked() end end
check(allOn and Suite.CountActive() == 6 and FrostMageSuiteDB.modules.BarrierReef == true, "All On: six active, paused row still paused")

-- 7. Reset Positions.
local FS = _G.FrostSuite_1_0
FS.SaveSuite({ point = "TOP", relPoint = "TOP", x = 5, y = 6, scale = 1.3, locked = false })
W.prints = {}
P.reset:GetScript("OnClick")(P.reset)
local s = FS.Suite()
check(s.point == "TOPLEFT" and s.relPoint == "CENTER" and s.x == 220 and s.y == 160 and s.scale == 1.0 and s.locked == true,
  "Reset Positions: dock back to its default spot, scale 1.0, locked")
check(#W.prints == 1, "one-line chat confirmation")
noErrors("footer")

-- 8. Combat lockdown: controls disabled, amber subtitle, no layout calls at all, changes refused; back after the fight.
local layoutBefore = layoutCalls
-- In WoW, PLAYER_REGEN_DISABLED fires right before InCombatLockdown() turns true.
W.combat = false; W.fire("PLAYER_REGEN_DISABLED")
local preLockDisabled = true
for _, row in ipairs(P.rows) do preLockDisabled = preLockDisabled and not row.check:IsEnabled() end
check(preLockDisabled and not P.allOn:IsEnabled() and P.subtitle:GetText() == "In combat - changes apply after the fight.",
  "PLAYER_REGEN_DISABLED greys controls even before InCombatLockdown() flips true")
W.combat = true
local disabled = true
for _, row in ipairs(P.rows) do disabled = disabled and not row.check:IsEnabled() end
check(disabled and not P.allOn:IsEnabled() and not P.allOff:IsEnabled() and not P.reset:IsEnabled()
  and not P.modeAuto:IsEnabled() and not P.modeRaid:IsEnabled() and not P.modeLevel:IsEnabled(),
  "in combat: every checkbox, mode button and footer button disabled")
check(P.subtitle:GetText() == "In combat - changes apply after the fight." and near(P.subtitle.color, "ffd166"), "in combat: amber subtitle")
local hw = P.rows[1]
hw.check:SetChecked(false); hw.check:GetScript("OnClick")(hw.check)
hw:GetScript("OnClick")(hw)
check(Suite.IsEnabled("HoldTheWeather") and hw.check:GetChecked(), "in combat: a click changes nothing and the checkbox snaps back")
check(P.AllOff() == false and P.AllOn() == false and P.ResetPositions() == false and Suite.CountActive() == 6, "in combat: footer actions refused")
P.head:GetScript("OnDragStart")(P.head)
check(not f.moving, "in combat: the panel can't be dragged")
added = {}
hw:GetScript("OnEnter")(hw)
check(added[1] == "Changes wait until the fight ends.", "in combat: row tooltip explains the wait")
W.slash("/frost", ""); W.slash("/frost", "")   -- closing and opening in combat is fine (no layout)
Suite.SetEnabled("scroll", false)               -- /frost off still works in combat; the panel follows
check(P.rows[7].pill.text:GetText() == "Off", "in combat: the panel still shows changes made by /frost")
check(#combatLayout == 0 and layoutCalls == layoutBefore, "in combat: 0 layout calls (" .. table.concat(combatLayout, ",") .. ")")
W.combat = false; W.fire("PLAYER_REGEN_ENABLED")
local back = true
for i, row in ipairs(P.rows) do back = back and (row.check:IsEnabled() == (i ~= 4)) end
check(back and P.allOn:IsEnabled() and P.allOff:IsEnabled() and P.reset:IsEnabled()
  and P.modeAuto:IsEnabled() and P.modeRaid:IsEnabled() and P.modeLevel:IsEnabled()
  and P.subtitle:GetText() == "Pick which Frost helpers are on. All 7 start on.", "after combat: controls back, normal subtitle")
check(layoutCalls == layoutAtLoad, "the panel never re-lays itself out after load")
Suite.SetEnabled("scroll", true)
noErrors("combat")

-- 9. Every panel string fits its column at 12 pt FRIZQT (16 pt title scaled 4/3) with no missing glyphs.
local function fits(str, w, scale)
  local px, missing = width(str); px = px * (scale or 1)
  return px <= w and missing == 0, px, missing
end
local all = true
local function want(str, w, label, scale)
  local ok, px, missing = fits(str, w, scale)
  if not ok then io.write(("  %s: %.1f px of %d, %d missing\n"):format(label, px, w, missing)) end
  all = all and ok
end
for _, m in ipairs(Suite.ListModules()) do want(m.name, 292, m.id .. " name"); want(m.desc, 292, m.id .. " desc") end
for _, st in pairs(Suite.STATUS_TEXT) do want(st, 168 - 8, "pill " .. st) end
want(P.TEXT.title, 476, "title", 4 / 3); want(P.TEXT.subtitle, 476, "subtitle"); want(P.TEXT.combat, 476, "combat")
want(P.TEXT.allOn, 86 - 16, "All On"); want(P.TEXT.allOff, 86 - 16, "All Off"); want(P.TEXT.reset, 132 - 16, "Reset Positions")
want(P.TEXT.auto, 70 - 16, "Auto"); want(P.TEXT.raid, 70 - 16, "Raid"); want(P.TEXT.leveling, 90 - 16, "Leveling")
want(P.TEXT.summary:format(7, 7) .. "  ||  /frost", 212, "summary")
check(all, "every string fits its column with no missing FRIZQT glyphs")
local src = io.open("Panel.lua"):read("*a")
check(not src:find("\226\128\148") and not src:find("\226\134\146"), "no em-dash or arrow characters (FRIZQT has neither)")
check(not src:find("%.ogg") and not src:find("%.mp3") and not src:find("%.blp") and not src:find("CastSpell"), "no custom sounds, no casting")
noErrors("panel")
W.done("FrostMageSuite panel")
