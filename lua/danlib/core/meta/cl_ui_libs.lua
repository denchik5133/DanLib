/***
 *   @addon         DanLib
 *   @component     UI Library
 *   @license       MIT License
 *   @version       1.4.1
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Client-side UI utility library providing panel extensions and visual effects.
 *                  Includes fade animations, alpha transitions, shadow rendering, and panel utilities.
 *
 *   @features      - Panel fade in/out animations with callbacks
 *                  - Alpha transparency effects for hover states
 *                  - Shadow rendering with customizable distance and iterations
 *
 *   @performance   - Optimized draw calls with localized variables
 *
 *   @notes         All panel methods return self for method chaining.
 */



local DBase = DanLib.Func
local DUtils = DanLib.Utils
local DHook = DanLib.Hook
local DMetaPanel = DanLib.MetaPanel
local DCustomUtils = DanLib.CustomUtils.Create

DanLib.UI = DanLib.UI or { }
local DUI = DanLib.UI

local _ScrW = ScrW
local _ScrH = ScrH
local _max = math.max
local _min = math.min
local _floor = math.floor
local _isnumber = isnumber
local _isstring = isstring
local _Clamp = math.Clamp
local _ipairs = ipairs
local _pairs = pairs
local _Color = Color
local _CurTime = CurTime
local _SysTime = SysTime
local _Lerp = Lerp
local _Vector = Vector
local _LerpVector = LerpVector
local _RoundedBox = draw.RoundedBox
local _RoundedBoxEx = draw.RoundedBoxEx
local _ColorAlpha = ColorAlpha
local _isfunction = isfunction

local MAX_SHADOW_ITERATIONS = 32

--- Smoothly displays the panel by increasing its alpha channel.
-- @param time (number): Animation time in seconds.
-- @param cb (function): A callback function to be called when the animation is complete.
function DMetaPanel:ApplyFadeInPanel(time, cb)
    self:SetVisible(true)
    self:SetAlpha(0)
    self:ApplyLerpFade(time, 0, 255, cb)
    return self
end

--- Smoothly hides the panel by reducing its alpha channel.
-- @param time (number): Animation time in seconds.
-- @param cb (function): A callback function to be called when the animation is complete.
function DMetaPanel:ApplyFadeOutPanel(time, cb)
    self:ApplyLerpFade(time, self:GetAlpha(), 0, cb)
    return self
end

--- Smoothly changes the panel's alpha channel to the specified value.
-- @param finalAlpha (number): Final alpha channel value (0-255).
function DMetaPanel:ApplyFadeTo(finalAlpha)
    self:ApplyLerpFade(0.5, nil, finalAlpha)
    return self
end

--- Performs linear interpolation (Lerp) to change the alpha channel of the panel.
-- @param time (number): Animation time in seconds.
-- @param currAlpha (number): Current alpha channel (defaults to the current value).
-- @param finalAlpha (number): Final alpha channel (default is 0).
-- @param sl (function): The callback function to be called when the animation is complete.
function DMetaPanel:ApplyLerpFade(time, currAlpha, finalAlpha, sl)
    local startTime = _SysTime()
    local origAlpha = currAlpha or self:GetAlpha()
    local finalAlpha = finalAlpha or 0

    local anim = self:NewAnimation(time, 0, -1, function(_, pnl)
        if sl then
            sl()
        end

        if (origAlpha > finalAlpha) then
            pnl:SetVisible(false)
        end
    end)
    anim.Think = function(anim, pnl, fraction)
        local alpha = _Lerp(fraction, origAlpha, finalAlpha)
        pnl:SetAlpha(alpha)
    end
    return self
end

-- Sets the cursor as an arrow for the panel.
function DMetaPanel:ArrowCursor()
    self:SetCursor('arrow')
    return self
end

