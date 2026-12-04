/***
 *   @addon         DanLib
 *   @component     UI ComboBox
 *   @license       MIT License
 *   @version       1.4.1
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Customizable ComboBox (dropdown) component for DanLib UI framework.
 *                  Provides a dropdown selection menu with support for icons, custom fonts,
 *                  optional item descriptions, sorting, and smooth animations. Only one menu
 *                  can be open at a time.
 *
 *   @features
 *                  - Single active menu enforcement (closes other ComboBoxes)
 *                  - Customizable text direction and alignment
 *                  - Optional icons and descriptions for options
 *                  - Smooth rotation animation for dropdown indicator
 *                  - Sortable options
 *                  - Custom font support
 *
 *   @usage
 *                  local combo = DBase.CreateUIComboBox(parent)
 *                  combo:AddChoice('Option 1', 1, true, nil, 'Optional description')
 *                  combo:SetDirection(true)
 *                  combo:SetFont('danlib_font_18')
 *
 *                  local combo = DBase.CreateUIComboBox(parent, {
 *                      choices = { { text = 'Option 1', value = 1, description = 'Details' } },
 *                      value = 1,
 *                      font = 'danlib_font_18'
 *                  })
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DCustomUtils = DanLib.CustomUtils.Create

-- Cache frequently used functions.
local _IsValid = IsValid
local _ipairs = ipairs
local _Lerp = Lerp
local _sort = table.sort
local _tableRemove = table.remove
local _stringSub = string.sub
local _tostring = tostring
local _type = type
local _isnumber = isnumber
local _unpack = unpack
local _FrameTime = FrameTime
local _SimpleText = draw.SimpleText
local _PanelMeta = DanLib.MetaPanel
local _Color = Color
local _floor = math.floor

local DISABLED_PANEL_ALPHA = 105
local DISABLED_ICON_ALPHA = 65
local DISABLED_TEXT_ALPHA = 55
local ACTIVE_ALPHA = 155

local TEXT_ALIGN_LEFT = TEXT_ALIGN_LEFT
local TEXT_ALIGN_CENTER = TEXT_ALIGN_CENTER

-- Global tracker for currently open ComboBox (ensures only one menu is open at a time).
local ActiveComboBox = nil

local COMBOBOX = DanLib.UiPanel()
COMBOBOX:Accessor('SortItems', COMBOBOX.Boolean, {
    default = true
})

local function CreateChooseOptionCallback(comboBox, value, index)
    return function()
        if (comboBox._danlibEnabled == false or not comboBox:IsEnabled()) then
            return
        end

        comboBox:ChooseOption(value, index)
    end
end

local function IsComboBoxEnabled(comboBox)
    return comboBox._danlibEnabled ~= false and comboBox:IsEnabled()
end

local function GetSortLabel(value)
    local label = _tostring(value)
    if (#label > 1 and _stringSub(label, 1, 1) == '#') then
        label = language.GetPhrase(_stringSub(label, 2))
    end

    return label
end

local function BlendOutlineColors(background, foreground)
    local backgroundAlpha = background.a / 255
    local foregroundAlpha = foreground.a / 255
    local outputAlpha = foregroundAlpha + backgroundAlpha * (1 - foregroundAlpha)
    if (outputAlpha <= 0) then
        return _Color(0, 0, 0, 0)
    end

    local backgroundWeight = backgroundAlpha * (1 - foregroundAlpha) / outputAlpha
    local foregroundWeight = foregroundAlpha / outputAlpha
    return _Color( _floor(background.r * backgroundWeight + foreground.r * foregroundWeight + 0.5), _floor(background.g * backgroundWeight + foreground.g * foregroundWeight + 0.5), _floor(background.b * backgroundWeight + foreground.b * foregroundWeight + 0.5), _floor(outputAlpha * 255 + 0.5))
end

local function GetCachedOutlineColor(panel, background, foreground)
    local cache = panel._outlineColorCache
    if (not cache) then
        cache = { }
        panel._outlineColorCache = cache
    end

    local key = foreground.a
    local entry = cache[key]
    if (entry and entry.backgroundR == background.r and entry.backgroundG == background.g and entry.backgroundB == background.b and entry.backgroundA == background.a and entry.foregroundR == foreground.r and entry.foregroundG == foreground.g and entry.foregroundB == foreground.b) then
        return entry.color
    end

    local color = BlendOutlineColors(background, foreground)
    cache[key] = {
        backgroundR = background.r,
        backgroundG = background.g,
        backgroundB = background.b,
        backgroundA = background.a,
        foregroundR = foreground.r,
        foregroundG = foreground.g,
        foregroundB = foreground.b,
        color = color
    }

    return color
end

local function RemoveParallelEntry(entries, index, count)
    for current = index, count - 1 do
        entries[current] = entries[current + 1]
    end

    entries[count] = nil
end

-- Initializes the ComboBox with default settings.
function COMBOBOX:Init()
    self._danlibEnabled = true
    self:SetTall(22)
    self:Clear()
    self:SetText('')
    self:SetContentAlignment(4)
    self:SetTextInset(8, 0)
    self:SetIsMenu(true)
    self.iconAngle = 0
end

-- Clears all choices and resets the ComboBox to default state.
function COMBOBOX:Clear()
    self:SetText('')
    self.text = nil
    self.Choices = { }
    self.Data = { }
    self.ChoiceIcons = { }
    self.ChoiceDescriptions = { }
    self.Spacers = { }
    self.CustomRender = nil
    self.selected = nil
    self:CloseMenu()
end

--- Gets the display text for an option by index.
-- @param index (number): The index of the option.
-- @return (string): The display text of the option.
function COMBOBOX:GetOptionText(index)
    return self.Choices[index]
end

--- Gets the associated data for an option by index.
-- @param index (number): The index of the option.
-- @return (any): The data associated with the option.
function COMBOBOX:GetOptionData(index)
    return self.Data[index]
end

--- Gets the optional description associated with an option.
-- @param index (number): The index of the option.
-- @return (string|nil): The option description, or nil when none is set.
function COMBOBOX:GetOptionDescription(index)
    return self.ChoiceDescriptions[index]
end

--- Handles layout updates.
-- @param w (number): Width of the panel.
-- @param h (number): Height of the panel.
function COMBOBOX:PerformLayout(w, h)
    DButton.PerformLayout(self, w, h)
end

--- Selects an option by value and index.
-- @param value (string): The display text of the option.
-- @param index (number): The index of the option.
function COMBOBOX:ChooseOption(value, index)
    self:CloseMenu()
    self.text = value
    self.selected = index
    self:OnSelect(index, value, self.Data[index])
end

--- Selects an option by its index.
-- @param index (number): The index of the option to select.
function COMBOBOX:ChooseOptionID(index)
    local value = self:GetOptionText(index)
    self:ChooseOption(value, index)
end

--- Gets the index of the currently selected option.
-- @return (number): The index of the selected option, or nil if none selected.
function COMBOBOX:GetSelectedID()
    return self.selected
end

--- Gets the text and data of the currently selected option.
-- @return (string, any): The display text and associated data, or nil if none selected.
function COMBOBOX:GetSelected()
    local selected = self.selected
    if (not selected) then
        return
    end

    return self.Choices[selected], self.Data[selected]
end

--- Called when an option is selected. Override this for custom behavior.
-- @param index (number): The index of the selected option.
-- @param value (string): The display text of the selected option.
-- @param data (any): The data associated with the selected option.
function COMBOBOX:OnSelect(index, value, data)
    -- For override
end

--- Called when the dropdown menu is opened. Override this for custom behavior.
-- @param menu (Panel): The menu panel that was opened.
function COMBOBOX:OnMenuOpened(menu)
    -- For override
end

--- Adds a visual spacer after the last added choice.
function COMBOBOX:AddSpacer()
    self.Spacers[#self.Choices] = true
end

--- Adds a choice to the ComboBox.
-- @param value (string): The display text for the choice.
-- @param data (any): Optional data to associate with the choice.
-- @param select (boolean): Whether to select this choice immediately.
-- @param icon (string): Optional icon material name for the choice.
-- @param description (string): Optional secondary text displayed below the choice.
-- @return (number): The index of the added choice.
function COMBOBOX:AddChoice(value, data, select, icon, description)
    local choices = self.Choices
    local index = #choices + 1
    choices[index] = value

    if (data ~= nil) then
        self.Data[index] = data
    end

    if (icon ~= nil) then
        self.ChoiceIcons[index] = icon
    end

    if (description ~= nil) then
        self.ChoiceDescriptions[index] = description
    end

    if select then
        self:ChooseOption(value, index)
    end

    return index
end

--- Removes a choice from the ComboBox by index.
-- @param index (number): The index of the choice to remove.
-- @return (string, any): The removed choice's text and data.
function COMBOBOX:RemoveChoice(index)
    local choices = self.Choices
    local count = #choices
    if (not _isnumber(index) or index < 1 or index > count or index % 1 ~= 0) then
        return
    end

    local data = self.Data[index]
    local text = _tableRemove(choices, index)
    RemoveParallelEntry(self.Data, index, count)
    RemoveParallelEntry(self.ChoiceIcons, index, count)
    RemoveParallelEntry(self.ChoiceDescriptions, index, count)
    RemoveParallelEntry(self.Spacers, index, count)

    local customRender = self.CustomRender
    if (customRender) then
        RemoveParallelEntry(customRender, index, count)
    end

    local selected = self.selected
    if (selected == index) then
        self.selected = nil
        self.text = nil
        self:SetText('')
    elseif (selected and selected > index) then
        self.selected = selected - 1
    end

    return text, data
end

--- Checks if the dropdown menu is currently open.
-- @return (boolean): True if the menu is open and visible.
function COMBOBOX:IsMenuOpen()
    local menu = self.Menu
    return _IsValid(menu) and menu:IsVisible()
end

function COMBOBOX:AddPlayerChoice(pPlayer, select, description)
    if (not _IsValid(pPlayer)) then
        return
    end

    local index = #self.Choices + 1
    local name = pPlayer:Nick()
    local steamID64 = pPlayer:SteamID64()

    self.Choices[index] = name
    self.Data[index] = pPlayer
    self.ChoiceIcons[index] = 'avatar://' .. steamID64
    if (description ~= nil) then
        self.ChoiceDescriptions[index] = description
    end

    local customRender = self.CustomRender
    if (not customRender) then
        customRender = { }
        self.CustomRender = customRender
    end
    customRender[index] = 'player'

    if select then
        self:ChooseOption(name, index)
    end

    return index
end

--- Opens the dropdown menu with all available choices.
-- @param pControlOpener (Panel): The control that triggered the opening (internal use).
function COMBOBOX:OpenMenu(pControlOpener)
    if (not IsComboBoxEnabled(self)) then
        return
    end

    if (pControlOpener and pControlOpener == self.TextEntry) then
        return
    end

    local choices = self.Choices
    if (#choices == 0) then
        return
    end

    if (_IsValid(ActiveComboBox) and ActiveComboBox ~= self) then
        ActiveComboBox:CloseMenu()
    end

    self:CloseMenu()
    ActiveComboBox = self

    -- Attach to a modal ancestor when one exists so the menu stays above that
    -- frame. Otherwise use the world panel: Open() positions the menu with
    -- screen coordinates, which are invalid relative to the ComboBox itself.
    local parent
    local ancestor = self
    while _IsValid(ancestor) do
        if ancestor:IsModal() then
            parent = ancestor
            break
        end
        ancestor = ancestor:GetParent()
    end

    if (not _IsValid(parent)) then
        parent = vgui.GetWorldPanel()
    end

    local menu = DBase:UIContextMenu(parent)
    self.Menu = menu
    self.iconAngle = 180

    menu.OnRemove = function()
        self.iconAngle = 0
        if (ActiveComboBox == self) then
            ActiveComboBox = nil
        end
    end

    local choiceIcons = self.ChoiceIcons
    local choiceDescriptions = self.ChoiceDescriptions
    if self:GetSortItems() then
        local sorted = { }
        for index, value in _ipairs(choices) do
            sorted[#sorted + 1] = {
                id = index,
                data = value,
                label = GetSortLabel(value)
            }
        end

        _sort(sorted, function(a, b)
            if (a.label == b.label) then
                return a.id < b.id
            end
            return a.label < b.label
        end)

        for _, item in _ipairs(sorted) do
            local index = item.id
            local value = item.data
            menu:Option(value, nil, choiceIcons[index], CreateChooseOptionCallback(self, value, index), choiceDescriptions[index])
        end
    else
        for index, value in _ipairs(choices) do
            menu:Option(value, nil, choiceIcons[index], CreateChooseOptionCallback(self, value, index), choiceDescriptions[index])
        end
    end

    local x, y = self:LocalToScreen(0, self:GetTall())
    menu:SetMinimumWidth(self:GetWide())
    menu:Open(x, y + 2, false, self)
    self:OnMenuOpened(menu)
end

--- Closes the dropdown menu if it's open.
function COMBOBOX:CloseMenu()
    local menu = self.Menu
    if _IsValid(menu) then
        menu:Remove()
    end

    self.Menu = nil
    self.iconAngle = 0

    if (ActiveComboBox == self) then
        ActiveComboBox = nil
    end
end

--- Sets the text alignment direction.
-- @param d (boolean): True for left-aligned text with right icon, false for centered text.
-- @return (Panel): Returns self for method chaining.
function COMBOBOX:SetDirection(d)
    self.Direction = d
    return self
end

--- Sets the font for the ComboBox text.
-- @param font (string): The font name to use.
-- @return (Panel): Returns self for method chaining.
function COMBOBOX:SetFont(font)
    self.setFont = font
    return self
end

--- Sets an optional icon displayed alongside the ComboBox value.
-- @param icon (string|IMaterial): The icon or material to display.
-- @return (Panel): Returns self for method chaining.
function COMBOBOX:SetIcon(icon)
    self.setIcon = icon
    return self
end

--- Sets the displayed value/text of the ComboBox.
-- @param strValue (string): The text to display.
function COMBOBOX:SetValue(strValue)
    self.text = strValue
end

--- Handles click events on the ComboBox.
function COMBOBOX:DoClick()
    if (not IsComboBoxEnabled(self)) then
        return
    end

    if self:IsMenuOpen() then
        return self:CloseMenu()
    end

    self:OpenMenu()
end

--- Enables or disables the ComboBox and updates its cursor and appearance.
-- @param enabled (boolean): Whether the ComboBox should be enabled.
-- @return (Panel): Returns self for method chaining.
function COMBOBOX:SetEnabled(enabled)
    enabled = (enabled == true)
    self._danlibEnabled = enabled
    _PanelMeta.SetEnabled(self, enabled)

    -- Keep the disabled panel mouse-aware so its prohibited cursor is visible.
    -- Click and menu handlers below still reject interaction while disabled.
    self:SetMouseInputEnabled(true)
    self:SetCursor(enabled and 'hand' or 'no')

    if (not enabled) then
        self:CloseMenu()
    end

    return self
end

--- Applies shadow effect to the ComboBox.
-- @param distance (number): Shadow distance (default: 10).
-- @param noClip (boolean): Whether to disable clipping (default: false).
-- @param iteration (number): Number of shadow iterations (default: 5).
-- @return (Panel): Returns self for method chaining.
function COMBOBOX:DisableShadows(distance, noClip, iteration)
    -- self:ApplyShadow(distance or 10, noClip or false, iteration or 5)
    return self
end

--- Renders the ComboBox with all visual elements.
-- @param w (number): The width of the panel.
-- @param h (number): The height of the panel.
function COMBOBOX:Paint(w, h)
    local enabled = IsComboBoxEnabled(self)
    local menuOpen = enabled and self:IsMenuOpen() or false
    if enabled then
        self:ApplyAlpha(0.1, ACTIVE_ALPHA, false, false, menuOpen, ACTIVE_ALPHA)
    else
        -- Match DanLib.UI.Input's fixed disabled palette. The ComboBox remains
        -- mouse-aware for cursor feedback, but hover must not brighten it.
        self.alpha = 0
        self.hoverEndTime = nil
        self.decreaseEndTime = nil
        self.extraEndTime = nil
    end

    local backgroundColor = enabled and DBase:Theme('decor_elements') or DBase:Theme('decor_elements', DISABLED_PANEL_ALPHA)
    local frameColor = enabled and DBase:Theme('frame') or DBase:Theme('frame', DISABLED_PANEL_ALPHA)
    local accentAlpha = enabled and _floor(self.alpha) or 0
    local accentColor = DBase:Theme('decor', accentAlpha)
    local outlineColor = GetCachedOutlineColor(self, frameColor, accentColor)
    DUtils:DrawRoundedBox(0, 0, w, h, backgroundColor)
    self:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, outlineColor)

    local x = 10
    if self.setIcon then
        local iconSize = DBase:Scale(30)
        local iconBaseAlpha = 75 + self.alpha
        local iconAlpha = enabled and iconBaseAlpha or DISABLED_ICON_ALPHA
        DUtils:DrawIconOrMaterial(h * 0.5 - iconSize * 0.5, h * 0.5 - iconSize * 0.5, iconSize, self.setIcon, DBase:Theme('mat', iconAlpha))
        x = x + 26
    end

    if self.Direction then
        local size = 12
        self.deg = _Lerp(_FrameTime() * 15, self.deg or 0, self.iconAngle)
        local arrowBaseAlpha = 100 + self.alpha
        local arrowAlpha = enabled and arrowBaseAlpha or DISABLED_TEXT_ALPHA
        DUtils:DrawIconRotated(w - size - 5, h / 2, size, size, self.deg, DanLib.Config.Materials['Arrow'], DBase:Theme('decor', arrowAlpha))
    end

    local text = self.text or DBase:L('#no.data')
    local font = self.setFont or 'danlib_font_18'
    local textAlpha = enabled and 100 + self.alpha or DISABLED_TEXT_ALPHA
    _SimpleText(text, font, self.Direction and x or w * 0.5, h * 0.5, DBase:Theme('text', textAlpha), self.Direction and TEXT_ALIGN_LEFT or TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

COMBOBOX:SetBase('DButton')
COMBOBOX:Register('DanLib.UI.ComboBox')

--- Creates a ComboBox using either the legacy fluent API or an options table.
-- @param parent (Panel): The parent panel to attach the ComboBox to.
-- @param options (table|nil): Optional settings for choices, style, layout and callbacks.
-- @return (Panel): The created ComboBox panel.
function DBase.CreateUIComboBox(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = (_type(options) == 'table') and options or { }
    local comboBox = DCustomUtils(parent, 'DanLib.UI.ComboBox')

    if (options.font ~= nil) then
        comboBox:SetFont(options.font)
    end

    if (options.direction ~= nil) then
        comboBox:SetDirection(options.direction)
    end

    if (options.icon ~= nil) then
        comboBox:SetIcon(options.icon)
    end

    if (options.sortItems ~= nil) then
        comboBox:SetSortItems(options.sortItems)
    end

    if (_type(options.dock) == 'table') then
        local dock = options.dock
        if dock[1] then
            comboBox:Pin(dock[1], dock[2] or 0)
        end
    elseif (options.dock ~= nil) then
        comboBox:Pin(options.dock)
    end

    if (_type(options.dock_indent) == 'table') then
        local dockIndent = options.dock_indent
        comboBox:PinMargin(dockIndent[1] or FILL, dockIndent[2] or 0, dockIndent[3] or 0, dockIndent[4] or 0, dockIndent[5] or 0)
    end

    if (options.pos ~= nil) then
        comboBox:SetPos(_unpack(options.pos))
    end

    if (options.size ~= nil) then
        comboBox:SetSize(_unpack(options.size))
    end

    if (options.wide ~= nil) then
        comboBox:SetWide(options.wide)
    end

    if (options.tall ~= nil) then
        comboBox:SetTall(options.tall)
    end

    local selectedChoice
    local choices = options.choices
    if (_type(choices) == 'table') then
        for _, choice in _ipairs(choices) do
            local index
            if (_type(choice) == 'table') then
                local data = choice.data
                if (data == nil) then
                    data = choice.value
                end

                local text = choice.text or choice.label or choice[1]
                if (text == nil) then
                    text = data or ''
                end

                index = comboBox:AddChoice(text, data, false, choice.icon, choice.description)
                if choice.selected then
                    selectedChoice = index
                end
            else
                index = comboBox:AddChoice(choice)
            end
        end
    end

    local selected = options.selected
    if (selected == nil and options.value ~= nil) then
        for index, text in _ipairs(comboBox.Choices) do
            local data = comboBox.Data[index]
            if (data == options.value or (data == nil and text == options.value)) then
                selected = index
                break
            end
        end
    end

    if (selected == nil) then
        selected = selectedChoice
    end

    if (selected ~= nil and comboBox:GetOptionText(selected) ~= nil) then
        comboBox:ChooseOptionID(selected)
    elseif (options.text ~= nil) then
        comboBox:SetValue(options.text)
    end

    if (_type(options.onSelect) == 'function') then
        comboBox.OnSelect = options.onSelect
    end

    if (options.enabled ~= nil) then
        comboBox:SetEnabled(options.enabled)
    end

    return comboBox
end
