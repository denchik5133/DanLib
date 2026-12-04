/***
 *   @addon         DanLib
 *   @component     User Settings Page
 *   @license       MIT License
 *   @version       1.4.1
 *   @release_date  16/03/2025
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Dynamic user configuration panel for DanLib framework with collapsible
 *                  categories, multiple input types (int, string, bool, key, custom), and
 *                  automatic saving. Provides visual interface for managing module settings
 *                  with real-time validation and tooltips.
 *
 *   @functions     
 *                  - Collapsible category system with smooth animations
 *                  - Multiple setting types (Int, String, Bool, Key, Table, Custom)
 *                  - Real-time auto-save on change
 *                  - Reset individual settings or entire module
 *                  - Help tooltips for complex settings
 *                  - Custom action buttons per setting
 *                  - Sorted module display by priority
 *                  - Key binding validation with banned keys
 *                  - ComboBox support for enum values
 *                  - Custom VGUI element integration
 *                  - Real-time UI sync when values are changed externally (e.g. from other addons)
 *
 *   @notes         Requires DanLib.UserModules to be populated with module configurations.
 *                  Settings are automatically persisted to data/danlib/config/modules/<id>.txt
 */



-- Cache DanLib modules
local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DCustomUtils = DanLib.CustomUtils.Create
local DMaterials = DanLib.Config.Materials
local DType = DanLib.Type
local DHook = DanLib.Hook
local DUI = DanLib.UI
local USERCONFIG = DanLib.USERCONFIG

-- Cache standard Lua functions
local _pairs = pairs
local _ipairs = ipairs
local _max = math.max
local _ceil = math.ceil
local _floor = math.floor
local _lower = string.lower
local _find = string.find
local _tostring = tostring
local _tonumber = tonumber
local _SimpleText = draw.SimpleText
local color_white = color_white
local _TEXT_ALIGN_LEFT = TEXT_ALIGN_LEFT
local _TEXT_ALIGN_CENTER = TEXT_ALIGN_CENTER
local _IsValid = IsValid
local _Color = Color

-- PAGE CONFIGURATION
local SETUP = DBase.CreatePage('User')
SETUP:SetOrder(2)
SETUP:SetIcon('bQldJcj')
SETUP:SetID('player_settings')
SETUP:SetKeyboardInput(true)

function SETUP:Create(parent)
    -- Do NOT call DanLib.LoadUserConfig() here — it reads from disk and would
    -- overwrite any in-memory changes that haven't been flushed yet
    -- (e.g. a debounced save from DanLib.Client.SetValue that is still pending).
    -- Config is already loaded at startup via InitPostEntity.
    local settings = parent:Add('DanLib.UI.UserSetup')
    settings:Dock(FILL)
end

-- MAIN SETUP PANEL
local SETUP_PANEL = DanLib.UiPanel()

function SETUP_PANEL:Init()
    self.sortedConfigCache = nil
    self.sortedRowsCache = { }
    self.defaultFont = 'danlib_font_18'
    self.defaultFont16 = 'danlib_font_16'
    self.defaultFont14 = 'danlib_font_14'
    self.themeCache = { }
    self.selectedModuleKey = nil

    -- Table to track active input controls for external sync: [moduleID][varKey] = inputControl
    self.inputControls = { }

    -- Guard flag: prevents onChangeCallback from firing when SyncControl updates a control,
    -- which would cause an infinite hook loop (external change → SyncControl → OnChange → hook → SyncControl → ...)
    self.syncingFromExternal = false

    self:CacheThemeColors()
    self:TopHeader()

    self.scroll = DBase.CreateUIScroll(self)
    self.scroll:Pin()

    self:Refresh()

    -- Listen for value changes triggered from outside the settings menu
    -- (e.g. a chat addon calling DanLib.Client.SetValue to save window position/size)
    local hookName = 'DanLib.UserSetup.ExternalSync_' .. _tostring(self)
    DHook:Add('DanLib.ClientConfigChanged', hookName, function(moduleID, variable, value)
        -- Panel may have been closed without OnRemove firing (parent removal, GC, etc.)
        -- In GMod, accessing methods on an invalid panel returns nil, so we must guard here.
        if (not _IsValid(self)) then
            DHook:Remove('DanLib.ClientConfigChanged', hookName)
            return
        end
        self:SyncControl(moduleID, variable, value)
    end)
end

-- Remove the hook when the panel is closed to avoid ghost listeners
function SETUP_PANEL:OnRemove()
    DHook:Remove('DanLib.ClientConfigChanged', 'DanLib.UserSetup.ExternalSync_' .. _tostring(self))
end

