/***
 *   @addon         DanLib
 *   @component     Settings Page
 *   @license       MIT License
 *   @version       3.0.0
 *   @release_date  10/04/2023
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
 */



local DBase = DanLib.Func
local DNet = DanLib.Net
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local DTimer = DanLib.Timer
local DHook = DanLib.Hook
local DUI = DanLib.UI
local DCustomUtils = DanLib.CustomUtils.Create
local DMaterials = DanLib.Config.Materials

local _IsValid = IsValid
local _pairs = pairs
local _ipairs = ipairs
local _Color = Color
local _next = next
local _type = type
local _min = math.min
local _max = math.max
local _ceil = math.ceil
local _floor = math.floor
local _ColorAlpha = ColorAlpha
local _SimpleText = draw.SimpleText
local _DrawText = draw.DrawText
local _guiMouseX = gui.MouseX
local _guiMouseY = gui.MouseY
local _lower = string.lower
local _find = string.find
local _tostring = tostring
local _TEXT_ALIGN_LEFT = TEXT_ALIGN_LEFT
local _TEXT_ALIGN_RIGHT = TEXT_ALIGN_RIGHT

local activeSetupPanels = setmetatable({ }, { __mode = 'k' })
local SETUP_ROW_BOTTOM_MARGIN = 8
local moduleVersions = nil

local function getSetupRowHeightCache(page, val, canvasWidth, titleFont, descriptionFont)
    local layouts = page and page._setupRowHeightCache
    local layout = layouts and val and layouts[val.Key]
    if (not layout or not layout.maxTextWidth or not layout.panelHeight or layout.title == nil or layout.titleY == nil or layout.descriptionY == nil or layout.canvasWidth ~= canvasWidth or layout.titleSource ~= val.Name or layout.descriptionSource ~= val.Description or layout.titleFont ~= titleFont or layout.descriptionFont ~= descriptionFont) then
        return nil
    end

    return layout
end

local function _truncateSetupText(text, font, maxWidth)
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

local function containsSetupSearchText(searchText, value)
    if (searchText == '') then
        return false
    end

    return _find(_lower(_tostring(value or '')), searchText, 1, true) ~= nil
end

