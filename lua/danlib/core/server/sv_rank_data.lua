
/***
 *   @addon         DanLib
 *   @component     Rank data
 *   @license       MIT License
 *   @version       2.0.2
 *   @release_date  01/12/2024
 *   @author        denchik, CastleKeeper
 *
 *   @contact
 *                  Discord: denchik_gm
 *                  Steam: https://steamcommunity.com/profiles/76561199493672657/
 *                  GitHub: https://github.com/denchik5133
 *
 *   @description   Server-side rank data management with owner protection and caching
 */


local tag = 'DanLib'
local DBase = DanLib.Func
local DNet = DanLib.Net
local DHook = DanLib.Hook
local DTimer = DanLib.Timer
local DFileUtil = DanLib.FileUtil
local DConcommand = DanLib.Concommand
local DPlayerUtil = DanLib.PlayerUtil
local DNetworkUtil = DanLib.NetworkUtil

-- LOCALIZATION
local _IsValid = IsValid
local _pairs = pairs
local _print = print
local _ipairs = ipairs
local _CurTime = CurTime
local _osdate = os.date
local _stringTrim = string.Trim
local _stringMatch = string.match
local _type = type

-- CONSTANTS
local RANK_DIR = 'danlib/rank/'
local OWNER_FILE = 'danlib/owner.txt'
local DEFAULT_RANK = 'rank_member'
local OWNER_RANK = 'rank_owner'
local BROADCAST_DELAY = 0.3
local SPAWN_INIT_DELAY = 5

-- COLORS
local COLOR_BLUE = Color(0, 151, 230)
local COLOR_WHITE = Color(255, 255, 255)

-- RANK LOGGING
local RANK_LOG = DanLib.RegisterLog('Rank', {
    Name = 'Rank Changes',
    Description = 'Logs player rank changes.',
    Color = Color(0, 165, 0),
    Priority = 1
})

--- Sends a rank change log to Discord.
local function _sendRankLog(target, oldRank, newRank, author, isOffline)
    local embed = DanLib.NewEmbed()
        :SetTitle('Rank Changed')
        :SetDescription('A player rank has been changed.')
        :AddField('Player', target, true)
        :AddField('Old Rank', oldRank, true)
        :AddField('New Rank', newRank, true)
        :AddField('Author', author, true)

    if (isOffline) then
        embed:AddField('Status', 'Offline player', true)
    end

    RANK_LOG:Send(embed)
end

-- OWNER CACHE
local ownerIDCache = nil
local ownerCacheTime = 0
local OWNER_CACHE_DURATION = 60

-- RANK CACHE: in-memory mirror of danlib/rank/ directory.
-- Populated lazily on first broadcast/request, then kept in sync.
-- Key: SteamID64 string. Value: parsed rank data table.
local RankCache = nil

--- Validates a SteamID64 before it is used in a data-file path.
-- @param value string: SteamID64 received from a client
-- @return boolean
local function _isSteamID64(value)
    return (_type(value) == 'string' and _stringMatch(value, '^%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d$') ~= nil)
end

--- Returns true only for a valid player entity.
-- @param pPlayer Entity: Entity received from a network request
-- @return boolean
local function _isPlayer(pPlayer)
    return (_IsValid(pPlayer) and pPlayer:IsPlayer())
end

--- Returns true when a rank is registered in the server configuration.
-- Owner is deliberately excluded from normal rank assignment.
-- @param rank string: Rank ID received from a client
-- @return boolean
local function _isAssignableRank(rank)
    if (_type(rank) ~= 'string' or rank == '' or rank == OWNER_RANK) then
        return false
    end

    local ranks = DanLib.ConfigMeta.BASE:GetValue('Ranks') or { }
    return (_type(ranks[rank]) == 'table')
end