-- Cache all theme colors once
function SETUP_PANEL:CacheThemeColors()
    self.themeCache = {
        secondary_dark = DBase:Theme('secondary_dark'),
        secondary = DBase:Theme('secondary'),
        secondary_150 = DBase:Theme('secondary', 150),
        secondary_50 = DBase:Theme('secondary', 50),
        mat_150 = DBase:Theme('mat', 150),
        mat_100 = DBase:Theme('mat', 100),
        decor = DBase:Theme('decor'),
        text = DBase:Theme('text'),
        textMuted = DBase:Theme('text', 180),
        title = DBase:Theme('decor'),
        muted = DBase:Theme('text'),
        surface = DBase:Theme('secondary', 150),
        surfaceHover = DBase:Theme('secondary'),
        surfaceRaised = DBase:Theme('secondary_dark'),
        outline = DBase:Theme('mat', 100),
        settingsAccent = DBase:GetColor('Yellow'),
        settingsAccent_60 = DBase:GetColor('Yellow', 40),
        settingsAccent_22 = _Color(36, 47, 61)
    }
end

function SETUP_PANEL:TopHeader()
    local cache = self.themeCache

    self.header = DCustomUtils(self)
    self.header:PinMargin(TOP, nil, nil, nil, 12)
    self.header:SetTall(46)
    self.header:ApplyShadow(10, false)
    self.header.icon = 32
    self.header.iconMargin = 10
    self.header:ApplyEvent(nil, function(sl, w, h)
        DUtils:DrawRoundedBox(0, 0, w, h, cache.secondary_dark)
        local selected = self.selectedModuleKey ~= nil
        local currentIconMargin = selected and 48 or sl.iconMargin
        local titleX = currentIconMargin + 44
        DUtils:DrawSquareWithIcon(currentIconMargin, h / 2 - sl.icon / 2, _Color(36, 47, 61), sl.icon, 'bQldJcj', 6)
        DUtils:DrawDualText(titleX, h / 2, DBase:L('#settings'), self.defaultFont, cache.decor, DBase:L('#settings.description'), self.defaultFont16, cache.text, _TEXT_ALIGN_LEFT, nil, _max(80, w - titleX - 341))
    end)

    local dockMargin = (self.header:GetTall() - 30) * 0.5
    self.backButton = DBase.CreateUIButton(self.header, {
        pos = { 10, 7 },
        size = { 32, 32 },
        background = { cache.secondary_150, 6 },
        icon = { DMaterials['LeftArrow'], cache.mat_150, 16 },
        tooltip = { DBase:L('#modules.back'), nil, nil, TOP },
        visible = false,
        click = function()
            self:TransitionToModule(nil)
        end
    })

    self.searchEntry = DBase.CreateTextEntry(self.header, {
        dock = { RIGHT, dockMargin },
        icon = DMaterials['Search'],
        wide = 235,
        placeholder = DBase:L('#settings.search.modules'),
        onChange = function()
            self.selectedModuleKey = nil
            self:Refresh()
        end
    })
end

function SETUP_PANEL:ResetAll()
    for _, module in _pairs(DanLib.UserModules) do
        module:ResetAll()
    end
    self.sortedConfigCache = nil
    self:Refresh()
end

function SETUP_PANEL:CreateButton(name, onClick)
    return DBase.CreateUIButton(self.header, {
        background = false,
        dock_indent = { RIGHT, nil, 7, 6, 7 },
        autoWidth = 16,
        hover = { self.themeCache.settingsAccent_60, nil, 6 },
        text = { name, nil, nil, nil, self.themeCache.settingsAccent },
        click = onClick
    })
end

function SETUP_PANEL:GetSortedConfig()
    if (not self.sortedConfigCache) then
        self.sortedConfigCache = { }
        for k, v in _pairs(DanLib.UserModules) do
            DTable:Add(self.sortedConfigCache, { _tonumber(v.SortOrder) or 0, k, _lower(_tostring(v.Title or k)) })
        end
        DTable:Sort(self.sortedConfigCache, function(a, b)
            if (a[1] ~= b[1]) then
                return a[1] < b[1]
            end

            if (a[3] ~= b[3]) then
                return a[3] < b[3]
            end
            return _lower(_tostring(a[2])) < _lower(_tostring(b[2]))
        end)
    end
    return self.sortedConfigCache
end

local function _containsSearchText(searchText, value)
    if (not searchText or searchText == '') then
        return false
    end
    return _find(_lower(_tostring(value or '')), searchText, 1, true) ~= nil
end

