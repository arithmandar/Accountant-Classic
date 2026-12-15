-----------------------------------------------------------------------
-- Description: The analysis window, a third window next to the main and
-- the currency window. It shows reports built from the history ledger
-- (Core/History.lua) and shares the window position with the other two
-- (profile.AcFramePoint).
--
-- Overview page: income and expense per day as bars and the closing
-- balance as a curve over the last DAYS days, for all characters or one.
-- Transfers (the Warband bank) are not counted as income or expense.
-----------------------------------------------------------------------

local _G = getfenv(0)
---@class ACNamespace
local private = select(2, ...)

local format = string.format
local floor, max, log10 = math.floor, math.max, math.log10
local tsort = table.sort
local CreateFrame, UIParent, GameTooltip = _G.CreateFrame, _G.UIParent, _G.GameTooltip
local C_CurrencyInfo = _G.C_CurrencyInfo
local GetCoinTextureString = C_CurrencyInfo.GetCoinTextureString
local L = LibStub("AceLocale-3.0"):GetLocale(private.addon_name)
local LibDD = LibStub:GetLibrary("LibUIDropDownMenu-4.0") --[[@as ACLibUIDropDownMenu]]
local History = private.History
local Realm = private.Realm
local classic = private.Client.isAnyClassic

local FRAME_NAME = "AccountantClassicAnalysisFrame"
local ICON = "Interface\\Icons\\INV_Misc_Note_01"
local DAYS = 30
local ALL = "All"

-- Chart layout, relative to the top left of the window.
local PLOT_LEFT, PLOT_WIDTH = 72, 534
local FLOW_TOP, FLOW_HEIGHT = -112, 146
local BALANCE_TOP, BALANCE_HEIGHT = -292, 146
local GRID_STEPS = 4
local SLOT = PLOT_WIDTH / DAYS

local COLOR_INCOME = { 0.25, 0.80, 0.30 }
local COLOR_EXPENSE = { 0.90, 0.28, 0.22 }
local COLOR_BALANCE = { 1.00, 0.82, 0.00 }

---@type string charKey, or ALL
local selectedScope = ALL

---@return ACAddon?
local function getAddon()
	return _G.Accountant_Classic
end

---@param copper integer?
---@return string
local function money(copper)
	if not copper then return "-" end
	local negative = copper < 0
	local abs = negative and -copper or copper
	local text = GetCoinTextureString and GetCoinTextureString(abs) or History.FormatCopper(abs)
	if negative then return "|cffff2020-"..text.."|r" end
	return text
end

---Short axis label, e.g. "2.5g", "40s", "7c".
---@param copper number
---@return string
local function shortMoney(copper)
	local function trim(value, unit)
		if value == floor(value) then return format("%d%s", value, unit) end
		return format("%.1f%s", value, unit)
	end
	if copper <= 0 then return "0" end
	if copper >= 10000 then return trim(copper / 10000, "g") end
	if copper >= 100 then return trim(copper / 100, "s") end
	return format("%dc", floor(copper + 0.5))
end

---Top of a chart axis: GRID_STEPS round steps covering value.
---@param value number
---@return number
local function axisMax(value)
	if value <= 0 then return GRID_STEPS * 10000 end
	local raw = value / GRID_STEPS
	if raw <= 1 then return GRID_STEPS end
	local magnitude = 10 ^ floor(log10(raw))
	local norm = raw / magnitude
	local step = (norm <= 1 and 1) or (norm <= 2 and 2) or (norm <= 2.5 and 2.5) or (norm <= 5 and 5) or 10
	return step * magnitude * GRID_STEPS
end

---@param day integer YYYYMMDD
---@return string
local function shortDate(day)
	return format("%d/%d", floor(day / 100) % 100, day % 100)
end

---@param day integer YYYYMMDD
---@return string
local function longDate(day)
	return format("%d/%02d/%02d", floor(day / 10000), floor(day / 100) % 100, day % 100)
end

