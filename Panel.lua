-- Frost Mage Suite: the /frost checkbox panel. One row per box (in dock order) with a checkbox, the box's icon, its name and
-- one-line description and a status pill (Active / Off / Paused - standalone loaded), plus All On, All Off and Reset Positions.
-- Layout follows UI Bot's frost-mage-suite-ui-spec.md (580 x 488, 7 rows of 44 px, plus Auto / Raid / Leveling). Every frame is built and placed once,
-- when the addon loads; after that the panel only changes text, colours, checks and enabled states, so nothing moves or
-- resizes in combat. In combat the checkboxes and footer buttons are disabled and the subtitle says changes wait for the
-- end of the fight; PLAYER_REGEN_ENABLED turns them back on. Blizzard textures, sounds and fonts only, plus our own icon.
-- Written from scratch (MIT).
local _, ns = ...
local S, Core, FS = ns.Suite, ns.Core, ns.FrostSuite
local L = Core.L

local P = { rows = {} }
ns.Panel = P

P.NAME = "FrostMageSuitePanel"
P.ICON = "Interface\\AddOns\\FrostMageSuite\\Media\\icon"
-- Geometry (spec section 3). x from the panel's left edge, y down from its top.
P.G = { W = 580, H = 488, PAD = 16, INNER = 548,
  ICON_X = 16, ICON_Y = -18, ICON = 28, TITLE_X = 52, TITLE_Y = -14, SUB_Y = -38, HEAD_TEXT_W = 476,
  DIV1_Y = -64, ROWS_Y = -72, ROW_H = 44, ROW_GAP = 4, MODE_Y = -412, MODE_H = 22, DIV2_Y = -444,
  CHECK_X = 8, CHECK = 26, MOD_ICON_X = 40, MOD_ICON = 24, TEXT_X = 72, TEXT_W = 292, NAME_Y = -6, DESC_Y = -22,
  PILL_W = 168, PILL_H = 22, PILL_RIGHT = 8,
  FOOT_Y = -452, FOOT_H = 24, ALLON_X = 0, ALLON_W = 86, ALLOFF_X = 94, ALLOFF_W = 86, RESET_X = 188, RESET_W = 132,
  SUMMARY_X = 336, SUMMARY_W = 212,
  AUTO_X = 0, AUTO_W = 70, RAID_X = 78, RAID_W = 70, LEVEL_X = 156, LEVEL_W = 90 }
-- Palette (spec section 2); all text pairs pass WCAG AA (lowest 9.67:1).
P.COLOR = {
  FrostNight = { 0.04, 0.08, 0.16, 0.95 }, FrostEdge = { 0.41, 0.80, 0.94, 1 }, Divider = { 0.41, 0.80, 0.94, 0.45 },
  RowSlate = { 0.06, 0.12, 0.22, 0.96 }, RowEdge = { 0.12, 0.23, 0.37, 1 },
  FrostTitle = { 0.75, 0.94, 1.00 }, Snow = { 1, 1, 1 }, Mist = { 0.74, 0.83, 0.90 }, LabelGold = { 1.00, 0.82, 0.00 },
  PausedAmber = { 1.00, 0.82, 0.40 },
}
P.PILL = {
  enabled = { text = { 0.50, 1.00, 0.83 }, bg = { 0.05, 0.17, 0.14, 0.98 }, edge = { 0.18, 0.83, 0.75, 1 } },
  disabled = { text = { 0.74, 0.83, 0.90 }, bg = { 0.09, 0.13, 0.22, 0.98 }, edge = { 0.20, 0.29, 0.42, 1 } },
  paused_standalone = { text = { 1.00, 0.82, 0.40 }, bg = { 0.17, 0.13, 0.04, 0.98 }, edge = { 0.54, 0.42, 0.11, 1 } },
}
P.TEXT = {
  title = L["Frost Mage Suite"],
  subtitle = L["Pick which Frost helpers are on. All 7 start on."],
  combat = L["In combat - changes apply after the fight."],
  allOn = L["All On"], allOff = L["All Off"], reset = L["Reset Positions"],
  auto = L["Auto"], raid = L["Raid"], leveling = L["Leveling"],
  summary = L["%d of %d active"],
  paused = L["Standalone %s is loaded. Disable it at the character screen to use the suite copy."],
  clickOff = L["Click to turn this box off."], clickOn = L["Click to turn this box on."],
  waits = L["Changes wait until the fight ends."],
}

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
local function backdrop(f, bg, edge, edgeSize, inset)
  f:SetBackdrop({ bgFile = FS.C.BG, edgeFile = FS.C.BORDER, edgeSize = edgeSize,
    insets = { left = inset, right = inset, top = inset, bottom = inset } })
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
  f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
