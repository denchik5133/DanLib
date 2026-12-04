/***
 *   @addon         DanLib
 *   @component     Message Formatting & Utilities
 *   @license       MIT License
 *   @version       1.9.0
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Advanced message formatting with optimized color tag parsing and player
 *                  utility functions. Supports multiple color formats, theme integration,
 *                  and efficient network transmission with minimal overhead.
 *
 *   @functions     
 *                  - Color tags: RGB, RGBA, theme names ({color:Blue}, {color:255,0,0})
 *                  - Flexible spacing in tags ({color: 255, 0, 0} supported)
 *                  - Color object caching (~3x faster, auto-cleanup at 50 items)
 *                  - Distance-based broadcasting
 *
 *   @usage         
 *                  DBase:SendMessage(pPlayer, TYPE_INFO, '{color:Gold}Reward:{/color:} +500$')
 *                  DBase:SendMessageDistance(pPlayer, TYPE_WARNING, 500, '{color:Red}Alert!')
 */



local DBase = DanLib.Func
local DNet = DanLib.Net
local DTable = DanLib.Table
local DPlayerUtil = DanLib.PlayerUtil

local _type = type
local _unpack = unpack
local _select = select
local _IsValid = IsValid
local _ipairs = ipairs
local _pairs = pairs
local _sub = string.sub
local _find = string.find
local _Trim = string.Trim
local _match = string.match
local _lower = string.lower
local _tonumber = tonumber
local _format = string.format

-- Color cache for performance optimization
local colorCache = { }
local cacheSize = 0
local maxCacheSize = 50

--- Cached color creation to avoid creating duplicate Color objects
-- @param r (number): Red component (0-255)
-- @param g (number): Green component (0-255)
-- @param b (number): Blue component (0-255)
-- @param a (number): Alpha component (0-255), optional
-- @return Color: Cached or newly created Color object
local function getCachedColor(r, g, b, a)
    local key = _format('%d,%d,%d,%d', r, g, b, a or 255)
    if (not colorCache[key]) then
        -- Limit cache size to prevent memory bloat
        if (cacheSize >= maxCacheSize) then
            colorCache = { }
            cacheSize = 0
        end
        
        colorCache[key] = Color(r, g, b, a or 255)
        cacheSize = cacheSize + 1
    end
    return colorCache[key]
end

local defaultMessageColor = getCachedColor(255, 255, 255, 255)
local themeNameCache = { }
local cachedThemeTable

-- Finds a theme colour without requiring the caller to match its exact casing.
local function getThemeColor(name, theme)
    local color = theme[name]
    if color then
        return color
    end

    if (theme ~= cachedThemeTable) then
        themeNameCache = { }
        cachedThemeTable = theme
    end

    local normalizedName = _lower(name)
    local cachedName = themeNameCache[normalizedName]
    if cachedName then
        return theme[cachedName]
    end

    for themeName, themeColor in _pairs(theme) do
        if (_type(themeName) == 'string' and _lower(themeName) == normalizedName) then
            themeNameCache[normalizedName] = themeName
            return themeColor
        end
    end
end

-- Parses a colour tag and returns its colour, or nil when it is not valid.
local function parseMessageColorTag(tag, theme)
    tag = _Trim(tag)
    local normalizedTag = _lower(tag)

    if (normalizedTag == '/color' or normalizedTag == '/color:') then
        return defaultMessageColor
    end

    local tagName, value = _match(tag, '^([%a_]+)%s*:%s*(.-)%s*$')
    if (not tagName or _lower(tagName) ~= 'color') then
        return nil
    end

    value = _Trim(value)
    if (value == '') then
        return nil
    end

    local themeColor = getThemeColor(value, theme)
    if (themeColor) then
        return themeColor
    end

    -- Only accept complete RGB/RGBA values; malformed tags remain visible as text.
    local red, green, blue, alpha = _match(value, '^%s*(%d+)%s*[%s,]%s*(%d+)%s*[%s,]%s*(%d+)%s*[%s,]%s*(%d+)%s*$')
    if (not red) then
        red, green, blue = _match(value, '^%s*(%d+)%s*[%s,]%s*(%d+)%s*[%s,]%s*(%d+)%s*$')
    end

    if (red) then
        return getCachedColor(_tonumber(red), _tonumber(green), _tonumber(blue), alpha and _tonumber(alpha) or nil)
    end
