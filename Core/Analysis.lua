-----------------------------------------------------------------------
-- Description: The analysis window, a third window next to the main and
-- the currency window. It shows reports built from the history ledger
-- (Core/History.lua) and shares the window position with the other two
-- (profile.AcFramePoint).
--
-- The header (totals of the period, character dropdown, balance) is shared
-- by the pages, which are chosen with the tabs below it:
-- - Overview: income and expense per day as bars and the closing balance
--   as a curve over the last DAYS days
-- - Categories: income and expense of each category, ranked
-- - Zones, Hours: to come
-- Transfers (the Warband bank) are never counted as income or expense.
-----------------------------------------------------------------------

local _G = getfenv(0)
---@class ACNamespace
local private = select(2, ...)

local pairs, ipairs, next, tostring = _G.pairs, _G.ipairs, _G.next, _G.tostring
local format = string.format
local floor, max, log10 = math.floor, math.max, math.log10
local tsort = table.sort
local CreateFrame, UIParent, GameTooltip = _G.CreateFrame, _G.UIParent, _G.GameTooltip
-- C_CurrencyInfo.GetCoinTextureString replaces the deprecated global; keep the global
-- as a fallback for clients without it.
local C_CurrencyInfo = _G.C_CurrencyInfo
local GetCoinTextureString = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or _G.GetCoinTextureString
local L = LibStub("AceLocale-3.0"):GetLocale(private.addon_name)
local LibDD = LibStub:GetLibrary("LibUIDropDownMenu-4.0") --[[@as ACLibUIDropDownMenu]]
local History = private.History
local Realm = private.Realm
local classic = private.Client.isAnyClassic

local FRAME_NAME = "AccountantClassicAnalysisFrame"
local ICON = "Interface\\Icons\\INV_Misc_Note_01"
local DAYS = 30
local ALL = "All"

-- Layout, relative to the top left of the window.
local CONTENT_LEFT, CONTENT_RIGHT = 24, 616
local TABS_TOP = -90
local PLOT_LEFT, PLOT_WIDTH = 72, 534
local FLOW_TOP, FLOW_HEIGHT = -140, 114
local BALANCE_TOP, BALANCE_HEIGHT = -288, 146
local GRID_STEPS = 4
local SLOT = PLOT_WIDTH / DAYS
local RANK_TOP, RANK_ROW_HEIGHT, RANK_ROWS = -142, 24, 12
local RANK_COLUMN_WIDTH = 284

local COLOR_INCOME = { 0.25, 0.80, 0.30 }
local COLOR_EXPENSE = { 0.90, 0.28, 0.22 }
local COLOR_BALANCE = { 1.00, 0.82, 0.00 }

local PAGE_OVERVIEW, PAGE_CATEGORIES, PAGE_ZONES, PAGE_HOURS = 1, 2, 3, 4

---@type string charKey, or ALL
local selectedScope = ALL
local selectedPage = PAGE_OVERVIEW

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

---Display name of a history category, as in the main window.
---@param category string
---@return string
local function categoryName(category)
	if category == "WARBAND" then return L["Warband bank"] end
	local data = private.constants.onlineData[category]
	return data and data.Title or category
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

---Font string anchored to the top left of its parent.
---@param parent Frame
---@param name string?
---@param font string
---@param point FramePoint
---@param x number
---@param y number
---@param justify JustifyHorizontal?
---@return FontString
local function text(parent, name, font, point, x, y, justify)
	local object = parent:CreateFontString(name and (FRAME_NAME..name), "OVERLAY", font)
	object:SetPoint(point, parent, "TOPLEFT", x, y)
	if justify then object:SetJustifyH(justify) end
	return object
end

frame.TitleText = text(frame, "TitleText", "GameFontHighlight", "TOP", 320, -21)
frame.TitleText:SetSize(620, 14)
frame.TitleText:SetText(format("%s - %s", L["Accountant Classic"], L["Analysis"]))

-- Totals of the period, laid out like the main window.
text(frame, nil, "GameFontHighlightSmall", "TOPLEFT", 75, -40):SetText(L["Total Incomings"])
text(frame, nil, "GameFontHighlightSmall", "TOPLEFT", 75, -56):SetText(L["Total Outgoings"])
text(frame, nil, "GameFontHighlightSmall", "TOPLEFT", 75, -72):SetText(L["Net Profit / Loss"])
frame.IncomeValue = text(frame, "IncomeValue", "NumberFontNormal", "TOPRIGHT", 330, -40)
frame.ExpenseValue = text(frame, "ExpenseValue", "NumberFontNormal", "TOPRIGHT", 330, -56)
frame.NetValue = text(frame, "NetValue", "NumberFontNormal", "TOPRIGHT", 330, -72)
frame.BalanceValue = text(frame, "BalanceValue", "GameFontHighlightSmall", "TOPRIGHT", CONTENT_RIGHT, -72, "RIGHT")

