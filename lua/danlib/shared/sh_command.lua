/***
 *   @addon         DanLib
 *   @component     Module Command
 *   @license       MIT License
 *   @version       1.1.0
 *   @release_date  10/04/2023
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   This file is designed to facilitate command management tasks, allowing for easy
 *                  definition and execution of commands within the game environment.
 *
 *   @functions
 *                  - CreateCommand: Creates a new command object with a specified name.
 *                  - Register: Registers the current command in the global commands table.
 *                  - SetCommand: Sets the name of the command.
 *                  - SetDescription: Sets the description of the command.
 *                  - SetAccess: Sets the access level required to execute the command.
 *                  - SetPermission: Requires a registered DanLib permission.
 *                  - CanRun: Checks whether a player may execute the command.
 *                  - SetOnRunFunction: Sets the function that will be called when the command is executed.
 *                  - Run: Executes the command with the provided player and command text.
 *                  - OnRun: Calls the Run function and triggers a hook when the command is executed.
 *                  - LoadCommands: Loads all command files from the specified directory.
 *
 *   @example
 *                  -- To create a new command
 *                  local myCommand = DanLib.Func.CreateCommand('my_custom_command')
 *                  myCommand:SetDescription('This command does something special.')
 *                  myCommand:SetAccess({ 'admin', 'rank_owner' }) -- Any matching usergroup, rank, or Steam ID
 *                  myCommand:SetOnRunFunction(function(player, ...)
 *                      print(player:GetName() .. ' executed the command with arguments: ', ...)
 *                  end)
 *                  myCommand:Register()
 *
 *                  -- Alternatively, require a registered DanLib permission:
 *                  myCommand:SetPermission('EditSettings')
 *
 *   @notes         Ensure that command names are unique to avoid conflicts. All command files should be
 *                  placed in the specified commands directory for proper loading.
 */



DanLib.Temp.Command = DanLib.Temp.Command or { }
DanLib.Temp.CommandDefinitions = DanLib.Temp.CommandDefinitions or { }

local DBase = DanLib.Func
local _type = type
local _pairs = pairs
local _lower = string.lower
local _match = string.match
local _sub = string.sub
local _trim = string.Trim
local _tostring = tostring
local _IsValid = IsValid