local function createShadowLayers(distance, iteration)
    local layers = { }
    local step = distance / iteration
    local shadowColor = _Color(0, 0, 0)

    for i = 0, iteration do
        local shrink = i * step
        layers[#layers + 1] = {
            inset = shrink * 0.5,
            shrink = shrink,
            color = _ColorAlpha(shadowColor, i * 5)
        }
    end

    return layers
end

--- Creates or updates the panel shadow, reusing its backing panel when possible.
-- @param distance (number): Shadow distance; explicit values retain the existing 2x scale (default is 15).
-- @param noClip (boolean): If true, disables clipping for the shadow panel (defaults to false).
-- @param iteration (number): Layer count (default is 5, clamped to 1-32).
-- @param cornerRadius (number): Optional corner radius; defaults to the panel's BackgroundRadius.
-- @return Panel: Returns self for method chaining.
function DMetaPanel:ApplyShadow(distance, noClip, iteration, cornerRadius)
    distance = _isnumber(distance) and _max(0, distance * 2) or 15
    iteration = _isnumber(iteration) and _floor(iteration) or 5
    iteration = _min(_max(iteration, 1), MAX_SHADOW_ITERATIONS)
    cornerRadius = _isnumber(cornerRadius) and _max(0, cornerRadius) or nil
    noClip = (noClip == true)

    local parent = self:GetParent()
    local state = self._danlibShadowState
    local zPosition = self:GetZPos() - 1

    if (state and DUI:Valid(state.panel) and state.parent == parent) then
        if (state.distance == distance and state.iteration == iteration and state.noClip == noClip and state.cornerRadius == cornerRadius) then
            if (state.zPosition ~= zPosition) then
                state.panel:SetZPos(zPosition)
                state.zPosition = zPosition
            end
            return self
        end

        state.distance = distance
        state.iteration = iteration
        state.noClip = noClip
        state.cornerRadius = cornerRadius
        state.layers = createShadowLayers(distance, iteration)
        state.panel:NoClipping(noClip)
        if (state.zPosition ~= zPosition) then
            state.panel:SetZPos(zPosition)
            state.zPosition = zPosition
        end

        return self
    end

    if (state and DUI:Valid(state.panel)) then
        state.panel:Remove()
    end

    state = {
        target = self,
        parent = parent,
        distance = distance,
        iteration = iteration,
        noClip = noClip,
        cornerRadius = cornerRadius,
        layers = createShadowLayers(distance, iteration),
        zPosition = zPosition
    }

    local panel = DCustomUtils(parent)
    state.panel = panel
    self._danlibShadowState = state

    panel:ApplyEvent('Think', function(sl)
        if (not DUI:Valid(state.target)) then
            sl:Remove()
            return
        end

        local x, y = state.target:GetPos()
        local width, height = state.target:GetWide(), state.target:GetTall()
        local shadowX = x - (state.distance * 0.5)
        local shadowY = y - (state.distance * 0.5)
        local shadowWidth = width + state.distance
        local shadowHeight = height + state.distance

        if (state.lastX ~= shadowX or state.lastY ~= shadowY) then
            sl:SetPos(shadowX, shadowY)
            state.lastX, state.lastY = shadowX, shadowY
        end

        if (state.lastWidth ~= shadowWidth or state.lastHeight ~= shadowHeight) then
            sl:SetSize(shadowWidth, shadowHeight)
            state.lastWidth, state.lastHeight = shadowWidth, shadowHeight
        end

        local currentZPosition = state.target:GetZPos() - 1
        if (state.zPosition ~= currentZPosition) then
            sl:SetZPos(currentZPosition)
            state.zPosition = currentZPosition
        end
    end)

    panel:ApplyEvent(nil, function(_, w, h)
        if (w <= 0 or h <= 0) then
            return
        end

        local target = state.target
        local backgroundRounding = target.BackgroundRounding
        local backgroundRadius = state.cornerRadius
        if (backgroundRadius == nil) then
            backgroundRadius = target.BackgroundRadius
        end
        backgroundRadius = _isnumber(backgroundRadius) and _max(0, backgroundRadius) or 0

        local layers = state.layers
        for i = 1, #layers do
            local layer = layers[i]
            local layerWidth = w - layer.shrink
            local layerHeight = h - layer.shrink
            if (layerWidth > 0 and layerHeight > 0) then
                local layerRadius = 0
                if (backgroundRadius > 0) then
                    layerRadius = _Clamp(backgroundRadius + (state.distance - layer.shrink) * 0.5, 0, _min(layerWidth, layerHeight) * 0.5)
                end

                if (layerRadius > 0 and backgroundRounding) then
                    _RoundedBoxEx(layerRadius, layer.inset, layer.inset, layerWidth, layerHeight, layer.color, backgroundRounding[1], backgroundRounding[2], backgroundRounding[3], backgroundRounding[4])
                else
                    _RoundedBox(layerRadius, layer.inset, layer.inset, layerWidth, layerHeight, layer.color)
                end
            end
        end
    end)

    panel:NoClipping(noClip)
    panel:SetZPos(zPosition)
    return self
