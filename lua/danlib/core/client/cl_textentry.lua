/***
 *   @addon         DanLib
 *   @component     UI TextEntry
 *   @license       MIT License
 *   @version       1.8.8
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



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DTable = DanLib.Table
local INPUT = DanLib.UiPanel()
local DCustomUtils = DanLib.CustomUtils.Create

local _IsValid = IsValid
local _Clamp = math.Clamp
local _utf8len = utf8.len
local _ColorAlpha = ColorAlpha
local _SimpleText = draw.SimpleText
local _istable = istable
local _tostring = tostring
local _isfunction = isfunction
local _sub = string.sub
local _unpack = unpack
local _Color = Color
local _PanelMeta = DanLib.MetaPanel
local _abs = math.abs
local _max = math.max
local _min = math.min

local MIN_HIGHLIGHT_ALPHA = 200
local MIN_HIGHLIGHT_CONTRAST = 90
local TEXT_ENTRY_PADDING = 7
local TEXT_ENTRY_VERTICAL_PADDING = 6
local COUNTER_FONT = 'danlib_font_16'
local COUNTER_DISPLAY_MAX = 9999
local COUNTER_RIGHT_PADDING = TEXT_ENTRY_PADDING
local COUNTER_TEXT_PADDING = 2
local MULTILINE_SCROLLBAR_HIT_WIDTH = 12
local MULTILINE_SCROLLBAR_THUMB_WIDTH = 4

local function _normalizeHighlightColor(color)
    local backgroundColor = DBase:Theme('decor_elements')
    local fallbackColor = DBase:Theme('decor')

    color = color or fallbackColor

    local contrast = _abs(color.r - backgroundColor.r) + _abs(color.g - backgroundColor.g) + _abs(color.b - backgroundColor.b)
    if (contrast < MIN_HIGHLIGHT_CONTRAST) then
        color = fallbackColor
    end

    local alpha = color.a or 255
    if (alpha < MIN_HIGHLIGHT_ALPHA) then
        return _Color(color.r, color.g, color.b, MIN_HIGHLIGHT_ALPHA)
    end

    return color
end

local function _getCounterRemaining(input)
    return input.max - (_utf8len(input:GetValue()) or 0)
end

local function _getCounterDisplay(remaining)
    if (remaining > COUNTER_DISPLAY_MAX) then
        return _tostring(COUNTER_DISPLAY_MAX) .. '+'
    end
    return _tostring(remaining)
end

local function _getCounterWidth(value)
    return DUtils:GetTextSize(_tostring(value), COUNTER_FONT)
end

local function _getCounterGap()
    local gap = DUtils:GetTextSize(' ', COUNTER_FONT)
    if (gap <= 0) then
        gap = DUtils:GetTextSize('0', COUNTER_FONT) * 0.25
    end

    return _max(1, gap)
end

local function _getCounterReserve(input)
    if (not input.max) then
        return 0
    end

    return _getCounterWidth(_getCounterDisplay(_getCounterRemaining(input))) + _getCounterGap() + COUNTER_RIGHT_PADDING
end

local function _invalidateCounterLayout(input)
    if (not input.max) then
        return
    end

    local counterReserve = _getCounterReserve(input)
    if (input._counterReserveWidth ~= counterReserve) then
        input._counterReserveWidth = counterReserve
        input:InvalidateLayout()
    end
end

local function _getUtf8Character(text, byteIndex)
    local firstByte = string.byte(text, byteIndex)
    if (not firstByte) then
        return nil, byteIndex
    end

    local byteLength = 1
    if (firstByte >= 240) then
        byteLength = 4
    elseif (firstByte >= 224) then
        byteLength = 3
    elseif (firstByte >= 192) then
        byteLength = 2
    end

    return _sub(text, byteIndex, byteIndex + byteLength - 1), byteIndex + byteLength
end

-- Estimate wrapped rows using the same font metrics as the text entry.
-- Character-aware wrapping avoids breaking UTF-8 text while sizing the canvas.
local function _measureMultilineText(input, maxWidth, text, font)
    local textEntry = input.textEntry
    local fontHeight = DUtils:TextSize('Ag', font).h
    fontHeight = _max(1, fontHeight or 0)
    -- Keep the line advance slightly above the glyph height while calculating
    -- the final row from its glyphs, avoiding both native clipping and a blank row.
    local lineHeight = fontHeight + 1
    local textInsetX, textInsetY = 0, 0
    if _isfunction(textEntry.GetTextInset) then
        textInsetX, textInsetY = textEntry:GetTextInset()
    end
    maxWidth = _max(1, maxWidth - (textInsetX or 0) * 2)

    local characters = { }
    local byteIndex = 1
    while (byteIndex <= #text) do
        local character
        character, byteIndex = _getUtf8Character(text, byteIndex)
        characters[#characters + 1] = character
    end

    local lineCount = 1
    local lineText = ''
    local lineWidth = 0
    local caretLines = { [0] = 1 }
    local charIndex = 1

    while (charIndex <= #characters) do
        local character = characters[charIndex]

        if (character == '\n') then
            lineCount = lineCount + 1
            lineText = ''
            lineWidth = 0
            caretLines[charIndex] = lineCount
            charIndex = charIndex + 1
        elseif (character == '\r') then
            caretLines[charIndex] = lineCount
            charIndex = charIndex + 1
        elseif (character == ' ' or character == '\t') then
            local displayCharacter = (character == '\t') and '    ' or character
            local candidate = lineText .. displayCharacter
            local candidateWidth = DUtils:TextSize(candidate, font).w
            if (lineWidth == 0 or candidateWidth <= maxWidth) then
                lineText = candidate
                lineWidth = candidateWidth
            end
            caretLines[charIndex] = lineCount
            charIndex = charIndex + 1
        else
            local wordEnd = charIndex
            while (wordEnd <= #characters) do
                local wordCharacter = characters[wordEnd]
                if (wordCharacter == '\n' or wordCharacter == '\r' or wordCharacter == ' ' or wordCharacter == '\t') then
                    break
                end
                wordEnd = wordEnd + 1
            end

            local word = DTable:Concat(characters, '', charIndex, wordEnd - 1)
            local wordWidth = DUtils:TextSize(word, font).w
            if (lineWidth > 0 and lineWidth + wordWidth > maxWidth) then
                lineCount = lineCount + 1
                lineText = ''
                lineWidth = 0
            end

            while (charIndex < wordEnd) do
                local wordCharacter = characters[charIndex]
                local candidate = lineText .. wordCharacter
                local candidateWidth = DUtils:TextSize(candidate, font).w

                if (lineWidth > 0 and candidateWidth > maxWidth) then
                    lineCount = lineCount + 1
                    lineText = wordCharacter
                    lineWidth = DUtils:TextSize(wordCharacter, font).w
                else
                    lineText = candidate
                    lineWidth = candidateWidth
                end

                caretLines[charIndex] = lineCount
                charIndex = charIndex + 1
            end
        end
    end

    return {
        lineCount = lineCount,
        lineHeight = lineHeight,
        topInset = textInsetY or 0,
        caretLines = caretLines,
        height = _max(1, (lineCount - 1) * lineHeight + fontHeight + (textInsetY or 0) + 1)
    }
end

local function _styleMultilineScrollBar(input)
    if (not _IsValid(input.multilineScroll)) then
        return
    end

    local scrollbar = input.multilineScroll:GetVBar()
    if (not _IsValid(scrollbar)) then
        return
    end

    local mouseEnabled = input._danlibEnabled ~= false
    scrollbar:SetMouseInputEnabled(mouseEnabled)
    scrollbar:SetCursor('hand')

    if (scrollbar:GetWide() ~= MULTILINE_SCROLLBAR_HIT_WIDTH) then
        input.multilineScroll:ShowScrollBar(MULTILINE_SCROLLBAR_HIT_WIDTH)
    end

    local grip = scrollbar.btnGrip
    if _IsValid(grip) then
        grip:SetCursor('hand')
        grip:SetMouseInputEnabled(mouseEnabled)

        if not grip._DanLibTextEntryGripStyled then
            grip._DanLibTextEntryGripStyled = true
            grip.Paint = function(sl, w, h)
                local color = (sl:IsHovered() or sl.Depressed) and DBase:Theme('decor') or DBase:Theme('scroll_dark', 180)
                local thumbWidth = _min(w, MULTILINE_SCROLLBAR_THUMB_WIDTH)
                DUtils:DrawRoundedBox((w - thumbWidth) * 0.5, 0, thumbWidth, h, color)
            end
        end
    end

end

-- Keep the visible text canvas locked to the scrollbar's actual offset.
local function _syncMultilineCanvas(input)
    if (not input._multiline or not _IsValid(input.multilineScroll)) then
        return
    end

    local scroll = input.multilineScroll
    local canvas = scroll:GetCanvas()
    local scrollbar = scroll:GetVBar()
    if (not _IsValid(canvas) or not _IsValid(scrollbar)) then
        return
    end

    local canvasY = -scrollbar:GetScroll()
    if (canvas:GetX() ~= 0 or canvas:GetY() ~= canvasY) then
        canvas:SetPos(0, canvasY)
    end
end

local function _updateMultilineContent(input)
    if (not input._multiline or not _IsValid(input.textEntry) or not _IsValid(input.multilineScroll)) then
        return
    end

    local scroll = input.multilineScroll
    local canvas = scroll:GetCanvas()
    if (not _IsValid(canvas)) then
        return
    end

    if (input.textEntry:GetParent() ~= canvas) then
        scroll:AddItem(input.textEntry)
    end

    local textWide = _max(1, scroll:GetWide() - MULTILINE_SCROLLBAR_HIT_WIDTH)
    local text = input.textEntry:GetText() or ''
    local font = input.textEntry:GetFont() or 'danlib_font_16'
    local layout = input._multilineTextLayout
    local layoutChanged = (not layout or layout.text ~= text or layout.font ~= font or layout.width ~= textWide)

    if layoutChanged then
        layout = _measureMultilineText(input, textWide, text, font)
        layout.text = text
        layout.font = font
        layout.width = textWide
        input._multilineTextLayout = layout
        input._lastCaretPosition = nil
    end

    local entryTall = _max(scroll:GetTall(), layout.height)
    local sizeChanged = (input.textEntry:GetX() ~= 0 or input.textEntry:GetY() ~= 0 or input.textEntry:GetWide() ~= textWide or input.textEntry:GetTall() ~= entryTall)
    if sizeChanged then
        input.textEntry:SetPos(0, 0)
        input.textEntry:SetSize(textWide, entryTall)
    end

    if layoutChanged or sizeChanged then
        scroll:InvalidateLayout(true)
        scroll:PerformLayout()
    end

    if (input._multilineLastViewportTall ~= scroll:GetTall()) then
        input._multilineLastViewportTall = scroll:GetTall()
        input._lastCaretPosition = nil
    end

    local maxScroll = _max(0, canvas:GetTall() - scroll:GetTall())
    if (scroll:GetScrollPosition() > maxScroll) then
        scroll:SetScrollPosition(maxScroll)
    end

    local mouseEnabled = input._danlibEnabled ~= false
    scroll:SetMouseInputEnabled(mouseEnabled)
    local scrollbar = scroll:GetVBar()
    if _IsValid(scrollbar) then
        scrollbar:SetMouseInputEnabled(mouseEnabled)
        if _IsValid(scrollbar.btnGrip) then
            scrollbar.btnGrip:SetMouseInputEnabled(mouseEnabled)
        end
    end
end

local function _keepMultilineCaretVisible(input)
    local textEntry = input.textEntry
    local scroll = input.multilineScroll
    local layout = input._multilineTextLayout
    if (not _IsValid(textEntry) or not _IsValid(scroll) or not layout) then
        return
    end

    local caretPosition = textEntry:GetCaretPos() or 0
    local line = layout.caretLines[caretPosition] or layout.lineCount
    local caretY = layout.topInset + (line - 1) * layout.lineHeight
    local scrollY = scroll:GetScrollPosition()
    local viewportHeight = scroll:GetTall()

    if (caretY < scrollY) then
        scroll:SetScrollPosition(caretY)
    elseif (caretY + layout.lineHeight > scrollY + viewportHeight) then
        scroll:SetScrollPosition(caretY + layout.lineHeight - viewportHeight)
    end
end

-- Initialises the text field with default settings.
function INPUT:Init()
    self.textEntry = DCustomUtils(self, 'DTextEntry')
    self.textEntry:Dock(NODOCK)
    self._danlibEnabled = true
    self._multiline = false
    self.highlightColor = _normalizeHighlightColor(DBase:Theme('secondary', MIN_HIGHLIGHT_ALPHA))

    if _isfunction(self.textEntry.SetDrawLanguageID) then
        self.textEntry:SetDrawLanguageID(false)
    end

    if _isfunction(self.textEntry.SetVerticalScrollbarEnabled) then
        self.textEntry:SetVerticalScrollbarEnabled(false)
    end

    self.multilineScroll = DCustomUtils(self, 'DanLib.UI.Scroll')
    self.multilineScroll:Dock(NODOCK)
    self.multilineScroll:SetVisible(false)
    self.multilineScroll:SetMouseInputEnabled(false)
    self.multilineScroll:SetShowNavButtons(false)
    self.multilineScroll:SetOverlayScrollBar(true, MULTILINE_SCROLLBAR_HIT_WIDTH)
    self.multilineScroll:ShowScrollBar(MULTILINE_SCROLLBAR_HIT_WIDTH)
    if _IsValid(self.multilineScroll.navContainer) then
        self.multilineScroll.navContainer:SetVisible(false)
        self.multilineScroll.navContainer:SetMouseInputEnabled(false)
    end
    _styleMultilineScrollBar(self)

    self.textEntry:SetFont('danlib_font_16')
    self.textEntry:SetText('')
    self.textEntry:SetTextColor(_Color(255, 255, 255, 20))
    self.textEntry:SetCursorColor(_Color(255, 255, 255))
    self.textEntry:SetHighlightColor(self.highlightColor)
    self.textEntry:SetPaintBackground(false)
    self.textEntry:SetPaintBorderEnabled(false)
    self.textEntry.backTextColor = DBase:Theme('text', 100)

    -- Keep the standard DTextEntry skin renderer so native text selection is drawn.
    self.textEntry:ApplyEvent(nil, function(sl, w, h)
        local enabled = self:IsEnabled()
        local textColor = enabled and DBase:Theme('text', 100 + (self.alpha or 0)) or DBase:Theme('text', 55)

        sl:SetTextColor(textColor)
        derma.SkinHook('Paint', 'TextEntry', sl, w, h)

        if (not sl:IsEditing() and sl:GetText() == '') then
            local placeholderColor = sl.backTextColor
            if (not enabled) then
                placeholderColor = _ColorAlpha(placeholderColor, 55)
            end

            local placeholderX, placeholderY = 0, h / 2
            local placeholderAlignY = TEXT_ALIGN_CENTER
            if self._multiline then
                local insetX, insetY = 0, 0
                if _isfunction(sl.GetTextInset) then
                    insetX, insetY = sl:GetTextInset()
                end

                placeholderX = insetX or 0
                placeholderY = insetY or 0
                placeholderAlignY = TEXT_ALIGN_TOP
            end

            _SimpleText(sl.backText or '', sl:GetFont(), placeholderX, placeholderY, placeholderColor, TEXT_ALIGN_LEFT, placeholderAlignY)
        end

        return false
    end)

    -- Forward inner events to the outer INPUT panel.
    self.textEntry:ApplyEvent('OnChange', function()
        if self._multiline then
            _updateMultilineContent(self)
        end

        _invalidateCounterLayout(self)

        if self.OnChange then
            self:OnChange(self:GetValue())
        end
    end)

    self.textEntry:ApplyEvent('OnEnter', function()
        if self.OnEnter then
            self:OnEnter(self:GetValue())
        end
    end)

    self.textEntry:ApplyEvent('OnGetFocus', function()
        if self.OnGetFocus then
            self:OnGetFocus()
        end
    end)

    self.textEntry:ApplyEvent('OnLoseFocus', function()
        if self.OnLoseFocus then
            self:OnLoseFocus()
        end
    end)

    local originalOnMouseWheeled = self.textEntry.OnMouseWheeled
    self.textEntry.OnMouseWheeled = function(sl, delta)
        if (self._multiline and _IsValid(self.multilineScroll)) then
            return self.multilineScroll:OnMouseWheeled(delta)
        end

        if originalOnMouseWheeled then
            return originalOnMouseWheeled(sl, delta)
        end

        return false
    end

    self.textEntry:ApplyEvent('Think', function(sl)
        if (not self._multiline) then
            return
        end

        _syncMultilineCanvas(self)
        if (not sl:IsEditing()) then
            return
        end

        local caretPosition = sl:GetCaretPos() or 0
        if (caretPosition ~= self._lastCaretPosition) then
            self._lastCaretPosition = caretPosition
            _keepMultilineCaretVisible(self)
        end
    end)
end

function INPUT:UpdateCursor(enabled)
    if (enabled == nil) then
        enabled = self:IsEnabled()
    end

    local wrapperCursor = enabled and 'arrow' or 'no'
    -- Keep the wrapper mouse-aware while disabled so it can still display
    -- the prohibited cursor. The inner text entry stops receiving input.
    self:SetMouseInputEnabled(true)
    self:SetCursor(wrapperCursor)

    if _IsValid(self.textEntry) then
        self.textEntry:SetCursor(enabled and 'ibeam' or 'no')
        self.textEntry:SetMouseInputEnabled(enabled)
    end

    if _IsValid(self.multilineScroll) then
        self.multilineScroll:SetMouseInputEnabled(enabled)
        local scrollbar = self.multilineScroll:GetVBar()
        if _IsValid(scrollbar) then
            scrollbar:SetMouseInputEnabled(enabled)
            if _IsValid(scrollbar.btnGrip) then
                scrollbar.btnGrip:SetMouseInputEnabled(enabled)
            end
        end
    end

    return self
end

--- Sets an optional icon to display on the left side of the field.
-- @param strIcon (string): Icon material key.
-- @param iSize (number): Icon size in pixels (default 16).
-- @return self
function INPUT:SetIcon(strIcon, iSize)
    if _IsValid(self.icon) then
        self.icon:Remove()
    end

    self.icon = DCustomUtils(self)
    self.icon:SetMouseInputEnabled(false)
    self.icon.size = iSize or 16

    self.icon:ApplyEvent(nil, function(sl, w, h)
        local alpha = self:IsEnabled() and 150 or 65
        DUtils:DrawIconOrMaterial(w * 0.5 - sl.size * 0.5, h * 0.5 - sl.size * 0.5, sl.size, strIcon, DBase:Theme('mat', alpha))
    end)

    self.textInsetLeft = 30
    self:InvalidateLayout()
    return self
end

-- Lays out the text entry, multiline viewport, and optional icon.
function INPUT:PerformLayout(w, h)
    w = w or self:GetWide()
    h = h or self:GetTall()

    if _IsValid(self.textEntry) then
        local leftPadding = self.textInsetLeft or TEXT_ENTRY_PADDING
        local rightPadding = self.max and COUNTER_TEXT_PADDING or TEXT_ENTRY_PADDING
        local verticalPadding = self._multiline and TEXT_ENTRY_VERTICAL_PADDING or TEXT_ENTRY_PADDING
        local counterReserve = _getCounterReserve(self)
        self._counterReserveWidth = counterReserve
        local entryWide = _max(1, w - leftPadding - rightPadding - counterReserve)
        local entryTall = _max(1, h - verticalPadding * 2)

        if (self._multiline and _IsValid(self.multilineScroll)) then
            local canvas = self.multilineScroll:GetCanvas()
            if (_IsValid(canvas) and self.textEntry:GetParent() ~= canvas) then
                self.multilineScroll:AddItem(self.textEntry)
            end

            self.multilineScroll:SetVisible(true)
            self.multilineScroll:SetMouseInputEnabled(self._danlibEnabled ~= false)
            self.multilineScroll:SetPos(leftPadding, verticalPadding)
            self.multilineScroll:SetSize(entryWide, entryTall)
            _styleMultilineScrollBar(self)
            _updateMultilineContent(self)
        else
            if (self.textEntry:GetParent() ~= self) then
                self.textEntry:SetParent(self)
            end

            if _IsValid(self.multilineScroll) then
                self.multilineScroll:SetVisible(false)
                self.multilineScroll:SetMouseInputEnabled(false)
            end

            self.textEntry:SetPos(leftPadding, verticalPadding)
            self.textEntry:SetSize(entryWide, entryTall)
        end
    end

    if _IsValid(self.icon) then
        self.icon:SetPos(5, 5)
        self.icon:SetSize(h - 10, h - 10)
    end
end

-- Paints the text field background, border, and optional character counter.
function INPUT:Paint(w, h)
    local enabled = self:IsEnabled()
    local is_editing = enabled and self.textEntry:IsEditing()
    local alpha = enabled and 255 or 105

    self:ApplyAlpha(0.1, 155, false, false, is_editing, 155)
    self.hoverPercent = is_editing and _Clamp((self.hoverPercent or 0) + 5, 0, 100) or _Clamp((self.hoverPercent or 0) - 5, 0, 100)

    local hp = self.hoverPercent / 100
    DUtils:DrawRoundedBox(0, 0, w, h, _ColorAlpha(DBase:Theme('decor_elements'), alpha))
    self:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, _ColorAlpha(DBase:Theme('frame'), alpha))

    -- The disabled state keeps the neutral frame outline. Do not draw the
    -- orange/red active outline while disabled.
    if enabled then
        local borderColor
        if self.verification then
            borderColor = DBase:GetColor('Red', hp * 100)
        else
            borderColor = DBase:Theme('decor', hp * 100)
        end

        self:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, borderColor)
    end

    if self.max then
        local remaining = _getCounterRemaining(self)
        local counterAlpha = enabled and 150 or 65
        local countColor = (remaining <= 0) and DBase:GetColor('Red', counterAlpha) or DBase:Theme('text', counterAlpha)
        _SimpleText(_getCounterDisplay(remaining), COUNTER_FONT, w - COUNTER_RIGHT_PADDING, 10, countColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

function INPUT:RequestFocus()
    if _IsValid(self.textEntry) and self:IsEnabled() then
        return self.textEntry:RequestFocus()
    end
    return false
end

function INPUT:IsEditing()
    return _IsValid(self.textEntry) and self.textEntry:IsEditing() or false
end

function INPUT:OnMouseWheeled(delta)
    if (self._multiline and _IsValid(self.multilineScroll)) then
        return self.multilineScroll:OnMouseWheeled(delta)
    end

    return false
end

function INPUT:SetValue(val)
    if _IsValid(self.textEntry) then
        self.textEntry:SetValue(val)
        if self._multiline then
            _updateMultilineContent(self)
        end
        _invalidateCounterLayout(self)
    end
    return self
end

function INPUT:GetValue()
    if _IsValid(self.textEntry) then
        return self.textEntry:GetValue()
    end
    return ''
end

-- Sets the placeholder text shown when the field is empty.
function INPUT:SetBackText(backText)
    if _IsValid(self.textEntry) then
        self.textEntry.backText = backText
    end
    return self
end

function INPUT:SetPlaceholderText(backText)
    return self:SetBackText(backText)
end

function INPUT:SetBackColor(color)
    self.backColor = color
    return self
end

function INPUT:SetHighlightColor(color)
    self.highlightColor = _normalizeHighlightColor(color)

    if _IsValid(self.textEntry) then
        self.textEntry:SetHighlightColor(self.highlightColor)
    end

    return self
end

function INPUT:SetTextColor(color)
    if _IsValid(self.textEntry) then
        self.textEntry:SetTextColor(color)
    end
    return self
end

function INPUT:SetCursorColor(color)
    if _IsValid(self.textEntry) then
        self.textEntry:SetCursorColor(color)
    end
    return self
end

function INPUT:SetFont(font)
    if _IsValid(self.textEntry) then
        self.textEntry:SetFont(font)
        if self._multiline then
            _updateMultilineContent(self)
        end
    end
    return self
end

function INPUT:SetEnabled(enabled)
    enabled = enabled == true

    if (self._danlibEnabled == enabled) then
        return self
    end
    self._danlibEnabled = enabled

    _PanelMeta.SetEnabled(self, enabled)

    if _IsValid(self.textEntry) then
        if (not enabled and self.textEntry:IsEditing()) then
            self.textEntry:KillFocus()
        end

        self.textEntry:SetEnabled(enabled)
        self.textEntry:SetKeyboardInputEnabled(enabled)
    end

    self:UpdateCursor(enabled)
    return self
end

function INPUT:SetMultiline(enabled)
    self._multiline = (enabled == true)
    if _IsValid(self.textEntry) then
        self.textEntry:SetMultiline(self._multiline)
        if _isfunction(self.textEntry.SetVerticalScrollbarEnabled) then
            -- Use our own scroll viewport; the engine scrollbar cannot be
            -- styled per text entry and adds its own arrow buttons.
            self.textEntry:SetVerticalScrollbarEnabled(false)
        end

        if (self._multiline and _IsValid(self.multilineScroll)) then
            self.multilineScroll:SetVisible(true)
            self.multilineScroll:SetMouseInputEnabled(self._danlibEnabled ~= false)
            self.multilineScroll:SetScrollPosition(0)
            self.multilineScroll:AddItem(self.textEntry)
        elseif _IsValid(self.multilineScroll) then
            self.multilineScroll:SetVisible(false)
            self.multilineScroll:SetMouseInputEnabled(false)
            self.multilineScroll:SetScrollPosition(0)
            self.textEntry:SetParent(self)
        end
    end
    self:InvalidateLayout()
    return self
end

function INPUT:SetUpdateOnType(enabled)
    if _IsValid(self.textEntry) then
        self.textEntry:SetUpdateOnType(enabled)
    end
    return self
end

-- Highlights the border red when true.
function INPUT:SetVerification(verification)
    self.verification = verification
    return self
end

function INPUT:DisableShadows(distance, noClip, iteration)
    -- self:ApplyShadow(distance or 10, noClip or false, iteration or 5)
    return self
end

-- Limits input length and shows a live counter in the top-right corner.
function INPUT:SetMaxChar(max)
    self.max = max
    self._counterReserveWidth = nil

    if _IsValid(self.textEntry) then
        self.textEntry.AllowInput = function(sl, char)
            local currentLen = _utf8len(sl:GetValue()) or 0
            if (currentLen >= max and char ~= nil and char ~= '') then
                return true
            end
            return false
        end
    end

    self:InvalidateLayout()
    return self
end

function INPUT:OnChange()

end

function INPUT:OnEnter()

end

function INPUT:OnGetFocus()

end

function INPUT:OnLoseFocus()

end

INPUT:Register('DanLib.UI.Input')



--- Creates a DanLib.UI.Input.
-- Accepts an options table and preserves the legacy (parent, icon, iconSize) signature.
-- @param parent (Panel): Parent panel.
-- @param options (table|string): Input options or a legacy icon material.
-- @param iSize (number): Legacy icon size.
-- @return DanLib.UI.Input
function DBase.CreateTextEntry(parent, options, iSize)
    parent = _IsValid(parent) and parent or nil
    local legacyIcon
    if (not _istable(options)) then
        legacyIcon = options
        options = { }
    end

    local entry = DCustomUtils(parent, 'DanLib.UI.Input')

    local icon = options.icon or legacyIcon
    local iconSize = options.iconSize or iSize
    if _istable(icon) then
        iconSize = icon[2] or iconSize
        icon = icon[1]
    end

    if icon then
        entry:SetIcon(icon, iconSize)
    end

    if (options.placeholder ~= nil) then
        entry:SetPlaceholderText(options.placeholder)
    elseif (options.backText ~= nil) then
        entry:SetBackText(options.backText)
    end

    if (options.value ~= nil) then
        entry:SetValue(options.value)
    end

    if (options.font ~= nil) then
        entry:SetFont(options.font)
    end

    if (options.maxChar ~= nil) then
        entry:SetMaxChar(options.maxChar)
    end

    if (options.multiline ~= nil) then
        entry:SetMultiline(options.multiline)
    end

    if (options.updateOnType ~= nil) then
        entry:SetUpdateOnType(options.updateOnType)
    end

    if (options.verification ~= nil) then
        entry:SetVerification(options.verification)
    end

    if (options.textColor ~= nil) then
        entry:SetTextColor(options.textColor)
    end

    if (options.cursorColor ~= nil) then
        entry:SetCursorColor(options.cursorColor)
    end

    if (options.highlightColor ~= nil) then
        entry:SetHighlightColor(options.highlightColor)
    end

    local function _normalizeOption(option)
        return _istable(option) and option or { option }
    end

    if (options.dock ~= nil) then
        local dock = _normalizeOption(options.dock)
        if dock[1] then
            entry:Pin(dock[1], dock[2] or 0)
        end
    end

    if (options.dock_indent ~= nil) then
        local indent = _normalizeOption(options.dock_indent)
        entry:PinMargin(indent[1] or FILL, indent[2] or 0, indent[3] or 0, indent[4] or 0, indent[5] or 0)
    end

    if (options.pos ~= nil) then
        entry:SetPos(_unpack(options.pos))
    end

    if (options.size ~= nil) then
        entry:SetSize(_unpack(options.size))
    end

    if (options.wide ~= nil) then
        entry:SetWide(options.wide)
    end

    if (options.tall ~= nil) then
        entry:SetTall(options.tall)
    end

    if _isfunction(options.onChange) then
        entry.OnChange = options.onChange
    end

    if _isfunction(options.onEnter) then
        entry.OnEnter = options.onEnter
    end

    if _isfunction(options.onGetFocus) then
        entry.OnGetFocus = options.onGetFocus
    end

    if _isfunction(options.onLoseFocus) then
        entry.OnLoseFocus = options.onLoseFocus
    end

    if (options.enabled ~= nil) then
        entry:SetEnabled(options.enabled)
    end

    return entry
end