local function NormalizeCommandName(command)
    if (_type(command) ~= 'string') then
        return nil
    end

    command = _lower(_trim(command))
    local prefix = _sub(command, 1, 1)
    if (prefix == '/' or prefix == '!') then
        command = _sub(command, 2)
    end

    if (#command < 1 or #command > 64 or _match(command, '%s')) then
        return nil
    end

    return command
end

local function GetPlayerAccessValues(pPlayer)
    local values = { }
    local function add(value)
        if (value ~= nil and value ~= '') then
            values[_lower(_tostring(value))] = true
        end
    end

    if pPlayer.SteamID then
        add(pPlayer:SteamID())
    end

    if pPlayer.SteamID64 then
        add(pPlayer:SteamID64())
    end

    if pPlayer.GetUserGroup then
        add(pPlayer:GetUserGroup())
    end

    if pPlayer.get_danlib_rank_cached then
        add(pPlayer:get_danlib_rank_cached())
    elseif pPlayer.get_danlib_rank then
        add(pPlayer:get_danlib_rank())
    end

    return values
end

local function MatchesAccessToken(token, playerValues)
    if (token == nil) then
        return false
    end

    return playerValues[_lower(_tostring(token))] == true
end

local CommandMeta = {
    --- Function to execute the command
    -- @param pPlayer: Player who executes the command
    -- @param sText: Command text
    Run = function() end,

    --- Checks the command access rules for a player.
    -- SetPermission and SetAccess are both enforced when both are configured.
    CanRun = function(self, pPlayer)
        if (not _IsValid(pPlayer) or not pPlayer.IsPlayer or not pPlayer:IsPlayer()) then
            return false
        end

        if (self.permission ~= nil) then
            if (_type(self.permission) ~= 'string' or self.permission == '' or not DBase.HasPermission or not DBase.HasPermission(pPlayer, self.permission)) then
                return false
            end
        end

        local access = self.access
        if (not access) then
            return true
        end

        local playerValues = GetPlayerAccessValues(pPlayer)
        if (_type(access) == 'string' or _type(access) == 'number') then
            return MatchesAccessToken(access, playerValues)
        end

        if (_type(access) == 'table') then
            for key, value in _pairs(access) do
                local token = (value == true) and key or value
                if (MatchesAccessToken(token, playerValues)) then
                    return true
                end
            end
        end

        return false
    end,

    --- Returns a short access description for the command list UI.
    GetAccessLabel = function(self)
        local labels = { }
        if (_type(self.permission) == 'string' and self.permission ~= '') then
            labels[#labels + 1] = 'Permission: ' .. _tostring(self.permission)
        elseif (self.permission ~= nil) then
            labels[#labels + 1] = 'Invalid permission'
        end

        local access = self.access
        if (_type(access) == 'string' or _type(access) == 'number') then
            labels[#labels + 1] = _tostring(access)
        elseif (_type(access) == 'table') then
            local seen = { }
            for key, value in _pairs(access) do
                local token = (value == true) and key or value
                if (token ~= nil) then
                    token = _tostring(token)
                    if (not seen[token]) then
                        seen[token] = true
                        labels[#labels + 1] = token
                    end
                end
            end
        end

        if (#labels == 0) then
            return 'Public'
        end

        table.sort(labels)
        return table.concat(labels, ', ')
    end,

    --- Function to be called when the command is run
    -- @param pPlayer: Player who executes the command
    -- @param ...: Command text
    OnRun = function(self, pPlayer, ...)
        if (not self:CanRun(pPlayer)) then
            if (SERVER and _IsValid(pPlayer) and DBase.SendDebugMessage) then
                DBase:SendDebugMessage(pPlayer, DBase:L('#access.ver'))
            end

            hook.Run('DanLib:CommandDenied', self.command, pPlayer, ...)
            return false
        end

        if (_type(self.Run) ~= 'function') then
            return false
        end

        self.Run(pPlayer, ...)
        hook.Run('DanLib:CommandRun', self.command, pPlayer, ...)
        return self
    end,

    ---
    Register = function(self)
        local command = NormalizeCommandName(self.command)
        if (not command) then
            return false
        end

        local registered = DanLib.Temp.Command[command]
        if (registered and registered ~= self) then
            if (SERVER and DBase.Print) then
                DBase:Print('Chat command "' .. command .. '" is already registered; keeping the existing command.')
            end
            return false
        end

        self.command = command
        DanLib.Temp.Command[command] = self
        DanLib.Temp.CommandDefinitions[command] = self
        self._registered = true
        return self
    end,

    --- Setting the command
    -- @param cmd: Command name
    SetCommand = function(self, cmd)
        local command = NormalizeCommandName(cmd)
        if (not command) then
            return false
        end

        local current = DanLib.Temp.Command[command]
        if (current and current ~= self) then
            return false
        end

        local currentDefinition = DanLib.Temp.CommandDefinitions[command]
        if (currentDefinition and currentDefinition ~= self) then
            return false
        end

        local oldCommand = self.command
        if (DanLib.Temp.Command[oldCommand] == self) then
            DanLib.Temp.Command[oldCommand] = nil
        end

        if (DanLib.Temp.CommandDefinitions[oldCommand] == self) then
            DanLib.Temp.CommandDefinitions[oldCommand] = nil
        end

        self.command = command
        DanLib.Temp.CommandDefinitions[command] = self
        if (self._registered) then
            DanLib.Temp.Command[command] = self
        end
        return self
    end,

    --- Setting the command description
    -- @param desc: Command description
    SetDescription = function(self, desc)
        self.description = (_type(desc) == 'string') and desc or ''
        return self
    end,

    --- Setting the access level
    -- @param access: Access level for executing the command
    SetAccess = function(self, access)
        if (_type(access) == 'table') then
            local copy = { }
            for key, value in _pairs(access) do
                copy[key] = value
            end
            self.access = copy
        else
            self.access = access
        end
        return self
    end,

    --- Sets a DanLib permission required to run the command.
    -- If SetAccess is also used, both rules must pass.
    SetPermission = function(self, permission)
        if (permission == nil) then
            self.permission = nil
        elseif (_type(permission) == 'string' and _trim(permission) ~= '') then
            self.permission = _trim(permission)
        else
            self.permission = false
        end
        return self
    end,

    --- Setting the function that will be called when the command is run
    -- @param func: Function to be executed
    SetOnRunFunction = function(self, func)
        if (_type(func) == 'function') then
            self.Run = func
        end
        return self
    end
}

CommandMeta['__index'] = CommandMeta

-- Keep command objects usable across a hot reload and migrate older registries.
local registeredCommands = { }
local commandDefinitions = { }
for registryName, command in _pairs(DanLib.Temp.Command) do
    if (_type(command) == 'table') then
        local commandName = NormalizeCommandName(command.command or registryName)
        if (commandName and not registeredCommands[commandName]) then
            command.command = commandName
            command._registered = true
            setmetatable(command, CommandMeta)
            registeredCommands[commandName] = command
            commandDefinitions[commandName] = command
        end
    end
end

for commandName, command in _pairs(DanLib.Temp.CommandDefinitions) do
    if (_type(command) == 'table' and not commandDefinitions[commandName]) then
        local normalizedName = NormalizeCommandName(command.command or commandName)
        if (normalizedName) then
            command.command = normalizedName
            setmetatable(command, CommandMeta)
            commandDefinitions[normalizedName] = command
        end
    end
end

DanLib.Temp.Command = registeredCommands
DanLib.Temp.CommandDefinitions = commandDefinitions


--- Function to create a new command
-- @param cmd: Command name
-- @param get: Flag indicating whether to get the command (default is false)
-- @return: Command table or nil if no command is found
DanLib.Func.CreateCommand = function(cmd, get)
    local command = NormalizeCommandName(cmd)
    if (not command) then
        return nil
    end

    local registered = DanLib.Temp.Command[command]
    if (get) then
        return registered
    end

    local commandTable = DanLib.Temp.CommandDefinitions[command] or registered
    if (commandTable) then
        return commandTable
    end

    commandTable = setmetatable({
        command = command,
        description = '',
        access = nil
    }, CommandMeta)

    DanLib.Temp.CommandDefinitions[command] = commandTable
    return commandTable
end


-- Path to command files
local path = 'danlib/commands/'

-- Function for loading commands from files
DanLib.Func.LoadCommands = function()
    local commandFiles = file.Find(path .. '*.lua', 'LUA') or { }
    table.sort(commandFiles)

    for _, fileName in ipairs(commandFiles) do
        local commandPath = path .. fileName
        if (SERVER) then
            AddCSLuaFile(commandPath)
        end
        include(commandPath)
    end
end