end

--- Creates an alpha transparency effect for a hover and time sensitive panel.
-- @param hoverDuration (number): The time for which the panel will be completely opaque on hover.
-- @param hoverAlpha (number): The alpha value (transparency) of the panel when hovering (default 255).
-- @param decreaseDuration (number): The time for which the panel will decrease its transparency to the specified value.
-- @param decreaseAlpha (number): The alpha value of the panel after reduction (default is 0).
-- @param extraEnabled (boolean): Enables extra alpha transparency behaviour (default false).
-- @param extraAlpha (number): Alpha value for the extra state (default 255).
-- @param extraDuration (number): Time for which the extra state will be in effect (default 0.2).
function DMetaPanel:ApplyAlpha(hoverDuration, hoverAlpha, decreaseDuration, decreaseAlpha, extraEnabled, extraAlpha, extraDuration)
    hoverAlpha = hoverAlpha or 255
    decreaseAlpha = decreaseAlpha or 0
    extraAlpha = extraAlpha or 255
    hoverDuration = hoverDuration or (hoverAlpha / 255) * 0.2
    decreaseDuration = decreaseDuration or 0.2
    extraDuration = extraDuration or (extraAlpha / 255) * 0.2

    -- Read the clock once per paint call; ApplyAlpha is commonly called from Paint.
    local now = _CurTime()
    self.alpha = self.alpha or 0
    local alpha = self.alpha

    if extraEnabled then
        local endTime = self.extraEndTime
        if (not endTime) then
            self.hoverEndTime = nil
            self.decreaseEndTime = nil
            endTime = now + extraDuration
            self.extraEndTime = endTime
        end

        if (extraDuration <= 0 or now >= endTime) then
            self.alpha = extraAlpha
            return
        end

        local fraction = (extraDuration - (endTime - now)) / extraDuration
        self.alpha = _Clamp(fraction, 0, 1) * extraAlpha
        return
    end

    if self:IsHovered() then
        local endTime = self.hoverEndTime
        if (not endTime) then
            self.extraEndTime = nil
            self.decreaseEndTime = nil
            endTime = now + hoverDuration
            self.hoverEndTime = endTime
        end

        if (hoverDuration <= 0 or now >= endTime) then
            self.alpha = hoverAlpha
            return
        end

        local fraction = (hoverDuration - (endTime - now)) / hoverDuration
        self.alpha = _Clamp(fraction, 0, 1) * hoverAlpha
        return
    end

    local endTime = self.decreaseEndTime
    if (not endTime) then
        self.hoverEndTime = nil
        self.extraEndTime = nil
        endTime = now + decreaseDuration
        self.decreaseEndTime = endTime
    end

    if (decreaseDuration <= 0 or now >= endTime) then
        self.alpha = decreaseAlpha
        return
    end

    local fraction = (decreaseDuration - (endTime - now)) / decreaseDuration
    self.alpha = _Lerp(_Clamp(fraction, 0, 1), alpha, decreaseAlpha)
