/***
 *   @addon         DanLib
 *   @component     UI ColorField
 *   @license       MIT License
 *   @version       1.0.0
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Clickable color swatch with cached, selectable color text.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local PANEL = DanLib.UiPanel()

local _Color = Color
local _IsColor = IsColor
local _IsFunction = isfunction
local _IsTable = istable
local _Unpack = unpack
local _Clamp = math.Clamp
local _Floor = math.floor
local _Round = math.Round
local _Ceil = math.ceil
local _min = math.min
local _max = math.max
local _IsValid = IsValid
local _IsNumber = isnumber
local _IsString = isstring
local _Format = string.format
local _Sub = string.sub
local _StringUpper = string.upper
local _SimpleText = draw.SimpleText
local _RoundedBox = draw.RoundedBox
local _ColorToHSV = ColorToHSV
local _SurfaceSetFont = surface.SetFont
local _SurfaceGetTextSize = surface.GetTextSize
local _PanelMeta = DanLib.MetaPanel
local _AlphaGrid = DanLib.Config.Materials['alpha_grid']
local NOOP = function() end

local COLOR_FORMATS = {
    RGB = true,
    HEX = true,
    CMYK = true,
    HSV = true,
    HSL = true
}

local function copyColor(color)
    if (not _IsColor(color)) then
        return nil
    end
    return _Color(_Clamp(color.r or 0, 0, 255), _Clamp(color.g or 0, 0, 255), _Clamp(color.b or 0, 0, 255), _Clamp(color.a or 255, 0, 255))
end

local function normalizeOption(option)
    return _IsTable(option) and option or { option }
end

local function scaledSwatchSize(height)
    return _Clamp(_Floor(height - 8), 12, 128)
end

local function scaledTextFont(height)
    local size = _Clamp(_Floor(height * 14 / 64 + 0.5) * 2, 12, 100)
    return 'danlib_font_' .. size
end

-- The field height drives its default swatch/font; explicit setters keep their
-- chosen values fixed while the other content dimension can continue scaling.
local function updateScaledContent(panel)
    local height = panel:GetTall()
    if (panel.LastScaledContentHeight == height) then
        return
    end

    panel.LastScaledContentHeight = height
    if (not panel.SwatchSizeOverride) then
        panel.SwatchSize = scaledSwatchSize(height)
    end

    if (not panel.FontOverride) then
        panel.TextFont = scaledTextFont(height)
    end
end

local function formatColor(color, format)
    if (format == 'RGB') then
        return _Format('%d, %d, %d, %d', _Round(color.r), _Round(color.g), _Round(color.b), _Round(color.a))
    end

    if (format == 'HEX') then
        return _Format('#%02X%02X%02X', _Round(color.r), _Round(color.g), _Round(color.b))
    end

    if (format == 'CMYK') then
        local c, m, y, k = DUtils:RGBtoCMYK(color.r, color.g, color.b)
        return _Format('%d, %d, %d, %d', _Round(c or 0), _Round(m or 0), _Round(y or 0), _Round(k or 0))
    end

    if (format == 'HSV') then
        local h, s, v = _ColorToHSV(color)
        return _Format('%d, %d, %d, %d', _Round(h or 0), _Round((s or 0) * 100), _Round((v or 0) * 100), _Round(color.a))
    end

    if (format == 'HSL') then
        local h, s, l = DUtils:RGBtoHSL(color.r, color.g, color.b)
        return _Format('%d, %d, %d, %d', _Round(h or 0), _Round(s or 0), _Round(l or 0), _Round(color.a))
    end

    return ''
end

function PANEL:Init()
    self.DeferDisplayUpdate = true
    self:SetSize(180, 32)
    self:SetMouseInputEnabled(true)
    self:SetCursor('hand')

    self.ColorValue = _Color(255, 0, 0, 255)
    self.ColorFormat = 'HEX'
    self.ShowText = true
    self.ShowFormatName = false
    self.FormatPosition = LEFT
    self.SwatchSize = 24
    self.TextFont = 'danlib_font_14'
    self.TextColor = nil
    self.AutoWidth = false
    self.AutoWidthResizing = false
    self.DisplayText = ''
    self.FormattedText = ''
    self.Pressed = false
    self.ClickCallback = NOOP
    self.RightClickCallback = NOOP
    self.ValueChangedCallback = nil
    self.FormattedText = formatColor(self.ColorValue, self.ColorFormat)
    self.DisplayText = self.FormattedText
    self.DisplayUpdatePending = nil

    self.DeferDisplayUpdate = nil
end

function PANEL:UpdateFormattedText()
    local text = formatColor(self.ColorValue, self.ColorFormat)
    if self.ShowFormatName then
        text = self.ColorFormat .. ': ' .. text
    end

    if (self.FormattedText ~= text) then
        self.FormattedText = text
        self:UpdateDisplayText()
    end

    return self
end

-- Cache the fitted label when its content, font, or panel size changes rather
-- than measuring or formatting color values inside Paint.
function PANEL:UpdateDisplayText()
    if self.DeferDisplayUpdate then
        self.DisplayUpdatePending = true
        return self
    end

    if self.AutoWidthResizing then
        return self
    end

    updateScaledContent(self)

    local text = self.FormattedText or ''
    local swatchSize = _min(self.SwatchSize, _max(self:GetTall() - 4, 0))
    local availableWidth = self:GetWide() - swatchSize - 20
    local textWidth

    if (self.ShowText and text ~= '' and (self.AutoWidth or availableWidth > 0)) then
        _SurfaceSetFont(self.TextFont)
        textWidth = _SurfaceGetTextSize(text)
    end

    if (self.AutoWidth and not self.AutoWidthResizing) then
        local targetWidth = swatchSize + 4
        if textWidth then
            targetWidth = _Ceil(textWidth) + swatchSize + 20
        end

        if (self:GetWide() ~= targetWidth) then
            self.AutoWidthResizing = true
            self:SetWide(targetWidth)
            self.AutoWidthResizing = false
        end
    end

    if (not self.ShowText) then
        self.DisplayText = ''
        return self
    end

    availableWidth = self:GetWide() - swatchSize - 20
    if (availableWidth <= 0 or text == '') then
        self.DisplayText = ''
        return self
    end

    if (textWidth <= availableWidth) then
        self.DisplayText = text
        return self
    end

    local ellipsis = '...'
    local ellipsisWidth = _SurfaceGetTextSize(ellipsis)
    while (#text > 0 and textWidth + ellipsisWidth > availableWidth) do
        text = _Sub(text, 1, #text - 1)
        textWidth = _SurfaceGetTextSize(text)
    end

    if (text ~= self.FormattedText and ellipsisWidth <= availableWidth) then
        text = text .. ellipsis
    end

    self.DisplayText = text
    return self
end

function PANEL:PerformLayout()
    if self.DeferDisplayUpdate then
        self.DisplayUpdatePending = true
        return
    end

    if (not self.AutoWidthResizing) then
        self:UpdateDisplayText()
    end
end

function PANEL:SetColor(color, suppressCallback)
    if (not _IsColor(color)) then
        return self
    end

    local red = _Clamp(color.r or 0, 0, 255)
    local green = _Clamp(color.g or 0, 0, 255)
    local blue = _Clamp(color.b or 0, 0, 255)
    local alpha = _Clamp(color.a or 255, 0, 255)
    local oldColor = self.ColorValue
    if (oldColor.r == red and oldColor.g == green and oldColor.b == blue and oldColor.a == alpha) then
        return self
    end

    self.ColorValue = _Color(red, green, blue, alpha)
    self:UpdateFormattedText()

    if (not suppressCallback) then
        self:OnValueChanged(self:GetColor(), self:GetText(), self:GetFormat())
    end

    return self
end

function PANEL:GetColor()
    return copyColor(self.ColorValue)
end

function PANEL:SetFormat(format)
    if (not _IsString(format)) then
        return self
    end

    format = _StringUpper(format)
    if (not COLOR_FORMATS[format] or self.ColorFormat == format) then
        return self
    end

    self.ColorFormat = format
    self:UpdateFormattedText()
    return self
end

function PANEL:GetFormat()
    return self.ColorFormat
end

function PANEL:GetText()
    return self.FormattedText
end

function PANEL:SetShowText(enabled)
    enabled = enabled == true
    if (self.ShowText == enabled) then
        return self
    end

    self.ShowText = enabled
    self:UpdateDisplayText()
    return self
end

function PANEL:GetShowText()
    return self.ShowText
end

function PANEL:SetShowFormatName(enabled)
    enabled = enabled == true
    if (self.ShowFormatName == enabled) then
        return self
    end

    self.ShowFormatName = enabled
    self:UpdateFormattedText()
    return self
end

function PANEL:GetShowFormatName()
    return self.ShowFormatName
end

function PANEL:SetFormatPosition(position)
    if (position == LEFT or (_IsString(position) and _StringUpper(position) == 'LEFT')) then
        self.FormatPosition = LEFT
    elseif (position == RIGHT or (_IsString(position) and _StringUpper(position) == 'RIGHT')) then
        self.FormatPosition = RIGHT
    end

    return self
end

function PANEL:GetFormatPosition()
    return self.FormatPosition
end

function PANEL:SetAutoWidth(enabled)
    self.AutoWidth = enabled == true
    self:UpdateDisplayText()
    return self
end

function PANEL:GetAutoWidth()
    return self.AutoWidth
end

function PANEL:SetSwatchSize(size)
    if (size == nil) then
        self.SwatchSizeOverride = false
        self.LastScaledContentHeight = nil
        self:UpdateDisplayText()
        return self
    end

    if _IsNumber(size) then
        self.SwatchSizeOverride = true
        size = _Clamp(_Floor(size), 12, 128)
        if (self.SwatchSize ~= size) then
            self.SwatchSize = size
            self:UpdateDisplayText()
        end
    end

    return self
end

function PANEL:GetSwatchSize()
    return self.SwatchSize
end

function PANEL:SetFont(font)
    if (font == nil) then
        self.FontOverride = false
        self.LastScaledContentHeight = nil
        self:UpdateDisplayText()
        return self
    end

    if (_IsString(font) and font ~= '') then
        self.FontOverride = true
        if (self.TextFont ~= font) then
            self.TextFont = font
            self:UpdateDisplayText()
        end
    end

    return self
end

function PANEL:GetFont()
    return self.TextFont
end

function PANEL:SetTextColor(color)
    self.TextColor = _IsColor(color) and copyColor(color) or nil
    return self
end

function PANEL:GetTextColor()
    return self.TextColor
end

function PANEL:SetClickCallback(callback)
    self.ClickCallback = _IsFunction(callback) and callback or NOOP
    return self
end

function PANEL:SetRightClickCallback(callback)
    self.RightClickCallback = _IsFunction(callback) and callback or NOOP
    return self
end

function PANEL:DoClick()
    return self.ClickCallback(self, self:GetColor(), self:GetFormat(), self:GetText())
end

function PANEL:DoRightClick()
    return self.RightClickCallback(self, self:GetColor(), self:GetFormat(), self:GetText())
end

function PANEL:OnValueChanged(color, text, format)
    if _IsFunction(self.ValueChangedCallback) then
        self.ValueChangedCallback(self, color, text, format)
    end
end

function PANEL:SetEnabled(enabled)
    _PanelMeta.SetEnabled(self, enabled)
    self:SetCursor(enabled and 'hand' or 'no')
    return self
end

function PANEL:OnMousePressed(mouseCode)
    if (not self:IsEnabled()) then
        return
    end

    if (mouseCode == MOUSE_LEFT) then
        self.Pressed = true
        self:MouseCapture(true)
    end
end

function PANEL:OnMouseReleased(mouseCode)
    if (mouseCode == MOUSE_LEFT) then
        local wasPressed = self.Pressed
        self.Pressed = false
        self:MouseCapture(false)

        if (wasPressed and self:IsEnabled()) then
            local x, y = self:CursorPos()
            if (x >= 0 and y >= 0 and x <= self:GetWide() and y <= self:GetTall()) then
                self:DoClick()
            end
        end
    elseif (mouseCode == MOUSE_RIGHT and self:IsEnabled()) then
        self:DoRightClick()
    end
end

function PANEL:OnMouseCaptureLost()
    self.Pressed = false
end

function PANEL:Paint(width, height)
    local color = self.ColorValue
    local size = _min(self.SwatchSize, _max(height - 4, 0))
    local isTextOnLeft = self.FormatPosition == LEFT
    local swatchX = isTextOnLeft and width - size - 2 or 2
    local swatchY = (height - size) * 0.5

    -- Use DanLib's muted theme borders instead of a bright white outline.
    _RoundedBox(6, swatchX, swatchY, size, size, DBase:Theme('panel_line_up'))
    _RoundedBox(5, swatchX + 1, swatchY + 1, _max(size - 2, 0), _max(size - 2, 0), DBase:Theme('secondary_dark'))

    local innerSize = _max(size - 4, 0)
    if (color.a < 255 and _AlphaGrid and innerSize > 0) then
        DUtils:DrawMaterial(swatchX + 2, swatchY + 2, innerSize, innerSize, color_white, _AlphaGrid)
    end
    _RoundedBox(4, swatchX + 2, swatchY + 2, innerSize, innerSize, color)

    if (self.ShowText and self.DisplayText ~= '') then
        local textColor = self.TextColor or DBase:Theme('text')
        local textX
        local textAlign

        if isTextOnLeft then
            textX = swatchX - 8
            textAlign = TEXT_ALIGN_RIGHT
        else
            textX = swatchX + size + 8
            textAlign = TEXT_ALIGN_LEFT
        end

        if (not self:IsEnabled()) then
            textColor = _Color(textColor.r, textColor.g, textColor.b, _min(textColor.a or 255, 130))
        end

        _SimpleText(self.DisplayText, self.TextFont, textX, height * 0.5, textColor, textAlign, TEXT_ALIGN_CENTER)
    end

    return true
end

PANEL:SetBase('EditablePanel')
PANEL:Register('DanLib.UI.ColorField')

--- Creates a clickable color field with optional formatted color text.
-- @param parent (Panel|nil): Parent VGUI panel.
-- @param options (table): color, format, showText, formatPosition, showFormatName,
--                         autoWidth, swatchSize, font, textColor, click, rclick, onChange,
--                         dock, dock_indent, pos, size, wide, tall, and enabled.
-- @return Panel: DanLib.UI.ColorField instance.
function DBase.CreateUIColorField(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = _IsTable(options) and options or { }

    local colorValue = DanLib.CustomUtils.Create(parent, 'DanLib.UI.ColorField')

    local function hasKey(key)
        return options[key] ~= nil
    end

    local function normalizeOption(option)
        return _IsTable(option) and option or { option }
    end

    if hasKey('format') then
        colorValue:SetFormat(options.format)
    end

    if hasKey('showText') then
        colorValue:SetShowText(options.showText)
    end

    if hasKey('showFormatName') then
        colorValue:SetShowFormatName(options.showFormatName)
    end

    if hasKey('formatPosition') then
        colorValue:SetFormatPosition(options.formatPosition)
    end

    if hasKey('swatchSize') then
        colorValue:SetSwatchSize(options.swatchSize)
    end

    if hasKey('font') then
        colorValue:SetFont(options.font)
    end

    if hasKey('textColor') then
        colorValue:SetTextColor(options.textColor)
    end

    colorValue:SetColor(options.color or _Color(255, 0, 0, 255), true)

    colorValue:SetClickCallback(options.click or function() end)
    colorValue:SetRightClickCallback(options.rclick or function() end)
    colorValue.ValueChangedCallback = _IsFunction(options.onChange) and options.onChange or nil

    if hasKey('dock') then
        local dock = normalizeOption(options.dock)
        if dock[1] then
            colorValue:Pin(dock[1], dock[2] or 0)
        end
    end

    if hasKey('dock_indent') then
        local indent = normalizeOption(options.dock_indent)
        colorValue:PinMargin(indent[1] or FILL, indent[2] or 0, indent[3] or 0, indent[4] or 0, indent[5] or 0)
    end

    if hasKey('pos') then
        colorValue:SetPos(_Unpack(options.pos))
    end

    if hasKey('size') then
        colorValue:SetSize(_Unpack(options.size))
    end

    if hasKey('wide') then
        colorValue:SetWide(options.wide)
    end

    if hasKey('tall') then
        colorValue:SetTall(options.tall)
    end

    if hasKey('enabled') then
        colorValue:SetEnabled(options.enabled)
    end

    if hasKey('autoWidth') then
        colorValue:SetAutoWidth(options.autoWidth)
    end

    return colorValue
end
