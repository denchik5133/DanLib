/***
 *   @addon         DanLib
 *   @component     UI ColorMixer
 *   @license       MIT License
 *   @version       2.0.0
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Responsive HSV color picker with alpha, palettes and text formats.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DCustomUtils = DanLib.CustomUtils.Create

local _IsValid = IsValid
local _istable = istable
local _tonumber = tonumber
local _tostring = tostring
local _isnumber = isnumber
local _IsFunction = isfunction
local _Color = Color
local _HSVToColor = HSVToColor
local _ColorToHSV = ColorToHSV
local _Clamp = math.Clamp
local _Floor = math.floor
local _Ceil = math.ceil
local _Abs = math.abs
local _Format = string.format
local _Upper = string.upper
local _Lower = string.lower
local _Sub = string.sub
local _Gsub = string.gsub
local _Gmatch = string.gmatch
local _max = math.max
local _min = math.min
local _ipairs = ipairs
local _unpack = unpack
local circleMaterial = DanLib.Config.Materials['vCircle']
local alphaGridMaterial = Material('gui/alpha_grid.png', 'nocull')
local alphaGradientMaterial = Material('vgui/gradient-u')
local HANDLE_DARK_OUTLINE = _Color(10, 14, 24, 255)
local COLOR_CUBE_BLACK = _Color(0, 0, 0, 255)
local PICKER_HANDLE_SIZE = 18
local COLOR_CUBE_HANDLE_SIZE = PICKER_HANDLE_SIZE
local COLOR_CUBE_INSET_X = 4
local COLOR_CUBE_CORNER_RADIUS = 6
local ALPHA_TRACK_WIDTH = 10

local function _linearizeLuminanceChannel(channel)
    channel = channel / 255
    if (channel <= 0.04045) then
        return channel / 12.92
    end

    return ((channel + 0.055) / 1.055) ^ 2.4
end

local function _relativeLuminance(color)
    return 0.2126 * _linearizeLuminanceChannel(color.r) + 0.7152 * _linearizeLuminanceChannel(color.g) + 0.0722 * _linearizeLuminanceChannel(color.b)
end

local function _drawColorHandle(x, y, size, color, fixedOutlineColor, opaqueColor)
    if (size < 8 or not color) then
        return
    end

    local fillColor = opaqueColor or ((color.a == nil or color.a == 255) and color or _Color(color.r, color.g, color.b, 255))
    local outerColor = fixedOutlineColor
    if (not outerColor) then
        local useDarkOuter = _relativeLuminance(color) > 0.179
        outerColor = useDarkOuter and HANDLE_DARK_OUTLINE or color_white
    end

    DUtils:DrawMaterial(x, y, size, size, outerColor, circleMaterial)
    DUtils:DrawMaterial(x + 2, y + 2, size - 4, size - 4, fillColor, circleMaterial)
end

local function _round(value)
    return _Floor((value or 0) + 0.5)
end

local function _makeColor(red, green, blue, alpha)
    return _Color(_Clamp(_round(red), 0, 255), _Clamp(_round(green), 0, 255), _Clamp(_round(blue), 0, 255), _Clamp(_round(alpha == nil and 255 or alpha), 0, 255))
end

local function _copyColor(color)
    if (not color or color.r == nil or color.g == nil or color.b == nil) then
        return nil
    end
    return _makeColor(color.r, color.g, color.b, color.a)
end

local COLOR_FORMATS = {
    AUTO = true,
    RGB = true,
    HEX = true,
    HEXA = true,
    CMYK = true,
    HSV = true,
    HSL = true
}

local COLOR_FORMAT_LIST = { 'AUTO', 'RGB', 'HEX', 'HEXA', 'CMYK', 'HSV', 'HSL' }
local FORMAT_PLACEHOLDERS = {
    AUTO = '#HEX, rgb(), hsl(), or R, G, B',
    RGB = 'R, G, B, A',
    HEX = '#RRGGBB',
    HEXA = '#RRGGBBAA',
    CMYK = 'C, M, Y, K',
    HSV = 'H, S, V, A',
    HSL = 'H, S, L, A'
}

local function _getFormat(format)
    if (not format) then
        return nil
    end

    format = _Upper(_tostring(format))
    return COLOR_FORMATS[format] and format or nil
end

local function _getFormatIndex(format)
    for index, value in _ipairs(COLOR_FORMAT_LIST) do
        if (value == format) then
            return index
        end
    end
end

local function _formatColor(color, format)
    color = color or _makeColor(255, 0, 0, 255)
    format = _getFormat(format) or 'RGB'

    local red = _Clamp(_round(color.r), 0, 255)
    local green = _Clamp(_round(color.g), 0, 255)
    local blue = _Clamp(_round(color.b), 0, 255)
    local alpha = _Clamp(_round(color.a), 0, 255)

    if (format == 'HEX') then
        return _Format('#%02X%02X%02X', red, green, blue)
    elseif (format == 'HEXA') then
        return _Format('#%02X%02X%02X%02X', red, green, blue, alpha)
    elseif (format == 'AUTO') then
        if (alpha < 255) then
            return _Format('#%02X%02X%02X%02X', red, green, blue, alpha)
        end
        return _Format('#%02X%02X%02X', red, green, blue)
    elseif (format == 'CMYK') then
        local c, m, y, k = DUtils:RGBtoCMYK(red, green, blue)
        return _Format('%d, %d, %d, %d', _round(c), _round(m), _round(y), _round(k))
    elseif (format == 'HSV') then
        local h, s, v = _ColorToHSV(_Color(red, green, blue))
        return _Format('%d, %d, %d, %d', _round(h), _round(s * 100), _round(v * 100), alpha)
    elseif (format == 'HSL') then
        local h, s, l = DUtils:RGBtoHSL(red, green, blue)
        return _Format('%d, %d, %d, %d', _round(h), _round(s), _round(l), alpha)
    end

    return _Format('%d, %d, %d, %d', red, green, blue, alpha)
end

local function _parseNumberList(input)
    local values = { }

    for token in _Gmatch(input or '', '[^,%s]+') do
        local number = _tonumber(token)
        if (not number) then
            return nil
        end

        values[#values + 1] = number
    end

    return values
end

local function _parseHex(input, currentAlpha)
    local value = _Gsub(input or '', '%s+', '')
    value = _Gsub(value, '^#', '')

    if (#value == 3 or #value == 4) then
        value = _Gsub(value, '(.)', '%1%1')
    end

    if (#value ~= 6 and #value ~= 8) then
        return nil
    end

    if (not value:match('^[%x]+$')) then
        return nil
    end

    local red = _tonumber(_Sub(value, 1, 2), 16)
    local green = _tonumber(_Sub(value, 3, 4), 16)
    local blue = _tonumber(_Sub(value, 5, 6), 16)
    local alpha = (#value == 8) and _tonumber(_Sub(value, 7, 8), 16) or currentAlpha

    if (not red or not green or not blue or not alpha) then
        return nil
    end
    return _makeColor(red, green, blue, alpha)
end

local function _trim(value)
    value = _Gsub(value or '', '^%s+', '')
    return _Gsub(value, '%s+$', '')
end

local function _splitCSSValues(input)
    local values = { }
    for token in _Gmatch(input or '', '[^,%s]+') do
        values[#values + 1] = token
    end
    return values
end

local function _parseCSSNumber(token)
    token = _trim(token)
    local isPercentage = _Sub(token, -1) == '%'
    local value = isPercentage and _Sub(token, 1, -2) or token
    local number = _tonumber(value)
    if (not number) then
        return nil
    end
    return number, isPercentage
end

local function _parseCSSHue(token)
    local value = _Lower(_trim(token))
    local multiplier = 1
    local unit = _Sub(value, -4)

    if (unit == 'turn') then
        multiplier = 360
        value = _Sub(value, 1, -5)
    elseif (_Sub(value, -3) == 'rad') then
        multiplier = 180 / math.pi
        value = _Sub(value, 1, -4)
    elseif (_Sub(value, -3) == 'deg') then
        value = _Sub(value, 1, -4)
    end

    local hue = _tonumber(value)
    return hue and ((hue * multiplier) % 360) or nil
end

local function _parseCSSRGBChannel(token)
    local value, isPercentage = _parseCSSNumber(token)
    if (not value) then
        return nil
    end
    if (isPercentage) then
        return _Clamp(value, 0, 100) / 100 * 255
    end
    return _Clamp(value, 0, 255)
end

local function _parseCSSAlpha(token)
    local value, isPercentage = _parseCSSNumber(token)
    if (not value) then
        return nil
    end
    if (isPercentage) then
        return _Clamp(value, 0, 100) / 100 * 255
    end
    return _Clamp(value, 0, 1) * 255
end

local function _parseCSSColor(input, currentAlpha)
    local name, body = (input or ''):match('^%s*([%a]+)%s*%((.-)%)%s*$')
    if (not name or not body) then
        return nil
    end

    name = _Lower(name)
    if (name ~= 'rgb' and name ~= 'rgba' and name ~= 'hsl' and name ~= 'hsla') then
        return nil
    end

    local alphaToken
    local slash = body:find('/', 1, true)
    if (slash) then
        if body:find('/', slash + 1, true) then
            return nil
        end

        local alphaValues = _splitCSSValues(_Sub(body, slash + 1))
        if (#alphaValues ~= 1) then
            return nil
        end

        alphaToken = alphaValues[1]
        body = _Sub(body, 1, slash - 1)
    end

    local values = _splitCSSValues(body)
    if (not slash and #values == 4) then
        alphaToken = values[4]
        values[4] = nil
    end

    if (#values ~= 3 or ((name == 'rgba' or name == 'hsla') and not alphaToken)) then
        return nil
    end

    local alpha = currentAlpha or 255
    if (alphaToken) then
        alpha = _parseCSSAlpha(alphaToken)
        if (alpha == nil) then
            return nil
        end
    end

    if (name == 'rgb' or name == 'rgba') then
        local red = _parseCSSRGBChannel(values[1])
        local green = _parseCSSRGBChannel(values[2])
        local blue = _parseCSSRGBChannel(values[3])
        if (red == nil or green == nil or blue == nil) then
            return nil
        end
        return _makeColor(red, green, blue, alpha)
    end

    local hue = _parseCSSHue(values[1])
    local saturation = _parseCSSNumber(values[2])
    local lightness = _parseCSSNumber(values[3])
    if (hue == nil or saturation == nil or lightness == nil) then
        return nil
    end

    local red, green, blue = DUtils:HSLtoRGB(hue, _Clamp(saturation, 0, 100) / 100, _Clamp(lightness, 0, 100) / 100)
    return _makeColor(red, green, blue, alpha)
end

local function _parseAutoColor(input, currentAlpha)
    local value = _trim(input)
    if (value == '') then
        return nil
    end

    if (_Sub(value, 1, 1) == '#') then
        return _parseHex(value, currentAlpha)
    end

    if value:match('^[%a]+%s*%(') then
        return _parseCSSColor(value, currentAlpha)
    end

    local compact = _Gsub(value, '%s+', '')
    local compactLength = #compact
    local hasHexLetter = compact:match('[a-fA-F]') ~= nil
    local isPlainHex = not value:find('[,%s]')
        and compact:match('^[%x]+$')
        and (compactLength == 6 or compactLength == 8 or ((compactLength == 3 or compactLength == 4) and hasHexLetter))
    if (isPlainHex) then
        return _parseHex(compact, currentAlpha)
    end

    local values = _parseNumberList(value)
    if (not values or #values < 3 or #values > 4) then
        return nil
    end
    return _makeColor(values[1], values[2], values[3], values[4] or currentAlpha)
end

local function _parseColor(input, format, currentColor)
    format = _getFormat(format)
    if (not format or not input or input == '') then
        return nil
    end

    local oldAlpha = currentColor and currentColor.a or 255
    if (format == 'AUTO') then
        return _parseAutoColor(input, oldAlpha)
    elseif (format == 'HEX' or format == 'HEXA') then
        return _parseHex(input, oldAlpha)
    end

    local values = _parseNumberList(input)
    if (not values) then
        return nil
    end

    if (format == 'RGB') then
        if (#values < 3 or #values > 4) then
            return nil
        end
        return _makeColor(values[1], values[2], values[3], values[4] or oldAlpha)
    elseif (format == 'CMYK') then
        if (#values ~= 4) then
            return nil
        end

        local c = _Clamp(values[1], 0, 100) / 100
        local m = _Clamp(values[2], 0, 100) / 100
        local y = _Clamp(values[3], 0, 100) / 100
        local k = _Clamp(values[4], 0, 100) / 100
        local red, green, blue = DUtils:CMYKtoRGB(c, m, y, k)
        return _makeColor(red, green, blue, oldAlpha)
    elseif (format == 'HSV') then
        if (#values < 3 or #values > 4) then
            return nil
        end

        local red, green, blue = DUtils:HSVtoRGB(_Clamp(values[1], 0, 360), _Clamp(values[2], 0, 100) / 100, _Clamp(values[3], 0, 100) / 100)
        return _makeColor(red, green, blue, values[4] or oldAlpha)
    elseif (format == 'HSL') then
        if (#values < 3 or #values > 4) then
            return nil
        end

        local red, green, blue = DUtils:HSLtoRGB(_Clamp(values[1], 0, 360), _Clamp(values[2], 0, 100) / 100, _Clamp(values[3], 0, 100) / 100)
        return _makeColor(red, green, blue, values[4] or oldAlpha)
    end

    return nil
end


-- ColorMixer paints and handles its hue bar, SV square, and alpha track directly.
local PALETTE_CELL_SIZE = 24
local PALETTE_MIN_CELL_SIZE = 18
local PALETTE_MAX_CELL_SIZE = 32
local PALETTE_SPACE_X = 4
local PALETTE_SPACE_Y = 4

local function _createDefaultPaletteColors()
    local rows = 8
    local colors = { }

    for index = 0, rows * 2 - 1 do
        local hue = _round(_min(index * (360 / (rows * 2)), 359))
        colors[#colors + 1] = _HSVToColor(360 - hue, 1, 1)
    end

    for index = 0, rows - 1 do
        local hue = _round(_min(index * (360 / rows), 359))
        colors[#colors + 1] = _HSVToColor(360 - hue, 1, 0.5)
    end

    for index = 0, rows - 1 do
        local hue = _round(_min(index * (360 / rows), 359))
        colors[#colors + 1] = _HSVToColor(360 - hue, 0.5, 0.5)
    end

    for index = 0, rows - 1 do
        local hue = _min(index * (360 / rows), 359)
        colors[#colors + 1] = _HSVToColor(360 - hue, 0.5, 1)
    end

    for index = 0, rows - 1 do
        local gray = 255 - _round(_min(index * (256 / (rows - 1)), 255))
        colors[#colors + 1] = _Color(gray, gray, gray)
    end

    return colors
end

local MIXERPALETTE = DanLib.UiPanel()

function MIXERPALETTE:Init()
    self:SetSpaceX(PALETTE_SPACE_X)
    self:SetSpaceY(PALETTE_SPACE_Y)
    self.Swatches = { }
    self.Colors = { }
    self.ButtonSize = PALETTE_CELL_SIZE
    self.MinButtonSize = PALETTE_MIN_CELL_SIZE
    self.MaxButtonSize = PALETTE_MAX_CELL_SIZE
    self.FormatRGB = 'RGB'
    self.OnColorSelected = nil
    self.SelectedColor = nil
    self:SetColorButtons(_createDefaultPaletteColors())
end

function MIXERPALETTE:Rebuild()
    self:Clear()
    self.Swatches = { }

    for index, color in _ipairs(self.Colors or { }) do
        local swatchIndex = index
        local cellSize = self.ButtonSize
        local swatch = DBase.CreateUIColorField(self, {
            color = _copyColor(color),
            format = 'HEX',
            formatPosition = RIGHT,
            showText = false,
            swatchSize = cellSize - 4,
            size = { cellSize, cellSize },
            click = function(_, selectedColor)
                if _IsFunction(self.OnColorSelected) then
                    self:OnColorSelected(_copyColor(selectedColor), swatchIndex)
                end
            end
        })

        self.Swatches[swatchIndex] = swatch
    end

    self:InvalidateLayout()
    return self
end

function MIXERPALETTE:SetColorButtons(colors)
    self.Colors = { }
    for _, color in _ipairs(_istable(colors) and colors or { }) do
        local safeColor = _copyColor(color)
        if safeColor then
            self.Colors[#self.Colors + 1] = safeColor
        end
    end
    return self:Rebuild()
end

function MIXERPALETTE:SetPaletteColors(colors)
    return self:SetColorButtons(colors)
end

function MIXERPALETTE:Reset()
    return self:SetColorButtons(_createDefaultPaletteColors())
end

function MIXERPALETTE:SetColor(color)
    self.SelectedColor = _copyColor(color)
    return self
end

function MIXERPALETTE:GetButtonSize()
    return self.ButtonSize
end

function MIXERPALETTE:SetButtonSize(size)
    if (not _isnumber(size)) then
        return self
    end

    self.ButtonSize = _Clamp(_round(size), self.MinButtonSize, self.MaxButtonSize)
    self:Rebuild()
    local parent = self:GetParent()
    if _IsValid(parent) then
        parent:InvalidateLayout()
    end

    return self
end

function MIXERPALETTE:SetButtonSizeRange(minSize, maxSize)
    minSize = _isnumber(minSize) and _round(minSize) or self.MinButtonSize
    maxSize = _isnumber(maxSize) and _round(maxSize) or self.MaxButtonSize

    minSize = _Clamp(minSize, 16, 64)
    maxSize = _Clamp(maxSize, 16, 64)
    if (minSize > maxSize) then
        minSize, maxSize = maxSize, minSize
    end

    self.MinButtonSize = minSize
    self.MaxButtonSize = maxSize
    self.ButtonSize = _Clamp(self.ButtonSize, minSize, maxSize)
    self:Rebuild()

    local parent = self:GetParent()
    if _IsValid(parent) then
        parent:InvalidateLayout()
    end

    return self
end

function MIXERPALETTE:GetButtonSizeRange()
    return self.MinButtonSize, self.MaxButtonSize
end

function MIXERPALETTE:GetLayoutMetrics(width)
    local count = #(self.Swatches or { })
    if (count == 0) then
        return 0, 0, 0
    end

    width = _max(_Floor(width or self:GetWide()), self.MinButtonSize)
    local minColumns = _max(_Ceil((width + PALETTE_SPACE_X) / (self.MaxButtonSize + PALETTE_SPACE_X)), 1)
    local maxColumns = _max(_Floor((width + PALETTE_SPACE_X) / (self.MinButtonSize + PALETTE_SPACE_X)), 1)
    local wantedColumns = _round((width + PALETTE_SPACE_X) / (self.ButtonSize + PALETTE_SPACE_X))
    local columns = _Clamp(wantedColumns, minColumns, maxColumns)
    local cellWidth = _Floor((width - (columns - 1) * PALETTE_SPACE_X) / columns)
    local rows = _Ceil(count / columns)
    return columns, cellWidth, rows
end

function MIXERPALETTE:SetFormatRGB(format)
    self.FormatRGB = _getFormat(format) or 'RGB'
    local fieldFormat = (self.FormatRGB == 'HEXA' or self.FormatRGB == 'AUTO') and 'HEX' or self.FormatRGB

    for _, swatch in _ipairs(self.Swatches or { }) do
        swatch:SetFormat(fieldFormat)
    end

    return self
end

function MIXERPALETTE:GetPreferredHeight(width)
    local _, _, rows = self:GetLayoutMetrics(width)
    return rows * self.ButtonSize + _max(rows - 1, 0) * PALETTE_SPACE_Y
end

function MIXERPALETTE:PerformLayout(width, height)
    width = _Floor(width or self:GetWide())
    local columns, cellWidth, rows = self:GetLayoutMetrics(width)
    if (columns == 0) then
        return
    end

    local count = #(self.Swatches or { })
    local availableCellsWidth = width - (columns - 1) * PALETTE_SPACE_X
    local remainder = availableCellsWidth - cellWidth * columns

    for index, swatch in _ipairs(self.Swatches) do
        local row = _Floor((index - 1) / columns)
        local column = (index - 1) % columns
        local itemsInRow = _min(columns, count - row * columns)
        local rowWidth = itemsInRow * cellWidth + (itemsInRow - 1) * PALETTE_SPACE_X
        local startX = itemsInRow == columns and 0 or _Floor((width - rowWidth) * 0.5)
        local currentWidth = cellWidth

        if (itemsInRow == columns and column < remainder) then
            currentWidth = currentWidth + 1
        end

        local x = startX
        for previousColumn = 0, column - 1 do
            x = x + cellWidth + PALETTE_SPACE_X
            if (itemsInRow == columns and previousColumn < remainder) then
                x = x + 1
            end
        end

        swatch:SetPos(x, row * (self.ButtonSize + PALETTE_SPACE_Y))
        swatch:SetSize(currentWidth, self.ButtonSize)
    end
end

MIXERPALETTE:SetBase('DIconLayout')
MIXERPALETTE:Register('DanLib.UI.ColorMixerPalette')

local HUE_COLORS = { }
for index = 1, 60 do
    HUE_COLORS[index] = _HSVToColor((index - 1) * 6, 1, 1)
end

local function _getHueColor(mixer, hue)
    if (mixer.m_HueColorHue ~= hue) then
        local color = _HSVToColor(hue, 1, 1)
        mixer.m_HueColorHue = hue
        mixer.m_HueColor = color
        mixer.m_HueDisplayColor = DUtils:UiColor(color.r, color.g, color.b, 255)
    end

    return mixer.m_HueColor
end

local function _getAlphaGradientColor(mixer, color)
    if (mixer.m_AlphaGradientRed ~= color.r or mixer.m_AlphaGradientGreen ~= color.g or mixer.m_AlphaGradientBlue ~= color.b) then
        mixer.m_AlphaGradientRed = color.r
        mixer.m_AlphaGradientGreen = color.g
        mixer.m_AlphaGradientBlue = color.b
        mixer.m_AlphaGradientColor = DUtils:UiColor(color.r, color.g, color.b, 255)
    end

    return mixer.m_AlphaGradientColor
end

local function _getOpaqueHandleColor(mixer, color)
    if (color.a == nil or color.a == 255) then
        return color
    end

    if (mixer.m_OpaqueHandleRed ~= color.r or mixer.m_OpaqueHandleGreen ~= color.g or mixer.m_OpaqueHandleBlue ~= color.b) then
        mixer.m_OpaqueHandleRed = color.r
        mixer.m_OpaqueHandleGreen = color.g
        mixer.m_OpaqueHandleBlue = color.b
        mixer.m_OpaqueHandleColor = _Color(color.r, color.g, color.b, 255)
    end

    return mixer.m_OpaqueHandleColor
end

local MIXER, MixerConstructor = DanLib.UiPanel()
MIXER:Accessor('PaletteEnabled', MixerConstructor.Boolean, {
    alias = 'Palette'
})
MIXER:Accessor('AlphaBarEnabled', MixerConstructor.Boolean, {
    alias = 'AlphaBar'
})
MIXER:Accessor('WangsEnabled', MixerConstructor.Boolean, {
    alias = 'Wangs'
})
MIXER:Accessor('ColorValue', nil, {
    alias = 'Color'
})

local GetColorValue = MIXER.GetColorValue
local SetPaletteValue = MIXER.SetPaletteEnabled
local GetPaletteValue = MIXER.GetPaletteEnabled
local SetAlphaBarValue = MIXER.SetAlphaBarEnabled
local GetAlphaBarValue = MIXER.GetAlphaBarEnabled
local SetWangsValue = MIXER.SetWangsEnabled
local GetWangsValue = MIXER.GetWangsEnabled
local SetColorValue = MIXER.SetColorValue

function MIXER:Init()
    self:SetSize(352, 324)
    self:SetMouseInputEnabled(true)
    self.currentFormat = 'AUTO'
    self.isUpdating = false
    self.ActiveControl = nil
    self.HueBounds = nil
    self.AlphaBounds = nil
    self.CubeBounds = nil
    self.m_bHueBar = true
    self.m_Hue = 0
    self.m_CubeSaturation = 1
    self.m_CubeValue = 1
    self.m_bColorCube = true
    self.m_bColorInput = true
    self.m_bFormatSelector = true
    self.m_Color = _makeColor(255, 0, 0, 255)

    self.RGB = self -- Backwards-compatible hue access; no separate ColorHueBar panel.

    self.WangsPanel = DCustomUtils(self)
    local comboChoices = { }
    for _, format in _ipairs(COLOR_FORMAT_LIST) do
        comboChoices[#comboChoices + 1] = {
            text = format,
            value = format
        }
    end

    local comboOptions = {
        direction = true,
        font = 'danlib_font_14',
        sortItems = false,
        choices = comboChoices,
        value = self.currentFormat,
        onSelect = function(_, _, value, data)
            self:SetFormat(data or value)
        end
    }
    self.combo = DBase.CreateUIComboBox(self.WangsPanel, comboOptions)

    local inputOptions = {
        placeholder = FORMAT_PLACEHOLDERS[self.currentFormat],
        font = 'danlib_font_14',
        updateOnType = true,
        onChange = function(_, value)
            if self.isUpdating then
                return
            end

            local color = _parseColor(value, self.currentFormat, self:GetRGBColor())
            local hasInput = _Gsub(value or '', '%s+', '') ~= ''
            self.input:SetVerification(hasInput and not color)
            if color then
                self:ApplyColor(color, false)
            end
        end,
        onEnter = function()
            self:CommitInput()
        end,
        onLoseFocus = function()
            self:CommitInput()
        end
    }
    self.input = DBase.CreateTextEntry(self.WangsPanel, inputOptions)

    self.Palette = DCustomUtils(self, 'DanLib.UI.ColorMixerPalette')
    self.Palette:SetFormatRGB(self.currentFormat)
    self.Palette.OnColorSelected = function(_, color)
        if color then
            self:SetColor(_makeColor(color.r, color.g, color.b, self:GetRGBColor().a))
        end
    end
    self.Palette:SetColor(self.m_Color)

    self:SetPalette(true)
    self:SetAlphaBar(true)
    self:SetWangs(true)
    self:SetHueBar(true)
    self:SetColorCube(true)
    self:SetColor(_makeColor(255, 0, 0, 255))
end

function MIXER:GetHue()
    return self.m_Hue or 0
end

function MIXER:SetHue(hue, suppressCallback)
    if (not _isnumber(hue)) then
        return self
    end

    hue = _Clamp(hue, 0, 359.99)
    local changed = _Abs(self:GetHue() - hue) > 0.01
    self.m_Hue = hue
    _getHueColor(self, hue)

    if (changed and not suppressCallback and not self.isUpdating) then
        local color = self:GetRGBColor()
        local _, saturation, value = _ColorToHSV(color)
        saturation = self.m_CubeSaturation or saturation or 0
        value = self.m_CubeValue or value or 0
        local updatedColor = _HSVToColor(hue, saturation or 0, value or 0)
        updatedColor.a = color.a
        self:ApplyColor(updatedColor, true, true, true)
    end

    return self
end

function MIXER:UpdateHueFromCursor(y)
    local bounds = self.HueBounds
    if (not bounds or bounds.height <= 0) then
        return
    end

    local markerSize = PICKER_HANDLE_SIZE
    local travel = _max(bounds.height - markerSize, 1)
    local hue = _Clamp(((y - bounds.y - markerSize * 0.5) / travel) * 360, 0, 359.99)
    self:SetHue(hue)
end

function MIXER:UpdateAlphaFromCursor(y)
    local bounds = self.AlphaBounds
    if (not bounds or bounds.height <= 0) then
        return
    end

    local alpha = 1 - _Clamp((y - bounds.y) / bounds.height, 0, 1)
    local color = self:GetRGBColor()
    color.a = _round(alpha * 255)
    self:ApplyColor(color, true, true, true)
end

function MIXER:UpdateColorCubeFromCursor(x, y)
    local bounds = self.CubeBounds
    local cubeX = bounds and bounds.x + COLOR_CUBE_INSET_X or 0
    local cubeWidth = bounds and _max(bounds.width - COLOR_CUBE_INSET_X * 2, 0) or 0
    if (not bounds or cubeWidth < COLOR_CUBE_HANDLE_SIZE or bounds.height < COLOR_CUBE_HANDLE_SIZE) then
        return
    end

    local travelInsetX = _min(COLOR_CUBE_CORNER_RADIUS, cubeWidth * 0.5)
    local travelInsetY = _min(COLOR_CUBE_CORNER_RADIUS, bounds.height * 0.5)
    local slideWidth = _max(cubeWidth - travelInsetX * 2, 1)
    local slideHeight = _max(bounds.height - travelInsetY * 2, 1)
    local slideX = _Clamp((x - cubeX - travelInsetX) / slideWidth, 0, 1)
    local slideY = _Clamp((y - bounds.y - travelInsetY) / slideHeight, 0, 1)
    local currentColor = self.m_Color or _makeColor(255, 0, 0, 255)
    local hue = self:GetHue()
    self.m_CubeSaturation = 1 - slideX
    self.m_CubeValue = 1 - slideY
    local color = _HSVToColor(hue or 0, self.m_CubeSaturation, self.m_CubeValue)
    color.a = currentColor.a
    self:ApplyColor(color, true, true, true)
end

function MIXER:OnMousePressed(mouseCode)
    local x, y = self:CursorPos()
    local cubeBounds = self.CubeBounds
    local insideCube = cubeBounds and x >= cubeBounds.x and x <= cubeBounds.x + cubeBounds.width and y >= cubeBounds.y and y <= cubeBounds.y + cubeBounds.height

    if (mouseCode == MOUSE_MIDDLE and self.m_bColorCube and insideCube) then
        local color = self:GetRGBColor()
        self:SetColor(_makeColor(255, 255, 255, color.a))
        return
    end

    if (mouseCode ~= MOUSE_LEFT) then
        return
    end

    local hueBounds = self.HueBounds
    if (self.m_bHueBar and hueBounds and x >= hueBounds.x and x <= hueBounds.x + hueBounds.width and y >= hueBounds.y and y <= hueBounds.y + hueBounds.height) then
        self.ActiveControl = 'hue'
        self:MouseCapture(true)
        self:UpdateHueFromCursor(y)
        return
    end

    local alphaBounds = self.AlphaBounds
    if (self.m_bAlpha and alphaBounds and x >= alphaBounds.x and x <= alphaBounds.x + alphaBounds.width and y >= alphaBounds.y and y <= alphaBounds.y + alphaBounds.height) then
        self.ActiveControl = 'alpha'
        self:MouseCapture(true)
        self:UpdateAlphaFromCursor(y)
        return
    end

    if (self.m_bColorCube and insideCube) then
        self.ActiveControl = 'cube'
        self:MouseCapture(true)
        self:UpdateColorCubeFromCursor(x, y)
    end
end

function MIXER:OnCursorMoved(x, y)
    if (self.ActiveControl == 'hue') then
        self:UpdateHueFromCursor(y)
        return
    elseif (self.ActiveControl == 'alpha') then
        self:UpdateAlphaFromCursor(y)
        return
    elseif (self.ActiveControl == 'cube') then
        self:UpdateColorCubeFromCursor(x, y)
        return
    end

    local hueBounds = self.HueBounds
    local alphaBounds = self.AlphaBounds
    local cubeBounds = self.CubeBounds
    local overHue = self.m_bHueBar and hueBounds and x >= hueBounds.x and x <= hueBounds.x + hueBounds.width and y >= hueBounds.y and y <= hueBounds.y + hueBounds.height
    local overAlpha = self.m_bAlpha and alphaBounds and x >= alphaBounds.x and x <= alphaBounds.x + alphaBounds.width and y >= alphaBounds.y and y <= alphaBounds.y + alphaBounds.height
    local overCube = self.m_bColorCube and cubeBounds and x >= cubeBounds.x and x <= cubeBounds.x + cubeBounds.width and y >= cubeBounds.y and y <= cubeBounds.y + cubeBounds.height
    self:SetCursor((overHue or overAlpha or overCube) and 'hand' or 'arrow')
end

function MIXER:OnCursorExited()
    if (not self.ActiveControl) then
        self:SetCursor('arrow')
    end
end

function MIXER:OnMouseReleased(mouseCode)
    if (mouseCode ~= MOUSE_LEFT or not self.ActiveControl) then
        return
    end

    local x, y = self:CursorPos()
    if (self.ActiveControl == 'hue') then
        self:UpdateHueFromCursor(y)
    elseif (self.ActiveControl == 'alpha') then
        self:UpdateAlphaFromCursor(y)
    else
        self:UpdateColorCubeFromCursor(x, y)
    end

    self.ActiveControl = nil
    self:MouseCapture(false)
end

function MIXER:OnMouseCaptureLost()
    self.ActiveControl = nil
end

function MIXER:PaintHueBar()
    local bounds = self.HueBounds
    if (not self.m_bHueBar or not bounds or bounds.height <= 0) then
        return
    end

    local trackWidth = _min(ALPHA_TRACK_WIDTH, bounds.width)
    local trackX = bounds.x + (bounds.width - trackWidth) * 0.5
    local trackRadius = trackWidth * 0.5
    DUtils:DrawRoundedMask(trackRadius, trackX, bounds.y, trackWidth, bounds.height, function()
        local segmentHeight = bounds.height / #HUE_COLORS
        for index, color in _ipairs(HUE_COLORS) do
            local segmentY = bounds.y + (index - 1) * segmentHeight
            local overlap = (index < #HUE_COLORS) and 1 or 0
            DUtils:DrawRect(trackX, segmentY, trackWidth, segmentHeight + overlap, color)
        end
    end)

    local hue = self:GetHue()
    local markerSize = PICKER_HANDLE_SIZE
    local travel = _max(bounds.height - markerSize, 1)
    local markerY = bounds.y + markerSize * 0.5 + (hue / 360) * travel
    local markerX = bounds.x + (bounds.width - markerSize) * 0.5
    local markerColor = _getHueColor(self, hue)
    _drawColorHandle(markerX, markerY - markerSize * 0.5, markerSize, markerColor, HANDLE_DARK_OUTLINE)
end

function MIXER:PaintColorCube()
    local bounds = self.CubeBounds
    if (not self.m_bColorCube or not bounds) then
        return
    end

    local x = bounds.x + COLOR_CUBE_INSET_X
    local y = bounds.y
    local width = _max(bounds.width - COLOR_CUBE_INSET_X * 2, 0)
    local height = bounds.height
    if (width < COLOR_CUBE_HANDLE_SIZE or height < COLOR_CUBE_HANDLE_SIZE) then
        return
    end

    local color = self.m_Color or _makeColor(255, 0, 0, 255)
    local saturation = self.m_CubeSaturation
    local value = self.m_CubeValue
    if (saturation == nil or value == nil) then
        local _, colorSaturation, colorValue = _ColorToHSV(color)
        saturation = saturation or colorSaturation or 0
        value = value or colorValue or 0
    end

    local hue = self:GetHue()
    local baseColor = _getHueColor(self, hue)
    local displayColor = self.m_HueDisplayColor or baseColor
    DUtils:DrawRoundedMask(COLOR_CUBE_CORNER_RADIUS, x, y, width, height, function()
        DUtils:DrawRect(x, y, width, height, displayColor)
        DUtils:DrawGradient(x, y, width, height, RIGHT, color_white)
        DUtils:DrawGradient(x, y, width, height, nil, COLOR_CUBE_BLACK)
    end)

    local slideX = 1 - (saturation or 0)
    local slideY = 1 - (value or 0)
    local travelInsetX = _min(COLOR_CUBE_CORNER_RADIUS, width * 0.5)
    local travelInsetY = _min(COLOR_CUBE_CORNER_RADIUS, height * 0.5)
    local knobX = x + travelInsetX - COLOR_CUBE_HANDLE_SIZE * 0.5 + slideX * (width - travelInsetX * 2)
    local knobY = y + travelInsetY - COLOR_CUBE_HANDLE_SIZE * 0.5 + slideY * (height - travelInsetY * 2)
    _drawColorHandle(knobX, knobY, COLOR_CUBE_HANDLE_SIZE, color, nil, _getOpaqueHandleColor(self, color))
end

function MIXER:PaintAlphaBar()
    local bounds = self.AlphaBounds
    if (not self.m_bAlpha or not bounds or bounds.height <= 0) then
        return
    end

    local trackWidth = _min(ALPHA_TRACK_WIDTH, bounds.width)
    local trackX = bounds.x + (bounds.width - trackWidth) * 0.5
    local trackRadius = trackWidth * 0.5
    local color = self.m_Color or _makeColor(255, 0, 0, 255)
    local gradientColor = _getAlphaGradientColor(self, color)

    DUtils:DrawRoundedMask(trackRadius, trackX, bounds.y, trackWidth, bounds.height, function()
        local tileHeight = 128
        local tileCount = _Ceil(bounds.height / tileHeight)
        for index = 0, tileCount - 1 do
            local tileY = bounds.y + index * tileHeight
            local currentTileHeight = _min(tileHeight, bounds.y + bounds.height - tileY)
            DUtils:DrawMaterial(trackX, tileY, trackWidth, currentTileHeight, color_white, alphaGridMaterial)
        end

        DUtils:DrawMaterial(trackX, bounds.y, trackWidth, bounds.height, gradientColor, alphaGradientMaterial)
    end)

    if (bounds.height >= PICKER_HANDLE_SIZE and bounds.width >= PICKER_HANDLE_SIZE) then
        local alpha = color.a / 255
        local lineY = (1 - alpha) * bounds.height - 1
        local knobY = bounds.y + _Clamp(lineY - PICKER_HANDLE_SIZE * 0.5, 0, bounds.height - PICKER_HANDLE_SIZE)
        local knobX = bounds.x + (bounds.width - PICKER_HANDLE_SIZE) * 0.5
        _drawColorHandle(knobX, knobY, PICKER_HANDLE_SIZE, color, HANDLE_DARK_OUTLINE, _getOpaqueHandleColor(self, color))
    end
end

function MIXER:PaintOver()
    self:PaintHueBar()
    self:PaintColorCube()
    self:PaintAlphaBar()
end

function MIXER:PerformLayout(width, height)
    width = width or self:GetWide()
    height = height or self:GetTall()

    local padding = 8
    local gap = 8
    local rowHeight = 30
    local paletteVisible = self.m_bPalette and _IsValid(self.Palette)
    local hueVisible = self.m_bHueBar
    local cubeVisible = self.m_bColorCube
    local alphaVisible = self.m_bAlpha
    local inputVisible = self.m_bColorInput and _IsValid(self.input)
    local formatVisible = self.m_bFormatSelector and _IsValid(self.combo)
    local pickerVisible = hueVisible or cubeVisible or alphaVisible
    local rowVisible = (inputVisible or formatVisible) and _IsValid(self.WangsPanel)
    local paletteHeight = paletteVisible and self.Palette:GetPreferredHeight(width - padding * 2) or 0
    local rowSpace = rowVisible and (rowHeight + gap) or 0
    local paletteSpace = paletteVisible and (paletteHeight + gap) or 0
    local availablePickerHeight = _max(0, height - padding * 2 - rowSpace - paletteSpace)
    local pickerHeight = pickerVisible and availablePickerHeight or 0
    local pickerBottom = padding + pickerHeight
    local hueWidth = PICKER_HANDLE_SIZE
    local alphaWidth = PICKER_HANDLE_SIZE
    local cubeX = padding
    local alphaX = width - padding - alphaWidth
    self.HueBounds = hueVisible and {
        x = cubeX,
        y = padding,
        width = hueWidth,
        height = pickerHeight
    } or nil

    self.AlphaBounds = alphaVisible and {
        x = alphaX,
        y = padding,
        width = alphaWidth,
        height = pickerHeight
    } or nil

    if hueVisible then
        cubeX = cubeX + hueWidth + gap
    end

    local cubeRight = alphaVisible and (alphaX - gap) or (width - padding)
    local cubeWidth = _max(0, cubeRight - cubeX)
    self.CubeBounds = cubeVisible and {
        x = cubeX,
        y = padding,
        width = cubeWidth,
        height = pickerHeight
    } or nil

    if rowVisible then
        local rowY = pickerVisible and (pickerBottom + gap) or padding
        local rowWidth = width - padding * 2
        local comboWidth = formatVisible and (inputVisible and _min(88, _max(72, width * 0.25)) or rowWidth) or 0
        local inputWidth = inputVisible and (formatVisible and _max(40, rowWidth - comboWidth - gap) or rowWidth) or 0

        self.WangsPanel:SetPos(padding, rowY)
        self.WangsPanel:SetSize(rowWidth, rowHeight)
        self.input:SetVisible(inputVisible == true)
        self.combo:SetVisible(formatVisible == true)
        self.input:SetPos(0, 0)
        self.input:SetSize(inputWidth, rowHeight)
        self.combo:SetPos(formatVisible and (inputVisible and (rowWidth - comboWidth) or 0) or 0, 0)
        self.combo:SetSize(comboWidth, rowHeight)
        self.WangsPanel:SetVisible(true)
    elseif _IsValid(self.WangsPanel) then
        self.WangsPanel:SetVisible(false)
    end

    if paletteVisible then
        local paletteY = padding
        if pickerVisible then
            paletteY = pickerBottom + gap
        end

        if rowVisible then
            local rowY = pickerVisible and (pickerBottom + gap) or padding
            paletteY = rowY + rowHeight + gap
        end

        self.Palette:SetPos(padding, paletteY)
        self.Palette:SetSize(width - padding * 2, paletteHeight)
        self.Palette:SetVisible(true)
    elseif _IsValid(self.Palette) then
        self.Palette:SetVisible(false)
    end
end

function MIXER:ApplyColor(color, updateText, preserveHue, preserveCubePosition)
    local safeColor = _copyColor(color)
    if (not safeColor) then
        return self
    end

    local previous = self.m_Color or _makeColor(255, 0, 0, 255)
    local changed = previous.r ~= safeColor.r or previous.g ~= safeColor.g or previous.b ~= safeColor.b or previous.a ~= safeColor.a
    local wasUpdating = self.isUpdating
    self.isUpdating = true
    SetColorValue(self, safeColor)
    self.m_Color = safeColor

    local hue, saturation, value = _ColorToHSV(safeColor)
    if (not preserveCubePosition) then
        self.m_CubeSaturation = saturation or 0
        self.m_CubeValue = value or 0
    end

    if (preserveHue or saturation <= 0.001) then
        -- Keep the last chosen hue while the color is gray or black.
        hue = self:GetHue()
    end

    if (not preserveHue) then
        self:SetHue(hue or 0, true)
    end

    if _IsValid(self.Palette) then
        self.Palette:SetFormatRGB(self.currentFormat)
        self.Palette:SetColor(safeColor)
    end

    if updateText then
        self:UpdateTextFromColor(safeColor)
    end

    self.isUpdating = wasUpdating

    if (changed and not wasUpdating) then
        self:ValueChanged(_copyColor(safeColor))
    end

    return self
end

function MIXER:CommitInput()
    if (not _IsValid(self.input)) then
        return
    end

    local color = _parseColor(self.input:GetValue(), self.currentFormat, self:GetRGBColor())
    if color then
        self:ApplyColor(color, true)
    else
        self.input:SetVerification(false)
        self:UpdateTextFromColor()
    end
end

function MIXER:UpdateTextFromColor(color)
    if (not _IsValid(self.input)) then
        return self
    end

    color = color or self.m_Color
    local wasUpdating = self.isUpdating
    
    self.isUpdating = true
    self.input:SetValue(_formatColor(color, self.currentFormat))
    self.input:SetVerification(false)
    self.isUpdating = wasUpdating
    return self
end

function MIXER:UpdateFromTextInput(color)
    return self:ApplyColor(color, false)
end

function MIXER:UpdateFromColorCube(color)
    if color then
        color.a = self:GetRGBColor().a
        return self:ApplyColor(color, true, true)
    end
end

function MIXER:UpdateFromSlider(color)
    return self:ApplyColor(color, true)
end

function MIXER:EnsureTextFilled()
    if _IsValid(self.input) and self.input:GetValue() == '' then
        self:UpdateTextFromColor()
    end
end

function MIXER:SetPalette(enabled)
    self.m_bPalette = (enabled == true)
    SetPaletteValue(self, self.m_bPalette)
    if _IsValid(self.Palette) then
        self.Palette:SetVisible(self.m_bPalette)
    end
    self:InvalidateLayout()
    return self
end

function MIXER:GetPalette()
    return GetPaletteValue(self) == true
end

function MIXER:SetHueBar(enabled)
    self.m_bHueBar = (enabled == true)
    if (not self.m_bHueBar and self.ActiveControl == 'hue') then
        self.ActiveControl = nil
        self:MouseCapture(false)
    end
    self:InvalidateLayout()
    return self
end

function MIXER:GetHueBar()
    return self.m_bHueBar == true
end

function MIXER:SetColorCube(enabled)
    self.m_bColorCube = (enabled == true)
    if (not self.m_bColorCube and self.ActiveControl == 'cube') then
        self.ActiveControl = nil
        self:MouseCapture(false)
    end
    self:InvalidateLayout()
    return self
end

function MIXER:GetColorCube()
    return self.m_bColorCube == true
end

function MIXER:SetAlphaBar(enabled)
    self.m_bAlpha = (enabled == true)
    SetAlphaBarValue(self, self.m_bAlpha)
    if (not self.m_bAlpha and self.ActiveControl == 'alpha') then
        self.ActiveControl = nil
        self:MouseCapture(false)
    end
    self:InvalidateLayout()
    return self
end

function MIXER:GetAlphaBar()
    return GetAlphaBarValue(self) == true
end

function MIXER:SetColorInput(enabled)
    self.m_bColorInput = (enabled == true)
    self.m_bFormatSelector = self.m_bColorInput
    self.m_bWangsPanel = self.m_bColorInput and self.m_bFormatSelector
    SetWangsValue(self, self.m_bWangsPanel)

    if _IsValid(self.input) then
        self.input:SetVisible(self.m_bColorInput)
    end

    if _IsValid(self.WangsPanel) then
        self.WangsPanel:SetVisible(self.m_bColorInput or self.m_bFormatSelector)
    end

    self:InvalidateLayout()
    return self
end

function MIXER:GetColorInput()
    return self.m_bColorInput == true
end

function MIXER:SetFormatSelector(enabled)
    self.m_bFormatSelector = (enabled == true)
    self.m_bWangsPanel = self.m_bColorInput and self.m_bFormatSelector
    SetWangsValue(self, self.m_bWangsPanel)

    if _IsValid(self.combo) then
        self.combo:SetVisible(self.m_bFormatSelector)
    end

    if _IsValid(self.WangsPanel) then
        self.WangsPanel:SetVisible(self.m_bColorInput or self.m_bFormatSelector)
    end

    self:InvalidateLayout()
    return self
end

function MIXER:GetFormatSelector()
    return self.m_bFormatSelector == true
end

function MIXER:SetWangs(enabled)
    enabled = (enabled == true)
    SetWangsValue(self, enabled)
    self.m_bColorInput = enabled
    self.m_bFormatSelector = enabled
    self.m_bWangsPanel = enabled

    if _IsValid(self.WangsPanel) then
        self.WangsPanel:SetVisible(self.m_bWangsPanel)
    end

    if _IsValid(self.input) then
        self.input:SetVisible(enabled)
    end

    if _IsValid(self.combo) then
        self.combo:SetVisible(enabled)
    end

    self:InvalidateLayout()
    return self
end

function MIXER:GetWangs()
    return GetWangsValue(self) == true
end

function MIXER:SetColor(color)
    return self:ApplyColor(color, true)
end

function MIXER:GetColor(format)
    local color = GetColorValue(self) or self.m_Color
    if format then
        return _formatColor(color, format)
    end
    return _copyColor(color)
end

function MIXER:GetRGBColor()
    return _copyColor(GetColorValue(self) or self.m_Color)
end

function MIXER:SetVector(vector)
    if (vector and vector.x ~= nil and vector.y ~= nil and vector.z ~= nil) then
        self:SetColor(_makeColor(vector.x * 255, vector.y * 255, vector.z * 255, 255))
    end
    return self
end

function MIXER:GetVector()
    local color = self:GetRGBColor()
    if color then
        return Vector(color.r / 255, color.g / 255, color.b / 255)
    end
    return Vector(1, 0, 0)
end

function MIXER:SetBaseColor(color)
    color = _copyColor(color)
    if (not color) then
        return self
    end

    local hue = _ColorToHSV(color)
    local currentColor = self:GetRGBColor()
    local _, saturation, value = _ColorToHSV(currentColor)
    saturation = self.m_CubeSaturation or saturation or 0
    value = self.m_CubeValue or value or 0
    self:SetHue(hue or 0, true)

    local updatedColor = _HSVToColor(hue or 0, saturation or 0, value or 0)
    updatedColor.a = currentColor.a
    return self:ApplyColor(updatedColor, true, true, true)
end

function MIXER:UpdateColor(color, suppressCallback)
    local oldCallback = self.OnValueChangedCallback
    if suppressCallback then
        self.OnValueChangedCallback = nil
    end

    self:ApplyColor(color, true)
    self.OnValueChangedCallback = oldCallback
    return self
end

function MIXER:ValueChanged(color)
    if _IsFunction(self.OnValueChangedCallback) then
        self.OnValueChangedCallback(self, _copyColor(color or self.m_Color))
    end
end

function MIXER:SetOnValueChanged(callback)
    self.OnValueChangedCallback = _IsFunction(callback) and callback or nil
    return self
end

function MIXER:SetFormat(format)
    format = _getFormat(format)
    if (not format or self.currentFormat == format) then
        return self
    end

    self.currentFormat = format

    if _IsValid(self.combo) then
        self.combo:SetValue(format)
        self.combo.selected = _getFormatIndex(format)
    end

    if _IsValid(self.input) then
        self.input:SetPlaceholderText(FORMAT_PLACEHOLDERS[format])
        self.input:SetVerification(false)
    end

    if _IsValid(self.Palette) then
        self.Palette:SetFormatRGB(format)
    end

    self:UpdateTextFromColor()
    return self
end

function MIXER:GetFormat()
    return self.currentFormat or 'RGB'
end

function MIXER:GetCurrentFormat()
    return self:GetFormat()
end

function MIXER:GetFormattedColor(format)
    return _formatColor(GetColorValue(self) or self.m_Color, _getFormat(format) or self.currentFormat)
end

function MIXER:SetPaletteColors(colors)
    if (not _IsValid(self.Palette)) then
        return self
    end

    if _istable(colors) then
        self.Palette:SetColorButtons(colors)
    else
        self.Palette:Reset()
    end

    self.Palette:SetColor(self:GetRGBColor())
    self:InvalidateLayout()
    return self
end

function MIXER:SetPaletteButtonSize(size)
    if _IsValid(self.Palette) then
        self.Palette:SetButtonSize(size)
        self:InvalidateLayout()
    end
    return self
end

function MIXER:GetPaletteButtonSize()
    if _IsValid(self.Palette) then
        return self.Palette:GetButtonSize()
    end
    return PALETTE_CELL_SIZE
end

function MIXER:SetPaletteButtonSizeRange(minSize, maxSize)
    if _IsValid(self.Palette) then
        self.Palette:SetButtonSizeRange(minSize, maxSize)
        self:InvalidateLayout()
    end
    return self
end

function MIXER:GetPaletteButtonSizeRange()
    if _IsValid(self.Palette) then
        return self.Palette:GetButtonSizeRange()
    end
    return PALETTE_MIN_CELL_SIZE, PALETTE_MAX_CELL_SIZE
end

MIXER:Register('DanLib.UI.ColorMixer')


--- Creates a DanLib.UI.ColorMixer and applies its initial options.
-- @param parent (Panel): Parent panel for the mixer.
-- @param options (table): Initial color, format, visibility, palette and layout options.
-- @return DanLib.UI.ColorMixer
function DBase.CreateUIColorMixer(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = _istable(options) and options or { }

    local mixer = DCustomUtils(parent, 'DanLib.UI.ColorMixer')
    local function normalizeOption(option)
        return _istable(option) and option or { option }
    end

    if (options.dock ~= nil) then
        local dock = normalizeOption(options.dock)
        if dock[1] then
            mixer:Pin(dock[1], dock[2] or 0)
        end
    end

    if (options.dock_indent ~= nil) then
        local indent = normalizeOption(options.dock_indent)
        mixer:PinMargin(indent[1] or FILL, indent[2] or 0, indent[3] or 0, indent[4] or 0, indent[5] or 0)
    end

    if (options.pos ~= nil) then
        mixer:SetPos(_unpack(options.pos))
    end

    if (options.size ~= nil) then
        mixer:SetSize(_unpack(options.size))
    end

    if (options.wide ~= nil) then
        mixer:SetWide(options.wide)
    end

    if (options.tall ~= nil) then
        mixer:SetTall(options.tall)
    end

    if (options.palette ~= nil) then
        mixer:SetPalette(options.palette)
    end

    if (options.hueBar ~= nil) then
        mixer:SetHueBar(options.hueBar)
    end

    if (options.colorCube ~= nil) then
        mixer:SetColorCube(options.colorCube)
    end

    if (options.alphaBar ~= nil) then
        mixer:SetAlphaBar(options.alphaBar)
    end

    -- Wangs is the compatibility switch; the more specific row options override it.
    if (options.wangs ~= nil) then
        mixer:SetWangs(options.wangs)
    end

    if (options.colorInput ~= nil) then
        mixer:SetColorInput(options.colorInput)
    end

    if (options.formatSelector ~= nil) then
        mixer:SetFormatSelector(options.formatSelector)
    end

    if (options.format ~= nil) then
        mixer:SetFormat(options.format)
    end

    if (_istable(options.paletteButtonSizeRange)) then
        mixer:SetPaletteButtonSizeRange(_unpack(options.paletteButtonSizeRange))
    end

    if (options.paletteButtonSize ~= nil) then
        mixer:SetPaletteButtonSize(options.paletteButtonSize)
    end

    if (options.paletteColors ~= nil) then
        mixer:SetPaletteColors(options.paletteColors)
    end

    if (options.color ~= nil) then
        mixer:SetColor(options.color)
    end

    if (options.enabled ~= nil) then
        mixer:SetEnabled(options.enabled)
    end

    -- Register last so setting the initial color does not fire the callback.
    if _IsFunction(options.onChange) then
        mixer:SetOnValueChanged(options.onChange)
    end

    return mixer
end
