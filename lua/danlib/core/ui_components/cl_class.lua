/***
 *   @addon         DanLib
 *   @component     UI Class
 *   @license       MIT License
 *   @version       1.0.7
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



DanLib.UI = DanLib.UI or { }
local UI = DanLib.UI

local math = math
local _isstring = isstring
local _isnumber = isnumber
local _IsValid = IsValid
local _ScreenScale = ScreenScale
local _type = type
local _Clamp = math.Clamp
local _ScrW = ScrW
local _ScrH = ScrH

--- Returns the width of the screen, capped at 3840 pixels.
-- @return number: The width of the screen.
function UI:ScrW()
    local w = _ScrW()
    if (w > 3840) then
        w = 3840
    end
    return w
end

--- Returns the height of the screen, capped at 2160 pixels.
-- @return number: The height of the screen.
function UI:ScrH()
    local h = _ScrH()
    if (h > 2160) then
        h = 2160
    end
    return h
end

--- Scales width and height values based on the screen size.
-- @param w: The width value to be scaled.
-- @param h: The height value to be scaled (optional, defaults to w).
-- @return number, number: The scaled width and height.
function UI:ClampScale(w, h)
    h = _isnumber(h) and h or w
    return _Clamp(1920, 0, _ScrW() / w), _Clamp(1080, 0, _ScrH() / h)
end

--- Clamps a width value between specified minimum and maximum values.
-- @param w: The width value to be clamped.
-- @param min: The minimum width value (optional, defaults to 0).
-- @param max: The maximum width value (optional, defaults to the scaled value of w).
-- @return number: The clamped width.
function UI:ClampScaleW(w, min, max)
    w = _isnumber(w) and w or _ScrW()
    return _Clamp(_ScreenScale(w), min or 0, max or _ScreenScale(w))
end

--- Clamps a height value between specified minimum and maximum values.
-- @param h: The height value to be clamped.
-- @param min: The minimum height value (optional, defaults to 0).
-- @param max: The maximum height value (optional, defaults to the scaled value of h).
-- @return number: The clamped height.
function UI:ClampScaleH(h, min, max)
    h = _isnumber(h) and h or _ScrH()
    return _Clamp(_ScreenScale(h), min or 0, max or _ScreenScale(h))
end

--- Returns a scaled value based on the screen width.
-- @param s: The base scale value.
-- @param m: The medium scale value (optional, defaults to s).
-- @param l: The large scale value (optional, defaults to s).
-- @return number: The scaled value based on screen width.
function UI:bscale(s, m, l)
    if (not m) then
    	m = s
    end

    if (not l) then
        l = s
    end

    if (_ScrW() <= 1280) then
        return _ScreenScale(s)
    elseif (_ScrW() >= 1281 and _ScrW() <= 1600) then
        return _ScreenScale(m)
    elseif (_ScrW() >= 1601) then
        return _ScreenScale(l)
    else
        return s
    end
end

--- Returns a simple scaled value based on the screen width.
-- @param s: The base scale value.
-- @param m: The medium scale value (optional, defaults to s).
-- @param l: The large scale value (optional, defaults to s).
-- @return number: The simple scaled value based on screen width.
function UI:SetScaleSimple(s, m, l)
    if (not m) then
        m = s
    end

    if (not l) then
        l = s
    end

    if (_ScrW() <= 1280) then
        return s
    elseif (_ScrW() >= 1281 and _ScrW() <= 1600) then
        return m
    elseif (_ScrW() >= 1601) then
        return l
    else
        return s
    end
end

--- Sets the scale for width and height based on the current screen resolution.
-- @param w: The desired width (optional, defaults to 300).
-- @param h: The desired height (optional, defaults to w).
-- @return number, number: The scaled width and height.
function UI:SetScale(w, h)
    w = _isnumber(w) and w or 300
    h = _isnumber(h) and h or w

    local sc_w, sc_h = self:SetScaleSimple(0.85, 0.85, 0.90), self:SetScaleSimple(0.85, 0.85, 0.90)
    local parent_w, parent_h = w, h
    local ui_w, ui_h = sc_w * parent_w, sc_h * parent_h

    return ui_w, ui_h
end

--- Checks if the given object is a valid panel.
-- @param parent Panel: The object to check for validity.
-- @return boolean: True if the object is a valid panel, false otherwise.
function UI:Valid(parent)
    if (not parent or _type(parent) ~= 'Panel') then
        return false
    end

    if (not _IsValid(parent)) then
        return false
    end

    return true
end

--- Legacy alias for UI:Valid().
-- @deprecated Use UI:Valid() instead. This method will be removed in a future version.
-- @param parent Panel: The object to check for validity.
-- @return boolean: True if the object is a valid panel, false otherwise.
function UI:valid(parent)
    return self:Valid(parent)
end