-----------------------------------------------------------------------
-- Window
-----------------------------------------------------------------------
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

---@param name string?
---@param font string
---@param point FramePoint
---@param x number
---@param y number
---@param justify JustifyHorizontal?
---@return FontString
local function text(name, font, point, x, y, justify)
	local object = frame:CreateFontString(name and (FRAME_NAME..name), "OVERLAY", font)
	object:SetPoint(point, frame, "TOPLEFT", x, y)
	if justify then object:SetJustifyH(justify) end
	return object
end

frame.TitleText = text("TitleText", "GameFontHighlight", "TOP", 320, -21)
frame.TitleText:SetSize(620, 14)
frame.TitleText:SetText(format("%s - %s", L["Accountant Classic"], L["Analysis"]))

-- Totals of the period, laid out like the main window.
text(nil, "GameFontHighlightSmall", "TOPLEFT", 75, -40):SetText(L["Total Incomings"])
text(nil, "GameFontHighlightSmall", "TOPLEFT", 75, -56):SetText(L["Total Outgoings"])
text(nil, "GameFontHighlightSmall", "TOPLEFT", 75, -72):SetText(L["Net Profit / Loss"])
frame.IncomeValue = text("IncomeValue", "NumberFontNormal", "TOPRIGHT", 330, -40)
frame.ExpenseValue = text("ExpenseValue", "NumberFontNormal", "TOPRIGHT", 330, -56)
frame.NetValue = text("NetValue", "NumberFontNormal", "TOPRIGHT", 330, -72)
frame.BalanceValue = text("BalanceValue", "GameFontHighlightSmall", "TOPRIGHT", 616, -72, "RIGHT")

frame.FlowTitle = text("FlowTitle", "GameFontNormal", "TOPLEFT", 24, FLOW_TOP + 24)
frame.FlowTitle:SetText(format(L["Daily income and expense (last %d days)"], DAYS))
frame.BalanceTitle = text("BalanceTitle", "GameFontNormal", "TOPLEFT", 24, BALANCE_TOP + 24)
frame.BalanceTitle:SetText(format(L["Balance (last %d days)"], DAYS))

---Colour square and caption, placed right to left.
---@param color number[]
---@param caption string
---@param anchor Region? Entry to the right of this one; nil for the first entry
---@return Texture swatch
local function legend(color, caption, anchor)
	local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetText(caption)
	if anchor then
		label:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
	else
		label:SetPoint("TOPRIGHT", frame, "TOPLEFT", PLOT_LEFT + PLOT_WIDTH, FLOW_TOP + 22)
	end
	local swatch = frame:CreateTexture(nil, "OVERLAY")
	swatch:SetSize(10, 10)
	swatch:SetColorTexture(color[1], color[2], color[3])
	swatch:SetPoint("RIGHT", label, "LEFT", -4, 0)
	return swatch
end
legend(COLOR_INCOME, L["Incomings"], legend(COLOR_EXPENSE, L["Outgoings"]))

frame.EmptyText = text("EmptyText", "GameFontDisable", "CENTER", 320, -280)
frame.EmptyText:SetText(L["No history recorded yet."])
frame.EmptyText:Hide()