local function getSetupSearchRows(moduleKey, module, searchText)
    local rows = module:GetSorted()
    if (searchText == '' or containsSetupSearchText(searchText, moduleKey) or containsSetupSearchText(searchText, module.Title) or containsSetupSearchText(searchText, module.Description)) then
        return rows
    end

    local visibleRows = { }
    local pendingSeparator
    local separatorMatches = false
    local separatorAdded = false

    for _, val in _ipairs(rows) do
        if val.IsSeparator then
            pendingSeparator = val
            separatorMatches = containsSetupSearchText(searchText, val.Name)
            separatorAdded = false
        elseif separatorMatches or containsSetupSearchText(searchText, val.Name) or containsSetupSearchText(searchText, val.Description) or containsSetupSearchText(searchText, val.Key) then
            if (pendingSeparator and not separatorAdded) then
                visibleRows[#visibleRows + 1] = pendingSeparator
                separatorAdded = true
            end
            visibleRows[#visibleRows + 1] = val
        end
    end

    return visibleRows
end

local function RemoveSetupRowChildren(panel)
    local children = panel:GetChildren()
    for index = #children, 1, -1 do
        local child = children[index]
        if _IsValid(child) then
            local linkedPanel = child.con
            if (_IsValid(linkedPanel) and linkedPanel ~= child) then
                linkedPanel:Remove()
            end
            child.con = nil
            RemoveSetupRowChildren(child)
            child:Remove()
        end
    end
end

local SETUP = DBase.CreatePage('settings')
SETUP:SetName(DBase:L('#settings'))
SETUP:SetOrder(5)
SETUP:SetIcon(DMaterials['Settings'])
SETUP:SetID('settings')
SETUP:SetKeyboardInput(true)

--- Checks if the player has access to the administration pages.
-- @param pPlayer Player|nil The player for whom access is being checked. If nil, LocalPlayer() is used.
-- @return boolean Returns true if the player has access, otherwise false.
function SETUP:AccessСheck(pPlayer)
    return DBase.HasPermission(pPlayer or LocalPlayer(), 'AdminPages')
end

--- Creates a settings panel.
-- @param parent Panel The parent panel to which the settings panel will be added.
function SETUP:Create(parent)
    DBase:TutorialSequence('DanLib', 'chat_commands', 'open_settings')
    local settings = parent:Add('DanLib.UI.Setup')
    settings:Dock(FILL)
end 


local SETUP = DanLib.UiPanel()

--- Initializes the setup panel
function SETUP:Init()
    -- Fetch privileged settings only while an authorised settings UI is opened.
    if (DBase.HasPermission(LocalPlayer(), 'EditSettings') or DBase.HasPermission(LocalPlayer(), 'AdminPages')) then
        DNet:Open('DanLib:RequestAdminConfig'):Up()
    end

    self:TopHeader() -- Creating a top header
    self.pages = { } -- Table for page storage
    self.categoryButtons = { } -- Table for category buttons
    self.modulesToPages = { }
    self.pageIndexCounter = 0 -- Counter for unique page indexes
    self.defaultFont = 'danlib_font_18' -- Default font
    self.defaultFont16 = 'danlib_font_16'

    activeSetupPanels[self] = true

    self.tabs = self:Add('DanLib.UI.Tabs')
    self.tabs:DockMargin(0, 8, 0, 0)
    self.tabs.TabID = { }

    self:PopulatePages() -- Filling pages
    self:Refresh() -- Interface update
    self:CheckForUnsavedChanges()
    self:UpdateSaveButtons()
    DNet:Open('DanLib.Modules.RequestVersions'):Up()
end

function SETUP:OnRemove()
    activeSetupPanels[self] = nil
    if _IsValid(self.moduleInfoOverlay) then
        self.moduleInfoOverlay:Remove()
    end
end

-- Creates the top header of the panel
function SETUP:TopHeader()
    self.header = DCustomUtils(self)
    self.header:PinMargin(TOP, nil, nil, nil, 12)
    self.header:SetTall(46)
    self.header:ApplyShadow(10, false)
    self.header.icon = 32
    self.header.iconMargin = 16
    self.header:ApplyBackground(DBase:Theme('secondary_dark'), 6)
    self.header:ApplyEvent(nil, function(sl, w, h)
        DUtils:DrawSquareWithIcon(10, h / 2 - sl.icon / 2, _Color(36, 47, 61), sl.icon, DMaterials['Settings'], 6)
        local textX = sl.iconMargin * 3.4
        local textMaxWidth = w - 300
        if _IsValid(self.searchEntry) then
            local searchX = self.searchEntry:GetX()
            if (searchX > textX) then
                textMaxWidth = _min(textMaxWidth, searchX - textX - 12)
            end
        end
        DUtils:DrawDualText(textX, h / 2, DBase:L('#settings'), self.defaultFont, DBase:Theme('decor'), DBase:L('#settings.description'), self.defaultFont16, DBase:Theme('text'), TEXT_ALIGN_LEFT, nil, _max(80, textMaxWidth))
    end)

    -- Defining the buttons for saving and cancelling
    self.cancelButton = self:CreateButton(DBase:L('cancel'), _Color(209, 53, 62), function()
        DanLib.ChangedConfig = nil
        DHook:Run('DanLib.ConfigSaved') -- hide save notification immediately
        self:Refresh()
    end)
    self.saveButton = self:CreateButton(DBase:L('save'), _Color(67, 156, 242), function()
        self:HandleSave()
    end)
    local dockMargin = (self.header:GetTall() - 30) * 0.5
    self.searchEntry = DBase.CreateTextEntry(self.header, {
        dock = { RIGHT, dockMargin },
        icon = DMaterials['Search'],
        wide = 235,
        placeholder = DBase:L('#settings.search.modules'),
        onChange = function()
            self:Refresh()
        end
    })
end

--- Creates a button in the header
-- @param name: string The name of the button
-- @param color: Color The color of the button
-- @param onClick: function The function to call when the button is clicked
-- @return DButton: The created button
function SETUP:CreateButton(name, color, onClick)
    local Button = DBase.CreateUIButton(self.header, {
        background = false,
        dock_indent = { RIGHT, nil, 7, 6, 7 },
        autoWidth = 14,
        hover = { _ColorAlpha(color, 60), nil, 6 },
        text = { name, nil, nil, nil, color },
        enabled = false,
        click = onClick
    })
    return Button
end

--- Gets a sorted configuration
-- @return table: A sorted table of configuration items
function SETUP:GetSortedConfig()
    local sortedConfig = { }
    for k, v in _pairs(DanLib.ConfigMeta) do
        DTable:Add(sortedConfig, { v.SortOrder, k })
    end
    DTable:SortByMember(sortedConfig, 1, true) -- Sort by order
    return sortedConfig
end

-- The default reset depends on the type.
function SETUP:GetReset(moduleKey, key)
    -- Retrieve module by key
    local module = DanLib.ConfigMeta[moduleKey]
    
    -- Check if the module exists
    if (not module) then
        DBase:PrintError('Module not found: ' .. moduleKey)
        return
    end

    -- Get values by key
    local defaultValues = module:GetDefaultValue(key)

    -- Check the type of the returned value
    if (_type(defaultValues) == 'table') then
        -- If it's a table, copy it
        defaultValues = DTable:Copy(defaultValues)
    elseif (_type(defaultValues) == 'string') then
        -- If it's a string, leave it unchanged
        defaultValues = defaultValues
    elseif (_type(defaultValues) == 'boolean') then
        -- If it's a boolean, leave it unchanged
        defaultValues = defaultValues
    elseif (_type(defaultValues) == 'number') then
        -- If it's a number, leave it unchanged
        defaultValues = defaultValues
    else
        -- If it is not a table, string, or boolean, we print an error message
        DBase:PrintError('A table, string, or boolean was expected but received: ' .. _type(defaultValues))
        return
    end

    -- Call the function to change the configuration
    DBase:SetConfigVariable(moduleKey, key, defaultValues)
end

-- Fills the pages with content
function SETUP:PopulatePages()
    local sortedConfig = self:GetSortedConfig()
    for k, config in _pairs(sortedConfig) do
        local moduleKey = config[2]
        local module = DanLib.ConfigMeta[moduleKey]
        local page = DCustomUtils(self.tabs)
        local scrollPanel = DBase.CreateUIScroll(page)
        scrollPanel:Pin()
        page.scrollPanel = scrollPanel
        page.variablePanels = { }
        page.variableItemIndices = { }
        page._setupRowHeightCache = page._setupRowHeightCache or { }

        scrollPanel:SetVirtualized(true, {
            rowHeight = 58,
            overscan = 3,
            getRowHeight = function(item)
                if (item.kind == 'separator') then
                    return 40
                end
                return item.rowHeight or (item.validationError and 80 or 58)
            end,
            createRow = function(canvas)
                local row = DCustomUtils(canvas)
                row:SetPaintBackgroundEnabled(false)
                row:SetPaintBorderEnabled(false)
                return row
            end,
            bindRow = function(row, item, index, owner)
                item.index = index
                item.scrollPanel = owner
                if (item.kind == 'separator') then
                    self:CreateCategorySeparator(row, item.value)
                else
                    self:CreateVariablePanel(row, item.value, moduleKey, module, page, item)
                end
            end,
            unbindRow = function(row, item)
                if (item.kind ~= 'separator' and item.value and page.variablePanels[item.value.Key] == item.variablePanel) then
                    page.variablePanels[item.value.Key] = nil
                end
                item.variablePanel = nil
                item.index = nil
                item.scrollPanel = nil
                RemoveSetupRowChildren(row)
            end
        })

        -- Increase the page index count
        self.pageIndexCounter = self.pageIndexCounter + 1
        self.modulesToPages[moduleKey] = self.pageIndexCounter -- Assign a unique index

        -- Refreshing a page
        page:ApplyEvent('Refresh', function(sl)
            if (_IsValid(sl.emptyMessagePanel)) then
                sl.emptyMessagePanel:Remove()
            end
            sl.emptyMessagePanel = nil

            local virtualItems = { }
            sl.variablePanels = { }
            sl.variableItemIndices = { }
            local searchText = _IsValid(self.searchEntry) and _lower(_tostring(self.searchEntry:GetValue() or '')) or ''
            for key, val in _ipairs(getSetupSearchRows(moduleKey, module, searchText)) do
                local item = {
                    kind = val.IsSeparator and 'separator' or 'variable',
                    value = val
                }
                virtualItems[#virtualItems + 1] = item
                if (item.kind == 'variable') then
                    local layoutCache = getSetupRowHeightCache(sl, val, scrollPanel:InnerWidth(), self.defaultFont, self.defaultFont16)
                    if layoutCache then
                        item.rowHeight = layoutCache.panelHeight + SETUP_ROW_BOTTOM_MARGIN
                    end
                    sl.variableItemIndices[val.Key] = #virtualItems
                end
            end

            -- Check if there are variables
            if (#virtualItems == 0) then
                -- Create a panel with a message
                sl.emptyMessagePanel = DCustomUtils(page)
                sl.emptyMessagePanel:Pin()
                local emptyText = (searchText ~= '') and DBase:L('#settings.search.empty') or DBase:L('#settings.empty')
                sl.emptyMessagePanel:ApplyText(emptyText, 'danlib_font_26', nil, nil, DBase:Theme('text'))
            end

            scrollPanel:SetVirtualItems(virtualItems)
        end)
        self:AddPageModule(page, k, module, moduleKey) -- Adding a page to the public list
    end

    DHook:Add('DanLib:HooksConfigUpdated', 'HooksConfigUpdated', function()
        self:Refresh()
    end)
end

--- Creates a category separator in the scrollable area
-- @param scrollPanel: The scroll panel to add the separator to
-- @param categoryData: The category data containing name and styling info
function SETUP:CreateCategorySeparator(scrollPanel, categoryData)
    local separatorHeight = 32
    local categoryInfo = categoryData.CategoryInfo
    local categoryColor = categoryInfo and categoryInfo.Color or _Color(67, 156, 242)
    local categoryIcon = categoryInfo and categoryInfo.Icon
    local categoryName = categoryInfo and categoryData.Name or DBase:L('#no.data')
    local separator = DCustomUtils(scrollPanel)
    separator:PinMargin(TOP, nil, 4, 4, 4)
    separator:SetTall(separatorHeight)
    separator:ApplyEvent(nil, function(sl, w, h)
        local textX = 6
        local textY = h / 2
        local iconSize = 16
        local currentX = textX
        if categoryIcon then
            DUtils:DrawIconOrMaterial(currentX, h / 2 - iconSize / 2, iconSize, categoryIcon, categoryColor)
            currentX = currentX + iconSize + 8
        end
        
        -- Draw category name
        _SimpleText(categoryName, self.defaultFont, currentX, textY, categoryColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end)
end

--- Creates a variable panel in the scrollable area
-- @param pages: The scroll panel to add the variable to
-- @param val (table): The variable configuration
-- @param moduleKey (string): The key for the module
-- @param module (table): The module object
-- @param sl (table): Reference to the current setup object
function SETUP:CreateVariablePanel(pages, val, moduleKey, module, sl, virtualItem)
    local headerH = 50
    local customElement = val.Type == DanLib.Type.Table and val.VguiElement
    local setupPage = sl
    setupPage._setupRowHeightCache = setupPage._setupRowHeightCache or { }
    local canvasWidth = virtualItem and _IsValid(virtualItem.scrollPanel) and virtualItem.scrollPanel:InnerWidth() or nil
    local cachedRowLayout = getSetupRowHeightCache(setupPage, val, canvasWidth, self.defaultFont, self.defaultFont16)
    local textLayoutCache = { }
    local initialPanelHeight = cachedRowLayout and cachedRowLayout.panelHeight or headerH
    local function updateVirtualRowHeight(rowHeight)
        if (not virtualItem or virtualItem.rowHeight == rowHeight) then
            return
        end

        virtualItem.rowHeight = rowHeight
        if (virtualItem.index and _IsValid(virtualItem.scrollPanel)) then
            if virtualItem._setupRowHeightPending then
                return
            end

            virtualItem._setupRowHeightPending = true
            local itemIndex = virtualItem.index
            local scrollPanel = virtualItem.scrollPanel
            DTimer:Simple(0, function()
                virtualItem._setupRowHeightPending = nil
                if (not _IsValid(scrollPanel) or not scrollPanel._VirtualItems or scrollPanel._VirtualItems[itemIndex] ~= virtualItem) then
                    return
                end

                scrollPanel:InvalidateVirtualItem(itemIndex)
            end)
        end
    end

    if (canvasWidth and canvasWidth > 0 and pages:GetWide() ~= canvasWidth) then
        pages:SetWide(canvasWidth)
    end

    -- Wrapper: the only panel pinned to the scroll.
    -- Its height grows/shrinks; internal controls never see the resize.
    local wrapper = DCustomUtils(pages)
    wrapper:PinMargin(TOP, nil, nil, 4, SETUP_ROW_BOTTOM_MARGIN)
    wrapper:SetTall(initialPanelHeight)

    -- Row panel: its height grows with the wrapped description. All controls live here.
    local variablePanel = DCustomUtils(wrapper)
    variablePanel:Pin(TOP)
    variablePanel:SetTall(initialPanelHeight)
    variablePanel.hasError = false
    variablePanel:ApplyEvent(nil, function(sl, w, h)
        if sl.hasError then
            DUtils:DrawRoundedTopBox(0, 0, w, h, DBase:Theme('secondary', 150))
        else
            DUtils:DrawRoundedBox(0, 0, w, h, DBase:Theme('secondary', 150))
        end
        sl:ApplyAlpha(false, 0, 0.5, false, sl.undercolor, 255, 0.5)
        DUtils:DrawRoundedBox(0, 0, w, h, _Color(46, 62, 82, sl.alpha))

        if textLayoutCache.ready then
            DUtils:DrawNonParsedText(textLayoutCache.title, textLayoutCache.titleFont, 10, textLayoutCache.titleY, DBase:Theme('decor'), TEXT_ALIGN_LEFT)
            DUtils:DrawParseText(textLayoutCache.description, textLayoutCache.descriptionFont, 10, textLayoutCache.descriptionY, DBase:Theme('text', 180), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, textLayoutCache.maxWidth, TEXT_ALIGN_LEFT)
        end
    end)

    -- Add help text tooltip functionality if HelpText is provided
    if val.HelpText then
        local x = DUtils:TextSize(val.Name, self.defaultFont).w
        local HelpPanel = DCustomUtils(variablePanel)
        HelpPanel:SetPos(x + 14, 6)
        HelpPanel:SetSize(14, 14)
        HelpPanel:ApplyTooltip(val.HelpText, nil, nil, TOP)
        HelpPanel:ApplyEvent(nil, function(sl, w, h)
            DUtils:DrawIcon(0, 0, w, h, DMaterials['Help'] or DMaterials['Info'], DBase:Theme('mat', 100))
        end)
    end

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
        _SimpleText((sl._errorText or sl._lastError), 'danlib_font_14', 10, h * 0.5, DBase:GetColor('Red'), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end)

    variablePanel._ep = errorPanel
    variablePanel._wrapper = wrapper
    variablePanel._DanLibSetupItem = virtualItem

    if virtualItem then
        virtualItem.variablePanel = variablePanel
        sl.variablePanels[val.Key] = variablePanel
    end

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

        local item = self._DanLibSetupItem
        if item then
            local hadError = item.validationError ~= nil
            local hasError = msg ~= nil
            local previousRowHeight = item.rowHeight or (hadError and 80 or 58)
            item.rowHeight = self:GetTall() + ep:GetTall() + SETUP_ROW_BOTTOM_MARGIN
            item.validationError = msg
            if ((hadError ~= hasError or previousRowHeight ~= item.rowHeight) and item.index and _IsValid(item.scrollPanel)) then
                item.scrollPanel:InvalidateVirtualItem(item.index)
            end
        end
    end

    -- Adding functionality depending on the type of variable
    self:AddVariableFunctionality(variablePanel, customElement, val, moduleKey, module, sl)
    variablePanel:UpdateControlVerticalMargins()

    local function getTextWidth()
        local panelWidth = variablePanel:GetWide()
        if (panelWidth <= 0) then
            return nil
        end

        local controlLeft = panelWidth
        for _, controlInfo in _ipairs(variablePanel._setupControls or { }) do
            local control = controlInfo.panel
            if _IsValid(control) then
                local controlX = control:GetX()
                if (controlX > 0) then
                    controlLeft = _min(controlLeft, controlX)
                end
            end
        end

        return _max(1, controlLeft - 18)
    end

    local function applyTextLayout(maxTextWidth, cachedLayout)
        if (not maxTextWidth) then
            return false
        end

        local titleFont = self.defaultFont
        local descriptionFont = self.defaultFont16
        local titleSource = val.Name
        local descriptionSource = val.Description
        if (textLayoutCache.ready and textLayoutCache.maxWidth == maxTextWidth and textLayoutCache.titleFont == titleFont and textLayoutCache.descriptionFont == descriptionFont and textLayoutCache.titleSource == titleSource and textLayoutCache.descriptionSource == descriptionSource) then
            return true
        end

        textLayoutCache.maxWidth = maxTextWidth
        textLayoutCache.titleFont = titleFont
        textLayoutCache.descriptionFont = descriptionFont
        textLayoutCache.titleSource = titleSource
        textLayoutCache.descriptionSource = descriptionSource
        textLayoutCache.description = descriptionSource or ''

        local panelHeight
        if (cachedLayout and cachedLayout.maxTextWidth == maxTextWidth) then
            textLayoutCache.title = cachedLayout.title
            textLayoutCache.titleY = cachedLayout.titleY
            textLayoutCache.descriptionY = cachedLayout.descriptionY
            panelHeight = cachedLayout.panelHeight
        else
            textLayoutCache.title = _truncateSetupText(DUtils:CleanMarkupText(titleSource), titleFont, maxTextWidth)
            local descriptionMarkup = DUtils:CreateMarkup(textLayoutCache.description, descriptionFont, DBase:Theme('text', 180), maxTextWidth)
            local titleHeight = DUtils:TextSize(textLayoutCache.title, titleFont).h
            local titleLineHeight = DUtils:TextSize('Ag', titleFont).h
            local descriptionLineHeight = DUtils:TextSize('Mg', descriptionFont).h
            local _, descriptionTextHeight = descriptionMarkup:Size()
            textLayoutCache.titleY = headerH / 2 - 2 - (titleHeight + titleLineHeight) / 2
            textLayoutCache.descriptionY = textLayoutCache.titleY + titleHeight + 2
            local extraDescriptionHeight = _max(0, descriptionTextHeight - descriptionLineHeight)
            panelHeight = _max(headerH, _ceil(headerH + extraDescriptionHeight))
        end

        local rowLayoutCache = setupPage._setupRowHeightCache[val.Key] or { }
        rowLayoutCache.maxTextWidth = maxTextWidth
        rowLayoutCache.panelHeight = panelHeight
        rowLayoutCache.canvasWidth = virtualItem and _IsValid(virtualItem.scrollPanel) and virtualItem.scrollPanel:InnerWidth() or nil
        rowLayoutCache.titleSource = titleSource
        rowLayoutCache.descriptionSource = descriptionSource
        rowLayoutCache.titleFont = titleFont
        rowLayoutCache.descriptionFont = descriptionFont
        rowLayoutCache.title = textLayoutCache.title
        rowLayoutCache.titleY = textLayoutCache.titleY
        rowLayoutCache.descriptionY = textLayoutCache.descriptionY
        setupPage._setupRowHeightCache[val.Key] = rowLayoutCache

        if (variablePanel:GetTall() ~= panelHeight) then
            variablePanel:SetTall(panelHeight)
            variablePanel:UpdateControlVerticalMargins()
        end

        local errorHeight = _IsValid(variablePanel._ep) and variablePanel._ep:GetTall() or 0
        if _IsValid(variablePanel._wrapper) then
            variablePanel._wrapper:SetTall(panelHeight + errorHeight)
        end
        updateVirtualRowHeight(panelHeight + errorHeight + SETUP_ROW_BOTTOM_MARGIN)
        textLayoutCache.ready = true
        return true
    end

    local function forceSetupRowLayout()
        if _IsValid(pages) then
            pages:InvalidateLayout(true)
        end
        if _IsValid(wrapper) then
            wrapper:InvalidateLayout(true)
        end
        if _IsValid(variablePanel) then
            variablePanel:InvalidateLayout(true)
        end
    end

    local layoutPending = false
    local function scheduleTextLayout()
        if layoutPending then
            return
        end

        layoutPending = true
        DTimer:Simple(0, function()
            if (not _IsValid(variablePanel)) then
                layoutPending = false
                return
            end

            forceSetupRowLayout()
            applyTextLayout(getTextWidth())
            variablePanel._lastSetupLayoutWidth = variablePanel:GetWide()
            layoutPending = false
        end)
    end

    local initialLayoutInProgress = true
    variablePanel:ApplyEvent('OnSizeChanged', function(panel, panelWidth)
        if initialLayoutInProgress then
            panel._lastSetupLayoutWidth = panelWidth
            return
        end

        if (panel._lastSetupLayoutWidth == panelWidth) then
            return
        end

        panel._lastSetupLayoutWidth = panelWidth
        scheduleTextLayout()
    end)

    forceSetupRowLayout()
    variablePanel._lastSetupLayoutWidth = variablePanel:GetWide()
    initialLayoutInProgress = false
    if (cachedRowLayout and cachedRowLayout.maxTextWidth) then
        applyTextLayout(cachedRowLayout.maxTextWidth, cachedRowLayout)
    else
        local measuredTextWidth = getTextWidth()
        if (measuredTextWidth) then
            applyTextLayout(measuredTextWidth)
        end
        scheduleTextLayout()
    end

    if (virtualItem and virtualItem.validationError) then
        variablePanel:ShowValidationError(virtualItem.validationError)
    end
end

--- Adds functionality to a variable panel DBased on its type
-- @param variablePanel (Panel): The variable panel to add functionality to
-- @param customElement (string): The custom element type (if any)
-- @param val (table): The variable configuration
-- @param moduleKey (string): The key for the module
-- @param module (table): The module object
-- @param sl (table): Reference to the current setup object
function SETUP:AddVariableFunctionality(variablePanel, customElement, val, moduleKey, module, sl)
    local wide, margiMoveToRight, margin = 200, 8, (variablePanel:GetTall() - 30) * 0.5 -- indentation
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

    sl.variablePanels[val.Key] = variablePanel

    -- Per-panel refresher: updates only this control to the effective staged/saved value
    variablePanel.RefreshValue = function(sl)
        local control = sl.inputControl
        if not (control and DUI:Valid(control)) then
            return
        end

        local newVal = DBase:GetEffectiveConfigValue(moduleKey, val.Key)
        local savedOnChange = control.OnChange
        local savedOnValueChanged = control.OnValueChanged
        control.OnChange = nil
        control.OnValueChanged = nil
        if control.SetValue then
            control:SetValue(newVal)
        end
        control.OnChange = savedOnChange
        control.OnValueChanged = savedOnValueChanged
    end

    local function validateValue(newValue)
        if val.Validation then
            local isValid, reason = val.Validation(newValue)
            if (not isValid) then
                variablePanel:ShowValidationError(reason or 'Invalid value')
                return false
            end
        end

        variablePanel:ShowValidationError(nil)
        return true
    end

    -- Frozen options are read-only: hide reset and action controls
    if (not val.Frozen) then
        registerControl(self:CreateResetButton(variablePanel, moduleKey, val.Key, validateValue), 11)
    end

    -- Processing different types of variables
    if (customElement or val.GetOptions) then
        if val.GetOptions then
            local currentValue = module:GetValue(val.Key)
            local choices = { }
            for key, value in _pairs(val.GetOptions()) do
                choices[#choices + 1] = {
                    text = value,
                    value = key,
                    selected = (currentValue == key)
                }
            end

            local comboBox = DBase.CreateUIComboBox(variablePanel, {
                choices = choices,
                value = currentValue,
                text = currentValue,
                dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
                wide = wide,
                onSelect = function(_, index, value, data)
                    if (not validateValue(data)) then
                        return
                    end
                    DBase:SetConfigVariable(moduleKey, val.Key, data)
                end
            })
            variablePanel.inputControl = comboBox
            registerControl(comboBox, margiMoveToRight)
        else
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
        end
    elseif (val.Type == DanLib.Type.Int) then
        local numberOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = wide,
            highlightColor = DBase:Theme('secondary', 50),
            value = DBase:GetEffectiveConfigValue(moduleKey, val.Key),
            enabled = not val.Frozen,
            shadow = { 10, false, 5 }
        }

        if (val.MinValue ~= nil and val.MaxValue ~= nil) then
            numberOptions.min = val.MinValue
            numberOptions.max = val.MaxValue
        end

        if (not val.Frozen) then
            numberOptions.onValueChanged = function(numberWang)
                local newVal = numberWang:GetValue()
                if (not validateValue(newVal)) then
                    return
                end
                DBase:SetConfigVariable(moduleKey, val.Key, newVal)
            end
        end

        local numberWang = DBase.CreateNumberWang(variablePanel, numberOptions)
        variablePanel.inputControl = numberWang
        registerControl(numberWang, margiMoveToRight)

    elseif (val.Type == DanLib.Type.String) then
        local textOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = wide,
            highlightColor = DBase:Theme('secondary', 50),
            value = DBase:GetEffectiveConfigValue(moduleKey, val.Key) or '',
            enabled = not val.Frozen,
            shadow = { 10, false, 5 }
        }

        if (not val.Frozen) then
            textOptions.onChange = function(textEntry)
                local newVal = textEntry:GetValue()
                if (not validateValue(newVal)) then
                    return
                end
                DBase:SetConfigVariable(moduleKey, val.Key, newVal)
            end
        end

        local textEntry = DBase.CreateTextEntry(variablePanel, textOptions)
        variablePanel.inputControl = textEntry
        registerControl(textEntry, margiMoveToRight)

    elseif (val.Type == DanLib.Type.Bool) then
        local checkboxOptions = {
            dock_indent = { RIGHT, nil, margin, margiMoveToRight, margin },
            wide = 32,
            value = DBase:GetEffectiveConfigValue(moduleKey, val.Key),
            disabled = val.Frozen,
            shadow = { 10, false, 3 }
        }

        if (not val.Frozen) then
            checkboxOptions.change = function(_, value)
                if (not validateValue(value)) then
                    return
                end
                DBase:SetConfigVariable(moduleKey, val.Key, value)
            end
        end

        local checkBox = DBase.CreateUICheckbox(variablePanel, checkboxOptions)
        variablePanel.inputControl = checkBox
        registerControl(checkBox, margiMoveToRight)
    end

    -- Checking if there is an action (skipped for frozen options)
    if val.Action and not val.Frozen then
        registerControl(self:CreateActionButton(variablePanel, val), 11)
    end
end

--- Creates an action button for a variable panel
-- @param variablePanel (Panel): The variable panel to add the action button to
-- @param val (table): The variable configuration
function SETUP:CreateActionButton(variablePanel, val)
    return DBase.CreateUIButton(variablePanel, {
        dock_indent = { RIGHT, nil, 10, 15 - 4, 10 },
        wide = 32,
        icon = { DMaterials['Info'] },
        tooltip = { DBase:L('#settings.additional'), nil, nil, TOP },
        click = function()
            if (_type(val.Action) == 'function') then
                val.Action()  -- If it is a function, call it
            elseif (_type(val.Action) == 'string') then
                DCustomUtils(nil, val.Action)  -- Register an item with vgui
            end
        end
    })
end

function SETUP:CreateResetButton(variablePanel, moduleKey, Key, validateValue)
    return DBase.CreateUIButton(variablePanel, {
        dock_indent = { RIGHT, nil, 10, 15 - 4, 10 },
        wide = 32,
        icon = { DMaterials['Reset'] },
        tooltip = { DBase:L('#resetting.changes'), nil, nil, TOP },
        click = function()
            local module = DanLib.ConfigMeta[moduleKey]
            if (validateValue and module and not validateValue(module:GetDefaultValue(Key))) then
                return
            end

            self:GetReset(moduleKey, Key)
            variablePanel:RefreshValue()
        end
    })
end

-- Updates the interface by refreshing all pages
function SETUP:Refresh()
    local searchText = _IsValid(self.searchEntry) and _lower(_tostring(self.searchEntry:GetValue() or '')) or ''
    if (searchText ~= '' and _IsValid(self.tabs)) then
        local selectedIndex = self.tabs:GetSelectedTab()
        local selectedPage = selectedIndex and self.pages[selectedIndex]
        local selectedModuleKey = selectedPage and selectedPage.ID
        local selectedModule = selectedModuleKey and DanLib.ConfigMeta[selectedModuleKey]
        local selectedRows = selectedModule and getSetupSearchRows(selectedModuleKey, selectedModule, searchText)

        if (not selectedRows or #selectedRows == 0) then
            for _, config in _ipairs(self:GetSortedConfig()) do
                local moduleKey = config[2]
                local module = DanLib.ConfigMeta[moduleKey]
                local matchingRows = module and getSetupSearchRows(moduleKey, module, searchText)
                local pageIndex = self.modulesToPages[moduleKey]
                if (pageIndex and matchingRows and #matchingRows > 0) then
                    self.tabs:SelectTab(pageIndex)
                    break
                end
            end
        end
    end

    for _, page in _pairs(self.pages) do
        page:Refresh()
    end
end

--- Adds a page to the setup
-- @param panel Panel: The panel to add as a page
-- @param id (string): The ID of the page
-- @param configMeta (table): The metadata for the configuration
function SETUP:AddPageModule(panel, id, configMeta, moduleKey)
    panel.ID = id

    local key = #self.pages + 1
    self.pages[key] = panel

    local tab = self.tabs
    local c = tab:AddTab(panel, configMeta.Title, DBase:L('#module.right.click.hint'), nil, configMeta.Color)
    c:ApplyEvent('DoRightClick', function()
        DBase:TutorialSequence('DanLib', 'settings', 'open_module_details')
        self:ShowModuleInfoPopup(configMeta)
    end)
    tab.TabID[id] = c
end

-- Updates the latest-version row in the currently open module information popup.
function SETUP:RefreshModuleInfoVersion()
    if (not _IsValid(self.moduleLatestVersionRow) or not self.moduleInfoModule) then
        return
    end

    local module = self.moduleInfoModule
    local latestVersion = moduleVersions and moduleVersions[module.Title]
    local currentVersion = module.Version and _tostring(module.Version) or nil
    local versionText = DBase:L('#modules.no.inf')
    local versionColor = DBase:GetColor('Red')

    if latestVersion then
        latestVersion = _tostring(latestVersion)
        local versionControl = DanLib.VersionControl
        local isUpToDate = currentVersion == latestVersion
        if (currentVersion and versionControl and versionControl.IsUpToDate) then
            isUpToDate = versionControl:IsUpToDate(currentVersion, latestVersion)
        end

        if isUpToDate then
            versionText = DBase:L('#latest.version') .. ' (v' .. (currentVersion or latestVersion) .. ')'
            versionColor = DBase:GetColor('Green')
        else
            versionText = DBase:L('#update.needed') .. ' ' .. DBase:L('#new.version', {
                version = latestVersion
            })
            versionColor = DBase:GetColor('Yellow')
        end
    end

    self.moduleLatestVersionRow.valueText = versionText
    self.moduleLatestVersionRow.valueColor = versionColor
end

--- Opens the metadata popup for a Settings module tab.
-- @param module table The module metadata from DanLib.ConfigMeta.
function SETUP:ShowModuleInfoPopup(module)
    if (not module) then
        return
    end

    if DUI:Valid(self.moduleInfoOverlay) then
        self.moduleInfoOverlay:Remove()
    end

    local noInfo = DBase:L('#modules.no.inf')
    local authorID = module.Author and _tostring(module.Author) or ''
    local isSteamID64 = (#authorID == 17 and not authorID:find('%D'))
    local authorName = authorID

    if (isSteamID64 and steamworks and steamworks.GetPlayerName) then
        authorName = steamworks.GetPlayerName(authorID) or authorID
    end

    if (authorName == '') then
        authorName = noInfo
    end

    local mouseX = _guiMouseX()
    local mouseY = _guiMouseY()
    local width = DUI:ClampScaleW(self, 320, 320)
    local height = DUI:ClampScaleH(self, 380, 380)

    self.moduleInfoOverlay = DCustomUtils()
    local overlay = self.moduleInfoOverlay
    overlay:SetSize(DanLib.ScrW, DanLib.ScrH)
    overlay:MakePopup()
    overlay:ApplyAttenuation(0.3)
    overlay:ApplyEvent('OnMousePressed', function(sl)
        sl:Remove()
    end)

    local panelX = _max(8, _min(mouseX + 5, DanLib.ScrW - width - 8))
    local panelY = _max(8, _min(mouseY - 5, DanLib.ScrH - height - 8))
    local textColor = DBase:Theme('text', 180)
    local defaultFont = self.defaultFont

    local panel = DCustomUtils(overlay)
    panel:SetPos(panelX, panelY)
    panel:SetSize(width, height)
    panel:ApplyEvent(nil, function(sl, w, h)
        local x, y = sl:LocalToScreen(0, 0)
        DanLib.DrawShadow:Begin()
        DUtils:DrawRoundedBox(x, y, w, h, DBase:Theme('primary_notifi'))
        DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
        sl:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, DBase:Theme('frame'))
    end)

    local main = DCustomUtils(panel)
    main:Pin(TOP)
    main:SetHeight(140)

    local blurBase = DCustomUtils(main)
    blurBase:Pin(TOP)
    blurBase:SetHeight(100)

    if isSteamID64 then
        local avatarBanner = DCustomUtils(blurBase, 'AvatarImage')
        avatarBanner:Pin(TOP, 2)
        avatarBanner:SetTall(200)
        avatarBanner:SetSteamID(authorID, 64)

        local blur = DCustomUtils(avatarBanner)
        blur:Pin()
        blur:ApplyBlur(1, 1)
        blur:ApplyBackground(_Color(0, 0, 0, 200))

        local avatar = DCustomUtils(main)
        avatar:ApplyAvatar(false, 6)
        avatar:SetSteamID(authorID, 124)
        avatar:SetPos((width - 70) / 2, 54)
        avatar:SetSize(70, 70)
    end

    local scroll = DBase.CreateUIScroll(panel)
    scroll:PinMargin(nil, 6, nil, 6, 10)
    scroll:ToggleScrollBar()

    local function addInfoRow(label, value, valueColor, rowHeight)
        local row = DBase.CreateUIButton(scroll, {
            background = false,
            hover = false,
            dock_indent = { TOP, nil, nil, nil, 6 },
            tall = rowHeight or 24,
            paint = function(sl, w)
                _DrawText(label, self.defaultFont16, 10, 2, DBase:Theme('title'), _TEXT_ALIGN_LEFT)
                _DrawText(sl.valueText or noInfo, self.defaultFont16, w - 10, 2, sl.valueColor or textColor, _TEXT_ALIGN_RIGHT)
            end,
            click = function(sl)
                if (sl.valueText and sl.valueText ~= '') then
                    DBase:ClipboardText(sl.valueText)
                end
            end
        })
        row.valueText = value or noInfo
        row.valueColor = valueColor or textColor
        return row
    end

    self.moduleInfoModule = module
    addInfoRow(DBase:L('#module.author'), 'By ' .. authorName, textColor)
    addInfoRow(DBase:L('#module.steamid64'), isSteamID64 and authorID or noInfo, textColor)
    addInfoRow(DBase:L('#name'), module.Title or noInfo, module.Color or textColor)
    addInfoRow(DBase:L('version'), module.Version and ('v' .. _tostring(module.Version)) or noInfo, textColor)
    self.moduleLatestVersionRow = addInfoRow(DBase:L('#module.latest.version'), noInfo, DBase:GetColor('Red'))

    local wrappedText = DUtils:TextWrap(module.Description or noInfo, self.defaultFont, scroll:GetWide() * 4)
    local title_y = DUtils:TextSize(wrappedText, self.defaultFont).h
    addInfoRow(DBase:L('description'), wrappedText, DBase:Theme('text', 180), title_y)
    self:RefreshModuleInfoVersion()
end

--- Gets the page index and page name by module key.
-- The function looks for the page index in the modulesToPages table by the passed module key and returns the page name and index.
-- If no index is found, returns nil.
-- @param moduleKey (string): The module key of the module for which you want to get the page index.
-- @return string|nil Page name if index is found, otherwise nil.
-- @return number|nil The page index if the index is found, otherwise nil.
function SETUP:GetModuleAndPageIndex(moduleKey)
    -- Get page index by module key
    local pageIndex = self.modulesToPages[moduleKey]
    local pageName = (pageIndex and self.pages[pageIndex]) and self.pages[pageIndex].ID or nil -- Get the page name if the index is found
    return pageName, pageIndex
end

--- Opens a page by its ID
-- @param id (string): The ID of the page to open
-- @return Panel|nil The opened page or nil if not found
function SETUP:ScrollPageByID(id)
    for k, v in _ipairs(self.pages) do
        if ((v.ID or '') == id) then
            self.tabs:SetActive(k)
            return v
        end
    end
end

--- Go to the page with the change
-- @param index (number): Page index for the transition
-- @param key (string): Change key for selection
function SETUP:GotoOnPage(index, key)
    local page = self:ScrollPageByID(index)
    if (not DUI:Valid(page)) then
        return
    end

    local virtualIndex = page.variableItemIndices and page.variableItemIndices[key]
    if virtualIndex then
        page.scrollPanel:ScrollToItem(virtualIndex, 'center', 0.5, function()
            local boundPanel = page.variablePanels[key]
            if (not DUI:Valid(boundPanel)) then
                return
            end

            boundPanel.undercolor = true
            DTimer:Simple(1, function()
                if DUI:Valid(boundPanel) then
                    boundPanel.undercolor = false
                end
            end)
        end)
        return
    end

    local variablePanel = page.variablePanels[key]
    if (not DUI:Valid(variablePanel)) then
        return
    end

    DTimer:Simple(nil, function() 
        page.scrollPanel:ScrollToChild(variablePanel) 
    end)

    DTimer:Simple(1.2, function()
        if (not DUI:Valid(variablePanel)) then
            return
        end
        variablePanel.undercolor = true

        DTimer:Simple(1, function()
            if (not DUI:Valid(variablePanel)) then
                return
            end
            variablePanel.undercolor = false
        end)
    end)
end

-- Handles saving the configuration changes
function SETUP:HandleSave()
    if (not DanLib.ChangedConfig or DTable:Count(DanLib.ChangedConfig) <= 0) then
        return
    end

    local msg = DanLib.Net:Open('DanLib:RequestSaveConfigChanges')
    msg:UInt(DTable:Count(DanLib.ChangedConfig), 8)

    for k, v in _pairs(DanLib.ChangedConfig) do
        msg:Str(k)
        msg:UInt(DTable:Count(v), 8)

        for key, val in _pairs(v) do
            msg:Str(key)
            local variableType = DBase.GetConfigType(k, key)
            -- Send type on wire so server can safely consume the value
            -- even when it doesn't recognise the variable in its ConfigMeta.
            msg:Str(variableType or '')
            DBase.ProcessTypeValue(variableType, val, true)
        end
    end

    msg:Up()

    -- Apply changes to local CONFIG immediately so UI shows correct values
    -- without waiting for the server's SendConfigUpdate response.
    for moduleKey, moduleData in _pairs(DanLib.ChangedConfig) do
        DanLib.CONFIG[moduleKey] = DanLib.CONFIG[moduleKey] or { }
        for variable, value in _pairs(moduleData) do
            DanLib.CONFIG[moduleKey][variable] = value
        end
    end

    DanLib.ChangedConfig = nil
    DHook:Run('DanLib.ConfigSaved') -- hide save notification immediately
    self:Refresh()
    DBase:TutorialSequence('DanLib', 'settings', 'save_settings')
end

--- Checks for unsaved changes and navigates to the appropriate page.
-- If there are unsaved changes, the function retrieves the first change key and determines which page to jump to.
-- @return nil
function SETUP:CheckForUnsavedChanges()
    -- Checking for unsaved changes
    local hasChanges = DanLib.ChangedConfig and DTable:Count(DanLib.ChangedConfig) > 0
    if hasChanges then
        -- Get the first unsaved setting
        local firstKey, firstChange = _next(DanLib.ChangedConfig)
        local variableKey = _next(firstChange) -- Get the change key
        local pageName, pageIndex = self:GetModuleAndPageIndex(firstKey)

        -- Check if the page index is found
        if pageIndex then
            self:GotoOnPage(pageIndex, variableKey) -- Go to the page with the change
        end
    end
end

-- Updates Save/Cancel button state after a configuration event.
function SETUP:UpdateSaveButtons()
    if (not _IsValid(self.cancelButton) or not _IsValid(self.saveButton)) then
        return
    end

    local hasChanges = DanLib.ChangedConfig and DTable:Count(DanLib.ChangedConfig) > 0
    hasChanges = hasChanges and true or false
    local expectedDisabled = not hasChanges
    if (self._lastHasChanges == hasChanges and self.cancelButton:GetDisabled() == expectedDisabled and self.saveButton:GetDisabled() == expectedDisabled) then
        return
    end

    self._lastHasChanges = hasChanges
    self.cancelButton:SetEnabled(hasChanges)
    self.saveButton:SetEnabled(hasChanges)

    -- Change the cursor depending on the state of the buttons
    if (not hasChanges) then
        self.cancelButton:SetCursor('no') -- Set the cursor to "deny"
        self.saveButton:SetCursor('no') -- Set the cursor to "deny"
    else
        self.cancelButton:SetCursor('hand') -- Set normal cursor
        self.saveButton:SetCursor('hand') -- Set normal cursor
    end
end

local function UpdateSetupSaveButtons()
    for panel in _pairs(activeSetupPanels) do
        if (not _IsValid(panel)) then
            activeSetupPanels[panel] = nil
        else
            panel:UpdateSaveButtons()
        end
    end
end

DNet:On('DanLib.Modules.VersionData', function()
    local ok, data = pcall(util.JSONToTable, DNet:Str())
    if (not ok or _type(data) ~= 'table') then
        return
    end

    moduleVersions = data
    for panel in _pairs(activeSetupPanels) do
        if _IsValid(panel) then
            panel:RefreshModuleInfoVersion()
        else
            activeSetupPanels[panel] = nil
        end
    end
end)

DHook:Add('DanLib.ConfigChanged', 'DanLib.UI.Setup.SaveButtons', UpdateSetupSaveButtons)
DHook:Add('DanLib.ConfigSaved', 'DanLib.UI.Setup.SaveButtons', UpdateSetupSaveButtons)

SETUP:Register('DanLib.UI.Setup')
