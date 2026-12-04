/***
 *   @addon         DanLib
 *   @component     UI ContextMenu
 *   @license       MIT License
 *   @version       2.2.3
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Universal library for GMod Lua, combining all the necessary features to simplify script development. 
 *                  Avoid code duplication and speed up the creation process with this powerful and convenient library.
 */
 


local DUtils = DanLib.Utils
local DBase = DanLib.Func
local DCustomUtils = DanLib.CustomUtils.Create

-- Cache frequently used functions for better performance
local _ScrW = ScrW
local _ScrH = ScrH
local _type = type
local _max = math.max
local _min = math.min
local _IsValid = IsValid
local _tostring = tostring
local _SimpleText = draw.SimpleText
local _ColorAlpha = ColorAlpha
local _ipairs = ipairs
local _floor = math.floor

-- Cache common values
local BUTTON_HEIGHT = 32
local BUTTON_DESCRIPTION_HEIGHT = 48
local ICON_SIZE = 18
local TEXT_INSET_DEFAULT = 16
local TEXT_INSET_LEADING_COLUMN = 42
local ICON_MARGIN = 8
local ICON_PADDING = 6
local BUTTON_WIDTH_PADDING = 10
local MENU_CHECKBOX_SIZE = 28
local SUBMENU_ARROW_TEXT = '>'
local SUBMENU_ARROW_FONT = 'danlib_font_18'
local SUBMENU_ARROW_RIGHT_INSET = 18
local SUBMENU_ARROW_WIDTH_RESERVE = 22
local MENU_DESCRIPTION_FONT = 'danlib_font_16'
local VIRTUAL_MENU_OVERSCAN = 2
local VIRTUAL_MENU_AUTO_THRESHOLD = 50
local VIRTUAL_DIVIDER_HEIGHT = 8

local function GetMenuCheckboxSize()
    return DBase:Scale(MENU_CHECKBOX_SIZE) or 30
end

local function ResolveMenuText(text)
    if (_type(text) == 'string' and text:sub(1, 1) == '#') then
        return DBase:L(text)
    end
    return _tostring(text or '')
end

local function GetVirtualItemHeight(item)
    if (item.kind == 'divider') then
        return VIRTUAL_DIVIDER_HEIGHT
    end

    return item.description and BUTTON_DESCRIPTION_HEIGHT or BUTTON_HEIGHT
end

local function GetVirtualItemTextInset(item)
    if (item.icon or item.kind == 'checkbox') then
        return TEXT_INSET_LEADING_COLUMN
    end

    return TEXT_INSET_DEFAULT
end

local function FindVirtualOptionAtOffset(menu, offset)
    local options = menu._VirtualOptions
    local offsets = menu._VirtualOptionOffsets
    local count = #options
    if (count == 0) then
        return 0
    end

    local target = _max(0, offset or 0)
    local low, high = 1, count
    while (low <= high) do
        local middle = _floor((low + high) * 0.5)
        if (offsets[middle + 1] <= target) then
            low = middle + 1
        else
            high = middle - 1
        end
    end

    return _min(low, count)
end

local function GetVirtualVisibleRange(menu, scrollY)
    local options = menu._VirtualOptions or { }
    local count = #options
    if (count == 0) then
        return 1, 0
    end

    if (scrollY == nil) then
        local scrollBar = menu:GetVBar()
        scrollY = _IsValid(scrollBar) and scrollBar:GetScroll() or 0
    end

    local viewportHeight = _max(1, menu:GetMaxHeight() - 8)
    local firstVisible = FindVirtualOptionAtOffset(menu, scrollY)
    local lastVisible = FindVirtualOptionAtOffset(menu, scrollY + viewportHeight)
    local first = _max(1, firstVisible - VIRTUAL_MENU_OVERSCAN)
    local last = _min(count, lastVisible + VIRTUAL_MENU_OVERSCAN)
    return first, last
end

local function SetupContextMenuScrollBar(scrollPanel)
    local scrollBarWidth = DUtils:ScaleWide(8)
    scrollPanel:SetOverlayScrollBar(true, scrollBarWidth)

    local scrollBar = scrollPanel:GetVBar()
    if (not _IsValid(scrollBar)) then
        return
    end

    local thumbWidth = DUtils:ScaleWide(4)
    local thumbColor = DBase:Theme('scroll_dark', 180)
    local thumbHoverColor = DBase:Theme('decor', 190)
    scrollBar:SetBarColors(thumbColor, thumbHoverColor)

    if _IsValid(scrollBar.btnGrip) then
        scrollBar.btnGrip.Paint = function(sl, w, h)
            local color = (sl:IsHovered() or sl.Depressed) and thumbHoverColor or thumbColor
            DUtils:DrawRoundedBox((w - thumbWidth) * 0.5, 0, thumbWidth, h, color)
        end
    end
end

local CONTEXT = DanLib.UiPanel()

-- Define context menu properties using the DanLib accessor API
CONTEXT:Accessor('ActiveSubMenu')
CONTEXT:Accessor('DeleteSelf')
CONTEXT:Accessor('MinimumWidth')
CONTEXT:Accessor('MaxHeight')

function CONTEXT:GetOpenSubMenu()
    return self:GetActiveSubMenu()
end

function CONTEXT:SetOpenSubMenu(menu)
    return self:SetActiveSubMenu(menu)
end

function CONTEXT:Init()
    self:SetIsMenu(true)
    self:SetDrawOnTop(true)
    self:SetDeleteSelf(true)
    self:SetVisible(false)
    self:SetMinimumWidth(DUtils:ScaleWide(120))
    self:SetMaxHeight(DUtils:ScaleTall(300))
    self:CustomUtils()
    self:ApplyAttenuation(0.2)
    -- Create internal DScrollPanel with 4px margins
    self.ScrollPanel = DBase.CreateUIScroll(self)
    self.ScrollPanel:PinMargin(FILL, nil, 4, nil, 4)
    -- Use a slim overlay scrollbar only for this context-menu instance.
    SetupContextMenuScrollBar(self.ScrollPanel)

    RegisterDermaMenuForClose(self)
end

-- Add compatibility methods to delegate scroll panel functionality
function CONTEXT:GetVBar()
    return self.ScrollPanel:GetVBar()
end

function CONTEXT:GetCanvas()
    return self.ScrollPanel:GetCanvas()
end

local function AddLegacyMenuPanel(menu, panel)
    if (not _IsValid(panel)) then
        return false
    end

    menu._HasCustomItems = true
    menu.ScrollPanel:AddItem(panel)
    panel:Dock(TOP)
    panel.ParentMenu = menu
    return panel
