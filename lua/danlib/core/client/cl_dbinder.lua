/***
 *   @addon         DanLib
 *   @component     UI Binder
 *   @license       MIT License
 *   @version       2.0.0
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
local DCustomUtils = DanLib.CustomUtils.Create

local _PanelMeta = DanLib.MetaPanel
local _Color = Color
local _type = type
local _IsValid = IsValid
local _floor = math.floor
local _upper = string.upper
local _SimpleText = draw.SimpleText

local DISABLED_PANEL_ALPHA = 105
local DISABLED_TEXT_ALPHA = 55
local ACTIVE_ALPHA = 155

local PANEL, Constructor = DanLib.UiPanel()

PANEL:Accessor('SelectedNumber', Constructor.Number, {
    default = 0,
    validate = function(_, value)
        return isnumber(value)
    end
})

local function IsBinderEnabled(binder)
    return binder._danlibEnabled ~= false and binder:IsEnabled()
end

local function BlendOutlineColors(background, foreground)
    local backgroundAlpha = background.a / 255
    local foregroundAlpha = foreground.a / 255
    local outputAlpha = foregroundAlpha + backgroundAlpha * (1 - foregroundAlpha)
    if (outputAlpha <= 0) then
        return _Color(0, 0, 0, 0)
    end

    local backgroundWeight = backgroundAlpha * (1 - foregroundAlpha) / outputAlpha
    local foregroundWeight = foregroundAlpha / outputAlpha
    return _Color(_floor(background.r * backgroundWeight + foreground.r * foregroundWeight + 0.5), _floor(background.g * backgroundWeight + foreground.g * foregroundWeight + 0.5), _floor(background.b * backgroundWeight + foreground.b * foregroundWeight + 0.5), _floor(outputAlpha * 255 + 0.5))
end

local function GetCachedOutlineColor(panel, background, foreground)
    local cache = panel._outlineColorCache
    if (not cache) then
        cache = { }
        panel._outlineColorCache = cache
    end

    local key = foreground.a
    local entry = cache[key]
    if (entry and entry.backgroundR == background.r and entry.backgroundG == background.g and entry.backgroundB == background.b and entry.backgroundA == background.a and entry.foregroundR == foreground.r and entry.foregroundG == foreground.g and entry.foregroundB == foreground.b) then
        return entry.color
    end

    local color = BlendOutlineColors(background, foreground)
    cache[key] = {
        backgroundR = background.r,
        backgroundG = background.g,
        backgroundB = background.b,
        backgroundA = background.a,
        foregroundR = foreground.r,
        foregroundG = foreground.g,
        foregroundB = foreground.b,
        color = color
    }

    return color
end

local function GetPaintThemeColor(panel, cacheKey, themeKey, alpha)
    local themeColor = DBase:Theme(themeKey)
    local cache = panel._paintThemeColors
    if (not cache) then
        cache = { }
        panel._paintThemeColors = cache
    end

    local color = cache[cacheKey]
    if (not color) then
        color = _Color(themeColor.r, themeColor.g, themeColor.b, alpha or themeColor.a)
        cache[cacheKey] = color
    else
        color.r = themeColor.r
        color.g = themeColor.g
        color.b = themeColor.b
        color.a = alpha or themeColor.a
    end

    return color
end

function PANEL:Init()
    self._danlibEnabled = true
    self:SetSelectedNumber(0)
    self:SetSize(60, 30)
    self:SetText('')
    self.isSelected = false
    self.Trapping = false
    self:SetEnabled(true)
end

function PANEL:UpdateText()
    local str = input.GetKeyName(self:GetSelectedNumber())
    if (not str) then
        str = 'NONE'
    end

    str = language.GetPhrase(str)
    self.strText = str
    self.displayText = _upper(str)
end

function PANEL:DoClick()
    if (not IsBinderEnabled(self)) then
        return
    end

    self.strText = DBase:L('#key.bind')
    self.displayText = _upper(self.strText)
    input.StartKeyTrapping()
    self.Trapping = true
    self._discardCapture = nil
    self.isSelected = true
end

function PANEL:DoRightClick()
    if (not IsBinderEnabled(self)) then
        return
    end

    self:SetValue(0)
    self.isSelected = false
end

function PANEL:OnSelectedNumberChange(iNum)
    self.m_iSelectedNumber = iNum
    self:UpdateText()
    self:OnChange(iNum)
end

function PANEL:Think()
    if (self.Trapping && input.IsKeyTrapping()) then
        local code = input.CheckKeyTrapping()
        if code then
            if (IsBinderEnabled(self) and not self._discardCapture) then
                if (code == KEY_ESCAPE) then
                    self:SetValue(self:GetSelectedNumber())
                else
                    self:SetValue(code)
                end
            end

            self.Trapping = false
            self._discardCapture = nil
            self.isSelected = false
        end
    end
end

function PANEL:SetValue(iNumValue)
    self:SetSelectedNumber(iNumValue)
end

function PANEL:GetValue()
    return self:GetSelectedNumber()
end

--- Enables or disables the binder and updates its cursor and appearance.
-- @param enabled (boolean): Whether the binder can be interacted with.
-- @return (Panel): Returns self for method chaining.
function PANEL:SetEnabled(enabled)
    enabled = (enabled == true)
    self._danlibEnabled = enabled
    _PanelMeta.SetEnabled(self, enabled)

    -- Keep the disabled binder mouse-aware so it can show the prohibited cursor.
    self:SetMouseInputEnabled(true)
    self:SetCursor(enabled and 'hand' or 'no')

    if (not enabled) then
        self._discardCapture = self.Trapping or self._discardCapture
        self.isSelected = false
    end

    return self
end

function PANEL:OnChange(iNum)

end

function PANEL:Help()
	self:ApplyTooltip(DBase:L('#key.bind.help'), nil, nil, TOP)
end

-- Turning off shadows
function PANEL:DisableShadows(distance, noClip, iteration)
    -- self:ApplyShadow(distance or 10, noClip or false, iteration or 5)
    return self
end

function PANEL:Paint(w, h)
    local enabled = IsBinderEnabled(self)
    if enabled then
        self:ApplyAlpha(0.1, ACTIVE_ALPHA, false, false, self.isSelected, ACTIVE_ALPHA)
    else
        -- A disabled control stays dim and does not brighten on hover.
        self.alpha = 0
        self.hoverEndTime = nil
        self.decreaseEndTime = nil
        self.extraEndTime = nil
    end

    local disabledAlpha = not enabled and DISABLED_PANEL_ALPHA or nil
    local backgroundColor = GetPaintThemeColor(self, 'background', 'decor_elements', disabledAlpha)
    local frameColor = GetPaintThemeColor(self, 'frame', 'frame', disabledAlpha)
    local accentAlpha = enabled and _floor(self.alpha) or 0
    local accentColor = GetPaintThemeColor(self, 'accent', 'decor', accentAlpha)
    local outlineColor = GetCachedOutlineColor(self, frameColor, accentColor)
    local textAlpha = enabled and 100 + self.alpha or DISABLED_TEXT_ALPHA
    local textColor = GetPaintThemeColor(self, 'text', 'text', textAlpha)

    DUtils:DrawRoundedBox(0, 0, w, h, backgroundColor)
    self:DrawOutlinedRoundedRect(0, 0, w, h, 6, 1, outlineColor)
    _SimpleText(self.displayText, 'danlib_font_18', w / 2, h / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

PANEL:SetBase('DButton')
PANEL:Register('DanLib.UI.Binder')


--- Creates a key binder with optional configuration.
-- @param parent (Panel): The parent panel.
-- @param options (table|nil): Optional settings for the key, layout and callbacks.
-- @param options.value (number): Initial GMod key code (0 clears the binding).
-- @param options.disabled (boolean): Whether the binder is disabled.
-- @param options.dock (number|table): Dock position, or { position, margin }.
-- @param options.dock_indent (table): Dock margins { position, left, top, right, bottom }.
-- @param options.pos (table): Position { x, y }.
-- @param options.size (table): Size { width, height }.
-- @param options.wide (number): Width.
-- @param options.tall (number): Height.
-- @param options.change (function): Called as function(self, keyCode) when the key changes.
-- @param options.tooltip (string|table): Tooltip text, or { text, color, icon, position }.
-- @param options.sound (table): Sounds { hoverSound, clickSound }.
-- @param options.shadow (table): Shadow settings { distance, noClip, iteration }.
-- @return (Panel): The created binder.
--
-- @example:
-- DBase.CreateUIBinder(parent, {
--     value = KEY_E,
--     dock = { TOP, 4 },
--     change = function(self, keyCode) print('Bound:', keyCode) end
-- })
function DBase.CreateUIBinder(parent, options)
    parent = _IsValid(parent) and parent or nil
    options = (_type(options) == 'table') and options or { }

    local binder = DCustomUtils(parent, 'DanLib.UI.Binder')

    -- Apply the initial value before attaching the callback so construction
    -- does not report the initial value as a user change.
    if (options.value ~= nil) then
        binder:SetValue(options.value)
    end

    if (options.disabled ~= nil) then
        binder:SetEnabled(not options.disabled)
    end

    if (_type(options.dock) == 'table') then
        local dock = options.dock
        if dock[1] then
            binder:Pin(dock[1], dock[2] or 0)
        end
    elseif (options.dock ~= nil) then
        binder:Pin(options.dock)
    end

    if (_type(options.dock_indent) == 'table') then
        local dockIndent = options.dock_indent
        binder:PinMargin(dockIndent[1] or FILL, dockIndent[2] or 0, dockIndent[3] or 0, dockIndent[4] or 0, dockIndent[5] or 0)
    end

    if (options.pos ~= nil) then
        binder:SetPos(unpack(options.pos))
    end

    if (options.size ~= nil) then
        binder:SetSize(unpack(options.size))
    end

    if (options.wide ~= nil) then
        binder:SetWide(options.wide)
    end

    if (options.tall ~= nil) then
        binder:SetTall(options.tall)
    end

    if (_type(options.change) == 'function') then
        binder:ApplyEvent('OnChange', options.change)
    end

    if (_type(options.tooltip) == 'table') then
        local tooltip = options.tooltip
        if (tooltip[1] ~= nil) then
            binder:ApplyTooltip(tooltip[1], tooltip[2], tooltip[3], tooltip[4])
        end
    elseif (options.tooltip ~= nil) then
        binder:ApplyTooltip(options.tooltip)
    end

    if (_type(options.sound) == 'table') then
        local sound = options.sound
        if (sound[1] or sound[2]) then
            binder:ApplySound(sound[1], sound[2])
        end
    end

    if (_type(options.shadow) == 'table') then
        local shadow = options.shadow
        binder:DisableShadows(shadow[1] or 10, shadow[2] or false, shadow[3] or 5)
    end

    return binder
end
