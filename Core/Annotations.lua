---@meta _
-- ----------------------------------------------------------------------------
-- Accountant-Classic Annotations for Lua Language Server
--
-- Annotations for lua-language-server and Ketho's WoW API extension for
-- VS Code (https://github.com/Ketho/vscode-wow-api). This file is NOT loaded
-- by the game (it is not listed in the TOC) and is excluded from packaging.
--
-- All shared types are declared here. The source files only keep a one line
-- `---@class X` on the local where the object is created (so that methods
-- defined there are attached to the class) plus @param / @return on functions.
-- ----------------------------------------------------------------------------

------------------------------------------------------------------------
-- Addon namespace (the private table passed to every file as `...`)
------------------------------------------------------------------------

---@class ACNamespace
---@field addon_name string Folder name of the addon ("Accountant_Classic")
---@field Client ACClient Which game client flavour is running
---@field constants ACConstants Static tables shared by all files
---@field GetClassColorPrefix fun(classToken: string?): string Returns "|cAARRGGBB" for a class token, or "" when unknown
---@field History ACHistory Long-lived history ledger (Core/History.lua)
---@field Realm ACRealm Realm keys and the Forever ruleset key migration (Core/Realm.lua)
---@field SelectTab fun(id: integer) Selects and shows a tab of the main window (Core/Core.lua)

---@class ACClient
---@field projectID integer WOW_PROJECT_ID of the running client
---@field isRetail boolean Mainline client (WOW_PROJECT_MAINLINE)
---@field isClassicEra boolean Classic Era / Season of Discovery / Hardcore
---@field isTBCClassic boolean Burning Crusade Classic / Anniversary
---@field isCataclysmClassic boolean Cataclysm Classic
---@field isMistsClassic boolean Mists of Pandaria Classic
---@field isForever boolean WoW: Forever (codename Camelot)
---@field isProgressionClassic boolean Cataclysm or Mists Classic
---@field isAnyClassic boolean Classic Era, TBC or a progression Classic client
---@field isKnownProject boolean Retail, any Classic or Forever

------------------------------------------------------------------------
-- Log types, periods and amounts
------------------------------------------------------------------------

---Income / expense category. Each one is a row in the main window.
---@alias ACLogType
---| "TRANSMO"   # Transmogrification
---| "GARRISON"  # Garrison / order hall / covenant mission tables
---| "LFG"       # Dungeon finder rewards
---| "BARBER"    # Barber shop
---| "GUILD"     # Guild bank deposits / withdrawals
---| "BANK"      # Bank tabs / bag slots and Warband bank gold
---| "LOOT"      # Looted money
---| "MERCH"     # Merchants (buying / selling)
---| "QUEST"     # Quest rewards
---| "TRADE"     # Player trades
---| "MAIL"      # Mailbox (including auction house mail)
---| "AH"        # Auction house deposits / payouts
---| "TRAIN"     # Class / profession trainers
---| "TAXI"      # Flight masters
---| "REPAIRS"   # Repairs
---| "OTHER"     # Anything else

---Log type currently in effect; "" means no specific source (logged as OTHER).
---@alias ACActiveLogType ACLogType|""

---Reporting period. "Prv*" keys hold the previous period, rolled over by shiftLogs().
---@alias ACLogMode
---| "Session"
---| "Day"
---| "PrvDay"
---| "Week"
---| "PrvWeek"
---| "Month"
---| "PrvMonth"
---| "Year"
---| "PrvYear"
---| "Total"

---@alias ACCashFlow "In"|"Out"

---Copper earned and spent in one period.
---@class ACAmounts
---@field In integer Copper earned
---@field Out integer Copper spent

---Runtime row data for one log type (private.constants.onlineData / AC_DATA).
---@class ACLogTypeData
---@field Title string Localized row title
---@field InPos integer? Row index in the main window, set by setLabels()
---@field order integer? Position in constants.logtypes, set by loadData()
---@field Session ACAmounts?
---@field Day ACAmounts?
---@field PrvDay ACAmounts?
---@field Week ACAmounts?
---@field PrvWeek ACAmounts?
---@field Month ACAmounts?
---@field PrvMonth ACAmounts?
---@field Year ACAmounts?
---@field PrvYear ACAmounts?
---@field Total ACAmounts?

---Saved amounts for one log type, keyed by period.
---@alias ACLogTypeHistory table<ACLogMode, ACAmounts>

---Selected character in the dropdown / All Chars list: { server, character }.
---@class ACCharacterRef
---@field [1] string Server key
---@field [2] string Character key

---Period rollover rule: { option key, previous option key, mode, previous mode }.
---@class ACPeriodRule
---@field [1] "date"|"dateweek"|"month"|"curryear"
---@field [2] "prvday"|"prvdateweek"|"prvmonth"|"prvyear"
---@field [3] ACLogMode
---@field [4] ACLogMode

------------------------------------------------------------------------
-- Realm keys (Core/Realm.lua)
------------------------------------------------------------------------

---Input of Realm.MigrateToRuleset().
---@class ACRealmMigrateContext
---@field saveData table<string, table<string, ACCharacterData>> Accountant_ClassicSaveData
---@field zoneDB table<string, table<string, table>>? Accountant_ClassicZoneDB
---@field historyChars table<string, ACHistoryChar>? Accountant_ClassicHistory.chars
---@field history ACHistory? Used to move the history nodes
---@field player string Classic key of the logged-in character
---@field server string Realm key of the logged-in character, e.g. "PvE (Asia)"
---@field periods ACPeriodRule[] Period rollover rules
---@field roll fun(server: string, name: string, charData: ACCharacterData) Rolls a record over to the current periods
---@field mergeExtra fun(src: ACCharacterData, dst: ACCharacterData)? Merges the fields Realm does not know (CurrencyTracker data) when two records are merged

---Result of Realm.MigrateToRuleset().
---@class ACRealmMigrateResult
---@field merged integer Characters merged into an existing record under their current key
---@field moved integer Characters moved to a current key that had no record of them
---@field pending string[] Characters left under an older key until they log in
---@field renamed table<string, string> "oldServer\tname" -> "newServer\tname"

------------------------------------------------------------------------
-- Constants (Core/Constants.lua)
------------------------------------------------------------------------

---@class ACConstants
---@field addon_name string Same as ACNamespace.addon_name
---@field defaults { profile: ACProfile } AceDB defaults
---@field logmodes ACLogMode[] Period shown by each tab, indexed by tab number
---@field months string[] Localized month names (MONTH_JANUARY ...)
---@field currTab integer Tab selected when the window first opens
---@field tabText string[] Localized tab captions
---@field tabTooltipText string[] Localized tab tooltips
---@field logtypes ACLogType[] Row order of the main window (also AC_LOGTYPE_ORDER)
---@field onlineData table<ACLogType, ACLogTypeData> Row titles for the current client
---@field eventLogTypes table<string, ACActiveLogType> Event name to the log type it switches to
---@field events string[] Events registered by the main frame
---@field ldbDisplayTypes ACLogMode[] LDB / minimap text period, indexed by profile.ldbDisplayType
---@field tooltipDisplayTypes ACLogMode[] Minimap / LDB tooltip period, indexed by profile.tooltipDisplayType
---@field dateformats string[] Date formats offered in the options, indexed by profile.dateformat
---@field maxCharLines integer Rows in the character list (All Chars tab)
---@field maxTooltipLines integer Maximum zone lines in a row tooltip
---@field iconTexture string Addon icon file path

------------------------------------------------------------------------
-- Saved variables (see ## SavedVariables in the .toc)
------------------------------------------------------------------------

---LibDBIcon settings; LibDBIcon treats a missing `lock` as unlocked.
---@class ACMinimapDB : LibDBIcon.button.DB
---@field lock boolean?
---@field show boolean? Legacy flag kept in the defaults

---AceDB profile (Accountant_ClassicDB).
---@class ACProfile
---@field minimap ACMinimapDB LibDBIcon position / visibility
---@field showbutton boolean Show the minimap button
---@field showmoneyinfo boolean Show the floating money frame
---@field showmoneyonbutton boolean Show net money on the minimap / LDB button
---@field showintrotip boolean Show the intro text in the minimap tooltip
---@field showsessiononbutton boolean Show the income / expense of the tooltip period in the minimap tooltip
---@field cross_server boolean Show characters of every realm
---@field show_allFactions boolean Show characters of both factions
---@field trackzone boolean Record which zone money changed in
---@field tracksubzone boolean Include the sub-zone when tracking zones
---@field breakupnumbers boolean Use thousand separators for gold
---@field ldbDisplayType integer Index into constants.ldbDisplayTypes
---@field tooltipDisplayType integer Index into constants.tooltipDisplayTypes
---@field dateformat integer Index into constants.dateformats
---@field weekstart integer First day of the week (1 = Sunday)
---@field AcFramePoint table? Saved anchor of the main window
---@field MnyFramePoint table? Saved anchor of the money frame
---@field scale number Main window scale
---@field alpha number Main window alpha
---@field infoscale number Money frame scale
---@field infoalpha number Money frame alpha
---@field faction string? Faction of the character that created the profile
---@field class string? Class token of the character that created the profile
---@field rememberSelectedCharacter boolean Reopen with the last selected character
---@field sessionRecovery "off"|"reload"|"ask" How Session data is kept across UI reloads or brief disconnects
---@field sessionRecoveryWindow integer Maximum minutes since last session activity to offer recovery
---@field selectedCharacterKey string? Last selected character, "server\tcharacter" or "*" for All Chars
---@field selectedCharacter integer? Legacy index-based selection, cleared on save
---@field profileCopied boolean Default for the "per-character options copied" flag
---@field oprofileCopied boolean? Set once the legacy per-character options were copied into the profile

---@class ACDatabase : AceDBObject-3.0
---@field profile ACProfile

---Per-character options stored in Accountant_ClassicSaveData.
---@class ACCharacterOptions
---@field version string? Addon version that last wrote the record
---@field date string Current day ("dd/mm/yy")
---@field lastsessiondate string Day of the last session ("dd/mm/yy")
---@field lastsessiontime integer? Unix timestamp of the last saved session activity or logout
---@field weekdate string Legacy week field, "" for new records
---@field weekstart integer
---@field month string Current month ("%m")
---@field curryear string Current year ("%Y")
---@field totalcash integer Copper on the character at last update
---@field faction string? "Alliance", "Horde" or "Neutral"
---@field class string? Class token, e.g. "MAGE"
---@field region string? Region written by test builds of v2.30.08; read and removed by the realm key migration
---@field prvday string? Previous day, set when the day rolls over
---@field dateweek string? Start of the current week ("mm/dd/yy", see addon:WeekStart())
---@field prvdateweek string? Previous week, set when the week rolls over
---@field prvmonth string? Previous month
---@field prvyear string? Previous year
---@field showbutton boolean? Legacy per-character option (copied into the profile)
---@field showmoneyinfo boolean? Legacy per-character option
---@field showintrotip boolean? Legacy per-character option
---@field showmoneyonbutton boolean? Legacy per-character option
---@field showsessiononbutton boolean? Legacy per-character option
---@field breakupnumbers boolean? Legacy per-character option
---@field cross_server boolean? Legacy per-character option
---@field show_allFactions boolean? Legacy per-character option
---@field trackzone boolean? Legacy per-character option
---@field tracksubzone boolean? Legacy per-character option
---@field dateformat integer? Legacy per-character option
---@field scale number? Legacy per-character option
---@field alpha number? Legacy per-character option
---@field infoscale number? Legacy per-character option
---@field infoalpha number? Legacy per-character option
---@field buttonpos number? Legacy minimap button angle

---@class ACCharacterData
---@field options ACCharacterOptions
---@field data table<ACLogType, ACLogTypeHistory>

---Server name, then character name (Forever: "Name-Server" for characters with a second name).
---@alias ACSaveData table<string, table<string, ACCharacterData>>

---Zone breakdown for one character: period, then log type, then zone text.
---@class ACZoneCharacterData
---@field data table<ACLogMode, table<ACLogType, table<string, ACAmounts>>>

---@alias ACZoneDB table<string, table<string, ACZoneCharacterData>>

---Money history of every character, by server and character name.
---@type ACSaveData
Accountant_ClassicSaveData = {}

---Optional zone breakdown of the money history.
---@type ACZoneDB
Accountant_ClassicZoneDB = {}

------------------------------------------------------------------------
-- History ledger (Core/History.lua)
------------------------------------------------------------------------

---Totals of one category on one day (or summed over a range by GetTotals).
---@class ACHistoryBucket
---@field i integer Copper in
---@field o integer Copper out
---@field ni integer Number of money-in records
---@field no integer Number of money-out records
---@field mi integer Largest single money-in
---@field mo integer Largest single money-out

---Income / expense and online time of one hour. Transfers are not included.
---@class ACHistoryHour
---@field i integer Copper in
---@field o integer Copper out
---@field m integer Online minutes
---@field a integer? AFK minutes (subset of m)

---One day of one character: category buckets plus `h` (hours 0-23), `bal`,
---`z[uiMapID][category]` and `s[uiMapID][subZone][category]` (ACHistoryLocationBucket).
---@alias ACHistoryDay table<string, ACHistoryBucket|table<integer, ACHistoryHour>|integer>

---@class ACHistoryChar
---@field server string
---@field name string Same as the classic character key
---@field guid string? Player GUID, used to tell a re-created character from the old one
---@field since integer YYYYMMDD of the first tracked day
---@field deleted integer? Time the classic data was removed while the history was kept
---@field archivedFrom string? Original key when the name was reused by another character
---@field faction string?
---@field class string?
---@field money integer? Last known balance
---@field moneyAt integer? Time of that balance
---@field days table<integer, ACHistoryDay> By YYYYMMDD

---Recent money change for drill-down. Consecutive LOOT and MERCH income records are merged.
---@class ACHistoryRecent
---@field t integer Time
---@field c string charKey ("Server|Name")
---@field k string Category
---@field a integer Signed copper amount
---@field n integer? Number of merged records
---@field z integer? uiMapID
---@field s string? English sub-zone key (LibBabble-SubZone)
---@field sr string? Raw sub-zone text when no key was found
---@field sl string? Locale of sr
---@field u integer? 1 when found at login (change outside the tracked sessions); no location

---Money of one category in one location on one day. Transfers are not included.
---@class ACHistoryLocationBucket
---@field i integer Copper in
---@field o integer Copper out
---@field ni integer Number of money-in records
---@field no integer Number of money-out records

---Location totals returned by History:GetLocationTotals.
---@class ACHistoryLocationTotal: ACHistoryLocationBucket
---@field categories table<string, ACHistoryLocationBucket>
---@field subZones table<string, ACHistoryLocationTotal>? By English sub-zone key, or "#<locale>:<raw text>"

---@class ACHistoryDB
---@field schema integer
---@field created integer
---@field settings { recentMax: integer, recentDays: integer }
---@field chars table<string, ACHistoryChar> By charKey
---@field warband { money: integer, moneyAt: integer, days: table<integer, integer> }?
---@field recent ACHistoryRecent[]

---Filter for the query functions. "All" or nil means no filter.
---@class ACHistoryScope
---@field char string? charKey
---@field server string?
---@field faction string?
---@field excludeDeleted boolean?

---@class ACHistorySummary
---@field income integer
---@field expense integer
---@field net integer
---@field transferIn integer
---@field transferOut integer
---@field since integer? Earliest tracked day in scope

---@class ACHistoryDailyPoint
---@field day integer YYYYMMDD (first day of the period for AggregateBy)
---@field income integer
---@field expense integer
---@field net integer
---@field transferIn integer
---@field transferOut integer
---@field minutes integer
---@field afk integer
---@field noData boolean Before tracking began

---Closing balance on one day of History:GetBalanceSeries.
---@class ACHistoryBalancePoint
---@field bal integer? Copper; nil before the first known balance
---@field carried boolean No record that day, bal is the last known balance

---@class ACHistoryBalanceTotal: ACHistoryBalancePoint
---@field count integer Number of characters with a balance that day

---@class ACHistoryBalanceChar
---@field key string charKey
---@field name string
---@field server string
---@field class string?
---@field faction string?
---@field deleted integer?
---@field since integer?
---@field points ACHistoryBalancePoint[] Parallel to ACHistoryBalanceSeries.days

---Returned by History:GetBalanceSeries. All point arrays are parallel to days.
---@class ACHistoryBalanceSeries
---@field days integer[] YYYYMMDD, one per day of the range
---@field chars ACHistoryBalanceChar[] Sorted by first tracked day
---@field total ACHistoryBalanceTotal[] Sum of the characters, without the Warband bank
---@field opening integer? Sum of the last balances before the range
---@field closing integer? total on the last day
---@field warband ACHistoryBalancePoint[]? Warband bank, account-wide scopes only

---@class ACHistory
---@field TRANSFER_CATEGORIES table<string, "transfer">
---@field UNKNOWN_MAP integer
---@field DayKey fun(t: integer?): integer
---@field AddDays fun(day: integer, delta: integer): integer
---@field CharKey fun(server: string, name: string): string
---@field FormatCopper fun(amount: integer): string
---@field GetDB fun(self: ACHistory): ACHistoryDB?
---@field GetTotals fun(self: ACHistory, scope: ACHistoryScope?, fromDay: integer, toDay: integer): table<string, ACHistoryBucket>, ACHistorySummary
---@field GetDailySeries fun(self: ACHistory, scope: ACHistoryScope?, fromDay: integer, toDay: integer): ACHistoryDailyPoint[]
---@field GetFirstDay fun(self: ACHistory, scope: ACHistoryScope?): integer?
---@field AggregateBy fun(self: ACHistory, series: ACHistoryDailyPoint[], unit: "week"|"month"|"year", weekstart: integer?): ACHistoryDailyPoint[]
---@field GetBalanceSeries fun(self: ACHistory, scope: ACHistoryScope?, fromDay: integer, toDay: integer): ACHistoryBalanceSeries
---@field GetLocationTotals fun(self: ACHistory, scope: ACHistoryScope?, fromDay: integer, toDay: integer): table<integer, ACHistoryLocationTotal>
---@field GetHourlyTotals fun(self: ACHistory, scope: ACHistoryScope?, fromDay: integer, toDay: integer): ACHistoryHour[]
---@field GetLocationKeyName fun(self: ACHistory, mapID: integer, subKey: string?): string, string?
---@field GetNetWorth fun(self: ACHistory, scope: ACHistoryScope?): integer, table<string, { money: integer, moneyAt: integer?, deleted: integer? }>, { money: integer, moneyAt: integer }?
---@field GetStats fun(self: ACHistory): { chars: integer, deleted: integer, days: integer, buckets: integer, hours: integer, locations: integer, recent: integer, bytes: integer }

---History ledger saved variable.
---@type ACHistoryDB
Accountant_ClassicHistory = {}

---Raw AceDB storage behind addon.db.
---@type table
Accountant_ClassicDB = {}

------------------------------------------------------------------------
-- Addon object and modules
------------------------------------------------------------------------

---@class ACAddon : AceAddon, AceConsole-3.0, AceHook-3.0
---@field db ACDatabase
---@field constants ACConstants
---@field Name string Folder name
---@field LocName string Localized title
---@field Notes string? TOC notes
---@field Version string? TOC version
---@field UpdateDate string? TOC X-Date
---@field Author string? TOC author
---@field icon string Addon icon file path, used by the LDB object
---@field optionsFrames table<string, integer> Settings category IDs from AceConfigDialog:AddToBlizOptions, by key
---@field optionsFrameRefs table<string, Frame> Options panels from AceConfigDialog:AddToBlizOptions, by key
_G.Accountant_Classic = {}

---Floating money frame module (Core/MoneyFrame.lua).
---@class ACMoneyFrameModule : AceModule, AceEvent-3.0
---@field frame ACMoneyInfoFrame?

------------------------------------------------------------------------
-- Frames created by name (Core/UI.lua, Core/Templates.lua, Core/Tabs.lua)
------------------------------------------------------------------------

---One cell of a log row. Hovering shows the full text when it is truncated, or
---the zone breakdown for In / Out cells.
---@class ACRowColumn : Button
---@field Text FontString
---@field fullText string? Untruncated text shown in the tooltip
---@field logType ACLogType? Row log type, used for the zone tooltip
---@field cashflow ACCashFlow? "In" or "Out", used for the zone tooltip

---A row of the main window, also reused for the character list.
---@class ACRow : Frame
---@field Title ACRowColumn
---@field In ACRowColumn
---@field Out ACRowColumn

---Bottom tab of the main window.
---@class ACTab : Button, AccountantClassicTabButtonMixin
---@field Text FontString
---@field Left Texture?
---@field Middle Texture?
---@field Right Texture?
---@field LeftActive Texture?
---@field MiddleActive Texture?
---@field RightActive Texture?
---@field LeftHighlight Texture?
---@field MiddleHighlight Texture?
---@field RightHighlight Texture?

---Mixin applied to each bottom tab.
---@class AccountantClassicTabButtonMixin : Button
AccountantClassicTabButtonMixin = {}

---Sortable column header of the character list.
---@class ACHeaderButton : Button
---@field highlightTexture Texture?

---Dropdown created with LibUIDropDownMenu.
---@class ACDropDown : Frame
---@field Label FontString?

---@class ACMainFrame : Frame
---@field Portrait Texture
---@field ColumnDividers Texture[]
---@field RowDividers Texture[]
---@field TitleText FontString
---@field Source FontString
---@field In FontString
---@field Out FontString
---@field TotalIn FontString
---@field TotalInValue FontString
---@field TotalOut FontString
---@field TotalOutValue FontString
---@field TotalFlow FontString
---@field TotalFlowValue FontString
---@field Extra FontString
---@field ExtraValue FontString
---@field HeaderSource ACHeaderButton?
---@field HeaderIn ACHeaderButton?
---@field HeaderOut ACHeaderButton?
---@field ServerDropDown ACDropDown?
---@field FactionDropDown ACDropDown?
---@field CharacterDropDown ACDropDown?
---@field numTabs integer
---@field tabPadding number? Retail tab sizing (PanelTemplates_TabResize)
---@field minTabWidth number?
---@field maxTabWidth number?
---@field selectedTab integer?
---@field _accountantInitialized boolean?
---@field AnalysisButton Button? Title bar button that opens the analysis window

---Analysis window (Core/Analysis.lua).
---@class ACAnalysisFrame : Frame
---@field Portrait Texture
---@field TitleText FontString
---@field IncomeValue FontString
---@field ExpenseValue FontString
---@field NetValue FontString
---@field BalanceValue FontString Closing balance of the period
---@field OpeningValue FontString Balance the closing balance is compared with
---@field EmptyText FontString
---@field Pages Frame[] Overview, Categories, Zones, Hours
---@field Tabs ACAnalysisTab[] Parallel to Pages
---@field PeriodButtons ACAnalysisPeriodButton[] 7, 30, 90, 365 days and all time
---@field PrevButton Button Moves the period back
---@field NextButton Button Moves the period forward
---@field DateButton Button Dates of the period; returns to the latest one
---@field BackButton Button Leaves an opened week, month or year

---Week, month or year opened from the Overview; empty for the period buttons.
---@class ACAnalysisPeriodStep
---@field unit ("week"|"month"|"year")?
---@field unitStart integer? YYYYMMDD, first day of the unit

---Period shown by the analysis window.
---@class ACAnalysisPeriod : ACAnalysisPeriodStep
---@field endDay integer? YYYYMMDD, last day of an earlier period; nil follows today
---@field from integer YYYYMMDD
---@field to integer YYYYMMDD
---@field latest boolean The period of the selected button, ending today
---@field trail ACAnalysisPeriodStep[] Steps the Back button returns to

---Page tab of the analysis window.
---@class ACAnalysisTab : Button
---@field index integer Page index
---@field selected Texture Background of the selected tab
---@field underline Texture

---Period button in the tab row of the analysis window.
---@class ACAnalysisPeriodButton : ACAnalysisTab
---@field days integer Days of the period, 0 for all time

---One entry (category or zone) of a ranked list on the Categories or Zones page.
---@class ACAnalysisRankData
---@field name string Display name
---@field amount integer Copper
---@field income boolean Income list; false for the expense list
---@field count integer Number of records
---@field largest integer? Largest single record
---@field share number 0-1 of the period total
---@field merged string? Names of the entries merged into this row
---@field details ACAnalysisDetailLine[]? Extra tooltip lines (Zones page)

---Tooltip line of a ranked entry: { heading } or { name, value }.
---@alias ACAnalysisDetailLine string[]

---@class ACAnalysisRankRow : Frame
---@field rank FontString
---@field name FontString
---@field bar Texture
---@field value FontString
---@field data ACAnalysisRankData?

---Ranked list (income or expense) on the Categories or Zones page.
---@class ACAnalysisRankColumn
---@field rows ACAnalysisRankRow[]
---@field barMax number Width of the longest bar
---@field total FontString
---@field empty FontString

---Chart area of the analysis window.
---@class ACAnalysisPlot : Frame
---@field grid table<integer, Texture> Horizontal grid lines, 0 = baseline
---@field labels table<integer, FontString> Axis labels, parallel to grid

---Hover column of one day in the analysis charts.
---@class ACAnalysisHit : Frame
---@field index integer

---Values shown in the tooltip of one day.
---One point of the Overview: a day, or a week, month or year of the period.
---@class ACAnalysisDayData
---@field day integer YYYYMMDD, first day of the point within the period
---@field lastDay integer YYYYMMDD, last day of the point within the period
---@field recorded boolean? Working flag while the points are built
---@field unit "day"|"week"|"month"|"year"
---@field unitStart integer YYYYMMDD, first day of the whole unit
---@field income integer
---@field expense integer
---@field net integer
---@field noData boolean
---@field balance integer?
---@field carried boolean Balance carried over: no record on any day of the point

---Regions drawn for one day of the analysis charts.
---@class ACAnalysisDay
---@field income Texture Income bar
---@field expense Texture Expense bar
---@field dot Texture Balance point
---@field line Line? Balance segment from the previous day; nil without Frame:CreateLine
---@field dateText FontString
---@field hit ACAnalysisHit
---@field data ACAnalysisDayData?

---Values shown in the tooltip of one hour on the Hours page.
---@class ACAnalysisHourData
---@field hour integer 0-23
---@field i integer Copper in
---@field o integer Copper out
---@field m integer Online minutes
---@field a integer AFK minutes (at most m)

---Regions drawn for one hour on the Hours page.
---@class ACAnalysisHour
---@field income Texture Income bar
---@field expense Texture Expense bar
---@field afk Texture AFK minutes, bottom of the online bar
---@field active Texture Active minutes, stacked on the AFK part
---@field hourText FontString
---@field hit ACAnalysisHit
---@field data ACAnalysisHourData?

---@class ACMoneyInfoFrame : Frame
---@field Text FontString

---@type ACMainFrame
AccountantClassicFrame = nil

---@type ScrollFrame
AccountantClassicScrollBar = nil

---@type Button
AccountantClassicFrameResetButton = nil

---@type ACTab
AccountantClassicFrameTab1 = nil

---@type ACDropDown
AccountantClassicFrameServerDropDown = nil

---@type ACDropDown
AccountantClassicFrameFactionDropDown = nil

---@type ACDropDown
AccountantClassicFrameCharacterDropDown = nil

---@type ACMoneyInfoFrame
AccountantClassicMoneyInfoFrame = nil

---@type ACAnalysisFrame
AccountantClassicAnalysisFrame = nil

---Title bar button of the main window that opens the analysis window.
---@type Button
AccountantClassicFrameAnalysisButton = nil

------------------------------------------------------------------------
-- LibUIDropDownMenu-4.0 (no annotations ship with the library)
------------------------------------------------------------------------

---Entry passed to UIDropDownMenu_AddButton.
---@class ACDropDownInfo
---@field text string?
---@field value any
---@field arg1 any
---@field arg2 any
---@field func fun(self: ACDropDownButton, arg1: any, arg2: any, checked: boolean?)?
---@field checked boolean|fun(self: ACDropDownButton): boolean?
---@field icon string|integer?
---@field colorCode string? "|cAARRGGBB" prefix for the text
---@field tooltipTitle string?
---@field tooltipText string?
---@field tooltipOnButton boolean?
---@field notCheckable boolean?
---@field isTitle boolean?
---@field disabled boolean?

---Menu button handed to an ACDropDownInfo.func callback.
---@class ACDropDownButton : Button
---@field value any
---@field arg1 any
---@field arg2 any
---@field checked boolean?

---@class ACLibUIDropDownMenu
local LibUIDropDownMenu = {}

---@param name string? Global frame name
---@param parent Frame?
---@return ACDropDown
function LibUIDropDownMenu:Create_UIDropDownMenu(name, parent) end

---@param frame Frame
---@param initFunction fun(frame: Frame, level: integer?, menuList: any?)
---@param displayMode string?
---@param level integer?
---@param menuList any?
function LibUIDropDownMenu:UIDropDownMenu_Initialize(frame, initFunction, displayMode, level, menuList) end

---@return ACDropDownInfo
function LibUIDropDownMenu:UIDropDownMenu_CreateInfo() end

---@param info ACDropDownInfo
---@param level integer?
function LibUIDropDownMenu:UIDropDownMenu_AddButton(info, level) end

---@param frame Frame
---@param value any
---@param useValue boolean?
function LibUIDropDownMenu:UIDropDownMenu_SetSelectedValue(frame, value, useValue) end

---@param frame Frame
---@param width number
---@param padding number?
function LibUIDropDownMenu:UIDropDownMenu_SetWidth(frame, width, padding) end

---@param frame Frame
---@param text string?
function LibUIDropDownMenu:UIDropDownMenu_SetText(frame, text) end

---@param frame Frame
---@param justifyH "LEFT"|"CENTER"|"RIGHT"
function LibUIDropDownMenu:UIDropDownMenu_JustifyText(frame, justifyH) end

---@param frame Frame
function LibUIDropDownMenu:UIDropDownMenu_EnableDropDown(frame) end

---@param frame Frame
function LibUIDropDownMenu:UIDropDownMenu_DisableDropDown(frame) end

---@param level integer?
function LibUIDropDownMenu:CloseDropDownMenus(level) end

------------------------------------------------------------------------
-- Globals from other clients / addons that the WoW API extension does not know
------------------------------------------------------------------------

---WoW: Forever project ID; only defined on the Forever client.
---@type integer?
WOW_PROJECT_CAMELOT = nil

---Legacy Interface Options panel (pre-Dragonflight clients without the Settings API).
---@type Frame?
InterfaceOptionsFrame = nil

---Legacy Interface Options API (pre-Dragonflight clients without the Settings API).
---@param panel string|Frame Category name or panel frame
function InterfaceOptionsFrame_OpenToCategory(panel) end

---Titan Panel: refreshes a plugin button. Only present when Titan Panel is loaded.
---@type fun(id: string)?
TitanPanelButton_UpdateButton = nil