local function _truncateSettingText(text, font, maxWidth)
    if (maxWidth == nil or DUtils:TextSize(text, font).w <= maxWidth) then
        return text
    end

    local ellipsis = '...'
    local ellipsisWidth = DUtils:TextSize(ellipsis, font).w
    local truncatedText = text
    while (#truncatedText > 0 and DUtils:TextSize(truncatedText, font).w + ellipsisWidth > maxWidth) do
        truncatedText = truncatedText:sub(1, -2)
    end

    return truncatedText .. ellipsis
end

local function _getModulePresentation(moduleKey, module, defaultAccent)
    local icon = module.Icon
    local accent = module.Color
    local configModules = DanLib.ConfigMeta
    local configModule = configModules and configModules[moduleKey]

    if (configModules and (not configModule or not icon or icon == 'bQldJcj' or not accent)) then
        local targetKey = _lower(_tostring(moduleKey or ''))
        local targetTitle = _lower(_tostring(module.Title or ''))
        for configKey, candidate in _pairs(configModules) do
            if (_lower(_tostring(configKey)) == targetKey or (targetTitle ~= '' and _lower(_tostring(candidate.Title or '')) == targetTitle)) then
                configModule = candidate
                break
            end
        end
    end

    if (not icon or icon == 'bQldJcj') and configModule then
        icon = configModule.Icon
    end

    if (not accent) and configModule then
        accent = configModule.Color
    end

    return icon or DMaterials['Module'], accent or defaultAccent
end

function SETUP_PANEL:GetModuleRows(moduleKey, module)
    local rows = self.sortedRowsCache[moduleKey]
    if (not rows) then
        rows = module:GetSorted()
        self.sortedRowsCache[moduleKey] = rows
    end
    return rows
end

function SETUP_PANEL:GetMatchingModules(searchText)
    local matchingModules = { }

    for _, config in _ipairs(self:GetSortedConfig()) do
        local moduleKey = config[2]
        local module = DanLib.UserModules[moduleKey]
        if (not module or module.Hidden) then
            continue
        end

        local rows = self:GetModuleRows(moduleKey, module)
        local moduleMatches = _containsSearchText(searchText, module.Title) or _containsSearchText(searchText, module.Description)
        local hasMatch = (searchText == '') or moduleMatches

        if (not hasMatch) then
            local categoryMatches = false
            for _, val in _ipairs(rows) do
                if val.IsSeparator then
                    categoryMatches = _containsSearchText(searchText, val.Name)
                elseif categoryMatches or _containsSearchText(searchText, val.Name) or _containsSearchText(searchText, val.Description) or _containsSearchText(searchText, val.Key) then
                    hasMatch = true
                    break
                end
            end
        end

        if hasMatch then
            matchingModules[#matchingModules + 1] = { moduleKey, module }
        end
    end

    return matchingModules
end

function SETUP_PANEL:GetVisibleRows(moduleKey, module, searchText)
    local rows = self:GetModuleRows(moduleKey, module)
    local moduleMatches = _containsSearchText(searchText, module.Title) or _containsSearchText(searchText, module.Description)

    if (searchText == '' or moduleMatches) then
        return rows
    end

    local visibleRows = { }
    local pendingSeparator
    local separatorMatches = false
    local separatorAdded = false

    for _, val in _ipairs(rows) do
        if val.IsSeparator then
            pendingSeparator = val
            separatorMatches = _containsSearchText(searchText, val.Name)
            separatorAdded = false
        elseif separatorMatches or _containsSearchText(searchText, val.Name) or _containsSearchText(searchText, val.Description) or _containsSearchText(searchText, val.Key) then
            if (pendingSeparator and not separatorAdded) then
                visibleRows[#visibleRows + 1] = pendingSeparator
                separatorAdded = true
            end
            visibleRows[#visibleRows + 1] = val
        end
    end

    return visibleRows
end

function SETUP_PANEL:CreateEmptyState(parent, text)
    local emptyState = DCustomUtils(parent)
    emptyState:PinMargin(TOP, 8, 10, 8, 0)
    emptyState:SetTall(44)
    emptyState:ApplyEvent(nil, function(sl, w, h)
        _SimpleText(text, self.defaultFont16, w * 0.5, h * 0.5, self.themeCache.muted, _TEXT_ALIGN_CENTER, _TEXT_ALIGN_CENTER)
    end)
    return emptyState
end

function SETUP_PANEL:Refresh()
    if (not _IsValid(self.scroll)) then
        return
    end

    local searchQuery = _lower(_tostring(self.searchEntry:GetValue() or ''))
    local matchingModules = self:GetMatchingModules(searchQuery)
    local selectedModuleFound = false

    for _, entry in _ipairs(matchingModules) do
        if (entry[1] == self.selectedModuleKey) then
            selectedModuleFound = true
            break
        end
    end

    if (not selectedModuleFound) then
        self.selectedModuleKey = nil
    end

    if _IsValid(self.backButton) then
        self.backButton:SetVisible(self.selectedModuleKey ~= nil)
    end

    self:RenderModules(matchingModules, searchQuery)
end

function SETUP_PANEL:RenderModules(matchingModules, searchText)
    self.scroll:Clear()
    self.inputControls = { }

    if (#matchingModules == 0) then
        self:CreateEmptyState(self.scroll, 'No settings match your search')
        return
    end

    if (searchText ~= '') then
        self:RenderSearchResults(matchingModules, searchText)
        return
    end

    if self.selectedModuleKey then
        for _, entry in _ipairs(matchingModules) do
            if (entry[1] == self.selectedModuleKey) then
                self:CreateModuleDetail(entry[1], entry[2], searchText)
                return
            end
        end
    end

    self:CreateModuleList(matchingModules, searchText)
end

function SETUP_PANEL:TransitionToModule(moduleKey)
    if self.transitioning then
        return
    end

    if (not _IsValid(self.scroll)) then
        self.selectedModuleKey = moduleKey
        return
    end

    self.transitioning = true
    self.scroll:AlphaTo(0, 0.12, 0, function()
        if (not _IsValid(self) or not _IsValid(self.scroll)) then
            return
        end

        self.selectedModuleKey = moduleKey
        self:Refresh()
        self.scroll:SetAlpha(0)
        self.scroll:AlphaTo(255, 0.18, 0, function()
            if _IsValid(self) then
                self.transitioning = false
            end
        end)
    end)
end

function SETUP_PANEL:RenderSearchResults(matchingModules, searchText)
    self:CreateOverviewHeading(self.scroll, searchText)

    for _, entry in _ipairs(matchingModules) do
        local moduleKey = entry[1]
        local module = entry[2]
        local rows = self:GetVisibleRows(moduleKey, module, searchText)
        local optionCount = 0

        for _, val in _ipairs(rows) do
            if (not val.IsSeparator) then
                optionCount = optionCount + 1
            end
        end

        if (optionCount > 0) then
            self:CreateSearchModuleHeader(self.scroll, moduleKey, module, optionCount)
            for _, val in _ipairs(rows) do
                if val.IsSeparator then
                    self:CreateCategorySeparator(self.scroll, val)
                else
                    self:CreateSettingRow(self.scroll, module, val)
                end
            end
        end
    end
end

function SETUP_PANEL:CreateSearchModuleHeader(parent, moduleKey, module, optionCount)
    local cache = self.themeCache
    local moduleTitle = module.Title or moduleKey
    local moduleIcon, moduleAccent = _getModulePresentation(moduleKey, module, cache.settingsAccent)
    local header = DCustomUtils(parent)

    header:PinMargin(TOP, nil, 8, 8)
    header:SetTall(38)
    header:ApplyEvent(nil, function(sl, w, h)
        _SimpleText(moduleTitle, self.defaultFont, 6, h * 0.5, moduleAccent, _TEXT_ALIGN_LEFT, _TEXT_ALIGN_CENTER)
        DUtils:DrawTextCard(w - 6, h * 0.5, _tostring(optionCount) .. ' MATCHING SETTINGS', {
            font = self.defaultFont14,
            anchor = 'right',
            centerY = true,
            panel = sl
        })
    end)
end

function SETUP_PANEL:CreateOverviewHeading(parent, searchText)
    local cache = self.themeCache
    local heading = DCustomUtils(parent)
    heading:PinMargin(TOP, 0, 4, 0, 4)
    heading:SetTall(36)
    heading:ApplyEvent(nil, function(_, w, h)
        _SimpleText('Matching settings', self.defaultFont16, 6, h * 0.5, cache.decor, _TEXT_ALIGN_LEFT, _TEXT_ALIGN_CENTER)
    end)
end

function SETUP_PANEL:CreateModuleList(matchingModules, searchText)
    local cache = self.themeCache
    for _, entry in _ipairs(matchingModules) do
        local moduleKey = entry[1]
        local module = entry[2]
        local selectedModuleKey = moduleKey
        local selectedModule = module
        local visibleRows = self:GetVisibleRows(moduleKey, module, searchText)
        local optionCount = 0
        for _, val in _ipairs(visibleRows) do
            if (not val.IsSeparator) then
                optionCount = optionCount + 1
            end
        end

        local moduleTitle = selectedModule.Title or selectedModuleKey
        local moduleDescription = selectedModule.Description or ''
        local moduleIcon, moduleAccent = _getModulePresentation(selectedModuleKey, selectedModule, cache.settingsAccent)
        local moduleAccentSoft = _Color(moduleAccent.r, moduleAccent.g, moduleAccent.b, 28)

        local module = DBase.CreateUIButton(self.scroll, {
            dock_indent = { TOP, nil, 4, nil, 4 },
            background = { cache.surface, 6 },
            hover = { cache.surfaceHover, nil, 6 },
            tall = 52,
            paint = function(sl, w, h)
                DUtils:DrawSquareWithIcon(10, h / 2 - sl.icon / 2, cache.settingsAccent_22, sl.icon, moduleIcon, 6, sl)
                DUtils:DrawDualText(54, h * 0.5 - 1, moduleTitle, self.defaultFont, moduleAccent, moduleDescription, self.defaultFont16, cache.text, _TEXT_ALIGN_LEFT, nil, _max(80, w - 180))
                DUtils:DrawTextCard(w - 40, h * 0.5, _tostring(optionCount) .. ' OPTIONS', {
                    font = self.defaultFont14,
                    anchor = 'right',
                    centerY = true,
                    outlineColor = false,
                    panel = sl
                })
                DUtils:DrawIconRotated(w - 20, h * 0.5, 14, 14, 0, DMaterials['Arrow'], cache.mat_150)
            end,
            click = function()
                self:TransitionToModule(selectedModuleKey)
            end
        })
        module.icon = 36
    end
end

function SETUP_PANEL:CreateModuleDetail(moduleKey, module, searchText)
    local rows = self:GetVisibleRows(moduleKey, module, searchText)
    local optionCount = 0
    for _, val in _ipairs(rows) do
        if not val.IsSeparator then
            optionCount = optionCount + 1
        end
    end

    if (optionCount == 0) then
        self:CreateEmptyState(self.scroll, 'No settings match your search')
        return
    end

    for _, val in _ipairs(rows) do
        if val.IsSeparator then
            self:CreateCategorySeparator(self.scroll, val)
        else
            self:CreateSettingRow(self.scroll, module, val)
        end
    end
end

--- Renders a category header separator row between option groups.
-- @param parent (Panel): Container to add the separator into.
-- @param val (table): Sentinel row produced by GetSorted (IsSeparator = true).
function SETUP_PANEL:CreateCategorySeparator(parent, val)
    local separatorH = 32
    local info = val.CategoryInfo
    local color = (info and info.Color) or _Color(67, 156, 242)
    local icon = info and info.Icon
    local name = (info and info.Name) or val.Name or 'Category'

    local separator = DCustomUtils(parent)
    separator:PinMargin(TOP, nil, 8, 8)
    separator:SetTall(separatorH)
    separator:ApplyEvent(nil, function(sl, w, h)
        local iconSize = 16
        local curX = 4
        if icon then
            DUtils:DrawIcon(curX, h * 0.5 - iconSize * 0.5, iconSize, iconSize, icon, color)
            curX = curX + iconSize + 8
        end
        _SimpleText(name, self.defaultFont, curX, h * 0.5, color, _TEXT_ALIGN_LEFT, _TEXT_ALIGN_CENTER)
    end)
end

function SETUP_PANEL:CreateSettingRow(parent, module, val)
    local headerH = 50
    local cache = self.themeCache
    local settingName = val.Name or 'Unnamed'
    local settingDesc = val.Description or ''

    -- Wrapper: the only panel pinned to the scroll.
    -- Its height grows/shrinks; internal controls never see the resize.
    local wrapper = DCustomUtils(parent)
    wrapper:PinMargin(TOP, nil, 6, 6, 4)
    wrapper:SetTall(headerH)

    -- Match the standard configuration page row dimensions.
    local variablePanel = DCustomUtils(wrapper)
    variablePanel:Pin(TOP)
    variablePanel:SetTall(headerH)
    variablePanel.hasError = false
    variablePanel._setupControls = { }

    function variablePanel:UpdateControlVerticalMargins()
        local verticalMargin = _max(_floor((self:GetTall() - 30) * 0.5), 0)
        for _, controlInfo in _ipairs(self._setupControls or { }) do
            local control = controlInfo.panel
            if _IsValid(control) then
                control:DockMargin(0, verticalMargin, controlInfo.rightMargin, verticalMargin)
            end
        end
    end

    local function registerControl(control, rightMargin)
        if _IsValid(control) then
            variablePanel._setupControls[#variablePanel._setupControls + 1] = {
                panel = control,
                rightMargin = rightMargin
            }
        end
        return control
    end

    local inputWidth = 300
    if (val.Type == DType.Int or val.Type == DType.String) then
        inputWidth = 270
    elseif (val.Type == DType.Bool) then
        inputWidth = 105
    end

    local actionButtonWidth = val.Action and 42 or 0
    local textLayoutCache = { }

    variablePanel:ApplyEvent(nil, function(sl, w, h)
        DUtils:DrawRoundedBox(0, 0, w, h, cache.secondary_150)
        local maxTextWidth = _max(80, w - inputWidth - actionButtonWidth)
        local titleFont = self.defaultFont
        local descriptionFont = self.defaultFont16
        if (textLayoutCache.maxWidth ~= maxTextWidth or textLayoutCache.titleFont ~= titleFont or textLayoutCache.descriptionFont ~= descriptionFont or textLayoutCache.nameSource ~= settingName or textLayoutCache.descriptionSource ~= settingDesc) then
            textLayoutCache.maxWidth = maxTextWidth
            textLayoutCache.titleFont = titleFont
            textLayoutCache.descriptionFont = descriptionFont
            textLayoutCache.nameSource = settingName
            textLayoutCache.descriptionSource = settingDesc
            textLayoutCache.name = _truncateSettingText(DUtils:CleanMarkupText(settingName), titleFont, maxTextWidth)
            textLayoutCache.descriptionMarkup = DUtils:CreateMarkup(settingDesc, descriptionFont, cache.textMuted, maxTextWidth)

            local titleHeight = DUtils:TextSize(textLayoutCache.name, titleFont).h
            local titleLineHeight = DUtils:TextSize('Ag', titleFont).h
            local descriptionLineHeight = DUtils:TextSize('Mg', descriptionFont).h
            local _, descriptionTextHeight = textLayoutCache.descriptionMarkup:Size()
            textLayoutCache.nameY = headerH / 2 - 2 - (titleHeight + titleLineHeight) / 2
            textLayoutCache.descriptionY = textLayoutCache.nameY + titleHeight + 2
            local extraDescriptionHeight = _max(0, descriptionTextHeight - descriptionLineHeight)
            local panelHeight = _max(headerH, _ceil(headerH + extraDescriptionHeight))
            if (sl:GetTall() ~= panelHeight) then
                sl:SetTall(panelHeight)
                sl:UpdateControlVerticalMargins()
            end

            local errorHeight = _IsValid(sl._ep) and sl._ep:GetTall() or 0
            local rowWrapper = sl._wrapper
            local wrapperHeight = panelHeight + errorHeight
            if (_IsValid(rowWrapper) and rowWrapper:GetTall() ~= wrapperHeight) then
                rowWrapper:SetTall(wrapperHeight)
                parent:InvalidateLayout()
            end
        end

        DUtils:DrawNonParsedText(textLayoutCache.name, titleFont, 10, textLayoutCache.nameY, cache.decor, _TEXT_ALIGN_LEFT)
        DUtils:DrawParseText(settingDesc, descriptionFont, 10, textLayoutCache.descriptionY, cache.textMuted, _TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, maxTextWidth, _TEXT_ALIGN_LEFT)
    end)

    if val.HelpText then
        local x = DUtils:TextSize(settingName, self.defaultFont).w
        local helpPanel = DCustomUtils(variablePanel)
        helpPanel:SetPos(x + 14, 6)
        helpPanel:SetSize(14, 14)
        helpPanel:ApplyTooltip(val.HelpText, nil, nil, TOP)
        helpPanel:ApplyEvent(nil, function(sl, w, h)
            DUtils:DrawIcon(0, 0, w, h, DMaterials['Help'] or DMaterials['Info'], cache.mat_100)
        end)
    end

    local inputControl = nil
    local moduleID = module.ID
    local valKey = val.Key

    -- Error strip: child of wrapper, below the row.
    -- Height changes instantly (no gap/jitter); alpha fades via DanLib ApplyLerpFade.
    local errorPanel = DCustomUtils(wrapper)
    errorPanel:Pin(BOTTOM)
    errorPanel:SetTall(0)
    errorPanel:SetAlpha(0)
    errorPanel._errorText = nil
    errorPanel._lastError = ''
    errorPanel:ApplyEvent(nil, function(sl, w, h)
        if (h < 1) then
            return
        end
        DUtils:DrawRoundedBottomBox(0, 0, w, h, DBase:GetColor('Red', 20))
        _SimpleText((sl._errorText or sl._lastError), self.defaultFont14, 10, h * 0.5, DBase:GetColor('Red'), _TEXT_ALIGN_LEFT, _TEXT_ALIGN_CENTER)
    end)

    variablePanel._ep = errorPanel
    variablePanel._wrapper = wrapper
    function variablePanel:ShowValidationError(msg)
        local ep, wr = self._ep, self._wrapper
        ep:ApplyEndAnimations()
        if msg then
            ep._lastError = msg
            ep._errorText = msg
            self.hasError = true
            -- Expand instantly, then fade in text
            ep:SetTall(22)
            wr:SetTall(self:GetTall() + 22)
            ep:ApplyLerpFade(0.2, ep:GetAlpha(), 255)
        else
            ep._errorText = nil
            self.hasError = false
            ep:SetTall(0)
            wr:SetTall(self:GetTall())
        end
        parent:InvalidateLayout()
    end

    -- Reset button: resets this single variable to default
    registerControl(self:CreateResetButton(variablePanel, function()
        if val.Validation then
            local isValid, reason = val.Validation(val.Default)
            if (not isValid) then
                variablePanel:ShowValidationError(reason or 'Invalid value')
                return
            end
        end

        variablePanel:ShowValidationError(nil)
        USERCONFIG[moduleID][valKey] = val.Default
        DHook:Run('DanLib.ClientConfigChanged', moduleID, valKey, val.Default)
        DanLib.SaveUserConfig()

        if _IsValid(inputControl) then
            self:_ApplyValueToControl(inputControl, val, val.Default)
        end
    end), 11)

    local wide = 200
    local margiMoveToRight = 8
    local margin = 10

    -- onChange: called when the user edits a control directly inside the panel.
    -- The guard prevents this from re-firing when SyncControl updates the control from outside.
    local function onChangeCallback(newValue)
        if self.syncingFromExternal then
            return
        end

        if val.Validation then
            local isValid, reason = val.Validation(newValue)
            if (not isValid) then
                variablePanel:ShowValidationError(reason or 'Invalid value')
                return false
            end
        end

        variablePanel:ShowValidationError(nil)
        USERCONFIG[moduleID][valKey] = newValue
        DHook:Run('DanLib.ClientConfigChanged', moduleID, valKey, newValue)

        DTimer:Create('DanLib_AutoSave_' .. moduleID .. '_' .. valKey, 1, 1, function()
            DanLib.SaveUserConfig()
        end)
    end

    if val.GetOptions then
        local currentValue = module:GetValue(valKey)
        local choices = { }
        for key, value in _pairs(val.GetOptions()) do
            choices[#choices + 1] = {
                text = value,
                value = key,
                selected = (currentValue == key)
            }
        end

        local comboSelect = DBase.CreateUIComboBox(variablePanel, {
            choices = choices,
            value = currentValue,
            text = currentValue,
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = wide,
            onSelect = function(_, index, value, data)
                onChangeCallback(data)
            end
        })
        comboSelect:DisableShadows()

        inputControl = comboSelect
        registerControl(comboSelect, margiMoveToRight)

    elseif (val.Type == DType.Table and val.VguiElement) then
        local editButton = DBase.CreateUIButton(variablePanel, {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = 32,
            icon = { DMaterials['Edit'] },
            tooltip = { DBase:L('#edit'), nil, nil, TOP },
            click = function(sl)
                if DUI:Valid(sl.con) then
                    sl.con:Remove()
                    return
                end
                local Container = DCustomUtils(nil, val.VguiElement)
                sl.con = Container
                Container:FillPanel()
            end
        })
        registerControl(editButton, margiMoveToRight)
    elseif (val.Type == DType.Int) then
        local numberWang
        local function commitIntValue()
            local newVal = _tonumber(numberWang:GetValue()) or 0
            onChangeCallback(newVal)
        end

        local numberOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = wide,
            highlightColor = cache.secondary_50,
            value = module:GetValue(valKey),
            shadow = { 10, false, 5 },
            onValueChanged = commitIntValue,
            onEnter = commitIntValue,
            onLoseFocus = commitIntValue
        }
        if (val.Min ~= nil and val.Max ~= nil) then
            numberOptions.min = val.Min
            numberOptions.max = val.Max
        end

        numberWang = DBase.CreateNumberWang(variablePanel, numberOptions)
        inputControl = numberWang
        registerControl(numberWang, margiMoveToRight)
    elseif (val.Type == DType.String) then
        local textOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = wide,
            highlightColor = cache.secondary_50,
            value = module:GetValue(valKey) or '',
            onChange = function(textEntry)
                local newVal = textEntry:GetValue()
                onChangeCallback(newVal)
            end
        }
        local textEntry = DBase.CreateTextEntry(variablePanel, textOptions)
        textEntry:DisableShadows()

        inputControl = textEntry
        registerControl(textEntry, margiMoveToRight)
    elseif (val.Type == DType.Bool) then
        local checkboxOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = 32,
            value = module:GetValue(valKey),
            shadow = { 10, false, 5 },
            change = function(_, value)
                onChangeCallback(value)
            end
        }
        local checkBox = DBase.CreateUICheckbox(variablePanel, checkboxOptions)
        inputControl = checkBox
        registerControl(checkBox, margiMoveToRight)
    elseif (val.Type == DType.Key) then
        local bannedBind = val.bannedKeys or { }
        -- GetValue now returns a numeric GMod KEY_ code (0 = no key).
        local gvalBind = _tonumber(module:GetValue(valKey)) or 0
        local binder
        local restoringBannedBind = false
        local binderOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = wide,
            value = gvalBind,
            tooltip = { DBase:L('#key.bind.help'), nil, nil, TOP },
            shadow = { 10, false, 5 },
            change = function(_, value)
                if (self.syncingFromExternal or restoringBannedBind) then
                    return
                end

                -- value is already a numeric GMod KEY_ code from input.CheckKeyTrapping().
                local keyName = input.GetKeyName(value) or ''
                if (#bannedBind > 0 and DanLib.Table:HasValue(bannedBind, keyName)) then
                    DBase:ScreenNotification(DBase:L('#key.bind.forbidden'), DBase:L('#key.bind.binding'), 'ERROR')
                    restoringBannedBind = true
                    binder:SetValue(gvalBind)
                    restoringBannedBind = false
                    return
                end

                gvalBind = value
                onChangeCallback(value)
            end
        }
        binder = DBase.CreateUIBinder(variablePanel, binderOptions)
        inputControl = binder
        registerControl(binder, margiMoveToRight)
    end

    if val.Action then
        registerControl(self:CreateActionButton(variablePanel, val), 11)
    end

    -- Track the input control so SyncControl can update it when the value changes externally
    if inputControl then
        if (not self.inputControls[moduleID]) then
            self.inputControls[moduleID] = { }
        end
        self.inputControls[moduleID][valKey] = inputControl
    end

    variablePanel:UpdateControlVerticalMargins()
    return variablePanel
end

--- Updates a single input control when its value is changed from outside the settings menu.
-- Called automatically via the DanLib.ClientConfigChanged hook.
-- Uses self.syncingFromExternal to prevent the control's own OnChange from re-firing the hook.
-- @param moduleID (string): Module ID
-- @param variable (string): Variable name
-- @param value (any): New value
function SETUP_PANEL:SyncControl(moduleID, variable, value)
    if (not self.inputControls[moduleID]) then
        return
    end

    local inputControl = self.inputControls[moduleID][variable]
    if (not _IsValid(inputControl)) then
        return
    end

    local mod = DanLib.UserModules[moduleID]
    if (not mod) then
        return
    end

    local varData = mod.Variables[variable]
    if (not varData) then
        return
    end

    -- Set the guard so the control's OnChange/OnValueChanged doesn't trigger onChangeCallback again
    self.syncingFromExternal = true
    self:_ApplyValueToControl(inputControl, varData, value)
    self.syncingFromExternal = false
end

--- Internal helper: applies a value to an input control based on its type.
-- Shared by SyncControl and the reset button callback.
-- @param (inputControl): VGUI panel
-- @param (varData): Variable definition table (must have .Type, .bannedKeys, .GetOptions)
-- @param (value): Value to apply
function SETUP_PANEL:_ApplyValueToControl(inputControl, varData, value)
    if (not _IsValid(inputControl)) then
        return
    end

    if varData.GetOptions then
        -- Find the matching choice by its data and update display text directly.
        -- Using SetValue(raw_key) would show the key instead of the label, so we
        -- bypass ChooseOption (which fires OnSelect) and write text/selected directly.
        for i = 1, #inputControl.Choices do
            if inputControl.Data[i] == value then
                inputControl.text = inputControl.Choices[i]
                inputControl.selected = i
                return
            end
        end
        -- Fallback: no matching choice found, show raw value
        inputControl:SetValue(_tostring(value or ''))
    elseif varData.Type == DType.Int then
        inputControl:SetValue(value or 0)
    elseif varData.Type == DType.String then
        inputControl:SetValue(value or '')
    elseif varData.Type == DType.Bool then
        inputControl:SetValue(value or false)
    elseif varData.Type == DType.Key then
        -- Pass the numeric GMod KEY_ code directly; SetValue expects a number.
        inputControl:SetValue(_tonumber(value) or 0)
    end
end

function SETUP_PANEL:CreateResetButton(variablePanel, onReset)
    return DBase.CreateUIButton(variablePanel, {
        dock_indent = { RIGHT, nil, 10, 15 - 4, 10 },
        wide = 32,
        icon = { DMaterials['Reset'] },
        tooltip = { DBase:L('#resetting.changes'), nil, nil, TOP },
        click = onReset
    })
end

function SETUP_PANEL:CreateActionButton(variablePanel, val)
    return DBase.CreateUIButton(variablePanel, {
        dock_indent = { RIGHT, nil, 10, 15 - 4, 10 },
        autoWidth = 14,
        icon = { DMaterials['Action'] or DMaterials['Settings'] },
        tooltip = { val.ActionTooltip or 'Action', nil, nil, TOP },
        click = function()
            if val.Action then
                val.Action()
            end
        end
    })
end

SETUP_PANEL:Register('DanLib.UI.UserSetup')