frame.EmptyText = text(frame, "EmptyText", "GameFontDisable", "CENTER", 320, -280)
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
-- Pages and tabs
-----------------------------------------------------------------------
local refresh

---@param name string
---@return Frame
local function createPage(name)
	local page = CreateFrame("Frame", FRAME_NAME..name, frame)
	page:SetAllPoints(frame)
	page:Hide()
	return page
end

---@type Frame[]
local pages = {
	[PAGE_OVERVIEW] = createPage("OverviewPage"),
	[PAGE_CATEGORIES] = createPage("CategoriesPage"),
	[PAGE_ZONES] = createPage("ZonesPage"),
	[PAGE_HOURS] = createPage("HoursPage"),
}
frame.Pages = pages

---@type ACAnalysisTab[]
local tabs = {}
frame.Tabs = tabs

local function updateTabs()
	for index, tab in ipairs(tabs) do
		local selected = index == selectedPage
		tab.selected:SetShown(selected)
		tab.underline:SetShown(selected)
		tab:SetNormalFontObject(selected and "GameFontHighlightSmall" or "GameFontNormalSmall")
		pages[index]:SetShown(selected)
	end
end

---@param index integer
local function selectPage(index)
	selectedPage = index
	updateTabs()
	if _G.PlaySound then _G.PlaySound(841) end -- same click sound as the main window tabs
	refresh()
end

for index, caption in ipairs({ L["Overview"], L["Categories"], L["By zone"], L["By hour"] }) do
	local tab = CreateFrame("Button", FRAME_NAME.."Tab"..index, frame) --[[@as ACAnalysisTab]]
	tab:SetSize(92, 20)
	tab:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_LEFT + (index - 1) * 96, TABS_TOP)
	local bg = tab:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.45)
	tab.selected = tab:CreateTexture(nil, "BORDER")
	tab.selected:SetAllPoints()
	tab.selected:SetColorTexture(1, 0.82, 0, 0.18)
	tab.underline = tab:CreateTexture(nil, "ARTWORK")
	tab.underline:SetHeight(2)
	tab.underline:SetPoint("BOTTOMLEFT")
	tab.underline:SetPoint("BOTTOMRIGHT")
	tab.underline:SetColorTexture(1, 0.82, 0, 0.9)
	local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.08)
	tab:SetNormalFontObject("GameFontNormalSmall")
	tab:SetText(caption)
	tab.index = index
	tab:SetScript("OnClick", function(self) selectPage(self.index) end)
	tabs[index] = tab
end
-- Bottom edge of the tab row.
local tabLine = frame:CreateTexture(nil, "ARTWORK")
tabLine:SetHeight(1)
tabLine:SetPoint("TOPLEFT", frame, "TOPLEFT", CONTENT_LEFT, TABS_TOP - 20)
tabLine:SetPoint("TOPRIGHT", frame, "TOPLEFT", CONTENT_RIGHT, TABS_TOP - 20)
tabLine:SetColorTexture(1, 0.82, 0, 0.35)

---Colour square and caption, placed right to left.
---@param parent Frame
---@param color number[]
---@param caption string
---@param x number Right edge of the first entry
---@param y number
---@param anchor Region? Entry to the right of this one; nil for the first entry
---@return Texture swatch
local function legend(parent, color, caption, x, y, anchor)
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetText(caption)
	if anchor then
		label:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
	else
		label:SetPoint("TOPRIGHT", parent, "TOPLEFT", x, y)
	end
	local swatch = parent:CreateTexture(nil, "OVERLAY")
	swatch:SetSize(10, 10)
	swatch:SetColorTexture(color[1], color[2], color[3])
	swatch:SetPoint("RIGHT", label, "LEFT", -4, 0)
	return swatch
end

-----------------------------------------------------------------------
-- Overview page
-----------------------------------------------------------------------
local overview = pages[PAGE_OVERVIEW]
text(overview, "FlowTitle", "GameFontNormal", "TOPLEFT", CONTENT_LEFT, FLOW_TOP + 20)
	:SetText(format(L["Daily income and expense (last %d days)"], DAYS))
text(overview, "BalanceTitle", "GameFontNormal", "TOPLEFT", CONTENT_LEFT, BALANCE_TOP + 20)
	:SetText(format(L["Balance (last %d days)"], DAYS))
legend(overview, COLOR_INCOME, L["Incomings"], 0, 0,
	legend(overview, COLOR_EXPENSE, L["Outgoings"], PLOT_LEFT + PLOT_WIDTH, FLOW_TOP + 18))

