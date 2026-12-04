/***
 *   @addon         DanLib
 *   @component     SV Module Version
 *   @license       MIT License
 *   @version       1.0.0
 *   @release_date  12/07/2026
 *   @author        denchik, CastleKeeper
 *
 *   @contact       
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Server-side module version fetching.
 *                  Fetches version data from GitHub (SSL works server-side),
 *                  caches it, and sends it to clients on request via DanLib.Net.
 */



local DBase = DanLib.Func
local DNet = DanLib.Net
local DTimer = DanLib.Timer
local DNetworkUtil = DanLib.NetworkUtil
local DVersionControl = DanLib.VersionControl

local _IsValid = IsValid
local _tostring = tostring

local function _SendVersionsToClient(ply, versions)
    if (not _IsValid(ply)) then
        return
    end

    local json = versions and DNetworkUtil:TableToJSON(versions) or '{}'
    DNet:Open('DanLib.Modules.VersionData')
        :Str(json)
        :Send(ply)
end

DNet:On('DanLib.Modules.RequestVersions', function(len, ply)
    if (not _IsValid(ply)) then
        return
    end

    DVersionControl:GetVersionCatalog(function(versions, error)
        if (not versions) then
            DBase:PrintType('Warning', 'Module version fetch failed: ' .. _tostring(error or 'Unknown error'))
        end
        _SendVersionsToClient(ply, versions)
    end)
end)

DTimer:Simple(10, function()
    DVersionControl:GetVersionCatalog(function(versions, error)
        if (not versions) then
            DBase:PrintType('Warning', 'Module version fetch failed: ' .. _tostring(error or 'Unknown error'))
        end
    end)
end)
