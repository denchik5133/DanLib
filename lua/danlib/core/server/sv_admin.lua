/***
 *   @addon         DanLib
 *   @component     Admin
 *   @license       MIT License
 *   @version       2.4.2
 *   @release_date  07/12/2024
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *                
 *   @description   Enhanced config system with validation,
 *                  transactions, conditional logging, and security
 *
 *   @security      Input Validation:
 *                  - Blocks: RunString, CompileString, SQL injection, file operations
 *                  - Sanitizes: null bytes, control characters, excessive whitespace
 *                  - Validates: string length, number ranges, color values (0-255)
 *                  - Logs: all security violations with player IP and timestamp
 */



local DBase = DanLib.Func
local DNet = DanLib.Net
local DHook = DanLib.Hook
local DTable = DanLib.Table
local DFileUtil = DanLib.FileUtil
local DPlayerUtil = DanLib.PlayerUtil
local DNetworkUtil = DanLib.NetworkUtil

local _pairs = pairs
local _ipairs = ipairs
local _mathFloor = math.floor
local _osDate = os.date
local _IsValid = IsValid
local _print = print
local _type = type
local _next = next
local _pcall = pcall
local _istable = istable
local _CurTime = CurTime
local _tonumber = tonumber
local _tostring = tostring
local _strFormat = string.format
local _strmatch = string.match
local _strgsub = string.gsub
local _strsub = string.sub
local _strfind = string.find
local _strlen = string.len

-- Dangerous Lua patterns that could be used for code injection
local DANGEROUS_PATTERNS = {
    -- Code execution
    'RunString', 'CompileString', 'RunStringEx', 'include', 'require',
    'loadstring', 'load', 'dofile',
    -- Debug manipulation
    'debug%.',
    -- Environment manipulation
    'getfenv', 'setfenv', 'rawget', 'rawset', '_G%[',
    -- SQL
    'sql%.Query', 'sql%.QueryValue', 'sql%.Begin', 'sql%.Commit',
    'TMysql', 'mysqloo',
    -- File operations (dangerous)
    'file%.Delete', 'file%.Write', 'file%.Append',
    -- Network
    'http%.Fetch', 'http%.Post', 'HTTP%(',
    -- Command execution
    'concommand%.Add', 'game%.ConsoleCommand',
    -- Hook/Timer manipulation
    'hook%.Add', 'hook%.Remove',
    'timer%.Create', 'timer%.Simple',
    -- Path traversal
    '%.%./.*',
    -- Multiline strings
    '%[%[.*RunString', '%[%[.*CompileString',
    -- Function definitions (We do NOT block the entire pattern, only with dangerous content.)
    'function%s*%(.*RunString', 'function%s*%(.*timer%.Create',
}

-- CONSTANTS
local ABSOLUTE_MAX_STRING_LENGTH = 10000 -- Prevent DoS attacks with huge strings
local MAX_SECURITY_VIOLATIONS = 5 -- Kick player after this many violations
local RATE_LIMIT_COOLDOWN = 1 -- Seconds between config save requests
local NOTIFICATION_DURATION_SHORT = 6 -- Seconds for short notifications
local NOTIFICATION_DURATION_LONG = 10 -- Seconds for detailed error messages

-- TRACKING TABLES
local securityViolations = { } -- Track security violations per player
local rateLimitTracker = { } -- Track last request time per player

-- logs
local function _errorLog(message)
    DBase:Print('[CRITICAL ERROR] ' .. message)
end

-- DEBUG LOGGING SYSTEM
local function _debugLog(level, message)
    if (not DanLib.CONFIG or not DanLib.CONFIG.BASE or not DanLib.CONFIG.BASE.Debugg) then
        return
    end

    local prefix = 'DanLib Config'
    local colorCode = ''

    if (level == 'ERROR') then
        colorCode = '[ERROR]'
    elseif (level == 'WARNING') then
        colorCode = '[WARNING]'
    elseif (level == 'SUCCESS') then
        colorCode = '[SUCCESS]'
    elseif (level == 'INFO') then
        colorCode = '[INFO]'
    end

    DBase:PrintType(prefix, _strFormat('%s %s', colorCode, message))
end

