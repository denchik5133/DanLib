/***
 *   @addon         DanLib
 *   @component     UI Labeled Slider
 *   @license       MIT License
 *   @version       1.0.2
 *   @description   A lightweight horizontal slider with optional labeled marks.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local PANEL = DanLib.UiPanel()

local KNOB_WIDTH = 9
local KNOB_HEIGHT = 18
local TRACK_BOTTOM_PAD = 6      -- space under the track/knob
local LABEL_TOP_PAD = 6         -- small fixed distance from panel top to label
local LABEL_TO_TRACK_GAP = 8    -- space between label and knob
local LABEL_FONT_HEIGHT = 14    -- approximate text height for layout math
local TOOLTIP_HEIGHT = 24
local TOOLTIP_GAP = 4
local TOOLTIP_SIDE_GAP = 6

local _PanelMeta = DanLib.MetaPanel
local _ScrW = ScrW
local _ScrH = ScrH
local _Lerp = Lerp
local _Color = Color
local _IsColor = IsColor
local _istable = istable
local _ipairs = ipairs
local _unpack = unpack
local _IsValid = IsValid
local _isstring = isstring
local _RealTime = RealTime
local _tostring = tostring
local _isnumber = isnumber
local _isfunction = isfunction
local _tonumber = tonumber
local _floor = math.floor
local _Clamp = math.Clamp
local _max = math.max
local _min = math.min
local _abs = math.abs
local _SimpleText = draw.SimpleText
local _RoundedBox = draw.RoundedBox

local function _copyColor(color)
    if _IsColor(color) then
        return _Color(color.r, color.g, color.b, color.a)
    end

    return nil
end

local function withAlpha(color, alpha)
    return _Color(color.r, color.g, color.b, alpha)
end

function PANEL:Init()
    self:SetMouseInputEnabled(true)
    self:SetCursor('arrow')
    self.Label = nil
    self.LabelGap = LABEL_TO_TRACK_GAP

    self.Minimum = 0
    self.Maximum = 100
    self.Value = 0
    self.Decimals = 0
    self.Step = nil
    self.Ticks = { }
    self.SnapToMarks = false
    self.ShowPercent = true
    self.ShowValue = true
    self.FillColor = nil
    self.TrackColor = nil
    self.KnobColor = nil
    self.TextColor = nil
    self.TickColor = nil
    self.TooltipColor = nil
    self.ValueTextColor = nil
    self.Font = 'danlib_font_14'
    self.ValueFont = 'danlib_font_16'
    self.Dragging = false
    self.TooltipTargetVisible = false
    self.TooltipFadeFrom = 0
    self.TooltipFadeTo = 0
    self.TooltipFadeStart = nil
    self.TooltipFadeDuration = 0.1
    self.TooltipCachedText = nil
    self.TooltipCachedFont = nil
    self.TooltipCachedWidth = 0
    self.TooltipShadowId = 'DanLib.LabeledSliderTooltip.' .. _tostring(self)
    self.TooltipShadowX = nil
    self.TooltipShadowY = nil
    self.TooltipShadowScreenW = nil
    self.TooltipShadowScreenH = nil

    _PanelMeta.SetTall(self, self:GetContentHeight())
end

-- Height the content actually needs.
function PANEL:GetContentHeight()
    local knobHalf = KNOB_HEIGHT / 2
    if self.Label then
        -- top pad + label height + gap + knob half + bottom pad
        return LABEL_TOP_PAD + LABEL_FONT_HEIGHT + (self.LabelGap or LABEL_TO_TRACK_GAP) + knobHalf + TRACK_BOTTOM_PAD
    end
    return knobHalf + TRACK_BOTTOM_PAD
end

function PANEL:SetTall(height)
    local minimumHeight = self:GetContentHeight()
    _PanelMeta.SetTall(self, _max(minimumHeight, _tonumber(height) or self:GetTall()))
    return self
end

function PANEL:SetSize(width, height)
    local minimumHeight = self:GetContentHeight()
    _PanelMeta.SetSize(self, width, _max(minimumHeight, _tonumber(height) or self:GetTall()))
    return self
end

function PANEL:SetLabel(label)
    self.Label = (_isstring(label) and label ~= '') and label or nil
    local needed = self:GetContentHeight()
    if (self:GetTall() < needed) then
        _PanelMeta.SetTall(self, needed)
    end
    self:InvalidateLayout()
    return self
end

function PANEL:SetLabelGap(gap)
    self.LabelGap = _max(0, _tonumber(gap) or LABEL_TO_TRACK_GAP)
    self:InvalidateLayout()
    return self
end

function PANEL:GetLabelGap()
    return self.LabelGap
end

function PANEL:SetRange(minimum, maximum)
    minimum = _tonumber(minimum) or self.Minimum
    maximum = _tonumber(maximum) or self.Maximum

    if (maximum <= minimum) then
        return self
    end

    self.Minimum = minimum
    self.Maximum = maximum
    self:SetValue(self.Value, true)
    self:InvalidateLayout()
    return self
end

function PANEL:SetMin(minimum)
    return self:SetRange(minimum, self.Maximum)
end

function PANEL:SetMax(maximum)
    return self:SetRange(self.Minimum, maximum)
end

function PANEL:GetMin()
    return self.Minimum
end

function PANEL:GetMax()
    return self.Maximum
end

function PANEL:SetDecimals(decimals)
    self.Decimals = _max(0, _floor(_tonumber(decimals) or 0))
    self:SetValue(self.Value, true)
    return self
end

function PANEL:SetStep(step)
    step = _tonumber(step)
    self.Step = step and step > 0 and step or nil
    self:SetValue(self.Value, true)
    return self
end

function PANEL:GetStep()
    return self.Step
end

function PANEL:SetTicks(ticks)
    local cleanTicks = { }

    if _istable(ticks) then
        for _, tick in _ipairs(ticks) do
            if (_istable(tick) and _tonumber(tick.value)) then
                local value = _tonumber(tick.value)
                if (value >= self.Minimum and value <= self.Maximum) then
                    cleanTicks[#cleanTicks + 1] = {
                        value = value,
                        label = _tostring(tick.label or value)
                    }
                end
            end
        end
    end

    table.sort(cleanTicks, function(a, b)
        return a.value < b.value
    end)

    self.Ticks = cleanTicks
    self:SetValue(self.Value, true)
    self:InvalidateLayout()
    return self
end

function PANEL:GetTicks()
    return self.Ticks
end

function PANEL:SetSnapToMarks(enabled)
    self.SnapToMarks = enabled == true
    self:SetValue(self.Value, true)
    return self
end

function PANEL:GetSnapToMarks()
    return self.SnapToMarks
end

function PANEL:SetShowPercent(enabled)
    self.ShowPercent = enabled == true
    return self
end

function PANEL:SetShowValue(enabled)
    self.ShowValue = enabled == true
    return self
end

function PANEL:SetActiveColor(color)
    self.FillColor = _copyColor(color)
    return self
end

function PANEL:GetActiveColor()
    return self.FillColor or DBase:Theme('decor')
end

function PANEL:SetFillColor(color)
    return self:SetActiveColor(color)
end

function PANEL:SetTrackColor(color)
    self.TrackColor = _copyColor(color)
    return self
end

function PANEL:GetTrackColor()
    return self.TrackColor or DBase:Theme('secondary')
end

function PANEL:SetKnobColor(color)
    self.KnobColor = _copyColor(color)
    return self
end

function PANEL:GetKnobColor()
    return self.KnobColor or DBase:Theme('title')
end

function PANEL:SetTextColor(color)
    return self:SetLabelColor(color)
end

function PANEL:SetLabelColor(color)
    self.TextColor = _copyColor(color)
    return self
end

function PANEL:GetLabelColor()
    return self.TextColor or DBase:Theme('text')
end

function PANEL:SetTickColor(color)
    self.TickColor = _copyColor(color)
    return self
end

function PANEL:GetTickColor()
    return self.TickColor or DBase:Theme('frame')
end

function PANEL:SetTooltipColor(color)
    self.TooltipColor = _copyColor(color)
    return self
end

function PANEL:SetTooltipBackgroundColor(color)
    return self:SetTooltipColor(color)
end

function PANEL:GetTooltipColor()
    return self.TooltipColor or DBase:Theme('primary_notifi')
end

function PANEL:GetTooltipBackgroundColor()
    return self:GetTooltipColor()
end

function PANEL:SetValueTextColor(color)
    self.ValueTextColor = _copyColor(color)
    return self
end

function PANEL:SetTooltipTextColor(color)
    return self:SetValueTextColor(color)
end

function PANEL:GetValueTextColor()
    return self.ValueTextColor or DBase:Theme('title')
end

function PANEL:GetTooltipTextColor()
    return self:GetValueTextColor()
end

function PANEL:SetTooltipVisible(visible, now)
    visible = visible == true
    if (visible == self.TooltipTargetVisible) then
        return self
    end

    now = now or _RealTime()
    local currentAlpha = self:GetTooltipAlpha(now)
    self.TooltipTargetVisible = visible
    self.TooltipFadeFrom = currentAlpha
    self.TooltipFadeTo = visible and 255 or 0
    self.TooltipFadeStart = now
    return self
end

function PANEL:GetTooltipAlpha(now)
    if (not self.TooltipFadeStart) then
        return self.TooltipFadeTo
    end

    now = now or _RealTime()
    local progress = _Clamp((now - self.TooltipFadeStart) / self.TooltipFadeDuration, 0, 1)
    local alpha = _Lerp(progress, self.TooltipFadeFrom, self.TooltipFadeTo)
    if (progress >= 1) then
        self.TooltipFadeStart = nil
        self.TooltipFadeFrom = self.TooltipFadeTo
    end

    return alpha
end

function PANEL:GetTooltipTextWidth(text)
    if (self.TooltipCachedText ~= text or self.TooltipCachedFont ~= self.ValueFont) then
        self.TooltipCachedText = text
        self.TooltipCachedFont = self.ValueFont
        self.TooltipCachedWidth = DUtils:TextSize(text, self.ValueFont).w
    end
    return self.TooltipCachedWidth
end

function PANEL:UpdateTooltipShadowCache(screenX, screenY)
    local screenW, screenH = _ScrW(), _ScrH()
    if (self.TooltipShadowScreenW ~= screenW or self.TooltipShadowScreenH ~= screenH) then
        DanLib.DrawShadow:Remove(self.TooltipShadowId)
        self.TooltipShadowScreenW = screenW
        self.TooltipShadowScreenH = screenH
        self.TooltipShadowX = nil
        self.TooltipShadowY = nil
    end

    if (self.TooltipShadowX ~= screenX or self.TooltipShadowY ~= screenY) then
        DanLib.DrawShadow:InvalidateCache(self.TooltipShadowId)
        self.TooltipShadowX = screenX
        self.TooltipShadowY = screenY
    end
end

function PANEL:OnRemove()
    DanLib.DrawShadow:Remove(self.TooltipShadowId)
end

function PANEL:SetFont(font)
    if (_isstring(font) and font ~= '') then
        self.Font = font
    end
    return self
end

function PANEL:SetValueFont(font)
    if (_isstring(font) and font ~= '') then
        self.ValueFont = font
    end
    return self
end

function PANEL:SetValueFormatter(formatter)
    self.ValueFormatter = _isfunction(formatter) and formatter or nil
    return self
end

function PANEL:SetValue(value, quiet)
    value = _tonumber(value)
    if (not value or value ~= value) then
        return self
    end
    value = _Clamp(value, self.Minimum, self.Maximum)

    if (self.SnapToMarks and #self.Ticks > 0) then
        local nearest = self.Ticks[1].value
        local nearestDistance = _abs(value - nearest)

        for i = 2, #self.Ticks do
            local distance = _abs(value - self.Ticks[i].value)
            if (distance < nearestDistance) then
                nearest = self.Ticks[i].value
                nearestDistance = distance
            end
        end

        value = nearest
    elseif (self.Step) then
        value = self.Minimum + _floor(((value - self.Minimum) / self.Step) + 0.5) * self.Step
    end

    local multiplier = 10 ^ self.Decimals
    value = _floor(value * multiplier + 0.5) / multiplier
    value = _Clamp(value, self.Minimum, self.Maximum)

    local oldValue = self.Value
    self.Value = value
    self:InvalidateLayout()
    if (self.Dragging or self:IsHovered()) then
        self:UpdateCursor()
    end

    if (not quiet and oldValue ~= value and self.OnValueChanged) then
        self:OnValueChanged(value, oldValue)
    end

    return self
end

function PANEL:GetValue()
    return self.Value
end

function PANEL:GetFraction(value)
    local range = self.Maximum - self.Minimum
    if (range <= 0) then
        return 0
    end
    return _Clamp(((value or self.Value) - self.Minimum) / range, 0, 1)
end

function PANEL:GetTrackBounds()
    local width = self:GetWide()
    local inset = _min(8, width * 0.05)
    return inset, _max(1, width - inset * 2)
end

function PANEL:GetKnobPosition()
    local trackX, trackWidth = self:GetTrackBounds()
    return trackX + trackWidth * self:GetFraction(), self:GetTrackCenterY()
end

-- Track is anchored to the bottom of the panel.
function PANEL:GetTrackCenterY()
    local height = self:GetTall()
    return height - TRACK_BOTTOM_PAD - (KNOB_HEIGHT / 2)
end

-- Label is anchored to the TOP of the panel with a small fixed pad,
-- and the track follows below it by LabelGap. This guarantees the label
-- can never go above the panel no matter how tall the panel is.
function PANEL:GetLabelY()
    if self.Label then
        return LABEL_TOP_PAD + LABEL_FONT_HEIGHT / 2
    end
    return 0
end

-- If a label exists, the track is placed LabelGap below the label;
-- otherwise the track sits at the bottom.
function PANEL:GetTrackCenterY()
    local height = self:GetTall()
    if self.Label then
        local labelY = LABEL_TOP_PAD + LABEL_FONT_HEIGHT
        local desired = labelY + (self.LabelGap or LABEL_TO_TRACK_GAP) + KNOB_HEIGHT / 2
        local bottom = height - TRACK_BOTTOM_PAD - KNOB_HEIGHT / 2
        return _min(desired, bottom)
    end
    return height - TRACK_BOTTOM_PAD - (KNOB_HEIGHT / 2)
end

function PANEL:IsCursorOnKnob(x, y)
    if (x == nil or y == nil) then
        x, y = self:CursorPos()
    end
    local knobX, knobY = self:GetKnobPosition()
    return x >= knobX - KNOB_WIDTH / 2 and x <= knobX + KNOB_WIDTH / 2 and y >= knobY - KNOB_HEIGHT / 2 and y <= knobY + KNOB_HEIGHT / 2
end

function PANEL:GetValueAtCursor(x)
    local trackX, trackWidth = self:GetTrackBounds()
    local fraction = _Clamp((x - trackX) / trackWidth, 0, 1)
    return self.Minimum + fraction * (self.Maximum - self.Minimum)
end

function PANEL:GetDisplayValue(value)
    if (self.ValueFormatter) then
        return _tostring(self.ValueFormatter(self, value))
    end

    if (self.ShowPercent) then
        return _tostring(_floor(self:GetFraction(value) * 100 + 0.5)) .. '%'
    end

    return _tostring(value)
end

function PANEL:OnValueChanged(value, oldValue)
end

function PANEL:UpdateCursor(x, y)
    if (not self:IsEnabled()) then
        self:SetCursor('no')
    elseif (self.Dragging or self:IsCursorOnKnob(x, y)) then
        self:SetCursor('sizewe')
    else
        self:SetCursor('arrow')
    end
end

function PANEL:OnCursorEntered()
    self:UpdateCursor()
end

function PANEL:OnCursorExited()
    self:UpdateCursor()
end

function PANEL:OnMousePressed(mouseCode)
    if (not self:IsEnabled() or mouseCode ~= MOUSE_LEFT) then
        return
    end

    self.Dragging = true
    self:UpdateCursor()
    self:MouseCapture(true)
    local x = self:CursorPos()
    self:SetValue(self:GetValueAtCursor(x))
end

function PANEL:OnCursorMoved(x, y)
    if (self.Dragging and self:IsEnabled()) then
        self:SetValue(self:GetValueAtCursor(x))
    end
    self:UpdateCursor(x, y)
end

function PANEL:OnMouseReleased(mouseCode)
    if (mouseCode == MOUSE_LEFT and self.Dragging) then
        self.Dragging = false
        self:MouseCapture(false)
        self:UpdateCursor()
    end
end

function PANEL:OnMouseCaptureLost()
    self.Dragging = false
    self:UpdateCursor()
end

function PANEL:SetEnabled(enabled)
    enabled = enabled == true
    FindMetaTable('Panel').SetEnabled(self, enabled)
    self:SetMouseInputEnabled(enabled)
    self:UpdateCursor()
    return self
end

function PANEL:Paint(width, height)
    local trackX, trackWidth = self:GetTrackBounds()
    local centerY = self:GetTrackCenterY()
    local fraction = self:GetFraction()
    local knobCenterX = trackX + trackWidth * fraction
    local enabled = self:IsEnabled()
    local alpha = enabled and 255 or 100
    local fillColor = self:GetActiveColor()
    local trackColor = self:GetTrackColor()
    local knobColor = self:GetKnobColor()
    local textColor = self:GetLabelColor()
    local tickColor = self:GetTickColor()
    local trackDrawColor = withAlpha(trackColor, alpha)
    local fillDrawColor = withAlpha(fillColor, alpha)
    local knobDrawColor = withAlpha(knobColor, alpha)
    local textDrawColor = withAlpha(textColor, alpha)
    local tickDrawColor = withAlpha(tickColor, alpha)
    local cursorOnKnob = self:IsCursorOnKnob()

    _RoundedBox(6, trackX, centerY - 2, trackWidth, 4, trackDrawColor)
    _RoundedBox(6, trackX, centerY - 2, trackWidth * fraction, 4, fillDrawColor)

    if self.Label then
        -- Label is anchored to the top, never clipped.
        _SimpleText(self.Label, self.Font, trackX, self:GetLabelY(), textDrawColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    for _, tick in _ipairs(self.Ticks) do
        local tickX = trackX + trackWidth * self:GetFraction(tick.value)
        local tickHeight = 8
        _RoundedBox(6, tickX - 1, centerY + 6, 2, tickHeight, tickDrawColor)

        local textAlign = TEXT_ALIGN_CENTER
        if (tickX <= trackX + 1) then
            textAlign = TEXT_ALIGN_LEFT
        elseif (tickX >= trackX + trackWidth - 1) then
            textAlign = TEXT_ALIGN_RIGHT
        end

        _SimpleText(tick.label, self.Font, tickX, centerY - 18, textDrawColor, textAlign, TEXT_ALIGN_CENTER)
    end

    _RoundedBox(KNOB_HEIGHT / 2, knobCenterX - KNOB_WIDTH / 2, centerY - KNOB_HEIGHT / 2, KNOB_WIDTH, KNOB_HEIGHT, knobDrawColor)

    local showTooltip = self.ShowValue and enabled and (self.Dragging or cursorOnKnob)
    local now = _RealTime()
    self:SetTooltipVisible(showTooltip, now)

    local tooltipAlpha = self:GetTooltipAlpha(now)
    if (tooltipAlpha > 0) then
        local valueText = self:GetDisplayValue(self.Value)
        local textWidth = self:GetTooltipTextWidth(valueText)
        local bubbleWidth = textWidth + 16
        local bubbleHeight = TOOLTIP_HEIGHT

        -- Tooltip is anchored to the knob. Prefer above; if no room above,
        -- draw beside the knob so it never leaves the knob.
        local spaceAbove = centerY - (KNOB_HEIGHT / 2) - TOOLTIP_GAP
        local bubbleX, bubbleY

        if (spaceAbove >= bubbleHeight) then
            bubbleY = centerY - (KNOB_HEIGHT / 2) - TOOLTIP_GAP - bubbleHeight
            bubbleX = knobCenterX - bubbleWidth / 2
        else
            bubbleY = centerY - bubbleHeight / 2
            local leftX = knobCenterX - (KNOB_WIDTH / 2) - TOOLTIP_SIDE_GAP - bubbleWidth
            local rightX = knobCenterX + (KNOB_WIDTH / 2) + TOOLTIP_SIDE_GAP
            if (leftX >= 0) then
                bubbleX = leftX
            elseif (rightX + bubbleWidth <= width) then
                bubbleX = rightX
            else
                bubbleX = knobCenterX - bubbleWidth / 2
            end
        end

        bubbleX = _Clamp(bubbleX, 0, _max(0, width - bubbleWidth))

        local tooltipColor = self:GetTooltipBackgroundColor()
        local valueTextColor = self:GetTooltipTextColor()
        local screenX, screenY = self:LocalToScreen(bubbleX, bubbleY)
        local fade = tooltipAlpha / 255
        local bubbleAlpha = _floor(245 * fade)
        local shadowAlpha = _floor(255 * fade)
        local textAlpha = _floor(255 * fade)

        self:UpdateTooltipShadowCache(screenX, screenY)
        DanLib.DrawShadow:Begin(self.TooltipShadowId)
        DUtils:DrawRoundedBox(screenX, screenY, bubbleWidth, bubbleHeight, withAlpha(tooltipColor, bubbleAlpha))
        DanLib.DrawShadow:End(1, 1, 1, shadowAlpha, 0, 0, false, bubbleWidth, bubbleHeight, self.TooltipShadowId)
        _SimpleText(valueText, self.ValueFont, bubbleX + bubbleWidth / 2, bubbleY + bubbleHeight / 2, withAlpha(valueTextColor, textAlpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    return true
end

PANEL:SetBase('EditablePanel')
PANEL:Register('DanLib.UI.LabeledSlider')

function DBase.CreateLabeledSlider(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = _istable(options) and options or { }

    local slider = DanLib.CustomUtils.Create(parent, 'DanLib.UI.LabeledSlider')
    slider:SetRange(options.min or 0, options.max or 100)
    slider:SetDecimals(options.decimals or 0)
    slider:SetStep(options.step)
    slider:SetTicks(options.ticks)
    slider:SetSnapToMarks(options.snapToMarks == true)
    slider:SetShowPercent(options.showPercent ~= false)
    slider:SetShowValue(options.showValue ~= false)

    local function hasKey(key)
        return options[key] ~= nil
    end

    local function normalizeOption(opt)
        return type(opt) == 'table' and opt or { opt }
    end

    if (options.label ~= nil) then
        slider:SetLabel(options.label)
    end

    if hasKey('labelGap') then
        slider:SetLabelGap(options.labelGap)
    end

    if hasKey('fillColor') then
        slider:SetFillColor(options.fillColor)
    end

    if hasKey('activeColor') then
        slider:SetActiveColor(options.activeColor)
    end

    if hasKey('trackColor') then
        slider:SetTrackColor(options.trackColor)
    end

    if hasKey('knobColor') then
        slider:SetKnobColor(options.knobColor)
    end

    if hasKey('textColor') then
        slider:SetTextColor(options.textColor)
    end

    if hasKey('labelColor') then
        slider:SetLabelColor(options.labelColor)
    end

    if hasKey('tickColor') then
        slider:SetTickColor(options.tickColor)
    end

    if hasKey('tooltipColor') then
        slider:SetTooltipColor(options.tooltipColor)
    end

    if hasKey('tooltipBackgroundColor') then
        slider:SetTooltipBackgroundColor(options.tooltipBackgroundColor)
    end

    if hasKey('valueTextColor') then
        slider:SetValueTextColor(options.valueTextColor)
    end

    if hasKey('tooltipTextColor') then
        slider:SetTooltipTextColor(options.tooltipTextColor)
    end

    if hasKey('font') then
        slider:SetFont(options.font)
    end

    if hasKey('valueFont') then
        slider:SetValueFont(options.valueFont)
    end

    if hasKey('formatValue') then
        slider:SetValueFormatter(options.formatValue)
    end

    if hasKey('dock') then
        local dock = normalizeOption(options.dock)
        if dock[1] then
            slider:Pin(dock[1], dock[2] or 0)
        end
    end

    if hasKey('dock_indent') then
        local di = normalizeOption(options.dock_indent)
        slider:PinMargin(di[1] or FILL, di[2] or 0, di[3] or 0, di[4] or 0, di[5] or 0)
    end

    if hasKey('pos') then
        slider:SetPos(_unpack(options.pos))
    end

    if hasKey('size') then
        slider:SetSize(_unpack(options.size))
    end

    if hasKey('wide') then
        slider:SetWide(options.wide)
    end

    if hasKey('height') then
        slider:SetTall(options.height)
    end
    if hasKey('tall') then
        slider:SetTall(options.tall)
    end

    if hasKey('enabled') then
        slider:SetEnabled(options.enabled)
    end

    slider:SetValue(options.value or options.min or 0, true)

    if _isfunction(options.onChange) then
        slider.OnValueChanged = function(_, value, oldValue)
            options.onChange(value, oldValue)
        end
    end

    return slider
end
