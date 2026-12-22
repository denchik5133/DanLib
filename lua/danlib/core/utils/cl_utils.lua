/***
 *   @addon         DanLib
 *   @component     Utils
 *   @license       MIT License
 *   @version       3.0.5
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Universal library for GMod Lua, combining all the necessary features to simplify script development. 
 *                  Avoid code duplication and speed up the creation process with this powerful and convenient library.
 *
 *   @notes         For feature requests or contributions, please open an issue on GitHub.
 */



local DBase = DanLib.Func
local DTable = DanLib.Table
local DUtils = DanLib.Utils
local DMaterial = DanLib.Config.Materials

local math = math
local _Round = math.Round
local _max = math.max
local _rad = math.rad
local _min = math.min
local _sin = math.sin
local _cos = math.cos
local _pow = function(a, b)
    return a ^ b
end
local _ceil = math.ceil
local _floor = math.floor
local _Clamp = math.Clamp

local surface = surface
local _GetAlphaMultiplier = surface.GetAlphaMultiplier
local _SetAlphaMultiplier = surface.SetAlphaMultiplier
local _SetMaterial = surface.SetMaterial
local _SetDrawColor = surface.SetDrawColor
local _SetTexture = surface.SetTexture
local _SetFont = surface.SetFont
local _surfaceDrawText = surface.DrawText
local _DrawPoly = surface.DrawPoly
local _DrawLine = surface.DrawLine
local _DrawOutlinedRect = surface.DrawOutlinedRect
local _DrawTexturedRect = surface.DrawTexturedRect
local _DrawTexturedRectRotated = surface.DrawTexturedRectRotated
local _DrawTexturedRectUV = surface.DrawTexturedRectUV
local _DrawRect = surface.DrawRect
local _GetTextSize = surface.GetTextSize
local _GetTextureID = surface.GetTextureID
local _RoundedBox = draw.RoundedBox
local _RoundedBoxEx = draw.RoundedBoxEx
local _SimpleText = draw.SimpleText
local _NoTexture = draw.NoTexture
local _DrawText = draw.DrawText

local render = render
local _renderDepthRange = render.DepthRange
local _renderSetMaterial = render.SetMaterial
local _renderSetStencilWriteMask = render.SetStencilWriteMask
local _renderSetStencilTestMask = render.SetStencilTestMask
local _renderSetStencilReferenceValue = render.SetStencilReferenceValue
local _renderSetStencilPassOperation = render.SetStencilPassOperation
local _renderSetStencilZFailOperation = render.SetStencilZFailOperation
local _renderSetStencilCompareFunction = render.SetStencilCompareFunction
local _renderSetStencilFailOperation = render.SetStencilFailOperation
local _renderSetStencilEnable = render.SetStencilEnable
local _renderPushRenderTarget = render.PushRenderTarget
local _renderClearStencil = render.ClearStencil
local _renderClear = render.Clear
local _renderUpdateScreenEffectTexture = render.UpdateScreenEffectTexture
local _renderOverrideAlphaWriteEnable = render.OverrideAlphaWriteEnable
local _renderOverrideBlendFunc = render.OverrideBlendFunc
local _renderPopRenderTarget = render.PopRenderTarget
local _renderDrawScreenQuad = render.DrawScreenQuad
local _GetRenderTargetEx = GetRenderTargetEx

local string = string
local _format = string.format
local _match = string.match
local _gmatch = string.gmatch
local _find = string.find

local bit = bit
local _bitBor = bit.bor
local _bitBand = bit.band
local _bitLshift = bit.lshift

local _Lerp = Lerp
local _type = type
local _ScrW = ScrW
local _ScrH = ScrH
local _Color = Color
local _unpack = unpack
local _SysTime = SysTime
local _ipairs = ipairs
local _error = error
local _select = select
local _Material = Material
local _tonumber = tonumber
local _isstring = isstring
local _tostring = tostring
local _next = next
local _ColorToHSV = ColorToHSV
local _HSVToColor = HSVToColor

local CARD_DEFAULTS = {
    font = 'danlib_font_18',
    backgroundColor = _Color(23, 33, 43, 255),
    outlineColor = _Color(70, 82, 98, 255),
    textColor = _Color(235, 238, 242, 180),
    iconColor = _Color(255, 255, 255, 180),
    paddingX = 10,
    paddingY = 5,
    radius = 6,
    outlineThickness = 1,
    iconGap = 6
}

local EMPTY_CARD_OPTIONS = { }
local CARD_TEXT_METRICS_CACHE = { }
local CARD_TEXT_METRICS_ORDER = { }
local CARD_TEXT_METRICS_LIMIT = 256
local CARD_TEXT_METRICS_COUNT = 0
local CARD_TEXT_METRICS_INDEX = 1

local function _getNonNegativeNumber(value, default)
    value = _tonumber(value)
    if (value == nil) then
        return default
    end
    return _max(value, 0)
end

local function _getCardTextSize(utils, text, font)
    -- DanLib's safe helper strips markup tags; measure brace-containing text
    -- literally because DrawTextCard renders it with SimpleText.
    if _find(text, '{', 1, true) then
        _SetFont(font)
        return _GetTextSize(text)
    end
    return utils:GetSafeTextSize(text, font)
end

