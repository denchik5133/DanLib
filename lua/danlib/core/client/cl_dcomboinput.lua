/***
 *   @addon         DanLib
 *   @component     UI ComboInput
 *   @license       MIT License
 *   @version       1.0.0
 *   @description   A ComboBox paired with choice-specific DanLib.UI.Input fields.
 */



local DBase = DanLib.Func
local DCustomUtils = DanLib.CustomUtils.Create

local _IsValid = IsValid
local _type = type
local _pairs = pairs
local _ipairs = ipairs
local _tostring = tostring
local _max = math.max
local _min = math.min
local _isnumber = isnumber
local _isfunction = isfunction
local _unpack = unpack
local _PanelMeta = DanLib.MetaPanel

local PANEL = DanLib.UiPanel()

local function CopyOptions(options)
    local copy = { }
    if (_type(options) == 'table') then
        for key, value in _pairs(options) do
            copy[key] = value
        end
    end

    return copy
end

local function NormalizeChoice(choice, index)
    local definition
    if (_type(choice) == 'table') then
        definition = choice
    else
        definition = {
            text = _tostring(choice),
            value = choice
        }
    end

    local value = definition.value
    local text = definition.text or definition.label or definition[1]
    if (text == nil) then
        text = value
    end

    if (text == nil) then
        text = 'Option ' .. index
    end

    text = _tostring(text)
    if (value == nil) then
        value = text
    end

    return {
        text = text,
        value = value,
        icon = definition.icon,
        description = definition.description,
        input = CopyOptions(definition.input),
        validate = definition.validate,
        onChange = definition.onChange,
        onEnter = definition.onEnter,
        selected = definition.selected == true
    }
end

local function MergeInputOptions(defaults, overrides)
    local options = CopyOptions(defaults)
    if (_type(overrides) == 'table') then
        for key, value in _pairs(overrides) do
            options[key] = value
        end
    end

    -- The composite owns child layout; input definitions only customize the
    -- input control itself.
    options.dock = nil
    options.dock_indent = nil
    options.pos = nil
    options.size = nil
    options.wide = nil
    options.tall = nil

    return options
end

