/***
 *   @addon         DanLib
 *   @component     UI SearchSelect
 *   @license       MIT License
 *   @version       1.0.0
 *   @description   Searchable single- or multiple-choice selector.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DTimer = DanLib.Timer
local DCustomUtils = DanLib.CustomUtils.Create
local PANEL = DanLib.UiPanel()

local _IsValid = IsValid
local _istable = istable
local _ipairs = ipairs
local _unpack = unpack
local _isfunction = isfunction
local _isnumber = isnumber
local _isstring = isstring
local _tostring = tostring
local _stringFind = string.find
local _stringLower = string.lower
local _utf8len = utf8.len
local _format = string.format

local function _normalizeChoice(choice, index)
    local label
    local value
    local icon

    if _istable(choice) then
        label = choice.label or choice.text or choice[1]
        value = choice.value
        icon = choice.icon
    else
        label = choice
        value = choice
    end

    if (label == nil) then
        label = value
    end

    label = _tostring(label or '')
    if (value == nil) then
        value = label
    end

    return {
        index = index,
        label = label,
        searchLabel = _stringLower(label),
        value = value,
        icon = icon
    }
end

function PANEL:Init()
    self:SetTall(36)

    self.Multiple = false
    self.Choices = { }
    self.SelectedIndex = nil
    self.SelectedIndexes = { }
    self.SearchQuery = ''
    self.SearchActive = false
    self.SearchSelectEnabled = true
    self.SuppressInputChange = false
    self.LastInputValue = ''
    self.InputFocused = false
    self.OpenMenuScheduled = false
    self.MenuRefreshScheduled = false
    self.MenuRefreshToken = 0
    self.SearchPlaceholder = 'Search...'
    self.MenuMaxHeight = DUtils:ScaleTall(300)

    self.Input = DBase.CreateTextEntry(self)
    self.Input:Pin()
    self.Input:SetUpdateOnType(true)
    self.Input:SetPlaceholderText(self.SearchPlaceholder)
    if _IsValid(self.Input.textEntry) then
        self.Input.textEntry:ApplyEvent('OnMousePressed', function(_, mouseCode)
            if (mouseCode == MOUSE_LEFT and self.Multiple) then
                self:ScheduleOpenMenu()
            end
        end)
    end

    self.Input.OnChange = function()
        local inputValue = self.Input:GetValue() or ''
        if (not self.SearchSelectEnabled or self.SuppressInputChange or inputValue == self.LastInputValue) then
            return
        end

        self.LastInputValue = inputValue
        self.SelectedIndex = nil
        self.SearchQuery = inputValue
        self.SearchActive = inputValue ~= ''
        self:ScheduleMenuRefresh()
    end

    self.Input.OnLoseFocus = function()
        if (not _IsValid(self)) then
            return
        end

        self.InputFocused = false
        self:ScheduleFinishSearch()
    end

    self.Input.OnGetFocus = function()
        if (not self.SearchSelectEnabled) then
            self.InputFocused = false
            if _IsValid(self.Input.textEntry) then
                self.Input.textEntry:KillFocus()
            end
            self:UpdatePlaceholder()
            return
        end

        self.InputFocused = true
        self:UpdatePlaceholder()

        if self.Multiple then
            self:ScheduleOpenMenu()
        end
    end

    self.Input.OnEnter = function()
        if (self.Multiple or self.SearchQuery == '') then
            return
        end

        local matches = self:GetFilteredChoices()
        if matches[1] then
            self:ChooseChoice(matches[1].index)
        end
    end
end

function PANEL:ScheduleOpenMenu()
    if self.OpenMenuScheduled then
        return self
    end

    self.OpenMenuScheduled = true
    DTimer:Simple(nil, function()
        if (not _IsValid(self)) then
            return
        end

        self.OpenMenuScheduled = false
        if (not _IsValid(self.Input) or not self.SearchSelectEnabled or not self.Multiple or self:IsMenuOpen()) then
            return
        end

        if self.Input:IsEditing() then
            self:RefreshMenu()
        end
    end)

    return self
end

function PANEL:ScheduleMenuRefresh()
    if self.MenuRefreshScheduled then
        return self
    end

    self.MenuRefreshScheduled = true
    self.MenuRefreshToken = self.MenuRefreshToken + 1
    local token = self.MenuRefreshToken

    DTimer:Simple(nil, function()
        if (not _IsValid(self) or self.MenuRefreshToken ~= token) then
            return
        end

        self.MenuRefreshScheduled = false
        if (not self.SearchSelectEnabled or not _IsValid(self.Input)) then
            return
        end

        self:OpenMenu(true)
    end)

    return self
end

function PANEL:SetInputText(text)
    if (not _IsValid(self.Input)) then
        return self
    end

    self.SuppressInputChange = true
    text = text or ''
    self.LastInputValue = text
    local textEntry = self.Input.textEntry
    if _IsValid(textEntry) then
        -- DTextEntry:SetValue ignores changes while it owns keyboard focus.
        -- SetText updates the displayed value without that focus check.
        textEntry:SetText(text)
        textEntry:SetCaretPos(_utf8len(text) or #text)
    else
        self.Input:SetValue(text)
    end
    self.SuppressInputChange = false
    return self
end

function PANEL:SetPlaceholderText(text)
    if (_isstring(text) and text ~= '') then
        self.SearchPlaceholder = text
        self:UpdatePlaceholder()
    end

    return self
end

function PANEL:SetMenuMaxHeight(height)
    if (_isnumber(height) and height > 0) then
        self.MenuMaxHeight = height
        if self:IsMenuOpen() then
            self:RefreshMenu()
        end
    end

    return self
end

function PANEL:SetFont(font)
    if (_isstring(font) and font ~= '' and _IsValid(self.Input)) then
        self.Input:SetFont(font)
    end

    return self
end

function PANEL:SetChoices(choices)
    local selectedValues = self:GetValue()
    local previousQuery = self.SearchQuery
    local wasSearching = self.SearchActive
    local menuWasOpen = self:IsMenuOpen()
    local cleanChoices = { }

    if _istable(choices) then
        for _, choice in _ipairs(choices) do
            cleanChoices[#cleanChoices + 1] = _normalizeChoice(choice, #cleanChoices + 1)
        end
    end

    self.Choices = cleanChoices
    self:ApplyValue(selectedValues)

    if wasSearching then
        self.SearchActive = true
        self.SearchQuery = previousQuery or ''
        self:SetInputText(self.SearchQuery)
    end

    if (menuWasOpen or wasSearching) then
        self:RefreshMenu()
    end

    return self
end

function PANEL:AddChoice(label, value, icon)
    local choices = { }

    for _, choice in _ipairs(self.Choices) do
        choices[#choices + 1] = {
            label = choice.label,
            value = choice.value,
            icon = choice.icon
        }
    end

    if _istable(label) then
        choices[#choices + 1] = label
    else
        choices[#choices + 1] = {
            label = label,
            value = value,
            icon = icon
        }
    end

    self:SetChoices(choices)
    return #self.Choices
end

function PANEL:Clear()
    return self:SetChoices({ })
end

function PANEL:GetChoices()
    return self.Choices
end

function PANEL:GetSelectedItems()
    local selected = { }

    for index, choice in _ipairs(self.Choices) do
        if (self.Multiple and self.SelectedIndexes[index]) then
            selected[#selected + 1] = choice
        elseif (not self.Multiple and index == self.SelectedIndex) then
            selected[#selected + 1] = choice
        end
    end

    return selected
end

function PANEL:GetValue()
    if self.Multiple then
        local values = { }
        for index, choice in _ipairs(self.Choices) do
            if self.SelectedIndexes[index] then
                values[#values + 1] = choice.value
            end
        end
        return values
    end

    local choice = self.SelectedIndex and self.Choices[self.SelectedIndex]
    if choice then
        return choice.value
    end
    return nil
end

function PANEL:ApplyValue(value)
    self.SelectedIndex = nil
    self.SelectedIndexes = { }
    self.SearchActive = false

    if (self.Multiple) then
        local requested = { }
        if _istable(value) then
            for _, selectedValue in _ipairs(value) do
                if (selectedValue ~= nil) then
                    requested[selectedValue] = true
                end
            end
        elseif (value ~= nil) then
            requested[value] = true
        end

        for index, choice in _ipairs(self.Choices) do
            if requested[choice.value] then
                self.SelectedIndexes[index] = true
            end
        end

        self.SearchQuery = ''
        self:SetInputText('')
    else
        self.SearchQuery = ''
        local selectedChoice

        if (value ~= nil) then
            for index, choice in _ipairs(self.Choices) do
                if (choice.value == value) then
                    self.SelectedIndex = index
                    selectedChoice = choice
                    break
                end
            end
        end

        self:SetInputText(selectedChoice and selectedChoice.label or '')
    end

    self:UpdatePlaceholder()
    return self
end

function PANEL:SetValue(value, quiet)
    self:ApplyValue(value)

    if (not quiet) then
        self:NotifyValueChanged()
    end

    if self:IsMenuOpen() then
        self:RefreshMenu()
    end

    return self
end

function PANEL:GetFilteredChoices()
    local filtered = { }
    local query = _stringLower(self.SearchQuery or '')

    for _, choice in _ipairs(self.Choices) do
        if (query == '' or _stringFind(choice.searchLabel, query, 1, true)) then
            filtered[#filtered + 1] = choice
        end
    end

    return filtered
end

function PANEL:UpdatePlaceholder()
    if (not _IsValid(self.Input)) then
        return self
    end

    local placeholder = self.SearchPlaceholder
    if self.Multiple then
        local hasFocus = self.SearchSelectEnabled and (self.InputFocused or self.Input:IsEditing())
        if (not hasFocus) then
            local selectedCount = 0
            for index in _ipairs(self.Choices) do
                if self.SelectedIndexes[index] then
                    selectedCount = selectedCount + 1
                end
            end

            if (selectedCount > 0) then
                placeholder = _format('%d selected', selectedCount)
            end
        end
    end

    self.Input:SetPlaceholderText(placeholder)
    return self
end

function PANEL:SetMultiple(enabled)
    local currentValue = self:GetValue()
    if (self.Multiple and enabled ~= true and _istable(currentValue)) then
        currentValue = currentValue[1]
    end

    self.Multiple = enabled == true
    self:ApplyValue(currentValue)

    if self:IsMenuOpen() then
        self:RefreshMenu()
    end

    return self
end

function PANEL:IsMultiple()
    return self.Multiple
end

function PANEL:FinishSearch()
    if (not self.SearchSelectEnabled) then
        return self
    end

    if self:IsMenuOpen() then
        return self
    end

    if (_IsValid(self.Input) and self.Input:IsEditing()) then
        return self
    end

    self.SearchActive = false
    self.SearchQuery = ''

    if self.Multiple then
        self:SetInputText('')
    else
        local choice = self.SelectedIndex and self.Choices[self.SelectedIndex]
        self:SetInputText(choice and choice.label or '')
    end

    self:UpdatePlaceholder()
    return self
end

function PANEL:ScheduleFinishSearch()
    DTimer:Simple(nil, function()
        if _IsValid(self) then
            self:FinishSearch()
        end
    end)
end

function PANEL:IsMenuOpen()
    return _IsValid(self.Menu) and self.Menu:IsVisible()
end

function PANEL:CloseMenu()
    local menu = self.Menu
    self.Menu = nil

    if _IsValid(menu) then
        menu:Remove()
    end

    return self
end

function PANEL:OpenMenu(force)
    if (not self.SearchSelectEnabled) then
        self:CloseMenu()
        return nil
    end

    if (self:IsMenuOpen() and not force) then
        return self.Menu
    end

    local matches = self:GetFilteredChoices()
    if ((self.SearchQuery == '' and not self.Multiple) or #matches == 0) then
        self:CloseMenu()
        return nil
    end

    self:CloseMenu()

    local popupParent = vgui.GetWorldPanel()
    local ancestor = self
    while _IsValid(ancestor) do
        if ancestor:IsModal() then
            popupParent = ancestor
            break
        end
        ancestor = ancestor:GetParent()
    end

    local menu = DBase:UIContextMenu(popupParent)
    self.Menu = menu

    menu.OnRemove = function()
        -- A parent window may remove the SearchSelect before the popup.
        if (not _IsValid(self)) then
            return
        end

        if (self.Menu == menu) then
            self.Menu = nil
        end
        self:ScheduleFinishSearch()
    end

    menu:SetMinimumWidth(self:GetWide())
    menu:SetMaxHeight(self.MenuMaxHeight)

    if (self.Multiple) then
        for _, choice in _ipairs(matches) do
            local choiceIndex = choice.index
            menu:CheckBox(choice.label, nil, self.SelectedIndexes[choiceIndex] == true, function(_, checked)
                if (not _IsValid(self)) then
                    return
                end

                self.SelectedIndexes[choiceIndex] = checked == true and true or nil
                self:UpdatePlaceholder()
                self:NotifyValueChanged()

                DTimer:Simple(nil, function()
                    if (_IsValid(self) and self:IsMenuOpen() and _IsValid(self.Input)) then
                        self.Input:RequestFocus()
                    end
                end)
            end)
        end
    else
        for _, choice in _ipairs(matches) do
            local choiceIndex = choice.index
            menu:Option(choice.label, nil, choice.icon, function()
                self:ChooseChoice(choiceIndex)
            end)
        end
    end

    local x, y = self:LocalToScreen(0, self:GetTall())
    menu:Open(x, y + 2, false, self)
    menu:SetKeyboardInputEnabled(false)

    if (_IsValid(self.Input)) then
        self.Input:RequestFocus()

        DTimer:Simple(nil, function()
            if (_IsValid(self) and self.Menu == menu and _IsValid(menu) and menu:IsVisible() and _IsValid(self.Input)) then
                self.Input:RequestFocus()
            end
        end)
    end

    return menu
end

function PANEL:RefreshMenu()
    self.MenuRefreshToken = self.MenuRefreshToken + 1
    self.MenuRefreshScheduled = false
    self:OpenMenu(true)
    return self
end

function PANEL:ChooseChoice(index)
    local choice = self.Choices[index]
    if (not choice) then
        return self
    end

    self.SelectedIndex = index
    self.SearchActive = false
    self.SearchQuery = ''
    self:CloseMenu()
    self:SetInputText(choice.label)
    self:UpdatePlaceholder()
    self:NotifyValueChanged()

    -- Re-apply the text after menu teardown, which can run additional focus
    -- callbacks after the option's click handler.
    DTimer:Simple(nil, function()
        if (not _IsValid(self) or not _IsValid(self.Input) or self.SelectedIndex ~= index) then
            return
        end

        self:SetInputText(choice.label)
        self.Input:RequestFocus()
    end)

    return self
end

function PANEL:NotifyValueChanged()
    if self.OnValueChanged then
        self:OnValueChanged(self:GetValue(), self:GetSelectedItems())
    end
    return self
end

function PANEL:OnValueChanged(value, selectedItems)
    -- Override this method or pass options.onChange.
end

function PANEL:SetEnabled(enabled)
    enabled = enabled == true
    if (self.SearchSelectEnabled == enabled) then
        return self
    end

    self.SearchSelectEnabled = enabled
    local textEntry = _IsValid(self.Input) and self.Input.textEntry
    if (not enabled and _IsValid(textEntry) and textEntry:IsEditing()) then
        textEntry:KillFocus()
    end

    FindMetaTable('Panel').SetEnabled(self, enabled)

    if _IsValid(self.Input) then
        self.Input:SetEnabled(enabled)

        if (_IsValid(textEntry)) then
            textEntry:SetEnabled(enabled)
            textEntry:SetKeyboardInputEnabled(enabled)
            textEntry:SetMouseInputEnabled(enabled)
        end
    end

    if (not enabled) then
        self.MenuRefreshToken = self.MenuRefreshToken + 1
        self.MenuRefreshScheduled = false
        self.InputFocused = false
        self:CloseMenu()
        self:UpdatePlaceholder()
    end

    self:UpdateCursor()
    return self
end

function PANEL:UpdateCursor()
    local enabled = self.SearchSelectEnabled
    local wrapperCursor = enabled and 'arrow' or 'no'
    self:SetCursor(wrapperCursor)

    if _IsValid(self.Input) then
        self.Input:SetCursor(wrapperCursor)

        local textEntry = self.Input.textEntry
        if (_IsValid(textEntry)) then
            textEntry:SetCursor(enabled and 'ibeam' or 'no')
        end
    end

    return self
end

function PANEL:OnRemove()
    self:CloseMenu()
end

PANEL:SetBase('EditablePanel')
PANEL:Register('DanLib.UI.SearchSelect')

--- Creates a searchable single- or multiple-choice selector.
-- @param parent (Panel|nil): Parent VGUI panel.
-- @param options (table): choices, multiple, value(s), placeholder, enabled, position, size and callbacks.
-- @return Panel: DanLib.UI.SearchSelect instance.
function DBase.CreateUISearchSelect(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = _istable(options) and options or { }

    local searchSelect = DCustomUtils(parent, 'DanLib.UI.SearchSelect')
    searchSelect.Multiple = options.multiple == true

    -- Helper to check if key exists in options table
    local function hasKey(key)
        return options[key] ~= nil
    end

    -- Helper function to normalize options (supports both nil and {nil} formats)
    local function normalizeOption(opt)
        return type(opt) == 'table' and opt or { opt }
    end

    if _isstring(options.placeholder) then
        searchSelect:SetPlaceholderText(options.placeholder)
    end

    if _isnumber(options.menuMaxHeight) then
        searchSelect:SetMenuMaxHeight(options.menuMaxHeight)
    end

    if _isstring(options.font) then
        searchSelect:SetFont(options.font)
    end

    searchSelect:SetChoices(options.choices)

    if searchSelect.Multiple then
        searchSelect:SetValue(options.values or { }, true)
    elseif (options.value ~= nil) then
        searchSelect:SetValue(options.value, true)
    end

    if _isfunction(options.onChange) then
        searchSelect.OnValueChanged = options.onChange
    end

    --  Docking / position / size
    if hasKey('dock') then
        local dock = normalizeOption(options.dock)
        if dock[1] then
            searchSelect:Pin(dock[1], dock[2] or 0)
        end
    end

    if hasKey('dock_indent') then
        local di = normalizeOption(options.dock_indent)
        searchSelect:PinMargin(di[1] or FILL, di[2] or 0, di[3] or 0, di[4] or 0, di[5] or 0)
    end

    if hasKey('pos') then
        searchSelect:SetPos(_unpack(options.pos))
    end

    if hasKey('size') then
        searchSelect:SetSize(_unpack(options.size))
    end

    if hasKey('wide') then
        searchSelect:SetWide(options.wide)
    end

    if hasKey('tall') then
        searchSelect:SetTall(options.tall)
    end

    if hasKey('enabled') then
        searchSelect:SetEnabled(options.enabled)
    end

    return searchSelect
end
