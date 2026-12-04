/***
 *   @addon         DanLib
 *   @component     SV Hook
 *   @license       MIT License
 *   @version       2.0.1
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
local DNet = DanLib.Net
local DPlayerUtil = DanLib.PlayerUtil

local _pairs = pairs
local _tostring = tostring
local _sub = string.sub
local _lower = string.lower
local _match = string.match
local _trim = string.Trim
local _gmatch = string.gmatch

--- Hook for handling player initial spawn event.
-- This function sends only the public configuration to the player when they first spawn.
-- @param pPlayer: The player who has just spawned.
local function load_player_config(pPlayer)
    DBase:SendPublicConfig(pPlayer)
end
DHook:Add('PlayerInitialSpawn', 'DanLib.SendPlayerConfig', load_player_config)

--- Creates a popup notification for the specified player.
-- @param pPlayer: The player to whom the notification will be sent.
-- @param title: The title of the notification.
-- @param message: The message content of the notification.
-- @param msgType: The type of notification (e.g., 'WARNING', 'INFO').
-- @param time: Duration for which the notification will be displayed (in seconds).
function DBase:CreatePopupNotifi(pPlayer, title, message, msgType, time)
    DNet:Open('DanLib:ScreenNotification')
        :Str(title or '')
        :Str(message or '')
        :Str(msgType or 'ERROR')
        :Str(_tostring(time or 5))
        :Send(pPlayer)
end

--- Creates a side popup notification for the specified player.
-- @param pPlayer: The player to whom the notification will be sent.
-- @param bool: A boolean indicating whether the message is a table or a string.
-- @param message: The message content (can be a string or table).
-- @param msgType: The type of notification (default is 'ERROR').
-- @param time: Duration for which the notification will be displayed (default is 5 seconds).
function DBase:SidePopupNotifi(pPlayer, message, msgType, time)
    DNet:Open('DanLib:SidePopupNotification')
        :Str(message or '')
        :Str(msgType or 'ERROR')
        :Str(_tostring(time or 5))
        :Send(pPlayer)
end

--- Sends a message with a specific tag to a single player.
-- @param pPlayer: The player to whom the message will be sent.
-- @param tag: The tag to be displayed with the message.
-- @param ...: The message content to be sent to the player.
function DBase:SendGlobalMessage(tag, ...)
    for _, v in _pairs(DPlayerUtil:GetAll()) do
        self:SendMessage(v, DANLIB_TYPE_DEBUG, DBase:GetColor('DarkOrange'), '[', DBase:GetColor('White'), tag, DBase:GetColor('DarkOrange'), '] ', DBase:GetColor('White'), ...)
    end
end

--- Sends a message to a specific player.
-- @param pPlayer: The player to whom the message will be sent.
-- @param ....: The content of the message to be sent to the player.
function DBase:SendMessageTag(pPlayer, tag, ...)
    self:SendMessage(pPlayer, DANLIB_TYPE_DEBUG, DBase:GetColor('DarkOrange'), '[', DBase:GetColor('White'), tag, DBase:GetColor('DarkOrange'), '] ', DBase:GetColor('White'), ...)
end

--- Sends a debug message to a specific player.
-- @param pPlayer: The player to whom the debug message will be sent.
-- @param ...: The debug message content to be sent to the player.
function DBase:SendDebugMessage(pPlayer, ...)
    self:SendMessage(pPlayer, DANLIB_TYPE_DEBUG, DBase:GetColor('Red'), '[Debug] ', DBase:GetColor('White'), ...)
end

--- Sends a global notification to all players.
-- @param text: The text content of the notification to be sent to all players.
function DBase:SendGlobalNotifi(text)
    for _, v in _pairs(DPlayerUtil:GetAll()) do
        self:CreatePopupNotifi(v, 'SERVER', text, 'WARNING', 6)
    end
end

--- Sends a private message to a player with the title.
-- @param pPlayer: The player to whom the private message is sent.
-- @param title: The title of the message.
-- @param ...: Additional arguments for the message.
function DBase:SendPersonalMessage(pPlayer, title, ...)
    self:SendMessage(pPlayer, DANLIB_TYPE_DEBUG, DBase:Theme('decor'), '< ', DBase:GetColor('White'), title, DBase:Theme('decor'), ' >  ', DBase:GetColor('White'), ...)
end

--- Parses the command input from the player.
-- @param pPlayer: The player who sent the command.
-- @param text: The command text sent by the player.
-- @return: An empty string for a registered command (including denied attempts); otherwise nil.
local function HandlePlayerCommand(pPlayer, text)
    local originalText = text

    -- Define the command prefix
    local prefix = _sub(text, 1, 1)

    -- Check if the text starts with the prefix '/' or '!'
    if (prefix == '/' or prefix == '!') then
        local commandText = _trim(_sub(text, 2))
        local rawCommand, text2 = _match(commandText, '^(%S+)%s*(.*)$')
        if rawCommand then
            local commandName = _lower(rawCommand)
            local args = { }
            for argument in _gmatch(commandText, '%S+') do
                args[#args + 1] = argument
            end

            local command = DBase.CreateCommand(commandName, true)
            if command then
                -- The command object's CanRun check is shared with the UI and
                -- is enforced again here on the server before its callback.
                command:OnRun(pPlayer, text2 or '', args)
                return ''
            end
        end
    end

    -- If no prefix is found, run the generic command hook
    DHook:Run('DanLib:CommandRun.All', 'chat', pPlayer, originalText)
end 

--- Hook for processing player chat commands.
-- @param pPlayer: The player who sent the message.
-- @param text: The text sent by the player.
-- @return: The result of the command parsing.
DHook:Add('PlayerSay', 'DanLib:CommandsHook', function(pPlayer, text)
    return HandlePlayerCommand(pPlayer, text)  
end)
