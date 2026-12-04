/***
 *   @addon         DanLib
 *   @component     Ranks Page
 *   @license       MIT License
 *   @version       2.0.4
 *   @release_date  01/12/2024
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *   
 *   @description   Client-side UI for rank management system with permissions,
 *                  user list, and advanced filtering capabilities
 */



local DBase = DanLib.Func
local ui = DanLib.UI
local DNet = DanLib.Net
local DTimer = DanLib.Timer
local DTable = DanLib.Table
local DUtils = DanLib.Utils
local RANK = DanLib.UiPanel()
local DPlayerUtil = DanLib.PlayerUtil
local DNetworkUtil = DanLib.NetworkUtil
local DMaterial = DanLib.Config.Materials
local DCustomUtils = DanLib.CustomUtils.Create

-- Optimizing frequent calls
local _IsValid = IsValid
local _type = type
local _pairs = pairs
local _ipairs = ipairs
local _Color = Color
local _CurTime = CurTime
local _tableSort = table.sort
local _stringFind = string.find
local _stringLower = string.lower
local _stringTrim = string.Trim
local _stringGsub = string.gsub
local _mathClamp = math.Clamp
local _drawSimpleText = draw.SimpleText
local _osTime = os.time

-- CONSTANTS
local CONSTANTS = {
    BUTTON_SIZE = 30,
    PANEL_HEIGHT = 60,
    CHECKBOX_SIZE = 26,
    ICON_SIZE = 14,
    ANIMATION_DURATION = 0.3,
    SEARCH_DEBOUNCE = 0.3,
    POPUP_WIDTH = 650,
    POPUP_HEIGHT = 400,
    GRID_COLUMNS = 2,
    GRID_H_MARGIN = 12,
    GRID_V_MARGIN = 12,
    USER_ROW_HEIGHT = 68,
}

local DEFAULT_RANK_COLOR = _Color(255, 255, 255)
local USER_NAME_COLOR = _Color(255, 255, 255)
local USER_ONLINE_COLOR = _Color(76, 175, 80)
local USER_OFFLINE_COLOR = _Color(158, 158, 158)

-- CACHING
local rankDataCache = nil
local rankDataCacheTime = 0
local CACHE_DURATION = 1 -- Cache updates every second

-- GLOBAL RANK UPDATES HANDLER
-- Stores all active rank panels
DanLib.ActiveRankPanels = DanLib.ActiveRankPanels or { }

-- ONE global receiver for ALL panels (registered only once)
if (not DanLib._RankDataReceiverRegistered) then
    DanLib._RankDataReceiverRegistered = true
    
    DNet:On('DanLib.SendRankData', function()
        local allRankData = DNet:Tbl()
        
        -- Updating ALL open rank panels
        for panel, _ in _pairs(DanLib.ActiveRankPanels) do
            if (_IsValid(panel) and _IsValid(panel.userScroll)) then
                panel.lastRankData = allRankData
                panel._sortedUserData = nil
                panel._sortedUserRows = nil
                panel:UpdateUserList(panel.userScroll, allRankData)
                panel:SelectSearchResultTab()
            else
                -- Removing dead panels from the registry
                DanLib.ActiveRankPanels[panel] = nil
            end
        end
    end)
end

-- Debounce function for search optimization
local function _CreateDebounce(delay)
    local timer = nil
    return function(callback)
        if timer then
            timer:Stop()
        end
        timer = DTimer:Simple(delay, callback)
    end
end

-- Validation of the rank name
local function _ValidateRankName(name)
    if (not name or name == '') then
        return false, DBase:L('#rank.validation.empty')
    end
    
    name = _stringTrim(name)
    
    if (not name:match('^[%w%s]+$')) then
        return false, DBase:L('#rank.validation.characters')
    end
    
    return true, name
end

-- Generating a rank ID from a name
local function _GenerateRankID(name)
    return 'rank_' .. _stringLower(_stringGsub(name, '%s+', '_'))
end

