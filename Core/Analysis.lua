-----------------------------------------------------------------------
-- Description: The analysis window, a third window next to the main and
-- the currency window. It shows reports built from the history ledger
-- (Core/History.lua) and shares the window position with the other two
-- (profile.AcFramePoint). This first version is the window shell; the
-- report pages are added on top of it.
-----------------------------------------------------------------------

local _G = getfenv(0)
---@class ACNamespace
local private = select(2, ...)

local format = string.format
local CreateFrame, UIParent, GameTooltip = _G.CreateFrame, _G.UIParent, _G.GameTooltip
local L = LibStub("AceLocale-3.0"):GetLocale(private.addon_name)
local History = private.History
local classic = private.Client.isAnyClassic

local FRAME_NAME = "AccountantClassicAnalysisFrame"
local ICON = "Interface\\Icons\\INV_Misc_Note_01"
-- Days covered by the balance summary of the window shell.
local SUMMARY_DAYS = 30

---@return ACAddon?
local function getAddon()
	return _G.Accountant_Classic
end

---@param copper integer?
---@return string
local function money(copper)
	if not copper then return "-" end
	if _G.GetCoinTextureString then
		local text = _G.GetCoinTextureString(copper < 0 and -copper or copper)
		return copper < 0 and ("-"..text) or text
	end
	return History.FormatCopper(copper)
end

local frame = CreateFrame("Frame", FRAME_NAME, UIParent) --[[@as ACAnalysisFrame]]
frame:SetSize(640, 512)
frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -104)
frame:SetToplevel(true)
frame:EnableMouse(true)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()
table.insert(_G.UISpecialFrames, FRAME_NAME)

frame.Portrait = frame:CreateTexture(FRAME_NAME.."Portrait", "BACKGROUND")
frame.Portrait:SetSize(60, 60)
frame.Portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", 7, -6)

local left = frame:CreateTexture(nil, "ARTWORK")
left:SetTexture("Interface\\AddOns\\Accountant_Classic\\Images\\AccountantClassicFrame-Left")
left:SetSize(512, 512)
left:SetPoint("TOPLEFT")
local right = frame:CreateTexture(nil, "ARTWORK")
right:SetTexture("Interface\\AddOns\\Accountant_Classic\\Images\\AccountantClassicFrame-Right")
right:SetSize(128, 512)
right:SetPoint("TOPLEFT", frame, "TOPLEFT", 512, 0)

frame.TitleText = frame:CreateFontString(FRAME_NAME.."TitleText", "ARTWORK", "GameFontHighlight")
frame.TitleText:SetSize(620, 14)
frame.TitleText:SetPoint("TOP", frame, "TOP", 0, -21)
frame.TitleText:SetText(format("%s - %s", L["Accountant Classic"], L["Analysis"]))

frame.Summary = frame:CreateFontString(FRAME_NAME.."Summary", "ARTWORK", "GameFontHighlight")
frame.Summary:SetPoint("TOPLEFT", frame, "TOPLEFT", 75, -48)
frame.Summary:SetJustifyH("LEFT")

frame.Placeholder = frame:CreateFontString(FRAME_NAME.."Placeholder", "ARTWORK", "GameFontDisable")
frame.Placeholder:SetPoint("CENTER", frame, "CENTER", 0, -10)
frame.Placeholder:SetText(L["The analysis pages are under construction."])

local close = CreateFrame("Button", FRAME_NAME.."CloseButton", frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", classic and 3 or 0, classic and -12 or -16)

---@param name string
---@param text string
---@param point FramePoint
---@param relative Region
---@param relativePoint FramePoint
---@param x number
---@param click fun(self: Button)
---@return Button
local function actionButton(name, text, point, relative, relativePoint, x, click)
	local button = CreateFrame("Button", name, frame, "UIPanelButtonTemplate") --[[@as Button]]
	button:SetSize(92, 22)
	button:SetText(text)
	button:SetPoint(point, relative, relativePoint, x, point == "BOTTOMRIGHT" and 17 or 0)
	button:SetScript("OnClick", click)
	return button
end

local exitBtn = actionButton(FRAME_NAME.."ExitButton", _G.ACCLOC_EXIT or L["Exit"], "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, function()
	frame:Hide()
end)
actionButton(FRAME_NAME.."GoldButton", _G.ACCLOC_GOLD or L["Gold"], "TOPRIGHT", exitBtn, "TOPLEFT", 2, function()
	local addon = getAddon()
	if addon then addon:ShowMainWindow(frame) end
end)

---Fills the window from the history ledger.
local function refresh()
	if not History:GetDB() then
		frame.Summary:SetText("")
		return
	end
	local today = History.DayKey()
	local series = History:GetBalanceSeries(nil, History.AddDays(today, 1 - SUMMARY_DAYS), today)
	frame.Summary:SetText(format(L["Balance of the last %d days: %s -> %s"], SUMMARY_DAYS, money(series.opening), money(series.closing)))
end

frame:SetScript("OnShow", function(self)
	local addon = getAddon()
	if addon then addon:ApplyWindowPosition(self) end
	_G.SetPortraitTexture(self.Portrait, "player")
	refresh()
end)
frame:SetScript("OnMouseDown", function(self, button)
	if button == "LeftButton" then self:StartMoving() end
end)
frame:SetScript("OnMouseUp", function(self)
	self:StopMovingOrSizing()
	local addon = getAddon()
	if addon then addon:SaveWindowPosition(self) end
end)

-----------------------------------------------------------------------
-- Title bar button of the main window, left of its close button
-----------------------------------------------------------------------
local main = _G.AccountantClassicFrame
if main then
	local button = CreateFrame("Button", "AccountantClassicFrameAnalysisButton", main)
	button:SetSize(18, 18)
	-- Inside the title bar of the frame art, left of the close button slot.
	button:SetPoint("TOPRIGHT", main, "TOPRIGHT", -30, -18)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	button:SetNormalTexture(icon)
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnMouseDown", function() icon:SetTexCoord(0.12, 0.88, 0.12, 0.88) end)
	button:SetScript("OnMouseUp", function() icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end)
	button:SetScript("OnClick", function()
		local addon = getAddon()
		if addon then addon:ShowAnalysisWindow() end
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
		GameTooltip:SetText(L["Analysis"])
		GameTooltip:AddLine(L["Open the analysis window."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	main.AnalysisButton = button
end