--- Initializes player rank data from a file
-- @return table: The player's rank data
function DanLib.MetaPlayer:InitPlayerRank()
    local path = RANK_DIR .. self:SteamID64() .. '.txt'
    if (not DFileUtil:Exists(path, 'DATA')) then
        DFileUtil:Write(path, '[]')
    end

    local data = DNetworkUtil:JSONToTable(DFileUtil:Read(path, 'DATA') or '[]')
    return data
end

--- Initializes the rank data directory if it doesn't exist
-- @return boolean: true if successful
function DBase.RankData()
    if (not DFileUtil:Exists(RANK_DIR, 'DATA')) then
        DFileUtil:CreateDir(RANK_DIR)
    end
    return true
end
DBase.RankData()

--- Gets the server owner ID with caching
-- @return string: Owner SteamID or empty string
function DBase.InitOwnerServer()
    local currentTime = _CurTime()

    -- Return cached value if fresh
    if (ownerIDCache and (currentTime - ownerCacheTime) < OWNER_CACHE_DURATION) then
        return ownerIDCache
    end

    -- Read from file
    local fileContent = DFileUtil:Read(OWNER_FILE, 'DATA')
    if (not fileContent) then
        DBase:PrintType('Logs', 'Owner file not found or cannot be read.')
        ownerIDCache = ''
        ownerCacheTime = currentTime
        return ''
    end

    local ownerID = _stringTrim(fileContent)
    ownerIDCache = ownerID
    ownerCacheTime = currentTime

    return ownerID
end

-- Invalidates owner cache (call after owner changes)
local function _InvalidateOwnerCache()
    ownerIDCache = nil
    ownerCacheTime = 0
end

--- Sends the missing-owner instructions to a player.
-- @param pPlayer Player: The recipient
local function SendOwnerMissingNotice(pPlayer)
    if (not _IsValid(pPlayer)) then
        return
    end
    DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.owner.missing'))
end

--- Sends a message to all online players.
-- @param message string: The message to broadcast
local function BroadcastOwnerMessage(message)
    for _, pPlayers in _ipairs(DPlayerUtil:GetAll()) do
        if _IsValid(pPlayers) then
            DBase:SendMessageTag(pPlayers, tag, message)
        end
    end
end

--- Notifies all players that the server has no owner.
local function BroadcastOwnerMissing()
    for _, pPlayers in _ipairs(DPlayerUtil:GetAll()) do
        SendOwnerMissingNotice(pPlayers)
    end
end

--- Builds (or rebuilds) the full rank cache from disk.
-- Called lazily; avoid calling in hot paths.
local function _buildRankCache()
    local files = DFileUtil:Find(RANK_DIR .. '*', 'DATA')
    RankCache = {}

    for _, fileName in _ipairs(files) do
        local steamID64 = _stringMatch(fileName, '^(%d+)%..*')
        if steamID64 then
            local raw = DFileUtil:Read(RANK_DIR .. fileName, 'DATA')
            RankCache[steamID64] = DNetworkUtil:JSONToTable(raw)
        end
    end
end

--- Updates a single entry in the rank cache after a write.
-- @param steamID64 string
-- @param data table
local function _updateRankCache(steamID64, data)
    if RankCache then
        RankCache[steamID64] = data
    end
end

--- Removes a single entry from the rank cache after deletion.
-- @param steamID64 string
local function _evictRankCache(steamID64)
    if RankCache then
        RankCache[steamID64] = nil
    end
end

--- Checks if the player has owner access
-- @param pPlayer Player: The player to check
-- @return boolean: true if player is owner
local function _checkOwnerAccess(pPlayer)
    if (not _IsValid(pPlayer)) then
        return false
    end

    local owner = DBase.InitOwnerServer()
    if (not owner or owner == '') then
        return false
    end

    return _stringTrim(owner) == _stringTrim(pPlayer:SteamID())
end

