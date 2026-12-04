/***
 *   @addon         DanLib
 *   @component     Custom Panel Extensions
 *   @license       MIT License
 *   @version       1.1.1
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Custom panel utility extensions for DanLib with advanced visual effects,
 *                  animations, and dynamic property support. Provides reusable methods for hover effects,
 *                  backgrounds, text rendering, blur effects, and interactive animations with real-time
 *                  color updates and transition support.
 *
 *   @functions      
 *                  - Dynamic color support for all visual effects (hover, text, background, etc.)
 *                  - Fade hover effects with customizable speed and radius
 *                  - Fill hover animations with directional support (LEFT, TOP, RIGHT, BOTTOM)
 *                  - Circle ripple effect on click with smooth animations
 *                  - Bar hover indicator with customizable height and color
 *                  - Background rendering with rounded corners and custom rounding per corner
 *                  - Blur effect integration with intensity and depth control
 *                  - Text rendering with alignment and dynamic color updates
 *                  - Avatar support with rounded corners and outline
 *                  - Sound effects for hover and click events
 *                  - Panel docking utilities (Pin, PinMargin)
 *                  - Transition system for smooth property animations
 *
 *   @notes         All methods support dynamic property updates via Think event.
 *                  Color properties (TextColor, HoverColor, BackgroundColor, etc.) can be
 *                  modified in real-time and will be reflected immediately in rendering.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local _Material = Material
local _gmatch = string.gmatch
local _PlaySound = surface.PlaySound
local _GetAlphaMultiplier = surface.GetAlphaMultiplier
local _SetAlphaMultiplier = surface.SetAlphaMultiplier
local _DrawTexturedRect = surface.DrawTexturedRect
local _DrawTexturedRectUV = surface.DrawTexturedRectUV
local _DrawTexturedRectRotated = surface.DrawTexturedRectRotated
local _renderClearStencil = render.ClearStencil
local _renderSetStencilEnable = render.SetStencilEnable
local _renderSetStencilWriteMask = render.SetStencilWriteMask
local _renderSetStencilTestMask = render.SetStencilTestMask
local _renderSetStencilFailOperation = render.SetStencilFailOperation
local _renderSetStencilPassOperation = render.SetStencilPassOperation
local _renderSetStencilZFailOperation = render.SetStencilZFailOperation
local _renderSetStencilCompareFunction = render.SetStencilCompareFunction
local _renderSetStencilReferenceValue = render.SetStencilReferenceValue
local _renderUpdateScreenEffectTexture = render.UpdateScreenEffectTexture
local _NoTexture = draw.NoTexture
local _RoundedBox = draw.RoundedBox
local _RoundedBoxEx = draw.RoundedBoxEx
local _SimpleText = draw.SimpleText
local _DrawText = draw.DrawText
local _vguiCreate = vgui.Create
local _rad = math.rad
local _cos = math.cos
local _sin = math.sin
local _Round = math.Round
local _floor = math.floor
local _max = math.max
local _min = math.min
local _CurTime = CurTime
local _ScrW = ScrW
local _ScrH = ScrH
local _Color = Color
local _utf8len = utf8.len
local _utf8sub = utf8.sub
local _Lerp = Lerp
local _type = type
local _pairs = pairs
local _assert = assert
local _IsValid = IsValid
local _tostring = tostring
local _tonumber = tonumber
local _FrameTime = FrameTime
local _IsMouseDown = input.IsMouseDown

-- Constants
local screenBlur = _Material('pp/blurscreen')
local gradientLeft = _Material('vgui/gradient-l')
local gradientUp = _Material('vgui/gradient-u')
local gradientRight = _Material('vgui/gradient-r')
local gradientDown = _Material('vgui/gradient-d')

local _MOUSE_LEFT = MOUSE_LEFT
local _MOUSE_RIGHT = MOUSE_RIGHT
local _TEXT_ALIGN_TOP = TEXT_ALIGN_TOP
local _TEXT_ALIGN_LEFT = TEXT_ALIGN_LEFT
local _TEXT_ALIGN_RIGHT = TEXT_ALIGN_RIGHT
local _TEXT_ALIGN_BOTTOM = TEXT_ALIGN_BOTTOM
local _TEXT_ALIGN_CENTER = TEXT_ALIGN_CENTER

-- Utility Functions
DanLib.CustomUtils = DanLib.CustomUtils or { }
local DCustomUtils = DanLib.CustomUtils
local circleUnitCache = { }
local circlePointCache = { }
local arcPointCache = { }

--- Draws a filled circle at the specified coordinates.
-- @param cx: The x-coordinate of the center of the circle.
-- @param cy: The y-coordinate of the center of the circle.
-- @param radius: The radius of the circle.
-- @param fillColor: Optional color; when omitted, the current draw color is preserved.
-- @param segments: Number of polygon segments (defaults to 64).
DCustomUtils.DrawFilledCircle = function(cx, cy, radius, fillColor, segments)
    if (_type(cx) ~= 'number' or _type(cy) ~= 'number' or _type(radius) ~= 'number' or radius <= 0) then
        return false
    end

    segments = _floor(_tonumber(segments) or 64)
    segments = _min(_max(segments, 3), 256)

    local unitPoints = circleUnitCache[segments]
    if (not unitPoints) then
        unitPoints = { }
        for i = 1, segments do
            local angle = ((i - 1) / segments) * math.pi * 2
            unitPoints[i] = {
                x = _cos(angle),
                y = _sin(angle)
            }
        end
        circleUnitCache[segments] = unitPoints
        circlePointCache[segments] = { }
    end

    local points = circlePointCache[segments]
    for i = 1, segments do
        local unitPoint = unitPoints[i]
        local point = points[i]
        if (not point) then
            point = { }
            points[i] = point
        end
        point.x = cx + unitPoint.x * radius
        point.y = cy + unitPoint.y * radius
    end

    DUtils:DrawPoly(points, fillColor)
    return true
end

--- Draws an arc segment.
-- @param cx: The x-coordinate of the center of the arc.
-- @param cy: The y-coordinate of the center of the arc.
-- @param startAngle: The starting angle of the arc in degrees.
-- @param sweepAngle: The angle to sweep in degrees.
-- @param radius: The radius of the arc.
-- @param color: The color of the arc.
-- @param segments: The number of segments to use for drawing the arc.
DCustomUtils.DrawArcSegment = function(cx, cy, startAngle, sweepAngle, radius, color, segments)
    if (_type(cx) ~= 'number' or _type(cy) ~= 'number' or _type(startAngle) ~= 'number' or _type(sweepAngle) ~= 'number' or _type(radius) ~= 'number' or radius <= 0) then
        return false
    end

    segments = _min(_max(_floor(_tonumber(segments) or 64), 1), 256)
    local points = arcPointCache[segments]
    if (not points) then
        points = { }
        arcPointCache[segments] = points
    end

    local center = points[1]
    if (not center) then
        center = { }
        points[1] = center
    end
    center.x = cx
    center.y = cy

    for i = 0, segments do
        local angle = _rad(startAngle + (i / segments) * sweepAngle)
        local pointIndex = i + 2
        local point = points[pointIndex]
        if (not point) then
            point = { }
            points[pointIndex] = point
        end
        point.x = cx + _cos(angle) * radius
        point.y = cy + _sin(angle) * radius
    end

    DUtils:DrawPoly(points, color)
    return true
end

--- Performs linear interpolation between two colors.
-- @param fraction: The interpolation fraction (0 to 1).
-- @param startColor: The starting color.
-- @param endColor: The ending color.
-- @return The interpolated color.
DCustomUtils.ColorLerp = function(fraction, startColor, endColor)
    return _Color(_Lerp(fraction, startColor.r, endColor.r), _Lerp(fraction, startColor.g, endColor.g), _Lerp(fraction, startColor.b, endColor.b), _Lerp(fraction, startColor.a, endColor.a))
end

--- Checks if the panel is currently hovered.
-- @param panel: The panel to check.
-- @return True if the panel is hovered, false otherwise.
DCustomUtils.IsHovered = function(panel)
    return _IsValid(panel) and panel:IsHovered() or false
end

--- Checks if the panel or any of its children are currently hovered.
-- @param panel: The panel to check.
-- @return True if the panel or its children are hovered, false otherwise.
DCustomUtils.IsHoveredOrChild = function(panel)
    return _IsValid(panel) and (panel:IsHovered() or panel:IsChildHovered()) or false
end


-- Panel Class Functions
local panelClasses = { }

local function _resolvePanelValue(value, panel)
    if (_type(value) == 'function') then
        return value(panel)
    end

    return value
end

local function _normalizeTextPadding(padding)
    if (_type(padding) == 'number') then
        return padding, padding, padding, padding
    end

    if (_type(padding) == 'table') then
        return padding.left or padding[1] or 0, padding.top or padding[2] or padding.left or padding[1] or 0, padding.right or padding[3] or padding.left or padding[1] or 0, padding.bottom or padding[4] or padding.top or padding[2] or padding.left or padding[1] or 0
    end

    return 0, 0, 0, 0
end

local function _updateColorAlpha(targetColor, sourceColor, alpha)
    if (not targetColor) then
        return _Color(sourceColor.r, sourceColor.g, sourceColor.b, alpha)
    end

    targetColor.r = sourceColor.r
    targetColor.g = sourceColor.g
    targetColor.b = sourceColor.b
    targetColor.a = alpha
    return targetColor
end

local function _getTextLineCount(text)
    local lineCount = 1
    for _ in _gmatch(text or '', '\n') do
        lineCount = lineCount + 1
    end
    return lineCount
end

local textLineHeightCache = { }
local function _getTextBlockHeight(text, font)
    local lineHeight = textLineHeightCache[font]
    if (not lineHeight) then
        local height = DUtils:TextSize('Ag', font).h
        lineHeight = height
        textLineHeightCache[font] = lineHeight
    end
    return lineHeight * _getTextLineCount(text)
end

local function _truncateText(text, font, maxWidth)
    if (not maxWidth or maxWidth <= 0) then
        return text
    end

    if (DUtils:GetTextSize(text, font) <= maxWidth) then
        return text
    end

    local ellipsis = '...'
    local characterCount = _utf8len and _utf8sub and _utf8len(text)
    local useUtf8 = characterCount ~= nil
    characterCount = characterCount or #text

    local low, high = 0, characterCount
    while (low < high) do
        local middle = _floor((low + high + 1) * 0.5)
        local prefix = useUtf8 and _utf8sub(text, 1, middle) or text:sub(1, middle)
        if (DUtils:GetTextSize(prefix .. ellipsis, font) <= maxWidth) then
            low = middle
        else
            high = middle - 1
        end
    end

    local truncatedText = useUtf8 and _utf8sub(text, 1, low) or text:sub(1, low)
    return truncatedText .. ellipsis
end

--- Extends the panel with new functionalities for events.
-- @param panel: The panel to extend.
-- @param eventName: The name of the event to hook into.
-- @param callback: The callback function to run when the event is triggered.
function panelClasses:ApplyEvent(eventName, callback)
    if (_type(callback) ~= 'function') then
        return self
    end

    eventName = eventName or 'Paint'
    local originalEvent = self[eventName]

    self[eventName] = function(sl, ...)
        local result
        if (_type(originalEvent) == 'function') then
            result = originalEvent(sl, ...)
        end
        callback(sl, ...)
        return result
    end

    return self
end

--- Sets a transition for a specified property of the panel.
-- @param propertyName: The name of the property to transition.
-- @param speed: The speed of the transition.
-- @param targetFunc: The function that determines the target value.
function panelClasses:ApplyTransition(propertyName, speed, targetFunc)
    self[propertyName] = 0
    speed = _max(_tonumber(speed) or 8, 0)

    self:ApplyEvent('Think', function(sl)
        local transitionFunc = targetFunc or sl.TransitionFunc
        local target = transitionFunc and transitionFunc(sl)
        local fraction = _min(_max(_FrameTime() * speed, 0), 1)
        sl[propertyName] = _Lerp(fraction, sl[propertyName] or 0, target and 1 or 0)
    end)

    return self
end

--- Applies a fade effect on hover to the panel with dynamic color support
-- @param color (Color): The color to fade to
-- @param speed (number): The speed of the fade transition
-- @param radius (number): The corner radius for rounded boxes
function panelClasses:ApplyFadeHover(hoverColor, speed, radius)
    hoverColor = hoverColor or _Color(255, 255, 255, 30)
    self.HoverColor = hoverColor
    self.HoverRadius = radius
    self:ApplyTransition('HoverFade', speed or 8, DCustomUtils.IsHovered)
    
    self:ApplyEvent(nil, function(sl, w, h)
        local currentHoverColor = sl.HoverColor or hoverColor
        local currentRadius = sl.HoverRadius or radius
        sl.HoverFadeColor = _updateColorAlpha(sl.HoverFadeColor, currentHoverColor, currentHoverColor.a * sl.HoverFade)
        
        if (currentRadius and currentRadius > 0) then
            _RoundedBox(currentRadius, 0, 0, w, h, sl.HoverFadeColor)
        else
            DUtils:DrawRect(0, 0, w, h, sl.HoverFadeColor)
        end
    end)
    
    return self
end

--- Draws a blur effect on a specified panel
-- @param intensity: The intensity of the blur effect
-- @param depth: The number of iterations to apply the blur
function panelClasses:ApplyBlur(intensity, depth)
    intensity = intensity or 1
    depth = depth or 1
    local sw, sh = _ScrW(), _ScrH()
    self:ApplyEvent(nil, function(sl, w, h)
        local x, y = sl:LocalToScreen(0, 0)
        for i = 1, depth do
            screenBlur:SetFloat('$blur', (i / depth) * intensity)
            screenBlur:Recompute()
            _renderUpdateScreenEffectTexture()
            DUtils:DrawMaterial(-x, -y, sw, sh, nil, screenBlur)
        end
    end)
    
    return self
end

--- Applies background color to the panel with dynamic color support
-- @param color (Color): The background color
-- @param radius (number): The corner radius
-- @param rounding (table): Custom rounding for corners {topLeft, topRight, bottomLeft, bottomRight}
function panelClasses:ApplyBackground(backgroundColor, radius, rounding)
    backgroundColor = backgroundColor or _Color(10, 10, 10, 100)
    self.BackgroundColor = backgroundColor
    self.BackgroundRadius = radius or 0
    self.BackgroundRounding = rounding
    
    self:ApplyEvent(nil, function(sl, w, h)
        local currentBgColor = sl.BackgroundColor or backgroundColor
        if (currentBgColor.a == 0) then
            return
        end

        local bgRounding = sl.BackgroundRounding
        local bgRadius = sl.BackgroundRadius
        
        if bgRounding then
            _RoundedBoxEx(bgRadius, 0, 0, w, h, currentBgColor, bgRounding[1], bgRounding[2], bgRounding[3], bgRounding[4])
        elseif (bgRadius > 0) then
            _RoundedBox(bgRadius, 0, 0, w, h, currentBgColor)
        else
            DUtils:DrawRect(0, 0, w, h, currentBgColor)
        end
    end)
    
    return self
end

--- Applies a hover effect to a panel using a horizontal bar with dynamic color support
-- @param color: The color of the bar
-- @param height: The height of the bar (default is 2)
-- @param speed: Transition speed (default 6)
function panelClasses:ApplyBarHover(barColor, height, speed)
    barColor = barColor or _Color(255, 255, 255, 255)
    self.BarHoverColor = barColor
    self.BarHoverHeight = height or 2
    self:ApplyTransition('BarHover', speed or 6, DCustomUtils.IsHovered)
    
    self:ApplyEvent('PaintOver', function(sl, w, h)
        local currentColor = sl.BarHoverColor or barColor
        local currentHeight = sl.BarHoverHeight or 2
        local bar = _Round(w * sl.BarHover)
        DUtils:DrawRect((w - bar) * 0.5, h - currentHeight, bar, currentHeight, currentColor)
    end)
    
    return self
end

--- Applies a hover effect to the panel using fill with dynamic color support
-- @param color: Fill color
-- @param dir: Direction of the fill (default is BOTTOM)
-- @param speed: Transition speed (default is 8)
-- @param mat: Fill material (optional)
function panelClasses:ApplyFillHover(fillColor, dir, speed, mat)
    fillColor = fillColor or _Color(255, 255, 255, 30)
    self.FillHoverColor = fillColor
    self.FillHoverDir = dir or BOTTOM
    self.FillHoverMat = mat
    self:ApplyTransition('FillHover', speed or 8, DCustomUtils.IsHovered)
    
    self:ApplyEvent('PaintOver', function(sl, w, h)
        local currentColor = sl.FillHoverColor or fillColor
        local currentDir = sl.FillHoverDir or BOTTOM
        local currentMat = sl.FillHoverMat
        local fill = sl.FillHover
        local x, y, fw, fh
        if (currentDir == LEFT) then
            fw = _Round(w * fill)
            x, y, fh = 0, 0, h
        elseif (currentDir == TOP) then
            fh = _Round(h * fill)
            x, y, fw = 0, 0, w
        elseif (currentDir == RIGHT) then
            fw = _Round(w * fill)
            x, y, fh = w - fw, 0, h
        else -- BOTTOM
            fh = _Round(h * fill)
            x, y, fw = 0, h - fh, w
        end
        
        if currentMat then
            DUtils:DrawMaterial(x, y, fw, fh, currentColor, currentMat)
        else
            DUtils:DrawRect(x, y, fw, fh, currentColor)
        end
    end)
    
    return self
end

--- Applies a circle ripple effect on click with dynamic color support
-- @param color (Color): The ripple color
-- @param speed (number): Speed of the ripple animation
-- @param maxRadius (number): Maximum radius of the ripple
function panelClasses:ApplyCircleEffect(color, speed, maxRadius)
    color = color or _Color(255, 255, 255, 100)
    self.CircleEffectColor = color
    self.CircleEffectSpeed = speed or 5
    self.CircleEffectMaxRadius = maxRadius
    self.CircleRadius = 0
    self.CircleAlpha = 0
    self.CircleX = 0
    self.CircleY = 0
    
    self:ApplyEvent('OnMousePressed', function(sl, keyCode)
        if (keyCode == _MOUSE_LEFT or keyCode == _MOUSE_RIGHT) then
            sl.CircleX, sl.CircleY = sl:CursorPos()
            sl.CircleRadius = 0
            sl.CircleAlpha = (sl.CircleEffectColor or color).a
        end
    end)
    
    self:ApplyEvent(nil, function(sl, w, h)
        if (sl.CircleAlpha <= 1) then
            return
        end
        
        local currentCircleColor = sl.CircleEffectColor or color
        local currentSpeed = sl.CircleEffectSpeed or 5
        local currentMaxRadius = sl.CircleEffectMaxRadius or _max(w, h)
        local ft = _FrameTime() * currentSpeed
        
        sl.CircleDrawColor = _updateColorAlpha(sl.CircleDrawColor, currentCircleColor, sl.CircleAlpha)
        DCustomUtils.DrawFilledCircle(sl.CircleX, sl.CircleY, sl.CircleRadius, sl.CircleDrawColor)
        sl.CircleRadius = _Lerp(ft, sl.CircleRadius, currentMaxRadius)
        
        local isHolding = (_IsMouseDown(_MOUSE_LEFT) or _IsMouseDown(_MOUSE_RIGHT)) and sl:IsHovered()
        sl.CircleAlpha = isHolding and _max(sl.CircleAlpha, currentCircleColor.a * 0.5) or _Lerp(ft, sl.CircleAlpha, 0)
    end)
    
    return self
end

--- Pin the panel to a specified dock position with optional margin
-- @param dock: The docking position (default is FILL)
-- @param margin: The margin around the panel (default is 0)
-- @param dontInvalidate: If true, the parent will not be invalidated (default is false)
function panelClasses:Pin(dock, margin, dontInvalidate)
    self:Dock(dock or FILL)
    
    if (margin and margin > 0) then
        self:DockMargin(margin, margin, margin, margin)
    end

    if (not dontInvalidate) then
        self:InvalidateParent(true)
    end
    
    return self
end

--- Snaps the panel at the specified position with margins
-- @param dock: Snap position (default is FILL)
-- @param marginLeft: Left margin (default is 0)
-- @param marginTop: Top margin (default is 0)
-- @param marginRight: Right margin (default is 0)
-- @param marginBottom: Bottom margin (default is 0)
function panelClasses:PinMargin(dock, marginLeft, marginTop, marginRight, marginBottom)
    self:Dock(dock or FILL)
    self:DockMargin(marginLeft or 0, marginTop or 0, marginRight or 0, marginBottom or 0)
    return self
end

-- Sets the panel width equal to the parent width or screen width
function panelClasses:ApplyWide()
    local parent = self:GetParent()
    self:SetWide(parent and parent:GetWide() or _ScrW())
    return self
end

-- Sets the panel height equal to the parent height or screen height
function panelClasses:ApplyTall()
    local parent = self:GetParent()
    self:SetTall(parent and parent:GetTall() or _ScrH())
    return self
end

--- Applies sound effects to the panel
-- @param pathHover: Sound path for hover
-- @param pathClick: Sound path for click
function panelClasses:ApplySound(pathHover, pathClick)
    if pathHover then
        self:ApplyEvent('OnCursorEntered', function()
            _PlaySound(pathHover)
        end)
    end

    if pathClick then
        local lastClickTime = 0
        self:ApplyEvent('OnMouseReleased', function(sl, keyCode)
            if (keyCode == _MOUSE_LEFT or keyCode == _MOUSE_RIGHT) then
                local currentTime = _CurTime()
                -- Spam protection: minimum 0.1 seconds between clicks
                if (currentTime - lastClickTime > 0.1) then
                    _PlaySound(pathClick)
                    lastClickTime = currentTime
                end
            end
        end)
    end
    
    return self
end

--- Applies text to the panel with optional wrapping and dynamic values.
-- @param text (string|function): The text to display
-- @param font (string): The font to use
-- @param x (number): X position of the text
-- @param y (number): Y position of the text
-- @param color (Color|function): Text color, or a function returning a Color
-- @param xAlign (number): Horizontal text alignment
-- @param yAlign (number): Vertical text alignment
-- @param maxWidth (number|table): Maximum text width. A number wraps by
--        default; a table may contain { maxWidth = number, wrap = boolean,
--        padding = number|table }.
-- @param padding (number|table): Distance from the panel edge. A table may
--        contain { left, top, right, bottom } or numeric indexes.
function panelClasses:ApplyText(text, font, x, y, color, xAlign, yAlign, maxWidth, padding)
    local options = _type(maxWidth) == 'table' and maxWidth or nil
    if (options) then
        maxWidth = options.maxWidth or options.width
        padding = options.padding or options.margin
    end

    local paddingLeft, paddingTop, paddingRight, paddingBottom = _normalizeTextPadding(padding)

    self.Text = text
    self.TextFont = font or 'danlib_font_18'
    self.TextX = x
    self.TextY = y
    self.TextColor = color or DBase:Theme('text')
    self.TextXAlign = xAlign or _TEXT_ALIGN_CENTER
    self.TextYAlign = yAlign or _TEXT_ALIGN_CENTER
    self.TextMaxWidth = maxWidth
    if (options and options.wrap ~= nil) then
        self.TextWrap = options.wrap
    else
        self.TextWrap = maxWidth ~= nil
    end
    self.TextPadding = {
        left = paddingLeft,
        top = paddingTop,
        right = paddingRight,
        bottom = paddingBottom
    }
    
    self:ApplyEvent(nil, function(sl, w, h)
        local currentText = _resolvePanelValue(sl.Text, sl)
        if (currentText == nil) then
            return
        end

        currentText = _tostring(currentText)
        local currentFont = _resolvePanelValue(sl.TextFont, sl) or 'danlib_font_18'
        local currentColor = _resolvePanelValue(sl.TextColor, sl) or DBase:Theme('text')
        local currentXAlign = sl.TextXAlign or _TEXT_ALIGN_CENTER
        local currentYAlign = sl.TextYAlign or _TEXT_ALIGN_CENTER
        local currentPadding = sl.TextPadding or { }
        local left = currentPadding.left or 0
        local top = currentPadding.top or 0
        local right = currentPadding.right or 0
        local bottom = currentPadding.bottom or 0
        local drawX = sl.TextX
        local drawY = sl.TextY
        local availableWidth = sl.TextMaxWidth

        if (availableWidth == true) then
            availableWidth = w - left - right
        elseif (_type(availableWidth) == 'number') then
            availableWidth = availableWidth - left - right
        end

        if (availableWidth and availableWidth > 0) then
            if (sl.TextWrap) then
                currentText = DUtils:TextWrap(currentText, currentFont, availableWidth)
            else
                currentText = _truncateText(currentText, currentFont, availableWidth)
            end
        end

        if (not sl.TextMaxWidth and not left and not top and not right and not bottom) then
            _SimpleText(currentText, currentFont, drawX or w * 0.5, drawY or h * 0.5, currentColor, currentXAlign, currentYAlign)
            return
        end

        if (drawX == nil) then
            if (currentXAlign == _TEXT_ALIGN_LEFT) then
                drawX = left
            elseif (currentXAlign == _TEXT_ALIGN_RIGHT) then
                drawX = w - right
            else
                drawX = w * 0.5
            end
        elseif (currentXAlign == _TEXT_ALIGN_LEFT) then
            drawX = drawX + left
        elseif (currentXAlign == _TEXT_ALIGN_RIGHT) then
            drawX = drawX - right
        end

        local textHeight = _getTextBlockHeight(currentText, currentFont)
        if (drawY == nil) then
            if (currentYAlign == _TEXT_ALIGN_TOP) then
                drawY = top
            elseif (currentYAlign == _TEXT_ALIGN_BOTTOM) then
                drawY = h - bottom - textHeight
            else
                drawY = top + (h - top - bottom - textHeight) * 0.5
            end
        elseif (currentYAlign == _TEXT_ALIGN_CENTER) then
            drawY = drawY - textHeight * 0.5
        elseif (currentYAlign == _TEXT_ALIGN_BOTTOM) then
            drawY = drawY - textHeight
        end

        _DrawText(currentText, currentFont, drawX, drawY, currentColor, currentXAlign)
    end)
    
    return self
end

--- Applies two vertically stacked texts to the panel.
-- The argument order intentionally matches DUtils:DrawDualText.
-- @param x (number): X position of both texts
-- @param y (number): Center Y position of the text block
-- @param topText (string|function): The upper text
-- @param topFont (string): Font for the upper text
-- @param topColor (Color|function): Color or function returning a Color
-- @param bottomText (string|function): The lower text
-- @param bottomFont (string): Font for the lower text
-- @param bottomColor (Color|function): Color or function returning a Color
-- @param alignment (number): Horizontal text alignment
-- @param centerSpacing (number): Distance between the two texts
-- @param maxWidth (number): Maximum width for each text
-- @param padding (number|table): Distance from the panel edge
function panelClasses:ApplyDualText(x, y, topText, topFont, topColor, bottomText, bottomFont, bottomColor, alignment, centerSpacing, maxWidth, padding)
    local paddingLeft, _, paddingRight = _normalizeTextPadding(padding)

    self.DualText = {
        x = x,
        y = y,
        topText = topText,
        topFont = topFont or 'danlib_font_20',
        topColor = topColor or _Color(0, 127, 255, 255),
        bottomText = bottomText,
        bottomFont = bottomFont or 'danlib_font_18',
        bottomColor = bottomColor or color_white,
        alignment = alignment or _TEXT_ALIGN_LEFT,
        centerSpacing = centerSpacing or 0,
        maxWidth = maxWidth,
        paddingLeft = paddingLeft,
        paddingRight = paddingRight
    }

    self:ApplyEvent(nil, function(sl, w, h)
        local dual = sl.DualText
        local upperText = _tostring(_resolvePanelValue(dual.topText, sl) or '')
        local lowerText = _tostring(_resolvePanelValue(dual.bottomText, sl) or '')
        local upperFont = _resolvePanelValue(dual.topFont, sl) or 'danlib_font_20'
        local lowerFont = _resolvePanelValue(dual.bottomFont, sl) or 'danlib_font_18'
        local upperColor = _resolvePanelValue(dual.topColor, sl) or DBase:Theme('text')
        local lowerColor = _resolvePanelValue(dual.bottomColor, sl) or color_white
        local availableWidth = dual.maxWidth

        if (availableWidth == true) then
            availableWidth = w - dual.paddingLeft - dual.paddingRight
        elseif (_type(availableWidth) == 'number') then
            availableWidth = availableWidth - dual.paddingLeft - dual.paddingRight
        end

        if (availableWidth and availableWidth > 0) then
            upperText = _truncateText(upperText, upperFont, availableWidth)
            lowerText = _truncateText(lowerText, lowerFont, availableWidth)
        end

        local upperHeight = DUtils:TextSize(upperText, upperFont).h
        local lowerHeight = DUtils:TextSize(lowerText, lowerFont).h
        local totalHeight = upperHeight + lowerHeight + dual.centerSpacing
        local drawX = dual.x
        local drawY = dual.y

        if (drawX == nil) then
            if (dual.alignment == _TEXT_ALIGN_LEFT) then
                drawX = dual.paddingLeft
            elseif (dual.alignment == _TEXT_ALIGN_RIGHT) then
                drawX = w - dual.paddingRight
            else
                drawX = w * 0.5
            end
        elseif (dual.alignment == _TEXT_ALIGN_LEFT) then
            drawX = drawX + dual.paddingLeft
        elseif (dual.alignment == _TEXT_ALIGN_RIGHT) then
            drawX = drawX - dual.paddingRight
        end

        drawY = drawY or h * 0.5
        local upperY = drawY - totalHeight * 0.5
        local lowerY = upperY + upperHeight + dual.centerSpacing

        _SimpleText(upperText, upperFont, drawX, upperY, upperColor, dual.alignment, _TEXT_ALIGN_TOP)
        _SimpleText(lowerText, lowerFont, drawX, lowerY, lowerColor, dual.alignment, _TEXT_ALIGN_TOP)
    end)

    return self
end

-- PaintManual bypasses normal child traversal, so compose alpha from every ancestor.
local function getEffectivePanelAlpha(panel)
    local alpha = 255

    while _IsValid(panel) do
        alpha = alpha * panel:GetAlpha() / 255
        if (alpha <= 0) then
            return 0
        end

        panel = panel:GetParent()
    end
    return _Round(alpha)
end

--- Creates a panel with an avatar
-- @param rounded: Whether to use circular avatar
-- @param cornerRadius: The rounding radius of the avatar corners
-- @param outlineColor: Color of the outline
function panelClasses:ApplyAvatar(rounded, cornerRadius, outlineColor)
    self.AvatarRounded = rounded or false
    self.AvatarCornerRadius = cornerRadius or 4
    self.AvatarOutlineColor = outlineColor or DanLib.Func:Theme('frame')
    self.Avatar = _vguiCreate('AvatarImage', self)
    self.Avatar:SetPaintedManually(true)
    self.PerformLayout = function(sl)
        sl.Avatar:SetSize(sl:GetSize())
    end
    self.SetPlayer = function(sl, pPlayer, size)
        sl.Avatar:SetPlayer(pPlayer, size)
    end
    
    self.SetSteamID = function(sl, id, size)
        sl.Avatar:SetSteamID(id, size)
    end
    self.Paint = function(sl, w, h)
        local avatar = sl.Avatar
        if (not _IsValid(avatar)) then
            return
        end

        local alphaMultiplier = getEffectivePanelAlpha(sl) / 255

        if sl.AvatarRounded then
            _renderClearStencil()
            _renderSetStencilEnable(true)
            _renderSetStencilWriteMask(1)
            _renderSetStencilTestMask(1)
            _renderSetStencilFailOperation(STENCILOPERATION_REPLACE)
            _renderSetStencilPassOperation(STENCILOPERATION_ZERO)
            _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
            _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_NEVER)
            _renderSetStencilReferenceValue(1)
            DCustomUtils.DrawFilledCircle(w * 0.5, h * 0.5, _min(w, h) * 0.5)
            _renderSetStencilFailOperation(STENCILOPERATION_ZERO)
            _renderSetStencilPassOperation(STENCILOPERATION_REPLACE)
            _renderSetStencilZFailOperation(STENCILOPERATION_ZERO)
            _renderSetStencilCompareFunction(STENCILCOMPARISONFUNCTION_EQUAL)
            _renderSetStencilReferenceValue(1)
            local oldAlphaMultiplier = _GetAlphaMultiplier()
            _SetAlphaMultiplier(alphaMultiplier)
            avatar:PaintManual()
            _SetAlphaMultiplier(oldAlphaMultiplier)
            _renderSetStencilEnable(false)
            _renderClearStencil()
        else
            local radius = sl.AvatarCornerRadius
            DUtils:DrawRoundedMask(radius, 0, 0, w, h, function()
                _RoundedBox(radius, 0, 0, w, h, _Color(0, 0, 0, 150))
                avatar:PaintManual()
            end, alphaMultiplier)
        end
    end
    
    return self
end

--- Applies the circle pattern to the panel
-- @param color: Color of the circle
function panelClasses:ApplyCircle(clr)
    self.CircleColor = clr or _Color(255, 255, 255, 255)
    self:ApplyEvent(nil, function(sl, w, h)
        DCustomUtils.DrawFilledCircle(w * 0.5, h * 0.5, _min(w, h) * 0.5, sl.CircleColor)
    end)
    return self
end

--- Applies a delete event to the panel.
-- Deletes the specified target if it is valid.
-- @param target: The target to delete. The default is the panel itself.
function panelClasses:ApplyRemove(target)
    target = target or self
    self:ApplyEvent('DoClick', function()
        if _IsValid(target) then
            target:Remove()
        end
    end)
    return self
end

-- @param duration (nember): The time in seconds it should take to reach the alpha.
-- @param alpha (nember): The alpha value (0-255) to approach.
function panelClasses:ApplyAttenuation(duration, alpha)
    duration = duration or 0.2
    alpha = alpha or 255
    self:SetAlpha(0)
    self:AlphaTo(alpha, duration, 0)
    return self
end

--- Hides the vertical scrollbar.
-- Sets the width of the vertical scrollbar to 0 and hides it.
function panelClasses:ApplyHideBar()
    local vbar = self:GetVBar()
    vbar:SetWide(0)
    vbar:Hide()
    return self
end

--- Clears the panel drawing function.
-- Sets the panel drawing function to nil, resulting in no drawing.
function panelClasses:ApplyClearPaint()
    self.Paint = nil
    return self
end

--- Sets the transition function for the panel.
-- @param func: Function to be used for transitions.
function panelClasses:SetTransitionFunc(func)
    self.TransitionFunc = func
    return self
end

--- Clears the transition function for the panel.
-- Sets the transition function to nil, which disables transitions.
function panelClasses:ClearTransitionFunc()
    self.TransitionFunc = nil
    return self
end

--- Sets the function to add or overwrite.
-- @param func: The function to be used to add or overwrite.
function panelClasses:SetAppendOverwrite(func)
    self.AppendOverwrite = func
    return self
end

--- Clears the add or overwrite function.
-- Sets the add or overwrite function to nil.
function panelClasses:ClearAppendOverwrite()
    self.AppendOverwrite = nil
    return self
end

--- Configures the text field to be ready for editing.
-- Disables background fill and sets the add or overwrite function.
function panelClasses:ApplyReadyTextbox()
    self:SetPaintBackground(false)
    self:SetAppendOverwrite('PaintOver')
    self:SetTransitionFunc(function(sl)
        return sl:IsEditing()
    end)
    return self
end

-- Meta Function to Register Classes
local DMetaPanel = DanLib.MetaPanel

local function callPanelClass(panel, className, ...)
    local classFunc = panelClasses[className]
    _assert(classFunc, '[Custom Utils]: Class ' .. _tostring(className) .. ' does not exist.')
    local result = classFunc(panel, ...)
    return result == nil and panel or result
end

--- Applies a CustomUtils class by name.
-- @param className: Name of an entry in panelClasses.
function DMetaPanel:Class(className, ...)
    return callPanelClass(self, className, ...)
end

-- Kept for compatibility; CustomUtils methods are now shared on Panel.
function DMetaPanel:CustomUtils()
    return self
end

local function makePanelClassMethod(classFunc)
    return function(self, ...)
        local result = classFunc(self, ...)
        return result == nil and self or result
    end
end

-- Install methods once on the shared Panel metatable. This keeps the native
-- Panel:Add API untouched while making its returned panels CustomUtils-ready.
for name, classFunc in _pairs(panelClasses) do
    if (DMetaPanel[name] == nil) then
        DMetaPanel[name] = makePanelClassMethod(classFunc)
    end
end

--- Creates and extends a child panel with the native Panel:Add method.
-- Usage: parent:ApplyAddCustom('DButton') or parent:Add('DButton'):ApplyBackground(...)
function DMetaPanel:ApplyAddCustom(classname)
    if (not _IsValid(self)) then
        return nil
    end

    local panel = self:Add(classname or 'EditablePanel')
    if _IsValid(panel) then
        panel:CustomUtils()
    end
    return panel
end

--- Creates a new panel with specified class.
-- @param parent: The parent panel to attach the new panel to.
-- @param classname: The name of the class to create (defaults to 'EditablePanel').
-- @return The created panel item.
function DCustomUtils.Create(parent, classname)
    parent = _IsValid(parent) and parent or nil
    local panel = _vguiCreate(classname or 'EditablePanel', parent)

    if _IsValid(panel) then
        panel:CustomUtils()
    end
    return panel
end