local close = CreateFrame("Button", FRAME_NAME.."CloseButton", frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", classic and 3 or 0, classic and -12 or -16)

---@param name string
---@param caption string
---@param point FramePoint
---@param relative Region
---@param relativePoint FramePoint
---@param x number
---@param click fun(self: Button)
---@return Button
local function actionButton(name, caption, point, relative, relativePoint, x, click)
	local button = CreateFrame("Button", name, frame, "UIPanelButtonTemplate") --[[@as Button]]
	button:SetSize(92, 22)
	button:SetText(caption)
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

-----------------------------------------------------------------------
-- Charts
-----------------------------------------------------------------------
---Plot area with horizontal grid lines and axis labels.
---@param name string
---@param top number
---@param height number
---@return ACAnalysisPlot
local function createPlot(name, top, height)
	local plot = CreateFrame("Frame", FRAME_NAME..name, frame) --[[@as ACAnalysisPlot]]
	plot:SetSize(PLOT_WIDTH, height)
	plot:SetPoint("TOPLEFT", frame, "TOPLEFT", PLOT_LEFT, top)
	local bg = plot:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.25)
	plot.grid, plot.labels = {}, {}
	for step = 0, GRID_STEPS do
		local line = plot:CreateTexture(nil, "BORDER")
		line:SetHeight(1)
		line:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, height * step / GRID_STEPS)
		line:SetPoint("BOTTOMRIGHT", plot, "BOTTOMRIGHT", 0, height * step / GRID_STEPS)
		line:SetColorTexture(1, 1, 1, step == 0 and 0.35 or 0.10)
		plot.grid[step] = line
		local label = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetPoint("RIGHT", plot, "BOTTOMLEFT", -4, height * step / GRID_STEPS)
		label:SetJustifyH("RIGHT")
		plot.labels[step] = label
	end
	return plot
end

---@param plot ACAnalysisPlot
---@param top number Axis maximum in copper
local function setAxis(plot, top)
	for step = 0, GRID_STEPS do
		plot.labels[step]:SetText(shortMoney(top * step / GRID_STEPS))
	end
end

local flowPlot = createPlot("FlowPlot", FLOW_TOP, FLOW_HEIGHT)
local balancePlot = createPlot("BalancePlot", BALANCE_TOP, BALANCE_HEIGHT)
local canDrawLines = balancePlot.CreateLine ~= nil
local barWidth = max(2, floor(SLOT * 0.36))

---@type ACAnalysisDay[]
local slots = {}
for i = 1, DAYS do
	local x = (i - 1) * SLOT
	local slot = {} --[[@as ACAnalysisDay]]
	slot.income = flowPlot:CreateTexture(nil, "ARTWORK")
	slot.income:SetColorTexture(COLOR_INCOME[1], COLOR_INCOME[2], COLOR_INCOME[3])
	slot.income:SetWidth(barWidth)
	slot.income:SetPoint("BOTTOMRIGHT", flowPlot, "BOTTOMLEFT", x + SLOT / 2, 0)
	slot.expense = flowPlot:CreateTexture(nil, "ARTWORK")
	slot.expense:SetColorTexture(COLOR_EXPENSE[1], COLOR_EXPENSE[2], COLOR_EXPENSE[3])
	slot.expense:SetWidth(barWidth)
	slot.expense:SetPoint("BOTTOMLEFT", flowPlot, "BOTTOMLEFT", x + SLOT / 2, 0)
	slot.dot = balancePlot:CreateTexture(nil, "OVERLAY")
	slot.dot:SetSize(5, 5)
	slot.dot:SetColorTexture(COLOR_BALANCE[1], COLOR_BALANCE[2], COLOR_BALANCE[3])
	if canDrawLines and i > 1 then
		slot.line = balancePlot:CreateLine(nil, "ARTWORK")
		slot.line:SetThickness(2)
		slot.line:SetColorTexture(COLOR_BALANCE[1], COLOR_BALANCE[2], COLOR_BALANCE[3], 0.9)
	end
	slot.dateText = balancePlot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	slot.dateText:SetPoint("TOP", balancePlot, "BOTTOMLEFT", x + SLOT / 2, -4)

	-- Hover column across both charts.
	local hit = CreateFrame("Frame", nil, frame) --[[@as ACAnalysisHit]]
	hit:SetPoint("TOPLEFT", flowPlot, "TOPLEFT", x, 0)
	hit:SetPoint("BOTTOMRIGHT", balancePlot, "BOTTOMLEFT", x + SLOT, 0)
	hit:SetFrameLevel(balancePlot:GetFrameLevel() + 2)
	hit:EnableMouse(true)
	local highlight = hit:CreateTexture(nil, "BACKGROUND")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.08)
	highlight:Hide()
	hit.index = i
	hit:SetScript("OnEnter", function(self)
		highlight:Show()
		local data = slots[self.index].data
		if not data then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(longDate(data.day))
		if data.noData then
			GameTooltip:AddLine(L["Not tracked yet"], 0.6, 0.6, 0.6)
		else
			GameTooltip:AddDoubleLine(L["Incomings"], money(data.income), 1, 1, 1, 1, 1, 1)
			GameTooltip:AddDoubleLine(L["Outgoings"], money(data.expense), 1, 1, 1, 1, 1, 1)
			GameTooltip:AddDoubleLine(L["Net Profit / Loss"], money(data.net), 1, 1, 1, 1, 1, 1)
		end
		if data.balance then
			GameTooltip:AddDoubleLine(L["Balance"], money(data.balance), 1, 0.82, 0, 1, 1, 1)
			if data.carried then
				GameTooltip:AddLine(L["No record that day; the last known balance is shown."], 0.6, 0.6, 0.6, true)
			end
		end
		GameTooltip:Show()
	end)
	hit:SetScript("OnLeave", function()
		highlight:Hide()
		GameTooltip:Hide()
	end)
	slot.hit = hit
	slots[i] = slot
