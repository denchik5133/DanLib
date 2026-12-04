/***
 *   @addon         DanLib
 *   @component     UI Button
 *   @license       MIT License
 *   @version       2.1.2
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   The file provides a convenient interface for creating buttons in the project.
 *
 *   @functions
 *                  - Create a button with text, icon, and hover effects.
 *                  - Set background color and hover color for the button.
 *                  - Add icon functionality with customizable size and color.
 *                  - Paint the button with appropriate styles based on its state (hovered, disabled).
 */

 

local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DCustomUtils = DanLib.CustomUtils.Create

local _max = math.max
local _min = math.min
local _Color = Color
local _unpack = unpack
local _IsColor = IsColor
local _type = type
local _IsValid = IsValid
local _tostring = tostring
local _drawSimpleText = draw.SimpleText

local DISABLED_BACKGROUND_ALPHA = 105
local DISABLED_ICON_ALPHA = 65
local DISABLED_TEXT_ALPHA = 55

local function resolveButtonValue(value, button)
    if (_type(value) == 'function') then
        return value(button)
    end

    return value
end

local function getDisabledColor(button, cacheKey, color)
    if (not _IsColor(color)) then
        return color
    end

    local r, g, b, a = color.r, color.g, color.b, color.a or 255
    local disabledAlpha = cacheKey == 'background' and DISABLED_BACKGROUND_ALPHA or cacheKey == 'icon' and DISABLED_ICON_ALPHA or DISABLED_TEXT_ALPHA
    local targetAlpha = _min(a, disabledAlpha)
    local cache = button._disabledColorCache
    if (not cache) then
        cache = { }
        button._disabledColorCache = cache
    end

    local entry = cache[cacheKey]
    if (not entry or entry.r ~= r or entry.g ~= g or entry.b ~= b or entry.a ~= a or entry.targetAlpha ~= targetAlpha) then
        entry = {
            r = r,
            g = g,
            b = b,
            a = a,
            targetAlpha = targetAlpha,
            color = _Color(r, g, b, targetAlpha)
        }
        cache[cacheKey] = entry
    end

    return entry.color
end

local function normalizeButtonOption(option)
    return _type(option) == 'table' and option or { option }
end

local function wrapButtonEventWithDisabledCheck(button, eventName)
    local original = button[eventName]
    button[eventName] = function(sl, ...)
        if (not sl:GetDisabled() and original) then
            return original(sl, ...)
        end
    end
end

local function setupButtonHoverThink(button)
    local originalThink = button.Think
    button.Think = function(sl)
        if originalThink then
            originalThink(sl)
        end

        if sl:GetDisabled() then
            sl.HoverFade = 0
        end
    end
end

local function setButtonEnabled(sl, enabled)
    enabled = (enabled ~= false and enabled ~= nil)
    sl._originalSetEnabled(sl, enabled)
    sl._danlibButtonDisabled = not enabled
    -- Keep mouse input enabled so the disabled cursor remains visible.
    sl:SetMouseInputEnabled(true)

    if sl._danlibButtonDisabled then
        sl.HoverFade = 0
        sl.BackgroundColor = getDisabledColor(sl, 'background', sl._danlibBaseBackgroundColor)
    else
        sl.BackgroundColor = sl._danlibBaseBackgroundColor
    end

    sl:SetCursor(enabled and 'hand' or 'no')
    return sl
end

local function setButtonBackgroundColor(sl, color, radius)
    sl._danlibBaseBackgroundColor = color or sl._danlibInitialBackgroundColor
    sl.BackgroundColor = sl._danlibButtonDisabled and getDisabledColor(sl, 'background', sl._danlibBaseBackgroundColor) or sl._danlibBaseBackgroundColor
    if radius then
        sl.BackgroundRadius = radius
    end
    return sl
end

local function setButtonHoverColor(sl, color)
    sl.HoverColor = color
    return sl
end

local function setButtonText(sl, value)
    sl._label = value or ''
    return sl