--- Returns rank data visible to the requesting administrator.
-- The owner entry is only disclosed to the actual server owner.
local function _getVisibleRankData(pPlayer)
    if (_checkOwnerAccess(pPlayer)) then
        return RankCache or { }
    end

    local visibleData = { }
    for steamID64, data in _pairs(RankCache or { }) do
        if (_type(data) ~= 'table' or data.Rank ~= OWNER_RANK) then
            visibleData[steamID64] = data
        end
    end

    return visibleData
end

--- Saves player rank data to a file
-- @param pPlayer Player: The player whose data is being saved
-- @param tData table: The data to save
local function _savePlayer(pPlayer, tData)
    local path = RANK_DIR .. pPlayer:SteamID64() .. '.txt'
    local data = DNetworkUtil:TableToJSON(tData, true)
    DFileUtil:Write(path, data)
    _updateRankCache(pPlayer:SteamID64(), tData)
end

--- Saves the server owner ID to a file
-- @param steamID string: Owner SteamID
local function _save_owner_file(steamID)
    if (not DFileUtil:Write(OWNER_FILE, steamID)) then
        DBase:PrintError('Failed to write owner data to file.')
        return false
    end

    _InvalidateOwnerCache()
    return true
end

--- Broadcasts rank data update to all admins
-- @param delay number: Delay before broadcast (default 0.3)
local function BroadcastRankUpdate(delay)
    delay = delay or BROADCAST_DELAY

    DTimer:Simple(delay, function()
        -- Use the in-memory cache; build it from disk only on the first call.
        if (not RankCache) then
            _buildRankCache()
        end

        for _, pPlayers in _ipairs(DPlayerUtil:GetAll()) do
            if (_IsValid(pPlayers) and DBase.HasPermission(pPlayers, 'EditRanks')) then
                DNet:Open('DanLib.SendRankData')
                    :Tbl(_getVisibleRankData(pPlayers))
                    :Send(pPlayers)
            end
        end
    end)
end

--- Checks if the player is an owner, and assigns the rank 'rank_owner' if so
-- @param pPlayer Player: The player to be checked
-- @return boolean: true if owner rank assigned
function DBase.AssignOwnerRank(pPlayer)
    if (not _IsValid(pPlayer)) then
        return false
    end

    local ownerID = DBase.InitOwnerServer()
    if (not ownerID or ownerID == '') then
        return false
    end

    if _stringTrim(ownerID) == _stringTrim(pPlayer:SteamID()) then
        local data = pPlayer:InitPlayerRank()
        data.Rank = OWNER_RANK
        pPlayer:SetNWString('DanLib.RankID', OWNER_RANK)
        _savePlayer(pPlayer, data)
        DBase:Print(pPlayer:Name() .. ' has been assigned the rank of owner.')
        return true
    end

    return false
end

-- Gets a list of all rank files and their contents
DNet:On('DanLib.RequestRankData', function(len, pPlayer)
    if (not _isPlayer(pPlayer) or not DBase.HasPermission(pPlayer, 'EditRanks')) then
        return
    end

    -- Use the in-memory cache; build it from disk only on the first call.
    if (not RankCache) then
        _buildRankCache()
    end

    DNet:Open('DanLib.SendRankData')
        :Tbl(_getVisibleRankData(pPlayer))
        :Send(pPlayer)
end)

-- Handles rank change requests from players
DNet:On('DanLib.NetRequestChangeRank', function(_, sender)
    local target = DNet:Ent()
    local rank = DNet:Str()

    if (not _IsValid(sender) or not _IsValid(target)) then
        return
    end

    if (not DBase.HasPermission(sender, 'EditRanks')) then
        DBase:CreatePopupNotifi(sender, DBase:L('#access.denied'), DBase:L('#access.ver'), 'ERROR', 6)
        return
    end

    DNet:Open('DanLib.NetSetRank')
        :Ent(target)
        :Str(rank)
        :Send(sender)
end)