-- Retrieves cached rank data
function RANK:GetRanksValues()
    local currentTime = _CurTime()
    
    -- We return the cache if it is fresh.
    if rankDataCache and (currentTime - rankDataCacheTime) < CACHE_DURATION then
        return rankDataCache
    end
    
    -- Updating the cache
    rankDataCache = DBase:RetrieveUpdatedVariable('BASE', 'Ranks') or DanLib.ConfigMeta.BASE:GetValue('Ranks')
    rankDataCacheTime = currentTime
    return rankDataCache
end

-- Cache invalidation (to be called after changes)
function RANK:InvalidateCache()
    rankDataCache = nil
    rankDataCacheTime = 0
    self._sortedUserData = nil
    self._sortedUserRows = nil
end

-- Checking access with result caching
function RANK:CheckAccess()
    -- Caching the verification result
    if (self._accessCheckCache == nil) then
        self._accessCheckCache = DBase.HasPermission(LocalPlayer(), 'EditRanks')
    end
    
    if self._accessCheckCache then
        return false
    end
    
    DBase:QueriesPopup(DBase:L('Warning'), DBase:L('#rank.error.access'), nil, nil, nil, nil, true)
    return true
end

-- Checking the possibility of editing the rank
function RANK:CanEditRank(targetRankKey)
    local values = self:GetRanksValues()
    local actorRankKey = LocalPlayer():get_danlib_rank()
    
    -- Validation of input data
    if (not targetRankKey or not actorRankKey) then
        return true
    end
    
    local actorRank = values[actorRankKey]
    local targetRank = values[targetRankKey]
    
    if (not actorRank) then
        DBase:QueriesPopup(DBase:L('Mistake'), DBase:L('#rank.error.actor.missing', { rank = actorRankKey }), nil, nil, nil, nil, true)
        return true
    end
    
    if (not targetRank) then
        DBase:QueriesPopup(DBase:L('Mistake'), DBase:L('#rank.error.target.missing', { rank = targetRankKey }), nil, nil, nil, nil, true)
        return true
    end
    
    if actorRank.Order > targetRank.Order then
        DBase:QueriesPopup(DBase:L('Warning'), DBase:L('#rank.error.edit.forbidden'), nil, nil, nil, nil, true)
        return true
    end
    return false
end

-- Adding a new rank
function RANK:add_new()
    if self:CheckAccess() then
        return
    end

    local values = self:GetRanksValues()
    local maxRanks = DanLib.BaseConfig.RanksMax or 15
    
    if (DTable:Count(values) >= maxRanks) then
        DBase:QueriesPopup(DBase:L('Mistake'), DBase:L('#rank.limit', {
            limit = maxRanks
        }), nil, nil, nil, nil, true)
        return
    end

    DBase:RequestTextPopup(DBase:L('#rank.new.title'), DBase:L('#rank.new'), DBase:L('#rank.new.default'), nil, function(roleName)
        local isValid, result = _ValidateRankName(roleName)
        if (not isValid) then
            DBase:QueriesPopup(DBase:L('Warning'), result, nil, nil, nil, nil, true)
            return
        end
        
        roleName = result
        local roleID = _GenerateRankID(roleName)
        -- Checking the existence of a rank
        if values[roleID] then
            DBase:QueriesPopup(DBase:L('Warning'), DBase:L('#rank.error.id.exists'), nil, nil, nil, nil, true)
            return
        end
        -- Auto-assigning permissions
        local defaultPermissions = { }
        local autoAssignedCount = 0
        
        for permKey, permData in _pairs(DanLib.BaseConfig.Permissions) do
            if (_type(permData) == 'table' and permData.AutoAssignAll == true) then
                defaultPermissions[permKey] = true
                autoAssignedCount = autoAssignedCount + 1
            end
        end

        -- Creating a new rank
        values[roleID] = {
            Name = roleName,
            Order = DTable:Count(values) + 1,
            Color = _Color(255, 255, 255),
            Time = _osTime(),
            Permission = defaultPermissions
        }
        DBase:SetConfigVariable('BASE', 'Ranks', values)
        self:InvalidateCache()
        self:Refresh()
        
        if (autoAssignedCount > 0) then
            DBase:QueriesPopup(DBase:L('#rank.success.title'), DBase:L('#rank.success.created', { rank = roleName, count = autoAssignedCount }), nil, nil, nil, nil, true)
        end
    end)