end

local function setButtonTextColor(sl, color)
    sl._labelColor = color
    return sl
end

local function setButtonFont(sl, font)
    sl._labelFont = font
    return sl
end

local function setButtonIcon(sl, material, color, size)
    sl._iconMat = material
    sl._iconColor = color
    sl._iconSize = size or 18
    return sl
end

local function setButtonTooltipText(sl, text, color, icon, pos)
    sl:ApplyTooltip(text, color, icon, pos)
    return sl
end

--- Creates a button in the specified parent panel with customizable options.
-- @param parent Panel: The parent panel in which the button will be created.
-- @param options table: A table containing various customizable options for the button.
-- @param options.text string: The text displayed on the button (default: '').
-- @param options.textColor Color: The color of the button text (default: Theme text color).
-- @param options.font string: The font used for the button text (default: 'danlib_font_18').
-- @param options.background table: A table containing background color and rounding options.
-- @param options.hover table: A table for hover color and animation properties.
-- @param options.dock table: A table for docking options (position and indent).
-- @param options.dock_indent table: A table for docking with specific margins.
-- @param options.pos table: A table containing x and y position for the button.
-- @param options.size table: A table containing width and height for the button.
-- @param options.wide number: The width of the button.
-- @param options.tall number: The height of the button.
-- @param options.autoWidth boolean|number: Fit the width to the current text. true adds 12 pixels; a number is used as the total padding.
-- @param options.click function: The function to call when the button is clicked.
-- @param options.rclick function: The function to call when the button is right-clicked.
-- @param options.tooltip table: A table containing tooltip text, color, icon, and position.
-- @param options.enabled boolean: Whether the button starts enabled (default: true).
-- @param options.icon table: A table containing icon, color, and size.
-- @param options.paint function: A custom paint function for the button.
-- @param options.hoverClick table: A table for hover click effects (ripple effect).
-- @param options.think function: Custom Think function called every frame.
-- @param options.sound table: A table containing sound paths {hoverSound, clickSound}.
-- @return DButton: Returns the button instance for method chaining.
--
-- @note: The `think` function can be used to implement custom behavior that needs to be updated 
-- every frame (e.g., animations, state changes). To use it, provide a function in the options 
-- table under the `think` key. The function will receive the button instance as its first argument.
--
-- @example:
-- DBase.CreateUIButton(parent, {
--     text = { 'Click Me', 'danlib_font_18', nil, nil, Color(255, 255, 255) },
--     background = { Color(50, 50, 50), 6 },
--     hover = { Color(255, 255, 255, 30), 8, 6 },
--     sound = { 'buttons/button15.wav', 'buttons/button14.wav' },
--     click = function() print('Clicked!') end
-- })
function DBase.CreateUIButton(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = options or { }
    local button = DCustomUtils(parent, 'DButton')
    button:SetText('')
    button:ApplyClearPaint()

    -- Auto cursor management follows the same enabled-state behavior throughout the UI.
    button._originalSetEnabled = button.SetEnabled
    button.SetEnabled = setButtonEnabled
    button:SetCursor('hand')

    -- ApplyBackground stores color in sl.BackgroundColor and reads it every
    -- frame, so updating that field at runtime is all that is needed.
    if (options.background ~= nil) then
        local bg = normalizeButtonOption(options.background)
        local bgColor = bg[1] and (_IsColor(bg[1]) and bg[1] or DBase:Theme('button')) or _Color(0, 0, 0, 0)
        button:ApplyBackground(bgColor, bg[2] or 6, bg[3])
    else
        button:ApplyBackground(DBase:Theme('button'), 6, nil)
    end
    button._danlibInitialBackgroundColor = button.BackgroundColor
    button._danlibBaseBackgroundColor = button.BackgroundColor
    button._danlibButtonDisabled = false

    -- Setter: update background color at runtime without re-registering paint.
    button.SetBackgroundColor = setButtonBackgroundColor

    -- ApplyFadeHover stores color in sl.HoverColor and reads it every frame.
    if (options.hover ~= nil) then
        local hover = normalizeButtonOption(options.hover)
        local hoverColor = hover[1] and (_IsColor(hover[1]) and hover[1] or DBase:Theme('button_hovered')) or _Color(0, 0, 0, 0)
        if (hoverColor.a > 0) then
            button:ApplyFadeHover(hoverColor, hover[2], hover[3] or 6)
            setupButtonHoverThink(button)
        end
    else
        button:ApplyFadeHover(DBase:Theme('button_hovered'), nil, 6)
        setupButtonHoverThink(button)
    end

    -- Setter: update hover color at runtime.
    button.SetHoverColor = setButtonHoverColor

    -- All text properties are stored in panel fields (_label, _labelFont, …)
    -- and drawn every frame from those fields — so SetText / SetTextColor /
    -- SetFont all take effect immediately without stacking new paint handlers.
    if (options.text ~= nil) then
        local text = normalizeButtonOption(options.text)
        button._label = text[1] or ''
        button._labelFont = text[2] or 'danlib_font_18'
        button._labelXOff = text[3] or 0
        button._labelYOff = text[4] or 0
        button._labelColor = (_IsColor(text[5]) or _type(text[5]) == 'function') and text[5] or DBase:Theme('text')
        button._labelXA = text[6] or TEXT_ALIGN_CENTER
        button._labelYA = text[7] or TEXT_ALIGN_CENTER
    end

    button.SetText = setButtonText
    button.SetTextColor = setButtonTextColor
    button.SetFont = setButtonFont

    -- Keep the button width synchronized with its current text and font.
    -- This also works when SetText() or SetFont() is called later.
    local autoWidth = options.autoWidth
    if (autoWidth == nil) then
        autoWidth = options.fitText
    end

    if (autoWidth ~= nil and autoWidth ~= false) then
        button._autoWidthPadding = _type(autoWidth) == 'number' and _max(autoWidth, 0) or 12

        local function updateAutoWidth(sl)
            local label = resolveButtonValue(sl._label, sl)
            local font = resolveButtonValue(sl._labelFont, sl) or 'danlib_font_18'
            local padding = sl._autoWidthPadding or 0
            local labelText = label ~= nil and _tostring(label) or ''

            if (labelText ~= sl._autoWidthLastText or font ~= sl._autoWidthLastFont or padding ~= sl._autoWidthLastPadding) then
                local textWidth = 0
                if (labelText ~= '') then
                    textWidth = DUtils:TextSize(labelText, font).w
                end

                sl._autoWidthLastText = labelText
                sl._autoWidthLastFont = font
                sl._autoWidthLastPadding = padding
                sl._autoWidthLastWidth = textWidth + padding
            end

            local targetWidth = sl._autoWidthLastWidth or padding
            if (sl:GetWide() ~= targetWidth) then
                sl:SetWide(targetWidth)
            end
        end

        button.SetAutoWidth = function(sl, value)
            if (value == false or value == nil) then
                sl._autoWidthPadding = nil
                return sl
            end

            sl._autoWidthPadding = _type(value) == 'number' and _max(value, 0) or 12
            updateAutoWidth(sl)
            return sl
        end

        button:ApplyEvent('Think', updateAutoWidth)
    end

    -- Icon properties stored in panel fields so SetIcon() updates them at runtime.
    if (options.icon ~= nil) then
        local icon = normalizeButtonOption(options.icon)
        button._iconMat = icon[1] or ''
        button._iconColor = _IsColor(icon[2]) and icon[2] or nil
        button._iconSize = icon[3] or 18
    end

    button.SetIcon = setButtonIcon

    --  Docking / position / size
    if (options.dock ~= nil) then
        local dock = normalizeButtonOption(options.dock)
        if dock[1] then
            button:Pin(dock[1], dock[2] or 0)
        end
    end

    if (options.dock_indent ~= nil) then
        local di = normalizeButtonOption(options.dock_indent)
        button:PinMargin(di[1] or FILL, di[2] or 0, di[3] or 0, di[4] or 0, di[5] or 0)
    end

    if (options.pos ~= nil) then
        button:SetPos(_unpack(options.pos))
    end

    if (options.size ~= nil) then
        button:SetSize(_unpack(options.size))
    end

    if (options.wide ~= nil) then
        button:SetWide(options.wide)
    end

    if (options.tall ~= nil) then
        button:SetTall(options.tall)
    end

    -- Sound
    if (options.sound ~= nil) then
        local sound = normalizeButtonOption(options.sound)
        if (sound[1] or sound[2]) then
            button:ApplySound(sound[1], sound[2])
            if sound[1] then
                wrapButtonEventWithDisabledCheck(button, 'OnCursorEntered')
            end

            if sound[2] then
                wrapButtonEventWithDisabledCheck(button, 'OnMouseReleased')
            end
        end
    end

    -- Click handlers
    if (options.click ~= nil) then
        button:ApplyEvent('DoClick', options.click or function() end)
    end

    if (options.rclick ~= nil) then
        button:ApplyEvent('DoRightClick', options.rclick or function() end)
    end

    -- Tooltip
    if (options.tooltip ~= nil) then
        local tooltip = normalizeButtonOption(options.tooltip)
        local tooltipColor = tooltip[2] and _IsColor(tooltip[2]) and tooltip[2] or nil
        button:ApplyTooltip(tooltip[1], tooltipColor, tooltip[3], tooltip[4])
    end

    button.SetTooltipText = setButtonTooltipText

    -- Think
    if (options.think ~= nil) then
        button:ApplyEvent('Think', options.think)
    end

    -- Paint (custom override)
    if (options.paint ~= nil) then
        button:ApplyEvent(nil, function(sl, w, h)
            options.paint(sl, w, h)
        end)
    end

    -- Paint: icon + label (both read from panel fields every frame)
    button:ApplyEvent(nil, function(sl, w, h)
        local disabled = sl._danlibButtonDisabled
        if (sl._iconMat and sl._iconMat ~= '') then
            local iconSize = DBase:Scale(sl._iconSize  or 18)
            local iconColor = sl._iconColor or DBase:Theme('mat', 150)
            if disabled then
                iconColor = getDisabledColor(sl, 'icon', iconColor)
            end
            DUtils:DrawIconOrMaterial((w - iconSize) * 0.5, (h - iconSize) * 0.5, iconSize, sl._iconMat, iconColor)
        end

        local label = resolveButtonValue(sl._label, sl)
        if (label and label ~= '') then
            local labelFont = resolveButtonValue(sl._labelFont, sl) or 'danlib_font_18'
            local labelColor = resolveButtonValue(sl._labelColor, sl) or DBase:Theme('text')
            if disabled then
                labelColor = getDisabledColor(sl, 'label', labelColor)
            end
            _drawSimpleText(_tostring(label), labelFont, w * 0.5 + (sl._labelXOff or 0), h * 0.5 + (sl._labelYOff or 0), labelColor, sl._labelXA or TEXT_ALIGN_CENTER, sl._labelYA or TEXT_ALIGN_CENTER)
        end
    end)

    -- Hover click effects
    if (options.hoverClick ~= nil) then
        local hoverClick = normalizeButtonOption(options.hoverClick)
        local hoverClickColor = hoverClick[1] and (_IsColor(hoverClick[1]) and hoverClick[1] or nil) or _Color(0, 0, 0, 0)
        if (hoverClickColor and hoverClickColor.a > 0) then
            button:ApplyCircleEffect(hoverClickColor, hoverClick[2], hoverClick[3])
            wrapButtonEventWithDisabledCheck(button, 'OnMousePressed')
        end
    end

    if (options.enabled ~= nil) then
        button:SetEnabled(options.enabled)
    end

    return button
end