-- Initializes player rank on spawn
DHook:Add('PlayerInitialSpawn', 'InitSpawn', function(pPlayer)
    DTimer:Simple(SPAWN_INIT_DELAY, function()
        if (not _IsValid(pPlayer)) then
            return
        end

        if DBase.AssignOwnerRank(pPlayer) then
            return
        end

        local data = pPlayer:InitPlayerRank()
        if (not data) then
            data = { }
        end

        -- Never trust a saved rank_owner value by itself.
        -- Only the SteamID stored in OWNER_FILE can receive the owner rank.
        if (data.Rank == OWNER_RANK) then
            data.Rank = DEFAULT_RANK
            _savePlayer(pPlayer, data)
        end

        local rank = data.Rank or DEFAULT_RANK
        pPlayer:SetNWString('DanLib.RankID', rank)
    end)
end)

-- Sets a player's rank
DNet:On('DanLib.NetSetRank', function(_, actor)
    local pPlayer = DNet:Ent()
    local rank = DNet:Str()

    if (not _isPlayer(actor) or not DBase.HasPermission(actor, 'EditRanks')) then
        if (_isPlayer(actor)) then
            DBase:CreatePopupNotifi(actor, DBase:L('#access.denied'), DBase:L('#access.ver'), 'ERROR', 6)
        end
        return
    end

    if (not _isPlayer(pPlayer)) then
        return
    end

    if (not DBase.RankData()) then
        DBase.RankData()
    end

    -- Owner protection
    if _checkOwnerAccess(pPlayer) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.owner.protected', { player = pPlayer:Name() }))
        return
    end

    -- Only registered non-owner ranks may be assigned through the network.
    if (not _isAssignableRank(rank)) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.rank.protected'))
        return
    end

    local data = pPlayer:InitPlayerRank()
    local old_rank = pPlayer:get_danlib_rank()

    if data then
        if (old_rank == rank) then
            DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.already', { player = pPlayer:Name(), rank = rank }))
            return
        end

        data.Rank = rank
        pPlayer:SetNWString('DanLib.RankID', rank)
        _savePlayer(pPlayer, data)

        DBase:PrintType('Logs', 'You have changed the rank for ', COLOR_BLUE, pPlayer:Name(), COLOR_WHITE, '. His new rank is ', COLOR_BLUE, rank, COLOR_WHITE, '.')
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.actor.changed', {
            player = pPlayer:Name(),
            old_rank = old_rank,
            rank = rank
        }))
        DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.player.changed', {
            old_rank = old_rank,
            rank = rank,
            actor = actor:Name()
        }))

        _sendRankLog(pPlayer:Name() .. ' (' .. pPlayer:SteamID() .. ')', old_rank, rank, actor:Name(), false)
        DHook:Run('DanLib.Rank.Changed', pPlayer, old_rank, rank, actor)
        BroadcastRankUpdate()
    end
end)

-- Sets offline player rank
DNet:On('DanLib.NetSetOfflineRank', function(_, actor)
    local steamID64 = DNet:Str()
    local newRank = DNet:Str()

    if (not _isPlayer(actor) or not DBase.HasPermission(actor, 'EditRanks')) then
        if (_isPlayer(actor)) then
            DBase:CreatePopupNotifi(actor, DBase:L('#access.denied'), DBase:L('#access.ver'), 'ERROR', 6)
        end
        return
    end

    if (not _isSteamID64(steamID64) or not _isAssignableRank(newRank)) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.invalid.id.rank'))
        return
    end

    local path = RANK_DIR .. steamID64 .. '.txt'
    if (not DFileUtil:Exists(path, 'DATA')) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.player.notfound'))
        return
    end

    local data = DNetworkUtil:JSONToTable(DFileUtil:Read(path, 'DATA') or '[]')
    local oldRank = data.Rank or DEFAULT_RANK

    if (oldRank == OWNER_RANK) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.offline.owner.change'))
        return
    end

    data.Rank = newRank
    local jsonData = DNetworkUtil:TableToJSON(data, true)
    DFileUtil:Write(path, jsonData)
    _updateRankCache(steamID64, data)

    _sendRankLog('SteamID64: ' .. steamID64, oldRank, newRank, actor:Name(), true)
    DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.offline.changed', {
        old_rank = oldRank,
        rank = newRank
    }))
    BroadcastRankUpdate()