end


-- Initialising the screen size
if (not DanLib.ScrW or not DanLib.ScrH) then
    DanLib.ScrW = _ScrW()
    DanLib.ScrH = _ScrH()
end

DHook:Add('OnScreenSizeChanged', 'DanLib:OnScreenSizeChanged', function()
    DanLib.ScrW = _ScrW()
    DanLib.ScrH = _ScrH()
end)


--- Calculates the position (x, y) for a specified parent panel based on the desired position string or integer.
-- @param parent The parent panel for which the position is calculated.
-- @param pos: The desired position (string or number, e.g., 'TOP', 'CENTER', etc.).
-- @param pad: The padding value (optional, defaults to 0).
-- @return number, number:The calculated x and y coordinates.
function DMetaPanel:GetPosition(pos, pad)
    -- check > valid parent
    if (not self:IsValid()) then
        return 0, 0
    end

    -- validate > vars
    pos = _isnumber(pos) and pos or _isstring(pos) and pos or 5
    pad = _isnumber(pad) and pad or 0

    -- define > vars
    local parent_w, parent_h = self:GetSize()
    local x, y  = 0, 0

    if (pos == 'TOP' or pos == 8) then -- top
        x, y = _ScrW() / 2 - parent_w / 2, pad
    elseif (pos == 'TOP_RIGHT' or pos == 9) then -- top-right
        x, y = _ScrW() - parent_w - 20, pad
    elseif (pos == 'RIGHT' or pos == 6) then -- right
        x, y = _ScrW() - parent_w - pad, ((_ScrH() / 2) - (parent_h / 2))
    elseif (pos == 'BOTTOM_RIGHT' or pos == 3) then -- bottom-right
        x, y = _ScrW() - parent_w - pad, _ScrH() - parent_h - pad
    elseif (pos == 'BOTTOM' or pos == 2) then -- bottom
        x, y = _ScrW() / 2 - parent_w / 2, _ScrH() - parent_h - pad
    elseif(pos == 'BOTTOM_LEFT' or pos == 1) then -- bottom-left
        x, y = pad, _ScrH() - parent_h - pad
    elseif (pos == 'LEFT' or pos == 4) then -- left
        x, y = pad, ((_ScrH() / 2) - (parent_h / 2))
    elseif (pos == 'TOP_LEF' or pos == 7) then -- top-left
        x, y = pad, pad
    elseif (pos == 'CENTER' or pos == 5) then -- center
        x, y  = ((_ScrW() / 2) - (parent_w / 2)), ((_ScrH() / 2) - (parent_h / 2))
    end

    return x, y
end

--- Makes the parent panel appear on the screen with a fading effect.
-- @param pos: The desired position for the panel (string or number, optional, defaults to 'CENTER').
-- @param time: The duration of the fade effect (optional, defaults to 0.3 seconds).
-- @param func: The callback function to be executed after the fade effect completes (optional).
-- @return nil
function DMetaPanel:ApplyAppear(pos, time, func)
    if (not self:IsValid()) then
        return
    end

    local pad = 20
    pos = (_isnumber(pos) and pos or _isstring(pos) and pos) or 5
    time = (_isnumber(time) and time) or 0.3

    -- default size
    local x, y = self:GetPosition(pos, pad)
    self:SetAlpha(0)
    self:SetPos(x, y)
    self:AlphaTo(255, time or 0, 0, function()
        if _isfunction(func) then
            func()
        else
            return
        end
    end)
end





