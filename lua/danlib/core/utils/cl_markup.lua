/***
 *   @addon         DanLib
 *   @component     Markup
 *   @license       MIT License
 *   @version       3.0.0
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
 *
 *   @notes         For feature requests or contributions, please open an issue on GitHub.
 */



local DUtils = DanLib.Utils
local DHook = DanLib.Hook
local DTable = DanLib.Table

local RewriteAPI = {  }
local surface = surface
local _RoundedBox = draw.RoundedBox
local _Color = Color
local _type = type
local _isnumber = isnumber
local _next = next
local utf8lib = utf8 or {  }

local _find = string.find
local _sub = string.sub
local _gsub = string.gsub
local _gmatch = string.gmatch
local _lower = string.lower
local _match = string.match
local _format = string.format
local _SetFont = surface.SetFont
local _DrawText = surface.DrawText
local _SetTextPos = surface.SetTextPos
local _GetTextSize = surface.GetTextSize
local _SetTextColor = surface.SetTextColor
local _tostring = tostring
local _tonumber = tonumber
local _setmetatable = setmetatable
local _max = math.max
local _ceil = math.ceil

local defaultFontName = 'danlib_font_18'
local drawColor = _Color(255, 255, 255, 255)
local Markup = {  }
Markup.__index = Markup

local alignLeft = TEXT_ALIGN_LEFT
local alignCenter = TEXT_ALIGN_CENTER
local alignRight = TEXT_ALIGN_RIGHT
local alignTop = TEXT_ALIGN_TOP
local alignBottom = TEXT_ALIGN_BOTTOM

local MARKUP_BG_RADIUS = 0

-- Цвет ссылки по умолчанию (тег {url:...})
local LINK_DEFAULT_COLOR = _Color(51, 102, 204)
-- Цвет ссылки при наведении
local LINK_HOVER_COLOR = _Color(102, 153, 255)

local namedColors = {
    black = _Color(0, 0, 0),
    white = _Color(255, 255, 255),
    dkgrey = _Color(64, 64, 64),
    grey = _Color(128, 128, 128),
    ltgrey = _Color(192, 192, 192),
    dkgray = _Color(64, 64, 64),
    gray = _Color(128, 128, 128),
    ltgray = _Color(192, 192, 192),
    red = _Color(255, 0, 0),
    green = _Color(0, 255, 0),
    blue = _Color(0, 151, 230),
    yellow = _Color(255, 255, 0),
    orange = _Color(255, 165, 0),
    purple = _Color(255, 0, 255),
    cyan = _Color(0, 255, 255),
    turq = _Color(0, 255, 255),
    dkred = _Color(128, 0, 0),
    dkgreen = _Color(0, 128, 0),
    dkblue = _Color(0, 0, 128),
    dkyellow = _Color(128, 128, 0),
    dkpurple = _Color(128, 0, 128),
    dkcyan = _Color(0, 128, 128),
    dkturq = _Color(0, 128, 128),
    ltred = _Color(255, 128, 128),
    ltgreen = _Color(128, 255, 128),
    ltblue = _Color(128, 128, 255),
    ltyellow = _Color(255, 255, 128),
    ltpurple = _Color(255, 128, 255),
    ltcyan = _Color(128, 255, 255),
    ltturq = _Color(128, 255, 255)
}

local function _trim(value)
    local trimmed = _gsub(value, '^%s*(.-)%s*$', '%1')
    return trimmed
end