end)

-- Deletes offline player data
DNet:On('DanLib.NetDeleteOfflinePlayer', function(_, actor)
    local steamID64 = DNet:Str()

    if (not _isPlayer(actor) or not DBase.HasPermission(actor, 'EditRanks')) then
        if (_isPlayer(actor)) then
            DBase:CreatePopupNotifi(actor, DBase:L('#access.denied'), DBase:L('#access.ver'), 'ERROR', 6)
        end
        return
    end

    if (not _isSteamID64(steamID64)) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.invalid.id'))
        return
    end

    local path = RANK_DIR .. steamID64 .. '.txt'
    if (not DFileUtil:Exists(path, 'DATA')) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.player.notfound'))
        return
    end

    local data = DNetworkUtil:JSONToTable(DFileUtil:Read(path, 'DATA') or '[]')
    if (data.Rank == OWNER_RANK) then
        DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.owner.data.protected'))
        return
    end

    DFileUtil:Delete(path)
    _evictRankCache(steamID64)

    DBase:SendMessageTag(actor, tag, DBase:L('#rank.message.offline.deleted', { steamid = steamID64 }))
    BroadcastRankUpdate()
end)

-- Removes the owner file (console only) - REQUIRES CONFIRMATION
DConcommand:Add('danlib_remove_owner', function(pPlayer, cmd, args)
    -- Checking that the command was called from the server console
    if _IsValid(pPlayer) then
        DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.console.only'))
        return
    end

    local confirmFlag = args[1]

    -- Checking the existence of the file owner
    if (not DFileUtil:Exists(OWNER_FILE, 'DATA')) then
        DBase:Print('No owner file exists. Nothing to remove.')
        return
    end

    -- Reading the current owner BEFORE deleting
    local currentOwner = DBase.InitOwnerServer()
    if (not currentOwner or currentOwner == '') then
        DBase:Print('Owner file exists but is empty. Removing...')
        DFileUtil:Delete(OWNER_FILE)
        _InvalidateOwnerCache()
        BroadcastOwnerMissing()
        DBase:Print('Empty owner file removed.')
        return
    end

    -- Owner exists - we require confirmation
    if (confirmFlag ~= 'confirm') then
        _print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
        DBase:Print(' WARNING: This will remove the server owner!')
        DBase:Print('')
        DBase:Print(' Current owner: ' .. currentOwner)

        -- We show the name if online
        for _, pPlayer in _ipairs(DPlayerUtil:GetAll()) do
            if (pPlayer:SteamID() == currentOwner) then
                DBase:Print('Player name: ' .. pPlayer:Name() .. ' (ONLINE)')
                break
            end
        end

        DBase:Print('')
        DBase:Print(' This action will:')
        DBase:Print('   1. Remove owner file')
        DBase:Print('   2. Demote owner to default rank')
        DBase:Print('   3. Require a new owner to be assigned through the server console')
        DBase:Print('')
        DBase:Print(' To confirm, run:')
        DBase:Print(' danlib_remove_owner confirm')
        _print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
        return
    end

    -- Confirmation received - delete the owner
    DBase:Print('SECURITY: Removing owner ' .. currentOwner)

    -- We find the owner online and remove the rank
    local ownerFound = false
    for _, pPlayer in _ipairs(DPlayerUtil:GetAll()) do
        if (pPlayer:SteamID() == currentOwner) then
            local data = pPlayer:InitPlayerRank()
            local oldRank = data.Rank or DEFAULT_RANK

            data.Rank = DEFAULT_RANK
            pPlayer:SetNWString('DanLib.RankID', DEFAULT_RANK)
            _savePlayer(pPlayer, data)

            -- Notifying the player
            DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.owner.rank.removed'))
            DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.owner.rank.changed', {
                old_rank = oldRank,
                rank = DEFAULT_RANK
            }))

            DBase:Print('Demoted owner: ' .. pPlayer:Name() .. ' (' .. oldRank .. ' → ' .. DEFAULT_RANK .. ')')
            ownerFound = true
            break
        end
    end

    if (not ownerFound) then
        DBase:Print('Owner is offline. Rank will be reset on next join.')
    end

    -- Deleting the owner file
    DFileUtil:Delete(OWNER_FILE)
    _InvalidateOwnerCache()
    BroadcastOwnerMissing()

    -- Logging
    DBase:Print('Owner file removed successfully.')
    DBase:Print('SECURITY LOG: Owner removed at ' .. _osdate('%Y-%m-%d %H:%M:%S'))
    DBase:Print('Server is now without an owner. Assign a new owner with danlib_force_owner <SteamID> [confirm].')

    BroadcastRankUpdate()