end

-----------------------------------------------------------------------
-- Scope dropdown
-----------------------------------------------------------------------
local refresh

---@return ACHistoryScope?
local function currentScope()
	if selectedScope == ALL then return nil end
	return { char = selectedScope }
end

---@param key string
---@param node ACHistoryChar
---@return string
local function charLabel(key, node)
	local name = (private.GetClassColorPrefix(node.class))..(node.name or key).."|r"
	local realm = Realm.DisplayName(node.server or "", L["Unknown Realm"])
	if node.deleted then
		return format("%s - %s |cff808080(%s)|r", name, realm, L["Removed character"])
	end
	return format("%s - %s", name, realm)
end

local dropDown = LibDD:Create_UIDropDownMenu(FRAME_NAME.."ScopeDropDown", frame)
dropDown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -38)

---@param self ACDropDownButton
local function onScopeClick(self)
	selectedScope = self.value
	LibDD:UIDropDownMenu_SetSelectedValue(dropDown, self.value)
	refresh()
end

local function initScopeDropDown()
	local info = LibDD:UIDropDownMenu_CreateInfo()
	info.text = L["All Chars"]
	info.value = ALL
	info.func = onScopeClick
	info.checked = selectedScope == ALL
	LibDD:UIDropDownMenu_AddButton(info)
	local db = History:GetDB()
	if not db then return end
	local keys = {}
	for key in pairs(db.chars) do keys[#keys + 1] = key end
	tsort(keys, function(a, b)
		local na, nb = db.chars[a], db.chars[b]
		if (na.deleted ~= nil) ~= (nb.deleted ~= nil) then return nb.deleted ~= nil end
		return a < b
	end)
	for _, key in ipairs(keys) do
		info = LibDD:UIDropDownMenu_CreateInfo()
		info.text = charLabel(key, db.chars[key])
		info.value = key
		info.func = onScopeClick
		info.checked = selectedScope == key
		LibDD:UIDropDownMenu_AddButton(info)
	end
end

local function setupScopeDropDown()
	local db = History:GetDB()
	if selectedScope ~= ALL and not (db and db.chars[selectedScope]) then selectedScope = ALL end
	LibDD:UIDropDownMenu_Initialize(dropDown, initScopeDropDown)
	LibDD:UIDropDownMenu_SetWidth(dropDown, 170)
	LibDD:UIDropDownMenu_SetSelectedValue(dropDown, selectedScope)
	if selectedScope == ALL then
		LibDD:UIDropDownMenu_SetText(dropDown, L["All Chars"])
	else
		LibDD:UIDropDownMenu_SetText(dropDown, charLabel(selectedScope, db.chars[selectedScope]))
	end
end

-----------------------------------------------------------------------
-- Drawing
-----------------------------------------------------------------------
---@param slot ACAnalysisDay
---@param bar Texture
---@param value integer
---@param top number
local function setBar(slot, bar, value, top)
	if value > 0 then
		bar:SetHeight(max(1, value / top * FLOW_HEIGHT))
		bar:Show()
	else
		bar:Hide()
	end
end

refresh = function()
	local db = History:GetDB()
	local hasData = db and next(db.chars) ~= nil
	frame.EmptyText:SetShown(not hasData)
	flowPlot:SetShown(hasData)
	balancePlot:SetShown(hasData)
	for i = 1, DAYS do slots[i].hit:SetShown(hasData) end
	if not hasData then
		frame.IncomeValue:SetText("")
		frame.ExpenseValue:SetText("")
		frame.NetValue:SetText("")
		frame.BalanceValue:SetText("")
		return
	end

	local scope = currentScope()
	local today = History.DayKey()
	local fromDay = History.AddDays(today, 1 - DAYS)
	local flows = History:GetDailySeries(scope, fromDay, today)
	local balances = History:GetBalanceSeries(scope, fromDay, today)

	local income, expense, flowMax, balanceMax = 0, 0, 0, 0
	for i = 1, DAYS do
		local p, b = flows[i], balances.total[i]
		income, expense = income + p.income, expense + p.expense
		flowMax = max(flowMax, p.income, p.expense)
		if b.bal then balanceMax = max(balanceMax, b.bal) end
	end
	frame.IncomeValue:SetText(money(income))
	frame.ExpenseValue:SetText(money(expense))
	frame.NetValue:SetText(money(income - expense))
	frame.BalanceValue:SetText(format(L["Balance: %s (%d days ago: %s)"], money(balances.closing), DAYS, money(balances.opening)))

	local flowTop, balanceTop = axisMax(flowMax), axisMax(balanceMax)
	setAxis(flowPlot, flowTop)
	setAxis(balancePlot, balanceTop)

	local prevX, prevY
	for i = 1, DAYS do
		local slot, p, b = slots[i], flows[i], balances.total[i]
		slot.data = {
			day = p.day, income = p.income, expense = p.expense, net = p.net,
			noData = p.noData, balance = b.bal, carried = b.carried,
		}
		setBar(slot, slot.income, p.noData and 0 or p.income, flowTop)
		setBar(slot, slot.expense, p.noData and 0 or p.expense, flowTop)

		local x = (i - 0.5) * SLOT
		local y = b.bal and (b.bal / balanceTop * BALANCE_HEIGHT) or nil
		if y then
			slot.dot:ClearAllPoints()
			slot.dot:SetPoint("CENTER", balancePlot, "BOTTOMLEFT", x, y)
			-- Without lines, every day gets a dot; with lines, only the recorded days.
			slot.dot:SetShown(not canDrawLines or not b.carried)
		else
			slot.dot:Hide()
		end
		if slot.line then
			if y and prevY then
				slot.line:SetStartPoint("BOTTOMLEFT", balancePlot, prevX, prevY)
				slot.line:SetEndPoint("BOTTOMLEFT", balancePlot, x, y)
				slot.line:Show()
			else
				slot.line:Hide()
			end
		end
		prevX, prevY = x, y

		-- Every 5th day, counted back from today so that today is labelled.
		slot.dateText:SetText((DAYS - i) % 5 == 0 and shortDate(p.day) or "")
	end
end

-- Redraw shortly after money changes while the window is open.
local refreshPending = false
hooksecurefunc(History, "Record", function()
	if refreshPending or not frame:IsShown() then return end
	refreshPending = true
	_G.C_Timer.After(0.5, function()
		refreshPending = false
		if frame:IsShown() then refresh() end
	end)
end)

frame:SetScript("OnShow", function(self)
	local addon = getAddon()
	if addon then addon:ApplyWindowPosition(self) end
	_G.SetPortraitTexture(self.Portrait, "player")
	setupScopeDropDown()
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