end
local function click(on)
  if PlaySound and SOUNDKIT then
    pcall(PlaySound, on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
  end
end
local function setEnabled(w, on) if on then w:Enable() else w:Disable() end end
function P.InCombat() return S.InCombat() end

-- ---------- tooltips ----------
local function rowTip(row)
  local m = row.module
  if not m then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(m.name, P.COLOR.FrostTitle[1], P.COLOR.FrostTitle[2], P.COLOR.FrostTitle[3])
  if m.pausedByStandalone then
    GameTooltip:AddLine(P.TEXT.paused:format(m.standaloneAddon), 1, 1, 1, true)
  elseif P.InCombat() then
    GameTooltip:AddLine(P.TEXT.waits, 1, 1, 1, true)
  else
    GameTooltip:AddLine(m.enabled and P.TEXT.clickOff or P.TEXT.clickOn, 1, 1, 1, true)
  end
  GameTooltip:Show()
end
local function hideTip() GameTooltip:Hide() end

-- ---------- actions ----------
function P.Toggle(id, on)
  local m
  for _, x in ipairs(S.ListModules()) do if x.id == id then m = x end end
  if not m or m.pausedByStandalone or P.InCombat() then P.Refresh(); return false end
  click(on)
  S.SetEnabled(id, on)
  P.Refresh()
  return true
end
function P.AllOn() if P.InCombat() then return false end click(true); S.SetAllEnabled(true); P.Refresh(); return true end
function P.AllOff() if P.InCombat() then return false end click(false); S.SetAllEnabled(false); P.Refresh(); return true end
function P.ResetPositions() if P.InCombat() then return false end click(true); S.ResetPositions(); P.Refresh(); return true end
function P.SetMode(mode)
  if P.InCombat() then return false end
  if not (S.SetMode and S.SetMode(mode)) then return false end
  click(true); P.Refresh(); return true
end

-- ---------- build (once, at load) ----------
local function buildRow(panel, i)
  local G = P.G
  local row = CreateFrame("Button", nil, panel, "BackdropTemplate")
  row:SetSize(G.INNER, G.ROW_H)
  row:SetPoint("TOPLEFT", panel, "TOPLEFT", G.PAD, G.ROWS_Y - (i - 1) * (G.ROW_H + G.ROW_GAP))
  backdrop(row, P.COLOR.RowSlate, P.COLOR.RowEdge, 10, 2)
  row:SetScript("OnEnter", rowTip)
  row:SetScript("OnLeave", hideTip)

  local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  cb:SetSize(G.CHECK, G.CHECK)
  cb:SetPoint("LEFT", row, "LEFT", G.CHECK_X, 0)
  cb:SetMotionScriptsWhileDisabled(true)   -- a paused row's checkbox still shows why on hover
  cb:SetScript("OnEnter", function() rowTip(row) end)
  cb:SetScript("OnLeave", hideTip)
  cb:SetScript("OnClick", function(self) if row.module then P.Toggle(row.module.id, self:GetChecked() and true or false) end end)
  row:SetScript("OnClick", function()   -- clicking anywhere on the row is the same as clicking its checkbox
    if row.module and cb:IsEnabled() then P.Toggle(row.module.id, not row.module.enabled) end
  end)
  row.check = cb

  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(G.MOD_ICON, G.MOD_ICON)
  icon:SetPoint("LEFT", row, "LEFT", G.MOD_ICON_X, 0)
  row.icon = icon

  local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  name:SetPoint("TOPLEFT", row, "TOPLEFT", G.TEXT_X, G.NAME_Y)
  name:SetWidth(G.TEXT_W); name:SetJustifyH("LEFT"); name:SetWordWrap(false)
  row.name = name
  local desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  desc:SetPoint("TOPLEFT", row, "TOPLEFT", G.TEXT_X, G.DESC_Y)
  desc:SetWidth(G.TEXT_W); desc:SetJustifyH("LEFT"); desc:SetWordWrap(false)
  row.desc = desc

  local pill = CreateFrame("Frame", nil, row, "BackdropTemplate")
  pill:SetSize(G.PILL_W, G.PILL_H)
  pill:SetPoint("RIGHT", row, "RIGHT", -G.PILL_RIGHT, 0)
  pill.text = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  pill.text:SetPoint("CENTER", pill, "CENTER", 0, 0)
  pill.text:SetWidth(G.PILL_W - 8); pill.text:SetJustifyH("CENTER"); pill.text:SetWordWrap(false)
  row.pill = pill
  return row
end

local function footerButton(panel, x, w, label, fn)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetSize(w, P.G.FOOT_H)
  b:SetPoint("TOPLEFT", panel, "TOPLEFT", P.G.PAD + x, P.G.FOOT_Y)
  b:SetText(label)
  b:SetScript("OnClick", fn)
  return b
end

local function divider(panel, y)
  local t = panel:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(P.COLOR.Divider[1], P.COLOR.Divider[2], P.COLOR.Divider[3], P.COLOR.Divider[4])
  t:SetSize(P.G.INNER, 1)
  t:SetPoint("TOPLEFT", panel, "TOPLEFT", P.G.PAD, y)
  return t
end

function P.Build()
  if P.frame then return P.frame end
  local G = P.G
  local f = CreateFrame("Frame", P.NAME, UIParent, "BackdropTemplate")
  P.frame = f
  f:SetSize(G.W, G.H)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  backdrop(f, P.COLOR.FrostNight, P.COLOR.FrostEdge, 14, 3)
  f:Hide()
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, P.NAME) end   -- Escape closes it

  -- Header: drag here to move the panel (never in combat).
  local head = CreateFrame("Frame", nil, f)
  head:SetSize(G.INNER, 48)
  head:SetPoint("TOPLEFT", f, "TOPLEFT", G.PAD, -12)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() if not P.InCombat() then f:StartMoving() end end)
  head:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  P.head = head

  local icon = f:CreateTexture(nil, "ARTWORK")
  icon:SetSize(G.ICON, G.ICON)
  icon:SetPoint("TOPLEFT", f, "TOPLEFT", G.ICON_X, G.ICON_Y)
  icon:SetTexture(P.ICON)
  P.icon = icon
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", G.TITLE_X, G.TITLE_Y)
  title:SetText(P.TEXT.title); color(title, P.COLOR.FrostTitle)
  P.title = title
  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sub:SetPoint("TOPLEFT", f, "TOPLEFT", G.TITLE_X, G.SUB_Y)
  sub:SetWidth(G.HEAD_TEXT_W); sub:SetJustifyH("LEFT"); sub:SetWordWrap(false)
  P.subtitle = sub
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
  P.close = close

  P.div1, P.div2 = divider(f, G.DIV1_Y), divider(f, G.DIV2_Y)
  for i = 1, #S.ORDER do P.rows[i] = buildRow(f, i) end

  local function modeButton(x, w, label, mode)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(w, G.MODE_H)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", G.PAD + x, G.MODE_Y)
    b:SetText(label)
    b:SetScript("OnClick", function() P.SetMode(mode) end)
    return b
  end
  P.modeAuto = modeButton(G.AUTO_X, G.AUTO_W, P.TEXT.auto, "auto")
  P.modeRaid = modeButton(G.RAID_X, G.RAID_W, P.TEXT.raid, "raid")
  P.modeLevel = modeButton(G.LEVEL_X, G.LEVEL_W, P.TEXT.leveling, "leveling")

  P.allOn = footerButton(f, G.ALLON_X, G.ALLON_W, P.TEXT.allOn, P.AllOn)
  P.allOff = footerButton(f, G.ALLOFF_X, G.ALLOFF_W, P.TEXT.allOff, P.AllOff)
  P.reset = footerButton(f, G.RESET_X, G.RESET_W, P.TEXT.reset, P.ResetPositions)
  local sum = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sum:SetPoint("TOPLEFT", f, "TOPLEFT", G.PAD + G.SUMMARY_X, G.FOOT_Y - 5)
  sum:SetWidth(G.SUMMARY_W); sum:SetJustifyH("RIGHT"); sum:SetWordWrap(false)
  color(sum, P.COLOR.LabelGold)
  P.summary = sum

  f:SetScript("OnShow", function() P.Refresh() end)
  f:SetScript("OnHide", hideTip)
  return f
