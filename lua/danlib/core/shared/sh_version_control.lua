/***
 *   @addon         DanLib
 *   @component     Version Control & Validation
 *   @license       MIT License
 *   @version       1.4.0
 *   @release_date  17/12/2024
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *   
 *   @description   Semantic versioning system with compatibility checking and automatic update detection.
 *                  Validates addon dependencies, prevents incompatible loads, and notifies about updates.
 *   
 *   @functions
 *                  - Semantic versioning (major.minor.patch) with comparison
 *                  - Automatic compatibility validation before addon load
 *                  - GitHub-based update checking with download URLs
 *                  - Strict/permissive mode for compatibility enforcement
 *                  - Auto-registration via loader hooks
 *                  - Centralized addon/library registry
 *                  - Development version detection (ahead of GitHub)
 *
 *   @notes         Requires HTTP module for update checking. GitHub JSON URL configurable in Config.GitHub.URL.
 *                  For feature requests or bug reports, please open an issue on GitHub.
 */




local DHook = DanLib.Hook
local DTable = DanLib.Table
local DNetworkUtil = DanLib.NetworkUtil

DanLib.VersionControl = DanLib.VersionControl or { }
local DVersionControl = DanLib.VersionControl

-- Cached functions
local _pairs = pairs
local _ipairs = ipairs
local _stringformat = string.format
local _tonumber = tonumber
local _tostring = tostring
local _tableConcat = table.concat
local _MsgC = MsgC
local _Color = Color
local _HTTP = HTTP
local _type = type
local _pcall = pcall
local _osTime = os.time
local _mathmax = math.max

-- Colors
local COLOR_ERROR = _Color(255, 50, 50)
local COLOR_WARNING = _Color(255, 200, 50)
local COLOR_SUCCESS = _Color(100, 255, 100)
local COLOR_INFO = _Color(100, 200, 255)
local COLOR_GRAY = _Color(150, 150, 150)
local COLOR_WHITE = color_white


DVersionControl.Registered = { }

-- Configuration
DVersionControl.Config = {
    GitHub = {
        Enabled = true,
        URL = 'https://raw.githubusercontent.com/denchik5133/DDI-Other-Informations/main/DDI/update.json'
    },
    API = {
        Enabled = false, -- Legacy endpoints; version checks use VersionCheck below.
        BaseURL = 'https://ddi-docs.site',
        Endpoints = {
            VersionCheck = '/api/v1/version.php',
            LicenseValidate = '/v1/license/validate',
            Compatibility = '/v1/compatibility'
        }
    },
    VersionCheck = {
        Enabled = true,
        URL = 'https://ddi-docs.site/api/v1/version.php'
    },
    VersionAliases = {
        DanLib = { 'DanLib Basic Library', 'DanLib' }
    },
    CompatibilityCheck = {
        Enabled = true,
        StrictMode = true
    },
    UpdateCheck = {
        Enabled = true,
        AutoCheck = true
    }
}

local VERSION_CATALOG_CACHE_TTL = 300
local UPDATE_CHECK_CACHE_TTL = 300

local versionCatalogState = DVersionControl._VersionCatalogState or {
    data = nil,
    rawData = nil,
    error = nil,
    checkedAt = 0,
    inProgress = false,
    callbacks = { }
}
DVersionControl._VersionCatalogState = versionCatalogState

local updateCheckCache = DVersionControl._UpdateCheckCache or { }
local updateCheckPending = DVersionControl._UpdateCheckPending or { }
DVersionControl._UpdateCheckCache = updateCheckCache
DVersionControl._UpdateCheckPending = updateCheckPending