end

--- Formats message arguments with support for colour tags.
-- Supports formats:
-- {color:255,165,0,255} - RGBA without spaces
-- {color: 255, 165, 0, 255} - RGBA with spaces
-- {color:255,165,0} - RGB (alpha = 255)
-- {color: 255, 165, 0} - RGB with spaces
-- {color:blue} or {color:Blue} - Colour name from DanLib.Config.Theme
-- {/color} or {/color:} - Reset to default colour (both forms supported)
--
-- @param ...: Arbitrary number of message arguments (strings, Color objects, tables)
-- @return table: Formatted arguments with text and color objects
local function gormatMessageArgs(...)
    local formattedArgs = { }
    local themeCache = DanLib.Config.Theme or { }
    local argumentCount = _select('#', ...)

    for argumentIndex = 1, argumentCount do
        local message = _select(argumentIndex, ...)
        local messageType = _type(message)

        if (messageType == 'string') then
            local tagStart = _find(message, '{', 1, true)
            if (not tagStart) then
                if (message ~= '') then
                    formattedArgs[#formattedArgs + 1] = message
                end
            else
                local textStart = 1

                while (tagStart) do
                    local tagEnd = _find(message, '}', tagStart + 1, true)
                    if (not tagEnd) then
                        break
                    end

                    local color = parseMessageColorTag(_sub(message, tagStart + 1, tagEnd - 1), themeCache)
                    if (color) then
                        if (tagStart > textStart) then
                            formattedArgs[#formattedArgs + 1] = _sub(message, textStart, tagStart - 1)
                        end

                        formattedArgs[#formattedArgs + 1] = color
                        textStart = tagEnd + 1
                    end

                    tagStart = _find(message, '{', tagEnd + 1, true)
                end

                if (textStart <= #message) then
                    formattedArgs[#formattedArgs + 1] = _sub(message, textStart)
                end
            end
        elseif (messageType == 'userdata' and message.IsColor and message:IsColor()) then
            -- Color object passed directly
            formattedArgs[#formattedArgs + 1] = message
        elseif (messageType == 'table') then
            -- Table passed directly
            formattedArgs[#formattedArgs + 1] = message
        else
            DBase:PrintError('A string, colour or table is expected, received: ' .. messageType)
        end
    end

    return formattedArgs
end

--- Sends a message to a player or group of players.
-- @param pPlayer (Player|table): The player to whom the message is sent (or nil for all players)
-- @param msgType (number): Message type (DANLIB_TYPE_*)
-- @param ...: Additional arguments for the message (strings, colors, etc.)
function DBase:SendMessage(pPlayer, msgType, ...)
    local args = gormatMessageArgs(...) -- Format arguments with color tags

    -- Send message over network
    if SERVER then
        DNet:Open('DanLib:Message')
            :Int(msgType, 8)
            :Tbl(args)
            :Send(pPlayer)
    elseif CLIENT then
        DNet:Open('DanLib:Message')
            :Ent(pPlayer)
            :Int(msgType, 8)
            :Tbl(args)
            :Up()
    end
end

--- Sends a message to players within the specified distance.
-- @param pPlayer (Player): The player from whom the message originates
-- @param type (number): Message type
-- @param distance (number): Maximum distance to send the message (0 = all players)
-- @param ...: Additional arguments for the message
function DBase:SendMessageDistance(pPlayer, type, distance, ...) 
    if (not _IsValid(pPlayer)) then
        return
    end

    local args = { ... }

    if (distance == 0) then
        self:SendMessage(nil, type, _unpack(args))
    else
        -- Send to players within distance
        local playerPos = pPlayer:GetPos()
        for _, v in _ipairs(DPlayerUtil:GetAll()) do
            if (_IsValid(v) and v:GetPos():Distance(playerPos) <= distance) then
                self:SendMessage(v, type, _unpack(args))
            end
        end
    end
end