end)

-- Forces owner assignment (console only) - REQUIRES CONFIRMATION
DConcommand:Add('danlib_force_owner', function(pPlayer, cmd, args)
    -- Checking that the command was called from the server console
    if _IsValid(pPlayer) then
        DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.console.only'))
        return
    end

    -- Checking arguments
    if (#args < 1) then
        DBase:Print(' Usage: danlib_force_owner <SteamID> [confirm]')
        DBase:Print('')
        DBase:Print(' Supported formats:')
        DBase:Print('   STEAM_0:1:766703464  (SteamID)')
        DBase:Print('   76561199493672657   (SteamID64)')
        DBase:Print('')
        DBase:Print(' Example: danlib_force_owner STEAM_0:1:766703464')
        DBase:Print(' Example: danlib_force_owner 76561199493672657')
        return
    end

    local steamID = args[1]
    local confirmFlag = args[2]

    -- SteamID Normalization
    local normalizedSteamID = steamID

    -- Format verification and conversion
    if _stringMatch(steamID, '^STEAM_%d:%d:%d+$') then
        -- SteamID format (STEAM_0:1:766703464) - we use it as it is
        normalizedSteamID = steamID
        DBase:Print('Detected SteamID format: ' .. steamID)
    elseif _stringMatch(steamID, '^7656119%d%d%d%d%d%d%d%d%d%d$') then
        -- steamID64 format (76561198...) - convert to SteamID
        local steamID64 = steamID
        normalizedSteamID = DNetworkUtil:SteamIDFrom64(steamID64)
        if (not normalizedSteamID or normalizedSteamID == '') then
            DBase:PrintError('ERROR: Failed to convert SteamID64 to SteamID!')
            return
        end

        DBase:Print('Detected SteamID64 format: ' .. steamID64)
        DBase:Print('Converted to SteamID: ' .. normalizedSteamID)
    else
        DBase:PrintError('ERROR: Invalid SteamID format!')
        DBase:PrintError('')
        DBase:PrintError(' Supported formats:')
        DBase:PrintError('   STEAM_0:1:766703464  (SteamID)')
        DBase:PrintError('   76561199493672657   (SteamID64)')
        DBase:PrintError('')
        DBase:PrintError(' You entered: ' .. steamID)
        return
    end

    -- Checking the existing owner
    local currentOwner = DBase.InitOwnerServer()
    if (currentOwner and currentOwner ~= '') then
        -- The owner already exists - confirmation is required
        if (confirmFlag ~= 'confirm') then
            _print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
            DBase:Print(' WARNING: Owner already exists!')
            DBase:Print(' Current owner: ' .. currentOwner)
            DBase:Print(' New owner: ' .. normalizedSteamID)
            DBase:Print('')
            DBase:Print(' This will REPLACE the current owner!')
            DBase:Print(' To confirm, run:')
            DBase:Print(' danlib_force_owner ' .. steamID .. ' confirm')
            _print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
            return
        end

        -- Confirmation received - owner replacement
        DBase:Print('SECURITY: Replacing owner ' .. currentOwner .. ' with ' .. normalizedSteamID)

        -- We find the old owner and remove the rank
        for _, pPlayer in _ipairs(DPlayerUtil:GetAll()) do
            if (pPlayer:SteamID() == currentOwner) then
                local data = pPlayer:InitPlayerRank()
                data.Rank = DEFAULT_RANK
                pPlayer:SetNWString('DanLib.RankID', DEFAULT_RANK)
                _savePlayer(pPlayer, data)
                DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.owner.rank.removed'))
                DBase:Print('Demoted old owner: ' .. pPlayer:Name())
                break
            end
        end
    end

    -- Saving the new owner (using the normalized SteamID)
    if _save_owner_file(normalizedSteamID) then
        BroadcastOwnerMessage('Владелец сервера успешно назначен. Система управления получила актуальные данные о владельце.')
        DBase:Print('Owner SteamID saved: ' .. normalizedSteamID)

        -- We are looking for a player online and assign a rank
        local found = false
        for _, pPlayer in _ipairs(DPlayerUtil:GetAll()) do
            if (pPlayer:SteamID() == normalizedSteamID) then
                DBase.AssignOwnerRank(pPlayer)
                DBase:Print('Owner assigned to online player: ' .. pPlayer:Name())
                found = true
                break
            end
        end

        if (not found) then
            DBase:Print('Owner player is offline. Rank will be assigned on next join.')
        end

        -- Logging for security
        DBase:Print('SECURITY LOG: Owner changed at ' .. _osdate('%Y-%m-%d %H:%M:%S'))
        BroadcastRankUpdate()
    else
        DBase:PrintError('ERROR: Failed to save owner file!')
    end
end)

-- Shows current owner information (console only)
DConcommand:Add('danlib_show_owner', function(pPlayer)
    if _IsValid(pPlayer) then
        DBase:SendMessageTag(pPlayer, tag, DBase:L('#rank.message.console.only'))
        return
    end

    local currentOwner = DBase.InitOwnerServer()

    _print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
    if (currentOwner and currentOwner ~= '') then
        DBase:Print('Current Owner SteamID: ' .. currentOwner)

        -- Convert to steamID64 for convenience
        local steamID64 = DNetworkUtil:SteamIDTo64(currentOwner)
        if steamID64 then
            DBase:Print('SteamID64: ' .. steamID64)
        end

        -- Checking if the owner is online
        local isOnline = false
        for _, pPlayer in _ipairs(DPlayerUtil:GetAll()) do
            if (pPlayer:SteamID() == currentOwner) then
                DBase:Print('Status: ONLINE (' .. pPlayer:Name() .. ')')
                DBase:Print('Current Rank: ' .. pPlayer:get_danlib_rank())
                isOnline = true
                break
            end
        end

        if (not isOnline) then
            DBase:Print('Status: OFFLINE')
        end

        -- Showing the path to the file
        DBase:Print('File: data/' .. OWNER_FILE)
    else
        DBase:Print(' No owner set!')
        DBase:Print('')
        DBase:Print(' To set owner, use:')
        DBase:Print('   danlib_force_owner STEAM_0:1:766703464')
        DBase:Print('   danlib_force_owner 76561199493672657')
    end
    _print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━')
end)

-- Notifies a joining player if the server has no owner.
DHook:Add('PlayerInitialSpawn', 'CheckOwnerOnSpawn', function(pPlayer)
    DTimer:Simple(1, function()
        if (not _IsValid(pPlayer)) then
            return
        end

        if (DBase.InitOwnerServer() == '') then
            SendOwnerMissingNotice(pPlayer)
        end
    end)
end)