end

function CONTEXT:AddItem(item)
    if self._Virtualized then
        _ErrorNoHalt('[DanLib.UI.ContextMenu] AddItem cannot be mixed with virtual items!\n')
        return false
    end

    return AddLegacyMenuPanel(self, item)
end

-- Mouse wheel handling for margins
function CONTEXT:OnMouseWheeled(delta)
    return self.ScrollPanel:OnMouseWheeled(delta)
end

-- Additional compatibility methods
function CONTEXT:ScrollToChild(child)
    return self.ScrollPanel:ScrollToChild(child)
end

function CONTEXT:ScrollToTop()
    return self.ScrollPanel:ScrollToTop()
end

-- Helper function for common layout operations
-- @param element The element to layout
-- @param strIcon Whether element has an icon
-- @param layoutHeight The height passed to PerformLayout
-- @param extraWidth Additional space reserved for trailing decorations
local function _PerformCommonLayout(element, strIcon, layoutHeight, extraWidth)
    element:SizeToContents()

    if element.MenuDescription then
        local descriptionWidth = DUtils:TextSize(ResolveMenuText(element.MenuDescription), MENU_DESCRIPTION_FONT).w
        local textInset = element.MenuTextInset or TEXT_INSET_DEFAULT
        element:SetWide(_max(element:GetWide(), descriptionWidth + textInset))
    end

    element:SetWide(element:GetWide() + BUTTON_WIDTH_PADDING + (extraWidth or 0))
    local rowHeight = element.VirtualRowHeight or (element.MenuDescription and BUTTON_DESCRIPTION_HEIGHT or BUTTON_HEIGHT)

    if strIcon then
        if element.MenuDescription then
            local iconBoxSize = BUTTON_HEIGHT - BUTTON_WIDTH_PADDING
            element.icon:SetPos(ICON_MARGIN, (rowHeight - iconBoxSize) * 0.5)
            element.icon:SetSize(iconBoxSize, iconBoxSize)
        else
            local iconHeight = element.VirtualRowHeight and BUTTON_HEIGHT or (layoutHeight or element:GetTall())
            element.icon:SetPos(ICON_MARGIN, ICON_PADDING)
            element.icon:SetSize(iconHeight - BUTTON_WIDTH_PADDING, iconHeight - BUTTON_WIDTH_PADDING)
        end
    end

    local parentWidth = element:GetParent():GetWide()
    element:SetSize(_max(parentWidth, element:GetWide()), rowHeight)
end

local function _MenuItemSetSubMenu(self, menu)
    self.SubMenu = menu
end

local function _MenuItemSetDescription(self, description)
    if (description ~= nil) then
        description = _tostring(description)
        if (description == '') then
            description = nil
        end
    end

    if (self.MenuDescription == description) then
        return self
    end

    self.MenuDescription = description
    self:SetTextColor(self.MenuTextColor)
    self:InvalidateLayout(true)

    local parentMenu = _IsValid(self.ParentMenu) and self.ParentMenu or self:GetParent()
    if _IsValid(parentMenu) then
        parentMenu:InvalidateLayout(true)
    end

    return self
end

local function _MenuItemGetDescription(self)
    return self.MenuDescription
end

local function _MenuItemSizeToContents(self)
    local text = ResolveMenuText(self.MenuItemText)
    local font = self.MenuTitleFont or SUBMENU_ARROW_FONT
    local textWidth = DUtils:TextSize(text, font).w
    self:SetWide(textWidth + (self.MenuTextInset or TEXT_INSET_DEFAULT))
    return self
end

local function _MenuItemCreateSubMenu(self)
    local parentMenu = _IsValid(self.ParentMenu) and self.ParentMenu or self:GetParent()
    local popupParent = _IsValid(parentMenu) and parentMenu.PopupModalParent or nil
    local context = DBase:UIContextMenu(popupParent)
    context:SetVisible(false)
    self:SetSubMenu(context)
    return context
end

local function _MenuItemOnCursorEntered(self)
    local parentMenu = _IsValid(self.ParentMenu) and self.ParentMenu or self:GetParent()
    if self.IsMenuCheckbox then
        if parentMenu.OpenSubMenu then
            parentMenu:OpenSubMenu(self, nil)
        end
        return
    end

    parentMenu:OpenSubMenu(self, self.SubMenu)
end

