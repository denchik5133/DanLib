/***
 *   @addon         DanLib
 *   @component     Admin System Detection
 *   @license       MIT License
 *   @release_date  03/12/2026
 *   @author        DDI Scripts
 *
 *   @description   Detects supported Garry's Mod administration systems and
 *                  exposes a small API for DanLib-based addons.
 *
 *   @purpose       Allows addons to identify the server's active admin system
 *                  without implementing separate checks for every admin mod.
 *
 *   @realm         Server only.
 *   @dependencies  Garry's Mod Lua runtime (hook, timer).
 *
 *   @api           DanLib.Admin:GetSystem()
 *                  DanLib.Admin:IsInstalled(name)
 *                  DanLib.Admin:GetDetected()
 *                  DanLib.Admin:GetVersion()
 *
 *   @returns       GetSystem()   -> system ID string; 'gmod' if no supported
 *                                  third-party admin system was detected.
 *                  IsInstalled() -> boolean.
 *                  GetDetected() -> table keyed by lowercase system IDs.
 *                  GetVersion()  -> this component's version string.
 *
 *   @detection     SAM, ULX / ULib, FAdmin, ServerGuard, xAdmin, Evolve.
 *   @priority      SAM -> ULX -> FAdmin -> ServerGuard -> xAdmin -> Evolve.
 *
 *   @example       local system = DanLib.Admin:GetSystem()
 *                  if DanLib.Admin:IsInstalled('sam') then ... end
 *                  PrintTable(DanLib.Admin:GetDetected())
 *
 *   @notes         Detection and this API are server-side only. The detector
 *                  checks public runtime globals; it does not manage
 *                  permissions, ranks, groups, or CAMI. If multiple supported
 *                  systems are installed, GetSystem() returns the first match
 *                  in the priority order above. GetDetected() returns all
 *                  detected systems.
 */



local DHook = DanLib.Hook
local DTimer = DanLib.Timer

DanLib.Admin = DanLib.Admin or { }
local DAdmin = DanLib.Admin

-- Component metadata. This version is independent from the overall DanLib version.
DAdmin.Version = '1.0.0'

-- Stable lowercase IDs used by the public API.
DAdmin.Detected = DAdmin.Detected or { }
DAdmin.SystemNames = DAdmin.SystemNames or {
    sam = 'SAM',
    ulx = 'ULX',
    fadmin = 'FAdmin',
    serverguard = 'ServerGuard',
    xadmin = 'xAdmin',
    evolve = 'Evolve'
}

local _pcall = pcall
local _pairs = pairs
local _ipairs = ipairs
local _istable = istable
local _isstring = isstring
local _isfunction = isfunction
local _stringTrim = string.Trim
local _stringlower = string.lower

--- Returns the selected admin system ID.
-- @return string Lowercase ID ('sam', 'ulx', 'fadmin', etc.) or 'gmod'.
function DAdmin:GetSystem()
    return self.ActiveSystem or 'gmod'
end

--- Checks whether a supported admin system is installed on the server.
-- @param name string System ID, e.g. 'sam', 'ulx', or 'fadmin'.
-- @return boolean True when the system was detected.
function DAdmin:IsInstalled(name)
    if (not _isstring(name)) then
        return false
    end

    name = _stringlower(_stringTrim(name))
    return self.Detected[name] == true
end

--- Returns a copy of all detected supported admin systems.
-- @return table Example: { sam = true, fadmin = true }.
function DAdmin:GetDetected()
    local detected = { }

    for name, installed in _pairs(self.Detected) do
        if (installed == true) then
            detected[name] = true
        end
    end

    return detected
end

--- Returns the version of the Admin System Detection component.
-- @return string Component version.
function DAdmin:GetVersion()
    return self.Version
end


-- Safely checks whether a public runtime global exists as a table or function.
local function _HasGlobal(name)
    local value = _G[name]
    return _istable(value) or _isfunction(value)
end

-- Keep the priority explicit and predictable when multiple systems coexist.
local DETECTORS = {
    {
        id = 'sam',
        check = function()
            return _HasGlobal('sam')
        end
    },
    {
        id = 'ulx',
        check = function()
            return _HasGlobal('ulx') and _HasGlobal('ULib')
        end
    },
    {
        id = 'fadmin',
        check = function()
            return _HasGlobal('FAdmin')
        end
    },
    {
        id = 'serverguard',
        check = function()
            return _HasGlobal('serverguard')
        end
    },
    {
        id = 'xadmin',
        check = function()
            return _HasGlobal('xAdmin')
        end
    },
    {
        id = 'evolve',
        check = function()
            return _HasGlobal('evolve')
        end
    }
}

local function _DetectAdminSystem()
    local detected = { }
    local activeSystem = 'gmod'

    for _, detector in _ipairs(DETECTORS) do
        local ok, result = _pcall(detector.check)
        if (ok and result == true) then
            detected[detector.id] = true
            if (activeSystem == 'gmod') then
                activeSystem = detector.id
            end
        end
    end

    DAdmin.Detected = detected
    DAdmin.ActiveSystem = activeSystem
end

-- Use native GMod hooks/timer so this file has no dependency on DanLib's
-- custom Hook or Timer wrappers and can load independently in core/server.
DHook:Add('Initialize', 'DanLib.Admin.Detect', _DetectAdminSystem)
DHook:Add('InitPostEntity', 'DanLib.Admin.DetectPostEntity', _DetectAdminSystem)

-- Initial pass; InitPostEntity performs another pass after entity initialization.
DTimer:Simple(nil, function()
    _DetectAdminSystem()
end)