/***
 *   The following functions and methods are included:
 *   - Ease: Applies an easing function to transition values smoothly over time.
 *   - ApplyLerpColor: Linearly interpolates between two colors over a specified duration.
 *   - ApplyLerpVector: Linearly interpolates between two vectors over a specified duration.
 *   - ApplyLerpAngle: Linearly interpolates between two angles over a specified duration.
 *   - ApplyEndAnimations: Ends all currently running animations and triggers their end callbacks.
 *   - ApplyLerp: Linearly interpolates between two numerical values over a specified duration.
 *   - ApplyLerpMove: Moves a panel to a specified position (x, y) over a specified duration.
 *   - ApplyLerpMoveY: Moves a panel vertically to a specified y-coordinate over a specified duration.
 *   - ApplyLerpMoveX: Moves a panel horizontally to a specified x-coordinate over a specified duration.
 *   - ApplyLerpHeight: Changes the height of a panel over a specified duration.
 *   - ApplyLerpWidth: Changes the width of a panel over a specified duration.
 *   - ApplyLerpSize: Changes the size of a panel to specified width and height over a specified duration.
 *
 *   This file is designed to facilitate smooth animations for UI elements, allowing for
 *   visually appealing transitions and movements within the game interface.
 *
 *   Usage example:
 *   - To animate a panel's color:
 *     panel:ApplyLerpColor('backgroundColor', Color(255, 0, 0), 0.5, function(pnl)
 *         print(pnl:GetName() .. ' color animation completed.')
 *     end)
 *
 *   - To animate a panel's position:
 *     panel:ApplyLerpMove(100, 200, 0.5)
 *
 *   @notes: Ensure that animations are properly managed to avoid conflicting transitions.
 *   Each animation can have an optional callback function that executes upon completion.
 */


local TransitionTime = 0.15

--- Eases a value over time using a cubic polynomial.
-- @param t (number): The current time.
-- @param b (number): The beginning value.
-- @param c (number): The change in value.
-- @param d (number): The duration.
-- @return (number): The eased value.
function DUI:Ease(t, b, c, d)
    t = t / d
    local ts = t * t
    local tc = ts * t
    return b + c * (-2 * tc + 3 * ts)
end

--- Linearly interpolates the color property of a panel over a duration.
-- @param var (string): The color property to animate.
-- @param to (Color): The target color.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpColor(var, to, duration, callback)
    duration = duration or TransitionTime
    local color = self[var]
    local anim = self:NewAnimation(duration)
    anim.Color = to
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartColor) then
            anim.StartColor = color
        end
        self[var] = DUtils:LerpColor(newFract, anim.StartColor, anim.Color)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Linearly interpolates the vector property of a panel over a duration.
-- @param var (string): The vector property to animate.
-- @param to (Vector): The target vector.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpVector(var, to, duration, callback)
    duration = duration or TransitionTime
    local vector = self[var]
    local anim = self:NewAnimation(duration)
    anim.Vector = to
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartVector) then
            anim.StartVector = vector
        end
        self[var] = DUI:LerpVector(newFract, anim.StartVector, anim.Vector)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Linearly interpolates the angle property of a panel over a duration.
-- @param var (string): The angle property to animate.
-- @param to (Angle): The target angle.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpAngle(var, to, duration, callback)
    duration = duration or TransitionTime
    local angle = self[var]
    local anim = self:NewAnimation(duration)
    anim.Angle = to
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartAngle) then
            anim.StartAngle = angle
        end
        self[var] = DUI:LerpAngle(newFract, anim.StartAngle, anim.Angle)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

-- Ends all currently running animations for the panel.
function DMetaPanel:ApplyEndAnimations()
    for i, v in _pairs(self.m_AnimList or { }) do
        if v.OnEnd then
            v:OnEnd(self)
        end
        self.m_AnimList[i] = nil
    end
end

--- Linearly interpolates a numerical property of a panel over a duration.
-- @param var (string): The property to animate.
-- @param to (number): The target value.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerp(var, to, duration, callback)
    duration = duration or TransitionTime
    local varStart = self[var]
    local anim = self:NewAnimation(duration)
    anim.Goal = to
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.Start) then
            anim.Start = varStart
        end
        self[var] = _Lerp(newFract, anim.Start, anim.Goal)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Moves a panel to a specified position over a duration.