end

-- ---------- refresh: text, colours, checks and enabled states only (safe in combat) ----------
function P.Refresh(forceCombat)
  local f = P.frame
  if not f then return end
  local combat = (forceCombat ~= nil) and forceCombat or P.InCombat()
  P.combat = combat
  P.subtitle:SetText(combat and P.TEXT.combat or P.TEXT.subtitle)
  color(P.subtitle, combat and P.COLOR.PausedAmber or P.COLOR.Mist)
  local list = S.ListModules()
  for i, row in ipairs(P.rows) do
    local m = list[i]
    row.module = m
    if m then
      row:Show()
      local paused = m.pausedByStandalone
      local on = m.status == S.ENABLED
      row.icon:SetTexture(m.icon)
      row.icon:SetDesaturated(not on)
      row.name:SetText(m.name); row.desc:SetText(m.desc)
      color(row.name, on and P.COLOR.FrostTitle or P.COLOR.Mist)
      color(row.desc, on and P.COLOR.Snow or P.COLOR.Mist)
      row.check:SetChecked(m.enabled and not paused)
      setEnabled(row.check, not paused and not combat)
      row.check:SetAlpha(paused and 0.5 or 1)
      local pill = P.PILL[m.status] or P.PILL.disabled
      row.pill.text:SetText(m.statusText)
      color(row.pill.text, pill.text)
      row.pill:SetBackdropColor(pill.bg[1], pill.bg[2], pill.bg[3], pill.bg[4])
      row.pill:SetBackdropBorderColor(pill.edge[1], pill.edge[2], pill.edge[3], pill.edge[4])
      row.state = paused and "paused" or (on and "active" or "off")
    else
      row:Hide()
    end
  end
  for _, b in ipairs({ P.allOn, P.allOff, P.reset, P.modeAuto, P.modeRaid, P.modeLevel }) do setEnabled(b, not combat) end
  local mode = S.GetMode and S.GetMode() or "auto"
  if P.modeAuto then P.modeAuto:SetAlpha(mode == "auto" and 1 or 0.7) end
  if P.modeRaid then P.modeRaid:SetAlpha(mode == "raid" and 1 or 0.7) end
  if P.modeLevel then P.modeLevel:SetAlpha(mode == "leveling" and 1 or 0.7) end
  local n, total = S.CountActive()
  P.summary:SetText(P.TEXT.summary:format(n, total) .. "  ||  /frost")
end

-- /frost (and /frostsuite) with no word: open the panel, or close it when it is already open.
function P.Toggle_Panel()
  local f = P.Build()
  if f:IsShown() then f:Hide() else P.Refresh(); f:Show() end
  return true
end
function P.IsShown() return P.frame ~= nil and P.frame:IsShown() end

local function onChange() if P.IsShown() then P.Refresh() end end
local function onEvent(_, event)
  if not P.IsShown() then return end
  if event == "PLAYER_REGEN_DISABLED" then P.Refresh(true)
  elseif event == "PLAYER_REGEN_ENABLED" then P.Refresh(false)
  else P.Refresh() end
end
P.OnChange = onChange
P.Build()
S.RegisterPanelHandler(P.Toggle_Panel)
S.RegisterCallback(onChange)
-- The panel frame itself hears combat start and end (no extra frame): controls disable and come back.
P.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
P.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
P.frame:SetScript("OnEvent", onEvent)