local function MenuItemPaint(self, w, h)
    self:ApplyAlpha(0.3, 255)
    DUtils:DrawRoundedBox(0, 0, w, h, DBase:Theme('dmenu_hover', self.alpha))
    self:SetTextColor(self.MenuTextColor)

    if self.MenuDescription then
        DUtils:DrawDualText(self.MenuTextInset or TEXT_INSET_DEFAULT, h * 0.5, ResolveMenuText(self.MenuItemText), self.MenuTitleFont or 'danlib_font_18', self.MenuTextColor, ResolveMenuText(self.MenuDescription), MENU_DESCRIPTION_FONT, DBase:Theme('text', 160), TEXT_ALIGN_LEFT, DBase:Scale(1) or 1)
    else
        _SimpleText(ResolveMenuText(self.MenuItemText), self.MenuTitleFont or SUBMENU_ARROW_FONT, self.MenuTextInset or TEXT_INSET_DEFAULT, h * 0.5, self.MenuTextColor or DBase:Theme('title'), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if _IsValid(self.SubMenu) then
        local centerX = w - (DBase:Scale(SUBMENU_ARROW_RIGHT_INSET) or SUBMENU_ARROW_RIGHT_INSET)
        local centerY = h * 0.5
        local arrowColor = self.MenuTextColor or DBase:Theme('mat', 200)
        _SimpleText(SUBMENU_ARROW_TEXT, SUBMENU_ARROW_FONT, centerX, centerY, arrowColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

local function MenuItemOnMousePressed(self, mousecode)
    self.m_MenuClicking = true
    DButton.OnMousePressed(self, mousecode)
end

local function MenuItemOnMouseReleased(self, mousecode)
    DButton.OnMouseReleased(self, mousecode)
    if (self.m_MenuClicking and mousecode == MOUSE_LEFT) then
        self.m_MenuClicking = false
        if self.IsMenuCheckbox then
            if self.ToggleCheckBox then
                self:ToggleCheckBox()
            end
        else
            CloseDermaMenus()
        end
    end
end

local function MenuItemPerformLayout(self, w, h)
    if self.IsMenuCheckbox then
        self:SizeToContents()
        self:SetWide(self:GetWide() + BUTTON_WIDTH_PADDING)

        local rowHeight = self.VirtualRowHeight or BUTTON_HEIGHT
        local checkboxSize = GetMenuCheckboxSize()
        if (self.checkbox.checkboxSize ~= checkboxSize) then
            self.checkbox:SetCheckboxSize(checkboxSize)
        end
        self.checkbox:SetPos(ICON_MARGIN, (rowHeight - checkboxSize) * 0.5)
        self.checkbox:SetSize(checkboxSize, checkboxSize)

        local parentWidth = self:GetParent():GetWide()
        self:SetSize(_max(parentWidth, self:GetWide()), rowHeight)
    else
        local submenuWidth = _IsValid(self.SubMenu) and (DBase:Scale(SUBMENU_ARROW_WIDTH_RESERVE) or SUBMENU_ARROW_WIDTH_RESERVE) or 0
        _PerformCommonLayout(self, self.MenuIcon, h, submenuWidth)
    end

    DButton.PerformLayout(self, w, h)
end

local function MenuItemToggleCheckBox(self)
    self.checked = not self.checked
    self.checkbox:SetValue(self.checked)
    if self.OnChange then
        self:OnChange(self.checked and 1 or 0)
    end
end

local function MenuItemGetChecked(self)
    return self.checked
end

local function MenuItemSetChecked(self, checked)
    self.checked = checked == true
    self.checkbox:SetValue(self.checked)
    local option = self.VirtualOption
    if (option and option.kind == 'checkbox') then
        option.checked = self.checked
    end
end

local function MenuIconPaint(self, w, h)
    if self.MenuOriginalPaint then
        self.MenuOriginalPaint(self, w, h)
    end

    local iconSize = self.Size
    DUtils:DrawIconOrMaterial(w * 0.5 - iconSize * 0.5, h * 0.5 - iconSize * 0.5, iconSize, self.MenuIcon, self.MenuIconColor)
end

local function SetupMenuItem(button, textColor, isCheckbox, text)
    button.MenuTextColor = textColor
    button.IsMenuCheckbox = isCheckbox

    local originalSetText = button.SetText
    button.MenuItemText = text or ''
    button.MenuTitleFont = SUBMENU_ARROW_FONT
    button.SetText = function(self, text)
        self.MenuItemText = text or ''
        originalSetText(self, text)
        self:InvalidateLayout()
        return self
    end

    local originalSetFont = button.SetFont
    button.SetFont = function(self, font)
        self.MenuTitleFont = font
        originalSetFont(self, font)
        self:InvalidateLayout()
        return self
    end

    local originalSetTextColor = button.SetTextColor
    button.SetTextColor = function(self, color)
        self.MenuTextColor = color
        local labelColor = self.MenuDescription and _ColorAlpha(color, 0) or color
        return originalSetTextColor(self, labelColor)
    end

    button.OnCursorEntered = _MenuItemOnCursorEntered
    button.Paint = MenuItemPaint
    button.OnMousePressed = MenuItemOnMousePressed
    button.OnMouseReleased = MenuItemOnMouseReleased
    button.PerformLayout = MenuItemPerformLayout
    button.SizeToContents = _MenuItemSizeToContents
end

local function SetMenuTextInset(button, inset)
    if (button.MenuTextInset ~= inset) then
        button:SetTextInset(inset, 0)
        button.MenuTextInset = inset
    end
end

-- Adds a panel to the menu
-- @param pnl (Panel) The panel to be added
function CONTEXT:AddPanel(pnl)
    if self._Virtualized then
        _ErrorNoHalt('[DanLib.UI.ContextMenu] AddPanel cannot be mixed with virtual items!\n')
        return false
    end

    return AddLegacyMenuPanel(self, pnl)
end

--- Creates one reusable button for a virtual option list.
-- @param context (Panel): Context menu that owns the virtual list
-- @return (Panel): A non-docked row button parented to the scroll canvas
local function CreateVirtualOptionButton(context)
    local button = DBase.CreateUIButton(context:GetCanvas(), {
        text = { '', SUBMENU_ARROW_FONT, nil, nil, DBase:Theme('title') },
        background = false,
        hover = false
    })

    SetupMenuItem(button, DBase:Theme('title'), false, '')
    button.ParentMenu = context
    button.SetDescription = _MenuItemSetDescription
    button.GetDescription = _MenuItemGetDescription
    button.SetSubMenu = _MenuItemSetSubMenu
    button.SubMenu = nil
    button.ToggleCheckBox = MenuItemToggleCheckBox
    button.GetChecked = MenuItemGetChecked
    button.SetChecked = MenuItemSetChecked
    button:SetContentAlignment(4)

    button.DoClick = function(row)
        local option = row.VirtualOption
        if (not option or option.kind == 'divider') then
            return
        end

        if (option.kind == 'checkbox') then
            return
        end

        if (_type(option.onClick) == 'function') then
            if option.callbackMode == 'setVirtualOptions' then
                option.onClick(context, option, row)
            else
                option.onClick(row, option.data, option.handle)
            end
        end
    end

    button.Paint = function(row, w, h)
        local option = row.VirtualOption
        if (option and option.kind == 'divider') then
            DUtils:DrawRoundedBox(8, h * 0.5, _max(0, w - 16), 1, DBase:Theme('line_up'))
            return
        end

        MenuItemPaint(row, w, h)
    end

    return button
end

--- Ensures the virtual menu has only enough rows for the viewport and overscan.
function CONTEXT:EnsureVirtualOptionRows(scrollY)
    if (not self._VirtualOptions or not _IsValid(self.ScrollPanel)) then
        return
    end

    local firstOption, lastOption = GetVirtualVisibleRange(self, scrollY)
    local desiredCount = _max(0, lastOption - firstOption + 1)
    local rows = self._VirtualOptionRows or { }
    self._VirtualOptionRows = rows
    desiredCount = _min(#self._VirtualOptions, _max(desiredCount, #rows))

    while (#rows < desiredCount) do
        local row = CreateVirtualOptionButton(self)

        row.VirtualRowHeight = BUTTON_HEIGHT
        SetMenuTextInset(row, TEXT_INSET_DEFAULT)
        rows[#rows + 1] = row
    end

    if self._VirtualHasIcons then
        for _, row in _ipairs(rows) do
            if (not row.icon) then
                row.icon = DCustomUtils(row)
                row.icon:SetMouseInputEnabled(false)
                row.icon.Size = ICON_SIZE
                row.icon.MenuOriginalPaint = row.icon.Paint
                row.icon.Paint = MenuIconPaint
            end
        end
    end
end

--- Binds reusable row buttons to the currently visible virtual menu options.
-- @param scrollY (number|nil): Optional vertical scroll offset
function CONTEXT:RefreshVirtualOptions(scrollY)
    if (not self._Virtualized or not self._VirtualOptions or not _IsValid(self.ScrollPanel)) then
        return
    end

    local options = self._VirtualOptions
    local scrollBar = self:GetVBar()

    if (scrollY == nil) then
        scrollY = _IsValid(scrollBar) and scrollBar:GetScroll() or 0
    end

    if (self._LastVirtualScrollY ~= nil and self._LastVirtualScrollY ~= scrollY) then
        local openSubMenu = self:GetOpenSubMenu()
        if _IsValid(openSubMenu) then
            self:CloseSubMenu(openSubMenu)
        end
    end
    self._LastVirtualScrollY = scrollY

    local firstOption, lastOption = GetVirtualVisibleRange(self, scrollY)
    self:EnsureVirtualOptionRows(scrollY)
    local rowWidth = _max(0, self:GetWide() - 8)

    for rowIndex, row in _ipairs(self._VirtualOptionRows or { }) do
        local optionIndex = firstOption + rowIndex - 1
        local option = optionIndex <= lastOption and options[optionIndex] or nil

        if (not option or not _IsValid(row)) then
            if _IsValid(row) then
                row:SetVisible(false)
            end
        else
            local rowHeight = GetVirtualItemHeight(option)
            row:SetVisible(true)
            row:SetPos(0, self._VirtualOptionOffsets[optionIndex])
            row:SetSize(rowWidth, rowHeight)

            local needsLayout = row.VirtualLayoutWidth ~= rowWidth or row.VirtualLayoutHeight ~= rowHeight
            local textInset = GetVirtualItemTextInset(option)
            if (row.MenuTextInset ~= textInset) then
                SetMenuTextInset(row, textInset)
                needsLayout = true
            end
            if (row.VirtualOption ~= option) then
                local openSubMenu = self:GetOpenSubMenu()
                if _IsValid(openSubMenu) then
                    self:CloseSubMenu(openSubMenu)
                end

                row.VirtualOption = option
                row.MenuItemText = option.text
                row.MenuDescription = option.description
                row.VirtualRowHeight = rowHeight
                row.MenuIcon = option.icon
                row.IsMenuCheckbox = option.kind == 'checkbox'
                row.alpha = 0
                row.m_MenuClicking = false
                row.Depressed = false
                row:SetTextColor(option.color or self._VirtualDefaultColor)
                row:SetMouseInputEnabled(option.kind ~= 'divider')

                if row.icon then
                    row.icon.MenuIcon = option.icon
                    row.icon.MenuIconColor = option.color or self._VirtualDefaultColor
                    row.icon:SetVisible(option.icon ~= nil)
                end

                if (option.kind == 'checkbox') then
                    if (not _IsValid(row.checkbox)) then
                        row.checkbox = DBase.CreateUICheckbox(row)
                        row.checkbox:SetCheckboxSize(GetMenuCheckboxSize())
                        row.checkbox:SetMouseInputEnabled(false)
                        row.checkbox:SetText('')
                    end
                    row.checkbox:SetVisible(true)
                    row.checked = option.checked == true
                    row.checkbox:SetValue(row.checked)
                    row.OnChange = function(checkboxRow, value)
                        local currentOption = checkboxRow.VirtualOption
                        if (currentOption and currentOption.kind == 'checkbox') then
                            currentOption.checked = value == 1
                            if (_type(currentOption.onChanged) == 'function') then
                                currentOption.onChanged(checkboxRow, currentOption.checked, currentOption.data, currentOption.handle)
                            end
                        end
                    end
                else
                    if _IsValid(row.checkbox) then
                        row.checkbox:SetVisible(false)
                    end
                    row.checked = false
                    row.OnChange = nil
                end

                local subMenu = option.kind == 'submenu' and option.submenu or nil
                row:SetSubMenu(subMenu)
                if _IsValid(subMenu) then
                    subMenu:SetParent(self:GetParent())
                end

                needsLayout = true
            end

            if needsLayout then
                row.VirtualLayoutWidth = rowWidth
                row.VirtualLayoutHeight = rowHeight
                row:InvalidateLayout(true)
            end
        end
    end
end

--- Calculates the virtual menu's dimensions without laying out every option panel.
function CONTEXT:PerformVirtualOptionsLayout()
    if (not self._Virtualized or not self._VirtualOptions) then
        return
    end

    local totalHeight = self._VirtualContentHeight or 0
    local menuHeight = _min(totalHeight + 8, self:GetMaxHeight())
    local menuWidth = _max(self:GetMinimumWidth(), self._VirtualContentWidth or 0)

    if (self:GetWide() ~= menuWidth) then
        self:SetWide(menuWidth)
    end
    if (self:GetTall() ~= menuHeight) then
        self:SetTall(menuHeight)
    end

    self:EnsureVirtualOptionRows()

    if _IsValid(self._VirtualSpacer) then
        self._VirtualSpacer:SetSize(_max(0, menuWidth - 8), totalHeight)
    end

    self:RefreshVirtualOptions()
end

local function InstallVirtualScrollHook(context)
    if context._VirtualScrollHookInstalled then
        return
    end

    local originalOnVScroll = context.ScrollPanel.OnVScroll
    context.ScrollPanel.OnVScroll = function(scrollPanel, offset)
        originalOnVScroll(scrollPanel, offset)
        if _IsValid(context) and context._Virtualized then
            context:EnsureVirtualOptionRows(offset)
            context:RefreshVirtualOptions()
        end
    end
    context._VirtualScrollHookInstalled = true
end

--- Rebuilds the size and leading-column metadata for this menu's virtual records.
function CONTEXT:RebuildVirtualOptions()
    if (not self._Virtualized or not self._VirtualOptions) then
        return
    end

    local hasIcons = false
    local offsets = { [1] = 0 }
    local totalHeight = 0
    local contentWidth = self:GetMinimumWidth()
    for index, option in _ipairs(self._VirtualOptions) do
        local itemInset = GetVirtualItemTextInset(option)
        local itemHeight = GetVirtualItemHeight(option)
        offsets[index] = totalHeight
        totalHeight = totalHeight + itemHeight
        offsets[index + 1] = totalHeight

        if option.icon then
            hasIcons = true
        end

        local textWidth = 0
        if (option.kind ~= 'divider') then
            textWidth = DUtils:TextSize(option.text or '', SUBMENU_ARROW_FONT).w + itemInset
        end
        if option.description then
            local descriptionWidth = DUtils:TextSize(option.description, MENU_DESCRIPTION_FONT).w + itemInset
            textWidth = _max(textWidth, descriptionWidth)
        end
        if (option.kind == 'submenu') then
            textWidth = textWidth + (DBase:Scale(SUBMENU_ARROW_WIDTH_RESERVE) or SUBMENU_ARROW_WIDTH_RESERVE)
        end
        contentWidth = _max(contentWidth, textWidth + BUTTON_WIDTH_PADDING)
    end

    self._VirtualOptionOffsets = offsets
    self._VirtualContentHeight = totalHeight
    self._VirtualHasIcons = hasIcons
    self._VirtualDefaultColor = self._VirtualDefaultColor or DBase:Theme('title')
    self._VirtualContentWidth = contentWidth

    for _, row in _ipairs(self._VirtualOptionRows or { }) do
        row.VirtualOption = nil
    end
    self:EnsureVirtualOptionRows()
    self:InvalidateLayout(true)
    self:PerformVirtualOptionsLayout()
    self.ScrollPanel:InvalidateLayout(true)
end

local function InitializeVirtualizedMenu(menu, options)
    local canvas = menu:GetCanvas()
    if (not _IsValid(canvas)) then
        return false
    end

    menu._Virtualized = true
    menu._VirtualOptions = options or { }
    menu._VirtualOptionRows = { }
    menu._VirtualDefaultColor = DBase:Theme('title')
    menu._VirtualSpacer = DCustomUtils(canvas)
    menu._VirtualSpacer:SetMouseInputEnabled(false)
    menu._VirtualSpacer:SetPaintBackgroundEnabled(false)
    menu._VirtualSpacer.Paint = function() end
    menu._VirtualSpacer:SetPos(0, 0)
    InstallVirtualScrollHook(menu)

    menu:RebuildVirtualOptions()
    return menu
end

--- Enables explicit virtual mode before adding items.
function CONTEXT:SetVirtualized(enabled)
    if (enabled == false) then
        if self._Virtualized then
            _ErrorNoHalt('[DanLib.UI.ContextMenu] Virtual mode cannot be disabled after it is enabled!\n')
        end
        return false
    end

    if self._Virtualized then
        return self
    end

    local canvas = self:GetCanvas()
    if (not _IsValid(canvas)) then
        return false
    end
    if (#canvas:GetChildren() > 0) then
        _ErrorNoHalt('[DanLib.UI.ContextMenu] SetVirtualized must be called before adding regular menu items!\n')
        return false
    end

    return InitializeVirtualizedMenu(self, { })
end

function CONTEXT:IsVirtualized()
    return self._Virtualized == true
end

--- Sets or replaces a bulk list of ordinary virtual options.
-- Callback compatibility for this bulk API is retained: onClick(menu, option, row).
-- @param options (table): Array of option definitions or plain text values
-- @return (Panel|boolean): This menu, or false if the input is invalid/incompatible
function CONTEXT:SetVirtualOptions(options)
    if (_type(options) ~= 'table') then
        return false
    end

    local canvas = self:GetCanvas()
    if (not _IsValid(canvas)) then
        return false
    end

    if (not self._Virtualized) then
        if (#canvas:GetChildren() > 0) then
            _ErrorNoHalt('[DanLib.UI.ContextMenu] SetVirtualOptions must be called before adding regular menu items!\n')
            return false
        end
        if (not self:SetVirtualized(true)) then
            return false
        end
    end

    local openSubMenu = self:GetOpenSubMenu()
    if _IsValid(openSubMenu) then
        self:CloseSubMenu(openSubMenu)
    end
    for _, previous in _ipairs(self._VirtualOptions or { }) do
        previous.detached = true
        if _IsValid(previous.submenu) then
            previous.submenu:Remove()
        end
    end
    for _, row in _ipairs(self._VirtualOptionRows or { }) do
        if _IsValid(row) then
            row:Remove()
        end
    end

    local normalized = { }
    for index, value in _ipairs(options) do
        if (_type(value) == 'table') then
            normalized[index] = {
                kind = 'option',
                text = ResolveMenuText(value.text or DBase:L('#no.data')),
                description = value.description and ResolveMenuText(value.description) or nil,
                icon = value.icon,
                color = value.color,
                onClick = value.onClick,
                data = value.data,
                callbackMode = 'setVirtualOptions'
            }
        else
            normalized[index] = {
                kind = 'option',
                text = ResolveMenuText(value),
                description = nil,
                icon = nil,
                color = nil,
                onClick = nil,
                data = nil,
                callbackMode = 'setVirtualOptions'
            }
        end
    end

    self._VirtualOptions = normalized
    self._VirtualOptionRows = { }
    self:RebuildVirtualOptions()

    local scrollBar = self:GetVBar()
    if _IsValid(scrollBar) then
        scrollBar:SetScroll(0)
    end
    self:RefreshVirtualOptions(0)
    return self
end

local VIRTUAL_ITEM_HANDLE = { }
VIRTUAL_ITEM_HANDLE.__index = VIRTUAL_ITEM_HANDLE

local function UpdateVirtualItem(handle, key, value)
    local menu = handle.menu
    local item = handle.item
    if (not _IsValid(menu) or not item or item.detached) then
        return false
    end

    if (key == 'text') then
        item.text = ResolveMenuText(value)
    elseif (key == 'description') then
        item.description = value and ResolveMenuText(value) or nil
        if (item.description == '') then
            item.description = nil
        end
    else
        item[key] = value
    end
    menu:RebuildVirtualOptions()
    return true
end

function VIRTUAL_ITEM_HANDLE:SetText(text)
    UpdateVirtualItem(self, 'text', text)
    return self
end

function VIRTUAL_ITEM_HANDLE:GetText()
    return self.item.text
end

function VIRTUAL_ITEM_HANDLE:SetDescription(description)
    UpdateVirtualItem(self, 'description', description)
    return self
end

function VIRTUAL_ITEM_HANDLE:GetDescription()
    return self.item.description
end

function VIRTUAL_ITEM_HANDLE:SetColor(color)
    UpdateVirtualItem(self, 'color', color)
    return self
end

function VIRTUAL_ITEM_HANDLE:SetIcon(icon)
    UpdateVirtualItem(self, 'icon', icon)
    return self
end

function VIRTUAL_ITEM_HANDLE:SetData(data)
    UpdateVirtualItem(self, 'data', data)
    return self
end

function VIRTUAL_ITEM_HANDLE:GetData()
    return self.item.data
end

function VIRTUAL_ITEM_HANDLE:SetChecked(checked)
    if (self.item.kind ~= 'checkbox') then
        return self
    end
    UpdateVirtualItem(self, 'checked', checked == true)
    return self
end

function VIRTUAL_ITEM_HANDLE:GetChecked()
    return self.item.kind == 'checkbox' and self.item.checked == true or false
end

local function AddVirtualItem(menu, item)
    if (not menu._Virtualized and not menu:SetVirtualized(true)) then
        return nil
    end

    local openSubMenu = menu:GetOpenSubMenu()
    if _IsValid(openSubMenu) then
        menu:CloseSubMenu(openSubMenu)
    end

    item.handle = setmetatable({
        menu = menu,
        item = item
    }, VIRTUAL_ITEM_HANDLE)

    menu._VirtualOptions[#menu._VirtualOptions + 1] = item
    local itemIndex = #menu._VirtualOptions
    local itemInset = GetVirtualItemTextInset(item)
    local itemHeight = GetVirtualItemHeight(item)
    local previousHeight = menu._VirtualContentHeight or 0
    menu._VirtualOptionOffsets[itemIndex] = previousHeight
    menu._VirtualOptionOffsets[itemIndex + 1] = previousHeight + itemHeight
    menu._VirtualContentHeight = previousHeight + itemHeight

    local itemWidth = item.kind == 'divider' and 0 or DUtils:TextSize(item.text or '', SUBMENU_ARROW_FONT).w + itemInset
    if item.description then
        itemWidth = _max(itemWidth, DUtils:TextSize(item.description, MENU_DESCRIPTION_FONT).w + itemInset)
    end

    if (item.kind == 'submenu') then
        itemWidth = itemWidth + (DBase:Scale(SUBMENU_ARROW_WIDTH_RESERVE) or SUBMENU_ARROW_WIDTH_RESERVE)
    end
    menu._VirtualContentWidth = _max(menu._VirtualContentWidth or 0, itemWidth + BUTTON_WIDTH_PADDING)
    menu._VirtualHasIcons = menu._VirtualHasIcons or item.icon ~= nil
    menu:EnsureVirtualOptionRows()
    menu:PerformVirtualOptionsLayout()
    menu.ScrollPanel:InvalidateLayout(true)
    return item.handle
end

local function PromoteAutoVirtualMenu(menu, item)
    local items = menu._AutoVirtualOptions or { }
    items[#items + 1] = item

    local openSubMenu = menu:GetOpenSubMenu()
    if _IsValid(openSubMenu) then
        menu:CloseSubMenu(openSubMenu)
    end

    for _, option in _ipairs(items) do
        local panel = option.legacyPanel
        if _IsValid(panel) then
            option.text = ResolveMenuText(panel.MenuItemText or option.text)
            option.description = panel.MenuDescription and ResolveMenuText(panel.MenuDescription) or nil
            option.color = panel.MenuTextColor or option.color
            option.icon = panel.MenuIcon
            if (option.kind == 'checkbox') then
                option.checked = panel.checked == true
            elseif (option.kind == 'submenu') then
                option.submenu = panel.SubMenu or option.submenu
                if _IsValid(option.submenu) then
                    option.submenu:SetParent(menu:GetParent())
                end
            end

            panel:Remove()
            option.legacyPanel = nil
        elseif (option.kind == 'submenu' and _IsValid(option.submenu)) then
            option.submenu:SetParent(menu:GetParent())
        end

        option.handle = setmetatable({
            menu = menu,
            item = option
        }, VIRTUAL_ITEM_HANDLE)
    end

    menu._AutoVirtualOptions = nil
    InitializeVirtualizedMenu(menu, items)

    local scrollBar = menu:GetVBar()
    if _IsValid(scrollBar) then
        scrollBar:SetScroll(0)
    end
    menu:RefreshVirtualOptions(0)
    return item.handle
end

local function AddManagedMenuItem(menu, item, createPanel)
    if menu._Virtualized then
        return AddVirtualItem(menu, item)
    end

    if (not menu._HasCustomItems) then
        local items = menu._AutoVirtualOptions or { }
        if (#items + 1 >= VIRTUAL_MENU_AUTO_THRESHOLD) then
            return PromoteAutoVirtualMenu(menu, item)
        end
    end

    local panel = createPanel()
    if (not _IsValid(panel)) then
        return nil
    end

    if (not menu._HasCustomItems) then
        item.legacyPanel = panel
        menu._AutoVirtualOptions = menu._AutoVirtualOptions or { }
        menu._AutoVirtualOptions[#menu._AutoVirtualOptions + 1] = item
    end

    menu.ScrollPanel:AddItem(panel)
    panel:Dock(TOP)
    panel.ParentMenu = menu
    return panel
end

-- Add a divider to the menu
function CONTEXT:AddDivider()
    if self._Virtualized then
        return AddVirtualItem(self, {
            kind = 'divider',
            text = '',
            color = nil,
            icon = nil,
            description = nil
        })
    end

    local item = {
        kind = 'divider',
        text = '',
        color = nil,
        icon = nil,
        description = nil
    }

    return AddManagedMenuItem(self, item, function()
        local divider = DCustomUtils(self.ScrollPanel)
        divider:SetTall(1)
        divider:ApplyBackground(DBase:Theme('line_up'))
        return divider
    end)
end

-- Creates a sub-option button in the menu
-- @param strText (string) The text to display on the button
-- @param strColor (string) The color of the button text
-- @param strIcon (string) The icon to display on the button
-- @param description (string|nil) Optional secondary text shown below the title
-- @return button (Button) The created button
function CONTEXT:CreateOption(strText, strColor, strIcon, description)
    if self._Virtualized then
        _ErrorNoHalt('[DanLib.UI.ContextMenu] CreateOption is only available in legacy mode!\n')
        return nil
    end

    strText = strText or DBase:L('#no.data')
    strColor = strColor or DBase:Theme('title')

    local button = DBase.CreateUIButton(self.ScrollPanel, {
        text = { strText, SUBMENU_ARROW_FONT, nil, nil, strColor },
        background = false,
        hover = false
    })
    SetupMenuItem(button, strColor, false, strText)
    button.SetDescription = _MenuItemSetDescription
    button.GetDescription = _MenuItemGetDescription
    button:SetContentAlignment(4)
    SetMenuTextInset(button, strIcon and TEXT_INSET_LEADING_COLUMN or TEXT_INSET_DEFAULT)
    button:PinMargin(TOP)

    -- Create icon for the button if provided
    if strIcon then
        button.icon = DCustomUtils(button)
        button.icon:SetMouseInputEnabled(false)
        button.icon.Size = ICON_SIZE
        button.icon.MenuIcon = strIcon
        button.icon.MenuIconColor = strColor
        button.icon.MenuOriginalPaint = button.icon.Paint
        button.icon.Paint = MenuIconPaint
    end

    button.MenuIcon = strIcon
    button.SetSubMenu = _MenuItemSetSubMenu
    button.SubOption = _MenuItemCreateSubMenu
    button:SetDescription(description)

    return button
end

-- Creates a checkbox element in the menu (as button with checkbox as left icon)
-- @param strText (string) The text to display next to the checkbox
-- @param strColor (string) The color of the text
-- @param bChecked (boolean) Initial checked state
-- @return button (Button) The created button with checkbox functionality
function CONTEXT:CreateCheckBox(strText, strColor, bChecked)
    strText = strText or DBase:L('#no.data')
    strColor = strColor or DBase:Theme('title')
    bChecked = bChecked or false

    -- Create button like Option, but with checkbox as icon
    local button = DBase.CreateUIButton(self.ScrollPanel, {
        text = { strText, SUBMENU_ARROW_FONT, nil, nil, strColor },
        background = false,
        hover = false
    })
    SetupMenuItem(button, strColor, true, strText)
    button:SetContentAlignment(4)
    SetMenuTextInset(button, TEXT_INSET_LEADING_COLUMN)
    button:PinMargin(TOP)
    
    -- Store checkbox state
    button.checked = bChecked
    
    -- Create actual checkbox as "icon" using DanLib.Func.CreateUIButton
    button.checkbox = DBase.CreateUICheckbox(button)
    button.checkbox:SetCheckboxSize(GetMenuCheckboxSize())
    button.checkbox:SetMouseInputEnabled(false)
    button.checkbox:SetValue(bChecked)
    button.checkbox:SetText('') -- No text on checkbox itself

    button.ToggleCheckBox = MenuItemToggleCheckBox
    button.GetChecked = MenuItemGetChecked
    button.SetChecked = MenuItemSetChecked

    return button
end

-- Adds an option to the menu
-- @param strText (string) The text to display on the button
-- @param strColor (string) The color of the button text
-- @param strIcon (string) The icon to display on the button
-- @param onClick (function|string) The click callback, or the description when no callback is needed
-- @param description (string|nil) Optional secondary text shown below the title
-- @return self (CONTEXT) The panel
-- @return pnl (Button|table) A legacy button below the automatic threshold,
-- or a stable item handle after virtual promotion
function CONTEXT:Option(strText, strColor, strIcon, onClick, description, data)
    if (_type(onClick) == 'string' and description == nil) then
        description = onClick
        onClick = nil
    end

    local item = {
        kind = 'option',
        text = ResolveMenuText(strText or DBase:L('#no.data')),
        color = strColor,
        icon = strIcon,
        description = description and ResolveMenuText(description) or nil,
        onClick = onClick,
        data = data
    }
    local result = AddManagedMenuItem(self, item, function()
        local panel = self:CreateOption(strText, strColor, strIcon, description)
        if onClick then
            panel:ApplyEvent('DoClick', onClick)
        end
        return panel
    end)
    return self, result
end

-- Adds a sub-option to the menu
-- @param strText (string) The text to display on the button
-- @param strColor (string) The color of the button text
-- @param strIcon (string) The icon to display on the button
-- @param onClick (function|string) The click callback, or the description when no callback is needed
-- @param description (string|nil) Optional secondary text shown below the title
-- @return SubMenu (CONTEXT) The created submenu
-- @return handle (table|nil) Parent item handle only after virtual promotion
function CONTEXT:SubOption(strText, strColor, strIcon, onClick, description, data)
    if (_type(onClick) == 'string' and description == nil) then
        description = onClick
        onClick = nil
    end

    if self._Virtualized then
        local subMenu = DBase:UIContextMenu(self.PopupModalParent)
        subMenu:SetMinimumWidth(self:GetMinimumWidth())
        subMenu:SetMaxHeight(self:GetMaxHeight())
        subMenu:SetVirtualized(true)

        local handle = AddVirtualItem(self, {
            kind = 'submenu',
            text = ResolveMenuText(strText or DBase:L('#no.data')),
            color = strColor,
            icon = strIcon,
            description = description and ResolveMenuText(description) or nil,
            onClick = onClick,
            data = data,
            submenu = subMenu
        })
        if (not handle) then
            subMenu:Remove()
            return nil, nil
        end
        return subMenu, handle
    end

    local subMenu = DBase:UIContextMenu(self.PopupModalParent)
    subMenu:SetVisible(false)
    local item = {
        kind = 'submenu',
        text = ResolveMenuText(strText or DBase:L('#no.data')),
        color = strColor,
        icon = strIcon,
        description = description and ResolveMenuText(description) or nil,
        onClick = onClick,
        data = data,
        submenu = subMenu
    }
    local handle = AddManagedMenuItem(self, item, function()
        local panel = self:CreateOption(strText, strColor, strIcon, description)
        panel:SetSubMenu(subMenu)
        if onClick then
            panel:ApplyEvent('DoClick', onClick)
        end
        return panel
    end)
    if self._Virtualized then
        return subMenu, handle
    end
    return subMenu
end

-- Adds a checkbox to the menu
-- @param strText (string) The text to display next to the checkbox
-- @param strColor (string) The color of the text
-- @param bChecked (boolean) Initial checked state
-- @param onChanged (function) The function to call when checkbox state changes (receives button, checked state)
-- @return self (CONTEXT) The panel
-- @return button (Button|table) A legacy button below the automatic threshold,
-- or a stable item handle after virtual promotion
function CONTEXT:CheckBox(strText, strColor, bChecked, onChanged, data)
    local item = {
        kind = 'checkbox',
        text = ResolveMenuText(strText or DBase:L('#no.data')),
        color = strColor,
        icon = nil,
        description = nil,
        checked = bChecked == true,
        onChanged = onChanged,
        data = data
    }
    local result = AddManagedMenuItem(self, item, function()
        local button = self:CreateCheckBox(strText, strColor, bChecked)
        if onChanged then
            function button:OnChange(val)
                onChanged(self, val == 1)
            end
        end
        return button
    end)
    return self, result
end

-- Hides the menu
function CONTEXT:Hide()
    local openmenu = self:GetOpenSubMenu()
    if openmenu then
        openmenu:Hide()
    end
    self:SetVisible(false)
    self:SetOpenSubMenu(nil)
end

-- Opens a submenu
-- @param item (Panel) The item that triggered the submenu
-- @param menu (CONTEXT) The submenu to open
function CONTEXT:OpenSubMenu(item, menu)
    -- Close the currently open submenu if it exists and does not match the new one
    local openmenu = self:GetOpenSubMenu()
    if _IsValid(openmenu) then
        if (openmenu == menu) then
            return
        end
        self:CloseSubMenu(openmenu)
    end

    -- Check if the menu is valid
    if (not _IsValid(menu) or _type(menu.Open) ~= 'function') then
        return
    end

    -- Anchor the submenu to the actual row and choose the side with enough
    -- room. Popup panels are screen-positioned, including when opened in a
    -- modal frame.
    local itemLeft, y = item:LocalToScreen(0, 0)
    local itemRight = itemLeft + item:GetWide()
    local menuWidth = menu:GetWide()
    local leftBound, rightBound = 1, _ScrW()
    local modalParent = self.PopupModalParent
    if _IsValid(modalParent) then
        local modalLeft = modalParent:LocalToScreen(0, 0)
        leftBound = _max(leftBound, modalLeft)
        rightBound = _min(rightBound, modalLeft + modalParent:GetWide())
    end

    local rightX = itemRight + 4
    local leftX = itemLeft - menuWidth - 4
    local x
    if (rightX + menuWidth <= rightBound) then
        x = rightX
    elseif (leftX >= leftBound) then
        x = leftX
    else
        x = _max(leftBound, _min(rightX, rightBound - menuWidth))
    end
    menu.PopupModalParent = self.PopupModalParent
    menu:Open(x, y, false, item)
    self:SetOpenSubMenu(menu)
end

-- Closes a submenu
-- @param menu (CONTEXT) The submenu to close
function CONTEXT:CloseSubMenu(menu)
    if _IsValid(menu) then
        menu:Hide()
        self:SetOpenSubMenu(nil)
    end
end

-- Draws the panel
-- @param w (number) The width of the panel
-- @param h (number) The height of the panel
function CONTEXT:Paint(w, h)
    DanLib.DrawShadow:Begin()
    local x, y = self:LocalToScreen()
    DUtils:DrawRoundedBox(x, y, w, h, DBase:Theme('dmenu'))
    DanLib.DrawShadow:End(1, 1, 1, 255, 0, 0, false)
end

-- Arranges elements in the panel
-- @param w (number) The width of the panel
-- @param h (number) The height of the panel
function CONTEXT:PerformLayout(w, h)
    if self._Virtualized then
        self:PerformVirtualOptionsLayout()
        return
    end

    local minWidth = self:GetMinimumWidth()
    local maxHeight = self:GetMaxHeight()
    local totalHeight = 0
    local canvas = self.ScrollPanel:GetCanvas()
    local children = canvas:GetChildren()
    for _, v in ipairs(children) do
        if (v.PerformLayout == MenuItemPerformLayout) then
            local hasLeadingContent = v.MenuIcon or v.IsMenuCheckbox
            local textInset = hasLeadingContent and TEXT_INSET_LEADING_COLUMN or TEXT_INSET_DEFAULT
            SetMenuTextInset(v, textInset)
        end
        v:InvalidateLayout(true)
        minWidth = _max(minWidth, v:GetWide())
    end

    self:SetWide(minWidth)

    for _, v in ipairs(children) do
        v:SetWide(minWidth)
        v:SetPos(0, totalHeight)
        -- Menu rows have a fixed height and SetWide already queues their layout.
        -- Keep the immediate pass for custom panels whose height can depend on width.
        if (v.PerformLayout ~= MenuItemPerformLayout) then
            v:InvalidateLayout(true)
        end
        totalHeight = totalHeight + v:GetTall()
    end

    totalHeight = _min(totalHeight + 8, maxHeight)
    self:SetTall(totalHeight)
    -- Ensure scroll panel layout is updated after parent sizing
    self.ScrollPanel:InvalidateLayout(true)
end

-- Opens the menu
-- @param x (number) The x-coordinate to open the menu at
-- @param y (number) The y-coordinate to open the menu at
-- @param skipAnimation (boolean) Kept for compatibility with Derma menu callers
-- @param owner (Panel) Control that opened a manually positioned dropdown
function CONTEXT:Open(x, y, skipAnimation, owner)
    RegisterDermaMenuForClose(self)

    local manual = x and y
    x = x or gui.MouseX()
    y = y or gui.MouseY()

    self:InvalidateLayout(true)

    local w, h = self:GetWide(), self:GetTall()
    self:SetSize(w, h)

    -- Adjust coordinates to fit within screen boundaries
    if (y + h > _ScrH()) then
        if (manual and _IsValid(owner)) then
            local _, ownerTop = owner:LocalToScreen(0, 0)
            y = ownerTop - h - 2
        else
            y = manual and (_ScrH() - h) or (y - h)
        end
    end

    if (x + w > _ScrW()) then
        if (manual and _IsValid(owner)) then
            local ownerLeft = owner:LocalToScreen(0, 0)
            x = ownerLeft - w - 2
        else
            x = manual and (_ScrW() - w) or (x - w)
        end
    end

    y = _max(y, 1)
    x = _max(x, 1)

    -- Context menus are screen-space popups attached to the world panel.
    -- Keep them inside the modal owner without converting their position to
    -- the owner's local coordinate system (DrawOnTop panels use screen space).
    local modalParent = self.PopupModalParent
    if (not _IsValid(modalParent) and _IsValid(owner)) then
        modalParent = owner
    end
    while _IsValid(modalParent) do
        if modalParent:IsModal() then
            break
        end
        modalParent = modalParent:GetParent()
    end

    if _IsValid(modalParent) then
        local modalX, modalY = modalParent:LocalToScreen(0, 0)
        x = _max(modalX + 1, _min(x, modalX + modalParent:GetWide() - w - 1))
        y = _max(modalY + 1, _min(y, modalY + modalParent:GetTall() - h - 1))
        self.PopupModalParent = modalParent
    end

    self:SetPos(x, y)
    self:MakePopup()
    self:SetVisible(true)
    self:SetKeyboardInputEnabled(true)
end

CONTEXT:SetBase('DPanel')
CONTEXT:Register('DanLib.UI.ContextMenu')

-- Creates a UI context menu
-- @param parent (Panel|nil) Optional modal owner used to keep the popup within its frame
-- @return context (PANEL) The created context menu
function DBase:UIContextMenu(parent)
    parent = _IsValid(parent) and parent or nil
    local context = DCustomUtils(vgui.GetWorldPanel(), 'DanLib.UI.ContextMenu')
    context.PopupModalParent = _IsValid(parent) and parent:IsModal() and parent or nil
    -- Keep Open available on instances created through older/custom VGUI
    -- registration paths as well as the currently registered class.
    context.Open = CONTEXT.Open
    return context
end
