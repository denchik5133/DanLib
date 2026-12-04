/***
 *   @addon         DanLib
 *   @component     UI NumberWang
 *   @license       MIT License
 *   @version       1.0.2
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DTimer = DanLib.Timer
local DCustomUtils = DanLib.CustomUtils.Create
local NUMBERWANG = DanLib.UiPanel()

local _type = type
local _Color = Color
local _max = math.max
local _min = math.min
local _unpack = unpack
local _IsValid = IsValid
local _abs = math.abs
local _floor = math.floor
local _ceil = math.ceil
local _Clamp = math.Clamp
local _tonumber = tonumber
local _log = math.log
local _RealTime = RealTime
local _SimpleText = draw.SimpleText
local _RoundedBox = draw.RoundedBox
local _ColorAlpha = ColorAlpha
local DISABLED_COLOR_FACTOR = 0.65
local MIN_HIGHLIGHT_ALPHA = 200
local MIN_HIGHLIGHT_CONTRAST = 90
local TEXT_HIT_PADDING = 8
local VALUE_ANIMATION_DURATION = 0.10
local DIGIT_TEXT = { '0', '1', '2', '3', '4', '5', '6', '7', '8', '9' }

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

local function _dimColor(color)
    return _Color(color.r, color.g, color.b, _floor((color.a or 255) * DISABLED_COLOR_FACTOR))
end

local function _getTransparentColor(color)
    return _Color(color.r, color.g, color.b, 0)
end

local function _setPaintTextColor(entry, r, g, b, a)
    local cachedColor = entry._danlibPaintTextColor
    if (not cachedColor or cachedColor.r ~= r or cachedColor.g ~= g or cachedColor.b ~= b or cachedColor.a ~= a) then
        cachedColor = _Color(r, g, b, a)
        entry._danlibPaintTextColor = cachedColor
    end

    local currentColor = entry:GetTextColor()
    if (not currentColor or currentColor.r ~= r or currentColor.g ~= g or currentColor.b ~= b or currentColor.a ~= a) then
        entry:SetTextColor(cachedColor)
    end
end

local function _getValueAnimationDuration(previousValue, currentValue)
    local difference = _abs(currentValue - previousValue)
    if (difference <= 1) then
        return VALUE_ANIMATION_DURATION
    end

    return _min(0.24, VALUE_ANIMATION_DURATION + _log(difference) * 0.02)
end

local function _buildDigitSlots(previousText, currentText, font, direction)
    local previousLength = #previousText
    local currentLength = #currentText
    local slotCount = currentLength
    local slots = { }
    local totalWidth = 0

    for i = 1, slotCount do
        local previousIndex = previousLength - slotCount + i
        local currentIndex = i
        local previousChar = (previousIndex > 0) and previousText:sub(previousIndex, previousIndex) or ' '
        local currentChar = (currentIndex > 0) and currentText:sub(currentIndex, currentIndex) or ' '
        local previousDigit = _tonumber(previousChar)
        local currentDigit = _tonumber(currentChar)
        local steps = 0

        if (previousDigit and currentDigit and previousDigit ~= currentDigit) then
            if (direction > 0) then
                steps = (currentDigit - previousDigit) % 10
            else
                steps = (previousDigit - currentDigit) % 10
            end
        elseif (previousChar ~= currentChar) then
            steps = 1
        end

        local previousWidth = 0
        if (previousIndex > 0) then
            local previousPrefixWidth = DUtils:TextSize(previousText:sub(1, previousIndex), font).w
            local previousBeforeWidth = (previousIndex > 1) and DUtils:TextSize(previousText:sub(1, previousIndex - 1), font).w or 0
            previousWidth = _max(0, previousPrefixWidth - previousBeforeWidth)
        end

        local currentWidth = previousWidth
        if (currentIndex > 0) then
            local currentPrefixWidth = DUtils:TextSize(currentText:sub(1, currentIndex), font).w
            local currentBeforeWidth = (currentIndex > 1) and DUtils:TextSize(currentText:sub(1, currentIndex - 1), font).w or 0
            currentWidth = _max(0, currentPrefixWidth - currentBeforeWidth)
        end

        local cellWidth = _max(1, currentWidth)
        slots[i] = {
            previousChar = previousChar,
            currentChar = currentChar,
            previousDigit = previousDigit,
            steps = steps,
            width = cellWidth
        }
        totalWidth = totalWidth + cellWidth
    end

    return slots, totalWidth
end

local function _startValueAnimation(number, previousValue, previousText, currentValue, currentText, allowWhileEditing)
    if (not previousValue or not currentValue or previousValue == currentValue or previousText == '' or currentText == '') then
        return false
    end

    local direction = (currentValue > previousValue) and 1 or -1
    local font = number.numberWang:GetFont()
    local slots, textWidth = _buildDigitSlots(previousText, currentText, font, direction)
    number._danlibValueAnimation = {
        oldText = previousText,
        newText = currentText,
        startTime = _RealTime(),
        duration = _getValueAnimationDuration(previousValue, currentValue),
        direction = direction,
        allowWhileEditing = (allowWhileEditing == true) or number.numberWang:IsEditing(),
        slots = slots,
        textWidth = textWidth
    }
    number:InvalidateLayout()
    return true
end

local function _drawDigitAnimation(animation, progress, font, height, textColor, textX)
    local x = textX or 0
    local centerY = height * 0.5
    local direction = animation.direction

    for i = 1, #animation.slots do
        local slot = animation.slots[i]
        local centerX = x + slot.width * 0.5
        if (slot.steps > 0) then
            local stepPosition = progress * slot.steps
            local completedSteps = _floor(stepPosition)
            local stepProgress = stepPosition - completedSteps
            local oldY = centerY - direction * height * stepProgress
            local newY = centerY + direction * height * (1 - stepProgress)

            if (slot.previousDigit and slot.steps > 0) then
                local currentDigit = (slot.previousDigit + direction * completedSteps) % 10
                local nextDigit = (currentDigit + direction) % 10
                _SimpleText(DIGIT_TEXT[currentDigit + 1], font, centerX, oldY, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                _SimpleText(DIGIT_TEXT[nextDigit + 1], font, centerX, newY, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            else
                if (slot.previousChar ~= ' ') then
                    _SimpleText(slot.previousChar, font, centerX, oldY, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end
                if (slot.currentChar ~= ' ') then
                    _SimpleText(slot.currentChar, font, centerX, newY, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end
            end
        elseif (slot.currentChar ~= ' ') then
            _SimpleText(slot.currentChar, font, centerX, centerY, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        x = x + slot.width
    end
end

local function _setClampedValue(number, value)
    value = _tonumber(value)
    if (not value) then
        return
    end

    local minValue = number._minValue or 0
    local maxValue = number._maxValue or 99999999
    local previousValue = _tonumber(number.numberWang:GetValue()) or number._danlibLastValue
    local previousText = number.numberWang:GetText() or number._danlibLastText or ''
    local boundedValue = _Clamp(value, minValue, maxValue)
    local wasProgrammaticSet = number._danlibProgrammaticSet
    number._danlibProgrammaticSet = true
    number.numberWang:SetValue(boundedValue)
    number._danlibProgrammaticSet = wasProgrammaticSet

    local currentValue = _tonumber(number.numberWang:GetValue()) or boundedValue
    local currentText = number.numberWang:GetText() or ''
    if (not number._danlibSuppressValueAnimation) then
        _startValueAnimation(number, previousValue, previousText, currentValue, currentText, number.numberWang:IsEditing())
    end

    number._danlibLastValue = currentValue
    number._danlibLastText = currentText
end

local function _stepNumber(number, direction)
    local value = _tonumber(number.numberWang:GetValue()) or number._minValue or 0
    local interval = number._stepInterval or 1
    _setClampedValue(number, value + interval * direction)
end

local function _installStepRepeat(number, button, direction)
    local originalMousePressed = button.OnMousePressed
    local originalMouseReleased = button.OnMouseReleased
    local timerName = 'DanLib.NumberWang.Step.' .. tostring(button)

    button:ApplyEvent('DoClick', function(sl)
        if sl._danlibStepRepeated then
            sl._danlibStepRepeated = false
            return
        end

        if sl:GetDisabled() then
            return
        end

        _stepNumber(number, direction)
    end)
    button:ApplyEvent('OnMousePressed', function(sl, code)
        if originalMousePressed then
            originalMousePressed(sl, code)
        end

        if (code ~= MOUSE_LEFT or sl:GetDisabled()) then
            return
        end

        sl._danlibRepeatToken = (sl._danlibRepeatToken or 0) + 1
        local token = sl._danlibRepeatToken

        DTimer:Simple(0.4, function()
            if (not _IsValid(sl) or token ~= sl._danlibRepeatToken or not sl.Depressed or sl:GetDisabled()) then
                return
            end

            sl._danlibStepRepeated = true
            _stepNumber(number, direction)

            DTimer:Create(timerName, 0.075, 0, function()
                if (not _IsValid(sl) or token ~= sl._danlibRepeatToken or not sl.Depressed or sl:GetDisabled()) then
                    DTimer:Remove(timerName)
                    return
                end

                _stepNumber(number, direction)
            end)
        end)
    end)
    button:ApplyEvent('OnMouseReleased', function(sl, code)
        if (originalMouseReleased) then
            originalMouseReleased(sl, code)
        end

        if (code == MOUSE_LEFT) then
            sl._danlibRepeatToken = (sl._danlibRepeatToken or 0) + 1
            sl._danlibStepRepeated = false
            DTimer:Remove(timerName)
        end
    end)
end

local function _paintStepButton(number, label)
    return function(button, w, h)
        local disabled = button:GetDisabled()
        local pressed = button.Depressed and not disabled

        if disabled then
            button.alpha = 0
        elseif pressed then
            button.hoverEndTime = nil
            button.decreaseEndTime = nil
            button.extraEndTime = nil
            button.alpha = 175
        else
            button:ApplyAlpha(0.12, 95, 0.18, 0, false, 175, 0.08)
        end

        local stateAlpha = _floor(button.alpha or 0)
        local accentColor
        if (stateAlpha > 0) then
            local fillAlpha = pressed and _floor(stateAlpha * 0.32) or _floor(stateAlpha * 0.14)
            local radius = _max(2, _floor(_min(w, h) * 0.28))
            accentColor = number.accentColor or DBase:Theme('decor')
            _RoundedBox(6, 0, 0, w, h, _Color(accentColor.r, accentColor.g, accentColor.b, fillAlpha))
        end

        local iconSize = _max(1, _floor(_min(8, _min(w, h) * 0.35)))
        local stroke = _max(1, _floor(iconSize / 4))
        local centerX = _floor(w / 2)
        local centerY = _floor(h / 2)
        local iconColor
        if disabled then
            iconColor = DBase:Theme('text', 80)
        elseif pressed then
            iconColor = accentColor or number.accentColor or DBase:Theme('decor')
        else
            iconColor = DBase:Theme('text', 20 + _floor(_min(stateAlpha, 150) * 0.75))
        end

        _RoundedBox(1, centerX - _floor(iconSize / 2), centerY - 1, iconSize, stroke, iconColor)
        if (label == '+') then
            _RoundedBox(1, centerX - 1, centerY - _floor(iconSize / 2), stroke, iconSize, iconColor)
        end
    end
end

function NUMBERWANG:Init()
    self._minValue = 0
    self._maxValue = 99999999
    self._stepInterval = 1

    self.numberWang = DCustomUtils(self, 'DNumberWang')
    self.numberWang:SetPos(2, 2)
    self.numberWang:SetSize(1, 1)
    self.numberWang:SetFont('danlib_font_18')
    self.numberWang:SetText('')
    self.numberWang:SetTextColor(_Color(255, 255, 255, 20))
    self.numberWang:SetCursorColor(_Color(255, 255, 255))
    self.highlightColor = _normalizeHighlightColor(DBase:Theme('secondary', MIN_HIGHLIGHT_ALPHA))
    -- The native TextEntry paints a full-line selection. We draw the selected
    -- text ourselves so its highlight matches the centered text bounds.
    self.numberWang:SetHighlightColor(_getTransparentColor(self.highlightColor))
    self.numberWang:SetPaintBackground(false)
    self.numberWang:SetPaintBorderEnabled(false)
    self.numberWang:SetMinMax(0, 99999999)
    self.numberWang.backTextColor = DBase:Theme('secondary_dark', 100)
    self._danlibLastValue = _tonumber(self.numberWang:GetValue())
    self._danlibLastText = self.numberWang:GetText() or ''
    -- Keep the native TextEntry for input handling, but draw its contents here
    -- so the number, selection, and caret can be centered inside the input.
    self.numberWang.Paint = function(sl, w, h)
        self:PaintNumberEntry(sl, w, h)
    end

    self.numberWang.Up:SetVisible(false)
    self.numberWang.Down:SetVisible(false)

    self.stepUp = DBase.CreateUIButton(self, {
        background = false,
        paint = _paintStepButton(self, '+')
    })
    _installStepRepeat(self, self.stepUp, 1)

    self.stepDown = DBase.CreateUIButton(self, {
        background = false,
        paint = _paintStepButton(self, '-')
    })
    _installStepRepeat(self, self.stepDown, -1)

    self.numberWang:ApplyEvent('OnChange', function(sl)
        if sl._danlibTextClampGuard then
            return
        end

        local typedValue = _tonumber(sl:GetText())
        if typedValue then
            local boundedValue = _Clamp(typedValue, self._minValue, self._maxValue)
            if (boundedValue ~= typedValue) then
                sl._danlibTextClampGuard = true
                self._danlibSuppressValueAnimation = true
                self:SetValue(boundedValue)
                self._danlibSuppressValueAnimation = nil
                sl._danlibTextClampGuard = nil
            end
        end

        self:InvalidateLayout()
        if self.OnChange then
            self:OnChange(self:GetValue())
        end
    end)
    self.numberWang:ApplyEvent('OnEnter', function()
        if self.OnEnter then
            self:OnEnter(self:GetValue())
        end
    end)
    self.numberWang:ApplyEvent('OnGetFocus', function()
        self._danlibValueAnimation = nil
        self:InvalidateLayout()

        if self.OnGetFocus then
            self:OnGetFocus()
        end
    end)
    self.numberWang:ApplyEvent('OnValueChanged', function(_, value)
        local numericValue = _tonumber(value)
        if (numericValue and not self.numberWang._danlibClampGuard) then
            local boundedValue = _Clamp(numericValue, self._minValue, self._maxValue)
            if (boundedValue ~= numericValue) then
                self.numberWang._danlibClampGuard = true
                self.numberWang:SetValue(boundedValue)
                self.numberWang._danlibClampGuard = nil
                value = boundedValue
            end
        elseif self.numberWang._danlibClampGuard then
            return
        end

        numericValue = _tonumber(value)
        local displayText = self.numberWang:GetText() or ''
        local previousValue = self._danlibLastValue
        local previousText = self._danlibLastText or ''
        local isEditing = self.numberWang:IsEditing()
        local isProgrammaticSet = (self._danlibProgrammaticSet == true)

        if (isEditing and not isProgrammaticSet) then
            self._danlibValueAnimation = nil
        elseif (numericValue and previousValue and numericValue ~= previousValue and not isProgrammaticSet) then
            if (not _startValueAnimation(self, previousValue, previousText, numericValue, displayText, isEditing)) then
                self._danlibValueAnimation = nil
            end
        end

        if numericValue then
            self._danlibLastValue = numericValue
            self._danlibLastText = displayText
        end

        self:InvalidateLayout()
        if self.OnValueChanged then
            self:OnValueChanged(value or self:GetValue())
        end
    end)
    self.numberWang:ApplyEvent('OnLoseFocus', function(sl)
        DTimer:Simple(nil, function()
            if (not _IsValid(sl)) then
                return
            end

            local currentText = sl:GetText()
            if (not currentText or currentText:Trim() == '') then
                local minValue = sl:GetMin()
                sl:SetValue((minValue and minValue > 0) and minValue or 0)
            else
                sl:SetValue(_Clamp(sl:GetValue(), sl:GetMin(), sl:GetMax()))
            end
        end)

        if (self.OnLoseFocus) then
            self:OnLoseFocus()
        end
    end)
end

function NUMBERWANG:PerformLayout(w, h)
    if (not self.numberWang or not self.stepUp or not self.stepDown) then
        return
    end

    if (w <= 0 or h <= 0) then
        return
    end

    local inset = _min(2, _floor(h / 16))
    local inputHeight = _max(1, h - inset * 2)
    local innerWidth = _max(1, w - inset * 2)
    local minInputWidth = _min(36, _max(1, _floor(innerWidth * 0.4)))
    local buttonWidth = _max(0, _min(inputHeight, _floor((innerWidth - minInputWidth) / 2)))
    local inputAreaWidth = _max(1, innerWidth - buttonWidth * 2)
    local inputAreaX = inset + buttonWidth
    local inputWidth = inputAreaWidth
    local inputX = inputAreaX
    self.numberWang._danlibTextOriginAligned = false

    local text = self.numberWang:GetText() or ''
    local textWidth = DUtils:TextSize(text, self.numberWang:GetFont()).w
    if (self._danlibValueAnimation) then
        textWidth = _max(textWidth, self._danlibValueAnimation.textWidth)
    end
    if (textWidth > 0 and textWidth <= inputAreaWidth) then
        local measuredWidth = _max(1, _ceil(textWidth))
        inputX = inputAreaX + _floor((inputAreaWidth - measuredWidth) / 2)
        local rightSpace = inputAreaX + inputAreaWidth - (inputX + measuredWidth)
        local hitPadding = _min(TEXT_HIT_PADDING, _max(0, rightSpace))
        inputWidth = measuredWidth + hitPadding
        self.numberWang._danlibTextOriginAligned = true
    end

    local buttonRightX = inputAreaX + inputAreaWidth

    -- Keep the native text origin aligned with the visible value so mouse
    -- selection, caret placement, and the custom centered text share a start.
    self.numberWang:SetPos(inputX, inset)
    self.numberWang:SetSize(inputWidth, inputHeight)

    self.stepDown:SetPos(inset, inset)
    self.stepDown:SetSize(buttonWidth, inputHeight)
    self.stepUp:SetPos(buttonRightX, inset)
    self.stepUp:SetSize(buttonWidth, inputHeight)
end

function NUMBERWANG:PaintNumberEntry(sl, w, h)
    local enabled = (self._danlibEnabled ~= false)
    local isEditing = enabled and sl:IsEditing()
    local textColor = self.textColor or _Color(255, 255, 255)
    local baseAlpha = textColor.a or 255
    local inputAlpha = isEditing and 255 or 100
    local textAlpha = _floor(baseAlpha * inputAlpha / 255)
    if (not enabled) then
        textAlpha = _floor(textAlpha * DISABLED_COLOR_FACTOR)
    end
    _setPaintTextColor(sl, textColor.r, textColor.g, textColor.b, textAlpha)

    if (sl.GetPlaceholderText && sl.GetPlaceholderColor && sl:GetPlaceholderText() && sl:GetPlaceholderText():Trim() != '' && sl:GetPlaceholderColor() && (not sl:GetText() or sl:GetText() == '')) then
        local str = sl:GetPlaceholderText()
        if (str:StartWith('#')) then
            str = str:sub(2)
        end
        str = language.GetPhrase(str)

        local placeholderColor = sl:GetPlaceholderColor()
        if (not enabled) then
            placeholderColor = _dimColor(placeholderColor)
        end
        _SimpleText(str, sl:GetFont(), w / 2, h / 2, placeholderColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    local text = sl:GetText() or ''
    if (text == '') then
        if (not isEditing) then
            local backTextColor = sl.backTextColor
            if (not enabled) then
                backTextColor = _dimColor(backTextColor)
            end
            _SimpleText(sl.backText or '', sl:GetFont(), w / 2, h / 2, backTextColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        if (isEditing and _RealTime() % 1 < 0.5) then
            local cursorColor = sl:GetCursorColor()
            local cursorHeight = _max(1, _min(16, h))
            DUtils:DrawRect(_floor(w / 2), _floor((h - cursorHeight) / 2), 1, cursorHeight, _Color(cursorColor.r, cursorColor.g, cursorColor.b, cursorColor.a or 255))
        end
    else
        local font = sl:GetFont()
        local textWidth = DUtils:TextSize(text, font).w
        local textX = sl._danlibTextOriginAligned and 0 or _floor((w - textWidth) / 2)
        local caretPosition = _Clamp(_tonumber(sl:GetCaretPos()) or #text, 0, #text)
        local caretPrefix = text:sub(1, caretPosition)
        local caretOffset = DUtils:TextSize(caretPrefix, font).w

        if (isEditing and textWidth > w) then
            if (textX + caretOffset < 2) then
                textX = 2 - caretOffset
            elseif (textX + caretOffset > w - 2) then
                textX = w - 2 - caretOffset
            end
            textX = _max(w - textWidth, _min(0, textX))
        end

        local selectionStart, selectionEnd = 0, 0
        if (isEditing and sl.GetSelectedTextRange) then
            local selectionFrom, selectionTo = sl:GetSelectedTextRange()
            if (selectionFrom and selectionTo) then
                selectionStart = _Clamp(_min(selectionFrom, selectionTo), 0, #text)
                selectionEnd = _Clamp(_max(selectionFrom, selectionTo), 0, #text)
            end
        end
        local hasSelection = (isEditing and selectionStart ~= selectionEnd)

        local animation = self._danlibValueAnimation
        if (isEditing and animation and not animation.allowWhileEditing) then
            animation = nil
        end
        if (hasSelection) then
            if (self._danlibValueAnimation) then
                self._danlibValueAnimation = nil
                self:InvalidateLayout()
            end
            animation = nil
        end

        if animation then
            local progress = _Clamp((_RealTime() - animation.startTime) / animation.duration, 0, 1)
            if (progress < 1) then
                local easedProgress = 1 - (1 - progress) * (1 - progress) * (1 - progress)
                local animationColor = sl:GetTextColor() or textColor
                _drawDigitAnimation(animation, easedProgress, font, h, animationColor, textX)

                if (isEditing and selectionStart == selectionEnd and _RealTime() % 1 < 0.5) then
                    local cursorColor = sl:GetCursorColor()
                    local cursorHeight = _max(1, _min(16, h))
                    DUtils:DrawRect(textX + caretOffset, _floor((h - cursorHeight) / 2), 1, cursorHeight, _Color(cursorColor.r, cursorColor.g, cursorColor.b, cursorColor.a or 255))
                end
                return
            end

            self._danlibValueAnimation = nil
            self:InvalidateLayout()
        end

        if (hasSelection) then
            local beforeSelection = text:sub(1, selectionStart)
            local selectionOffset = DUtils:TextSize(beforeSelection, font).w
            local throughSelection = text:sub(1, selectionEnd)
            local selectionEndOffset = DUtils:TextSize(throughSelection, font).w
            local selectionX = _Clamp(textX + selectionOffset, 0, w)
            local selectionEndX = _Clamp(textX + selectionEndOffset, 0, w)
            local selectionWidth = _max(0, selectionEndX - selectionX)
            local textHeight = DUtils:TextSize(text, font).h
            local selectionHeight = _max(1, _min(h - 2, textHeight or h))
            local selectionY = _floor((h - selectionHeight) / 2)
            local selectionColor = self.highlightColor or DBase:Theme('secondary', MIN_HIGHLIGHT_ALPHA)

            if (selectionWidth > 0) then
                DUtils:DrawRect(selectionX, selectionY, selectionWidth, selectionHeight, _Color(selectionColor.r, selectionColor.g, selectionColor.b, selectionColor.a or 255))
            end
        end

        _SimpleText(text, font, textX, h / 2, _Color(textColor.r, textColor.g, textColor.b, textAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        if (isEditing and selectionStart == selectionEnd and RealTime() % 1 < 0.5) then
            local cursorColor = sl:GetCursorColor()
            local cursorHeight = _max(1, _min(16, h))
            DUtils:DrawRect(textX + caretOffset, _floor((h - cursorHeight) / 2), 1, cursorHeight, _Color(cursorColor.r, cursorColor.g, cursorColor.b, cursorColor.a or 255))
        end
    end
end

function NUMBERWANG:SetMinMax(min, max)
    if (min > max) then
        min, max = max, min
    end

    self.numberWang:SetMinMax(min, max)
    self._minValue = min
    self._maxValue = max
    _setClampedValue(self, self.numberWang:GetValue())
    return self
end

function NUMBERWANG:SetValue(value)
    _setClampedValue(self, value)
    return self
end

function NUMBERWANG:GetValue()
    local value = _tonumber(self.numberWang:GetValue())
    if (not value) then
        return self._minValue or 0
    end

    return _Clamp(value, self._minValue or 0, self._maxValue or 99999999)
end

function NUMBERWANG:SetInterval(interval)
    interval = _tonumber(interval)
    if (not interval) then
        return self
    end

    self._stepInterval = _abs(interval)
    self.numberWang:SetInterval(self._stepInterval)
    return self
end

function NUMBERWANG:SetFont(font)
    self.numberWang:SetFont(font)
    self:InvalidateLayout()
    return self
end

function NUMBERWANG:SetTextColor(color)
    self.textColor = color
    self.numberWang:SetTextColor(color)
    return self
end

function NUMBERWANG:SetCursorColor(color)
    self.numberWang:SetCursorColor(color)
    return self
end

function NUMBERWANG:SetBackText(text)
    self.numberWang.backText = text
    return self
end

function NUMBERWANG:SetPlaceholderText(text)
    return self:SetBackText(text)
end

function NUMBERWANG:SetEnabled(enabled)
    enabled = (enabled == true)
    self._danlibEnabled = enabled
    if (not enabled and self.numberWang:IsEditing()) then
        self.numberWang:KillFocus()
    end

    self.numberWang:SetEnabled(enabled)
    self.numberWang.Up:SetEnabled(enabled)
    self.numberWang.Down:SetEnabled(enabled)
    self.stepUp:SetEnabled(enabled)
    self.stepDown:SetEnabled(enabled)
    self.numberWang:SetMouseInputEnabled(enabled)
    self.numberWang:SetKeyboardInputEnabled(enabled)
    self.numberWang:SetCursor(enabled and 'ibeam' or 'no')
    self.numberWang.Up:SetCursor(enabled and 'hand' or 'no')
    self.numberWang.Down:SetCursor(enabled and 'hand' or 'no')

    self.stepUp:SetCursor(enabled and 'hand' or 'no')
    self.stepDown:SetCursor(enabled and 'hand' or 'no')
    -- Keep the wrapper mouse-aware while disabled so it can display the
    -- prohibited cursor over the input area and step buttons.
    self:SetMouseInputEnabled(true)
    self:SetCursor(enabled and 'arrow' or 'no')
    return self
end

function NUMBERWANG:SetBackColor(color)
    self.backColor = color
    return self
end

function NUMBERWANG:SetHighlightColor(color)
    self.highlightColor = _normalizeHighlightColor(color)
    self.numberWang:SetHighlightColor(_getTransparentColor(self.highlightColor))
    return self
end

function NUMBERWANG:SetFrameColor(color)
    self.frameColor = color
    return self
end

function NUMBERWANG:SetAccentColor(color)
    self.accentColor = color
    return self
end

function NUMBERWANG:DisableShadows(distance, noClip, iteration)
    -- self:ApplyShadow(distance or 10, noClip or false, iteration or 5)
    return self
end

function NUMBERWANG:Paint(w, h)
    local enabled = (self._danlibEnabled ~= false)
    local isEditing = enabled and self.numberWang:IsEditing()
    local alpha = enabled and 255 or 105

    if isEditing then
        self.hoverPercent = _Clamp((self.hoverPercent or 0) + 5, 0, 100)
    else
        self.hoverPercent = _Clamp((self.hoverPercent or 0) - 5, 0, 100)
    end

    local highlightPercent = self.hoverPercent
    local backgroundColor = self.backColor or DBase:Theme('decor_elements')
    local frameColor = self.frameColor or DBase:Theme('frame')
    DUtils:DrawRoundedBox(0, 0, w, h, _ColorAlpha(backgroundColor, alpha))
    self:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, _ColorAlpha(frameColor, alpha))

    if (enabled and highlightPercent > 0) then
        self:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, DBase:Theme('decor', highlightPercent))
    end
end

NUMBERWANG:Register('DanLib.UI.NumberWang')



--- Creates a DanLib.UI.NumberWang.
-- Accepts an options table while preserving the legacy parent-only call.
-- @param parent (Panel): Parent panel.
-- @param options (table|nil): Appearance, value, layout, shadow and callback settings.
-- @return DanLib.UI.NumberWang
function DBase.CreateNumberWang(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = (_type(options) == 'table') and options or { }
    local number = DCustomUtils(parent, 'DanLib.UI.NumberWang')

    local minValue = options.min
    local maxValue = options.max
    if (minValue ~= nil or maxValue ~= nil) then
        number:SetMinMax((minValue ~= nil) and minValue or number.numberWang:GetMin(), (maxValue ~= nil) and maxValue or number.numberWang:GetMax())
    end

    if (options.decimals ~= nil) then
        number.numberWang:SetDecimals(options.decimals)
    end

    if (options.interval ~= nil) then
        number:SetInterval(options.interval)
    end

    if (options.font ~= nil) then
        number:SetFont(options.font)
    end

    if (options.textColor ~= nil) then
        number:SetTextColor(options.textColor)
    end

    if (options.cursorColor ~= nil) then
        number:SetCursorColor(options.cursorColor)
    end

    if (options.highlightColor ~= nil) then
        number:SetHighlightColor(options.highlightColor)
    end

    if (options.backgroundColor ~= nil) then
        number:SetBackColor(options.backgroundColor)
    elseif (options.backColor ~= nil) then
        number:SetBackColor(options.backColor)
    end

    if (options.frameColor ~= nil) then
        number:SetFrameColor(options.frameColor)
    end

    if (options.accentColor ~= nil) then
        number:SetAccentColor(options.accentColor)
    end

    if (options.backTextColor ~= nil) then
        number.numberWang.backTextColor = options.backTextColor
    end

    if (options.placeholder ~= nil) then
        number:SetPlaceholderText(options.placeholder)
    elseif (options.backText ~= nil) then
        number:SetBackText(options.backText)
    end

    if (options.value ~= nil) then
        number:SetValue(options.value)
    end

    -- Initial options set up the control, rather than representing user-visible
    -- changes; use the configured value as the starting point for animations.
    number._danlibValueAnimation = nil
    number._danlibLastValue = _tonumber(number.numberWang:GetValue())
    number._danlibLastText = number.numberWang:GetText() or ''

    local function _normalizeOption(option)
        return (_type(option) == 'table') and option or { option }
    end

    if (_type(options.dock) == 'table') then
        local dock = options.dock
        if (dock[1]) then
            number:Pin(dock[1], dock[2] or 0)
        end
    elseif (options.dock ~= nil) then
        number:Pin(options.dock)
    end

    if (options.dock_indent ~= nil) then
        local indent = _normalizeOption(options.dock_indent)
        number:PinMargin(indent[1] or FILL, indent[2] or 0, indent[3] or 0, indent[4] or 0, indent[5] or 0)
    end

    if (options.pos ~= nil) then
        number:SetPos(_unpack(options.pos))
    end

    if (options.size ~= nil) then
        number:SetSize(_unpack(options.size))
    end

    if (options.wide ~= nil) then
        number:SetWide(options.wide)
    end

    if (options.tall ~= nil) then
        number:SetTall(options.tall)
    end

    -- New controls are enabled by default. Avoid reconfiguring mouse/keyboard
    -- input and cursor state for the common enabled case; only apply disabling.
    if (options.enabled ~= nil and options.enabled ~= true) then
        number:SetEnabled(false)
    end

    if (options.shadow ~= nil and options.shadow ~= false) then
        local shadow = (_type(options.shadow) == 'table') and options.shadow or { }
        number:DisableShadows(shadow[1], shadow[2], shadow[3])
    end

    -- Apply callbacks last so initialization options cannot trigger consumer
    -- callbacks while the control is still configuring its input state.
    if (_type(options.onChange) == 'function') then
        number.OnChange = options.onChange
    end

    if (_type(options.onEnter) == 'function') then
        number.OnEnter = options.onEnter
    end

    if (_type(options.onGetFocus) == 'function') then
        number.OnGetFocus = options.onGetFocus
    end

    if (_type(options.onValueChanged) == 'function') then
        number.OnValueChanged = options.onValueChanged
    end

    if (_type(options.onLoseFocus) == 'function') then
        number.OnLoseFocus = options.onLoseFocus
    end

    return number
end