---Plot area with horizontal grid lines and axis labels.
---@param name string
---@param top number
---@param height number
---@return ACAnalysisPlot
local function createPlot(name, top, height)
	local plot = CreateFrame("Frame", FRAME_NAME..name, overview) --[[@as ACAnalysisPlot]]
	plot:SetSize(PLOT_WIDTH, height)
	plot:SetPoint("TOPLEFT", overview, "TOPLEFT", PLOT_LEFT, top)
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
	local hit = CreateFrame("Frame", nil, overview) --[[@as ACAnalysisHit]]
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

---@param bar Texture
---@param value integer
---@param top number
local function setBar(bar, value, top)
	if value > 0 then
		bar:SetHeight(max(1, value / top * FLOW_HEIGHT))
		bar:Show()
	else
		bar:Hide()
	end
end

---@param flows ACHistoryDailyPoint[]
---@param balances ACHistoryBalanceSeries
local function drawOverview(flows, balances)
	local flowMax, balanceMax = 0, 0
	for i = 1, DAYS do
		local p, b = flows[i], balances.total[i]
		flowMax = max(flowMax, p.income, p.expense)
		if b.bal then balanceMax = max(balanceMax, b.bal) end
	end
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
		setBar(slot.income, p.noData and 0 or p.income, flowTop)
		setBar(slot.expense, p.noData and 0 or p.expense, flowTop)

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

-----------------------------------------------------------------------
-- Categories page
-----------------------------------------------------------------------
local categoriesPage = pages[PAGE_CATEGORIES]
-- Row: rank (20) | name | bar | value, within RANK_COLUMN_WIDTH. The value is
-- right-aligned and sized to its text, which leaves it about 110 pixels.
local NAME_WIDTH, BAR_MAX = 72, 70

---@param data ACAnalysisRankData
---@param owner Frame
local function showRankTooltip(data, owner)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(data.name)
	GameTooltip:AddDoubleLine(data.income and L["Incomings"] or L["Outgoings"], money(data.amount), 1, 1, 1, 1, 1, 1)
	GameTooltip:AddDoubleLine(L["Share"], format("%.1f%%", data.share * 100), 1, 1, 1, 1, 1, 1)
	if data.count > 0 then
		GameTooltip:AddDoubleLine(L["Records"], tostring(data.count), 1, 1, 1, 1, 1, 1)
		GameTooltip:AddDoubleLine(L["Average"], money(floor(data.amount / data.count + 0.5)), 1, 1, 1, 1, 1, 1)
	end
	if data.largest and data.largest > 0 then
		GameTooltip:AddDoubleLine(L["Largest"], money(data.largest), 1, 1, 1, 1, 1, 1)
	end
	if data.merged then
		GameTooltip:AddLine(data.merged, 0.6, 0.6, 0.6, true)
	end
	GameTooltip:Show()
end

---One ranked list (income or expense).
---@param name string
---@param x number Left edge
---@param caption string
---@param color number[]
---@return ACAnalysisRankColumn
local function createRankColumn(name, x, caption, color)
	local column = { rows = {} } --[[@as ACAnalysisRankColumn]]
	text(categoriesPage, name.."Title", "GameFontNormal", "TOPLEFT", x, RANK_TOP + 22):SetText(caption)
	column.total = text(categoriesPage, name.."Total", "GameFontHighlightSmall", "TOPRIGHT", x + RANK_COLUMN_WIDTH, RANK_TOP + 20, "RIGHT")
	column.empty = text(categoriesPage, name.."Empty", "GameFontDisable", "TOPLEFT", x + 4, RANK_TOP - 6)
	column.empty:SetText(L["No records in this period."])
	for i = 1, RANK_ROWS do
		local row = CreateFrame("Frame", nil, categoriesPage) --[[@as ACAnalysisRankRow]]
		row:SetSize(RANK_COLUMN_WIDTH, RANK_ROW_HEIGHT - 2)
		row:SetPoint("TOPLEFT", categoriesPage, "TOPLEFT", x, RANK_TOP - (i - 1) * RANK_ROW_HEIGHT)
		row:EnableMouse(true)
		local bg = row:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06)
		local highlight = row:CreateTexture(nil, "BORDER")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.10)
		highlight:Hide()
		row.rank = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		row.rank:SetPoint("LEFT", row, "LEFT", 4, 0)
		row.rank:SetText(tostring(i))
		row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.name:SetPoint("LEFT", row, "LEFT", 20, 0)
		row.name:SetSize(NAME_WIDTH, RANK_ROW_HEIGHT - 2)
		row.name:SetJustifyH("LEFT")
		if row.name.SetWordWrap then row.name:SetWordWrap(false) end
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetHeight(10)
		row.bar:SetPoint("LEFT", row, "LEFT", 20 + NAME_WIDTH + 4, 0)
		row.bar:SetColorTexture(color[1], color[2], color[3], 0.85)
		row.value = row:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
		row.value:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		row.value:SetJustifyH("RIGHT")
		row:SetScript("OnEnter", function(self)
			highlight:Show()
			if self.data then showRankTooltip(self.data, self) end
		end)
		row:SetScript("OnLeave", function()
			highlight:Hide()
			GameTooltip:Hide()
		end)
		column.rows[i] = row
	end
	return column