end

-- Filling in the panel
function RANK:FillPanel()
    local width = ui:ClampScaleW(self, 700, 750)
    local height = ui:ClampScaleH(self, 500, 500)

    self:SetHeader(DBase:L('#rank.title'))
    self:SetPopupWide(width)
    self:SetExtraHeight(height)
    self:SetSettingsFunc(DBase:L('#rank.update'), nil, function()
        if self:CheckAccess() then
            return
        end
        DNet:Open('DanLib.RequestRankData'):Up()
    end)
    self:ApplyEvent('OnClose', function()
        -- Removing the panel from the global registry
        DanLib.ActiveRankPanels[self] = nil
        
        -- Clearing the local cache of the panel
        self._accessCheckCache = nil
        self._sortedRanksCache = nil
        self._lastRefreshTime = nil
        
        -- Resetting the global cache
        self:InvalidateCache()
    end)

    local mainNavPanel = DCustomUtils(self)
    mainNavPanel:Pin(FILL, 16)

    local searchPanel = DCustomUtils(mainNavPanel)
    searchPanel:PinMargin(TOP, nil, nil, nil, 10)
    searchPanel:SetTall(40)
    searchPanel:ApplyBackground(DBase:Theme('secondary_dark'), 6)

    local searchDebounce = _CreateDebounce(CONSTANTS.SEARCH_DEBOUNCE)
    self.searchEntry = DBase.CreateTextEntry(searchPanel, {
        dock_indent = { nil, 10, 6, 8, 6 },
        placeholder = DBase:L('#rank.search'),
        onChange = function(_, value)
            if (not _IsValid(self)) then
                return
            end

            self.searchQuery = _stringLower(value or '')
            searchDebounce(function()
                if (not _IsValid(self)) then
                    return
                end

                self:Refresh()
                if (_IsValid(self.userScroll) and self.lastRankData) then
                    self:UpdateUserList(self.userScroll, self.lastRankData)
                end

                self:SelectSearchResultTab()
            end)
        end
    })

    DBase.CreateUIButton(searchPanel, {
        dock = { RIGHT, 6 },
        background = false,
        hover = { DBase:GetColor('Blue', 40) },
        autoWidth = 18,
        text = { DBase:L('#rank.refresh'), nil, nil, nil, DBase:GetColor('Blue') },
        click = function()
            DNet:Open('DanLib.RequestRankData'):Up()
        end
    })

    self.tabs = mainNavPanel:Add('DanLib.UI.Tabs')
    self.tabs:DockMargin(0, 0, 0, 8)

    local grid = DBase.CreateGridPanel(self.tabs)
    grid:Pin(FILL, 6)
    grid:SetColumns(CONSTANTS.GRID_COLUMNS)
    grid:SetHorizontalMargin(CONSTANTS.GRID_H_MARGIN)
    grid:SetVerticalMargin(CONSTANTS.GRID_V_MARGIN)

    self.grid = grid
    self.tabs:AddTab(grid, DBase:L('#rank.list'))
    self:UsersList()
    self:Refresh()
end

-- Interface update
function RANK:Refresh()
    self.grid:Clear()
    local values = self:GetRanksValues()
    local searchQuery = self.searchQuery or ''

    -- Cached sorting
    if (not self._sortedRanksCache or self._lastRefreshTime ~= rankDataCacheTime) then
        local sorted = { }
        for k, v in _pairs(values) do
            DTable:Add(sorted, { v.Order, k })
        end
        DTable:SortByMember(sorted, 1, false)
        self._sortedRanksCache = sorted
        self._lastRefreshTime = rankDataCacheTime
    end

    local sorted = self._sortedRanksCache
    local resultCount = 0
    for k, v in _ipairs(sorted) do
        local Key = v[2]
        local rankData = values[Key]
        local rankName = rankData and rankData.Name or DBase:L('Undefined')
        local idMatches = _stringFind(_stringLower(Key or ''), searchQuery, 1, true)
        local nameMatches = _stringFind(_stringLower(rankName), searchQuery, 1, true)

        if (searchQuery == '' or idMatches or nameMatches) then
            local rolePanel = DCustomUtils()
            rolePanel:SetTall(CONSTANTS.PANEL_HEIGHT)
            self.grid:AddCell(rolePanel, nil, false)
            self:CreateRankPanel(rolePanel, values, Key, sorted, k)
            resultCount = resultCount + 1
        end
    end

    self.rankResultCount = resultCount
    if (searchQuery == '') then
        self:CreateAddRankButton()
    end