-- @param x (number): The target x-coordinate.
-- @param y (number): The target y-coordinate.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpMove(x, y, duration, callback)
    duration = duration or TransitionTime
    local anim = self:NewAnimation(duration)
    anim.Pos = _Vector(x, y)
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartPos) then
            anim.StartPos = _Vector(pnl.x, pnl.y, 0)
        end
        local new = _LerpVector(newFract, anim.StartPos, anim.Pos)
        self:SetPos(new.x, new.y)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Moves a panel vertically to a specified y-coordinate over a duration.
-- @param y (number): The target y-coordinate.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpMoveY(y, duration, callback)
    duration = duration or TransitionTime
    local anim = self:NewAnimation(duration)
    anim.Pos = y
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartPos) then
            anim.StartPos = pnl.y
        end
        local new = _Lerp(newFract, anim.StartPos, anim.Pos)
        self:SetPos(pnl.x, new)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Moves a panel horizontally to a specified x-coordinate over a duration.
-- @param x (number): The target x-coordinate.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpMoveX(x, duration, callback)
    duration = duration or TransitionTime
    local anim = self:NewAnimation(duration)
    anim.Pos = x
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartPos) then
            anim.StartPos = pnl.x
        end
        local new = _Lerp(newFract, anim.StartPos, anim.Pos)
        self:SetPos(new, pnl.y)
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Changes the height of the panel over a duration.
-- @param height (number): The target height.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
-- @param easeFunc (function): Optional custom easing function.
function DMetaPanel:ApplyLerpHeight(height, duration, callback, easeFunc)
    duration = duration or TransitionTime
    easeFunc = easeFunc or function(a, b, c, d)
        return DUI:Ease(a, b, c, d)
    end

    local anim = self:NewAnimation(duration)
    anim.Height = height
    anim.Think = function(anim, pnl, fract)
        local newFract = easeFunc(fract, 0, 1, 1)
        if (not anim.StartHeight) then
            anim.StartHeight = pnl:GetTall()
        end
        self:SetTall(_Lerp(newFract, anim.StartHeight, anim.Height))
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Changes the width of the panel over a duration.
-- @param width (number): The target width.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
-- @param easeFunc (function): Optional custom easing function.
function DMetaPanel:ApplyLerpWidth(width, duration, callback, easeFunc)
    duration = duration or TransitionTime
    easeFunc = easeFunc or function(a, b, c, d)
        return DUI:Ease(a, b, c, d)
    end

    local anim = self:NewAnimation(duration)
    anim.Width = width
    anim.Think = function(anim, pnl, fract)
        local newFract = easeFunc(fract, 0, 1, 1)
        if (not anim.StartWidth) then
            anim.StartWidth = pnl:GetWide()
        end
        self:SetWide(_Lerp(newFract, anim.StartWidth, anim.Width))
    end
    anim.OnEnd = function()
        if callback then
            callback(self)
        end
    end
end

--- Changes the size of the panel to specified width and height over a duration.
-- @param w (number): The target width.
-- @param h (number): The target height.
-- @param duration (number): The duration of the animation.
-- @param callback (function): Optional callback function called when the animation ends.
function DMetaPanel:ApplyLerpSize(w, h, duration, callback)
    duration = duration or TransitionTime
    local anim = self:NewAnimation(duration)
    anim.Size = _Vector(w, h)
    anim.Think = function(anim, pnl, fract)
        local newFract = DUI:Ease(fract, 0, 1, 1)
        if (not anim.StartSize) then
            anim.StartSize = _Vector(pnl:GetWide(), pnl:GetWide(), 0)
        end
        local new = _LerpVector(newFract, anim.StartSize, anim.Size)
        self:SetSize(new.x, new.y)
    end
    anim.OnEnd = function()
        if callback then
            callback()
        end
    end
end