end

local incomeColumn = createRankColumn("IncomeRank", CONTENT_LEFT, L["Income by category"], COLOR_INCOME)
local expenseColumn = createRankColumn("ExpenseRank", CONTENT_RIGHT - RANK_COLUMN_WIDTH, L["Expense by category"], COLOR_EXPENSE)
local transferText = text(categoriesPage, "TransferText", "GameFontDisableSmall", "TOPLEFT", CONTENT_LEFT, RANK_TOP - RANK_ROWS * RANK_ROW_HEIGHT - 6)
transferText:SetWidth(CONTENT_RIGHT - CONTENT_LEFT)
transferText:SetJustifyH("LEFT")

---@param column ACAnalysisRankColumn
---@param totals table<string, ACHistoryBucket>
---@param income boolean
---@param sum integer Total income or expense of the period
local function drawRankColumn(column, totals, income, sum)
	---@type ACAnalysisRankData[]
	local list = {}
	for category, b in pairs(totals) do
		local amount = income and b.i or b.o
		if not History.TRANSFER_CATEGORIES[category] and amount > 0 then
			list[#list + 1] = {
				name = categoryName(category), amount = amount, income = income,
				count = income and b.ni or b.no, largest = income and b.mi or b.mo, share = 0,
			}
		end
	end
	tsort(list, function(a, b)
		if a.amount ~= b.amount then return a.amount > b.amount end
		return a.name < b.name
	end)
	-- More categories than rows: the smallest ones share the last row.
	if #list > RANK_ROWS then
		local rest = { name = L["Other categories"], amount = 0, income = income, count = 0, share = 0 }
		local names = {}
		for i = RANK_ROWS, #list do
			rest.amount = rest.amount + list[i].amount
			rest.count = rest.count + list[i].count
			names[#names + 1] = list[i].name
			list[i] = nil
		end
		rest.merged = table.concat(names, ", ")
		list[RANK_ROWS] = rest
	end

	local top = list[1] and list[1].amount or 0
	for i, row in ipairs(column.rows) do
		local data = list[i]
		row.data = data
		if data then
			data.share = sum > 0 and data.amount / sum or 0
			row.name:SetText(data.name)
			row.value:SetText(money(data.amount))
			row.bar:SetWidth(max(1, data.amount / top * BAR_MAX))
			row:Show()
		else
			row:Hide()
		end
	end
	column.empty:SetShown(#list == 0)
	column.total:SetText(sum > 0 and money(sum) or "")
end

---@param totals table<string, ACHistoryBucket>
---@param summary ACHistorySummary
local function drawCategories(totals, summary)
	drawRankColumn(incomeColumn, totals, true, summary.income)
	drawRankColumn(expenseColumn, totals, false, summary.expense)
	if summary.transferIn > 0 or summary.transferOut > 0 then
		-- WARBAND in = taken from the Warband bank, out = put into it.
		transferText:SetText(format(L["Warband bank transfers, not counted above: deposited %s, withdrawn %s"],
			money(summary.transferOut), money(summary.transferIn)))
	else
		transferText:SetText("")
	end
end

-----------------------------------------------------------------------
-- Zones and Hours pages (to come)
-----------------------------------------------------------------------
for _, index in ipairs({ PAGE_ZONES, PAGE_HOURS }) do
	text(pages[index], nil, "GameFontDisable", "CENTER", 320, -280):SetText(L["This page is under construction."])
end

-----------------------------------------------------------------------
-- Scope dropdown
-----------------------------------------------------------------------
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
refresh = function()
	local db = History:GetDB()
	local hasData = db and next(db.chars) ~= nil
	frame.EmptyText:SetShown(not hasData)
	for index, page in ipairs(pages) do page:SetShown(hasData and index == selectedPage) end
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
	local totals, summary = History:GetTotals(scope, fromDay, today)
	local balances = History:GetBalanceSeries(scope, fromDay, today)
	frame.IncomeValue:SetText(money(summary.income))
	frame.ExpenseValue:SetText(money(summary.expense))
	frame.NetValue:SetText(money(summary.net))
	frame.BalanceValue:SetText(format(L["Balance: %s (%d days ago: %s)"], money(balances.closing), DAYS, money(balances.opening)))

	if selectedPage == PAGE_OVERVIEW then
		drawOverview(History:GetDailySeries(scope, fromDay, today), balances)
	elseif selectedPage == PAGE_CATEGORIES then
		drawCategories(totals, summary)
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
	updateTabs()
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