local function FindChoiceIndex(choices, value)
    for index, choice in _ipairs(choices) do
        if (choice.value == value) then
            return index
        end
    end

    if (_isnumber(value) and value % 1 == 0 and value >= 1 and value <= #choices) then
        return value
    end
end

function PANEL:Init()
    self:SetSize(DBase:Scale(420), DBase:Scale(40))
    self.ComboWidth = DBase:Scale(120)
    self.Gap = DBase:Scale(8)
    self.ComboBox = nil
    self.Input = nil
    self.Inputs = { }
    self.InputOptions = { }
    self.Choices = { }
    self.SelectedIndex = nil
    self.SelectedValue = nil
    self.ValidationResult = true
    self.ValidationMessage = nil
    self._suppressCallbacks = false
    self._initializing = false
end

function PANEL:PerformLayout(width, height)
    local comboBox = self.ComboBox
    if (not _IsValid(comboBox)) then
        return
    end

    width = width or self:GetWide()
    height = height or self:GetTall()

    local comboWidth = _min(self.ComboWidth, _max(0, width - self.Gap))
    local inputX = _min(width, comboWidth + self.Gap)
    local inputWidth = _max(0, width - inputX)

    comboBox:SetPos(0, 0)
    comboBox:SetSize(comboWidth, height)

    for _, input in _ipairs(self.Inputs) do
        if _IsValid(input) then
            input:SetPos(inputX, 0)
            input:SetSize(inputWidth, height)
        end
    end
end

function PANEL:SetComboWidth(width)
    if (_isnumber(width) and width >= 0) then
        self.ComboWidth = width
        self:InvalidateLayout()
    end

    return self
end

function PANEL:SetGap(gap)
    if (_isnumber(gap) and gap >= 0) then
        self.Gap = gap
        self:InvalidateLayout()
    end

    return self
end

function PANEL:ValidateChoice(index, value)
    local choice = self.Choices[index]
    local input = self.Inputs[index]
    if (not choice or not _IsValid(input)) then
        return true
    end

    local valid = true
    local message
    if _isfunction(choice.validate) then
        local result
        result, message = choice.validate(value, self, choice.value, choice)
        valid = result ~= false
    end

    local inputOptions = self.InputOptions[index] or choice.input
    input:SetVerification(inputOptions.verification == true or not valid)
    self.ValidationResult = valid
    self.ValidationMessage = message

    return valid, message
end

function PANEL:HandleInputChanged(index, value, notify)
    local choice = self.Choices[index]
    local input = self.Inputs[index]
    if (not choice or input ~= self.Input) then
        return
    end

    local valid, message = self:ValidateChoice(index, value)
    if (not notify or self._suppressCallbacks or self._initializing) then
        return
    end

    local inputCallbacks = self.InputCallbacks[index]
    if (inputCallbacks and _isfunction(inputCallbacks.onChange)) then
        inputCallbacks.onChange(input, value)
    end

    if _isfunction(choice.onChange) then
        choice.onChange(self, value, choice.value, choice)
    end

    if _isfunction(self.OnValueChanged) then
        self:OnValueChanged(value, choice.value, choice)
    end

    if _isfunction(self.OnValidation) then
        self:OnValidation(valid, message, value, choice.value, choice)
    end
end

function PANEL:HandleInputEnter(index, value)
    local choice = self.Choices[index]
    local input = self.Inputs[index]
    if (not choice or input ~= self.Input or self._suppressCallbacks or self._initializing) then
        return
    end

    local inputCallbacks = self.InputCallbacks[index]
    if (inputCallbacks and _isfunction(inputCallbacks.onEnter)) then
        inputCallbacks.onEnter(input, value)
    end

    if _isfunction(choice.onEnter) then
        choice.onEnter(self, value, choice.value, choice)
    end

    if _isfunction(self.OnEnter) then
        self:OnEnter(value, choice.value, choice)
    end
end

function PANEL:ActivateChoice(index)
    local choice = self.Choices[index]
    local input = self.Inputs[index]
    if (not choice or not _IsValid(input)) then
        return self
    end

    local previousIndex = self.SelectedIndex
    local previousInput = self.Input
    if (_IsValid(previousInput) and previousInput ~= input and previousInput:IsEditing()) then
        if _IsValid(previousInput.textEntry) then
            previousInput.textEntry:KillFocus()
        end
    end

    for _, candidate in _ipairs(self.Inputs) do
        if _IsValid(candidate) then
            candidate:SetVisible(candidate == input)
        end
    end

    self.SelectedIndex = index
    self.SelectedValue = choice.value
    self.Input = input
    self:ValidateChoice(index, input:GetValue())
    self:InvalidateLayout()

    if (previousIndex ~= index and not self._suppressCallbacks and not self._initializing) then
        if _isfunction(self.OnValidation) then
            self:OnValidation(self.ValidationResult, self.ValidationMessage, input:GetValue(), choice.value, choice)
        end
        if _isfunction(self.OnChoiceSelected) then
            self:OnChoiceSelected(choice.value, choice, index)
        end
    end

    return self
end

function PANEL:OnComboBoxSelect(index)
    return self:ActivateChoice(index)
end

function PANEL:SetSelectedIndex(index, suppressCallback)
    if (not self.Choices[index] or not _IsValid(self.ComboBox)) then
        return self
    end

    local wasSuppressed = self._suppressCallbacks
    self._suppressCallbacks = suppressCallback == true or wasSuppressed
    self.ComboBox:ChooseOptionID(index)
    self._suppressCallbacks = wasSuppressed

    return self
end

function PANEL:SetSelected(value, suppressCallback)
    local index = FindChoiceIndex(self.Choices, value)
    if index then
        return self:SetSelectedIndex(index, suppressCallback)
    end

    return self
end

function PANEL:GetSelectedIndex()
    return self.SelectedIndex
end

function PANEL:GetSelected()
    local choice = self.Choices[self.SelectedIndex]
    if (not choice) then
        return
    end

    return choice.text, choice.value
end

function PANEL:GetChoice()
    return self.Choices[self.SelectedIndex]
end

function PANEL:GetValue()
    if _IsValid(self.Input) then
        return self.Input:GetValue()
    end

    return ''
end

function PANEL:SetValue(value, suppressCallback)
    local input = self.Input
    local index = self.SelectedIndex
    if (not _IsValid(input) or not index) then
        return self
    end

    local wasSuppressed = self._suppressCallbacks
    self._suppressCallbacks = true
    input:SetValue(value == nil and '' or value)
    local currentValue = input:GetValue()
    self._suppressCallbacks = wasSuppressed

    self:HandleInputChanged(index, currentValue, suppressCallback ~= true)
    return self
end

function PANEL:GetValidation()
    return self.ValidationResult, self.ValidationMessage
end

function PANEL:SetEnabled(enabled)
    enabled = enabled == true
    _PanelMeta.SetEnabled(self, enabled)

    if _IsValid(self.ComboBox) then
        self.ComboBox:SetEnabled(enabled)
    end

    for index, input in _ipairs(self.Inputs) do
        if _IsValid(input) then
            local inputOptions = self.InputOptions[index] or { }
            input:SetEnabled(enabled and inputOptions.enabled ~= false)
        end
    end

    return self
end

PANEL:SetBase('EditablePanel')
PANEL:Register('DanLib.UI.ComboInput')

--- Creates a ComboBox with an Input field specific to each choice.
-- Choice-specific Input values are kept when switching between choices.
-- @param parent (Panel): Parent panel.
-- @param options (table): Choices, input settings, layout and callbacks.
-- @return Panel: DanLib.UI.ComboInput instance.
function DBase.CreateUIComboInput(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = (_type(options) == 'table') and options or { }
    local panel = DCustomUtils(parent, 'DanLib.UI.ComboInput')

    panel._initializing = true
    panel.ComboWidth = (_isnumber(options.comboWidth) and options.comboWidth >= 0) and options.comboWidth or DBase:Scale(120)
    panel.Gap = (_isnumber(options.gap) and options.gap >= 0) and options.gap or DBase:Scale(8)

    local comboOptions = { }
    if (_type(options.combo) == 'table') then
        for _, key in _ipairs({ 'font', 'direction', 'icon', 'sortItems' }) do
            if (options.combo[key] ~= nil) then
                comboOptions[key] = options.combo[key]
            end
        end
    end
    panel.ComboBox = DBase.CreateUIComboBox(panel, comboOptions)
    panel.Inputs = { }
    panel.InputCallbacks = { }
    panel.Choices = { }

    local rawChoices = _type(options.choices) == 'table' and options.choices or { }
    local selectedIndex
    for index, rawChoice in _ipairs(rawChoices) do
        local choice = NormalizeChoice(rawChoice, index)
        panel.Choices[index] = choice
        panel.ComboBox:AddChoice(choice.text, choice.value, false, choice.icon, choice.description)
    end

    if (options.selected ~= nil) then
        selectedIndex = FindChoiceIndex(panel.Choices, options.selected)
    end

    if (selectedIndex == nil) then
        for index, choice in _ipairs(panel.Choices) do
            if choice.selected then
                selectedIndex = index
                break
            end
        end
    end
    selectedIndex = selectedIndex or (#panel.Choices > 0 and 1 or nil)

    for index, choice in _ipairs(panel.Choices) do
        local inputOptions = MergeInputOptions(options.input, choice.input)
        if (index == selectedIndex and options.value ~= nil) then
            inputOptions.value = options.value
        end
        panel.InputOptions[index] = inputOptions

        local input = DBase.CreateTextEntry(panel, inputOptions)
        panel.Inputs[index] = input
        panel.InputCallbacks[index] = {
            onChange = input.OnChange,
            onEnter = input.OnEnter
        }

        local choiceIndex = index
        input.OnChange = function(_, value)
            panel:HandleInputChanged(choiceIndex, value, true)
        end
        input.OnEnter = function(_, value)
            panel:HandleInputEnter(choiceIndex, value)
        end
        input:SetVisible(false)
    end

    panel.ComboBox.OnSelect = function(_, index)
        panel:OnComboBoxSelect(index)
    end

    if _isfunction(options.onSelect) then
        panel.OnChoiceSelected = options.onSelect
    end

    if _isfunction(options.onChange) then
        panel.OnValueChanged = options.onChange
    end

    if _isfunction(options.onEnter) then
        panel.OnEnter = options.onEnter
    end

    if _isfunction(options.onValidation) then
        panel.OnValidation = options.onValidation
    end

    if (_type(options.size) == 'table') then
        panel:SetSize(_unpack(options.size))
    end

    if (_isnumber(options.wide)) then
        panel:SetWide(options.wide)
    end

    if (_isnumber(options.tall)) then
        panel:SetTall(options.tall)
    end

    if (_type(options.pos) == 'table') then
        panel:SetPos(_unpack(options.pos))
    end

    if (_type(options.dock) == 'table') then
        if options.dock[1] then
            panel:Pin(options.dock[1], options.dock[2] or 0)
        end
    elseif (options.dock ~= nil) then
        panel:Pin(options.dock)
    end

    if (_type(options.dock_indent) == 'table') then
        local indent = options.dock_indent
        panel:PinMargin(indent[1] or FILL, indent[2] or 0, indent[3] or 0, indent[4] or 0, indent[5] or 0)
    end

    if (options.enabled ~= nil) then
        panel:SetEnabled(options.enabled)
    end

    if selectedIndex then
        panel:SetSelectedIndex(selectedIndex, true)
    end

    panel._initializing = false
    panel:InvalidateLayout()

    return panel
end