--- Splits and validates dot-separated SemVer metadata identifiers.
-- @param value string The prerelease or build metadata
-- @param allowNumericLeadingZeroes boolean Whether numeric identifiers may have leading zeroes
-- @return table|nil A list of identifiers
local function _parseIdentifiers(value, allowNumericLeadingZeroes)
    if (not value or value == '' or value:sub(1, 1) == '.' or value:sub(-1) == '.' or value:find('..', 1, true)) then
        return nil
    end

    local identifiers = { }
    for identifier in value:gmatch('[^.]+') do
        if (not identifier:match('^[A-Za-z0-9%-]+$')) then
            return nil
        end

        if (not allowNumericLeadingZeroes and identifier:match('^%d+$') and #identifier > 1 and identifier:sub(1, 1) == '0') then
            return nil
        end

        identifiers[#identifiers + 1] = identifier
    end

    return #identifiers > 0 and identifiers or nil
end

--- Parse a strict SemVer version string.
-- @param version string Version string (e.g., '3.2.0' or '3.2.0-beta.1')
-- @return table|nil Parsed version table or nil for invalid input
local function _parseVersion(version)
    if (_type(version) ~= 'string' or version == '') then
        return nil
    end

    local versionWithoutBuild = version
    local buildMetadata
    local plusPosition = version:find('+', 1, true)
    if (plusPosition) then
        if (version:find('+', plusPosition + 1, true)) then
            return nil
        end

        buildMetadata = version:sub(plusPosition + 1)
        if (not _parseIdentifiers(buildMetadata, true)) then
            return nil
        end

        versionWithoutBuild = version:sub(1, plusPosition - 1)
    end

    local coreAndPrerelease = versionWithoutBuild
    local prereleaseIdentifiers
    local prereleaseLabel
    local dashPosition = versionWithoutBuild:find('-', 1, true)
    if dashPosition then
        prereleaseLabel = versionWithoutBuild:sub(dashPosition + 1)
        prereleaseIdentifiers = _parseIdentifiers(prereleaseLabel, false)
        if (not prereleaseIdentifiers) then
            return nil
        end

        coreAndPrerelease = versionWithoutBuild:sub(1, dashPosition - 1)
    end

    local majorString, minorString, patchString = coreAndPrerelease:match('^(%d+)%.(%d+)%.(%d+)$')
    if (not majorString or not minorString or not patchString) then
        return nil
    end

    if ((#majorString > 1 and majorString:sub(1, 1) == '0') or (#minorString > 1 and minorString:sub(1, 1) == '0') or (#patchString > 1 and patchString:sub(1, 1) == '0')) then
        return nil
    end

    return {
        major = _tonumber(majorString),
        minor = _tonumber(minorString),
        patch = _tonumber(patchString),
        majorString = majorString,
        minorString = minorString,
        patchString = patchString,
        prerelease = prereleaseIdentifiers or { },
        isPreRelease = prereleaseIdentifiers ~= nil,
        preReleaseLabel = prereleaseLabel,
        buildMetadata = buildMetadata,
        string = version
    }
end

local function _getVersionPart(version, stringKey, numberKey)
    local stringValue = version[stringKey]
    if (_type(stringValue) == 'string' and stringValue:match('^%d+$')) then
        if (#stringValue > 1 and stringValue:sub(1, 1) == '0') then
            return nil
        end
        return stringValue
    end

    local numberValue = version[numberKey]
    if (_type(numberValue) == 'number' and numberValue >= 0 and numberValue % 1 == 0) then
        return _tostring(numberValue)
    end

    return nil
end

local function _normalizeVersionTable(version)
    local majorString = _getVersionPart(version, 'majorString', 'major')
    local minorString = _getVersionPart(version, 'minorString', 'minor')
    local patchString = _getVersionPart(version, 'patchString', 'patch')
    if (not majorString or not minorString or not patchString) then
        return nil
    end

    local prerelease = { }
    if (version.prerelease ~= nil and _type(version.prerelease) ~= 'table') then
        return nil
    elseif (_type(version.prerelease) == 'table') then
        for _, identifier in _ipairs(version.prerelease) do
            if (_type(identifier) ~= 'string' or not _parseIdentifiers(identifier, false) or identifier:find('.', 1, true)) then
                return nil
            end
            prerelease[#prerelease + 1] = identifier
        end
    elseif (version.isPreRelease and _type(version.preReleaseLabel) == 'string') then
        prerelease = _parseIdentifiers(version.preReleaseLabel, false)
        if (not prerelease) then
            return nil
        end
    elseif version.isPreRelease then
        return nil
    end

    return {
        major = _tonumber(majorString),
        minor = _tonumber(minorString),
        patch = _tonumber(patchString),
        majorString = majorString,
        minorString = minorString,
        patchString = patchString,
        prerelease = prerelease,
        isPreRelease = #prerelease > 0,
        string = version.string
    }
end

local function _toParsedVersion(version)
    if (_type(version) == 'table') then
        return _normalizeVersionTable(version)
    end
    return _parseVersion(version)
end

local function _compareNumericStrings(first, second)
    first = first:gsub('^0+', '')
    second = second:gsub('^0+', '')

    if (first == '') then
        first = '0'
    end

    if (second == '') then
        second = '0'
    end

    if (#first > #second) then
        return 1
    end

    if (#first < #second) then
        return -1
    end

    if (first == second) then
        return 0
    end

    return first < second and -1 or 1
end

local function _comparePrerelease(first, second)
    if (first.isPreRelease ~= second.isPreRelease) then
        return first.isPreRelease and -1 or 1
    end

    if (not first.isPreRelease) then
        return 0
    end

    local maxIdentifiers = _mathmax(#first.prerelease, #second.prerelease)
    for index = 1, maxIdentifiers do
        local firstIdentifier = first.prerelease[index]
        local secondIdentifier = second.prerelease[index]
        if (not firstIdentifier) then
            return -1
        end

        if (not secondIdentifier) then
            return 1
        end

        if (firstIdentifier ~= secondIdentifier) then
            local firstNumeric = firstIdentifier:match('^%d+$') ~= nil
            local secondNumeric = secondIdentifier:match('^%d+$') ~= nil
            if (firstNumeric and secondNumeric) then
                return _compareNumericStrings(firstIdentifier, secondIdentifier)
            end

            if (firstNumeric ~= secondNumeric) then
                return firstNumeric and -1 or 1
            end

            return firstIdentifier < secondIdentifier and -1 or 1
        end
    end

    return 0
end

--- Compare two SemVer versions.
-- @param v1 (string|table): First version
-- @param v2 (string|table): Second version
-- @return number|nil 1 if v1 > v2, -1 if v1 < v2, 0 if equal; nil for invalid input
-- @return string|nil Error message for invalid input
function DVersionControl:CompareVersions(v1, v2)
    local ver1 = _toParsedVersion(v1)
    local ver2 = _toParsedVersion(v2)
    if (not ver1 or not ver2) then
        return nil, 'Invalid semantic version'
    end

    local coreParts = { 'major', 'minor', 'patch' }
    for _, part in _ipairs(coreParts) do
        local comparison = _compareNumericStrings(ver1[part .. 'String'], ver2[part .. 'String'])
        if (comparison ~= 0) then
            return comparison
        end
    end

    return _comparePrerelease(ver1, ver2)
end

--- Check whether the installed version is equal to or newer than the catalog version.
-- @param currentVersion (string|number): Installed version
-- @param latestVersion (string|number): Version from the update catalog
-- @return boolean True when no update is available
function DVersionControl:IsUpToDate(currentVersion, latestVersion)
    if (currentVersion == nil or latestVersion == nil) then
        return false
    end
    local comparison = self:CompareVersions(currentVersion, latestVersion)
    return comparison ~= nil and comparison >= 0
end

--- Check if an item meets the minimum required version.
-- The required version is inclusive: installed versions equal to or newer
-- than the requirement are accepted, including newer Major versions.
-- @param name (string): Name of the item to check
-- @param required (string): Minimum required version (e.g., "3.5.0")
-- @return boolean Compatible
-- @return string|nil Error message if incompatible
function DVersionControl:IsCompatible(name, required)
    local compatibilityConfig = self.Config.CompatibilityCheck
    if (compatibilityConfig and compatibilityConfig.Enabled == false) then
        return true
    end

    local item = DVersionControl.Registered[name]
    if (not item) then
        return false, 'Item "' .. name .. '" not registered'
    end
    
    local reqVer = _parseVersion(required)
    local curVer = item.parsedVersion or _parseVersion(item.version)
    
    if (not reqVer or not curVer) then
        return false, 'Invalid version format'
    end
    
    local comparison = self:CompareVersions(curVer, reqVer)
    if (comparison == nil) then
        return false, 'Invalid version format'
    end

    if (comparison < 0) then
        return false, _stringformat('%s version is below the minimum required version (required: %s or newer, current: %s)', name, required, item.version)
    end
    
    return true
end

--- Register a library or addon in the version control system
-- @param info (table): Registration information
--   - name (string): Item name
--   - version (string): Version string
--   - githubName (string|nil): Name used in GitHub JSON
--   - license (string|nil): License type
--   - dependsOn (string|nil): Dependency name (for addons)
--   - requiredVersion (string|nil): Minimum required dependency version, inclusive (for addons)
-- @return boolean Success
-- @return string|nil Error message if failed
function DVersionControl:Register(info)
    if (not info or not info.name) then
        return false, 'Missing name'
    end
    
    if (not info.version) then
        return false, 'Missing version'
    end

    -- Warn immediately when a pre-release version is registered
    local _parsedVer = _parseVersion(info.version)
    if (not _parsedVer) then
        return false, 'Invalid version format'
    end

    if (_parsedVer.isPreRelease) then
        local label = _parsedVer.preReleaseLabel or _parsedVer.string
        _MsgC(COLOR_GRAY,    '\n/***\n')
        _MsgC(COLOR_GRAY,    ' *   ')
        _MsgC(COLOR_WARNING, 'PRE-RELEASE VERSION\n')
        _MsgC(COLOR_GRAY,    ' *\n')
        _MsgC(COLOR_GRAY,    ' *   @addon         ')
        _MsgC(COLOR_INFO,    info.name, '\n')
        _MsgC(COLOR_GRAY,    ' *   @version       ')
        _MsgC(COLOR_WARNING, info.version, '\n')
        _MsgC(COLOR_GRAY,    ' *\n')
        _MsgC(COLOR_GRAY,    ' *   @warning       ')
        _MsgC(COLOR_WARNING, 'This is a pre-release build (' .. label .. ').\n')
        _MsgC(COLOR_GRAY,    ' *                  ')
        _MsgC(COLOR_GRAY,    'Bugs and breaking changes are expected.\n')
        _MsgC(COLOR_GRAY,    ' *                  ')
        _MsgC(COLOR_GRAY,    'Not recommended for production servers.\n')
        _MsgC(COLOR_GRAY,    ' */\n\n')
    end

    local isAddon = info.dependsOn ~= nil or info.requiredVersion ~= nil or info.requiredDanLibVersion ~= nil
    if isAddon then
        local dependsOn = info.dependsOn or 'DanLib'
        local requiredVersion = info.requiredVersion or info.requiredDanLibVersion
        
        if (not requiredVersion) then
            return false, 'Missing requiredVersion'
        end
        
        local compatible, reason = self:IsCompatible(dependsOn, requiredVersion)
        if (not compatible) then
            local dependency = self.Registered[dependsOn]
            local dependencyVersion = dependency and dependency.version or 'Unknown'
            
            _MsgC(COLOR_ERROR, '\n[VersionControl] ', COLOR_WHITE, 'Addon "', COLOR_WARNING, info.name, COLOR_WHITE, '" is INCOMPATIBLE!\n')
            _MsgC(COLOR_ERROR, '  ', reason, '\n')
            _MsgC(COLOR_INFO, '  → Required ', dependsOn, ': ', COLOR_WHITE, requiredVersion, '+\n')
            _MsgC(COLOR_INFO, '  → Current ', dependsOn, ': ', COLOR_WHITE, dependencyVersion, '\n')
            
            local strictMode = info.strictMode
            if (strictMode == nil) then
                strictMode = self.Config.CompatibilityCheck.StrictMode
            end
            
            if strictMode then
                _MsgC(COLOR_ERROR, '  BLOCKING ADDON LOAD\n\n')
                return false, reason
            else
                _MsgC(COLOR_WARNING, '  Loading anyway (Strict Mode disabled)\n\n')
            end
        end
        
        self.Registered[info.name] = {
            type = 'addon',
            name = info.name,
            version = info.version,
            parsedVersion = _parsedVer,
            githubName = info.githubName or info.name,
            githubAliases = info.githubAliases or { },
            license = info.license,
            dependsOn = dependsOn,
            requiredVersion = requiredVersion,
            compatible = compatible,
            incompatibilityReason = reason,
            registeredAt = _osTime()
        }
        
        return true
    else
        self.Registered[info.name] = {
            type = 'library',
            name = info.name,
            version = info.version,
            parsedVersion = _parsedVer,
            githubName = info.githubName or info.name,
            githubAliases = info.githubAliases or { },
            license = info.license or 'Unknown',
            registeredAt = _osTime()
        }
        
        if (info.name == 'DanLib') then
            DanLib_AddonsName = info.name
            DanLib_Version = info.version
        end
        
        return true
    end
end

--- Get registered item by name
-- @param name (string): Item name
-- @return table|nil Item data or nil if not found
function DVersionControl:Get(name)
    return self.Registered[name]
end

--- Check if an item is registered
-- @param name (string): Item name
-- @return boolean True if registered
function DVersionControl:IsRegistered(name)
    return self.Registered[name] ~= nil
end

--- Get all registered items, optionally filtered by type
-- @param itemType (string|nil): Filter by type ('library' or 'addon'), nil for all
-- @return table Registered items
function DVersionControl:GetAll(itemType)
    if (not itemType) then
        return self.Registered
    end
    
    local result = { }
    for name, item in _pairs(self.Registered) do
        if (item.type == itemType) then
            result[name] = item
        end
    end
    return result
end

--- Find a registered item in a version catalog.
-- @param data (table): Decoded version catalog
-- @param item (table): Registered item
-- @return string|nil, string|nil Version and download URL
local function _findVersionData(data, item)
    if (_type(data) ~= 'table') then
        return nil, nil
    end

    local keys = { item.githubName, item.name }
    if (_type(item.githubAliases) == 'table') then
        for _, alias in _ipairs(item.githubAliases) do
            keys[#keys + 1] = alias
        end
    end

    local configuredAliases = DVersionControl.Config.VersionAliases and DVersionControl.Config.VersionAliases[item.name]
    if (_type(configuredAliases) == 'table') then
        for _, alias in _ipairs(configuredAliases) do
            keys[#keys + 1] = alias
        end
    end

    -- The site API returns live project records as an array. Match their
    -- current name or slug so the site's project metadata can stay dynamic.
    if (_type(data.projects) == 'table') then
        local function normalizeKey(value)
            if (_type(value) ~= 'string') then
                return ''
            end
            return value:lower():gsub('[^%w]', '')
        end

        for _, project in _ipairs(data.projects) do
            if (_type(project) == 'table') then
                local projectName = project.name
                local projectSlug = project.slug
                for _, key in _ipairs(keys) do
                    local normalizedKey = normalizeKey(key)
                    if (projectName == key or projectSlug == key or (normalizedKey ~= '' and (normalizeKey(projectName) == normalizedKey or normalizeKey(projectSlug) == normalizedKey))) then
                        local latestVersion = project.version
                        local downloadURL = project.download_url or project.url
                        if (_type(latestVersion) == 'string' and #latestVersion <= 64 and _parseVersion(latestVersion)) then
                            if (_type(downloadURL) ~= 'string' or not downloadURL:match('^https://') or #downloadURL > 512) then
                                downloadURL = nil
                            end
                            return latestVersion, downloadURL
                        end
                    end
                end
            end
        end
    end

    for _, key in _ipairs(keys) do
        local itemData = data[key]
        local latestVersion, downloadURL

        if (_type(itemData) == 'table') then
            latestVersion = itemData.version
            downloadURL = itemData.download_url or itemData.url
        elseif (_type(itemData) == 'string') then
            latestVersion = itemData
            downloadURL = data[key .. '.url']
        end

        if (_type(latestVersion) == 'string' and #latestVersion <= 64 and _parseVersion(latestVersion)) then
            if (_type(downloadURL) ~= 'string' or not downloadURL:match('^https://') or #downloadURL > 512) then
                downloadURL = nil
            end

            return latestVersion, downloadURL
        end
    end

    return nil, nil
end

local function _normalizeVersionCatalog(data)
    local normalized = { }

    local function addVersion(name, value)
        if (_type(value) == 'table') then
            value = value.version
        end

        if (_type(value) == 'number') then
            value = _tostring(value)
        end

        if (_type(name) == 'string' and _type(value) == 'string' and #value <= 64 and _parseVersion(value)) then
            normalized[name] = value
        end
    end

    if (_type(data.projects) == 'table') then
        for _, project in _ipairs(data.projects) do
            if (_type(project) == 'table') then
                addVersion(project.name, project.version)
                addVersion(project.slug, project.version)
            end
        end
    end

    for name, value in _pairs(data) do
        addVersion(name, value)
    end

    local versionAliases = DVersionControl.Config.VersionAliases
    if (_type(versionAliases) == 'table') then
        for canonicalName, aliases in _pairs(versionAliases) do
            if (_type(aliases) == 'table') then
                local version = normalized[canonicalName]
                if (not version) then
                    for _, alias in _ipairs(aliases) do
                        if (normalized[alias]) then
                            version = normalized[alias]
                            break
                        end
                    end
                end

                if version then
                    normalized[canonicalName] = version
                    for _, alias in _ipairs(aliases) do
                        normalized[alias] = normalized[alias] or version
                    end
                end
            end
        end
    end

    return normalized
end

--- Fetch and cache the shared version catalog.
-- @param callback (function|nil): Receives (versions, error, rawData)
function DVersionControl:GetVersionCatalog(callback)
    local state = versionCatalogState
    local now = _osTime()

    if (state.checkedAt > 0 and now - state.checkedAt < VERSION_CATALOG_CACHE_TTL) then
        if callback then
            callback(state.data, state.error, state.rawData)
        end
        return
    end

    if callback then
        state.callbacks[#state.callbacks + 1] = callback
    end

    if state.inProgress then
        return
    end

    state.inProgress = true

    local function finish(data, error, rawData)
        state.data = data
        state.rawData = rawData
        state.error = error
        state.checkedAt = _osTime()
        state.inProgress = false

        local callbacks = state.callbacks
        state.callbacks = { }
        for _, pendingCallback in _ipairs(callbacks) do
            pendingCallback(data, error, rawData)
        end
    end

    local url = self.Config.GitHub and self.Config.GitHub.URL
    if (_type(url) ~= 'string' or not url:match('^https://')) then
        finish(nil, 'Version catalog URL is not a valid HTTPS URL')
        return
    end

    _HTTP({
        url = url,
        method = 'GET',
        headers = {
            ['Accept'] = 'application/json'
        },
        success = function(code, body)
            if (code ~= 200) then
                finish(nil, 'Version catalog HTTP ' .. _tostring(code))
                return
            end

            if (_type(body) ~= 'string' or #body > 262144) then
                finish(nil, 'Version catalog response is empty or too large')
                return
            end

            local success, data = _pcall(util.JSONToTable, body)
            if (not success or _type(data) ~= 'table') then
                finish(nil, 'Version catalog returned invalid JSON')
                return
            end

            finish(_normalizeVersionCatalog(data), nil, data)
        end,
        failed = function(error)
            finish(nil, 'Version catalog request failed: ' .. _tostring(error))
        end
    })
end

-- Request version data from one source and validate the response.
local function _requestVersionData(url, source, item, callback)
    if (_type(url) ~= 'string' or not url:match('^https://')) then
        callback(nil, nil, source .. ' URL is not a valid HTTPS URL')
        return
    end

    _HTTP({
        url = url,
        method = 'GET',
        headers = {
            ['Accept'] = 'application/json'
        },
        success = function(code, body)
            if (code ~= 200) then
                callback(nil, nil, source .. ' HTTP ' .. _tostring(code))
                return
            end

            if (_type(body) ~= 'string' or #body > 262144) then
                callback(nil, nil, source .. ' response is empty or too large')
                return
            end

            local success, data = _pcall(util.JSONToTable, body)
            if (not success or _type(data) ~= 'table') then
                callback(nil, nil, source .. ' returned invalid JSON')
                return
            end

            local latestVersion, downloadURL = _findVersionData(data, item)
            if (not latestVersion) then
                callback(nil, nil, source .. ' has no valid version for "' .. item.githubName .. '"')
                return
            end

            callback(latestVersion, downloadURL, nil)
        end,
        failed = function(error)
            callback(nil, nil, source .. ' request failed: ' .. _tostring(error))
        end
    })
end

--- Compare a fetched version and report the result.
local function _reportUpdateResult(versionControl, name, item, source, latestVersion, downloadURL, callback)
    local comparison = versionControl:CompareVersions(latestVersion, item.version)
    if (comparison == nil) then
        if callback then
            callback(false, nil, nil, 'Invalid semantic version')
        end
        return
    end

    if (comparison > 0) then
        _MsgC(COLOR_GRAY, '\n/***\n')
        _MsgC(COLOR_GRAY, ' *   ')
        _MsgC(COLOR_WARNING, 'UPDATE AVAILABLE\n')
        _MsgC(COLOR_GRAY, ' *\n')
        _MsgC(COLOR_GRAY, ' *   @name          ')
        _MsgC(COLOR_INFO, name, '\n')
        _MsgC(COLOR_GRAY, ' *   @current       ')
        _MsgC(COLOR_WARNING, item.version, '\n')
        _MsgC(COLOR_GRAY, ' *   @latest        ')
        _MsgC(COLOR_SUCCESS, latestVersion, '\n')
        if (downloadURL) then
            _MsgC(COLOR_GRAY, ' *\n')
            _MsgC(COLOR_GRAY, ' *   @download      ')
            _MsgC(COLOR_WHITE, downloadURL, '\n')
        end
        _MsgC(COLOR_GRAY, ' */\n\n')

        if (callback) then
            callback(true, latestVersion, downloadURL, nil)
        end
    elseif (comparison < 0) then
        _MsgC(COLOR_GRAY, '\n/***\n')
        _MsgC(COLOR_GRAY, ' *   ')
        _MsgC(COLOR_INFO, 'VERSION AHEAD OF ', source:upper(), '\n')
        _MsgC(COLOR_GRAY, ' *\n')
        _MsgC(COLOR_GRAY, ' *   @name          ')
        _MsgC(COLOR_INFO, name, '\n')
        _MsgC(COLOR_GRAY, ' *   @current       ')
        _MsgC(COLOR_SUCCESS, item.version, '\n')
        _MsgC(COLOR_GRAY, ' *   @latest        ')
        _MsgC(COLOR_WHITE, latestVersion, '\n')
        _MsgC(COLOR_GRAY, ' *\n')
        _MsgC(COLOR_GRAY, ' *   @note          ')
        _MsgC(COLOR_GRAY, 'Development version or version catalog not updated\n')
        _MsgC(COLOR_GRAY, ' */\n\n')

        if (callback) then
            callback(false, item.version, nil, 'Ahead of ' .. source)
        end
    elseif (callback) then
        callback(false, item.version, nil, nil)
    end
end

--- Check for updates from the site API, falling back to GitHub.
-- @param name (string|nil): Item name to check (defaults to 'DanLib')
-- @param callback (function|nil): Callback function(hasUpdate, latestVersion, downloadURL, error)
function DVersionControl:CheckForUpdates(name, callback)
    name = name or 'DanLib'

    local updateConfig = self.Config.UpdateCheck
    if (updateConfig and updateConfig.Enabled == false) then
        if callback then
            callback(false, nil, nil, 'Update checks are disabled', false)
        end
        return
    end

    local now = _osTime()
    local cachedResult = updateCheckCache[name]
    if (cachedResult and now - cachedResult.checkedAt < UPDATE_CHECK_CACHE_TTL) then
        if callback then
            callback(cachedResult.hasUpdate, cachedResult.latestVersion, cachedResult.downloadURL, cachedResult.error, false)
        end
        return
    end

    local item = self.Registered[name]
    if (not item) then
        if callback then
            callback(false, nil, nil, 'Not registered', false)
        end
        return
    end

    local pendingCallbacks = updateCheckPending[name]
    if (pendingCallbacks) then
        if callback then
            pendingCallbacks[#pendingCallbacks + 1] = callback
            callback(false, nil, nil, nil, true)
        end
        return
    end

    pendingCallbacks = { }
    updateCheckPending[name] = pendingCallbacks
    if callback then
        pendingCallbacks[#pendingCallbacks + 1] = callback
        callback(false, nil, nil, nil, true)
    end

    local function finish(hasUpdate, latestVersion, downloadURL, error)
        local result = {
            hasUpdate = hasUpdate,
            latestVersion = latestVersion,
            downloadURL = downloadURL,
            error = error,
            checkedAt = _osTime()
        }
        updateCheckCache[name] = result

        local callbacks = updateCheckPending[name] or { }
        updateCheckPending[name] = nil
        for _, pendingCallback in _ipairs(callbacks) do
            pendingCallback(hasUpdate, latestVersion, downloadURL, error, false)
        end
    end

    local function checkGitHub(siteError)
        if (not self.Config.GitHub.Enabled) then
            local errorMessage = 'Site API failed: ' .. (siteError or 'not used') .. '; GitHub is disabled'
            _MsgC(COLOR_ERROR, '[VersionControl] ', errorMessage, '\n')
            finish(false, nil, nil, errorMessage)
            return
        end

        self:GetVersionCatalog(function(versionCatalog, catalogError, rawData)
            local latestVersion, downloadURL
            if versionCatalog then
                latestVersion, downloadURL = _findVersionData(rawData or versionCatalog, item)
            end

            if (not latestVersion) then
                local githubError = catalogError or ('GitHub catalog has no valid version for "' .. item.githubName .. '"')
                local errorMessage = 'Both version sources failed. Site API: ' .. (siteError or 'not used') .. '; GitHub: ' .. githubError
                _MsgC(COLOR_ERROR, '[VersionControl] Both version sources failed for ', name, ': ', errorMessage, '\n')
                finish(false, nil, nil, errorMessage)
                return
            end

            if siteError then
                _MsgC(COLOR_INFO, '[VersionControl] Site API unavailable for ', name, '; using GitHub fallback.\n')
            end

            _reportUpdateResult(self, name, item, 'GitHub', latestVersion, downloadURL, finish)
        end)
    end

    local siteConfig = self.Config.VersionCheck
    if (siteConfig and siteConfig.Enabled and siteConfig.URL) then
        _requestVersionData(siteConfig.URL, 'Site API', item, function(latestVersion, downloadURL, siteError)
            if (not latestVersion) then
                _MsgC(COLOR_WARNING, '[VersionControl] ', siteError, '; trying GitHub.\n')
                checkGitHub(siteError)
                return
            end
            _reportUpdateResult(self, name, item, 'Site API', latestVersion, downloadURL, finish)
        end)
        return
    end

    checkGitHub('Site API disabled')
end

-- Auto registration hook
DHook:Add('DanLib.Loader.OnRegister', 'DanLib.VersionControl.AutoRegister', function(loader)
    if (not loader) then
        return
    end
    
    local success = DVersionControl:Register({
        name = loader:GetName(),
        version = loader:GetVersion(),
        githubName = loader:GetGitHubName(),
        license = loader:GetLicense(),
        dependsOn = loader:GetDependsOn(),
        requiredVersion = loader:GetRequiredVersion()
    })
    
    local updateConfig = DVersionControl.Config.UpdateCheck
    if (success and updateConfig and updateConfig.Enabled and updateConfig.AutoCheck and SERVER) then
        DanLib.Timer:Simple(5, function()
            DVersionControl:CheckForUpdates(loader:GetName())
        end)
    end
end)

-- Print all registered items to console
function DVersionControl:PrintInfo()
    _MsgC(COLOR_INFO, '\n========================================\n')
    _MsgC(COLOR_INFO, '  Version Control System\n')
    _MsgC(COLOR_INFO, '========================================\n\n')
    
    local libraries = { }
    local addons = { }
    
    for name, item in _pairs(DVersionControl.Registered) do
        if (item.type == 'library') then
            DTable:Add(libraries, item)
        else
            DTable:Add(addons, item)
        end
    end
    
    if (#libraries > 0) then
        _MsgC(COLOR_WHITE, '  Libraries (', COLOR_SUCCESS, _tostring(#libraries), COLOR_WHITE, '):\n\n')
        for i = 1, #libraries do
            local lib = libraries[i]
            _MsgC(COLOR_WHITE, '  • ', COLOR_INFO, lib.name, COLOR_WHITE, ' v', lib.version)
            if (lib.githubName ~= lib.name) then
                _MsgC(COLOR_GRAY, ' (GitHub: ', lib.githubName, ')')
            end
            _MsgC(COLOR_WHITE, '\n')
        end
    end
    
    if (#addons > 0) then
        _MsgC(COLOR_WHITE, '\n  Addons (', COLOR_SUCCESS, _tostring(#addons), COLOR_WHITE, '):\n\n')
        for i = 1, #addons do
            local addon = addons[i]
            local color = addon.compatible and COLOR_SUCCESS or COLOR_ERROR
            local icon = addon.compatible and '✓' or '✗'
            _MsgC(COLOR_WHITE, '  ', color, icon, ' ', COLOR_INFO, addon.name, COLOR_WHITE, ' v', addon.version, '\n')
            _MsgC(COLOR_WHITE, '    Depends on: ', COLOR_INFO, addon.dependsOn, ' ', addon.requiredVersion, '+\n')
        end
    end
    
    if (#libraries == 0 and #addons == 0) then
        _MsgC(COLOR_WARNING, '  No items registered\n')
    end
    
    _MsgC(COLOR_INFO, '\n========================================\n\n')
end

DanLib.Concommand:Add('danlib_version', function()
    DVersionControl:PrintInfo()
end)