--- Sanitize and validate input value
-- @param value (any): Value to sanitize
-- @param valueType (string): Type of the value
-- @param module (string): Module name
-- @param variable (string): Variable name
-- @return (bool, any, string|nil): isValid, sanitizedValue, errorMessage
local function _sanitizeAndValidate(value, valueType, module, variable)
    -- STRING VALIDATION & SANITIZATION
    if (valueType == 'String' or valueType == 'Text') then
        if (_type(value) ~= 'string') then
            return false, nil, 'Value must be a string'
        end

        -- Check absolute max length BEFORE expensive pattern matching
        if (_strlen(value) > ABSOLUTE_MAX_STRING_LENGTH) then
            return false, nil, _strFormat('String exceeds absolute maximum (%d characters)', ABSOLUTE_MAX_STRING_LENGTH)
        end

        -- Get max length from metadata (if defined)
        local maxLen = nil
        if (DanLib.ConfigMeta and DanLib.ConfigMeta[module] and DanLib.ConfigMeta[module].Variables[variable]) then
            maxLen = DanLib.ConfigMeta[module].Variables[variable].MaxLength
        end

        -- Apply length validation only if MaxLength is set
        if (maxLen and _strlen(value) > maxLen) then
            return false, nil, _strFormat('String too long (max %d characters)', maxLen)
        end

        -- Check for dangerous patterns
        for _, pattern in _ipairs(DANGEROUS_PATTERNS) do
            if _strmatch(value, pattern) then
                _errorLog(_strFormat('SECURITY: Blocked dangerous pattern "%s" in %s.%s', pattern, module, variable))
                return false, nil, 'Input contains forbidden patterns'
            end
        end

        -- Remove null bytes and control characters
        if (valueType == 'Text') then
            value = _strgsub(value, '[%z\1-\8\11-\12\14-\31]', '')
        else
            value = _strgsub(value, '[%z\1-\31]', '')
        end

        -- Trim whitespace
        value = _strgsub(value, '^%s*(.-)%s*$', '%1')

        return true, value
    end

    -- NUMBER VALIDATION (uses existing SetMinMax metadata
    if (valueType == 'Number' or valueType == 'Slider' or valueType == 'Int') then
        local numValue = _tonumber(value)

        if (not numValue) then
            return false, nil, 'Value must be a number'
        end

        -- Check for infinity/NaN
        if (numValue ~= numValue) then
            return false, nil, 'Invalid number: NaN (Not a Number)'
        end

        if (numValue == math.huge) then
            return false, nil, 'Invalid number: Positive Infinity'
        end

        if (numValue == -math.huge) then
            return false, nil, 'Invalid number: Negative Infinity'
        end

        -- Get min/max from metadata (if defined via SetMinMax)
        if (DanLib.ConfigMeta and DanLib.ConfigMeta[module] and DanLib.ConfigMeta[module].Variables[variable]) then
            local varMeta = DanLib.ConfigMeta[module].Variables[variable]

            if (varMeta.MinValue and numValue < varMeta.MinValue) then
                return false, nil, _strFormat('Number too small (min: %d)', varMeta.MinValue)
            end

            if (varMeta.MaxValue and numValue > varMeta.MaxValue) then
                return false, nil, _strFormat('Number too large (max: %d)', varMeta.MaxValue)
            end
        end

        return true, numValue
    end

    -- COLOR VALIDATION
    if (valueType == 'Color') then
        if (_type(value) ~= 'table') then
            return false, nil, 'Color must be a table'
        end

        if (value.r == nil or value.g == nil or value.b == nil) then
            return false, nil, 'Color must have r, g, b values'
        end

        -- Validate RGB ranges
        for _, key in _ipairs({ 'r', 'g', 'b', 'a' }) do
            local channel = value[key]
            if (channel ~= nil) then
                local v = _tonumber(channel)
                if (not v or v ~= v or v == math.huge or v == -math.huge or v < 0 or v > 255) then
                    return false, nil, _strFormat('Color %s must be 0-255', key)
                end
                value[key] = _mathFloor(v)
            end
        end

        return true, value
    end

    -- Default: allow value as-is
    return true, value
end

--- Validate module and variable names (NO LENGTH LIMITS - they're hardcoded)
-- @param name (string): Name to validate
-- @param nameType (string): 'module' or 'variable'
-- @return (bool, string|nil): isValid, errorMessage
local function _validateName(name, nameType)
    if (_type(name) ~= 'string') then
        return false, _strFormat('%s name must be a string', nameType)
    end

    -- Only allow alphanumeric, underscore, and dash
    if (not _strmatch(name, '^[%w_-]+$')) then
        return false, _strFormat('%s name contains invalid characters (only A-Z, a-z, 0-9, _, - allowed)', nameType)
    end

    -- Block path traversal attempts
    if (_strfind(name, '%.%.') or _strfind(name, '/') or _strfind(name, '\\')) then
        return false, _strFormat('%s name contains forbidden path characters', nameType)
    end

    return true
end

--- Log security violations with automatic kick after threshold
-- @param pPlayer (Player): Player who attempted the violation
-- @param violationType (string): Type of violation
-- @param details (string): Additional details
local function _logSecurityViolation(pPlayer, violationType, details)
    if (not DFileUtil:Exists('danlib/logs', 'DATA')) then
        DFileUtil:CreateDir('danlib/logs')
    end

    local playerName = _IsValid(pPlayer) and pPlayer:Nick() or 'Unknown'
    local playerID = _IsValid(pPlayer) and pPlayer:SteamID() or 'UNKNOWN'
    local playerIP = _IsValid(pPlayer) and pPlayer:IPAddress() or 'UNKNOWN'

    -- Track violations per player
    securityViolations[playerID] = (securityViolations[playerID] or 0) + 1

    local logEntry = _strFormat('[%s] SECURITY VIOLATION #%d - Type: %s | Player: %s (%s) | IP: %s | Details: %s', _osDate('%Y-%m-%d %H:%M:%S'), securityViolations[playerID], violationType, playerName, playerID, playerIP, details)
    DFileUtil:Append('danlib/logs/security_violations.txt', logEntry .. '\n')
    _errorLog(logEntry)

    -- Auto-kick after threshold
    if (securityViolations[playerID] >= MAX_SECURITY_VIOLATIONS and _IsValid(pPlayer)) then
        local kickReason = _strFormat('Kicked for %d security violations. Contact server administrator.', MAX_SECURITY_VIOLATIONS)
        pPlayer:Kick(kickReason)
        _errorLog(_strFormat('KICKED PLAYER: %s (%s) for %d security violations', playerName, playerID, MAX_SECURITY_VIOLATIONS))
        -- Log the kick
        DFileUtil:Append('danlib/logs/security_violations.txt', _strFormat('[%s] PLAYER KICKED: %s (%s) for repeated violations\n', _osDate('%Y-%m-%d %H:%M:%S'), playerName, playerID))
    end
end

local configValidators = { }

--- Register custom validator for a specific config variable
-- @param module (string): Module name
-- @param variable (string): Variable name
-- @param validatorFunc (function): Validator function
function DBase:RegisterConfigValidator(module, variable, validatorFunc)
    if (_type(module) ~= 'string' or module == '') then
        return false
    end

    if (_type(variable) ~= 'string' or variable == '') then
        return false
    end

    if (_type(validatorFunc) ~= 'function') then
        return false
    end

    configValidators[module] = configValidators[module] or { }
    configValidators[module][variable] = validatorFunc

    _debugLog('INFO', DBase:L('#config.debug.validator.registered', {
        module = module,
        variable = variable
    }))

    return true
end

--- Validate configuration value
-- @param module (string): Module name
-- @param variable (string): Variable name
-- @param value (any): Value to validate
-- @return (bool, string|nil, any): isValid, errorMessage, sanitizedValue
local function _validateConfigValue(module, variable, value)
    local variableType = DBase.GetConfigType(module, variable)
    if (not variableType) then
        return false, DBase:L('#config.debug.validator.unknown', {
            module = module,
            variable = variable
        })
    end

    -- SECURITY: Sanitize and validate input
    local isValid, sanitizedValue, errorMsg = _sanitizeAndValidate(value, variableType, module, variable)
    if (not isValid) then
        return false, errorMsg
    end

    -- Update value with sanitized version
    value = sanitizedValue

    -- Run custom validator if registered
    if (configValidators[module] and configValidators[module][variable]) then
        local validator = configValidators[module] and configValidators[module][variable]
        if validator then
            local callSucceeded, customValid, customError = _pcall(validator, value)

            if (not callSucceeded) then
                _debugLog('ERROR', _strFormat('Custom validator failed for %s.%s: %s', module, variable, _tostring(customValid)))
                return false, 'Custom validator execution failed'
            end

            if (not customValid) then
                _debugLog('WARNING', DBase:L('#config.debug.validator.failed', {
                    module = module,
                    variable = variable,
                    errorMsg = customError or 'Unknown error'
                }))
                return false, customError or 'Validation failed'
            end
        end
    end

    return true, nil, value -- Return sanitized value
end

--- Safely write configuration to file with verification
-- @param moduleKey (string): Module identifier
-- @param data (table): Configuration data
-- @return (bool, string|nil): success, errorMessage
local function _safeWriteConfig(moduleKey, data)
    if (not DFileUtil:Exists('danlib/config', 'DATA')) then
        DFileUtil:CreateDir('danlib/config')
        _debugLog('INFO', DBase:L('#config.debug.dir.created'))
    end

    local fileName = 'danlib/config/' .. moduleKey .. '.txt'

    local jsonData = DNetworkUtil:TableToJSON(data, true)
    if (not jsonData) then
        _errorLog(DBase:L('#config.debug.file.serialize.failed', {
            moduleKey = moduleKey
        }))
        return false, 'Failed to serialize config data'
    end

    DFileUtil:Write(fileName, jsonData)

    if (not DFileUtil:Exists(fileName, 'DATA')) then
        _errorLog(DBase:L('#config.debug.file.write.failed', {
            moduleKey = moduleKey
        }))
        return false, 'File write failed'
    end

    local writtenContent = DFileUtil:Read(fileName, 'DATA')
    if (not writtenContent or writtenContent ~= jsonData) then
        _errorLog(DBase:L('#config.debug.file.verify.failed', {
            moduleKey = moduleKey
        }))
        return false, 'File write verification failed'
    end

    _debugLog('SUCCESS', DBase:L('#config.debug.file.write.success', {
        moduleKey = moduleKey
    }))
    return true
end

--- Capture the exact on-disk state of every config file before a save transaction.
-- Missing files are recorded so rollback can remove files created by a failed save.
local function _captureConfigFileBackups(configModules)
    local backups = { }

    for moduleKey in _pairs(configModules) do
        local fileName = 'danlib/config/' .. moduleKey .. '.txt'
        local existsCallSucceeded, fileExists = _pcall(DFileUtil.Exists, DFileUtil, fileName, 'DATA')
        if (not existsCallSucceeded) then
            return nil, moduleKey, _tostring(fileExists)
        end

        local fileContent
        if fileExists then
            local readCallSucceeded, content, readError = _pcall(DFileUtil.Read, DFileUtil, fileName, 'DATA')
            if (not readCallSucceeded) then
                return nil, moduleKey, _tostring(content)
            end

            if (content == nil) then
                return nil, moduleKey, readError or 'Failed to read the existing config file'
            end

            fileContent = content
        end

        backups[moduleKey] = {
            exists = fileExists,
            content = fileContent
        }
    end

    return backups
end

--- Restore one config file to its exact pre-transaction state and verify it.
-- @param moduleKey (string): Config module identifier.
-- @param backup (table): Previous existence state and raw file contents.
-- @return (bool, string|nil): Whether restoration succeeded and an optional error.
local function _restoreConfigFile(moduleKey, backup)
    local fileName = 'danlib/config/' .. moduleKey .. '.txt'

    if backup.exists then
        local writeCallSucceeded, writeSuccess, writeError = _pcall(DFileUtil.Write, DFileUtil, fileName, backup.content)
        local readCallSucceeded, restoredContent, readError = _pcall(DFileUtil.Read, DFileUtil, fileName, 'DATA')

        if (readCallSucceeded and restoredContent == backup.content) then
            return true
        end

        if (not writeCallSucceeded) then
            return false, _tostring(writeSuccess)
        end
        if (not writeSuccess) then
            return false, writeError or 'Failed to write the previous config contents'
        end
        if (not readCallSucceeded) then
            return false, _tostring(restoredContent)
        end

        return false, readError or 'Restored config contents do not match the backup'
    end

    local existsCallSucceeded, fileExists = _pcall(DFileUtil.Exists, DFileUtil, fileName, 'DATA')
    if (not existsCallSucceeded) then
        return false, _tostring(fileExists)
    end

    if fileExists then
        local deleteCallSucceeded, deleteSuccess, deleteError = _pcall(DFileUtil.Delete, DFileUtil, fileName)
        local verifyCallSucceeded, stillExists = _pcall(DFileUtil.Exists, DFileUtil, fileName, 'DATA')
        if (verifyCallSucceeded and not stillExists) then
            return true
        end

        if (not deleteCallSucceeded) then
            return false, _tostring(deleteSuccess)
        end
        if (not deleteSuccess) then
            return false, deleteError or 'Failed to remove a config file created by the save'
        end
        if (not verifyCallSucceeded) then
            return false, _tostring(stillExists)
        end

        return false, 'Config file still exists after rollback'
    end

    return true
end

-- Only explicitly reviewed, non-sensitive BASE settings may be sent to every client.
-- Keep this list aligned with the actual options registered in modules/base.lua.
local PUBLIC_CONFIG = {
    BASE = {
        Gamemode = true,
        Tag = true,
        CurrencySymbol = true,
        WebsiteLink = true,
        DiscordLink = true,
        Debugg = true,
        Languages = true,
        Themes = true,
    },
}

local function _buildPublicConfig(configTable)
    local public = { }
    for moduleKey, moduleData in _pairs(configTable or { }) do
        local allowed = PUBLIC_CONFIG[moduleKey]
        if (allowed and _istable(moduleData)) then
            local filtered = { }
            for variable, value in _pairs(moduleData) do
                if (allowed[variable] == true) then
                    filtered[variable] = value
                end
            end
            if (_next(filtered) ~= nil) then
                public[moduleKey] = filtered
            end
        end
    end
    return public
end

local function _buildAdminConfig(configTable)
    local admin = { }
    for moduleKey, moduleData in _pairs(configTable or { }) do
        local filtered = { }
        for variable, value in _pairs(moduleData) do
            -- Ranks are server-managed.
            if (not (moduleKey == 'BASE' and variable == 'Ranks')) then
                filtered[variable] = value
            end
        end

        if (_next(filtered) ~= nil) then
            admin[moduleKey] = filtered
        end
    end
    return admin
end

local MAX_CONFIG_MODULES = 255
local MAX_CONFIG_VARIABLES = 255

--- Write config table into an open network message builder.
-- Returns false if the table exceeds network protocol limits.
local function _writeConfigTable(msg, configTable)
    local moduleCount = DTable:Count(configTable)
    if (moduleCount > MAX_CONFIG_MODULES) then
        _errorLog(_strFormat('[DanLib] Config sync aborted: %d modules exceed the maximum of %d.', moduleCount, MAX_CONFIG_MODULES))
        return false
    end

    for moduleKey, moduleData in _pairs(configTable) do
        if (not _istable(moduleData)) then
            _errorLog(_strFormat('[DanLib] Config sync aborted: module "%s" is not a table.', _tostring(moduleKey)))
            return false
        end

        local varCount = DTable:Count(moduleData)
        if (varCount > MAX_CONFIG_VARIABLES) then
            _errorLog(_strFormat('[DanLib] Config sync aborted: module "%s" contains %d variables; maximum is %d.', moduleKey, varCount, MAX_CONFIG_VARIABLES))
            return false
        end

        for variable in _pairs(moduleData) do
            local variableType = DBase.GetConfigType(moduleKey, variable)
            if (not variableType or not DanLib.FunctionType[variableType]) then
                _errorLog(_strFormat('[DanLib] Config sync aborted: unknown type for %s.%s.', moduleKey, variable))
                return false
            end
        end
    end

    msg:UInt(moduleCount, 8)

    for moduleKey, moduleData in _pairs(configTable) do
        msg:Str(moduleKey)

        local varCount = DTable:Count(moduleData)
        msg:UInt(varCount, 8)

        for variable, value in _pairs(moduleData) do
            local variableType = DBase.GetConfigType(moduleKey, variable)
            msg:Str(variable)
            msg:Str(variableType)
            DBase.ProcessTypeValue(variableType, value, true)
        end
    end

    return true
end

--- Send updated config to players
-- @param pPlayers (table|Player): Target players
-- @param changedConfig (table): Changed configuration
local function _sendUpdatedConfig(pPlayers, changedConfig)
    local publicConfig = _buildPublicConfig(changedConfig)
    if (_next(publicConfig) ~= nil) then
        local publicMessage = DNet:Open('DanLib:SendConfigUpdate')
        if (_writeConfigTable(publicMessage, publicConfig)) then
            publicMessage:Send(pPlayers)
        end
    end

    -- Privileged settings updates are delivered only to authorised recipients.
    local recipients = _istable(pPlayers) and pPlayers or { pPlayers }
    local adminConfig = _buildAdminConfig(changedConfig)
    if (_next(adminConfig) ~= nil) then
        for _, recipient in _ipairs(recipients) do
            if (_IsValid(recipient) and (DBase.HasPermission(recipient, 'EditSettings') or DBase.HasPermission(recipient, 'AdminPages'))) then
                local adminMessage = DNet:Open('DanLib:SendAdminConfigUpdate')
                if (_writeConfigTable(adminMessage, adminConfig)) then
                    adminMessage:Send(recipient)
                end
            end
        end
    end

    _debugLog('INFO', DBase:L('#config.debug.network.update.sent', {
        players = _istable(pPlayers) and #pPlayers or 1
    }))
end

-- Send only reviewed public configuration to a player.
function DBase:SendPublicConfig(pPlayer)
    if (not _IsValid(pPlayer)) then
        return
    end

    local publicConfig = _buildPublicConfig(DanLib.CONFIG)
    if (_next(publicConfig) == nil) then
        return
    end

    local msg = DNet:Open('DanLib:SendConfig')
    if (_writeConfigTable(msg, publicConfig)) then
        msg:Send(pPlayer)
    end
end

-- Send non-public settings only after an explicit, permission-checked request.
function DBase:SendAdminConfig(pPlayer)
    if (not _IsValid(pPlayer) or not (DBase.HasPermission(pPlayer, 'EditSettings') or DBase.HasPermission(pPlayer, 'AdminPages'))) then
        return
    end

    local adminConfig = _buildAdminConfig(DanLib.CONFIG)
    if (_next(adminConfig) == nil) then
        return
    end

    local msg = DNet:Open('DanLib:SendAdminConfig')
    if (_writeConfigTable(msg, adminConfig)) then
        msg:Send(pPlayer)
    end
end

local adminConfigRequests = setmetatable({ }, { __mode = 'k' })
DNet:On('DanLib:RequestAdminConfig', function(_, pPlayer)
    if (not _IsValid(pPlayer) or not (DBase.HasPermission(pPlayer, 'EditSettings') or DBase.HasPermission(pPlayer, 'AdminPages'))) then
        return
    end

    local now = _CurTime()
    if (now < (adminConfigRequests[pPlayer] or 0)) then
        return
    end
    adminConfigRequests[pPlayer] = now + 2
    DBase:SendAdminConfig(pPlayer)
end)

-- Compare configuration values recursively.
local function _configValuesEqual(a, b, depth, seen)
    if (a == b) then
        return true
    end

    if (_type(a) ~= _type(b) or _type(a) ~= 'table') then
        return false
    end

    depth = depth or 0
    if (depth >= 10) then
        return false
    end

    seen = seen or { }

    if (seen[a] == b) then
        return true
    end

    seen[a] = b

    for key, value in _pairs(a) do
        if (not _configValuesEqual(value, b[key], depth + 1, seen)) then
            return false
        end
    end

    for key in _pairs(b) do
        if (a[key] == nil) then
            return false
        end
    end

    return true
end

-- Format a configuration value for Discord.
local function _formatConfigValue(value)
    local valueType = _type(value)
    local result

    if (valueType == 'string') then
        result = '"' .. value .. '"'
    elseif (valueType == 'table') then
        local success, json = _pcall(DNetworkUtil.TableToJSON, DNetworkUtil, value)
        result = (success and json) or '[Table]'
    else
        result = _tostring(value)
    end

    result = _strgsub(result, '[\r\n]', ' ')
    
    if (#result > 160) then
        if (#result > 160) then
            result = _strsub(result, 1, 157) .. '...'
        end
    end

    return result
end

-- Hide sensitive configuration values in Discord logs.
local function _isSensitiveConfigVariable(variable)
    local name = _strgsub(_strgsub(_tostring(variable), '_', ''), '%-', '')
    name = string.lower(name)

    local sensitivePatterns = {
        'password',
        'passwd',
        'token',
        'secret',
        'webhook',
        'apikey',
        'privatekey',
        'authorization',
        'credential',
    }

    for _, pattern in _ipairs(sensitivePatterns) do
        if (_strfind(name, pattern, 1, true)) then
            return true
        end
    end

    return false
end

local CONFIG_LOG = DanLib.RegisterLog('Configuration', {
    Name = 'Configuration',
    Description = 'Logs configuration changes.',
    Color = Color(255, 165, 0),
    Priority = 2
})

--- Main configuration save handler
-- @param length (number): Network message length
-- @param pPlayer (Player): Player requesting save
local function _handleConfigSave(length, pPlayer)
    if (not _IsValid(pPlayer)) then
        _errorLog(DBase:L('#config.debug.save.invalid.player'))
        return
    end

    if (not DBase.HasPermission(pPlayer, 'EditSettings')) then
        DBase:CreatePopupNotifi(pPlayer, DBase:L('#access.denied'), DBase:L('#access.ver'), 'ERROR', NOTIFICATION_DURATION_SHORT)
        _debugLog('WARNING', DBase:L('#config.debug.save.no.permission', {
            name = pPlayer:Nick()
        }))
        return
    end

    -- Rate limiting
    local steamID = pPlayer:SteamID()
    local lastRequest = rateLimitTracker[steamID] or 0

    if (_CurTime() - lastRequest < RATE_LIMIT_COOLDOWN) then
        _debugLog('WARNING', _strFormat('Rate limit hit: %s', pPlayer:Nick()))
        return
    end

    rateLimitTracker[steamID] = _CurTime()

    _debugLog('INFO', DBase:L('#config.debug.save.initiated', {
        name = pPlayer:Nick()
    }))

    local receivedConfig = { }
    local seenModules = { }
    local seenVariables = { }
    local moduleCount = DNet:UInt(8)

    _debugLog('INFO', DBase:L('#config.debug.save.receiving', {
        score = moduleCount,
        name = pPlayer:Nick()
    }))

    for i = 1, moduleCount do
        local moduleKey = DNet:Str()

        -- SECURITY: Validate module name
        local validName, nameError = _validateName(moduleKey, 'module')
        if (not validName) then
            _logSecurityViolation(pPlayer, 'INVALID_MODULE_NAME', _strFormat('Module: %s, Error: %s', moduleKey, nameError))
            DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), nameError, 'ERROR', NOTIFICATION_DURATION_SHORT)
            return
        end

        if (not DanLib.CONFIG[moduleKey]) then
            DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), DBase:L('#config.error.module.notfound', {
                key = moduleKey
            }), 'ERROR', NOTIFICATION_DURATION_SHORT)

            _errorLog(DBase:L('#config.debug.save.invalid.module', {
                name = pPlayer:Nick(),
                key = moduleKey
            }))
            return
        end

        if (seenModules[moduleKey]) then
            _logSecurityViolation(pPlayer, 'DUPLICATE_MODULE', _strFormat('Duplicate module in config request: %s', moduleKey))
            DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), 'Duplicate configuration module.', 'ERROR', NOTIFICATION_DURATION_SHORT)
            return
        end

        seenModules[moduleKey] = true
        receivedConfig[moduleKey] = { }
        seenVariables[moduleKey] = { }

        local varCount = DNet:UInt(8)

        for j = 1, varCount do
            local variable = DNet:Str()
            local wireType = DNet:Str()

            -- The wire type must be known before the value can be safely consumed.
            if (wireType == '' or not DanLib.FunctionType[wireType]) then
                _logSecurityViolation(pPlayer, 'INVALID_WIRE_TYPE', _strFormat('Variable: %s.%s, Wire type: %s', moduleKey, variable, wireType))
                DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), 'Invalid configuration value type.', 'ERROR', NOTIFICATION_DURATION_SHORT)
                -- The remaining message cannot be safely parsed.
                return
            end

            -- Always consume the value using the type supplied in the network message.
            local value = DBase.ProcessTypeValue(wireType, nil, false)
            if (seenVariables[moduleKey][variable]) then
                _logSecurityViolation(pPlayer, 'DUPLICATE_VARIABLE', _strFormat('Duplicate variable in config request: %s.%s', moduleKey, variable))
                DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), 'Duplicate configuration variable.', 'ERROR', NOTIFICATION_DURATION_SHORT)
                return
            end
            seenVariables[moduleKey][variable] = true

            -- SECURITY: Validate variable name.
            local validVarName, varNameError = _validateName(variable, 'variable')

            if (not validVarName) then
                _logSecurityViolation(pPlayer, 'INVALID_VARIABLE_NAME', _strFormat('Variable: %s.%s, Error: %s', moduleKey, variable, varNameError))
                DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), varNameError, 'ERROR', NOTIFICATION_DURATION_SHORT)
            else
                local variableType = DBase.GetConfigType(moduleKey, variable)
                if (not variableType) then
                    DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), DBase:L('#config.error.variable.notfound', {
                        key = moduleKey,
                        variable = variable,
                        key2 = moduleKey,
                        variable2 = variable
                    }), 'ERROR', NOTIFICATION_DURATION_LONG)
                    _errorLog(_strFormat('%s tried to save invalid variable: %s.%s', pPlayer:Nick(), moduleKey, variable))
                elseif (wireType ~= variableType) then
                    _logSecurityViolation(pPlayer, 'TYPE_MISMATCH', _strFormat('Variable: %s.%s, Expected: %s, Received: %s', moduleKey, variable, variableType, wireType))
                    DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), 'Configuration value type mismatch.', 'ERROR', NOTIFICATION_DURATION_SHORT)
                else
                    -- SECURITY: Validate and sanitize value.
                    local isValid, validationError, sanitizedValue = _validateConfigValue(moduleKey, variable, value)
                    if (not isValid) then
                        _logSecurityViolation(pPlayer, 'MALICIOUS_INPUT', _strFormat('%s.%s = %s (Error: %s)', moduleKey, variable, _tostring(value), validationError))
                        DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), DBase:L('#config.error.value.invalid', {
                            key = moduleKey,
                            variable = variable,
                            validation = validationError or 'Unknown validation error',
                            value = _tostring(value),
                            type = _type(value)
                        }), 'ERROR', NOTIFICATION_DURATION_LONG)
                        _errorLog(DBase:L('#config.debug.validator.failed', {
                            module = moduleKey,
                            variable = variable,
                            errorMsg = validationError
                        }))
                    else
                        if (sanitizedValue ~= nil) then
                            receivedConfig[moduleKey][variable] = sanitizedValue
                        else
                            receivedConfig[moduleKey][variable] = value
                        end
                    end
                end
            end
        end

        if (_next(receivedConfig[moduleKey]) == nil) then
            receivedConfig[moduleKey] = nil
        end
    end

    local receivedModuleCount = DTable:Count(receivedConfig)
    if (receivedModuleCount == 0) then
        return
    end

    -- Snapshot disk state before changing memory or writing any module. If a
    -- snapshot cannot be read, abort while the current configuration is intact.
    local configFileBackups, backupFailedModule, backupError = _captureConfigFileBackups(receivedConfig)
    if (not configFileBackups) then
        backupError = backupError or DBase:L('#config.error.unknown')
        _errorLog(_strFormat('[DanLib] Could not snapshot config file for module "%s": %s', backupFailedModule, backupError))
        DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), DBase:L('#config.save.backup.failed', {
            module = backupFailedModule,
            record = backupError
        }), 'ERROR', NOTIFICATION_DURATION_LONG)
        return
    end

    local configBackup = DTable:Copy(DanLib.CONFIG)
    _debugLog('INFO', DBase:L('#config.debug.save.backup.created'))

    
    local changeCount = 0
    local changedModules = { }

    -- Compare old and new values before applying changes.
    for moduleKey, moduleData in _pairs(receivedConfig) do
        for variable, newValue in _pairs(moduleData) do
            local oldValue = DanLib.CONFIG[moduleKey][variable]
            if (not _configValuesEqual(oldValue, newValue)) then
                changedModules[moduleKey] = changedModules[moduleKey] or { }
                changedModules[moduleKey][variable] = {
                    Old = oldValue,
                    New = newValue
                }
                changeCount = changeCount + 1
            end
            DanLib.CONFIG[moduleKey][variable] = newValue
        end
    end

    local changedModuleCount = 0
    for _ in _pairs(changedModules) do
        changedModuleCount = changedModuleCount + 1
    end

    _debugLog('INFO', DBase:L('#config.debug.save.changes.applied', {
        score = changeCount
    }))

    local success = true
    local failedModule = nil
    local writeError = nil
    local successfulWrites = 0
    local attemptedModules = { }

    for moduleKey in _pairs(receivedConfig) do
        attemptedModules[#attemptedModules + 1] = moduleKey
        -- Catch unexpected file/serialization errors too, so they follow the
        -- same memory and disk rollback path as ordinary write failures.
        local writeCallSucceeded, writeSuccess, errorMsg = _pcall(_safeWriteConfig, moduleKey, DanLib.CONFIG[moduleKey])
        if (not writeCallSucceeded) then
            success = false
            failedModule = moduleKey
            writeError = _tostring(writeSuccess)
            break
        end

        if (not writeSuccess) then
            success = false
            failedModule = moduleKey
            writeError = errorMsg
            break
        end

        successfulWrites = successfulWrites + 1
        _debugLog('INFO', DBase:L('#config.debug.save.module.written', {
            key = moduleKey,
            records = successfulWrites,
            received = receivedModuleCount
        }))
    end

    if (not success) then
        local restoredFiles = 0
        local rollbackFailures = 0
        local rollbackFailedModules = { }
        for index = #attemptedModules, 1, -1 do
            local moduleKey = attemptedModules[index]
            local restoreCallSucceeded, restoreSuccess, restoreError = _pcall(_restoreConfigFile, moduleKey, configFileBackups[moduleKey])

            if (not restoreCallSucceeded) then
                restoreError = _tostring(restoreSuccess)
                restoreSuccess = false
            end

            if restoreSuccess then
                restoredFiles = restoredFiles + 1
            else
                rollbackFailures = rollbackFailures + 1
                rollbackFailedModules[#rollbackFailedModules + 1] = moduleKey
                _errorLog(_strFormat('[DanLib] Failed to restore config file for module "%s": %s', moduleKey, restoreError or DBase:L('#config.error.unknown')))
            end
        end

        DanLib.CONFIG = configBackup

        -- Re-apply __index metatables lost by table.Copy during backup.
        -- Without this, variables added via ExtendModule return nil instead of their default.
        for mid, moduleTable in _pairs(DanLib.CONFIG) do
            if (not getmetatable(moduleTable)) then
                local moduleID = mid
                setmetatable(moduleTable, {
                    __index = function(_, key)
                        local meta = DanLib.ConfigMeta[moduleID]
                        if (meta and meta.Variables[key]) then
                            return meta.Variables[key].Default
                        end
                        return nil
                    end
                })
            end
        end

        DBase:CreatePopupNotifi(pPlayer, DBase:L('#save.failed'), DBase:L('#config.save.rollback', {
            module = failedModule,
            record = writeError or DBase:L('#config.error.unknown'),
            writes = successfulWrites,
            received = receivedModuleCount,
            score = changeCount,
            restoreAttempts = #attemptedModules,
            restored = restoredFiles,
            rollbackFailures = rollbackFailures,
            rollbackModules = (#rollbackFailedModules > 0) and DTable:Concat(rollbackFailedModules, ', ') or '-'
        }), 'ERROR', NOTIFICATION_DURATION_LONG)

        _errorLog(DBase:L('#config.debug.save.rollback', {
            name = pPlayer:Nick(),
            module = failedModule,
            record = writeError,
            score = changeCount
        }))
        return
    end

    if (changeCount > 0) then
        local embed = DanLib.NewEmbed()
            :SetTitle(DBase:L('#log.configuration.name'))
            :SetDescription(DBase:L('#log.configuration.description'))
            :AddField('Administrator', pPlayer:Nick(), true)
            :AddField('SteamID', pPlayer:SteamID(), true)
            :AddField('Changed Modules', _tostring(changedModuleCount), true)
            :AddField('Changed Variables', _tostring(changeCount), true)

        local details = { }
        local maxDetailsLength = 900

        for moduleKey, variables in _pairs(changedModules) do
            details[#details + 1] = '**' .. moduleKey .. '**'

            for variable, values in _pairs(variables) do
                local oldValue
                local newValue

                if _isSensitiveConfigVariable(variable) then
                    oldValue = '[Hidden]'
                    newValue = '[Hidden]'
                else
                    oldValue = _formatConfigValue(values.Old)
                    newValue = _formatConfigValue(values.New)
                end

                details[#details + 1] = _strFormat('`%s`: %s → %s', variable, oldValue, newValue)
            end
            details[#details + 1] = ''
        end

        local detailsText = DTable:Concat(details, '\n')
        if (#detailsText > maxDetailsLength) then
        detailsText = _strsub(detailsText, 1, maxDetailsLength) .. '\n... (additional changes omitted)'
        end

        embed:AddField('Detailed Changes', detailsText, false)
        CONFIG_LOG:Send(embed)
    end

    _sendUpdatedConfig(DPlayerUtil:GetAll(), receivedConfig)
    DHook:Run('DanLib:HooksConfigUpdated', pPlayer, receivedConfig)
    DBase:CreatePopupNotifi(pPlayer, DBase:L('#config.saved'), DBase:L('#config.all.saved'), 'CONFIRM', NOTIFICATION_DURATION_SHORT)

    _debugLog('SUCCESS', DBase:L('#config.debug.save.success', {
        name = pPlayer:Nick(),
        score = receivedModuleCount,
        score2 = changeCount
    }))
end
DNet:On('DanLib:RequestSaveConfigChanges', _handleConfigSave)

-- Clean up per-player tracking tables on disconnect to prevent memory leaks.
DHook:Add('PlayerDisconnected', 'DanLib.Config.CleanupPlayer', function(pPlayer)
    if (not _IsValid(pPlayer)) then
        return
    end

    local steamID = pPlayer:SteamID()
    rateLimitTracker[steamID] = nil
    securityViolations[steamID] = nil
end)