end

-- Selects the other list when the active tab has no matching search results
function RANK:SelectSearchResultTab()
    if (not self.searchQuery or self.searchQuery == '' or not _IsValid(self.tabs)) then
        return
    end

    local selectedIndex = self.tabs:GetSelectedTab()
    local currentHasResults = selectedIndex == 1 and (self.rankResultCount or 0) > 0 or selectedIndex == 2 and (self.userResultCount or 0) > 0

    if (currentHasResults) then
        return
    end

    local otherIndex = selectedIndex == 1 and 2 or 1
    local otherHasResults = otherIndex == 1 and (self.rankResultCount or 0) > 0 or otherIndex == 2 and (self.userResultCount or 0) > 0

    if (otherHasResults) then
        self.tabs:SelectTab(otherIndex)
    end
end

-- Creating a Rank panel
function RANK:CreateRankPanel(rolePanel, values, Key, sorted, k)
    local rankData = values[Key]
    local RankColor = rankData.Color or DBase:Theme('title')
    local name = rankData.Name or DBase:L('Undefined')
    local panelH = CONSTANTS.PANEL_HEIGHT

    -- Order number
    local orderNum = DCustomUtils(rolePanel)
    orderNum:PinMargin(LEFT, nil, nil, 8)
    orderNum:SetWide(26)
    orderNum:ApplyBackground(_Color(35, 46, 62), 6)
    orderNum:ApplyText(rankData.Order, 'danlib_font_18', nil, nil, _Color(255, 255, 255, 50), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    -- Move buttons
    local function createMoveButton(icon, direction)
        local moveButton = DBase.CreateUIButton(orderNum, {
            background = false,
            hover = false,
            tall = panelH / 2 - 8,
            wide = CONSTANTS.ICON_SIZE,
            paint = function(sl, w, h)
                self:DrawMoveButtonEffect(sl, h, icon, direction)
            end,
            click = function(sl)
                self:MoveRank(sl, direction, k, sorted, values, Key)
            end
        })
        return moveButton
    end
    createMoveButton(DMaterial['Up-Arrow'], 'up'):Pin(TOP)
    createMoveButton(DMaterial['Arrow'], 'down'):Dock(BOTTOM)

    -- Main panel
    local Panel = DCustomUtils(rolePanel)
    Panel:Pin()
    Panel:ApplyBackground(DBase:Theme('secondary_dark'), 6)
    local rankAddedText = DBase:L('#rank.added', { time = DBase:FormatHammerTime(rankData.Time) })
    local rankStatusIDText = DBase:L('#rank.status.id', { id = Key })
    Panel:ApplyEvent(nil, function(sl, w, h)
        DUtils:DrawRoundedMask(6, 0, 0, w, h, function()
            DUtils:DrawRect(0, 0, 4, h, RankColor)
        end)

        DUtils:DrawDualText(13, h / 2 - 10, name, 'danlib_font_18', RankColor, rankAddedText, 'danlib_font_16', DBase:Theme('text'), TEXT_ALIGN_LEFT, nil, w - 50)
        _drawSimpleText(rankStatusIDText, 'danlib_font_14', 13, h / 2 + 16, DBase:Theme('text', 100), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end)

    self:CreateRankActionButton(Panel, Key, values, RankColor, name)
end

-- Rendering the move button effect
function RANK:DrawMoveButtonEffect(sl, h, icon, direction)
    local lastClicked = sl.lastClicked or 0
    local elapsed = _CurTime() - lastClicked
    local clickPercent = _mathClamp(elapsed / CONSTANTS.ANIMATION_DURATION, 0, 1)

    if (elapsed < CONSTANTS.ANIMATION_DURATION) then
        local w = sl:GetWide()
        local boxH = h * clickPercent
        DUtils:DrawRoundedMask(6, 0, 0, w, h, function()
            DUtils:DrawRect(0, direction == 'up' and h - boxH or 0, w, boxH, DBase:GetColor('Red', 100))
        end)
    end

    local iconSize = CONSTANTS.ICON_SIZE * clickPercent
    DUtils:DrawIcon(sl:GetWide() / 2 - iconSize / 2, h / 2 - iconSize / 2, iconSize, iconSize, icon, _Color(238, 238, 238, 50))
end

-- Moving the rank
function RANK:MoveRank(sl, direction, k, sorted, values, Key)
    sl.lastClicked = _CurTime()
    if self:CanEditRank(Key) then
        return
    end

    local swapIndex = direction == 'up' and k - 1 or k + 1
    if (swapIndex < 1 or swapIndex > #sorted) then
        return
    end
    
    local swapKey = sorted[swapIndex][2]
    if self:CanEditRank(swapKey) then
        return
    end

    -- Exchange of order
    values[swapKey].Order, values[Key].Order = values[Key].Order, values[swapKey].Order
    
    DBase:SetConfigVariable('BASE', 'Ranks', values)
    self:InvalidateCache()
    self:Refresh()
end

-- Creating action buttons above the rank
function RANK:CreateRankActionButton(Panel, Key, values, RankColor, name)
    local size = CONSTANTS.BUTTON_SIZE
    local topMargin = (CONSTANTS.PANEL_HEIGHT - size) / 2
    local buttons = {
        { Name = DBase:L('#rank.menu.edit.name'), Icon = DMaterial['Edit'], Col = DBase:GetColor('Blue'), Func = function() 
            if self:CanEditRank(Key) then
                return
            end
            self:EditRankName(Key, values, name) 
        end },
        { Name = DBase:L('#rank.menu.permissions'), Icon = 'cPzyO3T', Func = function() 
            if self:CanEditRank(Key) then
                return
            end
            self:editPopup(Key, values) 
        end },
        { Name = DBase:L('#rank.menu.color'), Icon = 'PHLbyno', Func = function() 
            if self:CanEditRank(Key) then
                return
            end
            self:ChangeRankColor(Key, values) 
        end },
        { Name = DBase:L('#delete'), Icon = DMaterial['Delete'], Col = DBase:GetColor('Red'),
          hide = (Key == 'rank_owner'),
          Func = function() 
            if self:CanEditRank(Key) then
                return
            end
            self:DeleteRank(Key, values) 
        end }
    }

    DBase.CreateUIButton(Panel, {
        dock_indent = { RIGHT, nil, topMargin, topMargin, topMargin },
        wide = size,
        icon = { DMaterial['Edit'] },
        tooltip = { DBase:L('#edit'), nil, nil, TOP },
        click = function(sl)
            if self:CheckAccess() then
                return
            end

            local context = DBase:UIContextMenu(self)
            for _, v in _ipairs(buttons) do
                if (not v.hide) then
                    context:Option(v.Name, v.Col, v.Icon, v.Func)
                end
            end

            local mouse_x, mouse_y = gui.MouseX(), gui.MouseY()
            context:Open(mouse_x + 30, mouse_y - 24, sl)
        end
    })
end

-- Editing the rank name
function RANK:EditRankName(Key, values, name)
    DBase:RequestTextPopup(DBase:L('#rank.name.title'), DBase:L('#rank.name'), name, nil, function(newName)
        local isValid, result = _ValidateRankName(newName)
        if (not isValid) then
            DBase:QueriesPopup(DBase:L('Warning'), result, nil, nil, nil, nil, true)
            return
        end
        
        newName = result
        local newID = _GenerateRankID(newName)
        
        if (values[newID] and newID ~= Key) then
            DBase:QueriesPopup(DBase:L('Warning'), DBase:L('#rank.name.exists'), nil, nil, nil, nil, true)
            return
        end

        -- Saving data
        local rankData = values[Key]
        rankData.Name = newName
        rankData.Time = _osTime()
        
        -- If the ID has changed, we will transfer it.
        if (newID ~= Key) then
            values[newID] = rankData
            values[Key] = nil
        end

        DBase:SetConfigVariable('BASE', 'Ranks', values)
        self:InvalidateCache()
        self:Refresh()
    end)
end

-- Removing a rank
function RANK:DeleteRank(Key, values)
    if (DTable:Count(values) <= 1) then
        DBase:QueriesPopup(DBase:L('Warning'), DBase:L('#rank.error.delete.last'), nil, nil, nil, nil, true)
        return
    end
    
    if (Key == 'rank_member') then
        DBase:QueriesPopup(DBase:L('Mistake'), DBase:L('#rank.error.delete.default'), nil, nil, nil, nil, true)
        return
    end

    DBase:QueriesPopup(DBase:L('#deletion'), DBase:L('#deletion.description'), nil, function()
        values[Key] = nil
        DBase:SetConfigVariable('BASE', 'Ranks', values)
        self:InvalidateCache()
        self:Refresh()
    end)
end

-- Changing the color of the rank
function RANK:ChangeRankColor(Key, values)
    local RankColor = values[Key].Color
    DBase:RequestColorChangesPopup(DBase:L('ChooseColor'), RankColor, nil, function(value)
        values[Key].Color = value
        DBase:SetConfigVariable('BASE', 'Ranks', values)
        self:InvalidateCache()
        self:Refresh()
    end)
end

-- Creating a rank addition button
function RANK:CreateAddRankButton()
    local createNew = DBase.CreateUIButton(nil, {
        dock_indent = { RIGHT, nil, 7, 6, 7 },
        tall = 30,
        text = { DBase:L('#rank.menu.add'), nil, nil, nil, DBase:Theme('text', 200) },
        click = function() self:add_new() end
    })
    self.grid:AddCell(createNew, nil, false)
end

-- Permissions Editing window
function RANK:editPopup(Key, values)
    if _IsValid(Container) then
        return
    end

    Container = DBase.CreateUIPopupBasis()
    Container:SetHeader(DBase:L('#permission') .. ' - ' .. Key)
    Container:SetPopupWide(CONSTANTS.POPUP_WIDTH)
    Container:SetExtraHeight(CONSTANTS.POPUP_HEIGHT)
    
    local fieldsBack = DBase.CreateUIScroll(Container)
    fieldsBack:Pin(nil, 6)
    fieldsBack:ToggleScrollBar()
    local playerPermissions = LocalPlayer():get_danlib_rank_permissions()

    -- Sorting permissions
    local sorted = { }
    for k, v in _pairs(DanLib.BaseConfig.Permissions) do
        DTable:Add(sorted, { k, k })
    end
    DTable:SortByMember(sorted, 1, true)

    for k, v in _pairs(sorted) do
        local mKey = v[2]
        local permData = DanLib.BaseConfig.Permissions[mKey]
        local title = _type(permData) == 'table' and (permData.Description or DBase:L('#no.information.available')) or (permData or DBase:L('#no.information.available'))

        local panel = DCustomUtils(fieldsBack)
        panel:PinMargin(TOP, 8, 8, 6)
        panel:ApplyBackground(DBase:Theme('secondary_dark'), 6)
        panel:SetTall(46)
        panel:ApplyEvent(nil, function(sl, w, h)
            DUtils:DrawDualText(8, h / 2 - 2, mKey, 'danlib_font_18', DBase:Theme('decor'), title, 'danlib_font_16', DBase:Theme('text'), TEXT_ALIGN_LEFT, nil, w - CONSTANTS.CHECKBOX_SIZE - 20)
        end)

        local margin = (panel:GetTall() - CONSTANTS.CHECKBOX_SIZE) * 0.5 - 4
        DBase.CreateUICheckbox(panel, {
            dock_indent = { RIGHT, nil, margin, 10, margin },
            wide = CONSTANTS.CHECKBOX_SIZE + 4,
            value = values[Key].Permission[mKey] or false,
            disabled = not playerPermissions[mKey] and not playerPermissions.all_access,
            change = function(_, value)
                values[Key] = values[Key] or { }
                values[Key].Permission = values[Key].Permission or { }
                values[Key].Permission[mKey] = value
                DBase:SetConfigVariable('BASE', 'Ranks', values)
            end
        })
    end
end

-- Creates a reusable panel for one visible player row.
function RANK:CreateUserRow(canvas)
    local row = DCustomUtils(canvas)
    row:SetPaintBackgroundEnabled(false)
    row:SetPaintBorderEnabled(false)

    local card = DCustomUtils(row)
    card:PinMargin(TOP, nil, nil, 4, 8)
    card:ApplyBackground(DBase:Theme('secondary_dark'), 6)
    card:SetTall(CONSTANTS.PANEL_HEIGHT)
    card:ApplyEvent(nil, function(sl, w, h)
        local userData = sl.userData
        if (not userData) then
            return
        end

        local statusColor = sl.isOnline and USER_ONLINE_COLOR or USER_OFFLINE_COLOR
        draw.RoundedBox(8, 8, h / 2 - 4, 8, 8, statusColor)
        DUtils:DrawDualText(24, h / 2 - 10, userData.name, 'danlib_font_18', USER_NAME_COLOR, userData.rankStatus, 'danlib_font_16', userData.rankColor, TEXT_ALIGN_LEFT, nil, w - 100)
        _drawSimpleText(userData.steamIDText, 'danlib_font_14', 24, h / 2 + 14, DBase:Theme('text', 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end)

    row.card = card
    local size = CONSTANTS.BUTTON_SIZE
    local topMargin = (CONSTANTS.PANEL_HEIGHT - size) / 2
    row.actionButton = DBase.CreateUIButton(card, {
        dock_indent = { RIGHT, nil, topMargin, topMargin, topMargin },
        wide = size,
        icon = { DMaterial['Edit'] },
        tooltip = { DBase:L('#rank.edit.user'), nil, nil, TOP },
        click = function()
            local userData = card.userData
            if (not userData or self:CheckAccess()) then
                return
            end

            local ranks = DanLib.ConfigMeta.BASE:GetValue('Ranks') or { }
            local rankData = ranks[userData.rankID]
            local rankName = rankData and rankData.Name or userData.rankName
            local context = DBase:UIContextMenu(self)
            context:Option(DBase:L('#rank.copy.name'), nil, nil, function()
                DBase:ClipboardText(rankName)
            end)
            context:Option(DBase:L('#copy_id'), nil, nil, function()
                DBase:ClipboardText(userData.steamID64)
            end)
            context:Option(DBase:L('#rank.copy.steamid'), nil, nil, function()
                DBase:ClipboardText(userData.steamID)
            end)

            context:Option(DBase:L('#edit.rank'), nil, nil, function()
                local options = { }
                for k, v in _pairs(ranks) do
                    options[k] = v.Name
                end

                DBase:ComboRequestPopup(DBase:L('#rank.list'), DBase:L('#select.assign.rank'), options, rankName, nil, function(value, selectedRankID)
                    if self:CanEditRank(selectedRankID) then
                        return
                    end

                    local pPlayer = DPlayerUtil:GetBySteamID64(userData.steamID64)
                    if _IsValid(pPlayer) then
                        DNet:Open('DanLib.NetSetRank'):Ent(pPlayer):Str(selectedRankID):Up()
                    else
                        DNet:Open('DanLib.NetSetOfflineRank'):Str(userData.steamID64):Str(selectedRankID):Up()
                    end
                end)
            end)

            local pPlayer = DPlayerUtil:GetBySteamID64(userData.steamID64)
            if (not _IsValid(pPlayer)) then
                context:Option(DBase:L('#rank.delete.player.data'), DBase:GetColor('Red'), DMaterial['Delete'], function()
                    DBase:QueriesPopup(DBase:L('#deletion'), DBase:L('#rank.confirm.delete.player', { player = userData.name }), nil, function()
                        DNet:Open('DanLib.NetDeleteOfflinePlayer'):Str(userData.steamID64):Up()
                    end)
                end)
            end

            context:Open()
        end
    })
    row.actionButton:SetVisible(false)

    return row
end

-- Binds the current record to a recycled virtual row.
function RANK:BindUserRow(row, userData)
    row.userData = userData
    row.card.userData = userData

    local pPlayer = DPlayerUtil:GetBySteamID64(userData.steamID64)
    row.card.isOnline = _IsValid(pPlayer)
    row.actionButton:SetVisible(self._canEditRanks)
end

-- User list page and initial data request
function RANK:UsersList()
    local userPanel = DCustomUtils(self.tabs)
    self.tabs:AddTab(userPanel, DBase:L('players'))

    local scroll = DBase.CreateUIScroll(userPanel)
    scroll:Pin()
    scroll:SetVirtualized(true, {
        rowHeight = CONSTANTS.USER_ROW_HEIGHT,
        overscan = 3,
        createRow = function(canvas)
            return self:CreateUserRow(canvas)
        end,
        bindRow = function(row, userData)
            self:BindUserRow(row, userData)
        end,
        unbindRow = function(row)
            row.userData = nil
            if _IsValid(row.card) then
                row.card.userData = nil
                row.card.isOnline = false
            end
        end
    })

    self.userList = { }
    self._sortedUserData = nil
    self._sortedUserRows = nil
    self.userScroll = scroll
    self.lastRankData = { }

    -- Registering the panel in the global registry
    DanLib.ActiveRankPanels[self] = true
    -- Initial request
    DNet:Open('DanLib.RequestRankData'):Up()
end

-- Updating the user list
function RANK:UpdateUserList(scroll, allRankData)
    if (not _IsValid(scroll)) then
        return
    end

    allRankData = allRankData or { }
    local sortedUserRows = self._sortedUserRows
    if (not sortedUserRows or self._sortedUserData ~= allRankData) then
        sortedUserRows = { }
        local ranks = DanLib.ConfigMeta.BASE:GetValue('Ranks') or { }
        local undefinedName = DBase:L('Undefined')
        local fallbackRankName = DBase:L('#rank.member.fallback')

        for steamID64, data in _pairs(allRankData) do
            local name = steamworks.GetPlayerName(steamID64) or undefinedName
            local steamID = DNetworkUtil:SteamIDFrom64(steamID64) or ''
            local rankID = data.Rank or 'rank_member'
            local rankData = ranks[rankID]
            local rankName = rankData and rankData.Name or fallbackRankName
            local displayName = (name and name ~= '') and name or 'BOT'

            sortedUserRows[#sortedUserRows + 1] = {
                steamID64 = steamID64,
                steamID = steamID,
                steamIDText = 'SteamID: ' .. steamID,
                time = data.Time or 0,
                rankID = rankID,
                rankName = rankName,
                rankColor = rankData and rankData.Color or DEFAULT_RANK_COLOR,
                rankStatus = DBase:L('#rank.status.rank', { rank = rankName }),
                name = displayName,
                searchName = _stringLower(name or ''),
                searchSteamID = _stringLower(steamID),
                searchSteamID64 = _stringLower(steamID64),
                searchRankName = _stringLower(rankName),
                searchRankID = _stringLower(rankID)
            }
        end

        DTable:Sort(sortedUserRows, function(a, b)
            return a.time > b.time
        end)

        self._sortedUserData = allRankData
        self._sortedUserRows = sortedUserRows
    end

    local searchQuery = self.searchQuery or ''
    local visibleRows = sortedUserRows
    if (searchQuery ~= '') then
        visibleRows = { }
        for i = 1, #sortedUserRows do
            local userData = sortedUserRows[i]
            if (_stringFind(userData.searchName, searchQuery, 1, true) or _stringFind(userData.searchSteamID, searchQuery, 1, true) or _stringFind(userData.searchSteamID64, searchQuery, 1, true) or _stringFind(userData.searchRankName, searchQuery, 1, true) or _stringFind(userData.searchRankID, searchQuery, 1, true)) then
                visibleRows[#visibleRows + 1] = userData
            end
        end
    end

    self._canEditRanks = DBase.HasPermission(LocalPlayer(), 'EditRanks')
    self.userList = visibleRows
    self.userResultCount = #visibleRows
    scroll:SetVirtualItems(visibleRows)
end

RANK:SetBase('DanLib.UI.PopupBasis')
RANK:Register('DanLib.UI.Ranks')