local function _getCardTextMetrics(utils, text, font)
    if (text == '') then
        return 0, 0, font
    end

    local fontCache = CARD_TEXT_METRICS_CACHE[font]
    local cached = fontCache and fontCache[text]
    if cached then
        return cached.width, cached.height, cached.font
    end

    local textWidth, textHeight = _getCardTextSize(utils, text, font)
    local drawFont = font
    if (_type(textWidth) ~= 'number' or _type(textHeight) ~= 'number') then
        drawFont = CARD_DEFAULTS.font
        textWidth, textHeight = _getCardTextSize(utils, text, drawFont)
    end

    local metrics = {
        width = _ceil(_tonumber(textWidth) or (#text * 8)),
        height = _ceil(_tonumber(textHeight) or 18),
        font = drawFont
    }

    if (CARD_TEXT_METRICS_COUNT < CARD_TEXT_METRICS_LIMIT) then
        CARD_TEXT_METRICS_COUNT = CARD_TEXT_METRICS_COUNT + 1
    else
        local oldEntry = CARD_TEXT_METRICS_ORDER[CARD_TEXT_METRICS_INDEX]
        local oldFontCache = oldEntry and CARD_TEXT_METRICS_CACHE[oldEntry.font]
        if oldFontCache then
            oldFontCache[oldEntry.text] = nil
            if (_next(oldFontCache) == nil) then
                CARD_TEXT_METRICS_CACHE[oldEntry.font] = nil
            end
        end
    end

    CARD_TEXT_METRICS_ORDER[CARD_TEXT_METRICS_INDEX] = {
        font = font,
        text = text
    }
    CARD_TEXT_METRICS_INDEX = CARD_TEXT_METRICS_INDEX % CARD_TEXT_METRICS_LIMIT + 1

    fontCache = CARD_TEXT_METRICS_CACHE[font]
    if (not fontCache) then
        fontCache = { }
        CARD_TEXT_METRICS_CACHE[font] = fontCache
    end
    fontCache[text] = metrics

    return metrics.width, metrics.height, metrics.font
end

do
    --- Scales a value based on the current screen width.
    -- @param value (number): The value to scale.
    -- @return (number): The scaled value.
    function DBase:Scale(value)
        return _Round(value * (_ScrW() / 2560))
    end

    --- Scales a value based on the current screen height, ensuring a minimum value of 1.
    -- @param value (number): The value to scale.
    -- @return (number): The scaled value, or 1 if the result is less than 1.
    function DBase:ScaleH(value)
       return _max(value * (_ScrH() / 1080), 1)
    end

    --- Scales the original width and height based on the current screen resolution.
    -- @param originalWidth (number): The original width of the element.
    -- @param originalHeight (number): The original height of the element.
    -- @return (number, number): The new scaled width and height.
    function DUtils:ScaleSize(originalWidth, originalHeight)
        -- Get the current screen resolution
        local screenWidth, screenHeight = _ScrW(), _ScrH()
        -- Determine the scaling factors
        local widthScale = screenWidth / 1920 -- 1920 - standard width
        local heightScale = screenHeight / 1080 -- 1080 - standard height
        -- We use the minimum scaling factor to preserve proportions
        local scale = _min(widthScale, heightScale)
        -- Returning the new sizes
        return originalWidth * scale, originalHeight * scale
    end

    function DUtils:ScaleWide(w, ref)
        ref = ref or 1600
        return _Round(w / ref * _ScrW())
    end

    function DUtils:ScaleTall(h, ref)
        ref = ref or 900
        return _Round(h / ref * _ScrH())
    end

    --- Calculates the X position based on a relative percentage of the screen width.
    -- @param t (number): The relative position factor.
    -- @return (number): The calculated X position.
    function DUtils:PosX(t)
        return (_ScrW() / 2) * t
    end

    --- Calculates the Y position based on a relative percentage of the screen height.
    -- @param t (number): The relative position factor.
    -- @return (number): The calculated Y position.
    function DUtils:PosY(t)
        return (_ScrH() / 2) * t
    end

    --- Scales a width value based on the standard width of 1920.
    -- @param x (number): The reference width value.
    -- @return (number): The scaled width based on the current screen width.
    function DUtils:Width(x)
        return x / 1920 * _ScrW()
    end

    --- Scales a height value based on the standard height of 1080.
    -- @param y (number): The reference height value.
    -- @return (number): The scaled height based on the current screen height.
    function DUtils:Height(y)
        return y / 1080 * _ScrH()
    end

    --- Returns the current screen width in pixels.
    -- @return (number): Current screen width.
    function DUtils:ScreenW()
        return _ScrW()
    end

    --- Returns the current screen height in pixels.
    -- @return (number): Current screen height.
    function DUtils:ScreenH()
        return _ScrH()
    end

    --- Converts a fraction (0.0-1.0) to an X pixel position on the current screen.
    -- 0.0 = left edge, 1.0 = right edge.
    -- Use with SetMinMax(0, DBase:ScreenW()) for resolution-aware config options.
    -- @param fraction (number): Relative horizontal position (e.g. 0.5 = center).
    -- @return (number): Pixel X coordinate clamped to [0, ScrW()].
    function DUtils:ScreenX(fraction)
        local w = _ScrW()
        return _Clamp(_Round(w * fraction), 0, w)
    end

    --- Converts a fraction (0.0-1.0) to a Y pixel position on the current screen.
    -- 0.0 = top edge, 1.0 = bottom edge.
    -- Use with SetMinMax(0, DBase:ScreenH()) for resolution-aware config options.
    -- @param fraction (number): Relative vertical position (e.g. 0.5 = center).
    -- @return (number): Pixel Y coordinate clamped to [0, ScrH()].
    function DUtils:ScreenY(fraction)
        local h = _ScrH()
        return _Clamp(_Round(h * fraction), 0, h)
    end
end

-- Draws a blur effect on a specified panel.
-- @param panel: The panel on which to draw the blur effect.
-- @param intensity: The intensity of the blur effect.
-- @param depth: The number of iterations to apply the blur, affecting the smoothness.
-- @return: None (the function directly modifies the rendering output).
local blurMaterial = DMaterial['Blur']
function DUtils:DrawBlur(panel, intensity, depth)
    -- Get the screen position of the panel
    local x, y = panel:LocalToScreen(0, 0)

    _SetDrawColor(255, 255, 255)
    _SetMaterial(blurMaterial)

    -- Update the screen effect texture once before the loop
    if render then 
        _renderUpdateScreenEffectTexture() 
    end

    -- Loop to create the blur effect
    for i = 1, depth do
        local blurAmount = (i / depth) * intensity
        blurMaterial:SetFloat('$blur', blurAmount)
        blurMaterial:Recompute()
        _DrawTexturedRect(-x, -y, _ScrW(), _ScrH())
    end
end

-- This function can be useful in various situations, such as when you want to display the number
-- of objects on the screen or when working with coordinates where integer values are needed:
function DUtils:Round(x)
    return x >= 0 and _floor(x + 0.5) or _ceil(x - 0.5)
end

-- This feature is useful when creating animations to make
-- them more natural and pleasing to look at:
function DUtils:Easing(x)
    return x < 0.5 and 4 * x * x * x or 1 - _pow(-2 * x + 2, 3) / 2
end

-- The DUtils:Repeat function is designed to create a repeating list of values.
-- It accepts two parameters: val (the value to be repeated) and amount (the number of repetitions).
-- Suppose you want to create several objects in the game that have the same properties.
-- Instead of manually specifying the same value, you can use DUtils:Repeat:
--      local positions = { DUtils:Repeat(Vector(0, 0, 0), 5) }
--      This will create a table containing the same value 5 times Vector(0, 0, 0)
function DUtils:Repeat(val, amount)
    local args = { }
    for i = 1, amount do
        DTable:Add(args, val)
    end
    return _unpack(args)
end

do
    --- Function for wrapping text by character
    -- @param text: Text string for wrapping
    -- @param remainingWidth: Remaining width for wrapping
    -- @param maxWidth: Maximum width of the string
    -- @return Wrapped text and total width
    local function charWrap(text, remainingWidth, maxWidth)
        local totalWidth = 0

        return text:gsub('.', function(char)
            local charWidth = _GetTextSize(char)
            totalWidth = totalWidth + charWidth

            -- Wrap when the maximum width has been reached
            if (totalWidth >= remainingWidth) then
                totalWidth = charWidth -- Resetting the width for a new row
                remainingWidth = maxWidth
                return '\n' .. char
            end

            return char
        end), totalWidth
    end

    --- Function for wrapping text by words
    -- @param text: String of text to be wrapped
    -- @param font: Font to be used
    -- @param maxWidth: Maximum width of the string
    -- @return Wrapped text and number of lines
    function DUtils:TextWrap(text, font, maxWidth, ignoreTags)
        local totalWidth = 0

        text = text or ''
        font = font or 'danlib_font_18'
        _SetFont(font)

        local spaceWidth = _GetTextSize(' ')

        -- When ignoreTags is true, strip all tags supported by cl_markup.lua
        -- before wrapping; otherwise the tag text is treated as literal text.
        if ignoreTags then
            text = self:CleanMarkupText(text)
        end

        return text:gsub('(%s?[%S]+)', function(word)
            local char = word:sub(1, 1)
            if (char == '\n' or char == '\t') then
                totalWidth = 0
            end

            local wordWidth = _GetTextSize(word)
            totalWidth = totalWidth + wordWidth

            -- A wrapper if the word is too long
            if (wordWidth >= maxWidth) then
                local splitWord, splitPoint = charWrap(word, maxWidth - (totalWidth - wordWidth), maxWidth)
                totalWidth = splitPoint
                return splitWord
            elseif (totalWidth < maxWidth) then
                return word
            end

            -- The wrapper in front of the word
            if (char == ' ') then
                totalWidth = wordWidth - spaceWidth
                return '\n' .. word:sub(2)
            end

            totalWidth = wordWidth
            return '\n' .. word
        end), _select(2, text:gsub('\n', '')) + 1 -- Number of lines
    end
end

do
    --- Draws two texts on the screen
    -- @param x: X-coordinate for the text
    -- @param y: Y-coordinate for the text
    -- @param topText: The text to be displayed on top.
    -- @param topFont: Font for the top text
    -- @param topColor: Colour for the top text
    -- @param bottomText: Text to be displayed at the bottom
    -- @param bottomFont: Font for bottom text
    -- @param bottomColor: Colour for the bottom text
    -- @param alignment: Text alignment (left by default)
    -- @param centerSpacing: Adjust the distance between two texts
    -- @param maxWidth: Maximum width for the text (optional)
    function DUtils:DrawDualText(x, y, topText, topFont, topColor, bottomText, bottomFont, bottomColor, alignment, centerSpacing, maxWidth)
        topFont = topFont or 'danlib_font_20'
        topColor = topColor or _Color(0, 127, 255, 255)
        bottomFont = bottomFont or 'danlib_font_18'
        bottomColor = bottomColor or color_white
        alignment = alignment or TEXT_ALIGN_LEFT
        centerSpacing = centerSpacing or 0

        -- Dual text uses plain text drawing, so remove markup before measuring and drawing.
        topText = self:CleanMarkupText(topText)
        bottomText = self:CleanMarkupText(bottomText)

        -- Function for trimming text with addition '...'
        local function _truncateText(text, font, maxWidth)
            -- If maxWidth is not set, return the text unchanged
            if (maxWidth == nil) then
                return text
            end

            local textWidth = self:TextSize(text, font).w
            if (textWidth <= maxWidth) then
                return text
            else
                local ellipsis = '...'
                local ellipsisWidth = self:TextSize(ellipsis, font).w
                local truncatedText = text

                -- Delete characters until the text is smaller than maxWidth
                while self:TextSize(truncatedText, font).w + ellipsisWidth > maxWidth do
                    truncatedText = truncatedText:sub(1, -2) -- Delete the last character
                end

                return truncatedText .. ellipsis
            end
        end

        -- Text cropping if maxWidth is set
        topText = _truncateText(topText, topFont, maxWidth)
        bottomText = _truncateText(bottomText, bottomFont, maxWidth)

        -- Returns the height
        local topHeight = self:TextSize(topText, topFont).h
        local bottomHeight = self:TextSize(bottomText, bottomFont).h

        -- Centre text vertically
        local totalHeight = topHeight + bottomHeight + centerSpacing
        local topY = y - (totalHeight / 2) -- Top text
        local bottomY = topY + topHeight + centerSpacing -- Lower text

        _DrawText(topText, topFont, x, topY, topColor, alignment)
        _DrawText(bottomText, bottomFont, x, bottomY, bottomColor, alignment)
    end

    --- Draws two texts on the screen without truncation
    -- @param x: X-coordinate for the text
    -- @param y: Y-coordinate for the text
    -- @param topText: The text to be displayed on top.
    -- @param topFont: Font for the top text
    -- @param topColor: Colour for the top text
    -- @param bottomText: Text to be displayed at the bottom
    -- @param bottomFont: Font for bottom text
    -- @param bottomColor: Colour for the bottom text
    -- @param alignment: Text alignment (left by default)
    -- @param centerSpacing: Adjust the distance between two texts
    -- @param maxWidth: Maximum width for the text (optional)
    function DUtils:DrawDualTextWrap(x, y, topText, topFont, topColor, bottomText, bottomFont, bottomColor, alignment, centerSpacing, maxWidth)
        x = x or 0
        y = y or 0
        topFont = topFont or 'danlib_font_20'
        topColor = topColor or _Color(0, 127, 255, 255)
        bottomFont = bottomFont or 'danlib_font_18'
        bottomColor = bottomColor or color_white
        alignment = alignment or TEXT_ALIGN_LEFT
        centerSpacing = centerSpacing or 0

        topText = self:CleanMarkupText(topText)
        bottomText = self:CleanMarkupText(bottomText)

        -- Text processing without cropping
        bottomText = self:TextWrap(bottomText, bottomFont, maxWidth, true)

        -- Height revert
        local topHeight = self:TextSize(topText, topFont).h
        local bottomHeight = self:TextSize(bottomText, bottomFont).h

        -- Centre text vertically
        local totalHeight = topHeight + bottomHeight + centerSpacing
        local topY = y - (totalHeight / 2) -- Top text
        local bottomY = topY + topHeight + centerSpacing -- Lower text

        _DrawText(topText, topFont, x, topY, topColor, alignment)
        _DrawText(bottomText, bottomFont, x, bottomY, bottomColor, alignment)
    end

    --- Draws text with an accompanying icon for added visual appeal.
    -- @param text (string): The text to display.
    -- @param font (string): The font to use (optional).
    -- @param ColorText (Color): The color of the text (optional).
    -- @param icon (string or Material): The icon to display (optional).
    -- @param size (number): The size of the icon (optional).
    -- @param ColorIcon (Color): The color of the icon (optional).
    -- @param x (number): The x-coordinate for positioning.
    -- @param y (number): The y-coordinate for positioning.
    -- @param AlignX (number): The horizontal alignment (optional).
    -- @param AlignY (number): The vertical alignment (optional).
    function DUtils:DrawIconText(text, font, ColorText, icon, size, ColorIcon, x, y, AlignX, AlignY)
        font = font or 'danlib_font_18'
        size = size or 18

        local ColorDefault = color_white
        ColorText = ColorText or ColorDefault
        ColorIcon = ColorIcon or ColorDefault

        local w, h = self:GetTextSize(text, font)

        if icon then
            if (AlignX == TEXT_ALIGN_LEFT) then
                _SimpleText(text, font, size + x, y, ColorText, AlignX, AlignY)
                self:DrawIconOrMaterial(x, y * 0.5, size, icon, ColorIcon)
            elseif (AlignX == TEXT_ALIGN_RIGHT) then
                _SimpleText(text, font, x - size + 16, y, ColorText, AlignX, AlignY)
                self:DrawIconOrMaterial(x, y * 0.5, size, icon, ColorIcon)
            else
                _SimpleText(text, font, x + (size / 2) + 20, y, ColorText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                self:DrawIconOrMaterial(x - w + (x / w), y - 20, size, icon, ColorIcon)
            end
        else
            _SimpleText(text, font, x, y, ColorText, AlignX, AlignY)
        end
    end

    --- Draws two pieces of text with customizable fonts, colors, and alignment.
    -- @param tText1: The first text string to be drawn.
    -- @param fFont1: The font used for the first text. Defaults to 'danlib_font_18'.
    -- @param cColor1: The color of the first text. Defaults to white (255, 255, 255, 255).
    -- @param tText2: The second text string to be drawn.
    -- @param fFont2: The font used for the second text. Defaults to 'danlib_font_18'.
    -- @param cColor2: The color of the second text. Defaults to white (255, 255, 255, 255).
    -- @param x: The x-coordinate for positioning the text.
    -- @param y: The y-coordinate for positioning the text.
    -- @param alignx: Horizontal alignment of the text (e.g., TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER).
    -- @param aligny: Vertical alignment of the text (not utilized in this function but can be included for future use).
    function DUtils:DrawSomeText(tText1, fFont1, cColor1, tText2, fFont2, cColor2, x, y, alignx, aligny)
        -- Set default font and color
        local FontDefault = 'danlib_font_18'
        fFont1 = fFont1 or FontDefault
        fFont2 = fFont2 or FontDefault

        local ColorDefault = color_white
        cColor1 = cColor1 or ColorDefault
        cColor2 = cColor2 or ColorDefault

        -- Get the width of both texts
        local w1 = self:TextSize(tText1, fFont1).w
        local w2 = self:TextSize(tText2, fFont2).w

        -- Draw the first text based on the alignment
        _DrawText(tText1, fFont1, x, y, cColor1, alignx, aligny)

        -- Calculate the position for the second text based on alignment
        local offsetX = 4  -- Space between the texts
        if (alignx == TEXT_ALIGN_LEFT) then
            x = x + w1 + offsetX
        elseif (alignx == TEXT_ALIGN_RIGHT) then
            x = x - w1 - offsetX
        else  -- Center alignment
            x = x + (w1 + w2) * 0.5 + offsetX
        end

        -- Draw the second text
        _DrawText(tText2, fFont2, x, y, cColor2, alignx, aligny)
    end
end

--- Calculates the inverse linear interpolation of a value within a range.
-- @param number pos The position to interpolate.
-- @param number p1 The start of the range.
-- @param number p2 The end of the range.
-- @return number The normalized value between 0 and 1, or 1 if range is zero.
function DUtils:InverseLerp(pos, p1, p2)
    local range = 0
    range = p2 - p1

    if (range == 0) then
        return 1
    end
    return ((pos - p1) / range)
end

do
    --- Safely formats text for drawing.
    -- @param text (string): The text to format.
    -- @return (string): The formatted text, or the original text if not matching.
    -- @source: https://github.com/FPtje/DarkRP/blob/master/gamemode/modules/base/cl_drawfunctions.lua
    local function safeText(text)
        return _match(text, '^#([a-zA-Z_]+)$') and text .. ' ' or text
    end

    --- Draws non-parsed text on the screen.
    -- @param text (string): The text to draw.
    -- @param font (string): The font to use.
    -- @param x (number): The x-coordinate.
    -- @param y (number): The y-coordinate.
    -- @param color (Color): The color of the text.
    -- @param xAlign (number): The horizontal alignment.
    function DUtils:DrawNonParsedText(text, font, x, y, color, xAlign)
        return _DrawText(safeText(text), font, x, y, color, xAlign)
    end
end

--- Draws a rectangle with an outline.
-- @param x (number): The x-coordinate of the rectangle.
-- @param y (number): The y-coordinate of the rectangle.
-- @param w (number): The width of the rectangle.
-- @param h (number): The height of the rectangle.
-- @param color (Color) The color of the rectangle (optional).
-- @param number width The width of the outline (optional).
function DUtils:DrawOutlinedRect(x, y, w, h, color, width)
    _SetDrawColor(color or color_white)
    _DrawOutlinedRect(x or 0, y or 0, w or 0, h or 0, width or 1)
end

function DUtils:OutlinedRect(x, y, w, h, color, width)
    self:DrawOutlinedRect(x, y, w, h, color, width)
end

--- Gets the size of the specified text in the given font.
-- @param text (string): The text to measure.
-- @param font (string): The font to use (optional).
-- @return number, number: The width and height of the text.
function DUtils:GetTextSize(text, font)
    text = text or 'No data'
    text = self:CleanMarkupText(text)
    font = font or 'danlib_font_18'
    _SetFont(font)
    return _GetTextSize(text)
end

--- Returns the width and height of the specified text in the given font.
-- @param text (string): The text to measure.
-- @param font (string): The font to use (optional).
-- @return table A table with width (w) and height (h) of the text.
function DUtils:TextSize(text, font)
    text = self:CleanMarkupText(text or '')
    font = font or 'danlib_font_18'
    _SetFont(font)
    local width, height = _GetTextSize(text)
    return {
        w = width,
        h = height
    }
end

--- Draws a filled rectangle.
-- @param x (number): The x-coordinate of the rectangle.
-- @param y (number): The y-coordinate of the rectangle.
-- @param w (number): The width of the rectangle.
-- @param h (number): The height of the rectangle.
-- @param color (Color): The color of the rectangle (optional).
function DUtils:DrawRect(x, y, w, h, color)
    color = color or color_white
    _SetDrawColor(color)
    _DrawRect(x, y, w, h)
end

--- Draws a line between two points.
-- @param x (number): The starting x-coordinate.
-- @param y (number): The starting y-coordinate.
-- @param eX (number): The ending x-coordinate.
-- @param eY (number): The ending y-coordinate.
-- @param color (Color): The color of the line (optional).
function DUtils:DrawLine(x, y, eX, eY, color)
    color = color or color_white
    _SetDrawColor(color)
    _DrawLine(x, y, eX, eY)
end

do
    -- Set the standard rounding value
    local defaultRoundness = 6

    --- Function to draw a rounded box with the ability to adjust the rounding of the corners
    -- @param x: X-coordinate of the top left corner
    -- @param y: Y-coordinate of the upper left corner
    -- @param w: Width of box
    -- @param h: Height of box
    -- @param colour: Box colour
    -- @param roundTopLeft: Indicates whether the top left corner should be rounded or not
    -- @param roundTopRight: Indicates whether the top right corner should be rounded or not.
    -- @param roundBottomLeft: Indicates if the bottom left corner should be rounded.
    -- @param roundBottomRight: Indicates whether to round the bottom right corner
    local function draw_rounded_box_ex(x, y, w, h, color, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight)
        -- Limit the rounding value so that it does not exceed half of the height
        local roundness = _Clamp(defaultRoundness, 0, h * 0.5)

        -- Checking for zero value of width or height
        if (w <= 0 or h <= 0) then
            return
        end

        -- If rounding is not required, draw a rectangle
        if (roundness == 0) then
            _SetDrawColor(color)
            _DrawRect(x, y, w, h)
        else
            -- Drawing a rounded rectangle
            _RoundedBoxEx(roundness, x, y, w, h, color, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight)
        end
    end

    --- Simplified function for drawing a fully rounded box
    -- @param x: X-coordinate of the top left corner
    -- @param y: Y-coordinate of the top left corner
    -- @param w: Width of the box
    -- @param h: Height of box
    -- @param colour: Box colour
    function DUtils:DrawRoundedBox(x, y, w, h, color)
        -- Draw a rounded box with fully rounded corners
        draw_rounded_box_ex(x, y, w, h, color, true, true, true, true)
    end

    --- Function to draw a box with only the top corners rounded
    -- @param x: X-coordinate of the top left corner
    -- @param y: Y-coordinate of the top left corner
    -- @param w: Width of the box
    -- @param h: Height of the box
    -- @param colour: Box colour
    function DUtils:DrawRoundedTopBox(x, y, w, h, color)
        draw_rounded_box_ex(x, y, w, h, color, true, true, false, false)
    end

    --- Function to draw a box with only the bottom corners rounded
    -- @param x: X-coordinate of the top left corner
    -- @param y: Y-coordinate of the top left corner
    -- @param w: Width of the box
    -- @param h: Height of the box
    -- @param colour: Box colour
    function DUtils:DrawRoundedBottomBox(x, y, w, h, color)
        draw_rounded_box_ex(x, y, w, h, color, false, false, true, true)
    end

    --- Function to draw a box with only the left corners rounded
    -- @param x: X-coordinate of the top left corner
    -- @param y: Y-coordinate of the top left corner
    -- @param w: Width of the box
    -- @param h: Height of the box
    -- @param colour: Box colour
    function DUtils:DrawRoundedLeftBox(x, y, w, h, color)
        draw_rounded_box_ex(x, y, w, h, color, true, false, true, false)
    end

    --- Function to draw a box with only the right corners rounded
    -- @param x: X-coordinate of the top left corner
    -- @param y: Y-coordinate of the top left corner
    -- @param w: Width of the box
    -- @param h: Height of the box
    -- @param colour: Box colour
    function DUtils:DrawRoundedRightBox(x, y, w, h, color)
        draw_rounded_box_ex(x, y, w, h, color, false, true, false, true)
    end
end

--- Draws a polygon on the screen.
-- @param vertices: A table of vertices defining a polygon. Each vertex must be represented as a table with coordinates {x, y}.
-- @param color: The colour of the polygon. The default colour is white (255, 255, 255, 255, 255).
function DUtils:DrawPoly(vertices, color)
    color = color or color_white
    -- Check that the vertex table is not empty and contains at least one vertex
    if (vertices and #vertices > 0) then
        _NoTexture()
        _SetDrawColor(color)
        _DrawPoly(vertices)
    end
end

do
    --- Checks if a string is a valid URL.
    -- @param str (string): The string to check.
    -- @return (boolean): Returns true if the string is a valid URL, false otherwise.
    function DBase:IsURL(str)
        return str:find('https?://[%w-_%.%?%.:/%+=&]+') and true or false
    end

    --- Draws a material at a specified position with optional rotation.
    -- @param x (number): The x-coordinate of the material.
    -- @param y (number): The y-coordinate of the material.
    -- @param w (number): The width of the material.
    -- @param h (number): The height of the material.
    -- @param color (Color): The color of the material (optional).
    -- @param mat (Material): The material to draw (optional).
    -- @param ang (number): The angle for rotation (optional).
    function DUtils:DrawMaterial(x, y, w, h, color, mat, ang)
        color = color or color_white
        mat = mat or _Material('error')

        _SetDrawColor(color)
        _SetMaterial(mat)
        
        if ang then
            _DrawTexturedRectRotated(x, y, w, h, ang)
        else
            _DrawTexturedRect(x, y, w, h)
        end
    end

    --- Draws an icon or material based on the provided parameters.
    -- @param x (number): The x-coordinate for drawing.
    -- @param y (number): The y-coordinate for drawing.
    -- @param size (number): The size of the icon/material.
    -- @param strIcon (string|Material): The icon or material to draw.
    -- @param strIconCol (Color): The color of the icon/material (optional).
    function DUtils:DrawIconOrMaterial(x, y, size, strIcon, strIconCol)
        if _isstring(strIcon) then
            self:DrawIcon(x, y, size, size, strIcon, strIconCol or DBase:Theme('mat', 200))
        else
            self:DrawMaterial(x, y, size, size, strIconCol or DBase:Theme('mat', 200), strIcon)
        end
    end

    --- Draw an auto-sized rounded card with text and an optional icon.
    -- @param x (number): Left coordinate.
    -- @param y (number): Top coordinate.
    -- @param text (string|number): Plain text to measure and draw; markup is not parsed.
    -- @param options (table): Optional font, colors, padding, radius, icon, panel and anchor.
    -- Set outline = false to skip DrawOutlinedRoundedRect while keeping the card background.
    -- @return number, number: The calculated card width and height.
    -- @usage DanLib.Utils:DrawTextCard(20, 20, 'Frontend', { icon = Material('icon16/comments.png') })
    -- @usage DanLib.Utils:DrawTextCard(8, 8, 'Upgrade your plan', { panel = self })
    -- @usage DanLib.Utils:DrawTextCard(w - 6, h * 0.5, 'Matches', { anchor = 'right', centerY = true, panel = self })
    function DUtils:DrawTextCard(x, y, text, options)
        options = options or EMPTY_CARD_OPTIONS
        if (text == nil or text == false) then
            text = ''
        elseif (_type(text) ~= 'string') then
            text = _tostring(text)
        end

        local font = options.font or CARD_DEFAULTS.font
        local textWidth, textHeight
        textWidth, textHeight, font = _getCardTextMetrics(self, text, font)

        local icon = options.icon
        local iconSize = 0
        local iconGap = 0

        if icon then
            iconSize = _getNonNegativeNumber(options.iconSize, textHeight)
            if (iconSize > 0 and text ~= '') then
                iconGap = _getNonNegativeNumber(options.iconGap, CARD_DEFAULTS.iconGap)
            end
        end

        local paddingX, paddingY
        local padding = options.padding
        if (_type(padding) == 'table') then
            paddingX = _getNonNegativeNumber(options.paddingX or padding.x or padding[1], CARD_DEFAULTS.paddingX)
            paddingY = _getNonNegativeNumber(options.paddingY or padding.y or padding[2], CARD_DEFAULTS.paddingY)
        else
            local sharedPadding = _getNonNegativeNumber(padding, CARD_DEFAULTS.paddingX)
            paddingX = _getNonNegativeNumber(options.paddingX, sharedPadding)
            paddingY = _getNonNegativeNumber(options.paddingY, padding == nil and CARD_DEFAULTS.paddingY or sharedPadding)
        end

        local contentHeight = _max(textHeight, iconSize)
        local cardWidth = _ceil(paddingX * 2 + iconSize + iconGap + textWidth)
        local cardHeight = _ceil(paddingY * 2 + contentHeight)
        local radius = _min(_getNonNegativeNumber(options.cornerRadius, CARD_DEFAULTS.radius), cardWidth * 0.5, cardHeight * 0.5)
        local drawX, drawY = x, y
        local panel = options.panel

        if (options.anchor == 'right') then
            drawX = x - cardWidth
        elseif (options.anchor == 'center') then
            drawX = x - cardWidth * 0.5
        end

        if options.centerY then
            drawY = y - cardHeight * 0.5
        end

        local backgroundColor = options.backgroundColor
        if (backgroundColor ~= false) then
            _RoundedBox(radius, drawX, drawY, cardWidth, cardHeight, backgroundColor or CARD_DEFAULTS.backgroundColor)
        end

        local outlineColor = options.outlineColor
        if (options.outline ~= false and outlineColor ~= false) then
            local outlineThickness = _getNonNegativeNumber(options.outlineThickness, CARD_DEFAULTS.outlineThickness)
            if (outlineThickness > 0) then
                local drawColor = outlineColor or CARD_DEFAULTS.outlineColor
                if (panel and panel.DrawOutlinedRoundedRect) then
                    panel:DrawOutlinedRoundedRect(drawX, drawY, cardWidth, cardHeight, radius, outlineThickness, drawColor)
                else
                    surface.DrawOutlinedRoundedRect(drawX, drawY, cardWidth, cardHeight, radius, outlineThickness, drawColor)
                end
            end
        end

        local contentX = drawX + paddingX
        if (icon and iconSize > 0) then
            local iconY = drawY + (cardHeight - iconSize) * 0.5
            self:DrawIconOrMaterial(contentX, iconY, iconSize, icon, options.iconColor or CARD_DEFAULTS.iconColor)
            contentX = contentX + iconSize + iconGap
        end

        if (text ~= '') then
            _SimpleText(text, font, contentX, drawY + cardHeight * 0.5, options.textColor or CARD_DEFAULTS.textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        return cardWidth, cardHeight
    end
end

do
    -- Configuration constants
    local ADAPTIVE_SCALING_CONFIG = {
        MIN_SIZE = 32, -- Minimum icon size (32x32)
        MAX_SIZE = 124, -- Maximum icon size (124x124)
        WIDTH_RATIO = 0.25, -- Parent width ratio for size calculation
        HEIGHT_RATIO = 0.6, -- Parent height ratio for size calculation
        PIXEL_PERFECT = true -- Ensure even pixel dimensions
    }

    --- Calculate adaptive icon size based on parent container dimensions
    -- @param parentWidth (number): Width of the parent container
    -- @param parentHeight (number): Height of the parent container  
    -- @param minSize (number, optional): Minimum size constraint (default: 32)
    -- @param maxSize (number, optional): Maximum size constraint (default: 124)
    -- @param options (table, optional): Additional scaling options
    -- @return (number): Calculated icon size
    function DUtils:CalculateAdaptiveIconSize(parentWidth, parentHeight, minSize, maxSize, options)
        -- Set default values
        minSize = minSize or ADAPTIVE_SCALING_CONFIG.MIN_SIZE
        maxSize = maxSize or ADAPTIVE_SCALING_CONFIG.MAX_SIZE
        options = options or { }
        
        -- Get scaling ratios (allow override via options)
        local widthRatio = options.widthRatio or ADAPTIVE_SCALING_CONFIG.WIDTH_RATIO
        local heightRatio = options.heightRatio or ADAPTIVE_SCALING_CONFIG.HEIGHT_RATIO
        
        -- Calculate base size from parent dimensions
        local widthBasedSize = parentWidth * widthRatio
        local heightBasedSize = parentHeight * heightRatio
        local baseSize = _min(widthBasedSize, heightBasedSize)
        
        -- Apply size constraints
        local adaptiveSize = _max(minSize, _min(maxSize, baseSize))
        
        -- Ensure pixel-perfect rendering (even numbers)
        if ADAPTIVE_SCALING_CONFIG.PIXEL_PERFECT then
            adaptiveSize = _floor(adaptiveSize / 2) * 2
        end

        return adaptiveSize
    end
    
    --- Enhanced DrawIcon function with adaptive scaling support
    -- @param x (number): X position
    -- @param y (number): Y position  
    -- @param parentW (number): Parent container width
    -- @param parentH (number): Parent container height
    -- @param icon (string): Icon identifier
    -- @param color (Color): Icon color
    -- @param customSize (number, optional): Override calculated size
    -- @param options (table, optional): Additional options
    -- @return (number): Final icon size used
    function DUtils:DrawAdaptiveIcon(x, y, parentW, parentH, icon, color, customSize, options)
        options = options or { }
        
        -- Calculate or use provided size
        local iconSize = customSize or self:CalculateAdaptiveIconSize(parentW, parentH, options.minSize, options.maxSize, options)
        -- Calculate centered position if requested
        local finalX, finalY = x, y
        if options.centerX then
            finalX = x + (parentW - iconSize) * 0.5
        end

        if options.centerY then
            finalY = y + (parentH - iconSize) * 0.5
        end
        
        -- Use existing DrawIcon function with calculated parameters
        self:DrawIcon(finalX, finalY, iconSize, iconSize, icon, color)
        return iconSize
    end

    --- Batch calculate adaptive sizes for multiple containers
    --- Useful for optimizing multiple icon calculations
    -- @param containers (table): Array of {width, height} pairs
    -- @param options (table, optional): Scaling options
    -- @return (table): Array of calculated icon sizes
    function DUtils:BatchCalculateAdaptiveSizes(containers, options)
        local results = { }
        for i, container in _ipairs(containers) do
            results[i] = self:CalculateAdaptiveIconSize(container[1], container[2], options and options.minSize, options and options.maxSize, options)
        end
        return results
    end
    
    --- Get scaling information for debugging/monitoring
    -- @param parentW (number): Parent width
    -- @param parentH (number): Parent height
    -- @return (table): Scaling information
    function DUtils:GetAdaptiveScalingInfo(parentW, parentH)
        local size = self:CalculateAdaptiveIconSize(parentW, parentH)
        return {
            parentWidth = parentW,
            parentHeight = parentH,
            calculatedSize = size,
            scaleFactor = size / ADAPTIVE_SCALING_CONFIG.MIN_SIZE,
            isMinSize = (size == ADAPTIVE_SCALING_CONFIG.MIN_SIZE),
            isMaxSize = (size == ADAPTIVE_SCALING_CONFIG.MAX_SIZE),
            config = ADAPTIVE_SCALING_CONFIG
        }
    end
end

do
    --- Sets the parameters for the operation of the cStepsil.
    -- @param stencilValue: Value for stencil, defaults to 1.
    local function SetupStencil(stencilValue)
        _renderSetStencilWriteMask(1)
        _renderSetStencilTestMask(1)
        _renderSetStencilFailOperation(STENCILOPERATION_REPLACE)
        _renderSetStencilPassOperation(STENCILOPERATION_ZERO)
        _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
        _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_NEVER)
        _renderSetStencilReferenceValue(stencilValue)
    end

    --- Performs operations on the mask and draw function.
    -- @param mask: Function for drawing a mask.
    -- @param func: Function for rendering in the mask area.
    -- @param stencil: Value for stencil, defaults to 1.
    function DUtils:DrawMask(mask, func, stencil)
        -- Use the default value if not passed.
        stencil = stencil or 1

        _renderClearStencil()
        _renderSetStencilEnable(true)

        -- Customising the stencil for the mask.
        SetupStencil(stencil)

            -- Drawing the mask.
            _SetDrawColor(color_white)
            _NoTexture()
            mask()

        -- Set parameters for drawing inside the mask.
        _renderSetStencilFailOperation(STENCILOPERATION_ZERO)
        _renderSetStencilPassOperation(STENCILOPERATION_REPLACE)
        _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
        _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_EQUAL)
        _renderSetStencilReferenceValue(stencil)

            -- We perform drawing in the mask area.
            func()

        _renderSetStencilEnable(false)
        -- Clearing the stencil.
        _renderClearStencil()
    end

    --- Performs operations with the inverse mask and draw function.
    -- @param maskFn: Function for drawing the mask.
    -- @param drawFn: Function for rendering in the inverse region of the mask.
    function DUtils:DrawMaskInverse(maskFn, drawFn)
        _renderClearStencil()
        _renderSetStencilEnable(true)
        _renderDepthRange(0, 1)

            -- Customising the stencil for the mask.
            SetupStencil(1)
            -- Drawing the mask.
            maskFn()

        -- Set parameters for drawing outside the mask.
        _renderSetStencilFailOperation(STENCILOPERATION_REPLACE)
        _renderSetStencilPassOperation(STENCILOPERATION_REPLACE)
        _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
        _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_EQUAL)
        _renderSetStencilReferenceValue(0)

            -- We perform drawing in the inverse region of the mask.
            drawFn()

        _renderDepthRange(0, 1)
        _renderSetStencilEnable(false)
        -- Clearing the stencil.
        _renderClearStencil()
    end
end

do
    -- Cache for calculating cross-section sizes (to avoid repeated calculations)
    local gradientMatR = _Material('gui/gradient')
    local gradientMatU = _Material('gui/gradient_up') 
    local gradientMatD = _Material('gui/gradient_down')

    -- Cache for calculating section sizes (avoiding repeated calculations)
    local sectionSizeCache = { }

    -- Draw a two-color gradient overlay within a rounded-rectangle polygon.
    -- A rectangular textured overlay reaches the square outer bounds after
    -- the rounded base has been drawn, which is why the trailing corners lose
    -- their rounding.
    local function _drawRoundedGradientOverlay(horizontal, x, y, w, h, radius, color, material)
        radius = _Clamp(_tonumber(radius) or 8, 0, _min(w, h) * 0.5)
        _SetMaterial(material)
        _SetDrawColor(color.r, color.g, color.b, color.a or 255)

        if (radius <= 0) then
            if (horizontal) then
                _DrawTexturedRectUV(x, y, w, h, 1, 0, 0, 1)
            else
                _DrawTexturedRect(x, y, w, h)
            end
            return
        end

        local vertices = { }
        local segments = 8
        -- Clockwise quarter-arcs. The polygon itself clips the gradient
        -- material to the rounded silhouette without touching stencil state.
        local corners = {
            { x + w - radius, y + radius, -90, 0 },
            { x + w - radius, y + h - radius, 0, 90 },
            { x + radius, y + h - radius, 90, 180 },
            { x + radius, y + radius, 180, 270 },
        }

        for cornerIndex, corner in _ipairs(corners) do
            local firstStep = cornerIndex == 1 and 0 or 1
            for step = firstStep, segments do
                local angle = _rad(corner[3] + (corner[4] - corner[3]) * step / segments)
                local px = corner[1] + _cos(angle) * radius
                local py = corner[2] + _sin(angle) * radius
                local u = horizontal and (1 - (px - x) / w) or ((px - x) / w)
                local v = (py - y) / h
                vertices[#vertices + 1] = {
                    x = px,
                    y = py,
                    u = u,
                    v = v,
                }
            end
        end

        _DrawPoly(vertices)
    end

    --- Draws a multi-color gradient with rounded corners
    -- @param x (number): X coordinate of the upper-left corner
    -- @param y (number): Y is the coordinate of the upper-left corner  
    -- @param w (number): Gradient width (must be > 0)
    -- @param h (number): Gradient height (must be > 0)
    -- @param direction (number): The direction of the gradient:
    --         0 = horizontal (from left to right)
    --         1 = vertical (top to bottom)
    -- @param radius (number): The radius of the rounded corners (by default 8)
    -- @param ... (Color): Gradient colors (minimum 2 colors) Odd indexes are the base colors Even indexes are the colors of the transitions
    -- @example
    --     -- Horizontal gradient with rounded corners
    --     DUtils:DrawGradientBox(0, 0, 200, 100, 0, 8, _unpack{ Color(30, 144, 255), Color(255, 140, 0) })
    --    
    --     -- Vertical gradient with strongly rounded corners
    --     DUtils:DrawGradientBox(0, 0, 200, 100, 1, 16, _unpack{ Color(255, 0, 0), Color(0, 255, 0), Color(0, 0, 255) })
    -- 
    -- @note For optimal performance, use an even number of colors.
    -- @since 2.1
    function DUtils:DrawGradientBox(direction, x, y, w, h, radius, ...)
        local colors = { ... }
        local colorCount = #colors
        
        -- If there are less than 2 colors, we use the default colors (blue-orange)
        if (colorCount < 2) then
            colors = { _Color(30, 144, 255, 255), _Color(255, 140, 0, 255) }
            colorCount = 2
        end
        
        -- Default radius value
        radius = radius or 8
        
        -- Determining the orientation of the gradient
        local horizontal = direction ~= 1
        local dimension = horizontal and w or h

        -- A single transition spans the entire box. Draw its overlay as a
        -- textured rounded polygon so the last color cannot square off the
        -- right/bottom corners. Keep the existing multi-stop path unchanged.
        if (colorCount == 2) then
            local roundedRadius = _Clamp(_tonumber(radius) or 8, 0, _min(w, h) * 0.5)
            _RoundedBox(roundedRadius, x, y, w, h, colors[1])
            _drawRoundedGradientOverlay(horizontal, x, y, w, h, roundedRadius, colors[2], horizontal and gradientMatR or gradientMatU)
            return
        end
        
        -- Cached calculation of the section size
        local cacheKey = colorCount .. '_' .. dimension
        local secSize = sectionSizeCache[cacheKey]
        if (not secSize) then
            secSize = _ceil(dimension / _ceil(colorCount * 0.5))
            sectionSizeCache[cacheKey] = secSize
        end
        
        -- Processing only odd indexes (base colors)
        local currentPos = (horizontal and x or y) - secSize
        local colorIndex = 1
        
        while colorIndex <= colorCount do
            currentPos = currentPos + secSize
            local color = colors[colorIndex]
            
            -- Draw a rounded rectangle instead of the usual one
            if horizontal then
                _RoundedBox(radius, currentPos, y, secSize, h, color)
            else
                _RoundedBox(radius, x, currentPos, w, secSize, color)
            end
            
            colorIndex = colorIndex + 2 -- Moving on to the next odd index
        end
        
        -- We process only even indexes (transition colors)
        currentPos = (horizontal and x or y) - secSize
        colorIndex = 2
        
        while colorIndex <= colorCount do
            currentPos = currentPos + secSize
            local color = colors[colorIndex]
            
            _SetDrawColor(color.r, color.g, color.b, color.a)
            
            -- The first gradient transition
            _SetMaterial(horizontal and gradientMatR or gradientMatU)
            
            if horizontal then
                _DrawTexturedRectUV(currentPos, y, secSize, h, 1, 0, 0, 1)
            else
                _DrawTexturedRect(x, currentPos, w, secSize)
            end
            
            -- The second gradient transition (if there is a next color)
            if colors[colorIndex + 1] then
                _SetMaterial(horizontal and gradientMatR or gradientMatD)
                
                if horizontal then
                    _DrawTexturedRect(currentPos + secSize, y, secSize, h)
                else
                    _DrawTexturedRect(x, currentPos + secSize, w, secSize)
                end
            end
            
            colorIndex = colorIndex + 2 -- Goes to the next even index.
        end
    end

    -- @param x (nember): The X integer coordinate.
    -- @param y (nember): The Y integer coordinate.
    -- @param width (nember): The integer width of the rectangle.
    -- @param height (nember): The integer height of the rectangle.
    -- @param startU (nember): The U texture mapping of the rectangle origin.
    -- @param startV (nember): The V texture mapping of the rectangle origin.
    -- @param endU (nember): The U texture mapping of the rectangle end.
    -- @param endV (nember): The V texture mapping of the rectangle end.
    function DUtils:DrawTextureGradient(x, y, width, height, startU, startV, endU, endV, color, texture)
        color = color or DBase:Theme('secondary_dark')
        texture = texture or 'vgui/alpha-back'
        _SetTexture(_GetTextureID(texture))
        _SetDrawColor(color)
        _DrawTexturedRectUV(x, y, width, height, startU, startV, endU, endV)
    end

    --- Draws a gradient rectangle on the screen.
    -- @param x (number) X-axis position.
    -- @param y (number) Y-axis position.
    -- @param w (number) Width of the rectangle.
    -- @param h (number) Height of the rectangle.
    -- @param dir (string) Gradient direction ('BOTTOM', 'LEFT', 'RIGHT', 'TOP').
    -- @param colour (Color) The colour of the gradient (white by default).
    function DUtils:DrawGradient(x, y, w, h, dir, color)
        color = color or color_white -- Set default colour if not specified

        local gradient
        if (dir == BOTTOM) then
            gradient = DMaterial['grad_u']
        elseif (dir == LEFT) then
            gradient = DMaterial['grad_l']
        elseif (dir == RIGHT) then
            gradient = DMaterial['grad_r']
        else
            gradient = DMaterial['grad_d']
        end

        -- Drawing the gradient material
        self:DrawMaterial(x, y, w, h, color, gradient)
    end
end

do
    --- Draws a circle on the screen.
    -- @param sx: The X-coordinate of the centre of the circle.
    -- @param sy: The Y-coordinate of the center of the circle.
    -- @param radius: The radius of the circle.
    -- @param seg: The number of segments to draw the circle. The default value is 30.
    -- @param color: The colour of the circle. The default colour is white.
    -- @param angle: The angle of rotation of the circle in radians. The default value is 0.
    -- @return: Table with the coordinates of the vertices of the circle.
    function DUtils:DrawCircle(sx, sy, radius, seg, color, angle)
        -- Set the default colour
        color = color or color_white
        -- Set the default number of segments
        seg = seg or 30
        if (seg <= 0) then
            return { }
        end

        local cir = { }
        -- Angle in radians
        local ang = -_rad(angle or 0)
        local c = _cos(ang)
        local s = _sin(ang)

        -- Circle vertex generation
        for i = 0, 360, 360 / seg do
            local radd = _rad(i)
            local x = _cos(radd)
            local y = _sin(radd)

            local tempx = x * radius * c - y * radius * s + sx
            y = x * radius * s + y * radius * c + sy
            x = tempx

            -- u or v -- Placeholder for texture coordinates
            cir[#cir + 1] = {
                x = x,
                y = y,
                u = 0,
                v = 0
            }
        end

        -- Checking that the circle contains at least one vertex
        if (#cir > 0) then -- (cir and #cir > 0)
            _NoTexture()
            _SetDrawColor(color)
            _DrawPoly(cir)
        end

        return cir -- Return the table with the vertices of the circle
    end

    --- Calculates the coordinates of the vertices of the circle.
    -- @param sx: The X-coordinate of the centre of the circle.
    -- @param sy: The Y-coordinate of the center of the circle.
    -- @param radius: The radius of the circle.
    -- @param seg: The number of segments to calculate the circle. The default value is 30.
    -- @param angle: The angle of rotation of the circle in radians. The default value is 0.
    -- @return: Table with the coordinates of the vertices of the circle.
    function DUtils:CalculateCircle(sx, sy, radius, seg, angle)
        -- Set the default number of segments
        seg = seg or 30
        if (seg <= 0) then
            return { }
        end

        local cir = { }
        -- Angle in radians
        local ang = -_rad(angle or 0)
        local c = _cos(ang)
        local s = _sin(ang)

        -- Circle vertex generation
        for i = 0, 360, 360 / seg do
            local radd = _rad(i)
            local x = _cos(radd)
            local y = _sin(radd)

            local tempx = x * radius * c - y * radius * s + sx
            y = x * radius * s + y * radius * c + sy
            x = tempx

            -- u or v -- Placeholder for texture coordinates
            cir[#cir + 1] = {
                x = x,
                y = y,
                u = 0,
                v = 0
            }
        end

        -- Return the table with the vertices of the circle
        return cir
    end

    --- Draws an arc on the screen.
    -- @param x: The X-coordinate of the arc centre.
    -- @param y: The Y-coordinate of the arc center.
    -- @param ang: Angle of arc origin in degrees.
    -- @param p: Arc length in degrees.
    -- @param rad: Radius of arc.
    -- @param color: Arc colour. The default colour is white.
    -- @param seg: The number of segments to draw the arc. The default value is 80.
    -- @source: TDLib https://github.com/Threebow/tdlib/blob/master/tdlib.lua#L39
    function DUtils:DrawArcT(x, y, ang, p, rad, color, seg)
        -- Set the default number of segments
        seg = seg or 80
        if (seg <= 0) then
            return
        end

        -- Set the default colour
        color = color or color_white
        -- Correcting the angle
        ang = (-ang) + 180
        local circle = { }

        -- Add the starting point of the arc
        DTable:Add(circle, {
            x = x,
            y = y
        })

        -- Arc point generation
        for i = 0, seg do
            local a = _rad((i / seg) * -p + ang)
            DTable:Add(circle, {
                x = x + _sin(a) * rad,
                y = y + _cos(a) * rad
            })
        end

        -- Set the colour and disable the texture for rendering
        _NoTexture()
        _SetDrawColor(color)
        _DrawPoly(circle)
    end

    --- Builds and returns the vertex points for a circular wedge.
    -- @param x (number): The x-coordinate of the center of the wedge.
    -- @param y (number): The y-coordinate of the center of the wedge.
    -- @param radius (number): The radius of the wedge.
    -- @param angle (number): The angle of the wedge in degrees.
    -- @param direction (number): The direction of the wedge in radians.
    -- @param res (number): The resolution or number of segments to create the wedge.
    -- @return (table): A table containing the points that define the wedge.
    function DUtils:DrawWedge(x, y, radius, angle, direction, res)
        local points = { }
        DTable:Add(points, {
            x = x,
            y = y
        }) -- Add the center point

        local processedRes = _ceil(angle * res)  -- Calculate the number of segments
        if (processedRes <= 0) then
            return points
        end

        for i = 0, processedRes do
            -- Calculate the current angle in radians
            local currentAngle = _rad(i * (angle / processedRes) + direction)
            -- Calculate the current point's coordinates
            local curX = x + _cos(currentAngle) * radius
            local curY = y + _sin(currentAngle) * radius
            DTable:Add(points, {
                x = curX,
                y = curY
            })  -- Add the calculated point to the table
        end

        return points -- Return the table of points
    end

    --- Draws a masked border shape at a specified position.
    -- @param xpos (number): The x-coordinate for the border.
    -- @param ypos (number): The y-coordinate for the border.
    -- @param color (Color): The color of the border (optional).
    function DUtils:MaskBorder(xpos, ypos, color)
        color = color or color_white

        local mask = {
            { x = xpos,  y = ypos },
            { x = xpos + 5, y = ypos + 10 },
            { x = xpos - 10, y = ypos + 45 },
            { x = xpos - 20, y = ypos + 50 },
        }
        _SetDrawColor(color)
        _NoTexture()
        _DrawPoly(mask)
    end
end

do
    --- Manipulates the given color by adjusting its hue, saturation, and value.
    -- @param color (Color): The original color to manipulate.
    -- @param deltaH (number): The change in hue (degrees, 0-360).
    -- @param deltaS (number): The change in saturation (0 to 1).
    -- @param deltaV (number): The change in value (0 to 1).
    -- @return (Color): The new color after manipulation.
    function DUtils:ManipulateColor(color, deltaH, deltaS, deltaV)
        -- Convert the original color to HSV
        local h, s, v = _ColorToHSV(color)
        -- Adjust the hue, saturation, and value while clamping the results to valid ranges
        local newH = _Clamp(h + deltaH, 0, 360) -- Clamp hue to [0, 360]
        local newS = _Clamp(s + deltaS, 0, 1) -- Clamp saturation to [0, 1]
        local newV = _Clamp(v + deltaV, 0, 1) -- Clamp value to [0, 1]
        -- Convert back to color from the manipulated HSV values and return
        return _HSVToColor(newH, newS, newV)
    end

    --- Adjusts the color values to improve visibility and returns a Color object.
    -- This function modifies the RGB values if they are below a certain threshold 
    -- to ensure they are rendered correctly in the GMod environment.
    -- @param r (number): The red component of the color (0-255).
    -- @param g (number): The green component of the color (0-255).
    -- @param b (number): The blue component of the color (0-255).
    -- @param a (number): The alpha (transparency) component of the color (0-255).
    -- @return (Color): A Color object with the adjusted values.
    function DUtils:UiColor(r, g, b, a)
        r = r < 90 and (0.916 * r + 7.8252) or r
        g = g < 90 and (0.916 * g + 7.8252) or g
        b = b < 90 and (0.916 * b + 7.8252) or b
        return _Color(r, g, b, a)
    end

    --- Linear interpolation between two colours.
    -- @param frac (number) A value from 0 to 1 specifying the degree of interpolation.
    -- @param from (Color) Starting colour.
    -- @param to (Color) The final colour.
    -- @return (Color) The resulting colour after interpolation.
    function DUtils:LerpColor(frac, from, to)
        -- Check that the frac is between 0 and 1
        frac = _Clamp(frac, 0, 1)

        -- Perform linear interpolation for each colour component
        local r = _Lerp(frac, from.r, to.r)
        local g = _Lerp(frac, from.g, to.g)
        local b = _Lerp(frac, from.b, to.b)
        local a = _Lerp(frac, from.a, to.a)
        return self:UiColor(r, g, b, a)
    end

    -- @source   Link: https://pastebin.pl/view/1f4f3e55
    local colorCorrection = {
        [0] = 0, 5, 8, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22,
        22, -- lost 15
        23, 24, 25, 26, 27, 28,
        28, -- lost 22
        29, 30, 31, 32, 33, 34, 35,
        35, -- lost 30
        36, 37, 38, 39, 40, 41, 42,
        42, -- lost 38
        43, 44, 45, 46, 47, 48, 49, 50, 51,
        51, -- lost 48
        52, 53, 54, 55, 56, 57, 58, 59, 60,
        60, -- lost 58
        61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73,
        73, -- lost 72
        74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88,
        88, -- lost 88
        89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109,
        109, -- lost 110
        111,
        111, -- lost 112
        113,
        113, -- lost 114
        114, 115, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 126, 127, 128, 129, 130, 131, 132,
        133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143, 144, 145, 146, 147, 148, 149, 150, 151,
        152, 153, 154, 155, 156, 157,
        157, -- lost 159
        158, 159, 160, 162, 163, 164, 165,
        165, -- lost 167
        167, 168,
        168, -- lost 170
        170,
        170, -- lost 172
        172,
        172, -- lost 174
        174,
        174, -- lost 176
        176, 177,
        177, -- lost 179
        178, 180, 181, 182, 183, 184, 185, 186, 187, 188, 189, 190, 191, 192, 193, 194, 195, 196, 197,
        198, 199, 200, 201, 202, 203, 204, 205, 206, 207, 208, 209, 210, 211, 212, 213, 214, 215, 216,
        217, 218, 219, 220, 221, 222, 223, 224, 225, 226, 227, 228, 229, 230, 231, 232, 233, 234, 236, 237,
        237, -- lost 238
        238, 239, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 253, 254, 255
    }
     
    --- Corrects RGB values using a predefined color correction table.
    -- This function ensures that the color values are within a valid range and 
    -- applies a correction based on the colorCorrection table to enhance rendering.
    -- @param r (number): The red component of the color (0-255).
    -- @param g (number): The green component of the color (0-255).
    -- @param b (number): The blue component of the color (0-255).
    -- @param a (number): The alpha (transparency) component of the color (0-255).
    -- @return (Color): A Color object with the corrected values.
    function DUtils:ColorCorrected(r, g, b, a)
        r = r or 0
        g = g or 0
        b = b or 0
        a = a or 255
        return self:UiColor(colorCorrection[_Clamp(_floor(_tonumber(r)), 0, 255)], colorCorrection[_Clamp(_floor(_tonumber(g)), 0, 255)], colorCorrection[_Clamp(_floor(_tonumber(b)), 0, 255)], _Clamp(_floor(_tonumber(a)), 0, 255))
    end

    --- Converts a hexadecimal colour string to a Color object.
    -- Returns `fallback` (or white) when the value is not a valid six-digit hex colour.
    -- @param hex (string): Hex colour, with or without leading '#' (e.g. '#754fd6', 'e07e22')
    -- @param alpha (number|nil): Alpha channel (optional, default 255)
    -- @param fallback (Color|nil): Returned when hex is nil or malformed (optional, default white)
    -- @return Color
    function DUtils:HexColor(hex, alpha, fallback)
        hex = _type(hex) == 'string' and hex:gsub('#', '') or ''
        if (#hex < 6 or not _match(hex:sub(1, 6), '^%x%x%x%x%x%x$')) then
            return fallback or _Color(255, 255, 255, alpha or 255)
        end
        return self:UiColor(_tonumber('0x' .. hex:sub(1, 2)) or 0, _tonumber('0x' .. hex:sub(3, 4)) or 0, _tonumber('0x' .. hex:sub(5, 6)) or 0, alpha or 255)
    end

    --- Converts a Color object to a lowercase hex string (#rrggbb).
    -- @param c (Color): The colour to convert.
    -- @param fallback (string|nil): Returned when c is nil (optional, default '#ffffff')
    -- @return string: e.g. '#e07e22'
    function DUtils:ColorToHex(c, fallback)
        if (not c) then
            return fallback or '#ffffff' 
        end
        return _format('#%02x%02x%02x', c.r or 0, c.g or 0, c.b or 0)
    end

    --- Converts RGB values to decimal representation
    -- @param r (number): Red component (0-255)
    -- @param g (number): Green component (0-255)
    -- @param b (number): Blue component (0-255)
    -- @return number: Decimal representation of colour
    -- Example:
    --      local colorDecimal = base.ColorDecimal(21, 21, 21)  -- Get the decimal value of the colour
    --      local material = CreateMaterial('my_material', 'UnlitGeneric', {
    --          ['$basetexture'] = 'white',
    --          ['$color'] = colorDecimal -- Use the decimal value of the colour
    --      })
    function DUtils:ColorDeciminal(r, g, b)
        r = _bitBand(_bitLshift(r, 16), 0xFF0000)
        g = _bitBand(_bitLshift(g, 8), 0x00FF00)
        b = _bitBand(b, 0x0000FF)
        return _bitBor(_bitBor(r, g), b)
    end

    --- Converts HSL to RGB
    -- @param h (number): Colour tone (0-360)
    -- @param s (number): Saturation (0-1)
    -- @param l (number): Lightness (0-1)
    -- @return number, number, number: RGB values (0-255)
    -- Note: RGBtoHSL returns saturation and lightness as percentages; divide them by 100 before passing them here.
    function DUtils:HSLtoRGB(h, s, l)
        local r, g, b

        if (s == 0) then
            r, g, b = l, l, l -- achromatic
        else
            local function hue2rgb(p, q, t)
                if (t < 0) then
                    t = t + 1
                end

                if (t > 1) then
                    t = 
                    t - 1
                end

                if (t < 1 / 6) then
                    return p + (q - p) * 6 * t
                elseif (t < 1 / 2) then
                    return q
                elseif (t < 2 / 3) then
                    return p + (q - p) * (2/3 - t) * 6
                else 
                    return p
                end
            end

            local q = l < 0.5 and l * (1 + s) or l + s - l * s
            local p = 2 * l - q
            r = hue2rgb(p, q, h / 360 + 1/3)
            g = hue2rgb(p, q, h / 360)
            b = hue2rgb(p, q, h / 360 - 1/3)
        end
        return _floor(r * 255), _floor(g * 255), _floor(b * 255)
    end

    --- Converts RGB to HSL
    -- @param r (number): Red component (0-255)
    -- @param g (number): Green component (0-255)
    -- @param b (number): Blue component (0-255)
    -- @return number, number, number: HSL values (h: 0-360, s: 0-100, l: 0-100)
    function DUtils:RGBtoHSL(r, g, b)
        r = r / 255
        g = g / 255
        b = b / 255

        local max = _max(r, g, b)
        local min = _min(r, g, b)
        local h, s, l = 0, 0, (max + min) / 2

        if (max == min) then
            h = 0 -- achromatic
        else
            local d = max - min
            s = l > 0.5 and d / (2 - max - min) or d / (max + min)
            if (max == r) then
                h = (g - b) / d + (g < b and 6 or 0)
            elseif (max == g) then
                h = (b - r) / d + 2
            elseif (max == b) then
                h = (r - g) / d + 4
            end
            h = h / 6
        end
        return _floor(h * 360), _floor(s * 100), _floor(l * 100)
    end

    --- Converts HSV to RGB
    -- @param h (number): Colour tone (0-360)
    -- @param s (number): Saturation (0-1)
    -- @param v (number): Value (brightness) (0-1)
    -- @return number, number, number: RGB values (0-255)
    function DUtils:HSVtoRGB(h, s, v)
        local r, g, b
        local i = _floor(h / 60) % 6
        local f = h / 60 - _floor(h / 60)
        local p = v * (1 - s)
        local q = v * (1 - f * s)
        local t = v * (1 - (1 - f) * s)

        if (i == 0) then
            r, g, b = v, t, p
        elseif (i == 1) then
            r, g, b = q, v, p
        elseif (i == 2) then
            r, g, b = p, v, t
        elseif (i == 3) then
            r, g, b = p, q, v
        elseif (i == 4) then
            r, g, b = t, p, v
        elseif (i == 5) then
            r, g, b = v, p, q
        end
        return _floor(r * 255), _floor(g * 255), _floor(b * 255)
    end

    --- Converts CMYK to RGB
    -- @param c (number): Percentage of cyan (0-1)
    -- @param m (number): Percentage of magenta (0-1)
    -- @param y (number): Percent yellow (0-1)
    -- @param k (number): Percentage of black (0-1)
    -- @return number, number, number: RGB values (0-255)
    function DUtils:CMYKtoRGB(c, m, y, k)
        local r = 255 * (1 - c) * (1 - k)
        local g = 255 * (1 - m) * (1 - k)
        local b = 255 * (1 - y) * (1 - k)
        return r, g, b
    end

    --- Converts RGB to CMYK
    -- @param r (number): Red component (0-255)
    -- @param g (number): Green component (0-255)
    -- @param b (number): Blue component (0-255)
    -- @return number, number, number, number, number: CMYK values (c: 0-100, m: 0-100, y: 0-100, k: 0-100)
    function DUtils:RGBtoCMYK(r, g, b)
        local c = 1 - (r / 255)
        local m = 1 - (g / 255)
        local y = 1 - (b / 255)
        local k = _min(c, _min(m, y))
        
        if (k < 1) then
            c = (c - k) / (1 - k)
            m = (m - k) / (1 - k)
            y = (y - k) / (1 - k)
        else
            c, m, y = 0, 0, 0
        end

        return _floor(c * 100), _floor(m * 100), _floor(y * 100), _floor(k * 100)
    end

    --- Parses colour values from a string depending on the specified format.
    -- @param input (string): A string containing comma-separated colour values.
    -- @param type (string): The type of format to use for parsing. Possible values are 'CMYK', 'HSV', 'HSL', 'HEX', 'RGB'.
    -- @return The parsed components; HEX and RGB return (r, g, b, a), with a defaulting to 255. Invalid input or an unknown format returns four nil values.
    function DUtils:ParseColor(input, type)
        if (_type(input) ~= 'string') then
            return nil, nil, nil, nil
        end

        if (type == 'CMYK') then
            local c, m, y, k = input:match('(%d+),%s*(%d+),%s*(%d+),%s*(%d+)')
            return _tonumber(c), _tonumber(m), _tonumber(y), _tonumber(k)
        elseif (type == 'HSV') then
            local h, s, v = input:match('(%d+),%s*(%d+),%s*(%d+)')
            return _tonumber(h), _tonumber(s), _tonumber(v)
        elseif (type == 'HSL') then
            local h, s, l = input:match('(%d+),%s*(%d+),%s*(%d+)')
            return _tonumber(h), _tonumber(s), _tonumber(l)
        elseif (type == 'HEX') then
            local hex = input:match('^#?(%x%x%x%x%x%x)$')
            if (hex) then
                local r = _tonumber(hex:sub(1, 2), 16)
                local g = _tonumber(hex:sub(3, 4), 16)
                local b = _tonumber(hex:sub(5, 6), 16)
                return r, g, b, 255 -- Full opacity by default
            end
            return nil, nil, nil, nil
        elseif (type == 'RGB') then
            -- Removing extra spaces and separating values
            input = input:gsub('^%s*(.-)%s*, ', '%1') -- Removing spaces at the beginning and end
            input = input:gsub('%s*,%s*', ',') -- Removing spaces around a comma
            input = input:gsub('%s+', '') -- Removing extra spaces

            -- Checking for numbers and commas only
            if (not input:match('^[%d,]*$')) then
                return nil, nil, nil, nil
            end

            -- Separation of values
            local values = { }
            for value in _gmatch(input, '([^,]+)') do
                DTable:Add(values, value)
            end

            -- Limiting the number of values to 4 (r, g, b, a)
            if (#values > 4) then
                return nil, nil, nil, nil
            end

            -- Convert values to numbers and replace empty values with 0
            local r, g, b, a = 0, 0, 0, 255 -- Default values (a = 255 for full opacity)
            for i = 1, #values do
                if (values[i] and values[i] ~= '') then
                    local num = _tonumber(values[i])
                    if num then
                        if (num < 0 or num > 255) then
                            return nil, nil, nil, nil
                        end

                        if i == 1 then 
                            r = num
                        elseif (i == 2) then
                            g = num
                        elseif (i == 3) then
                            b = num
                        elseif (i == 4) then
                            a = num
                        end
                    else
                        return nil, nil, nil, nil
                    end
                end
            end
            -- Return parsed RGB values
            return r, g, b, a
        end
        return nil, nil, nil, nil -- Return nil if the type is not recognised
    end
end

do
    --- Draws the arc.
    -- @param cx: X coordinate of the arc centre.
    -- @param cy: Y coordinate of the arc centre.
    -- @param radius: The radius of the arc.
    -- @param thickness: Arc thickness.
    -- @param startang: Start angle in degrees.
    -- @param endang: End angle in degrees.
    -- @param roughness: The level of detail of the arc.
    -- @param colour: Arc colour.
    function DUtils:DrawArc(cx, cy, radius, thickness, startang, endang, roughness, color)
        _SetDrawColor(color or color_white)
        self:SurfaceDrawArc(self:PrecacheArc(cx, cy, radius, thickness, startang, endang, roughness))
    end

    --- Draws a pre-prepared arc.
    -- @param arc: A table of points representing the arc.
    function DUtils:SurfaceDrawArc(arc)
        _NoTexture()
        for k, v in _ipairs(arc) do
            _DrawPoly(v)
        end
    end

    --- Prepares the points for the arc.
    -- @param cx: X coordinate of the arc centre.
    -- @param cy: Y coordinate of the arc centre.
    -- @param radius: Arc radius.
    -- @param thickness: Arc thickness.
    -- @param startang: Start angle in degrees.
    -- @param endang: End angle in degrees.
    -- @param roughness: The level of detail of the arc.
    -- @return: A table containing the triangles to draw the arc.
    function DUtils:PrecacheArc(cx, cy, radius, thickness, startang, endang, roughness)
        local triarc = { }
        if (radius <= 0) then
            return triarc
        end

        -- Setting the minimum detail
        local step = _max(roughness or 1, 1)
        startang = startang or 0
        endang = endang or 0

        -- Determining the direction of corner traversal
        if (startang > endang) then step = -step end

        -- Points of the inner arc
        local inner = { }
        local r = radius - thickness

        -- Creating the points of the inner arc
        for deg = startang, endang, step do
            local rad = _rad(deg)
            local ox, oy = cx + (_cos(rad) * r), cy + (-_sin(rad) * r)
            DTable:Add(inner, {
                x = ox,
                y = oy,
                u = (ox - cx) / radius + 0.5,
                v = (oy - cy) / radius + 0.5
            })
        end

        -- Points of the outer arc
        local outer = { }

        -- Creating external arc points
        for deg = startang, endang, step do
            local rad = _rad(deg)
            local ox, oy = cx + (_cos(rad) * radius), cy + (-_sin(rad) * radius)
            DTable:Add(outer, {
                x = ox,
                y = oy,
                u = (ox - cx) / radius + 0.5,
                v = (oy - cy) / radius + 0.5
            })
        end

        -- Create two valid triangles for each pair of adjacent arc points.
        for i = 1, #inner - 1 do
            local innerStart = inner[i]
            local innerEnd = inner[i + 1]
            local outerStart = outer[i]
            local outerEnd = outer[i + 1]

            DTable:Add(triarc, { outerStart, innerStart, innerEnd })
            DTable:Add(triarc, { outerEnd, outerStart, innerEnd })
        end

        return triarc
    end
end

do
    -- Crop text if it exceeds the specified width
    -- @param maxWidth: The maximum width for the text
    -- @param text: Source text to be cropped
    -- @param font: The font used to calculate the text size
    -- @return: Trimmed text if it exceeds the specified width
    function DUtils:TruncatedText(maxWidth, text, font)
        -- Set default values
        text = text or 'a'
        font = font or 'danlib_font_18'

        -- Get the size of the dots
        local dots = '...'
        local dotsSize = self:TextSize(dots, font).w

        -- If the text fits within the maxWidth, return it as is
        if (self:TextSize(text, font).w <= maxWidth) then
            return text
        end

        -- Initialize variables for trimming
        local trimmedText = ''
        local currentWidth = 0

        -- Iterate through each character in the text
        for i = 1, #text do
            local char = text:sub(i, i)
            local charWidth = self:TextSize(char, font).w

            -- Check if adding this character would exceed the maxWidth
            if (currentWidth + charWidth + dotsSize > maxWidth) then
                break
            end

            -- Add the character to the trimmed text
            trimmedText = trimmedText .. char
            currentWidth = currentWidth + charWidth
        end

        -- Add dots to indicate trimming
        return trimmedText .. dots
    end

    DanLib.ScrollingText = { }

    --- Draws scrolling text on the screen.
    -- @param scr: The unique identifier for the scrolling text. If nil, a new scrolling text entry is created.
    -- @param text: The text to be scrolled across the screen.
    -- @param font: The font used to render the text.
    -- @param x: The x-coordinate for the text position.
    -- @param y: The y-coordinate for the text position.
    -- @param color: The color of the text.
    -- @param ax: The horizontal alignment of the text (default is 0).
    -- @param ay: The vertical alignment of the text (default is 0).
    -- @return: The unique identifier for the scrolling text, or -1 if the scrolling text has completed.
    --
    -- Example of using the DrawScrollingText function:
    --  local scrID = DUtils:DrawScrollingText(nil, 'Hello, World!', 'danlib_font_18', 100, 200, Color(255, 255, 255), 0, 0)
    -- 
    --  local function DrawScrollingTextExample()
    --      if scrID then
    --          scrID = DUtils:DrawScrollingText(scrID, 'Hello, World!', 'danlib_font_18', 100, 200, Color(255, 255, 255), 0, 0)
    --      end
    --  end
    --  DanLib.Hook:Add('HUDPaint', 'DrawScrollingTextExample', DrawScrollingTextExample)
    function DUtils:DrawScrollingText(scr, text, font, x, y, color, ax, ay)
        ax = ax or 0
        ay = ay or 0

        -- Create a new scrolling text entry if none exists
        if (not scr) then
            scr = #DanLib.ScrollingText + 1
            DanLib.ScrollingText[scr] = {
                ['text'] = '',
                ['count'] = 0,
                ['next'] = _SysTime()
            }
            return scr
        end

        -- Validate the scrolling text entry
        local entry = DanLib.ScrollingText[scr]
        if (not entry) then
            return
        end

        -- Draw the current text
        _SimpleText(entry.text, font, x, y, color, ax, ay)

        -- Keep the completed text visible for this draw before cleaning it up.
        local textLength = #text
        if (entry.count >= textLength) then
            DanLib.ScrollingText[scr] = nil
            return -1
        end

        -- Update the text if the time has come to scroll the next character
        local now = _SysTime()
        if (entry.next <= now) then
            local nextIndex = entry.count + 1
            entry.text = entry.text .. text:sub(nextIndex, nextIndex)
            entry.count = nextIndex
            entry.next = now + 0.05
        end

        return scr
    end
end

do
    /***
     * Credits: 
     *      https://github.com/Facepunch/garrysmod/blob/master/garrysmod/lua/includes/modules/draw.lua
     *      https://gist.github.com/MysteryPancake/e8d367988ef05e59843f669566a9a59f
     */

    -- @type Material
    local MaskMaterial = CreateMaterial('!bluemask', 'UnlitGeneric', {
        ['$translucent'] = 1,
        ['$vertexalpha'] = 1,
        ['$alpha'] = 1,
    })

    -- @type Color
    local whiteColor = color_white
    local renderTarget

    --- Draws a rounded mask.
    -- @param cornerRadius: The radius of the rounded corners.
    -- @param x: X coordinate of the top left corner.
    -- @param y: Y coordinate of the top left corner.
    -- @param w: Width of the mask.
    -- @param h: Height of the mask.
    -- @param draw_func: Function to draw the contents of the mask.
    -- @param roundTopLeft: Rounding of the top left corner.
    -- @param roundTopRight: Round the top right corner.
    -- @param roundBottomLeft: Rounding of the bottom left corner.
    -- @param roundBottomRight: Rounding of the bottom right corner.
    local function drawRoundedMask(cornerRadius, x, y, w, h, draw_func, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight, alphaMultiplier)
        local oldAlphaMultiplier = _GetAlphaMultiplier()
        if (alphaMultiplier == nil) then
            alphaMultiplier = oldAlphaMultiplier
        end
        alphaMultiplier = _Clamp(alphaMultiplier, 0, 1)
        _SetAlphaMultiplier(1)

        if (not renderTarget) then
            renderTarget = _GetRenderTargetEx('DDI_ROUNDEDBOX', ScrW(), ScrH(), RT_SIZE_FULL_FRAME_BUFFER, MATERIAL_RT_DEPTH_NONE, 2, CREATERENDERTARGETFLAGS_UNFILTERABLE_OK, IMAGE_FORMAT_RGBA8888)
        end

        _renderPushRenderTarget(renderTarget)
        _renderOverrideAlphaWriteEnable(true, true)
        _renderClear(0, 0, 0, 0)

        draw_func()

        _renderOverrideBlendFunc(true, BLEND_ZERO, BLEND_SRC_ALPHA, BLEND_DST_ALPHA, BLEND_ZERO)
        _RoundedBoxEx(cornerRadius, x, y, w, h, whiteColor, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight)
        _renderOverrideBlendFunc(false)
        _renderOverrideAlphaWriteEnable(false)
        _renderPopRenderTarget()

        _SetAlphaMultiplier(1)
        MaskMaterial:SetTexture('$basetexture', renderTarget)
        MaskMaterial:SetFloat('$alpha', alphaMultiplier)

        _NoTexture()
        _SetDrawColor(255, 255, 255, 255)
        _SetMaterial(MaskMaterial)
        _renderSetMaterial(MaskMaterial)
        _renderDrawScreenQuad()
        MaskMaterial:SetFloat('$alpha', 1)
        _SetAlphaMultiplier(oldAlphaMultiplier)
    end

    --- Draws a rounded mask with equal corners.
    -- @param cornerRadius: The radius of the rounded corners.
    -- @param x: X coordinate of the top left corner.
    -- @param y: Y coordinate of the top left corner.
    -- @param w: Width of the mask.
    -- @param h: Height of the mask.
    -- @param dFunc: Function to draw the contents of the mask.
    -- @param alphaMultiplier: Optional opacity multiplier for the composed mask.
    function DUtils:DrawRoundedMask(cornerRadius, x, y, w, h, dFunc, alphaMultiplier)
        drawRoundedMask(cornerRadius, x, y, w, h, dFunc, true, true, true, true, alphaMultiplier)
    end

    --- Draws a rounded mask with custom corners.
    -- @param cornerRadius: The radius of the rounded corners.
    -- @param x: X coordinate of the top left corner.
    -- @param y: Y coordinate of the top left corner.
    -- @param w: Width of the mask.
    -- @param h: Height of the mask.
    -- @param dFunc: Function to draw the contents of the mask.
    -- @param roundTopLeft: Rounding of the top left corner.
    -- @param roundTopRight: Round the top right corner.
    -- @param roundBottomLeft: Rounding of the bottom left corner.
    -- @param roundBottomRight: Rounding of the bottom right corner.
    -- @param alphaMultiplier: Optional opacity multiplier for the composed mask.
    function DUtils:DrawRoundedExMask(cornerRadius, x, y, w, h, dFunc, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight, alphaMultiplier)
        drawRoundedMask(cornerRadius, x, y, w, h, dFunc, roundTopLeft, roundTopRight, roundBottomLeft, roundBottomRight, alphaMultiplier)
    end
end

-- Function for drawing a square with an icon
-- @param x, y: Coordinates (panel-local if `panel` is passed, screen-space otherwise)
-- @param color: Background color
-- @param size: Square size
-- @param iconMaterial: Icon (string path or Material)
-- @param roundness: Corner radius (0 or nil = plain rectangle, no outline)
-- @param panel: Optional panel — if provided, coordinates are panel-local and
--               the outline is drawn via panel:DrawOutlinedRoundedRect (respects parent clipping).
-- @param outlineColor: Optional outline color (defaults to DBase:Theme('frame'))
function DUtils:DrawSquareWithIcon(x, y, color, size, iconMaterial, roundness, panel, outlineColor)
    x = x or 0
    y = y or 0
    color = color or self:UiColor(0, 0, 0, 100)
    size = size or 24
    iconMaterial = iconMaterial or _Material('error')

    local hasPanel = (panel and IsValid(panel))

    -- Draw background (in local coords for panel, screen coords otherwise)
    if (roundness and roundness > 0) then
        _RoundedBox(roundness, x, y, size, size, color)
    else
        self:DrawRect(x, y, size, size, color)
    end

    -- Draw outline ONLY when panel is provided.
    if (roundness and roundness > 0 and hasPanel) then
        panel:DrawOutlinedRoundedRect(x, y, size, size, roundness, 1, outlineColor or DBase:Theme('frame'))
    end

    -- Calculate the icon size and round it to avoid sub-pixel shifting
    -- (Using a slightly larger 0.65 ratio looks visually better centered)
    local iconSize = _Round(size * 0.65)
    local iconX = x + _Round((size - iconSize) * 0.5)
    local iconY = y + _Round((size - iconSize) * 0.5)

    local iconColor = DBase:Theme('mat')

    if _isstring(iconMaterial) then
        self:DrawIcon(iconX, iconY, iconSize, iconSize, iconMaterial, iconColor)
    else
        self:DrawMaterial(iconX, iconY, iconSize, iconSize, iconColor, iconMaterial)
    end
end

--- Plays a sound from the DanLib sound configuration.
-- @param soundName string: The name of the sound to play.
-- @return boolean: Returns true if the sound was played successfully, false otherwise.
-- @throws error: If the specified sound does not exist in the configuration.
function DBase:PlaySound(soundName)
    -- Validate input
    if (_type(soundName) ~= 'string' or soundName == '') then
        _error('Invalid sound name provided. It must be a non-empty string.')
    end

    -- Check if the sound exists in the configuration
    local soundPath = DanLib.Config.Sound[soundName]
    if (not soundPath) then
        _error('Sound "' .. soundName .. '" does not exist in the sounds table.')
    end

    -- Play the sound
    surface.PlaySound(soundPath)
    return true -- Indicate successful playback
end