local function _validateURL(value)
    local url = _trim(value)
    if (url == '' or _find(url, '[%c%s]')) then
        return nil
    end

    local scheme, authority = _match(url, '^([%a][%w%+%.%-]*)://([^/?#]+)')
    if (not scheme or not authority) then
        return nil
    end

    scheme = _lower(scheme)
    if (scheme ~= 'http' and scheme ~= 'https') then
        return nil
    end

    if (_find(authority, '@', 1, true)) then
        return nil
    end

    local host
    local port
    if (_sub(authority, 1, 1) == '[') then
        local closingBracket = _find(authority, ']', 1, true)
        if (not closingBracket or closingBracket <= 2) then
            return nil
        end

        host = _sub(authority, 2, closingBracket - 1)
        local suffix = _sub(authority, closingBracket + 1)
        if (suffix ~= '') then
            port = _match(suffix, '^:(%d+)$')
            if (not port) then
                return nil
            end
        end

        if (not _match(host, '^[%x:%.]+$') or not _find(host, ':', 1, true) or _find(host, ':::', 1, true)) then
            return nil
        end
    else
        if _find(authority, '[%[%]]') then
            return nil
        end

        local colon = _find(authority, ':', 1, true)
        if colon then
            host = _sub(authority, 1, colon - 1)
            port = _sub(authority, colon + 1)
            if (port == '' or _find(port, '[^%d]')) then
                return nil
            end
        else
            host = authority
        end

        if (host == '' or #host > 253 or _sub(host, 1, 1) == '.' or _sub(host, -1) == '.' or not _match(host, '^[%w%.%-]+$')) then
            return nil
        end

        local labelStart = 1
        while (true) do
            local dot = _find(host, '.', labelStart, true)
            local label = dot and _sub(host, labelStart, dot - 1) or _sub(host, labelStart)
            if (label == '' or #label > 63 or _sub(label, 1, 1) == '-' or _sub(label, -1) == '-') then
                return nil
            end

            if (not dot) then
                break
            end
            labelStart = dot + 1
        end
    end

    if port then
        local portNumber = _tonumber(port)
        if (not portNumber or portNumber < 1 or portNumber > 65535) then
            return nil
        end
    end

    return url
end

local function _parseColor(value)
    local normalized = _lower(_trim(value))
    local named = namedColors[normalized]
    if named then
        return named
    end

    local channels = {  }
    for component in _gmatch(value, '[^,]+') do
        local number = _tonumber(_trim(component))
        if (number == nil) then
            return _Color(255, 255, 255, 255)
        end
        channels[#channels + 1] = number
    end

    if (#channels == 3 or #channels == 4) then
        return _Color(channels[1], channels[2], channels[3], channels[4] or 255)
    end

    return _Color(255, 255, 255, 255)
end

local function _parseTag(rawTag)
    local closingName = _match(rawTag, '^%s*/([%a]+):?%s*$')
    if (closingName == 'color' or closingName == 'font' or closingName == 'bg' or closingName == 'url') then
        return 'close', closingName
    end

    local name, value = _match(rawTag, '^%s*([%a]+):%s*(.-)%s*$')
    if (name == 'color' or name == 'font' or name == 'bg') then
        return 'open', name, value
    elseif (name == 'url') then
        local url = _validateURL(value)
        if url then
            return 'open', name, url
        end
    end
end

local function _isMarkupTag(rawTag)
    return _parseTag(rawTag) ~= nil
end

local function _sameStyle(first, second)
    return first.font == second.font and first.color == second.color and first.bgR == second.bgR and first.bgG == second.bgG and first.bgB == second.bgB and first.bgA == second.bgA and first.linkURL == second.linkURL and first.linkId == second.linkId and first.isDefaultLinkColor == second.isDefaultLinkColor
end

local function _forEachCharacter(value, callback)
    if (utf8lib.codes and utf8lib.char) then
        for _, codepoint in utf8lib.codes(value) do
            callback(utf8lib.char(codepoint))
        end
        return
    end

    for character in _gmatch(value, '[%z\1-\127\194-\244][\128-\191]*') do
        callback(character)
    end
end

local function _parseRuns(source, defaultFont, defaultColor)
    local runs = {  }
    local colorStack = { defaultColor }
    local fontStack = { defaultFont }
    local backgroundStack = { false }
    local linkScope
    local nextLinkId = 0
    local cursor = 1

    local function appendText(value)
        if (value == '') then
            return
        end

        local background = backgroundStack[#backgroundStack]
        local isDefaultLinkColor = linkScope ~= nil and #colorStack <= linkScope.colorDepth
        local run = {
            text = value,
            font = fontStack[#fontStack],
            -- Используем LINK_DEFAULT_COLOR для ссылок по умолчанию,
            -- чтобы не менять поведение тега {color:blue}
            color = isDefaultLinkColor and LINK_DEFAULT_COLOR or colorStack[#colorStack],
            linkURL = linkScope and linkScope.url or nil,
            linkId = linkScope and linkScope.id or nil,
            isDefaultLinkColor = isDefaultLinkColor
        }

        if background then
            run.bgR = background.r
            run.bgG = background.g
            run.bgB = background.b
            run.bgA = background.a
        end

        runs[#runs + 1] = run
    end

    local function applyTag(rawTag)
        local action, name, value = _parseTag(rawTag)
        if (not action) then
            return false
        end

        if (action == 'close') then
            if (name == 'color' and #colorStack > 1) then
                colorStack[#colorStack] = nil
            elseif (name == 'font' and #fontStack > 1) then
                fontStack[#fontStack] = nil
            elseif (name == 'bg' and #backgroundStack > 1) then
                backgroundStack[#backgroundStack] = nil
            elseif (name == 'url') then
                linkScope = nil
            end
            return true
        end

        if (name == 'color') then
            colorStack[#colorStack + 1] = _parseColor(value)
        elseif (name == 'font') then
            fontStack[#fontStack + 1] = value ~= '' and value or fontStack[#fontStack]
        elseif (name == 'bg') then
            backgroundStack[#backgroundStack + 1] = _parseColor(value)
        elseif (name == 'url') then
            if linkScope then
                return false
            end

            nextLinkId = nextLinkId + 1
            linkScope = {
                url = value,
                id = nextLinkId,
                colorDepth = #colorStack
            }
        end

        return true
    end

    while (cursor <= #source) do
        local opening = _find(source, '{', cursor, true)
        if (not opening) then
            appendText(_sub(source, cursor))
            break
        end

        if (opening > cursor) then
            appendText(_sub(source, cursor, opening - 1))
        end

        local closing = _find(source, '}', opening + 1, true)
        if (not closing) then
            appendText(_sub(source, opening))
            break
        end

        local rawTag = _sub(source, opening + 1, closing - 1)
        if (not applyTag(rawTag)) then
            appendText(_sub(source, opening, closing))
        end

        cursor = closing + 1
    end

    return runs
end

function Markup:GetRewriteWidth()
    return self.totalWidth
end

function Markup:GetRewriteMaxWidth()
    return self.maxWidth or self.totalWidth
end

function Markup:GetRewriteHeight()
    return self.totalHeight
end

function Markup:GetRewriteSize()
    return self.totalWidth, self.totalHeight
end

local function _getDrawAlignmentOffsets(markup, horizontalAlign, verticalAlign)
    local xAlignOffset = 0
    local yAlignOffset = 0

    if (horizontalAlign == alignCenter) then
        xAlignOffset = -markup.totalWidth * 0.5
    elseif (horizontalAlign == alignRight) then
        xAlignOffset = -markup.totalWidth
    end

    if (verticalAlign == alignCenter) then
        yAlignOffset = -markup.totalHeight * 0.5
    elseif (verticalAlign == alignBottom) then
        yAlignOffset = -markup.totalHeight
    end

    return xAlignOffset, yAlignOffset
end

local function _getBlockDrawPosition(markup, block, xOffset, yOffset, xAlignOffset, yAlignOffset, textAlign)
    local lineWidth = markup.lineWidths[block.offset.y]
    local x = xOffset + block.offset.x + xAlignOffset
    local y = yOffset + block.offset.y + (block.height - block.thisY) + yAlignOffset

    if (textAlign == alignCenter and lineWidth) then
        x = x + (markup.totalWidth - lineWidth) * 0.5
    elseif (textAlign == alignRight and lineWidth) then
        x = x + markup.totalWidth - lineWidth
    end

    return x, y
end

function Markup:DrawRewrite(xOffset, yOffset, horizontalAlign, verticalAlign, alphaOverride, textAlign, alphaMultiplier)
    xOffset = xOffset or 0
    yOffset = yOffset or 0
    horizontalAlign = horizontalAlign or alignLeft
    verticalAlign = verticalAlign or alignTop

    self._lastDrawOptions = {
        x = xOffset,
        y = yOffset,
        horizontalAlign = horizontalAlign,
        verticalAlign = verticalAlign,
        textAlign = textAlign
    }

    local blocks = self.blocks
    if (#blocks == 0) then
        return
    end

    local xAlignOffset, yAlignOffset = _getDrawAlignmentOffsets(self, horizontalAlign, verticalAlign)

    -- Paint backgrounds first so every text block remains above them.
    local index = 1
    while (index <= #blocks) do
        local block = blocks[index]
        if (block.bgR ~= nil) then
            local x, y = _getBlockDrawPosition(self, block, xOffset, yOffset, xAlignOffset, yAlignOffset, textAlign)

            local width = block.thisX
            local nextIndex = index + 1
            while (nextIndex <= #blocks) do
                local following = blocks[nextIndex]
                local sameBackground = following.bgR == block.bgR and following.bgG == block.bgG and following.bgB == block.bgB and following.bgA == block.bgA and following.offset.y == block.offset.y and following.offset.x == block.offset.x + width

                if (not sameBackground) then
                    break
                end
                width = width + following.thisX
                nextIndex = nextIndex + 1
            end

            drawColor.r = block.bgR
            drawColor.g = block.bgG
            drawColor.b = block.bgB
            local backgroundAlpha = alphaOverride
            if (backgroundAlpha == nil) then
                backgroundAlpha = block.bgA
                if (alphaMultiplier ~= nil) then
                    backgroundAlpha = backgroundAlpha * alphaMultiplier
                end
            end
            drawColor.a = backgroundAlpha
            _RoundedBox(MARKUP_BG_RADIUS, x - 1, y + 1, width + 2, block.thisY - 2, drawColor)
            index = nextIndex - 1
        end

        index = index + 1
    end

    local currentFont
    local lastR, lastG, lastB, lastA

    for index = 1, #blocks do
        local block = blocks[index]
        local x, y = _getBlockDrawPosition(self, block, xOffset, yOffset, xAlignOffset, yAlignOffset, textAlign)

        if (currentFont ~= block.font) then
            _SetFont(block.font)
            currentFont = block.font
        end

        local textColor = block.color
        local isHoveredDefaultLink = block.linkId and block.linkId == self.hoveredLinkId and block.isDefaultLinkColor

        -- Цвет при наведении берём из LINK_HOVER_COLOR
        local red = isHoveredDefaultLink and LINK_HOVER_COLOR.r or textColor.r
        local green = isHoveredDefaultLink and LINK_HOVER_COLOR.g or textColor.g
        local blue = isHoveredDefaultLink and LINK_HOVER_COLOR.b or textColor.b

        local alpha = alphaOverride
        if (alpha == nil) then
            alpha = textColor.a
            if (alphaMultiplier ~= nil) then
                alpha = alpha * alphaMultiplier
            end
        end
        if (lastR ~= red or lastG ~= green or lastB ~= blue or lastA ~= alpha) then
            _SetTextColor(red, green, blue, alpha)
            lastR = red
            lastG = green
            lastB = blue
            lastA = alpha
        end

        _SetTextPos(x, y)
        _DrawText(block.text)
    end

    -- Keep the link affordance visible even when a nested color tag overrides its text color.
    for index = 1, #blocks do
        local block = blocks[index]
        if (block.linkId and block.thisX > 0) then
            local x, y = _getBlockDrawPosition(self, block, xOffset, yOffset, xAlignOffset, yAlignOffset, textAlign)
            local color = block.color
            local isHoveredDefaultLink = block.linkId == self.hoveredLinkId and block.isDefaultLinkColor

            -- Подчёркивание: цвет при наведении — LINK_HOVER_COLOR
            drawColor.r = isHoveredDefaultLink and LINK_HOVER_COLOR.r or color.r
            drawColor.g = isHoveredDefaultLink and LINK_HOVER_COLOR.g or color.g
            drawColor.b = isHoveredDefaultLink and LINK_HOVER_COLOR.b or color.b

            local underlineAlpha = alphaOverride
            if (underlineAlpha == nil) then
                underlineAlpha = color.a
                if (alphaMultiplier ~= nil) then
                    underlineAlpha = underlineAlpha * alphaMultiplier
                end
            end
            drawColor.a = underlineAlpha
            _RoundedBox(MARKUP_BG_RADIUS, x, y + _max(block.thisY - 2, 0), block.thisX, 1, drawColor)
        end
    end
end

function Markup:GetLinkAt(cursorX, cursorY, xOffset, yOffset, horizontalAlign, verticalAlign, textAlign)
    if (_type(cursorX) ~= 'number' or _type(cursorY) ~= 'number') then
        return nil
    end

    xOffset = xOffset or 0
    yOffset = yOffset or 0
    horizontalAlign = horizontalAlign or alignLeft
    verticalAlign = verticalAlign or alignTop

    local xAlignOffset, yAlignOffset = _getDrawAlignmentOffsets(self, horizontalAlign, verticalAlign)
    for index = 1, #self.blocks do
        local block = self.blocks[index]
        if (block.linkURL and block.thisX > 0 and block.thisY > 0) then
            local x, y = _getBlockDrawPosition(self, block, xOffset, yOffset, xAlignOffset, yAlignOffset, textAlign)
            if (cursorX >= x and cursorX <= x + block.thisX and cursorY >= y and cursorY <= y + block.thisY) then
                return block.linkURL, block.linkId
            end
        end
    end

    return nil
end

function Markup:UpdateLinkHover(cursorX, cursorY, xOffset, yOffset, horizontalAlign, verticalAlign, textAlign)
    local url, linkId = self:GetLinkAt(cursorX, cursorY, xOffset, yOffset, horizontalAlign, verticalAlign, textAlign)
    self.hoveredLinkId = linkId
    self.hoveredLinkURL = url
    return url
end

function Markup:SetLinkCallback(callback)
    if (callback ~= nil and _type(callback) ~= 'function') then
        return false
    end

    self.linkCallback = callback
    return self
end

function Markup:HandleLinkClick(cursorX, cursorY, mouseCode, xOffset, yOffset, horizontalAlign, verticalAlign, textAlign)
    if (MOUSE_LEFT == nil or mouseCode ~= MOUSE_LEFT) then
        return false
    end

    local url = self:GetLinkAt(cursorX, cursorY, xOffset, yOffset, horizontalAlign, verticalAlign, textAlign)
    if (not url) then
        return false
    end

    if self.linkCallback then
        self.linkCallback(url, self)
        return true, url
    end

    if (gui and gui.OpenURL) then
        gui.OpenURL(url)
        return true, url
    end

    return false
end

function Markup:BindToPanel(panel)
    if (not panel or not panel.SetMouseInputEnabled or not panel.SetCursor or not panel.CursorPos) then
        return false
    end

    if (self._panelBinding and self._panelBinding.panel == panel) then
        return self
    end

    if self._panelBinding then
        self:UnbindFromPanel()
    end

    local markup = self
    local previousMouseInputEnabled
    if (_type(panel.IsMouseInputEnabled) == 'function') then
        previousMouseInputEnabled = panel:IsMouseInputEnabled()
    end

    local binding = {
        panel = panel,
        previousOnCursorMoved = panel.OnCursorMoved,
        previousOnMousePressed = panel.OnMousePressed,
        previousOnCursorExited = panel.OnCursorExited,
        previousMouseInputEnabled = previousMouseInputEnabled
    }

    binding.onCursorMoved = function(sl, cursorX, cursorY, ...)
        if binding.previousOnCursorMoved then
            binding.previousOnCursorMoved(sl, cursorX, cursorY, ...)
        end

        local drawOptions = markup._lastDrawOptions
        local url
        if drawOptions then
            url = markup:UpdateLinkHover(cursorX, cursorY, drawOptions.x, drawOptions.y, drawOptions.horizontalAlign, drawOptions.verticalAlign, drawOptions.textAlign)
        end

        if url then
            if (not markup._linkCursorActive) then
                markup._linkPreviousCursor = sl.GetCursor and sl:GetCursor() or 'arrow'
            end
            sl:SetCursor('hand')
            markup._linkCursorActive = true
        elseif markup._linkCursorActive then
            sl:SetCursor(markup._linkPreviousCursor or 'arrow')
            markup._linkCursorActive = false
        end
    end

    binding.onMousePressed = function(sl, mouseCode, ...)
        local drawOptions = markup._lastDrawOptions
        if (drawOptions and mouseCode == MOUSE_LEFT) then
            local cursorX, cursorY = sl:CursorPos()
            if (markup:HandleLinkClick(cursorX, cursorY, mouseCode, drawOptions.x, drawOptions.y, drawOptions.horizontalAlign, drawOptions.verticalAlign, drawOptions.textAlign)) then
                return true
            end
        end

        if binding.previousOnMousePressed then
            return binding.previousOnMousePressed(sl, mouseCode, ...)
        end
    end

    binding.onCursorExited = function(sl, ...)
        if binding.previousOnCursorExited then
            binding.previousOnCursorExited(sl, ...)
        end

        markup.hoveredLinkId = nil
        markup.hoveredLinkURL = nil
        if markup._linkCursorActive then
            sl:SetCursor(markup._linkPreviousCursor or 'arrow')
            markup._linkCursorActive = false
        end
    end

    panel.OnCursorMoved = binding.onCursorMoved
    panel.OnMousePressed = binding.onMousePressed
    panel.OnCursorExited = binding.onCursorExited
    panel:SetMouseInputEnabled(true)
    self._panelBinding = binding
    return self
end

function Markup:UnbindFromPanel()
    local binding = self._panelBinding
    if (not binding) then
        return false
    end

    local panel = binding.panel
    if (panel) then
        if (panel.OnCursorMoved == binding.onCursorMoved) then
            panel.OnCursorMoved = binding.previousOnCursorMoved
        end

        if (panel.OnMousePressed == binding.onMousePressed) then
            panel.OnMousePressed = binding.previousOnMousePressed
        end

        if (panel.OnCursorExited == binding.onCursorExited) then
            panel.OnCursorExited = binding.previousOnCursorExited
        end

        if (binding.previousMouseInputEnabled ~= nil and panel.SetMouseInputEnabled) then
            panel:SetMouseInputEnabled(binding.previousMouseInputEnabled)
        end

        if (self._linkCursorActive and panel.SetCursor) then
            panel:SetCursor(self._linkPreviousCursor or 'arrow')
        end
    end

    self._panelBinding = nil
    self._linkCursorActive = false
    self._linkPreviousCursor = nil
    self.hoveredLinkId = nil
    self.hoveredLinkURL = nil
    return self
end

function Markup:ParseRewriteMarkup(source, font, color, maxWidth)
    self.hoveredLinkId = nil
    self.hoveredLinkURL = nil

    source = _tostring(source or '')
    if utf8lib.force then
        source = utf8lib.force(source)
    end
    source = _gsub(source, '\r\n?', '\n')

    font = font or defaultFontName
    color = color or _Color(255, 255, 255, 255)
    maxWidth = _type(maxWidth) == 'number' and maxWidth > 0 and maxWidth or nil
    local runs = _parseRuns(source, font, color)
    local blocks = {  }
    local lineWidths = {  }
    local totalWidth = 0
    local totalHeight = 0
    local x = 0
    local lineY = 0
    local lineHeight = 0
    local firstBlockOnLine = 1
    local bufferText = ''
    local bufferWidth = 0
    local bufferHeight = 0
    local bufferStyle
    local activeStyle
    local currentFont
    local fontHeights = {  }
    local hasText = false

    local function measure(value, useFont)
        useFont = useFont or font
        if (currentFont ~= useFont) then
            _SetFont(useFont)
            currentFont = useFont
        end

        local width, height = _GetTextSize(value)
        return width or 0, height or 16
    end

    local function getFontHeight(useFont)
        local cachedHeight = fontHeights[useFont]
        if cachedHeight then
            return cachedHeight
        end

        local _, height = measure('Mg', useFont)
        height = height > 0 and height or 16
        fontHeights[useFont] = height
        return height
    end

    local function flushBuffer()
        if (bufferText == '') then
            return
        end

        local style = bufferStyle or activeStyle
        local width, height
        if (bufferWidth ~= nil) then
            width, height = bufferWidth, bufferHeight
        else
            width, height = measure(bufferText, style.font)
        end

        local block = {
            text = bufferText,
            font = style.font,
            color = style.color,
            colour = style.color,
            linkURL = style.linkURL,
            linkId = style.linkId,
            isDefaultLinkColor = style.isDefaultLinkColor,
            bgR = style.bgR,
            bgG = style.bgG,
            bgB = style.bgB,
            bgA = style.bgA,
            bg_r = style.bgR,
            bg_g = style.bgG,
            bg_b = style.bgB,
            bg_a = style.bgA,
            thisX = width,
            thisY = height,
            offset = {
                x = x,
                y = lineY
            },
            height = 0
        }

        blocks[#blocks + 1] = block
        x = x + width
        lineHeight = _max(lineHeight, height)
        bufferText = ''
        bufferWidth = nil
        bufferHeight = nil
        bufferStyle = nil
    end

    local function finishLine(force, emptyFont)
        flushBuffer()
        if (not force and firstBlockOnLine > #blocks and x == 0) then
            return
        end

        local height = lineHeight
        if (height <= 0) then
            height = getFontHeight(emptyFont or font)
        end

        for index = firstBlockOnLine, #blocks do
            blocks[index].height = height
        end

        lineWidths[lineY] = x
        totalWidth = _max(totalWidth, x)
        totalHeight = totalHeight + height
        lineY = lineY + height
        x = 0
        lineHeight = 0
        firstBlockOnLine = #blocks + 1
    end

    local function appendBuffer(value, width, height)
        if (value == '') then
            return
        end

        bufferStyle = bufferStyle or activeStyle
        bufferText = bufferText .. value
        if (width ~= nil) then
            bufferWidth = width
            bufferHeight = height
        else
            bufferWidth = nil
            bufferHeight = nil
        end
    end

    local function trimBufferSpaces()
        local trimmed = _gsub(bufferText, ' +$', '')
        if (trimmed == bufferText) then
            return
        end

        bufferText = trimmed
        if (trimmed == '') then
            bufferWidth = nil
            bufferHeight = nil
            bufferStyle = nil
        else
            bufferWidth, bufferHeight = measure(trimmed, bufferStyle.font)
        end
    end

    local function newLine(useFont)
        finishLine(true, useFont or (activeStyle and activeStyle.font) or font)
    end

    local function advanceTab(useFont)
        lineHeight = _max(lineHeight, getFontHeight(useFont))
        local nextStop = _ceil(x / 50) * 50
        if (nextStop <= x) then
            nextStop = nextStop + 50
        end

        if (maxWidth and x > 0 and nextStop > maxWidth) then
            newLine(useFont)
        else
            x = nextStop
        end
    end

    local function splitLongWord(word, useFont)
        trimBufferSpaces()
        flushBuffer()
        if (x > 0) then
            newLine(useFont)
        end

        local piece = ''
        local pieceWidth, pieceHeight = 0, 0
        _forEachCharacter(word, function(character)
            local candidate = piece .. character
            local candidateWidth, candidateHeight = measure(candidate, useFont)

            if (piece ~= '' and maxWidth and x + candidateWidth > maxWidth) then
                appendBuffer(piece, pieceWidth, pieceHeight)
                flushBuffer()
                newLine(useFont)
                piece = character
                pieceWidth, pieceHeight = measure(character, useFont)
            else
                piece = candidate
                pieceWidth = candidateWidth
                pieceHeight = candidateHeight
            end
        end)

        appendBuffer(piece, pieceWidth, pieceHeight)
    end

    local function addWord(word)
        local combined = bufferText .. word
        local combinedWidth, combinedHeight = measure(combined, activeStyle.font)

        if (maxWidth and x + combinedWidth > maxWidth and (x > 0 or bufferText ~= '')) then
            trimBufferSpaces()
            flushBuffer()
            if (x > 0) then
                newLine(activeStyle.font)
            end
            combinedWidth, combinedHeight = measure(word, activeStyle.font)
        end

        if (maxWidth and combinedWidth > maxWidth) then
            splitLongWord(word, activeStyle.font)
            return
        end

        appendBuffer(word, combinedWidth, combinedHeight)
    end

    local function addSpaces(spaces)
        local combinedWidth, combinedHeight = measure(bufferText .. spaces, activeStyle.font)
        if (maxWidth and x + combinedWidth > maxWidth and (x > 0 or bufferText ~= '')) then
            trimBufferSpaces()
            flushBuffer()
            if (x > 0) then
                newLine(activeStyle.font)
            end
            return
        end

        appendBuffer(spaces, combinedWidth, combinedHeight)
    end

    local function processUnwrappedRun(run)
        local value = run.text
        local cursor = 1

        while (cursor <= #value) do
            local delimiterStart, delimiterEnd = _find(value, '[\n\t]', cursor)
            if (not delimiterStart) then
                appendBuffer(_sub(value, cursor))
                break
            end

            if (delimiterStart > cursor) then
                appendBuffer(_sub(value, cursor, delimiterStart - 1))
            end

            flushBuffer()
            local delimiter = _sub(value, delimiterStart, delimiterEnd)
            if (delimiter == '\n') then
                newLine(run.font)
            else
                advanceTab(run.font)
            end

            cursor = delimiterEnd + 1
        end
    end

    local function processWrappedRun(run)
        local tokenType
        local tokenParts = {  }

        local function flushToken()
            if (not tokenType) then
                return
            end

            local token = DTable:Concat(tokenParts)
            if (tokenType == 'space') then
                addSpaces(token)
            else
                addWord(token)
            end
            tokenType = nil
            tokenParts = {  }
        end

        _forEachCharacter(run.text, function(character)
            if (character == '\n' or character == '\t') then
                flushToken()
                flushBuffer()
                if (character == '\n') then
                    newLine(run.font)
                else
                    advanceTab(run.font)
                end
            elseif (character == ' ') then
                if (tokenType ~= 'space') then
                    flushToken()
                    tokenType = 'space'
                end
                tokenParts[#tokenParts + 1] = character
            else
                if (tokenType ~= 'word') then
                    flushToken()
                    tokenType = 'word'
                end
                tokenParts[#tokenParts + 1] = character
            end
        end)

        flushToken()
    end

    for index = 1, #runs do
        local run = runs[index]
        hasText = true

        if (bufferStyle and not _sameStyle(bufferStyle, run)) then
            flushBuffer()
        end
        activeStyle = run

        if maxWidth then
            processWrappedRun(run)
        else
            processUnwrappedRun(run)
        end
    end

    if hasText then
        finishLine(true, activeStyle and activeStyle.font or font)
    end

    self.blocks = blocks
    self.totalWidth = totalWidth
    self.totalHeight = totalHeight
    self.lineWidths = lineWidths
    self.maxWidth = maxWidth
    return self
end

-- Preserve the established markup-object method names.
function Markup:GetWidth()
    return self:GetRewriteWidth()
end

function Markup:GetMaxWidth()
    return self:GetRewriteMaxWidth()
end

function Markup:GetHeight()
    return self:GetRewriteHeight()
end

function Markup:Size()
    return self:GetRewriteSize()
end

function Markup:Draw(xOffset, yOffset, horizontalAlign, verticalAlign, alphaOverride, textAlign, alphaMultiplier)
    return self:DrawRewrite(xOffset, yOffset, horizontalAlign, verticalAlign, alphaOverride, textAlign, alphaMultiplier)
end

function Markup:ParseMarkup(source, font, color, maxWidth)
    return self:ParseRewriteMarkup(source, font, color, maxWidth)
end

local cleanTextCache = {  }
local cleanTextCacheOrder = {  }
local cleanTextCacheLimit = 256
local cleanTextCacheCount = 0
local cleanTextCacheIndex = 1

local drawMarkupCache = {  }
local drawMarkupCacheOrder = {  }
local drawMarkupCacheLimit = 128
local drawMarkupCacheCount = 0
local drawMarkupCacheIndex = 1
local defaultColorCacheKey = {  }
local drawParsePanelBindings = _setmetatable({}, { __mode = 'k' })

local function _clearCaches()
    cleanTextCache = {  }
    cleanTextCacheOrder = {  }
    cleanTextCacheCount = 0
    cleanTextCacheIndex = 1
    drawMarkupCache = {  }
    drawMarkupCacheOrder = {  }
    drawMarkupCacheCount = 0
    drawMarkupCacheIndex = 1
end

local function _addCleanTextCache(key, value)
    if (cleanTextCacheCount < cleanTextCacheLimit) then
        cleanTextCacheCount = cleanTextCacheCount + 1
        cleanTextCacheOrder[cleanTextCacheCount] = key
    else
        local oldKey = cleanTextCacheOrder[cleanTextCacheIndex]
        cleanTextCache[oldKey] = nil
        cleanTextCacheOrder[cleanTextCacheIndex] = key
        cleanTextCacheIndex = cleanTextCacheIndex % cleanTextCacheLimit + 1
    end

    cleanTextCache[key] = value
end

function RewriteAPI:CleanRewriteMarkupText(source)
    if (source == nil or source == '') then
        return ''
    end

    source = _tostring(source)
    local cached = cleanTextCache[source]
    if (cached ~= nil) then
        return cached
    end

    local result = {  }
    local cursor = 1
    local linkIsOpen = false
    while (cursor <= #source) do
        local opening = _find(source, '{', cursor, true)
        if (not opening) then
            result[#result + 1] = _sub(source, cursor)
            break
        end

        if (opening > cursor) then
            result[#result + 1] = _sub(source, cursor, opening - 1)
        end

        local closing = _find(source, '}', opening + 1, true)
        if (not closing) then
            result[#result + 1] = _sub(source, opening)
            break
        end

        local rawTag = _sub(source, opening + 1, closing - 1)
        local action, name = _parseTag(rawTag)
        local preserveNestedOpen = action == 'open' and name == 'url' and linkIsOpen
        if (not action or preserveNestedOpen) then
            result[#result + 1] = _sub(source, opening, closing)
        elseif (action == 'open' and name == 'url') then
            linkIsOpen = true
        elseif (action == 'close' and name == 'url') then
            linkIsOpen = false
        end

        cursor = closing + 1
    end

    local cleanText = DTable:Concat(result)
    _addCleanTextCache(source, cleanText)
    return cleanText
end

function RewriteAPI:CreateRewriteMarkup(text, font, color, maxWidth)
    local markup = _setmetatable({  }, Markup)
    return markup:ParseRewriteMarkup(text, font, color, maxWidth)
end

local function _drawCacheKeyPart(value)
    local valueType = _type(value)
    local valueString = _tostring(value)
    return _format('%d:%s%d:%s', #valueType, valueType, #valueString, valueString)
end

local function createDrawCacheKey(text, font, maxWidth)
    return _drawCacheKeyPart(text) .. _drawCacheKeyPart(font) .. _drawCacheKeyPart(maxWidth)
end

local function createDrawColorCacheKey(color)
    if (not color) then
        return defaultColorCacheKey
    end

    return _drawCacheKeyPart(color.r) .. _drawCacheKeyPart(color.g) .. _drawCacheKeyPart(color.b)
end

local function _addDrawMarkupCache(key, colorKey, markup)
    if (drawMarkupCacheCount < drawMarkupCacheLimit) then
        drawMarkupCacheCount = drawMarkupCacheCount + 1
        drawMarkupCacheOrder[drawMarkupCacheCount] = {
            key = key,
            color = colorKey
        }
    else
        local oldEntry = drawMarkupCacheOrder[drawMarkupCacheIndex]
        local oldColors = drawMarkupCache[oldEntry.key]
        if oldColors then
            oldColors[oldEntry.color] = nil
            if (_next(oldColors) == nil) then
                drawMarkupCache[oldEntry.key] = nil
            end
        end

        drawMarkupCacheOrder[drawMarkupCacheIndex] = {
            key = key,
            color = colorKey
        }
        drawMarkupCacheIndex = drawMarkupCacheIndex % drawMarkupCacheLimit + 1
    end

    local colors = drawMarkupCache[key]
    if (not colors) then
        colors = {  }
        drawMarkupCache[key] = colors
    end
    colors[colorKey] = markup
end

local function _getDrawMarkup(self, text, font, color, maxWidth)
    local colorType = color and _type(color)
    local canReadColor = color == nil or colorType == 'table' or colorType == 'Color'
    local hasColorChannels = canReadColor and color and _isnumber(color.r) and _isnumber(color.g) and _isnumber(color.b)
    local colorAlpha = hasColorChannels and color.a or nil
    if (not _isnumber(colorAlpha)) then
        colorAlpha = 255
    end

    local alphaMultiplier = colorAlpha < 255 and colorAlpha / 255 or nil
    local cacheable = _type(text) == 'string' and #text <= 4096 and (font == nil or _type(font) == 'string') and (maxWidth == nil or _type(maxWidth) == 'number') and (color == nil or hasColorChannels)

    local key
    local colorKey
    if (cacheable) then
        key = createDrawCacheKey(text, font, maxWidth)
        colorKey = createDrawColorCacheKey(color)

        local colors = drawMarkupCache[key]
        local cached = colors and colors[colorKey]
        if cached then
            return cached, alphaMultiplier
        end
    end

    -- Markup layout does not depend on opacity. Parse with an opaque base color
    -- so animated alpha values can reuse the same cached layout.
    local parseColor = color
    if (hasColorChannels) then
        parseColor = _Color(color.r, color.g, color.b, 255)
    end

    local markup = self:CreateRewriteMarkup(text, font, parseColor, maxWidth)
    if (markup and cacheable) then
        _addDrawMarkupCache(key, colorKey, markup)
    end

    return markup, alphaMultiplier
end

local function _getCurrentFrameNumber()
    if (_type(FrameNumber) == 'function') then
        return FrameNumber()
    end
    return 0
end

local function _resetDrawParsePanelFrame(binding, panel)
    local frame = _getCurrentFrameNumber()
    if (binding.frame ~= frame) then
        binding.frame = frame
        binding.entries = {  }
        if (binding.linkCursorActive and panel and panel.SetCursor) then
            panel:SetCursor(binding.previousCursor or 'arrow')
        end
        binding.previousCursor = nil
        binding.linkCursorActive = false
    end
end

local function _updateDrawParsePanelHover(binding, panel, cursorX, cursorY)
    local hoveredEntry
    for index = #binding.entries, 1, -1 do
        local entry = binding.entries[index]
        local url, linkId = entry.markup:GetLinkAt(cursorX, cursorY, entry.x, entry.y, entry.xAlign, entry.yAlign, entry.textAlign)
        if (url and not hoveredEntry) then
            entry.hoveredLinkId = linkId
            entry.hoveredLinkURL = url
            hoveredEntry = entry
        else
            entry.hoveredLinkId = nil
            entry.hoveredLinkURL = nil
        end
    end

    if hoveredEntry then
        if (not binding.linkCursorActive) then
            binding.previousCursor = panel.GetCursor and panel:GetCursor() or 'arrow'
        end
        panel:SetCursor('hand')
        binding.linkCursorActive = true
    elseif binding.linkCursorActive then
        panel:SetCursor(binding.previousCursor or 'arrow')
        binding.previousCursor = nil
        binding.linkCursorActive = false
    end
end

local function _clearDrawParsePanelHover(binding, panel)
    for index = 1, #binding.entries do
        local entry = binding.entries[index]
        entry.hoveredLinkId = nil
        entry.hoveredLinkURL = nil
    end

    if binding.linkCursorActive then
        panel:SetCursor(binding.previousCursor or 'arrow')
        binding.previousCursor = nil
        binding.linkCursorActive = false
    end
end

local function _getDrawParsePanelBinding(panel)
    local binding = drawParsePanelBindings[panel]
    if (binding) then
        return binding
    end

    if (not panel.SetMouseInputEnabled or not panel.SetCursor or not panel.CursorPos) then
        return nil
    end

    local previousMouseInputEnabled
    if (_type(panel.IsMouseInputEnabled) == 'function') then
        previousMouseInputEnabled = panel:IsMouseInputEnabled()
    end

    binding = {
        frame = nil,
        entries = {  },
        previousOnCursorMoved = panel.OnCursorMoved,
        previousOnMousePressed = panel.OnMousePressed,
        previousOnCursorExited = panel.OnCursorExited,
        previousMouseInputEnabled = previousMouseInputEnabled
    }

    binding.onCursorMoved = function(sl, cursorX, cursorY, ...)
        if (binding.previousOnCursorMoved) then
            binding.previousOnCursorMoved(sl, cursorX, cursorY, ...)
        end

        _updateDrawParsePanelHover(binding, sl, cursorX, cursorY)
    end

    binding.onMousePressed = function(sl, mouseCode, ...)
        if (MOUSE_LEFT ~= nil and mouseCode == MOUSE_LEFT) then
            local cursorX, cursorY = sl:CursorPos()
            for index = #binding.entries, 1, -1 do
                local entry = binding.entries[index]
                if entry.markup:HandleLinkClick(cursorX, cursorY, mouseCode, entry.x, entry.y, entry.xAlign, entry.yAlign, entry.textAlign) then
                    return true
                end
            end
        end

        if (binding.previousOnMousePressed) then
            return binding.previousOnMousePressed(sl, mouseCode, ...)
        end
    end

    binding.onCursorExited = function(sl, ...)
        if (binding.previousOnCursorExited) then
            binding.previousOnCursorExited(sl, ...)
        end

        _clearDrawParsePanelHover(binding, sl)
    end

    panel.OnCursorMoved = binding.onCursorMoved
    panel.OnMousePressed = binding.onMousePressed
    panel.OnCursorExited = binding.onCursorExited
    panel:SetMouseInputEnabled(true)
    drawParsePanelBindings[panel] = binding
    return binding
end

local function _markupHasLinks(markup)
    for index = 1, #markup.blocks do
        if markup.blocks[index].linkURL then
            return true
        end
    end

    return false
end

local function _registerDrawParsePanelEntry(panel, markup, x, y, xAlign, yAlign, textAlign)
    local binding = _getDrawParsePanelBinding(panel)
    if (not binding) then
        return nil
    end

    _resetDrawParsePanelFrame(binding, panel)
    local entry = {
        markup = markup,
        x = x,
        y = y,
        xAlign = xAlign,
        yAlign = yAlign,
        textAlign = textAlign
    }
    binding.entries[#binding.entries + 1] = entry

    if (not panel.IsHovered or panel:IsHovered()) then
        local cursorX, cursorY = panel:CursorPos()
        _updateDrawParsePanelHover(binding, panel, cursorX, cursorY)
    end

    return entry
end

function RewriteAPI:DrawRewriteText(text, font, x, y, color, xAlign, yAlign, maxWidth, textAlign, panel)
    x = x or 0
    y = y or 0
    xAlign = xAlign or alignCenter
    yAlign = yAlign or alignCenter
    textAlign = textAlign or alignCenter

    local panelBinding = panel and drawParsePanelBindings[panel]
    if panelBinding then
        _resetDrawParsePanelFrame(panelBinding, panel)
    end

    local markup, alphaMultiplier = _getDrawMarkup(self, text, font, color, maxWidth)
    if markup then
        local entry
        if (panel and _markupHasLinks(markup)) then
            entry = _registerDrawParsePanelEntry(panel, markup, x, y, xAlign, yAlign, textAlign)
        end

        local previousHoveredLinkId = markup.hoveredLinkId
        local previousHoveredLinkURL = markup.hoveredLinkURL
        if entry then
            markup.hoveredLinkId = entry.hoveredLinkId
            markup.hoveredLinkURL = entry.hoveredLinkURL
        end

        markup:DrawRewrite(x, y, xAlign, yAlign, nil, textAlign, alphaMultiplier)

        if entry then
            markup.hoveredLinkId = previousHoveredLinkId
            markup.hoveredLinkURL = previousHoveredLinkURL
        end
    end
end

function RewriteAPI:GetRewriteTextSize(text, font)
    if (text == nil or text == '') then
        return 0, 0
    end

    local cleanText = self:CleanRewriteMarkupText(_tostring(text))
    cleanText = _gsub(cleanText, '\r\n?', '\n')
    if (cleanText == '') then
        return 0, 0
    end

    font = font or defaultFontName

    local lines = {  }
    local cursor = 1
    while true do
        local newline = _find(cleanText, '\n', cursor, true)
        if (not newline) then
            lines[#lines + 1] = _sub(cleanText, cursor)
            break
        end
        lines[#lines + 1] = _sub(cleanText, cursor, newline - 1)
        cursor = newline + 1
    end

    local maxWidth = 0
    for index = 1, #lines do
        local width = DUtils:TextSize(lines[index], font).w
        maxWidth = _max(maxWidth, width or 0)
    end

    local lineHeight = DUtils:TextSize('Test', font).h
    lineHeight = lineHeight or 16
    local widthMargin = #lines > 1 and 1.001 or 1.01
    return maxWidth * widthMargin, lineHeight * #lines
end

-- Preserve the established DUtils API and argument order. The implementation
-- remains local to this file; callers continue using the original names.
function DUtils:CreateMarkup(text, font, color, maxWidth)
    return RewriteAPI:CreateRewriteMarkup(text, font, color, maxWidth)
end

function DUtils:DrawParseText(text, font, x, y, color, xAlign, yAlign, maxWidth, textAlign, panel)
    return RewriteAPI:DrawRewriteText(text, font, x, y, color, xAlign, yAlign, maxWidth, textAlign, panel)
end

function DUtils:CleanMarkupText(text)
    return RewriteAPI:CleanRewriteMarkupText(text)
end

function DUtils:GetSafeTextSize(text, font)
    return RewriteAPI:GetRewriteTextSize(text, font)
end