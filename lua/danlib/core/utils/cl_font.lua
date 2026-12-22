/***
 *   @addon         DanLib
 *   @component     Font
 *   @license       MIT License
 *   @version       2.1.0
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
local DHook = DanLib.Hook
local DTable = DanLib.Table

local _ScrW = ScrW
local _ScrH = ScrH
local _type = type
local _tonumber = tonumber
local _tostring = tostring
local _IsValid = IsValid
local _pairs = pairs
local _ipairs = ipairs
local _min = math.min
local _max = math.max
local _abs = math.abs
local _len = string.len
local _byte = string.byte
local _floor = math.floor
local _sub = string.sub
local _Explode = string.Explode
local _surfaceCreateFont = surface.CreateFont
local _surfaceSetFont = surface.SetFont
local _surfaceGetTextSize = surface.GetTextSize

local SH = _ScrH() / 1080
local SW = _ScrW() / 1920
local Ratio = _min(SH, SW)

-- Font information storage
local fontCache = { }
local adaptiveFonts = { }
local adaptiveTestFontIDs = { }
local adaptiveTestFonts = { }
local adaptiveTextMeasurements = { }
local adaptiveTextMeasurementCount = 0
local nextAdaptiveTestFontID = 0
local MAX_ADAPTIVE_TEXT_MEASUREMENTS = 512

local function _clearTextMeasurementCache(fontName)
    if fontName then
        adaptiveTextMeasurements[fontName] = nil
        return
    end

    adaptiveTextMeasurements = { }
    adaptiveTextMeasurementCount = 0
end

local function _getCachedTextSize(fontName, text, fontAlreadySet)
    text = _tostring(text or '')

    local fontMeasurements = adaptiveTextMeasurements[fontName]
    local cached = fontMeasurements and fontMeasurements[text]
    if cached then
        return cached[1], cached[2]
    end

    if (not fontAlreadySet) then
        _surfaceSetFont(fontName)
    end

    local width, height = _surfaceGetTextSize(text)
    if (adaptiveTextMeasurementCount >= MAX_ADAPTIVE_TEXT_MEASUREMENTS) then
        _clearTextMeasurementCache()
    end

    fontMeasurements = adaptiveTextMeasurements[fontName]
    if (not fontMeasurements) then
        fontMeasurements = { }
        adaptiveTextMeasurements[fontName] = fontMeasurements
    end

    fontMeasurements[text] = { width, height }
    adaptiveTextMeasurementCount = adaptiveTextMeasurementCount + 1
    return width, height
end

local function _getAdaptiveTestFont(self, font, weight, size)
    local faceKey = _tostring(font) .. '|' .. _tostring(weight)
    local fontID = adaptiveTestFontIDs[faceKey]
    if (not fontID) then
        nextAdaptiveTestFontID = nextAdaptiveTestFontID + 1
        fontID = nextAdaptiveTestFontID
        adaptiveTestFontIDs[faceKey] = fontID
    end

    local fontName = 'danlib_adaptive_test_' .. fontID .. '_' .. size
    local scaledSize = self:GetSize(size)
    if (adaptiveTestFonts[fontName] ~= scaledSize) then
        _surfaceCreateFont(fontName, {
            font = font,
            size = scaledSize,
            weight = weight,
            extended = true
        })
        adaptiveTestFonts[fontName] = scaledSize
        _clearTextMeasurementCache(fontName)
    end

    return fontName
end

local function _registerFontSpec(name, fontSpec)
    D3D = D3D or { }
    D3D._FontSpecs = D3D._FontSpecs or { }
    D3D._FontSpecs[name] = DTable:Copy(fontSpec)

    if (D3D.Text and D3D.Text.RegisterFont) then
        D3D.Text.RegisterFont(name, fontSpec)
    end
end

function DBase:GetSize(number)
    return number * Ratio * (DDI.Scale or 1)
end

-- Get font information by name
function DBase:GetFontInfo(fontName)
    if (not fontCache[fontName]) then
        local testText = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
        local w, h = _getCachedTextSize(fontName, testText)
        local avgCharWidth = w / _len(testText)

        fontCache[fontName] = {
            name = fontName,
            height = h,
            avgCharWidth = avgCharWidth,
            testWidth = w,
            created = true
        }
    end
    return fontCache[fontName]
end

-- Get optimal font size for given constraints
function DBase:GetOptimalFontSize(text, maxWidth, maxHeight, baseFontSize, minSize, maxSize, font, weight)
    minSize = _max(1, _floor(_tonumber(minSize) or 8))
    maxSize = _max(minSize, _floor(_tonumber(maxSize) or 100))
    font = font or 'Montserrat Regular'
    weight = weight or 500

    -- Binary search for optimal size
    local low, high = minSize, maxSize
    local bestSize
    while low <= high do
        local testSize = _floor((low + high) / 2)
        local testFont = _getAdaptiveTestFont(self, font, weight, testSize)

        _surfaceSetFont(testFont)
        local width, height = _getCachedTextSize(testFont, text, true)
        if (width <= maxWidth and height <= maxHeight) then
            bestSize = testSize
            low = testSize + 1
        else
            high = testSize - 1
        end
    end

    -- If even the minimum size does not fit, return the smallest allowed size.
    return bestSize or minSize
end

-- Create adaptive font that scales with container
function DBase:CreateAdaptiveFont(name, baseSize, containerPanel, text, options)
    options = options or { }
    local font = options.font or 'Montserrat Regular'
    local weight = options.weight or 500
    local minSize = options.minSize or 8
    local maxSize = options.maxSize or 100
    local padding = options.padding or 10
    local adaptiveData = {
        name = name,
        baseSize = baseSize,
        container = containerPanel,
        text = text,
        font = font,
        weight = weight,
        minSize = minSize,
        maxSize = maxSize,
        padding = padding,
        lastWidth = 0,
        lastHeight = 0,
        currentSize = nil
    }

    adaptiveFonts[name] = adaptiveData
    -- Initial font creation
    self:UpdateAdaptiveFont(name)
    return name
end

-- Update adaptive font based on container size
function DBase:UpdateAdaptiveFont(name)
    local data = adaptiveFonts[name]
    if (not data or not _IsValid(data.container)) then
        return
    end

    local w, h = data.container:GetSize()
    w = _max(0, w - data.padding)
    h = _max(0, h - data.padding)

    -- Only update if container size changed significantly
    if (data.currentSize == nil or _abs(w - data.lastWidth) > 5 or _abs(h - data.lastHeight) > 5) then
        data.lastWidth = w
        data.lastHeight = h

        local optimalSize = self:GetOptimalFontSize(data.text, w, h, data.baseSize, data.minSize, data.maxSize, data.font, data.weight)
        if (optimalSize ~= data.currentSize) then
            data.currentSize = optimalSize

            local tbl = {
                font = data.font,
                size = self:GetSize(optimalSize),
                weight = data.weight,
                extended = true
            }

            _surfaceCreateFont(data.name, tbl)
            _registerFontSpec(data.name, tbl)
            fontCache[data.name] = nil -- Clear cache to force refresh
            _clearTextMeasurementCache(data.name)
        end
    end
end

-- Stop tracking an adaptive font without removing its engine font definition.
function DBase:RemoveAdaptiveFont(name)
    if (not adaptiveFonts[name]) then
        return false
    end
    adaptiveFonts[name] = nil
    return true
end

-- Get text dimensions for word wrapping
function DBase:GetTextDimensions(text, fontName)
    return _getCachedTextSize(fontName, text)
end

local function appendWrappedWord(lines, currentLine, word, fontName, maxWidth)
    local candidate = currentLine
    if (candidate ~= '') then
        candidate = candidate .. ' ' .. word
    else
        candidate = word
    end

    local candidateWidth = _getCachedTextSize(fontName, candidate, true)
    if (candidateWidth <= maxWidth) then
        return candidate
    end

    if (currentLine ~= '') then
        lines[#lines + 1] = currentLine
        currentLine = ''
    end

    local wordWidth = _getCachedTextSize(fontName, word, true)
    if (wordWidth <= maxWidth) then
        return word
    end

    -- Split an overlong word by UTF-8 codepoint, not by raw byte.
    local partialWord = ''
    local position = 1
    local wordLength = _len(word)
    while (position <= wordLength) do
        local firstByte = _byte(word, position)
        local charLength = 1
        if (firstByte and firstByte >= 240 and firstByte <= 244) then
            charLength = 4
        elseif (firstByte and firstByte >= 224 and firstByte <= 239) then
            charLength = 3
        elseif (firstByte and firstByte >= 194 and firstByte <= 223) then
            charLength = 2
        end

        for offset = 1, charLength - 1 do
            local continuation = _byte(word, position + offset)
            if (not continuation or continuation < 128 or continuation > 191) then
                charLength = 1
                break
            end
        end

        local character = _sub(word, position, position + charLength - 1)
        local testLine = partialWord .. character
        local characterWidth = _getCachedTextSize(fontName, testLine, true)
        if (characterWidth <= maxWidth or partialWord == '') then
            partialWord = testLine
        else
            lines[#lines + 1] = partialWord
            partialWord = character
        end

        position = position + charLength
    end

    return partialWord
end

-- Calculate line breaks for text wrapping
function DBase:CalculateLineBreaks(text, fontName, maxWidth)
    local lines = { }
    local currentLine = ''

    _surfaceSetFont(fontName)
    local words = _Explode(' ', _tostring(text or ''))

    for _, word in _ipairs(words) do
        currentLine = appendWrappedWord(lines, currentLine, word, fontName, maxWidth)
    end

    if (currentLine ~= '') then
        lines[#lines + 1] = currentLine
    end

    return lines
end

function DBase:CreateFont(name, size, font, weight)
    local tbl = {
        font = font or 'Montserrat Regular',
        size = size or self:GetSize(18),
        weight = weight or 500,
        extended = true
    }

    _surfaceCreateFont(name, tbl)
    _registerFontSpec(name, tbl)
    fontCache[name] = nil
    _clearTextMeasurementCache(name)
end

--- Registers a font using a full surface.CreateFont-compatible table.
-- Supports all surface.CreateFont fields: italic, underline, strikeout,
-- shadow, outline, additive, rotary, symbol, antialias, extended, etc.
-- Defaults are applied for any omitted fields.
--
-- @param name (string): The name to register the font under.
-- @param tbl (table): A table of font parameters passed directly to surface.CreateFont.
-- @return (nil)
--
-- @xample
--      DBase:RegisterFont('my_bold_italic', {
--          font = 'Roboto',
--          size = DBase:GetSize(20),
--          weight = 700,
--          italic = true,
--          underline = true,
--      })
function DBase:RegisterFont(name, tbl)
    if (_type(tbl) ~= 'table') then
        error('tbl must be a table', 2)
    end

    local defaults = {
        font = 'Montserrat Regular',
        size = self:GetSize(18),
        weight = 500,
        extended = true
    }

    local final = DTable:Merge(defaults, tbl)
    _surfaceCreateFont(name, final)
    _registerFontSpec(name, final)
    fontCache[name] = nil
    _clearTextMeasurementCache(name)
end

function DBase:LoadedFonts()
    -- Montserrat Regular remains the default face.
    for size = 12, 100, 2 do
        self:CreateFont('danlib_font_' .. size, self:GetSize(size), 'Montserrat Regular', 500)
        -- Register the two additional Montserrat faces for common use.
        self:CreateFont('danlib_font_medium_' .. size, self:GetSize(size), 'Montserrat Medium', 500)
        self:CreateFont('danlib_font_bold_' .. size, self:GetSize(size), 'Montserrat Bold', 700)
    end
end
DBase:LoadedFonts()

-- Update all adaptive fonts
function DBase:UpdateAllAdaptiveFonts()
    for name, data in _pairs(adaptiveFonts) do
        if _IsValid(data.container) then
            self:UpdateAdaptiveFont(name)
        else
            adaptiveFonts[name] = nil
        end
    end
end

local needsFontUpdate = true
local function _ScreenSizeChanged(oldWidth, oldHeight, newWidth, newHeight)
    SW, SH = _ScrW() / 1920, _ScrH() / 1080
    local newRatio = _min(SH, SW)
    if (newRatio ~= Ratio) then
        Ratio = newRatio
        needsFontUpdate = true
        -- Clear font cache on screen size change
        fontCache = { }
        _clearTextMeasurementCache()
    end
end
DHook:Add('OnScreenSizeChanged', 'DanLib.ScreenSizeChanged', _ScreenSizeChanged)

-- Call DBase:LoadedFonts() only if necessary
DHook:Add('PostRender', 'DanLib.UpdateFonts', function()
    if needsFontUpdate then
        DBase:LoadedFonts()
        DBase:UpdateAllAdaptiveFonts()
        needsFontUpdate = false
        DHook:Run('DanLib.PostScreenSizeChanged')
    end
end)
